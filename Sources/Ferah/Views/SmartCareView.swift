import SwiftUI

struct SmartCareView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var performance: PerformanceEngine
    @EnvironmentObject var apps: AppsEngine
    @State private var phase: Phase = .idle
    @State private var step = 0
    @State private var freed: Int64 = 0
    @AppStorage("lastSmartCare") private var lastSmartCare: Double = 0
    private let module = Module.smartCare

    private let steps = ["Gereksiz dosyalar aranıyor", "Güvenlik denetleniyor", "Performans inceleniyor", "Uygulamalar denetleniyor"]

    var body: some View {
        switch phase {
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
                Task { await runScan() }
            }
        case .scanning:
            ScanningView(module: module, title: steps[min(step, steps.count - 1)] + "…",
                         status: "Adım \(min(step + 1, steps.count)) / \(steps.count)",
                         progress: Double(step) / Double(steps.count))
        case .working:
            ScanningView(module: module, title: "Bakım uygulanıyor…")
        case .done:
            DoneView(module: module, title: "Bakım tamamlandı",
                     subtitle: "\(Fmt.bytes(freed)) gereksiz dosya temizlendi ve Hızlı Bakış önbelleği yenilendi.") {
                phase = .idle
            }
        case .results:
            results
        }
    }

    private func runScan() async {
        phase = .scanning
        step = 0
        await cleanup.scan()
        step = 1
        await protection.scan()
        step = 2
        await performance.scan()
        step = 3
        await apps.scan()
        step = 4
        phase = .results
    }

    private func runCare() async {
        phase = .working
        // Only the conservative parts: default junk selection and a password-free maintenance task.
        await cleanup.clean()
        freed = cleanup.lastFreed
        await Task.detached { Shell.sh("/usr/bin/qlmanage -r cache >/dev/null 2>&1") }.value
        cleanup.reset()
        lastSmartCare = Date().timeIntervalSince1970
        phase = .done
    }

    private var results: some View {
        ReviewShell(module: module,
                    title: "Taramanın sonuçları hazır",
                    subtitle: "Ayrıntılar için bir karta tıklayın. “Çalıştır” yalnızca güvenle yapılabilecek adımları uygular.",
                    onBack: { phase = .idle }) {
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
            PillButton(title: "Çalıştır", tint: module.tint) { Task { await runCare() } }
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
