import Foundation
import SwiftUI

struct JunkItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let url: URL
    let size: Int64
    var selected: Bool
    /// Safe to remove without looking; unknown folders are listed but not suggested.
    let suggested: Bool
    var name: String { url.lastPathComponent }
}

struct JunkDef: Sendable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let defaultOn: Bool
    /// Regenerable data is deleted outright; user files go to the Trash.
    let permanent: Bool
    let collect: @Sendable () -> [URL]
}

struct JunkCategory: Identifiable {
    let def: JunkDef
    var items: [JunkItem]
    var id: String { def.id }
    var total: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.lazy.filter(\.selected).reduce(0) { $0 + $1.size } }
    /// What selecting the category with `CleanupEngine.selectSuggested` would remove.
    var suggestedSize: Int64 {
        let sum = items.lazy.filter(\.suggested).reduce(0) { $0 + $1.size }
        return sum > 0 ? sum : total
    }
    var checkState: CheckState {
        let n = items.lazy.filter(\.selected).count
        return n == 0 ? .off : (n == items.count ? .on : .mixed)
    }
}

enum JunkDefs {
    static let ownID = "com.ferah.mac"

    static let browserCaches = [
        "Google", "com.google.Chrome", "com.apple.Safari", "Firefox", "org.mozilla.firefox",
        "BraveSoftware", "com.brave.Browser", "Microsoft Edge", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "Arc",
    ]

    /// Caches that are tied to system services or sync state and are better left alone.
    static let protectedCaches: Set<String> = [
        ownID, "CloudKit", "com.apple.bird", "com.apple.cloudd", "com.apple.HomeKit", "com.apple.akd",
        "FamilyCircle", "com.apple.containermanagerd", "com.apple.iCloudHelper", "com.apple.nsurlsessiond",
        "com.apple.Safari.SafeBrowsing", "com.apple.ap.adprivacyd", "com.apple.findmy.fmipcore",
        "com.apple.homed", "com.apple.passd", "com.apple.amsengagementd",
    ]

    static let all: [JunkDef] = [
        JunkDef(id: "caches", title: "Uygulama önbellekleri",
                subtitle: "Uygulamaların geçici olarak sakladığı ve yeniden oluşturabildiği veriler.",
                icon: "shippingbox", defaultOn: true, permanent: true) {
            FileOps.children("~/Library/Caches").filter {
                let n = $0.lastPathComponent
                return !protectedCaches.contains(n) && !browserCaches.contains(n) && n != ".DS_Store"
            }
        },
        JunkDef(id: "logs", title: "Günlük dosyaları",
                subtitle: "Uygulamaların tuttuğu kayıtlar ve çökme raporları.",
                icon: "doc.text", defaultOn: true, permanent: true) {
            FileOps.children("~/Library/Logs").filter { $0.lastPathComponent != ".DS_Store" }
        },
        JunkDef(id: "browser", title: "Tarayıcı önbellekleri",
                subtitle: "Safari, Chrome, Firefox, Edge, Brave ve Arc'ın indirdiği geçici web verileri.",
                icon: "globe", defaultOn: true, permanent: true) {
            browserCaches.map { FileOps.url("~/Library/Caches/\($0)") }.filter(FileOps.exists)
        },
        JunkDef(id: "xcode", title: "Xcode dosyaları",
                subtitle: "Derleme ara dosyaları, eski cihaz destek dosyaları ve simülatör önbellekleri.",
                icon: "hammer", defaultOn: true, permanent: true) {
            ["~/Library/Developer/Xcode/DerivedData",
             "~/Library/Developer/Xcode/iOS DeviceSupport",
             "~/Library/Developer/Xcode/watchOS DeviceSupport",
             "~/Library/Developer/Xcode/macOS DeviceSupport",
             "~/Library/Developer/Xcode/tvOS DeviceSupport"].flatMap { FileOps.children($0) }
                .filter { $0.lastPathComponent != ".DS_Store" }
            + ["~/Library/Developer/CoreSimulator/Caches"].map(FileOps.url).filter(FileOps.exists)
        },
        JunkDef(id: "dev", title: "Geliştirici önbellekleri",
                subtitle: "npm, pnpm, Bun, Gradle, Cargo ve Go paket önbellekleri.",
                icon: "terminal", defaultOn: true, permanent: true) {
            ["~/.npm/_cacache", "~/Library/pnpm/store", "~/.bun/install/cache", "~/.gradle/caches",
             "~/.cargo/registry/cache", "~/go/pkg/mod/cache"].map(FileOps.url).filter(FileOps.exists)
            + FileOps.children("~/.cache")
        },
        JunkDef(id: "mail", title: "Posta ekleri",
                subtitle: "Mail'de açtığınız eklerin yerel kopyaları. Orijinalleri posta kutunuzda kalır.",
                icon: "envelope", defaultOn: false, permanent: false) {
            FileOps.children("~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads")
        },
        JunkDef(id: "installers", title: "Kurulum dosyaları",
                subtitle: "İndirilenler ve Masaüstü'ndeki kullanılmış .dmg, .pkg, .iso ve .xip dosyaları.",
                icon: "externaldrive.badge.checkmark", defaultOn: false, permanent: false) {
            // Without the permission macOS would ask separately for each of these folders.
            guard Access.fullDisk else { return [] }
            let exts: Set<String> = ["dmg", "pkg", "iso", "xip", "mpkg"]
            return (FileOps.children("~/Downloads", hidden: false) + FileOps.children("~/Desktop", hidden: false))
                .filter { exts.contains($0.pathExtension.lowercased()) }
        },
        JunkDef(id: "ipsw", title: "iOS yazılım güncellemeleri",
                subtitle: "iPhone ve iPad için indirilmiş eski yazılım dosyaları.",
                icon: "iphone", defaultOn: true, permanent: false) {
            (FileOps.children("~/Library/iTunes/iPhone Software Updates")
             + FileOps.children("~/Library/iTunes/iPad Software Updates"))
                .filter { $0.pathExtension.lowercased() == "ipsw" }
        },
        JunkDef(id: "backups", title: "Eski cihaz yedekleri",
                subtitle: "Finder ile alınmış iPhone/iPad yedekleri. Hâlâ gerekli olabilir, dikkatle seçin.",
                icon: "externaldrive.badge.timemachine", defaultOn: false, permanent: false) {
            FileOps.children("~/Library/Application Support/MobileSync/Backup", hidden: false)
        },
        JunkDef(id: "trash", title: "Çöp Kutusu",
                subtitle: "Çöp Kutusu'ndaki öğeler kalıcı olarak silinir.",
                icon: "trash", defaultOn: true, permanent: true) {
            FileOps.children(of: FileOps.trashURL).filter { $0.lastPathComponent != ".DS_Store" }
        },
    ]

    /// Package-manager caches under ~/.cache that are always safe to rebuild. Anything else there
    /// (model weights, vector stores, tool runtimes) is listed but left unselected.
    static let knownDotCaches: Set<String> = ["uv", "pip", "pkg", "pre-commit", "yarn", "node-gyp", "pypoetry",
                                              "deno", "ms-playwright-go", "go-build", "typescript", "prisma", "gh"]

    static func items(for def: JunkDef) -> [JunkItem] {
        let dotCache = FileOps.url("~/.cache").path
        return def.collect().compactMap { url in
            let s = FileOps.size(of: url)
            var on = def.defaultOn
            if url.deletingLastPathComponent().path == dotCache {
                on = on && knownDotCaches.contains(url.lastPathComponent)
            }
            return s > 0 ? JunkItem(url: url, size: s, selected: on, suggested: on) : nil
        }
        .sorted { $0.size > $1.size }
    }
}

@MainActor
final class CleanupEngine: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var categories: [JunkCategory] = []
    @Published var progress: Double = 0
    @Published var status = ""
    @Published var focused: String?
    @Published var lastFreed: Int64 = 0
    @Published var lastFailed = 0
    @Published var quickStatus: String?

    var totalFound: Int64 { categories.reduce(0) { $0 + $1.total } }
    var totalSelected: Int64 { categories.reduce(0) { $0 + $1.selectedSize } }
    var selectedCount: Int { categories.reduce(0) { $0 + $1.items.filter(\.selected).count } }

    func scan(only ids: Set<String>? = nil) async {
        phase = .scanning
        progress = 0
        categories = []
        let defs = JunkDefs.all.filter { ids?.contains($0.id) ?? true }
        var found: [JunkCategory] = []
        for (i, def) in defs.enumerated() {
            status = def.title
            let items = await Task.detached(priority: .userInitiated) { JunkDefs.items(for: def) }.value
            if !items.isEmpty { found.append(JunkCategory(def: def, items: items)) }
            progress = Double(i + 1) / Double(defs.count)
        }
        categories = found
        focused = found.first?.id
        phase = .results
    }

    func clean() async {
        phase = .working
        let targets = categories.flatMap { c in
            c.items.filter(\.selected).map { RemovalTarget(url: $0.url, size: $0.size, permanent: c.def.permanent) }
        }
        let r = await Task.detached(priority: .userInitiated) { FileOps.remove(targets) }.value
        lastFreed = r.freed
        lastFailed = r.failed.count
        phase = .done
    }

    /// Menu bar shortcut: caches and logs only, never user files or the Trash.
    func quickClean() async {
        guard phase != .scanning, phase != .working else { return }
        quickStatus = "Taranıyor…"
        let defs = JunkDefs.all.filter { ["caches", "logs", "browser", "dev", "xcode"].contains($0.id) }
        let r = await Task.detached(priority: .userInitiated) { () -> RemovalResult in
            let targets = defs.flatMap { d in
                JunkDefs.items(for: d).filter(\.selected).map { RemovalTarget(url: $0.url, size: $0.size, permanent: d.permanent) }
            }
            return FileOps.remove(targets)
        }.value
        quickStatus = "\(Fmt.bytes(r.freed)) temizlendi"
        if phase == .results || phase == .done { reset() }
    }

    /// Selected items in the Trash category, which are deleted permanently.
    var selectedTrashSize: Int64 { categories.first { $0.id == "trash" }?.selectedSize ?? 0 }

    func setCategory(_ id: String, selected: Bool) {
        guard let i = categories.firstIndex(where: { $0.id == id }) else { return }
        for j in categories[i].items.indices { categories[i].items[j].selected = selected }
    }

    /// Selects what Ferah would select itself, or everything in a category that is off by default.
    func selectSuggested(_ id: String) {
        guard let i = categories.firstIndex(where: { $0.id == id }) else { return }
        let any = categories[i].items.contains(where: \.suggested)
        for j in categories[i].items.indices { categories[i].items[j].selected = !any || categories[i].items[j].suggested }
    }

    func toggleCategory(_ id: String) {
        guard let i = categories.firstIndex(where: { $0.id == id }) else { return }
        let value = categories[i].checkState != .on
        for j in categories[i].items.indices { categories[i].items[j].selected = value }
    }

    func toggleItem(category: String, item: UUID) {
        guard let i = categories.firstIndex(where: { $0.id == category }),
              let j = categories[i].items.firstIndex(where: { $0.id == item }) else { return }
        categories[i].items[j].selected.toggle()
    }

    func reset() {
        phase = .idle
        categories = []
        progress = 0
    }
}
