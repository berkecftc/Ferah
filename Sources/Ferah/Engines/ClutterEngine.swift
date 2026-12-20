import Foundation
import CryptoKit

struct ClutterFile: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let modified: Date?
    let accessed: Date?
    var selected = false
    var id: String { url.path }

    var lastUse: Date? {
        switch (modified, accessed) {
        case let (m?, a?): return max(m, a)
        case let (m?, nil): return m
        case let (nil, a?): return a
        default: return nil
        }
    }
}

struct DuplicateGroup: Identifiable, Sendable {
    let id = UUID()
    var files: [ClutterFile]
    var wasted: Int64 { files.dropFirst().reduce(0) { $0 + $1.size } }
}

enum ClutterScanner {
    struct Result: Sendable {
        var large: [ClutterFile] = []
        var duplicates: [DuplicateGroup] = []
        var scanned = 0
    }

    static func scan(root: URL, largeThreshold: Int64, cancel: CancelFlag, progress: @escaping @Sendable (Int, String) -> Void) -> Result {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey,
                                      .contentModificationDateKey, .contentAccessDateKey]
        let skip: Set<String> = [
            FileOps.home.appendingPathComponent("Library").path,
            FileOps.home.appendingPathComponent(".Trash").path,
        ]
        var result = Result()
        var candidates: [ClutterFile] = []
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                                      errorHandler: { _, _ in true }) else { return result }
        for case let url as URL in en {
            if cancel.isCancelled { break }
            if skip.contains(url.path) { en.skipDescendants(); continue }
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, v.isSymbolicLink != true else { continue }
            result.scanned += 1
            if result.scanned % 400 == 0 { progress(result.scanned, url.deletingLastPathComponent().path) }
            let size = Int64(v.fileSize ?? 0)
            guard size >= 1_000_000 else { continue }
            candidates.append(ClutterFile(url: url, size: size, modified: v.contentModificationDate, accessed: v.contentAccessDate))
        }
        result.large = candidates.filter { $0.size >= largeThreshold }.sorted { $0.size > $1.size }

        // Duplicates: group by exact size, then by a 64 KB head hash, then by full SHA-256.
        let bySize = Dictionary(grouping: candidates, by: \.size).values.filter { $0.count > 1 }
        var groups: [DuplicateGroup] = []
        for sameSize in bySize {
            if cancel.isCancelled { break }
            let byHead = Dictionary(grouping: sameSize) { hash($0.url, limit: 65_536) ?? UUID().uuidString }.values.filter { $0.count > 1 }
            for sameHead in byHead {
                progress(result.scanned, "Kopyalar karşılaştırılıyor: \(sameHead[0].url.lastPathComponent)")
                let byFull = Dictionary(grouping: sameHead) { hash($0.url, limit: nil) ?? UUID().uuidString }.values.filter { $0.count > 1 }
                for same in byFull {
                    let sorted = same.sorted { ($0.lastUse ?? .distantPast) > ($1.lastUse ?? .distantPast) }
                    groups.append(DuplicateGroup(files: sorted))
                }
            }
        }
        result.duplicates = groups.sorted { $0.wasted > $1.wasted }
        return result
    }

    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        var read = 0
        while true {
            let chunk = 1 << 20
            let want = limit.map { min(chunk, $0 - read) } ?? chunk
            if want <= 0 { break }
            guard let data = try? h.read(upToCount: want), !data.isEmpty else { break }
            hasher.update(data: data)
            read += data.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
final class ClutterEngine: ObservableObject {
    enum Tab: Hashable { case large, duplicates }
    enum Filter: Hashable { case all, huge, old, downloads }

    @Published var phase: Phase = .idle
    @Published var large: [ClutterFile] = []
    @Published var duplicates: [DuplicateGroup] = []
    @Published var scanned = 0
    @Published var status = ""
    @Published var tab: Tab = .large
    @Published var filter: Filter = .all
    @Published var lastFreed: Int64 = 0
    @Published var busy = false
    private var cancel = CancelFlag()

    var filteredLarge: [ClutterFile] {
        let yearAgo = Date().addingTimeInterval(-365 * 86400)
        let downloads = FileOps.home.appendingPathComponent("Downloads").path
        switch filter {
        case .all: return large
        case .huge: return large.filter { $0.size >= 1_000_000_000 }
        case .old: return large.filter { ($0.lastUse ?? .distantPast) < yearAgo }
        case .downloads: return large.filter { $0.url.path.hasPrefix(downloads) }
        }
    }

    var selectedSize: Int64 {
        large.filter(\.selected).reduce(0) { $0 + $1.size }
            + duplicates.flatMap(\.files).filter(\.selected).reduce(0) { $0 + $1.size }
    }

    var selectedCount: Int { large.filter(\.selected).count + duplicates.flatMap(\.files).filter(\.selected).count }
    var wasted: Int64 { duplicates.reduce(0) { $0 + $1.wasted } }

    func scan() async {
        phase = .scanning
        scanned = 0
        cancel = CancelFlag()
        let flag = cancel
        let threshold = Int64(UserDefaults.standard.integer(forKey: "largeFileMB").nonZero ?? 50) * 1_000_000
        let r = await Task.detached(priority: .userInitiated) {
            ClutterScanner.scan(root: FileOps.home, largeThreshold: threshold, cancel: flag) { n, path in
                Task { @MainActor [weak self] in
                    self?.scanned = n
                    self?.status = Fmt.shortPath(URL(fileURLWithPath: path))
                }
            }
        }.value
        large = r.large
        duplicates = r.duplicates
        scanned = r.scanned
        phase = .results
    }

    func stop() { cancel.cancel() }

    func toggleLarge(_ id: String) {
        guard let i = large.firstIndex(where: { $0.id == id }) else { return }
        large[i].selected.toggle()
    }

    func toggleDuplicate(group: UUID, file: String) {
        guard let g = duplicates.firstIndex(where: { $0.id == group }),
              let f = duplicates[g].files.firstIndex(where: { $0.id == file }) else { return }
        duplicates[g].files[f].selected.toggle()
    }

    /// Keeps the most recently used copy in every group and selects the rest.
    func autoSelectDuplicates() {
        for g in duplicates.indices {
            for f in duplicates[g].files.indices { duplicates[g].files[f].selected = f != 0 }
        }
    }

    func removeSelected() async {
        busy = true
        let targets = (large.filter(\.selected) + duplicates.flatMap(\.files).filter(\.selected))
        var seen = Set<String>()
        let unique = targets.filter { seen.insert($0.id).inserted }
        let r = await Task.detached {
            FileOps.remove(unique.map { RemovalTarget(url: $0.url, size: $0.size, permanent: false) })
        }.value
        let failed = Set(r.failed.map(\.path))
        let removed = Set(unique.map(\.id)).subtracting(failed)
        large.removeAll { removed.contains($0.id) }
        for g in duplicates.indices { duplicates[g].files.removeAll { removed.contains($0.id) } }
        duplicates.removeAll { $0.files.count < 2 }
        lastFreed = r.freed
        busy = false
        phase = .done
    }

    func reset() { phase = .idle; large = []; duplicates = [] }
}

extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
