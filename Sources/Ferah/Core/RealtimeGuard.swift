import Foundation
import CoreServices

struct GuardAlert: Identifiable, Equatable, Sendable {
    let id = UUID()
    let path: String
    let reason: String
    let date: Date
    var name: String { (path as NSString).lastPathComponent }
}

/// Watches the places malware usually lands (launch agents/daemons, Applications, Downloads)
/// and verifies the code signature of every new item as soon as it appears.
final class RealtimeGuard: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var lastFile: String?
    @Published private(set) var checked = 0
    @Published private(set) var alerts: [GuardAlert] = []

    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "com.ferah.guard", qos: .utility)

    private static let launchDirs = [
        FileOps.url("~/Library/LaunchAgents").path, "/Library/LaunchAgents", "/Library/LaunchDaemons",
    ]
    private static let downloads = FileOps.url("~/Downloads").path
    private static let appDirs = ["/Applications", FileOps.url("~/Applications").path, downloads]

    func start() {
        guard stream == nil else { return }
        let paths = (Self.launchDirs + Self.appDirs).filter { FileManager.default.fileExists(atPath: $0) }
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                       retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, rawPaths, _, _ in
            guard let info else { return }
            let me = Unmanaged<RealtimeGuard>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(rawPaths, to: NSArray.self) as? [String] ?? []
            me.handle(Array(list.prefix(count)))
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents)
        guard let s = FSEventStreamCreate(nil, callback, &ctx, paths as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0, flags) else { return }
        FSEventStreamSetDispatchQueue(s, queue)
        FSEventStreamStart(s)
        stream = s
        running = true
        queue.async { [weak self] in self?.initialSweep() }
    }

    func stop() {
        guard let s = stream else { return }
        FSEventStreamStop(s)
        FSEventStreamInvalidate(s)
        FSEventStreamRelease(s)
        stream = nil
        running = false
    }

    func dismiss(_ alert: GuardAlert) { alerts.removeAll { $0.id == alert.id } }

    private func initialSweep() {
        for dir in Self.launchDirs {
            for url in FileOps.children(dir) where url.pathExtension == "plist" { inspect(url.path, raiseAlert: false) }
        }
    }

    /// Last event time per item. An app that is still being copied or updated has no valid
    /// signature yet, so an item is checked only after it has been quiet for a few seconds.
    private var pending: [String: Date] = [:]
    private static let settle: TimeInterval = 3

    private func handle(_ paths: [String]) {
        for p in paths {
            // Events inside a bundle collapse to the bundle itself.
            var target = p
            if let r = p.range(of: ".app/") { target = String(p[..<r.lowerBound]) + ".app" }
            let isNew = pending[target] == nil
            pending[target] = Date()
            if isNew { schedule(target, after: Self.settle) }
        }
    }

    private func schedule(_ target: String, after delay: TimeInterval) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, let last = self.pending[target] else { return }
            let quiet = Date().timeIntervalSince(last)
            if quiet < Self.settle { self.schedule(target, after: Self.settle - quiet); return }
            self.pending[target] = nil
            // Looking into Downloads without Full Disk Access would bring up a macOS question.
            if target.hasPrefix(Self.downloads), !Access.fullDisk { return }
            if FileManager.default.fileExists(atPath: target) { self.inspect(target) }
        }
    }

    /// Items already present when monitoring starts are checked silently; they are listed in the
    /// Protection module instead. Alerts are only raised for items that appear afterwards.
    private func inspect(_ path: String, raiseAlert: Bool = true) {
        let url = URL(fileURLWithPath: path)
        var reason: String?
        if url.pathExtension == "plist", Self.launchDirs.contains(url.deletingLastPathComponent().path) {
            if let dict = NSDictionary(contentsOf: url) as? [String: Any] {
                let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
                if let program, program.hasPrefix("/") {
                    let sig = CodeSign.check(path: program)
                    if sig.isSuspicious { reason = "Başlangıç öğesi: \(sig.label.lowercased())" }
                }
            }
        } else if url.pathExtension == "app" {
            let sig = CodeSign.check(path: path)
            if sig == .unsigned || sig == .adhoc { reason = "Uygulama: \(sig.label.lowercased())" }
        } else {
            return
        }
        let alert = raiseAlert ? reason.map { GuardAlert(path: path, reason: $0, date: Date()) } : nil
        DispatchQueue.main.async {
            self.checked += 1
            self.lastFile = url.lastPathComponent
            if let alert, !self.alerts.contains(where: { $0.path == alert.path }) { self.alerts.insert(alert, at: 0) }
        }
    }
}
