import Foundation
import AppKit

/// One thing Smart Care does, described for someone who has never heard of a cache.
struct CareStep: Identifiable, Equatable {
    enum State: Equatable { case waiting, running, done, skipped, failed }

    enum Kind: Equatable {
        case junk(String)
        case launchItem(LaunchEntry)
        case privacy(String)
        case securityFix(String)
        /// Looks again and reports; changes nothing.
        case audit(String)
        case task(String)
    }

    let id: String
    let module: Module
    let kind: Kind
    let icon: String
    let title: String
    /// Shown while the step runs: "Tarayıcı önbellekleri siliniyor".
    let doing: String
    /// Plain explanation of what it does and what it leaves alone.
    let why: String
    var amount: String?
    var isOn: Bool
    /// Not selected by default; `why` says what to know before turning it on.
    var optional = false
    /// Set for steps that need the administrator password. They all share one prompt.
    var adminCommand: String?
    var state: State = .waiting
    var result: String?
}

/// Something Smart Care found but only the user can do.
struct CareAdvice: Identifiable {
    enum Action { case open(Module), settings(String), access }
    let id: String
    let icon: String
    let title: String
    let detail: String
    let button: String
    let action: Action
}

// MARK: - Wording

private enum CareText {
    /// (doing, why)
    static func junk(_ id: String) -> (String, String) {
        switch id {
        case "caches": return ("Uygulama önbellekleri siliniyor", "Uygulamaların hız için sakladığı geçici kopyalar. Uygulamalar gerekenleri kendisi yeniden oluşturur; belgeleriniz ve ayarlarınız silinmez.")
        case "logs": return ("Günlük dosyaları siliniyor", "Uygulamaların arka planda tuttuğu eski kayıtlar ve çökme raporları. Günlük kullanımda işinize yaramaz.")
        case "browser": return ("Tarayıcı önbellekleri siliniyor", "Ziyaret ettiğiniz sitelerden kalan geçici resim ve sayfalar. Şifreleriniz, geçmişiniz ve açık oturumlarınız kalır.")
        case "xcode": return ("Xcode ara dosyaları siliniyor", "Uygulama geliştirirken oluşan geçici dosyalar. Xcode gerektiğinde yeniden oluşturur; projeleriniz silinmez.")
        case "dev": return ("Geliştirici önbellekleri siliniyor", "Yazılım araçlarının indirdiği paket kopyaları. Gerekirse yeniden indirilir; projeleriniz silinmez.")
        case "mail": return ("Posta ekleri taşınıyor", "Mail'de açtığınız eklerin Mac'teki kopyaları. Asılları postanızda kalır, kopyalar Çöp Kutusu'na taşınır.")
        case "installers": return ("Kurulum dosyaları taşınıyor", "İndirilenler ve Masaüstü'ndeki kurulum dosyaları (.dmg, .pkg). Uygulamayı kurduysanız gerekmez; Çöp Kutusu'na taşınır.")
        case "ipsw": return ("Eski iPhone yazılımları taşınıyor", "iPhone ve iPad güncellemelerinden kalan büyük dosyalar. Gerekirse yeniden indirilir; Çöp Kutusu'na taşınır.")
        case "backups": return ("Eski cihaz yedekleri taşınıyor", "iPhone ve iPad yedekleriniz. Hâlâ gerekebilir; seçmeden önce Temizlik'te hangileri olduğuna bakın.")
        case "trash": return ("Çöp Kutusu boşaltılıyor", "Çöp Kutusu'na daha önce attığınız her şey kalıcı olarak silinir ve geri alınamaz.")
        default: return ("Gereksiz dosyalar siliniyor", "Yeniden oluşturulabilen geçici dosyalar.")
        }
    }

    static func task(_ id: String) -> (String, String) {
        switch id {
        case "ram": return ("Bellek boşaltılıyor", "Kullanılmayan veriler bellekten çıkarılır, açık uygulamalara yer açılır. Açık işleriniz kapanmaz.")
        case "dns": return ("İnternet adres kayıtları yenileniyor", "Mac'in hatırladığı site adresleri silinir. Açılmayan ya da yanlış açılan siteler düzelebilir.")
        case "ql": return ("Dosya önizlemeleri yenileniyor", "Finder'daki küçük resimler yeniden oluşturulur. Bozuk ya da eski görünen önizlemeler düzelir.")
        case "ls": return ("“Birlikte Aç” menüsü onarılıyor", "Dosyaya sağ tıklayınca çıkan uygulama listesi yenilenir; yinelenen ve silinmiş uygulamalar kaybolur.")
        case "spotlight": return ("Arama dizini yeniden oluşturuluyor", "Yalnızca Spotlight aradığınızı bulamıyorsa seçin. Dizin hazır olana kadar arama eksik, Mac biraz yavaş çalışabilir.")
        case "dock": return ("Dock ve Finder yeniden başlatılıyor", "Dock ya da Finder takılıyorsa seçin. Ekran bir an yanıp söner; süren dosya kopyalamaları yarıda kalır.")
        case "fonts": return ("Yazı tipi önbelleği temizleniyor", "Yazılar bozuk görünüyorsa seçin. Tam etkili olması için Mac'i yeniden başlatmanız gerekir.")
        default: return ("Bakım görevi çalışıyor", "macOS'un kendi bakım işlerinden biri.")
        }
    }

    static let taskTitles = ["ram": "Belleği boşalt", "dns": "İnternet adres kayıtlarını yenile", "ql": "Dosya önizlemelerini yenile",
                             "spotlight": "Arama dizinini yeniden oluştur"]
}

// MARK: - Administrator batch

/// Runs several commands behind a single password prompt and reports each one as it happens.
/// The root shell appends "s 2" when command 2 starts and "e 2 0" when it ends with status 0.
enum CareBatch {
    static func script(_ commands: [String], log: String) -> String {
        let q = Shell.quote(log)
        return commands.enumerated().map { i, c in
            "echo 's \(i)' >> \(q); ( \(c) ) >/dev/null 2>&1; echo \"e \(i) $?\" >> \(q)"
        }.joined(separator: "; ")
    }

    static func parse(_ text: String) -> (started: Set<Int>, ended: [Int: Int32]) {
        var started = Set<Int>(), ended: [Int: Int32] = [:]
        for line in text.split(separator: "\n") {
            let p = line.split(separator: " ")
            if p.count == 2, p[0] == "s", let i = Int(p[1]) { started.insert(i) }
            if p.count == 3, p[0] == "e", let i = Int(p[1]), let s = Int32(p[2]) { ended[i] = s }
        }
        return (started, ended)
    }
}

// MARK: - Session

/// Smart Care's plan, progress and results. Kept on the app model, not in the view, so leaving the
/// module to look at details and coming back shows the same screen instead of a new scan.
@MainActor
final class SmartCareSession: ObservableObject {
    static let scanStages: [(module: Module, title: String, why: String)] = [
        (.cleanup, "Gereksiz dosyalar aranıyor", "Uygulamaların, tarayıcıların ve araçların bıraktığı geçici dosyalara bakılıyor. Henüz hiçbir şey silinmiyor."),
        (.protection, "Güvenlik denetleniyor", "Mac'inizin koruma ayarları ve açılışta kendiliğinden çalışan programlar inceleniyor."),
        (.performance, "Performans inceleniyor", "Mac'i yavaşlatan uygulamalara ve yapılabilecek bakımlara bakılıyor."),
        (.applications, "Uygulamalar denetleniyor", "Yüklenmeyi bekleyen güncellemeler aranıyor."),
    ]

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var stage = 0
    /// The steps being carried out, with their results.
    @Published private(set) var run: [CareStep] = []
    @Published private(set) var currentID: String?
    /// The file or app being handled right now.
    @Published private(set) var ticker = ""
    @Published private(set) var freed: Int64 = 0
    @Published private(set) var movedToTrash: Int64 = 0
    @Published private(set) var awaitingPassword = false
    @Published private(set) var stopping = false
    /// Choices for steps no engine keeps a selection for.
    @Published private var choices: [String: Bool] = [:]

    private let cleanup: CleanupEngine
    private let protection: ProtectionEngine
    private let performance: PerformanceEngine
    private let apps: AppsEngine

    /// Long enough to read what a step is before the next one starts.
    private static let readingTime: TimeInterval = 1.6

    /// Shows the whole run without changing anything on the Mac. Only in debug builds.
    private var rehearsal: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    #if DEBUG
    /// Scans, waits on the plan and plays the run by itself, to look at the screens.
    func rehearse() {
        Task {
            await scan()
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            startCare()
        }
    }
    #endif

    init(cleanup: CleanupEngine, protection: ProtectionEngine, performance: PerformanceEngine, apps: AppsEngine) {
        self.cleanup = cleanup
        self.protection = protection
        self.performance = performance
        self.apps = apps
    }

    var current: CareStep? { run.first { $0.id == currentID } }
    var finishedCount: Int { run.filter { ![.waiting, .running].contains($0.state) }.count }
    var progress: Double { run.isEmpty ? 0 : Double(finishedCount) / Double(run.count) }

    // MARK: Scan

    func startScan() {
        guard phase != .scanning, phase != .working else { return }
        Task { await scan() }
    }

    func reset() { phase = .idle; stage = 0; run = [] }

    private func scan() async {
        phase = .scanning
        stage = 0
        choices = [:]
        await cleanup.scan()
        stage = 1
        await protection.scan()
        stage = 2
        await performance.scan()
        stage = 3
        await apps.scan()
        stage = 4
        phase = .results
    }

    /// What the scan is looking at, from the engine that is running.
    var scanStatus: String {
        switch stage {
        case 0: return cleanup.status
        case 1: return protection.status
        case 3: return apps.status
        default: return ""
        }
    }

    // MARK: Plan

    /// Everything Smart Care can do on this Mac, in the order it is done.
    func plan() -> [CareStep] {
        cleanupSteps() + protectionSteps() + performanceSteps()
    }

    private func cleanupSteps() -> [CareStep] {
        cleanup.categories.map { c in
            let text = CareText.junk(c.id)
            return CareStep(id: "junk." + c.id, module: .cleanup, kind: .junk(c.id), icon: c.def.icon, title: c.def.title,
                            doing: text.0, why: text.1,
                            amount: Fmt.bytes(c.selectedSize > 0 ? c.selectedSize : c.suggestedSize),
                            isOn: c.checkState != .off, optional: !c.def.defaultOn)
        }
    }

    private func protectionSteps() -> [CareStep] {
        var agents: [CareStep] = [], admin: [CareStep] = []
        for e in protection.launchEntries where e.isDeadEntry {
            let id = "launch." + e.id
            let step = CareStep(id: id, module: .protection, kind: .launchItem(e), icon: "power",
                                title: "Boşa çalışan açılış kaydını kaldır: \(e.label)",
                                doing: "Boşa çalışan açılış kaydı kaldırılıyor",
                                why: "Silinmiş bir programı Mac her açılışta çalıştırmaya uğraşıyor. Kayıt Çöp Kutusu'na taşınır.",
                                isOn: choices[id] ?? true,
                                adminCommand: e.scope == .userAgent ? nil : LaunchItems.removeCommand(e))
            if step.adminCommand == nil { agents.append(step) } else { admin.append(step) }
        }
        if protection.checks.contains(where: { $0.id == "fw" && $0.ok == false }) {
            admin.append(CareStep(id: "fix.fw", module: .protection, kind: .securityFix("fw"), icon: "flame",
                                  title: "Güvenlik duvarını aç", doing: "Güvenlik duvarı açılıyor",
                                  why: "Ağdaki başka cihazların izinsiz bağlanmasını engeller. İnternet kullanımınız değişmez.",
                                  isOn: choices["fix.fw"] ?? true,
                                  adminCommand: "/usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on"))
        }
        if protection.checks.contains(where: { $0.id == "su" && $0.ok == false }) {
            let write = "/usr/bin/defaults write /Library/Preferences/com.apple.SoftwareUpdate"
            admin.append(CareStep(id: "fix.su", module: .protection, kind: .securityFix("su"), icon: "arrow.down.circle",
                                  title: "Otomatik güvenlik güncellemelerini aç", doing: "Otomatik güncellemeler açılıyor",
                                  why: "macOS güvenlik yamalarını kendisi indirir, bilinen açıklar uzun süre açık kalmaz.",
                                  isOn: choices["fix.su"] ?? true,
                                  adminCommand: ["AutomaticCheckEnabled", "AutomaticDownload", "CriticalUpdateInstall"]
                                      .map { "\(write) \($0) -bool true" }.joined(separator: " && ")))
        }
        let traces = protection.privacy.filter { $0.id != "quicklook" }.map { p in
            CareStep(id: "privacy." + p.id, module: .protection, kind: .privacy(p.id), icon: p.icon, title: p.title + " temizle",
                     doing: "\(p.title) siliniyor",
                     why: p.detail + (p.appBundleID == nil ? "" : " Temizlemek için tarayıcı kapalı olmalı."),
                     amount: p.size > 0 ? Fmt.bytes(p.size) : nil,
                     isOn: choices["privacy." + p.id] ?? false, optional: true)
        }
        let audits = [
            CareStep(id: "audit.settings", module: .protection, kind: .audit("settings"), icon: "checkmark.shield",
                     title: "Güvenlik ayarlarını denetle", doing: "Güvenlik ayarları denetleniyor",
                     why: "Disk şifreleme, güvenlik duvarı ve zararlı yazılım koruması gibi macOS korumalarının açık olduğuna bakılır.",
                     isOn: choices["audit.settings"] ?? true),
            CareStep(id: "audit.startup", module: .protection, kind: .audit("startup"), icon: "person.badge.shield.checkmark",
                     title: "Açılış programlarını denetle", doing: "Açılış programları denetleniyor",
                     why: "Mac açılırken kendiliğinden çalışan programların kimin tarafından yapıldığı doğrulanır. Hiçbiri kapatılmaz.",
                     isOn: choices["audit.startup"] ?? true),
        ]
        return audits + agents + traces + admin
    }

    private func performanceSteps() -> [CareStep] {
        let tasks = performance.tasks.filter(\.admin) + performance.tasks.filter { !$0.admin }
        return tasks.map { t in
            let text = CareText.task(t.id)
            return CareStep(id: "task." + t.id, module: .performance, kind: .task(t.id), icon: t.icon,
                            title: CareText.taskTitles[t.id] ?? t.title, doing: text.0, why: text.1,
                            isOn: performance.selectedTasks.contains(t.id), optional: !t.recommended,
                            adminCommand: t.admin ? t.command : nil)
        }
    }

    func toggle(_ step: CareStep) {
        switch step.kind {
        case .junk(let id):
            if step.isOn { cleanup.setCategory(id, selected: false) } else { cleanup.selectSuggested(id) }
        case .task(let id):
            performance.toggleTask(id)
        default:
            choices[step.id] = !step.isOn
        }
        objectWillChange.send()
    }

    /// What is left for the user, before or after the run.
    func advice() -> [CareAdvice] {
        var out: [CareAdvice] = []
        if !Access.fullDisk {
            out.append(CareAdvice(id: "access", icon: "lock.open", title: "Bir kez izin verin",
                                  detail: "İzin olmadığı için Çöp Kutusu, tarayıcı geçmişi, posta ekleri ve kurulum dosyaları denetlenemedi.",
                                  button: "İzin ver", action: .access))
        }
        for c in protection.weakChecks where ["sip", "gk", "fv"].contains(c.id) {
            out.append(CareAdvice(id: c.id, icon: "exclamationmark.shield", title: "\(c.title) kapalı",
                                  detail: c.detail + " macOS bu ayarı yalnızca sizin açmanıza izin verir.",
                                  button: c.settingsURL == nil ? "Ayrıntılar" : "Ayarları aç",
                                  action: c.settingsURL.map { .settings($0) } ?? .open(.protection)))
        }
        let unknown = protection.threats.filter { !$0.isDeadEntry }.count
        if unknown > 0 {
            out.append(CareAdvice(id: "threats", icon: "questionmark.app", title: "\(unknown) programa göz atın",
                                  detail: "Mac açılırken çalışıyorlar ama geliştiricileri doğrulanamadı. Tanıyorsanız sorun yok.",
                                  button: "Göster", action: .open(.protection)))
        }
        if !apps.updates.isEmpty {
            out.append(CareAdvice(id: "updates", icon: "arrow.down.app", title: "\(apps.updates.count) uygulama güncellenebilir",
                                  detail: apps.updates.prefix(3).map(\.name).joined(separator: ", ") + (apps.updates.count > 3 ? " ve diğerleri" : ""),
                                  button: "Göster", action: .open(.applications)))
        }
        return out
    }

    // MARK: Run

    func startCare(skipping ids: Set<String> = []) {
        guard phase == .results else { return }
        let steps = plan().filter { $0.isOn && !ids.contains($0.id) }
        guard !steps.isEmpty else { return }
        Task { await care(steps) }
    }

    /// Finishes the current step and leaves the rest undone.
    func stop() { stopping = true }

    private func care(_ steps: [CareStep]) async {
        run = steps
        freed = 0
        movedToTrash = 0
        stopping = false
        phase = .working
        // The modules' own screens show that work is going on, so nothing is started twice.
        cleanup.phase = .working
        protection.busy = true
        performance.busy = true

        var i = 0
        while i < run.count {
            if stopping {
                for j in i..<run.count { finish(j, .skipped, "Siz durdurdunuz") }
                break
            }
            if run[i].adminCommand != nil {
                let end = run[i...].firstIndex { $0.adminCommand == nil } ?? run.count
                await runAsAdmin(i..<end)
                i = end
            } else {
                await runStep(i)
                i += 1
            }
        }

        currentID = nil
        await checkResults()
        cleanup.reset()
        protection.busy = false
        performance.busy = false
        ticker = ""
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastSmartCare")
        phase = .done
    }

    private func begin(_ i: Int) {
        run[i].state = .running
        currentID = run[i].id
        ticker = ""
    }

    private func finish(_ i: Int, _ state: CareStep.State, _ result: String) {
        run[i].state = state
        run[i].result = result
    }

    private func hold(since start: Date) async {
        let left = Self.readingTime - Date().timeIntervalSince(start)
        if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
    }

    private func runStep(_ i: Int) async {
        let start = Date()
        begin(i)
        let outcome: (CareStep.State, String)
        switch run[i].kind {
        case .junk(let id): outcome = await clean(id)
        case .launchItem(let entry): outcome = await removeLaunchItem(entry)
        case .privacy(let id): outcome = await clearPrivacy(id)
        case .task(let id): outcome = await runTask(id)
        case .audit(let id): outcome = await audit(id)
        case .securityFix: outcome = (.skipped, "Atlandı")
        }
        await hold(since: start)
        finish(i, outcome.0, outcome.1)
    }

    private func clean(_ id: String) async -> (CareStep.State, String) {
        guard let c = cleanup.categories.first(where: { $0.id == id }) else { return (.skipped, "Silinecek bir şey kalmamış") }
        let items = c.items.filter(\.selected)
        let permanent = c.def.permanent
        var gone: Int64 = 0, left = 0
        for item in items {
            ticker = AppLookup.looksLikeBundleID(item.name) ? (AppLookup.info(bundleID: item.name)?.name ?? item.name) : item.name
            let target = RemovalTarget(url: item.url, size: item.size, permanent: permanent)
            let r: RemovalResult
            if rehearsal {
                try? await Task.sleep(nanoseconds: 40_000_000)
                r = RemovalResult(freed: item.size)
            } else {
                r = await Task.detached(priority: .userInitiated) { FileOps.remove([target]) }.value
            }
            gone += r.freed
            left += r.failed.count
            if permanent { freed += r.freed } else { movedToTrash += r.freed }
        }
        if gone == 0, left > 0 { return (.failed, "Dosyalar kullanımda olduğu için silinemedi") }
        let text = "\(Fmt.bytes(gone)) " + (permanent ? "boşaltıldı" : "Çöp Kutusu'na taşındı")
        return (.done, left > 0 ? text + ", kullanımdaki \(left) öğe bırakıldı" : text)
    }

    private func audit(_ id: String) async -> (CareStep.State, String) {
        if id == "settings" {
            let checks = await Task.detached { SecurityChecks.run() }.value
            let off = checks.filter { $0.ok == false }
            return (.done, off.isEmpty ? "\(checks.count) korumanın hepsi açık" : "Kapalı olan: " + off.map(\.title).joined(separator: ", "))
        }
        let entries = await Task.detached { LaunchItems.scan(verify: true) }.value
        let unknown = entries.filter { $0.signature.isSuspicious && !$0.isDeadEntry }.count
        return (.done, "\(entries.count) program denetlendi, " + (unknown == 0 ? "sorun yok" : "\(unknown) tanesine göz atın"))
    }

    private func removeLaunchItem(_ entry: LaunchEntry) async -> (CareStep.State, String) {
        ticker = entry.label
        let ok = rehearsal ? true : await Task.detached { LaunchItems.remove(entry) }.value
        return ok ? (.done, "Çöp Kutusu'na taşındı") : (.failed, "Kaldırılamadı")
    }

    private func clearPrivacy(_ id: String) async -> (CareStep.State, String) {
        guard let item = protection.privacy.first(where: { $0.id == id }) else { return (.skipped, "Silinecek bir şey kalmamış") }
        if protection.isAppRunning(item.appBundleID) { return (.skipped, "Tarayıcı açık olduğu için atlandı") }
        guard !rehearsal else { return (.done, "Silindi") }
        let r = await Task.detached {
            FileOps.remove(item.paths.map { RemovalTarget(url: $0, size: 0, permanent: true) })
        }.value
        return r.failed.isEmpty ? (.done, "Silindi") : (.failed, "Bir bölümü silinemedi")
    }

    private func runTask(_ id: String) async -> (CareStep.State, String) {
        guard let task = performance.tasks.first(where: { $0.id == id }) else { return (.skipped, "Atlandı") }
        let command = task.command + " >/dev/null 2>&1"
        let ok = rehearsal ? true : await Task.detached { Shell.sh(command).status == 0 }.value
        return ok ? (.done, "Tamamlandı") : (.failed, "Tamamlanamadı")
    }

    private func runAsAdmin(_ range: Range<Int>) async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ferah-" + UUID().uuidString)
        let log = dir.appendingPathComponent("progress")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        FileManager.default.createFile(atPath: log.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: dir) }

        let commands = range.map { rehearsal ? "sleep 1" : run[$0].adminCommand ?? "true" }
        let script = CareBatch.script(commands, log: log.path)
        let isRehearsal = rehearsal
        let ended = CancelFlag()
        Task.detached {
            if isRehearsal { sleep(3); Shell.sh(script) } else {
                _ = Shell.admin(script, prompt: "Ferah, bakımın sistemle ilgili adımları için parolanızı bir kez istiyor.")
            }
            ended.cancel()
        }

        awaitingPassword = true
        begin(range.lowerBound)
        for (n, i) in range.enumerated() {
            var start = Date()
            if n > 0 { begin(i) }
            var status: Int32?
            while true {
                let over = ended.isCancelled
                let log = CareBatch.parse((try? String(contentsOf: log, encoding: .utf8)) ?? "")
                if awaitingPassword, log.started.contains(n) { awaitingPassword = false; start = Date() }
                status = log.ended[n]
                if status != nil || over { break }
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
            if status == nil {
                // The prompt was dismissed or the password was wrong.
                let reason = awaitingPassword ? "Parola girilmediği için atlandı" : "Tamamlanamadı"
                for j in i..<range.upperBound { finish(j, awaitingPassword ? .skipped : .failed, reason) }
                break
            }
            await hold(since: start)
            finish(i, status == 0 ? .done : .failed, status == 0 ? "Tamamlandı" : "Tamamlanamadı")
        }
        awaitingPassword = false
    }

    /// Reads the security settings again, so the results say what is true and not what was tried.
    private func checkResults() async {
        ticker = "Sonuçlar denetleniyor"
        await protection.refresh()
        guard !rehearsal else { return }
        for i in run.indices {
            guard case .securityFix(let id) = run[i].kind, run[i].state == .done else { continue }
            let on = protection.checks.first { $0.id == id }?.ok == true
            finish(i, on ? .done : .failed, on ? "Açıldı" : "Açılamadı, Sistem Ayarları'ndan açın")
        }
    }
}
