import Foundation
import CoreGraphics

struct LensNode: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let isDirectory: Bool
    var id: String { url.path }
    var name: String { url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent }
}

@MainActor
final class SpaceLensEngine: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var root: URL = FileOps.home
    @Published var trail: [URL] = []
    @Published var nodes: [LensNode] = []
    @Published var loading = false
    @Published var progress: Double = 0
    @Published var status = ""
    @Published var selected: Set<String> = []
    @Published var hovered: String?
    @Published var message: String?

    private var cache: [String: Int64] = [:]
    private var cancel = CancelFlag()

    var current: URL { trail.last ?? root }
    var currentTotal: Int64 { nodes.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { nodes.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.size } }

    func start(at url: URL) async {
        root = url
        trail = [url]
        cache = [:]
        phase = .scanning
        await load(url)
        phase = .results
    }

    func open(_ node: LensNode) async {
        guard node.isDirectory else { return }
        trail.append(node.url)
        await load(node.url)
    }

    func goTo(index: Int) async {
        guard index < trail.count else { return }
        trail = Array(trail.prefix(index + 1))
        await load(current)
    }

    func up() async {
        guard trail.count > 1 else { return }
        trail.removeLast()
        await load(current)
    }

    func stop() { cancel.cancel() }

    private func load(_ url: URL) async {
        cancel.cancel()
        cancel = CancelFlag()
        let flag = cancel
        loading = true
        selected = []
        progress = 0
        let children = FileOps.children(of: url)
        var result: [LensNode] = []
        nodes = []
        let cached = cache
        for (i, child) in children.enumerated() {
            if flag.isCancelled { break }
            status = Fmt.shortPath(child)
            let isLink = (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
            let isDir = !isLink && FileOps.isDirectory(child)
            let size: Int64
            if let c = cached[child.path] {
                size = c
            } else {
                size = await Task.detached(priority: .userInitiated) { FileOps.size(of: child, cancel: flag) }.value
                if !flag.isCancelled { cache[child.path] = size }
            }
            if size > 0 { result.append(LensNode(url: child, size: size, isDirectory: isDir)) }
            progress = Double(i + 1) / Double(max(1, children.count))
            if i % 4 == 0 { nodes = result.sorted { $0.size > $1.size } }
        }
        if !flag.isCancelled || nodes.isEmpty { nodes = result.sorted { $0.size > $1.size } }
        loading = false
    }

    func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func removeSelected() async {
        let chosen = nodes.filter { selected.contains($0.id) }
        let r = await Task.detached {
            FileOps.remove(chosen.map { RemovalTarget(url: $0.url, size: $0.size, permanent: false) })
        }.value
        let failed = Set(r.failed.map(\.path))
        nodes.removeAll { selected.contains($0.id) && !failed.contains($0.id) }
        for c in chosen where !failed.contains(c.id) {
            // Ancestors in the cache are now stale.
            var p = c.url.deletingLastPathComponent()
            while p.path.count > 1 { cache[p.path] = nil; p = p.deletingLastPathComponent() }
        }
        selected = []
        message = "\(Fmt.bytes(r.freed)) Çöp Kutusu'na taşındı" + (failed.isEmpty ? "." : ", \(failed.count) öğe taşınamadı.")
    }

    func reset() { cancel.cancel(); phase = .idle; nodes = []; trail = [] }
}

enum Treemap {
    /// Squarified treemap layout. `values` must be sorted in descending order.
    static func layout(_ values: [Double], in rect: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, rect.width > 1, rect.height > 1 else { return values.map { _ in .zero } }
        let scale = Double(rect.width * rect.height) / total
        let areas = values.map { $0 * scale }
        var out: [CGRect] = []
        var r = rect
        var row: [Double] = []
        var i = 0

        func worst(_ row: [Double], _ w: Double) -> Double {
            let s = row.reduce(0, +)
            guard let mx = row.max(), let mn = row.min(), s > 0, mn > 0 else { return .infinity }
            return max(w * w * mx / (s * s), (s * s) / (w * w * mn))
        }

        func place(_ row: [Double]) {
            let s = row.reduce(0, +)
            if r.width >= r.height {
                let colW = CGFloat(s / Double(max(r.height, 1)))
                var y = r.minY
                for a in row {
                    let h = CGFloat(a) / max(colW, 0.0001)
                    out.append(CGRect(x: r.minX, y: y, width: colW, height: h))
                    y += h
                }
                r = CGRect(x: r.minX + colW, y: r.minY, width: max(0, r.width - colW), height: r.height)
            } else {
                let rowH = CGFloat(s / Double(max(r.width, 1)))
                var x = r.minX
                for a in row {
                    let w = CGFloat(a) / max(rowH, 0.0001)
                    out.append(CGRect(x: x, y: r.minY, width: w, height: rowH))
                    x += w
                }
                r = CGRect(x: r.minX, y: r.minY + rowH, width: r.width, height: max(0, r.height - rowH))
            }
        }

        while i < areas.count {
            let w = Double(min(r.width, r.height))
            let a = areas[i]
            if row.isEmpty || worst(row + [a], w) <= worst(row, w) {
                row.append(a)
                i += 1
            } else {
                place(row)
                row = []
            }
        }
        if !row.isEmpty { place(row) }
        return out
    }
}
