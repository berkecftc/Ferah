import SwiftUI
import AppKit

struct ProtectionView: View {
    @EnvironmentObject var engine: ProtectionEngine
    private let module = Module.protection

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Mac'inizi güvende tutun",
                        detail: "Ferah, macOS güvenlik ayarlarınızı denetler, arka planda çalışan başlangıç öğelerinin kod imzalarını doğrular ve tarayıcılarınızdaki gizlilik izlerini bulur.",
                        features: [
                            Feature(icon: "lock.shield", title: "Güvenlik durumu", detail: "SIP, Gatekeeper, FileVault, Güvenlik Duvarı ve XProtect."),
                            Feature(icon: "checkmark.seal", title: "İmza doğrulaması", detail: "İmzasız, doğrulanmamış ya da programı silinmiş başlangıç öğelerini bulur."),
                            Feature(icon: "hand.raised", title: "Gizlilik", detail: "Gezinme geçmişi, çerezler ve son kullanılan öğeler."),
                        ]) {
                Task { await engine.scan() }
            }
        case .scanning, .working:
            ScanningView(module: module, title: "Mac'iniz taranıyor…", status: engine.status, progress: engine.progress)
        case .results, .done:
            ProtectionResults()
        }
    }
}

struct ProtectionResults: View {
    @EnvironmentObject var engine: ProtectionEngine
    private let tint = Module.protection.tint

    var body: some View {
        ReviewShell(module: .protection,
                    title: engine.issueCount == 0 ? "Sorun bulunamadı" : "\(engine.issueCount) sorun bulundu",
                    subtitle: "Son tarama: \(Fmt.relative(engine.lastScan)) · \(engine.launchEntries.count) başlangıç öğesi denetlendi",
                    onBack: { engine.reset() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let m = engine.message {
                        HStack {
                            Image(systemName: "info.circle")
                            Text(m).font(.system(size: 12))
                            Spacer()
                            Button { engine.message = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.15)))
                    }

                    section("Güvenlik durumu", icon: "lock.shield")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], spacing: 10) {
                        ForEach(engine.checks) { c in checkCard(c) }
                    }

                    section("Başlangıç öğeleri", icon: "checkmark.seal")
                    if engine.threats.isEmpty {
                        GlassCard {
                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.seal.fill").font(.system(size: 24)).foregroundStyle(tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Başlangıç öğelerinin hepsi güvenilir").font(.system(size: 13, weight: .semibold))
                                    Text("Arka planda çalışan programların tümü geçerli bir geliştirici imzası taşıyor.")
                                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                                }
                                Spacer()
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            ForEach(engine.threats) { e in threatRow(e) }
                        }
                    }

                    section("Gizlilik", icon: "hand.raised")
                    VStack(spacing: 6) {
                        ForEach(engine.privacy) { p in privacyRow(p) }
                    }
                    HStack {
                        Spacer()
                        PillButton(title: "Gizlilik izlerini temizle", tint: tint,
                                   disabled: engine.busy || !engine.privacy.contains(where: \.selected)) {
                            guard Confirm.ask("Gizlilik izleri silinsin mi?",
                                              "Seçilen geçmiş ve çerezler kalıcı olarak silinir; sitelerden çıkış yapılır. Bu işlem geri alınamaz.",
                                              button: "Temizle") else { return }
                            Task { await engine.cleanPrivacy() }
                        }
                    }
                }
                .padding(.bottom, 10)
            }
        } footer: {
            Text("Tüm taramalar bu Mac üzerinde yapılır; hiçbir dosyanız dışarı gönderilmez.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            Spacer()
            GhostButton(title: "Yeniden tara", icon: "arrow.clockwise") { Task { await engine.scan() } }
        }
    }

    private func section(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon).font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.9))
    }

    private func checkCard(_ c: SecurityCheck) -> some View {
        let color: Color = c.ok == true ? tint : (c.ok == false ? Color(hex: 0xFF8A65) : .gray)
        return GlassCard(padding: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: c.ok == true ? "checkmark.circle.fill" : (c.ok == false ? "exclamationmark.triangle.fill" : "questionmark.circle"))
                    .font(.system(size: 18)).foregroundStyle(color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.title).font(.system(size: 12, weight: .semibold))
                    Text(c.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    if c.ok == false, let s = c.settingsURL, let url = URL(string: s) {
                        Button("Ayarları aç") { NSWorkspace.shared.open(url) }
                            .buttonStyle(.link).font(.system(size: 11))
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func threatRow(_ e: LaunchEntry) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.octagon.fill").font(.system(size: 20)).foregroundStyle(Color(hex: 0xFF8A65))
            VStack(alignment: .leading, spacing: 2) {
                Text(e.displayName).font(.system(size: 13, weight: .semibold))
                Text("\(e.signature.label) · \(e.scope.rawValue)").font(.system(size: 11)).foregroundStyle(Color(hex: 0xFFB199))
                Text(e.program ?? e.plist.path).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            GhostButton(title: "Göster", small: true) { NSWorkspace.shared.activateFileViewerSelecting([e.plist]) }
            GhostButton(title: "Kaldır", icon: "trash", small: true) {
                guard Confirm.ask("“\(e.displayName)” kaldırılsın mı?",
                                  "Başlangıç öğesi durdurulur ve dosyası Çöp Kutusu'na taşınır.",
                                  button: "Kaldır") else { return }
                Task { await engine.remove(e) }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xFF8A65).opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: 0xFF8A65).opacity(0.25)))
    }

    private func privacyRow(_ p: PrivacyItem) -> some View {
        let running = engine.isAppRunning(p.appBundleID)
        return HStack(spacing: 12) {
            CheckBox(isOn: p.selected, tint: tint) { engine.togglePrivacy(p.id) }
            Image(systemName: p.icon).foregroundStyle(tint).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title).font(.system(size: 13, weight: .medium))
                Text(running ? "Temizlemek için önce tarayıcıyı kapatın." : p.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(running ? Color(hex: 0xFFB199) : .white.opacity(0.55))
            }
            Spacer()
            if p.size > 0 { Text(Fmt.bytes(p.size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7)) }
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(RowBackground())
        .opacity(running ? 0.6 : 1)
    }
}
