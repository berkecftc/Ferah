import Foundation
import AppKit

struct MaintenanceTask: Identifiable, Sendable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let admin: Bool
    let command: String
    let recommended: Bool
}

enum MaintenanceTasks {
    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    static var all: [MaintenanceTask] {
        var t: [MaintenanceTask] = [
            MaintenanceTask(id: "ram", title: "RAM'i boşalt", detail: "Etkin olmayan bellek sayfalarını ve disk önbelleğini serbest bırakır.",
                            icon: "memorychip", admin: true, command: "/usr/sbin/purge", recommended: true),
            MaintenanceTask(id: "dns", title: "DNS önbelleğini temizle", detail: "Açılmayan siteler ve ağ adresi sorunları için alan adı önbelleğini sıfırlar.",
                            icon: "network", admin: true, command: "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder", recommended: true),
            MaintenanceTask(id: "ql", title: "Hızlı Bakış'ı sıfırla", detail: "Bozuk ya da eski önizlemeleri temizler, eklentileri yeniden yükler.",
                            icon: "eye", admin: false, command: "/usr/bin/qlmanage -r cache; /usr/bin/qlmanage -r", recommended: true),
            MaintenanceTask(id: "ls", title: "“Birlikte Aç” menüsünü onar", detail: "Launch Services veritabanını yeniden oluşturarak yinelenen girdileri kaldırır.",
                            icon: "arrow.triangle.2.circlepath", admin: false,
                            command: "\(lsregister) -r -domain local -domain system -domain user", recommended: false),
            MaintenanceTask(id: "spotlight", title: "Spotlight dizinini yeniden oluştur", detail: "Arama sonuçları eksik ya da hatalıysa dizini baştan oluşturur. Biraz zaman alır.",
                            icon: "magnifyingglass", admin: true, command: "/usr/bin/mdutil -E /", recommended: false),
            MaintenanceTask(id: "dock", title: "Dock ve Finder'ı yeniden başlat", detail: "Takılan Dock, Finder ve masaüstü simgelerini tazeler.",
                            icon: "dock.rectangle", admin: false, command: "/usr/bin/killall Dock; /usr/bin/killall Finder", recommended: false),
        ]
        if FileManager.default.fileExists(atPath: "/usr/sbin/periodic") {
            t.append(MaintenanceTask(id: "periodic", title: "Bakım betiklerini çalıştır", detail: "macOS'un günlük, haftalık ve aylık bakım betiklerini hemen çalıştırır.",
                                     icon: "calendar.badge.clock", admin: true, command: "/usr/sbin/periodic daily weekly monthly", recommended: false))
        }
        if FileManager.default.fileExists(atPath: "/usr/bin/atsutil") {
            t.append(MaintenanceTask(id: "fonts", title: "Yazı tipi önbelleğini temizle", detail: "Bozuk görünen yazı tipleri ve yazı tipi uyarıları için.",
                                     icon: "textformat", admin: false, command: "/usr/bin/atsutil databases -removeUser", recommended: false))
        }
        return t
    }
}

@MainActor
final class PerformanceEngine: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var tasks: [MaintenanceTask] = MaintenanceTasks.all
    @Published var selectedTasks: Set<String> = Set(MaintenanceTasks.all.filter(\.recommended).map(\.id))
    @Published var launchEntries: [LaunchEntry] = []
    @Published var heavyCPU: [ProcessUsage] = []
    @Published var heavyMemory: [ProcessUsage] = []
    @Published var message: String?
    @Published var busy = false
    @Published var runLog: [(String, Bool)] = []

    var recommendationCount: Int { selectedTasks.count + heavyCPU.filter { $0.cpu > 50 }.count }

    func scan() async {
        phase = .scanning
        async let entries = Task.detached { LaunchItems.scan(verify: false) }.value
        async let cpu = Task.detached { SystemMonitor.processes(limit: 10) }.value
        async let mem = Task.detached { SystemMonitor.processes(limit: 10, sortByMemory: true) }.value
        launchEntries = await entries
        heavyCPU = await cpu
        heavyMemory = await mem
        phase = .results
    }

    func refreshProcesses() async {
        heavyCPU = await Task.detached { SystemMonitor.processes(limit: 10) }.value
        heavyMemory = await Task.detached { SystemMonitor.processes(limit: 10, sortByMemory: true) }.value
    }

    func runSelectedTasks() async {
        busy = true
        phase = .working
        let chosen = tasks.filter { selectedTasks.contains($0.id) }
        let log = await Task.detached { () -> [(String, Bool)] in
            var out: [(String, Bool)] = []
            let adminTasks = chosen.filter(\.admin)
            if !adminTasks.isEmpty {
                let cmd = adminTasks.map { "(\($0.command)) >/dev/null 2>&1" }.joined(separator: "; ")
                let r = Shell.admin(cmd)
                out += adminTasks.map { ($0.title, r.ok) }
            }
            for t in chosen where !t.admin {
                let r = Shell.sh(t.command + " >/dev/null 2>&1")
                out.append((t.title, r.status == 0))
            }
            return out
        }.value
        runLog = log
        busy = false
        phase = .done
    }

    func toggleTask(_ id: String) {
        if selectedTasks.contains(id) { selectedTasks.remove(id) } else { selectedTasks.insert(id) }
    }

    func setEnabled(_ entry: LaunchEntry, _ enabled: Bool) async {
        busy = true
        let r = await Task.detached { LaunchItems.setEnabled(entry, enabled: enabled) }.value
        launchEntries = await Task.detached { LaunchItems.scan(verify: false) }.value
        message = r.ok ? "“\(entry.displayName)” \(enabled ? "etkinleştirildi" : "devre dışı bırakıldı")." : "İşlem tamamlanamadı."
        busy = false
    }

    func remove(_ entry: LaunchEntry) async {
        busy = true
        let ok = await Task.detached { LaunchItems.remove(entry) }.value
        launchEntries = await Task.detached { LaunchItems.scan(verify: false) }.value
        message = ok ? "“\(entry.displayName)” Çöp Kutusu'na taşındı." : "Kaldırılamadı."
        busy = false
    }

    func quit(_ p: ProcessUsage) async {
        if let app = NSRunningApplication(processIdentifier: p.pid) {
            app.terminate()
        } else {
            kill(p.pid, SIGTERM)
        }
        try? await Task.sleep(nanoseconds: 800_000_000)
        await refreshProcesses()
    }

    func reset() { phase = .idle; runLog = [] }
}
