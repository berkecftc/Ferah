import SwiftUI

struct SmartCareView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var performance: PerformanceEngine
    @EnvironmentObject var apps: AppsEngine
    @EnvironmentObject var session: SmartCareSession
    private let module = Module.smartCare
    private var steps: [String] { SmartCareSession.steps }

    var body: some View {
        switch session.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Mac'inize tek tıkla bakım yapın",
                        detail: "Akıllı Bakım temizlik, koruma, performans ve uygulama denetimlerini tek bir taramada birleştirir. Sonra güvenli olanları tek tıkla uygular.",
                        features: [
                            Feature(icon: Module.cleanup.icon, title: "Temizlik", detail: "Önbellek, günlük ve geçici dosyalar."),
                            Feature(icon: Module.protection.icon, title: "Koruma", detail: "Güvenlik ayarları ve şüpheli başlangıç öğeleri."),
                            Feature(icon: Module.performance.icon, title: "Performans", detail: "Bakım önerileri ve Mac'i yavaşlatan uygulamalar."),
                            Feature(icon: Module.applications.icon, title: "Uygulamalar", detail: "Yüklenmeyi bekleyen güncellemeler."),
                        ]) {
                session.startScan()
            }
        case .scanning:
            ScanningView(module: module, title: steps[min(session.step, steps.count - 1)] + "…",
                         status: "Adım \(min(session.step + 1, steps.count)) / \(steps.count)",
                         progress: Double(session.step) / Double(steps.count))
        case .working:
            ScanningView(module: module, title: "Bakım uygulanıyor…")
        case .done:
            DoneView(module: module, title: "Bakım tamamlandı",
                     subtitle: "\(Fmt.bytes(session.freed)) gereksiz dosya temizlendi ve Hızlı Bakış önbelleği yenilendi.") {
                session.reset()
            }
        case .results:
            results
        }
    }

    private var results: some View {
        ReviewShell(module: module,
                    title: "Taramanın sonuçları hazır",
                    subtitle: "Ayrıntılar için bir karta tıklayın. “Çalıştır” yalnızca güvenle yapılabilecek adımları uygular.",
                    onBack: { session.reset() }) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                card(.cleanup, value: Fmt.bytes(cleanup.totalSelected), label: "temizlenecek gereksiz dosya",
                     detail: "\(cleanup.categories.count) kategori, \(cleanup.selectedCount) öğe")
                card(.protection, value: protection.issueCount == 0 ? "Güvende" : "\(protection.issueCount) konu",
                     label: protection.issueCount == 0 ? "sorun bulunamadı" : "sorun bulundu",
                     detail: "\(protection.launchEntries.count) başlangıç öğesi denetlendi")
                card(.performance, value: "\(performance.selectedTasks.count) görev", label: "bakım önerisi",
                     detail: performance.heavyCPU.first.map { "En çok işlemci kullanan: \($0.name)" } ?? "Kaynakları zorlayan uygulama yok")
                card(.applications, value: apps.updates.isEmpty ? "Güncel" : "\(apps.updates.count) güncelleme",
                     label: apps.updates.isEmpty ? "tüm uygulamalar güncel" : "yüklenmeyi bekliyor",
                     detail: "\(apps.apps.count) uygulama, \(apps.orphans.count) olası kalıntı")
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } footer: {
            Spacer()
            PillButton(title: "Çalıştır", tint: module.tint) { session.startCare() }
            Spacer()
        }
    }

    private func card(_ m: Module, value: String, label: String, detail: String) -> some View {
        Button { model.selection = m } label: {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [m.tint, m.tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: m.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                }
                .frame(width: 54, height: 54)
                .shadow(color: m.tint.opacity(0.45), radius: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.title.uppercased(with: Locale(identifier: "tr"))).font(.system(size: 10, weight: .bold)).kerning(1.2).foregroundStyle(m.tint)
                    Text(value).font(.system(size: 24, weight: .bold, design: .rounded))
                    Text(label).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).padding(.top, 4)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.35))
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.09)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Smart Care's progress and results. Kept on the app model, not in the view, so leaving the
/// module to look at a card's details and coming back shows the same results instead of a new scan.
@MainActor
final class SmartCareSession: ObservableObject {
    static let steps = ["Gereksiz dosyalar aranıyor", "Güvenlik denetleniyor", "Performans inceleniyor", "Uygulamalar denetleniyor"]

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var step = 0
    @Published private(set) var freed: Int64 = 0

    private let cleanup: CleanupEngine
    private let protection: ProtectionEngine
    private let performance: PerformanceEngine
    private let apps: AppsEngine

    init(cleanup: CleanupEngine, protection: ProtectionEngine, performance: PerformanceEngine, apps: AppsEngine) {
        self.cleanup = cleanup
        self.protection = protection
        self.performance = performance
        self.apps = apps
    }

    func startScan() {
        guard phase != .scanning, phase != .working else { return }
        Task { await scan() }
    }

    func startCare() {
        guard phase == .results else { return }
        Task { await care() }
    }

    func reset() { phase = .idle; step = 0 }

    private func scan() async {
        phase = .scanning
        step = 0
        await cleanup.scan()
        // One-click care never deletes anything permanently that the user may still want back.
        cleanup.setCategory("trash", selected: false)
        step = 1
        await protection.scan()
        step = 2
        await performance.scan()
        step = 3
        await apps.scan()
        step = 4
        phase = .results
    }

    private func care() async {
        phase = .working
        // Only the conservative parts: default junk selection and a password-free maintenance task.
        await cleanup.clean()
        freed = cleanup.lastFreed
        await Task.detached { Shell.sh("/usr/bin/qlmanage -r cache >/dev/null 2>&1") }.value
        cleanup.reset()
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastSmartCare")
        phase = .done
    }
}
