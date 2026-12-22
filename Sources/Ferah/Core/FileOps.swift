import Foundation
import AppKit
import Security

// MARK: - Formatting

enum Fmt {
    static let locale = Locale(identifier: "tr_TR")

    static func bytes(_ b: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return b <= 0 ? "0 KB" : f.string(fromByteCount: b)
    }

    /// RAM sizes use binary units so 16 GB of memory reads as "16 GB", like Activity Monitor.
    static func memory(_ b: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .memory
        return f.string(fromByteCount: max(0, b))
    }

    static func percent(_ v: Double) -> String { "%\(Int((v * 100).rounded()))" }

    static func rate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond < 1024 { return "\(Int(bytesPerSecond)) B/sn" }
        return bytes(Int64(bytesPerSecond)) + "/sn"
    }

    static func relative(_ date: Date?) -> String {
        guard let date else { return "—" }
        if abs(date.timeIntervalSinceNow) < 60 { return "az önce" }
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }

    static func date(_ date: Date?) -> String {
        guard let date else { return "—" }
        let f = DateFormatter()
        f.locale = locale
        f.dateStyle = .medium
        return f.string(from: date)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) gün \(h) sa" }
        if h > 0 { return "\(h) sa \(m) dk" }
        return "\(m) dk"
    }

    static func shortPath(_ url: URL) -> String {
        let home = FileOps.home.path
        let p = url.path
        return p.hasPrefix(home) ? "~" + p.dropFirst(home.count) : p
    }
}

// MARK: - File operations

struct RemovalTarget: Sendable {
    let url: URL
    let size: Int64
    let permanent: Bool
}

struct RemovalResult: Sendable {
    var freed: Int64 = 0
    var failed: [URL] = []
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func cancel() { lock.lock(); value = true; lock.unlock() }
}

enum FileOps {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser

    static func url(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }

    static func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }

    static func isDirectory(_ url: URL) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: url.path, isDirectory: &d) && d.boolValue
    }

    static func children(_ path: String, hidden: Bool = true) -> [URL] {
        children(of: url(path), hidden: hidden)
    }

    static func children(of url: URL, hidden: Bool = true) -> [URL] {
        if Access.isSkipped(url) { return [] }
        return (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil,
                                            options: hidden ? [] : [.skipsHiddenFiles])) ?? []
    }

    /// Allocated size on disk, recursive for directories. Symbolic links count as zero.
    static func size(of url: URL, cancel: CancelFlag? = nil) -> Int64 {
        if Access.isSkipped(url) { return 0 }
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey]
        guard let rv = try? url.resourceValues(forKeys: keys) else { return 0 }
        if rv.isSymbolicLink == true { return 0 }
        if rv.isDirectory != true { return Int64(rv.totalFileAllocatedSize ?? rv.fileAllocatedSize ?? 0) }

        let fileKeys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: fileKeys, options: [],
                                     errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        var n = 0
        let skipAppData = !Access.fullDisk
        for case let f as URL in en {
            n += 1
            if skipAppData, f.lastPathComponent.hasSuffix("Containers"), Access.isAppData(f.path) { en.skipDescendants(); continue }
            if n % 2000 == 0, cancel?.isCancelled == true { break }
            if let v = try? f.resourceValues(forKeys: Set(fileKeys)), v.isRegularFile == true {
                total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    static func remove(_ targets: [RemovalTarget]) -> RemovalResult {
        var r = RemovalResult()
        for t in targets {
            do {
                if t.permanent {
                    try fm.removeItem(at: t.url)
                } else {
                    try fm.trashItem(at: t.url, resultingItemURL: nil)
                }
                r.freed += t.size
            } catch {
                // A directory may have been partially removed; count what actually went away.
                let left = exists(t.url) ? size(of: t.url) : 0
                r.freed += max(0, t.size - left)
                if left > 0 { r.failed.append(t.url) }
            }
        }
        return r
    }

    static var trashURL: URL { home.appendingPathComponent(".Trash") }

    /// nil when the Trash cannot be read (needs Full Disk Access).
    static func trashSize() -> Int64? {
        guard let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) else { return nil }
        return items.reduce(0) { $0 + size(of: $1) }
    }

    static func emptyTrash() -> Bool {
        if let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
            var ok = true
            for i in items { do { try fm.removeItem(at: i) } catch { ok = false } }
            if ok { return true }
        }
        return Shell.osascript("tell application \"Finder\" to empty trash").ok
    }

    static func volumeInfo(_ path: String = "/") -> (total: Int64, free: Int64, name: String) {
        let u = URL(fileURLWithPath: path)
        let v = try? u.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                               .volumeAvailableCapacityKey, .volumeLocalizedNameKey])
        let total = Int64(v?.volumeTotalCapacity ?? 0)
        let free = v?.volumeAvailableCapacityForImportantUsage ?? Int64(v?.volumeAvailableCapacity ?? 0)
        return (total, free, v?.volumeLocalizedName ?? "Macintosh HD")
    }
}

// MARK: - Shell

enum Shell {
    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    @discardableResult
    static func sh(_ command: String) -> (status: Int32, out: String) {
        run("/bin/sh", ["-c", command])
    }

    static func osascript(_ source: String) -> (ok: Bool, out: String) {
        let r = run("/usr/bin/osascript", ["-e", source])
        return (r.status == 0, r.out.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Runs a shell command as root after the standard macOS password prompt.
    static func admin(_ command: String, prompt: String = "Ferah bu işlem için yönetici parolanıza ihtiyaç duyuyor.") -> (ok: Bool, out: String) {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        }
        return osascript("do shell script \"\(esc(command))\" with prompt \"\(esc(prompt))\" with administrator privileges")
    }

    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}

// MARK: - App lookup

@MainActor
enum AppLookup {
    private static var cache: [String: (name: String, icon: NSImage)?] = [:]

    static func info(bundleID: String) -> (name: String, icon: NSImage)? {
        if let c = cache[bundleID] { return c }
        var result: (String, NSImage)? = nil
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            result = (name, NSWorkspace.shared.icon(forFile: url.path))
        }
        cache[bundleID] = result
        return result
    }

    static func looksLikeBundleID(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        return parts.count >= 3 && !s.contains(" ") && parts.allSatisfy { !$0.isEmpty }
    }
}

// MARK: - Code signing

enum Signature: Equatable, Sendable {
    case apple
    case developer(String)
    case adhoc
    case unsigned
    case missing
    case unknown

    var isSuspicious: Bool {
        switch self {
        case .unsigned, .missing, .adhoc: return true
        default: return false
        }
    }

    var label: String {
        switch self {
        case .apple: return "Apple"
        case .developer(let team): return "Geliştirici kimliği: \(team)"
        case .adhoc: return "Geliştiricisi doğrulanmamış"
        case .unsigned: return "İmzasız"
        case .missing: return "Programı silinmiş"
        case .unknown: return "Bilinmiyor"
        }
    }
}

enum CodeSign {
    static func check(path: String) -> Signature {
        guard FileManager.default.fileExists(atPath: path) else { return .missing }
        var codeRef: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &codeRef) == errSecSuccess,
              let code = codeRef else { return .unsigned }

        let flags = SecCSFlags(rawValue: 1 << 2) // kSecCSDoNotValidateResources: fast check
        guard SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess else { return .unsigned }

        var reqRef: SecRequirement?
        if SecRequirementCreateWithString("anchor apple" as CFString, [], &reqRef) == errSecSuccess,
           let req = reqRef, SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess {
            return .apple
        }

        var infoRef: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &infoRef)
        let info = infoRef as? [String: Any]
        if let team = info?[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            return .developer(team)
        }
        return .adhoc
    }
}
