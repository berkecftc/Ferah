import SwiftUI
import AppKit

struct MenuBarView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var guardian: RealtimeGuard
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage("lastSmartCare") private var lastSmartCare: Double = 0
    @State private var ramStatus: String?
    @State private var cleaning = false
    @State private var trashBusy = false

    private let mint = Color.ferahMint
    private let sky = Color(hex: 0x7FD8FF)
    private let amber = Color(hex: 0xFFC65C)
    private let coral = Color(hex: 0xFF8A65)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            protectionCard
            HStack(alignment: .top, spacing: 10) {
                diskCard
                memoryCard
            }
            HStack(alignment: .top, spacing: 10) {
                batteryCard
                cpuCard
            }
            HStack(alignment: .top, spacing: 10) {
                networkCard
                devicesCard
            }
            Text("Günün önerisi")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.top, 8).padding(.leading, 6)
            recommendationCard
            Divider().overlay(.white.opacity(0.1)).padding(.top, 4)
            footer
        }
        .padding(12)
        .frame(width: 420)
        .background(MenuBackground())
        .foregroundStyle(.white)
        .onWindowVisibility { visible in visible ? monitor.start() : monitor.stop() }
    }

    // MARK: Header

    private var health: (word: String, color: Color) {
        let freeRatio = monitor.diskTotal > 0 ? Double(monitor.diskFree) / Double(monitor.diskTotal) : 1
        if !guardian.alerts.isEmpty || freeRatio < 0.08 || monitor.pressurePercent > 0.85 { return ("Dikkat", coral) }
        if freeRatio < 0.15 || monitor.pressurePercent > 0.65 || monitor.cpu > 0.85 { return ("Orta", amber) }
        return ("İyi", mint)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                (Text("Mac sağlığı: ").foregroundColor(.white) + Text(health.word).foregroundColor(health.color))
                    .font(.system(size: 22, weight: .bold))
                Text(monitor.chipName.isEmpty ? monitor.machineName : "\(monitor.machineName) · \(monitor.chipName)")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            DeviceBadge(tint: health.color)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: Protection

    private var protectionCard: some View {
        let alert = guardian.alerts.first
        return Tile {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: alert == nil ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(alert == nil ? mint : coral)
                    Text("Ferah Koruma").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if guardian.running {
                        Label(alert == nil ? "Korunuyor" : "\(guardian.alerts.count) uyarı", systemImage: alert == nil ? "checkmark" : "exclamationmark")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(alert == nil ? .white.opacity(0.85) : coral)
                    } else {
                        Text("Kapalı").font(.system(size: 12, weight: .medium)).foregroundStyle(amber)
                    }
                }
                if let alert {
                    Text(alert.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(alert.reason).font(.system(size: 11)).foregroundStyle(coral)
                    HStack {
                        TileAction(title: "Göster", tint: sky) {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: alert.path)])
                        }
                        TileAction(title: "Yoksay", tint: .white.opacity(0.7)) { guardian.dismiss(alert) }
                        Spacer()
                        TileAction(title: "İncele", tint: mint) { openMain(.protection) }
                    }
                } else {
                    Text(guardian.running ? "Canlı izleme açık" : "Canlı izleme kapalı")
                        .font(.system(size: 14, weight: .medium))
                    Text(guardian.lastFile.map { "Son denetlenen dosya: \($0)" } ?? "Yeni dosyalar bekleniyor")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.middle)
                }
            }
        }
    }

    // MARK: Disk & memory

    private var diskCard: some View {
        Tile {
            VStack(alignment: .leading, spacing: 6) {
                TileHeader(icon: "internaldrive.fill", title: monitor.diskName, tint: sky)
                Text("Kullanılabilir: \(Fmt.bytes(monitor.diskFree))").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                Bar(value: monitor.diskUsedFraction, tint: sky, height: 4).padding(.vertical, 2)
                HStack {
                    if let s = cleanup.quickStatus, !cleaning {
                        Text(s).font(.system(size: 11)).foregroundStyle(mint).lineLimit(1)
                    }
                    Spacer()
                    TileAction(title: cleaning ? "Temizleniyor…" : "Yer aç", tint: sky, disabled: cleaning) {
                        cleaning = true
                        Task {
                            await cleanup.quickClean()
                            monitor.refresh(full: true)
                            cleaning = false
                        }
                    }
                }
            }
        }
    }

    private var memoryCard: some View {
        let p = monitor.pressurePercent
        let tint = p > 0.8 ? coral : (p > 0.6 ? amber : sky)
        return Tile {
            VStack(alignment: .leading, spacing: 6) {
                TileHeader(icon: "memorychip.fill", title: "Bellek", tint: tint)
                Text("Bellek baskısı: \(Fmt.percent(p))").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                Bar(value: p, tint: tint, height: 4).padding(.vertical, 2)
                HStack {
                    if let ramStatus {
                        Text(ramStatus).font(.system(size: 11)).foregroundStyle(mint).lineLimit(1)
                    }
                    Spacer()
                    TileAction(title: "Boşalt", tint: sky, disabled: ramStatus == "Boşaltılıyor…") { freeMemory() }
                }
            }
        }
    }

    private func freeMemory() {
        ramStatus = "Boşaltılıyor…"
        let before = monitor.memoryUsed
        Task {
            let r = await Task.detached { Shell.admin("/usr/sbin/purge") }.value
            try? await Task.sleep(nanoseconds: 700_000_000)
            monitor.refresh(full: false)
            ramStatus = r.ok ? "\(Fmt.memory(max(0, before - monitor.memoryUsed))) boşaldı" : "İptal edildi"
        }
    }

    // MARK: Battery & CPU

    @ViewBuilder private var batteryCard: some View {
        if let b = monitor.battery {
            let tint = b.percent < 0.2 && !b.onAC ? coral : mint
            Tile {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TileHeader(icon: b.charging ? "battery.100percent.bolt" : "battery.75percent", title: "Pil", tint: tint)
                        Text(Fmt.percent(b.percent)).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                    }
                    Text(b.charging ? "Şarj oluyor" : (b.onAC ? "Prize takılı, şarj olmuyor" : remaining(b)))
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    Text([(monitor.batteryHealth ?? b.health).map { "Pil sağlığı \(Fmt.percent($0))" }, b.cycles.map { "\($0) şarj döngüsü" }]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                }
            }
        } else {
            Tile {
                VStack(alignment: .leading, spacing: 6) {
                    TileHeader(icon: "clock.fill", title: "Çalışma süresi", tint: mint)
                    Text(Fmt.duration(monitor.uptime)).font(.system(size: 14, weight: .semibold))
                    Text("Son yeniden başlatmadan beri").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                }
            }
        }
    }

    private func remaining(_ b: BatteryInfo) -> String {
        guard let m = b.minutesLeft else { return "Pille çalışıyor" }
        return "Yaklaşık \(m / 60) sa \(m % 60) dk kaldı"
    }

    private var cpuCard: some View {
        let temp = monitor.cpuTemperature
        let tempColor = (temp ?? 0) > 80 ? coral : ((temp ?? 0) > 55 ? amber : mint)
        return Tile {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TileHeader(icon: "cpu.fill", title: "İşlemci", tint: amber)
                    if let temp {
                        Text(String(format: "%.0f°C", temp)).font(.system(size: 14, weight: .semibold)).foregroundStyle(tempColor)
                    }
                }
                Text("Yük: \(Fmt.percent(monitor.cpu))").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                Sparkline(values: monitor.cpuHistory, tint: amber, maxValue: 1).frame(height: 18)
            }
        }
    }

    // MARK: Network & devices

    private var networkCard: some View {
        Tile {
            VStack(alignment: .leading, spacing: 8) {
                TileHeader(icon: "wifi", title: "Wi-Fi", tint: sky)
                VStack(alignment: .leading, spacing: 6) {
                    Label(Fmt.rate(monitor.up), systemImage: "arrow.up")
                    Label(Fmt.rate(monitor.down), systemImage: "arrow.down")
                }
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                HStack {
                    switch monitor.speedTest {
                    case .done(let d, let u):
                        Text("↓ \(SpeedTest.format(d))  ↑ \(SpeedTest.format(u))")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(mint).lineLimit(1)
                    case .failed:
                        Text("Test başarısız").font(.system(size: 11)).foregroundStyle(coral)
                    default:
                        EmptyView()
                    }
                    Spacer(minLength: 0)
                    TileAction(title: monitor.speedTest == .running ? "Ölçülüyor…" : "Hız testi", tint: sky,
                               disabled: monitor.speedTest == .running) { monitor.runSpeedTest() }
                }
            }
        }
    }

    private var devicesCard: some View {
        Tile {
            VStack(alignment: .leading, spacing: 10) {
                Text("Bağlı cihazlar").font(.system(size: 14, weight: .semibold))
                if monitor.devices.isEmpty {
                    Text("Bağlı Bluetooth cihazı yok").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                } else {
                    ForEach(monitor.devices.prefix(4)) { d in
                        HStack(spacing: 8) {
                            Image(systemName: d.symbol).font(.system(size: 13)).foregroundStyle(sky).frame(width: 20)
                            Text(d.name).font(.system(size: 13)).lineLimit(1)
                            Spacer(minLength: 0)
                            if let b = d.battery {
                                Text("%\(b)").font(.system(size: 11)).foregroundStyle(b < 20 ? coral : .white.opacity(0.6))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Recommendation

    private struct Recommendation {
        let icon: String
        let tint: Color
        let title: String
        let detail: String
        let button: String
        let action: () -> Void
    }

    private var recommendation: Recommendation {
        let freeRatio = monitor.diskTotal > 0 ? Double(monitor.diskFree) / Double(monitor.diskTotal) : 1
        if let a = guardian.alerts.first {
            return Recommendation(icon: "exclamationmark.shield.fill", tint: coral, title: "Şüpheli bir öğe bulundu",
                                  detail: "\(a.name) güvenilir bir imzaya sahip değil. Koruma modülünde inceleyin.",
                                  button: "Korumayı aç") { openMain(.protection) }
        }
        if let t = monitor.trashSize, t > 1_000_000_000 {
            return Recommendation(icon: "trash.fill", tint: coral, title: "Çöp Kutusu \(Fmt.bytes(t)) yer kaplıyor",
                                  detail: "Çöp Kutusu'nu boşaltarak bu alanı hemen geri kazanabilirsiniz.",
                                  button: trashBusy ? "Boşaltılıyor…" : "Çöp Kutusu'nu boşalt") { emptyTrash() }
        }
        if freeRatio < 0.15 {
            return Recommendation(icon: "internaldrive.fill", tint: amber, title: "Disk alanı azalıyor",
                                  detail: "Yalnızca \(Fmt.bytes(monitor.diskFree)) boş. Akıllı Bakım ile gereksiz dosyaları temizleyin.",
                                  button: "Akıllı Bakım'ı başlat") { openMain(.smartCare) }
        }
        if monitor.pressurePercent > 0.7 {
            return Recommendation(icon: "memorychip.fill", tint: amber, title: "Bellek zorlanıyor",
                                  detail: "Çok bellek kullanan uygulamaları kapatın ya da RAM'i boşaltın.",
                                  button: "Uygulamaları gör") { openMain(.performance) }
        }
        if Date().timeIntervalSince1970 - lastSmartCare > 7 * 86400 {
            return Recommendation(icon: "sparkles", tint: mint, title: "Haftalık bakım zamanı",
                                  detail: "Son bakımın üzerinden bir haftadan fazla geçti. Kısa bir taramayla Mac'inizi toparlayın.",
                                  button: "Akıllı Bakım'ı başlat") { openMain(.smartCare) }
        }
        return Recommendation(icon: "hand.wave.fill", tint: sky, title: "Ekranınızı ve klavyenizi silin",
                              detail: "Silme modu ekranı karartır ve klavyeyi kilitler; yanlışlıkla bir tuşa basma derdi olmaz.",
                              button: "Silme modunu aç") { WipeMode.start() }
    }

    private var recommendationCard: some View {
        let r = recommendation
        return Tile {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [r.tint, r.tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: r.icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                }
                .frame(width: 46, height: 46)
                .shadow(color: r.tint.opacity(0.45), radius: 8)
                VStack(alignment: .leading, spacing: 6) {
                    Text(r.title).font(.system(size: 14, weight: .semibold))
                    Text(r.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Spacer()
                        Button(action: r.action) {
                            Text(r.button)
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 16).frame(height: 30)
                                .background(Capsule().fill(.white.opacity(0.12)))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func emptyTrash() {
        let alert = NSAlert()
        alert.messageText = "Çöp Kutusu boşaltılsın mı?"
        alert.informativeText = "Çöp Kutusu'ndaki öğeler kalıcı olarak silinir. Bu işlem geri alınamaz."
        alert.addButton(withTitle: "Boşalt")
        alert.addButton(withTitle: "Vazgeç")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        trashBusy = true
        Task {
            _ = await Task.detached { FileOps.emptyTrash() }.value
            monitor.refresh(full: true)
            trashBusy = false
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            FooterIcon(symbol: "macwindow", help: "Ferah'ı aç") { openMain(nil) }
            Spacer()
            Button { openMain(nil) } label: {
                Text("Ferah'ı aç").font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)
            Spacer()
            FooterIcon(symbol: "hand.wave", help: "Silme modu") { WipeMode.start() }
            Menu {
                Button("Ayarlar…") { DockPresence.show(); NSApp.activate(ignoringOtherApps: true); openSettings() }
                Button(guardian.running ? "Canlı korumayı kapat" : "Canlı korumayı aç") {
                    if guardian.running { guardian.stop() } else { guardian.start() }
                    UserDefaults.standard.set(guardian.running, forKey: "realtimeProtection")
                }
                Button("Etkinlik İzleyici'yi aç") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                }
                Divider()
                Button("Ferah'tan çık") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 14))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 34, height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1)))
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private func openMain(_ module: Module?) {
        if let module { model.selection = module }
        DockPresence.show()
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Building blocks

private struct MenuBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0E4E5E), Color(hex: 0x123468), Color(hex: 0x0B1B3A)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color.ferahMint.opacity(0.28), .clear], center: .topTrailing, startRadius: 10, endRadius: 320)
            RadialGradient(colors: [Color(hex: 0x5B7CFF).opacity(0.25), .clear], center: .bottomLeading, startRadius: 10, endRadius: 360)
            ParticleField(count: 26)
        }
    }
}

private struct Tile<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }
}

private struct TileHeader: View {
    let icon: String
    let title: String
    let tint: Color
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 14)).foregroundStyle(tint).frame(width: 20)
            Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

private struct TileAction: View {
    let title: String
    let tint: Color
    var disabled = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .opacity(hover ? 1 : 0.88)
                .underline(hover)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .onHover { hover = $0 }
    }
}

private struct FooterIcon: View {
    let symbol: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14))
                .frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// A small glowing laptop tile used as the health badge.
private struct DeviceBadge: View {
    let tint: Color
    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(0.25)).frame(width: 70, height: 70).blur(radius: 14)
            Image(systemName: "laptopcomputer")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(LinearGradient(colors: [.white, tint], startPoint: .top, endPoint: .bottom))
                .shadow(color: tint.opacity(0.6), radius: 10)
        }
        .frame(width: 76, height: 60)
    }
}
