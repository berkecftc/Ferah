import Foundation
import AppKit

struct AppInfo: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    let build: String
    let feedURL: String?
    let fromAppStore: Bool
    var size: Int64?
    var id: String { url.path }

    static func == (a: AppInfo, b: AppInfo) -> Bool { a.id == b.id && a.size == b.size }
    func hash(into h: inout Hasher) { h.combine(id) }

    var source: String {
        if fromAppStore { return "App Store" }
        if url.path.contains("/Setapp/") { return "Setapp" }
        return feedURL != nil ? "Kendi güncelleyicisi var" : "İnternetten indirildi"
    }
}

struct Leftover: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let kind: String
    var selected = true
    var id: String { url.path }
}

struct AppUpdate: Identifiable, Sendable {
    let appID: String
    let name: String
    let current: String
    let latest: String
    let downloadURL: URL?
    var id: String { appID }
}

struct OrphanItem: Identifiable, Hashable, Sendable {
    let url: URL
    let size: Int64
    let kind: String
    var selected = false
    var id: String { url.path }
}

enum AppCatalog {
    static let dirs = ["/Applications", "/Applications/Setapp", "/Applications/Utilities", "~/Applications"]

    static func scan() -> [AppInfo] {
        var seen = Set<String>()
        var apps: [AppInfo] = []
        for d in dirs {
            for url in FileOps.children(d, hidden: false) where url.pathExtension == "app" {
                guard !seen.contains(url.path), let info = read(url) else { continue }
                seen.insert(url.path)
                apps.append(info)
            }
        }
        return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func read(_ url: URL) -> AppInfo? {
        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
              let bid = dict["CFBundleIdentifier"] as? String else { return nil }
        if bid.hasPrefix("com.apple.") || bid == JunkDefs.ownID { return nil }
        let name = (dict["CFBundleDisplayName"] as? String) ?? (dict["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
        return AppInfo(url: url,
                       name: url.deletingPathExtension().lastPathComponent.isEmpty ? name : url.deletingPathExtension().lastPathComponent,
                       bundleID: bid,
                       version: dict["CFBundleShortVersionString"] as? String ?? "",
                       build: dict["CFBundleVersion"] as? String ?? "",
                       feedURL: dict["SUFeedURL"] as? String,
                       fromAppStore: FileOps.exists(url.appendingPathComponent("Contents/_MASReceipt/receipt")),
                       size: nil)
    }

    static func leftovers(for app: AppInfo) -> [Leftover] {
        let b = app.bundleID
        let n = app.url.deletingPathExtension().lastPathComponent
        let lib = "~/Library"
        var candidates: [(String, String)] = [
            ("\(lib)/Application Support/\(b)", "Uygulama verileri"),
            ("\(lib)/Application Support/\(n)", "Uygulama verileri"),
            ("\(lib)/Caches/\(b)", "Önbellek"),
            ("\(lib)/Caches/\(n)", "Önbellek"),
            ("\(lib)/Preferences/\(b).plist", "Tercihler"),
            ("\(lib)/Containers/\(b)", "Uygulama kapsayıcısı"),
            ("\(lib)/HTTPStorages/\(b)", "Web verileri"),
            ("\(lib)/HTTPStorages/\(b).binarycookies", "Çerezler"),
            ("\(lib)/Cookies/\(b).binarycookies", "Çerezler"),
            ("\(lib)/WebKit/\(b)", "Web verileri"),
            ("\(lib)/Saved Application State/\(b).savedState", "Pencere durumu"),
            ("\(lib)/Logs/\(n)", "Günlükler"),
            ("\(lib)/Logs/\(b)", "Günlükler"),
            ("\(lib)/Application Scripts/\(b)", "Betikler"),
        ]
        for f in FileOps.children("\(lib)/Preferences/ByHost") where f.lastPathComponent.hasPrefix(b + ".") {
            candidates.append((f.path, "Tercihler"))
        }
        for f in FileOps.children("\(lib)/Group Containers") where f.lastPathComponent.hasSuffix("." + b) || f.lastPathComponent.hasSuffix(b) {
            candidates.append((f.path, "Paylaşılan kapsayıcı"))
        }
        for f in FileOps.children("\(lib)/LaunchAgents") where f.lastPathComponent.hasPrefix(b + ".") {
            candidates.append((f.path, "Başlangıç öğesi"))
        }
        var seen = Set<String>()
        return candidates.compactMap { path, kind in
            let u = FileOps.url(path)
            guard !seen.contains(u.path), FileOps.exists(u) else { return nil }
            seen.insert(u.path)
            return Leftover(url: u, size: FileOps.size(of: u), kind: kind)
        }
    }

    // MARK: Orphans

    static func installedBundleIDs() -> Set<String> {
        let r = Shell.run("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"])
        var ids = Set<String>()
        for line in r.out.split(separator: "\n") {
            let u = URL(fileURLWithPath: String(line)).appendingPathComponent("Contents/Info.plist")
            if let d = NSDictionary(contentsOf: u), let b = d["CFBundleIdentifier"] as? String { ids.insert(b.lowercased()) }
        }
        for a in scan() { ids.insert(a.bundleID.lowercased()) }
        return ids
    }

    static func orphans() -> [OrphanItem] {
        let installed = installedBundleIDs()
        // A vendor with any app still installed (com.microsoft, com.google, …) often keeps shared
        // helpers and updaters around; treating those as leftovers would be a false alarm.
        let vendors = Set(installed.map { $0.split(separator: ".").prefix(2).joined(separator: ".") })
        let shared = ["org.sparkle-project", "com.apple", "group.", JunkDefs.ownID, "com.github.electron", "org.chromium"]
        func isInstalled(_ id: String) -> Bool {
            let l = id.lowercased()
            if shared.contains(where: { l.hasPrefix($0.lowercased()) }) { return true }
            if vendors.contains(l.split(separator: ".").prefix(2).joined(separator: ".")) { return true }
            return installed.contains { l.hasPrefix($0) || $0.hasPrefix(l) }
        }
        func looksLikeID(_ s: String) -> Bool {
            let parts = s.split(separator: ".")
            return parts.count >= 3 && !s.contains(" ") && parts.allSatisfy { !$0.isEmpty }
                && s.range(of: "^[A-Za-z0-9-]+(\\.[A-Za-z0-9_-]+)+$", options: .regularExpression) != nil
        }
        let places: [(String, String, String)] = [
            ("~/Library/Containers", "", "Uygulama kapsayıcısı"),
            ("~/Library/Application Support", "", "Uygulama verileri"),
            ("~/Library/Caches", "", "Önbellek"),
            ("~/Library/Saved Application State", ".savedState", "Pencere durumu"),
            ("~/Library/HTTPStorages", "", "Web verileri"),
            ("~/Library/WebKit", "", "Web verileri"),
            ("~/Library/Preferences", ".plist", "Tercihler"),
        ]
        var out: [OrphanItem] = []
        for (dir, suffix, kind) in places {
            for u in FileOps.children(dir) {
                var name = u.lastPathComponent
                if !suffix.isEmpty {
                    guard name.hasSuffix(suffix) else { continue }
                    name = String(name.dropLast(suffix.count))
                }
                guard looksLikeID(name), !isInstalled(name) else { continue }
                let s = FileOps.size(of: u)
                if s > 0 { out.append(OrphanItem(url: u, size: s, kind: kind)) }
            }
        }
        return out.sorted { $0.size > $1.size }
    }

    // MARK: Updates (Sparkle appcasts)

    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let pb = b.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard !pa.isEmpty, !pb.isEmpty else { return false }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func checkUpdate(_ app: AppInfo) async -> AppUpdate? {
        guard let feed = app.feedURL, let url = URL(string: feed), url.scheme?.hasPrefix("http") == true else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Ferah/1.0 Sparkle", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        let parser = AppcastParser()
        let entries = parser.parse(data)
        guard !entries.isEmpty else { return nil }

        let useShort = entries.contains { $0.short != nil }
        let local = useShort ? app.version : app.build
        let best = entries.max { a, b in
            let va = (useShort ? a.short : a.version) ?? "0", vb = (useShort ? b.short : b.version) ?? "0"
            return isNewer(vb, than: va)
        }
        guard let best, let latest = (useShort ? best.short : best.version), isNewer(latest, than: local) else { return nil }
        // Guard against appcasts that only bump the build number.
        if useShort, let bv = best.version, !app.build.isEmpty, !isNewer(bv, than: app.build), latest == app.version { return nil }
        return AppUpdate(appID: app.id, name: app.name, current: app.version, latest: latest, downloadURL: best.link)
    }
}

final class AppcastParser: NSObject, XMLParserDelegate {
    struct Entry { var short: String?; var version: String?; var link: URL?; var channel: String? }
    private var entries: [Entry] = []
    private var current: Entry?
    private var text = ""

    func parse(_ data: Data) -> [Entry] {
        let p = XMLParser(data: data)
        p.delegate = self
        p.parse()
        return entries.filter { $0.channel == nil }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Entry() }
        if name == "enclosure", current != nil {
            if let s = attributes["sparkle:shortVersionString"] { current?.short = s }
            if let v = attributes["sparkle:version"] { current?.version = v }
            if let u = attributes["url"] { current?.link = URL(string: u) }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:shortVersionString": if !t.isEmpty { current?.short = t }
        case "sparkle:version": if !t.isEmpty { current?.version = t }
        case "sparkle:channel": if !t.isEmpty { current?.channel = t }
        case "item": if let c = current { entries.append(c) }; current = nil
        default: break
        }
        text = ""
    }
}

// MARK: - Engine

@MainActor
final class AppsEngine: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var apps: [AppInfo] = []
    @Published var selectedAppID: String?
    @Published var leftovers: [Leftover] = []
    @Published var updates: [AppUpdate] = []
    @Published var orphans: [OrphanItem] = []
    @Published var checkingUpdates = false
    @Published var busy = false
    @Published var message: String?
    @Published var status = ""
    @Published var progress: Double = 0

    var selectedApp: AppInfo? { apps.first { $0.id == selectedAppID } }

    func scan() async {
        phase = .scanning
        progress = 0
        status = "Uygulamalar listeleniyor"
        apps = await Task.detached { AppCatalog.scan() }.value
        status = "Uygulama boyutları hesaplanıyor"
        let list = apps
        for (i, app) in list.enumerated() {
            let s = await Task.detached(priority: .userInitiated) { FileOps.size(of: app.url) }.value
            if let idx = apps.firstIndex(where: { $0.id == app.id }) { apps[idx].size = s }
            progress = 0.7 * Double(i + 1) / Double(max(1, list.count))
        }
        status = "Kalıntı dosyalar aranıyor"
        orphans = await Task.detached { AppCatalog.orphans() }.value
        progress = 0.85
        status = "Güncellemeler denetleniyor"
        await checkUpdates()
        progress = 1
        if let id = selectedAppID, !apps.contains(where: { $0.id == id }) { selectedAppID = nil; leftovers = [] }
        if selectedAppID == nil, let top = apps.max(by: { ($0.size ?? 0) < ($1.size ?? 0) }) { await select(top.id) }
        phase = .results
    }

    func checkUpdates() async {
        checkingUpdates = true
        let list = apps.filter { $0.feedURL != nil }
        updates = await withTaskGroup(of: AppUpdate?.self) { group in
            for app in list { group.addTask { await AppCatalog.checkUpdate(app) } }
            var out: [AppUpdate] = []
            for await u in group { if let u { out.append(u) } }
            return out.sorted { $0.name < $1.name }
        }
        checkingUpdates = false
    }

    func select(_ id: String) async {
        selectedAppID = id
        leftovers = []
        guard let app = selectedApp else { return }
        let l = await Task.detached { AppCatalog.leftovers(for: app) }.value
        if selectedAppID == id { leftovers = l }
    }

    private func terminate(_ app: AppInfo) async {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        guard !running.isEmpty else { return }
        running.forEach { $0.terminate() }
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if running.allSatisfy(\.isTerminated) { return }
        }
    }

    func uninstall(_ app: AppInfo) async {
        busy = true
        await terminate(app)
        let files = leftovers.filter(\.selected)
        let urls = [app.url] + files.map(\.url)
        let ok = await recycle(urls)
        let freed = (app.size ?? 0) + files.reduce(0) { $0 + $1.size }
        if ok {
            apps.removeAll { $0.id == app.id }
            updates.removeAll { $0.appID == app.id }
            message = "\(app.name) kaldırıldı. \(Fmt.bytes(freed)) Çöp Kutusu'na taşındı."
            selectedAppID = nil
            leftovers = []
            if let next = apps.max(by: { ($0.size ?? 0) < ($1.size ?? 0) }) { await select(next.id) }
        } else {
            message = "\(app.name) tamamen kaldırılamadı. Yönetici izni gerekebilir."
        }
        busy = false
    }

    func resetApp(_ app: AppInfo) async {
        busy = true
        await terminate(app)
        let files = leftovers.filter(\.selected)
        let r = await Task.detached { FileOps.remove(files.map { RemovalTarget(url: $0.url, size: $0.size, permanent: false) }) }.value
        message = "\(app.name) sıfırlandı: \(Fmt.bytes(r.freed)) veri Çöp Kutusu'na taşındı."
        await select(app.id)
        busy = false
    }

    func removeOrphans() async {
        busy = true
        let chosen = orphans.filter(\.selected)
        let r = await Task.detached { FileOps.remove(chosen.map { RemovalTarget(url: $0.url, size: $0.size, permanent: false) }) }.value
        orphans.removeAll { o in chosen.contains { $0.id == o.id } && !r.failed.contains(o.url) }
        message = "\(Fmt.bytes(r.freed)) kalıntı dosya Çöp Kutusu'na taşındı."
        busy = false
    }

    private func recycle(_ urls: [URL]) async -> Bool {
        await withCheckedContinuation { cont in
            NSWorkspace.shared.recycle(urls) { _, error in cont.resume(returning: error == nil) }
        }
    }

    func reset() { phase = .idle }
}
