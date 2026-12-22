import Foundation
import AppKit

// MARK: - Launch items (shared with Performance)

enum LaunchScope: String, Sendable {
    case userAgent = "Kullanıcıya özel"
    case globalAgent = "Tüm kullanıcılar"
    case daemon = "Sistem hizmeti (yönetici)"
}

struct LaunchEntry: Identifiable, Hashable, Sendable {
    let plist: URL
    let label: String
    let program: String?
    let scope: LaunchScope
    var signature: Signature = .unknown
    var disabled = false
    var running = false
    var id: String { plist.path }

    /// Starts a program that is no longer on this Mac. A path on another disk may only be unplugged.
    var isDeadEntry: Bool {
        guard signature == .missing, let program else { return false }
        return program.hasPrefix("/") && !program.hasPrefix("/Volumes/")
    }

    static func == (a: LaunchEntry, b: LaunchEntry) -> Bool { a.id == b.id && a.disabled == b.disabled && a.signature == b.signature }
    func hash(into h: inout Hasher) { h.combine(id) }

    var displayName: String {
        if let program, !program.isEmpty {
            let comps = program.split(separator: "/")
            if let app = comps.first(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
            return comps.last.map(String.init) ?? label
        }
        return label
    }
}

enum LaunchItems {
    static let uid = getuid()

    static func scan(verify: Bool) -> [LaunchEntry] {
        let sources: [(String, LaunchScope)] = [
            ("~/Library/LaunchAgents", .userAgent),
            ("/Library/LaunchAgents", .globalAgent),
            ("/Library/LaunchDaemons", .daemon),
        ]
        let disabledUser = disabledLabels(domain: "gui/\(uid)")
        let disabledSystem = disabledLabels(domain: "system")
        let running = Set(Shell.run("/bin/launchctl", ["list"]).out.split(separator: "\n").compactMap { line -> String? in
            let p = line.split(separator: "\t")
            guard p.count == 3, p[0] != "-", p[0] != "PID" else { return nil }
            return String(p[2])
        })

        var out: [LaunchEntry] = []
        for (dir, scope) in sources {
            for url in FileOps.children(dir) where url.pathExtension == "plist" {
                guard let dict = NSDictionary(contentsOf: url) as? [String: Any] else { continue }
                let label = dict["Label"] as? String ?? url.deletingPathExtension().lastPathComponent
                let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
                var e = LaunchEntry(plist: url, label: label, program: program, scope: scope)
                e.disabled = scope == .daemon ? disabledSystem.contains(label) : disabledUser.contains(label)
                e.running = running.contains(label)
                if verify {
                    if let program, program.hasPrefix("/") {
                        e.signature = CodeSign.check(path: program)
                    } else if dict["BundleProgram"] != nil || dict["AssociatedBundleIdentifiers"] != nil {
                        e.signature = .unknown
                    } else {
                        e.signature = program == nil ? .missing : .unknown
                    }
                }
                out.append(e)
            }
        }
        return out.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    static func disabledLabels(domain: String) -> Set<String> {
        let out = Shell.run("/bin/launchctl", ["print-disabled", domain]).out
        var result = Set<String>()
        for line in out.split(separator: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("\""), let end = t.dropFirst().firstIndex(of: "\"") else { continue }
            let label = String(t[t.index(after: t.startIndex)..<end])
            if t.hasSuffix("disabled") || t.hasSuffix("true") { result.insert(label) }
        }
        return result
    }

    /// Enables or disables a launch item. Agents run in the user's GUI domain and need no password.
    static func setEnabled(_ entry: LaunchEntry, enabled: Bool) -> (ok: Bool, out: String) {
        if entry.scope == .daemon {
            let target = Shell.quote("system/\(entry.label)")
            let cmd = enabled
                ? "/bin/launchctl enable \(target); /bin/launchctl bootstrap system \(Shell.quote(entry.plist.path)) || true"
                : "/bin/launchctl bootout \(target) || true; /bin/launchctl disable \(target)"
            return Shell.admin(cmd)
        }
        let target = "gui/\(uid)/\(entry.label)"
        if enabled {
            let r = Shell.run("/bin/launchctl", ["enable", target])
            _ = Shell.run("/bin/launchctl", ["bootstrap", "gui/\(uid)", entry.plist.path])
            return (r.status == 0, r.out)
        } else {
            _ = Shell.run("/bin/launchctl", ["bootout", target])
            let r = Shell.run("/bin/launchctl", ["disable", target])
            return (r.status == 0, r.out)
        }
    }

    /// Unloads the item and moves its plist to the Trash.
    static func remove(_ entry: LaunchEntry) -> Bool {
        if entry.scope == .userAgent {
            _ = Shell.run("/bin/launchctl", ["bootout", "gui/\(uid)/\(entry.label)"])
            return (try? FileManager.default.trashItem(at: entry.plist, resultingItemURL: nil)) != nil
        }
        return Shell.admin(removeCommand(entry)).ok
    }

    /// The same for an item outside the user's own folder; has to run as root.
    static func removeCommand(_ entry: LaunchEntry) -> String {
        let domain = entry.scope == .daemon ? "system" : "gui/\(uid)"
        let trash = FileOps.trashURL.path
        return "/bin/launchctl bootout \(Shell.quote("\(domain)/\(entry.label)")) || true; /bin/mv -f \(Shell.quote(entry.plist.path)) \(Shell.quote(trash + "/"))"
    }
}

// MARK: - Security posture

struct SecurityCheck: Identifiable, Sendable {
    let id: String
    let title: String
    let ok: Bool?
    let detail: String
    let settingsURL: String?
}

enum SecurityChecks {
    static func run() -> [SecurityCheck] {
        let sip = Shell.run("/usr/bin/csrutil", ["status"]).out.lowercased()
        let gk = Shell.run("/usr/sbin/spctl", ["--status"]).out.lowercased()
        let fv = Shell.run("/usr/bin/fdesetup", ["status"]).out.lowercased()
        let fw = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"]).out.lowercased()
        let xp = (NSDictionary(contentsOfFile: "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist")?["CFBundleShortVersionString"] as? String)
        // macOS only writes these keys once the user changes them; a missing key means the default (on).
        let su = NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.SoftwareUpdate.plist") as? [String: Any] ?? [:]
        let suKeys = ["AutomaticCheckEnabled", "AutomaticDownload", "CriticalUpdateInstall"]
        let suOn = !suKeys.contains { (su[$0] as? Bool) == false || (su[$0] as? Int) == 0 }

        let sipOn = sip.contains("enabled")
        let gkOn = gk.contains("enabled")
        let fvOn = fv.contains("filevault is on")
        let fwOn = fw.contains("enabled") || fw.contains("state = 1") || fw.contains("state = 2")
        return [
            SecurityCheck(id: "sip", title: "Sistem Bütünlüğü Koruması", ok: sipOn,
                          detail: sipOn ? "Sistem dosyaları değişikliğe karşı korunuyor." : "Kapalı: sistem dosyaları değiştirilebilir.",
                          settingsURL: nil),
            SecurityCheck(id: "gk", title: "Gatekeeper", ok: gkOn,
                          detail: gkOn ? "Yalnızca güvenilir uygulamalar açılıyor." : "Kapalı: doğrulanmamış uygulamalar engellenmiyor.",
                          settingsURL: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"),
            SecurityCheck(id: "fv", title: "FileVault", ok: fvOn,
                          detail: fvOn ? "Disk şifreli." : "Kapalı: Mac'iniz kaybolursa verileriniz okunabilir.",
                          settingsURL: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"),
            SecurityCheck(id: "fw", title: "Güvenlik Duvarı", ok: fwOn,
                          detail: fwOn ? "Gelen bağlantılar denetleniyor." : "Kapalı: gelen bağlantılar filtrelenmiyor.",
                          settingsURL: "x-apple.systempreferences:com.apple.Network-Settings.extension"),
            SecurityCheck(id: "xp", title: "XProtect", ok: xp != nil,
                          detail: xp.map { "Kötü amaçlı yazılım imzaları: sürüm \($0)" } ?? "Sürüm okunamadı.",
                          settingsURL: nil),
            SecurityCheck(id: "su", title: "Otomatik güncellemeler", ok: suOn,
                          detail: suOn ? "macOS güncellemeleri ve güvenlik yamaları otomatik alınıyor." : "Kapalı: güvenlik güncellemelerini kaçırabilirsiniz.",
                          settingsURL: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"),
        ]
    }
}

// MARK: - Privacy traces

struct PrivacyItem: Identifiable, Sendable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let paths: [URL]
    let command: String?
    let appBundleID: String?
    var size: Int64
    var selected = false
}

enum PrivacyItems {
    static let chromium: [(name: String, dir: String, bundle: String)] = [
        ("Chrome", "~/Library/Application Support/Google/Chrome", "com.google.Chrome"),
        ("Brave", "~/Library/Application Support/BraveSoftware/Brave-Browser", "com.brave.Browser"),
        ("Edge", "~/Library/Application Support/Microsoft Edge", "com.microsoft.edgemac"),
        ("Arc", "~/Library/Application Support/Arc/User Data", "company.thebrowser.Browser"),
    ]

    static func scan() -> [PrivacyItem] {
        var items: [PrivacyItem] = []

        let recentDir = FileOps.url("~/Library/Application Support/com.apple.sharedfilelist")
        let recent = FileOps.children(of: recentDir).flatMap { url -> [URL] in
            let n = url.lastPathComponent
            if n.contains("RecentDocuments") || n.contains("RecentApplications") || n.contains("RecentServers") || n.contains("RecentHosts") {
                return [url]
            }
            if n == "com.apple.LSSharedFileList.ApplicationRecentDocuments" { return FileOps.children(of: url) }
            return []
        }
        if !recent.isEmpty {
            items.append(PrivacyItem(id: "recent", title: "Son kullanılan öğeler",
                                     detail: "Apple menüsü ve uygulamalardaki son açılan belge, uygulama ve sunucu listeleri.",
                                     icon: "clock.arrow.circlepath", paths: recent, command: nil, appBundleID: nil,
                                     size: recent.reduce(0) { $0 + FileOps.size(of: $1) }))
        }

        items.append(PrivacyItem(id: "quicklook", title: "Hızlı Bakış küçük resimleri",
                                 detail: "Finder'da önizlenen dosyaların küçük resim önbelleği.",
                                 icon: "eye", paths: [], command: "/usr/bin/qlmanage -r cache", appBundleID: nil, size: 0))

        for b in chromium {
            let base = FileOps.url(b.dir)
            guard FileOps.exists(base) else { continue }
            let profiles = FileOps.children(of: base).filter {
                let n = $0.lastPathComponent
                return n == "Default" || n.hasPrefix("Profile ")
            }
            let history = profiles.flatMap { p in
                ["History", "History-journal", "Visited Links", "Top Sites", "Top Sites-journal", "Shortcuts", "Shortcuts-journal"]
                    .map { p.appendingPathComponent($0) }
            }.filter(FileOps.exists)
            let cookies = profiles.flatMap { p in
                ["Cookies", "Cookies-journal", "Network/Cookies", "Network/Cookies-journal"].map { p.appendingPathComponent($0) }
            }.filter(FileOps.exists)
            if !history.isEmpty {
                items.append(PrivacyItem(id: "\(b.name)-history", title: "\(b.name) gezinme geçmişi",
                                         detail: "Ziyaret edilen siteler, en çok ziyaret edilenler ve adres çubuğu önerileri.",
                                         icon: "clock", paths: history, command: nil, appBundleID: b.bundle,
                                         size: history.reduce(0) { $0 + FileOps.size(of: $1) }))
            }
            if !cookies.isEmpty {
                items.append(PrivacyItem(id: "\(b.name)-cookies", title: "\(b.name) çerezleri",
                                         detail: "Sitelerin bıraktığı çerezler. Sitelerden çıkış yapılır.",
                                         icon: "circle.hexagongrid", paths: cookies, command: nil, appBundleID: b.bundle,
                                         size: cookies.reduce(0) { $0 + FileOps.size(of: $1) }))
            }
        }

        let ffProfiles = FileOps.children("~/Library/Application Support/Firefox/Profiles")
        let ffCookies = ffProfiles.flatMap { ["cookies.sqlite", "cookies.sqlite-wal"].map($0.appendingPathComponent) }.filter(FileOps.exists)
        if !ffCookies.isEmpty {
            items.append(PrivacyItem(id: "ff-cookies", title: "Firefox çerezleri",
                                     detail: "Sitelerin bıraktığı çerezler. Sitelerden çıkış yapılır.",
                                     icon: "circle.hexagongrid", paths: ffCookies, command: nil, appBundleID: "org.mozilla.firefox",
                                     size: ffCookies.reduce(0) { $0 + FileOps.size(of: $1) }))
        }
        return items
    }
}

// MARK: - Engine

@MainActor
final class ProtectionEngine: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var progress: Double = 0
    @Published var status = ""
    @Published var checks: [SecurityCheck] = []
    @Published var launchEntries: [LaunchEntry] = []
    @Published var privacy: [PrivacyItem] = []
    @Published var message: String?
    @Published var busy = false
    @Published var lastScan: Date?

    var threats: [LaunchEntry] { launchEntries.filter { $0.signature.isSuspicious } }
    var weakChecks: [SecurityCheck] { checks.filter { $0.ok == false } }
    var issueCount: Int { threats.count + weakChecks.count }

    func scan() async {
        phase = .scanning
        progress = 0.05
        status = "Güvenlik ayarları kontrol ediliyor"
        checks = await Task.detached { SecurityChecks.run() }.value
        progress = 0.3
        status = "Başlangıç öğelerinin imzaları denetleniyor"
        launchEntries = await Task.detached { LaunchItems.scan(verify: true) }.value
        progress = 0.8
        status = "Gizlilik izleri aranıyor"
        privacy = await Task.detached { PrivacyItems.scan() }.value
        progress = 1
        lastScan = Date()
        phase = .results
    }

    /// Reads settings and startup items again without leaving the results.
    func refresh() async {
        checks = await Task.detached { SecurityChecks.run() }.value
        launchEntries = await Task.detached { LaunchItems.scan(verify: true) }.value
        privacy = await Task.detached { PrivacyItems.scan() }.value
    }

    func isAppRunning(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    func togglePrivacy(_ id: String) {
        guard let i = privacy.firstIndex(where: { $0.id == id }) else { return }
        if isAppRunning(privacy[i].appBundleID) {
            message = "Bu öğeyi temizlemek için önce ilgili tarayıcıyı kapatın."
            privacy[i].selected = false
            return
        }
        privacy[i].selected.toggle()
    }

    func cleanPrivacy() async {
        busy = true
        let selected = privacy.filter { $0.selected && !isAppRunning($0.appBundleID) }
        await Task.detached {
            for item in selected {
                for p in item.paths { try? FileManager.default.removeItem(at: p) }
                if let c = item.command { Shell.sh(c) }
            }
        }.value
        privacy = await Task.detached { PrivacyItems.scan() }.value
        message = "\(selected.count) gizlilik öğesi temizlendi."
        busy = false
    }

    func remove(_ entry: LaunchEntry) async {
        busy = true
        let ok = await Task.detached { LaunchItems.remove(entry) }.value
        if ok { launchEntries.removeAll { $0.id == entry.id } }
        message = ok ? "“\(entry.displayName)” kaldırıldı ve Çöp Kutusu'na taşındı." : "“\(entry.displayName)” kaldırılamadı."
        busy = false
    }

    func reset() { phase = .idle }
}
