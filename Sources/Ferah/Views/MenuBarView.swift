import SwiftUI
import AppKit

struct MenuBarView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var cleanup: CleanupEngine
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var ramStatus: String?
    @State private var trashBusy = false
    @State private var cleaning = false

    private let mint = Color.ferahMint
    private let amber = Color(hex: 0xFFBE4D)
    private let coral = Color(hex: 0xFF8A65)

    var body: some View {
        VStack(spacing: 10) {
            header
            healthBanner
            HStack(spacing: 10) {
                diskCard
                memoryCard
            }
            HStack(spacing: 10) {
                cpuCard
                if let b = monitor.battery { batteryCard(b) } else { uptimeCard }
            }
            networkCard
            trashCard
            footer
        }
        .padding(12)
        .frame(width: 392)
        .background(
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0F2C33), Color(hex: 0x0A161D)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [mint.opacity(0.18), .clear], center: .topTrailing, startRadius: 5, endRadius: 300)
            }
        )
        .foregroundStyle(.white)
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text("Ferah").font(.system(size: 14, weight: .bold))
                Text("Açık kalma süresi \(Fmt.duration(monitor.uptime))").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Menu {
                Button("Ferah'ı Aç") { openMain(nil) }
                Button("Ayarlar…") { NSApp.activate(ignoringOtherApps: true); openSettings() }
                Divider()
                Button("Etkinlik İzleyici") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")) }
                Divider()
                Button("Ferah'tan Çık") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 26)
        }
        .padding(.horizontal, 4)
    }

    private var health: (title: String, detail: String, color: Color, icon: String) {
        let freeRatio = monitor.diskTotal > 0 ? Double(monitor.diskFree) / Double(monitor.diskTotal) : 1
        if freeRatio < 0.08 {
            return ("Disk dolmak üzere", "Yalnızca \(Fmt.bytes(monitor.diskFree)) boş alan kaldı.", coral, "exclamationmark.triangle.fill")
        }
        if monitor.memoryPressure >= 4 {
            return ("Bellek baskısı yüksek", "Bazı uygulamaları kapatmayı ya da RAM'i boşaltmayı deneyin.", coral, "memorychip")
        }
        if monitor.memoryPressure >= 2 || freeRatio < 0.15 || monitor.cpu > 0.85 {
            return ("Biraz bakım iyi gelir", "Kaynak kullanımı normalin üzerinde.", amber, "wind")
        }
        return ("Mac'iniz iyi durumda", "Disk, bellek ve işlemci rahat görünüyor.", mint, "checkmark.seal.fill")
    }

    private var healthBanner: some View {
        let h = health
        return Button { openMain(.smartCare) } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(h.color.opacity(0.2))
                    Image(systemName: h.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(h.color)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(h.title).font(.system(size: 13, weight: .semibold))
                    Text(h.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(h.color.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(h.color.opacity(0.25)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var diskCard: some View {
        MiniCard(title: monitor.diskName, icon: "internaldrive", tint: mint) {
            HStack(alignment: .center, spacing: 10) {
                ProgressRing(progress: monitor.diskUsedFraction, tint: mint, size: 46, lineWidth: 6, showLabel: false)
                    .overlay(Text(Fmt.percent(monitor.diskUsedFraction)).font(.system(size: 10, weight: .bold)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(Fmt.bytes(monitor.diskFree)).font(.system(size: 14, weight: .bold)).monospacedDigit()
                    Text("boş alan").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
            }
        } action: {
            MiniAction(title: cleaning ? "Temizleniyor…" : (cleanup.quickStatus ?? "Hızlı temizlik"), tint: mint, disabled: cleaning) {
                cleaning = true
                Task {
                    await cleanup.quickClean()
                    monitor.refresh(full: true)
                    cleaning = false
                }
            }
        }
    }

    private var memoryCard: some View {
        let pressure = monitor.memoryPressure >= 4 ? "Yüksek" : (monitor.memoryPressure >= 2 ? "Orta" : "Normal")
        let color = monitor.memoryPressure >= 4 ? coral : (monitor.memoryPressure >= 2 ? amber : Color(hex: 0x5CC8FF))
        return MiniCard(title: "Bellek", icon: "memorychip", tint: color) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.percent(monitor.memoryFraction)).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    Spacer()
                    Text("Baskı: \(pressure)").font(.system(size: 10)).foregroundStyle(color)
                }
                Bar(value: monitor.memoryFraction, tint: color, height: 5)
                Text("\(Fmt.bytes(monitor.memoryUsed)) / \(Fmt.bytes(monitor.memoryTotal))")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
        } action: {
            MiniAction(title: ramStatus ?? "RAM'i boşalt", tint: color, disabled: ramStatus == "Boşaltılıyor…") {
                ramStatus = "Boşaltılıyor…"
                let before = monitor.memoryUsed
                Task {
                    let r = await Task.detached { Shell.admin("/usr/sbin/purge") }.value
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    monitor.refresh(full: false)
                    let gained = max(0, before - monitor.memoryUsed)
                    ramStatus = r.ok ? "\(Fmt.bytes(gained)) boşaldı" : "İptal edildi"
                }
            }
        }
    }

    private var cpuCard: some View {
        let top = monitor.topProcesses.first
        return MiniCard(title: "İşlemci", icon: "cpu", tint: amber) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.percent(monitor.cpu)).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    Spacer()
                }
                Sparkline(values: monitor.cpuHistory, tint: amber, maxValue: 1).frame(height: 24)
                Text(top.map { "En yoğun: \(NSRunningApplication(processIdentifier: $0.pid)?.localizedName ?? $0.name)" } ?? " ")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
        } action: {
            MiniAction(title: "Yoğun tüketiciler", tint: amber) { openMain(.performance) }
        }
    }

    private func batteryCard(_ b: BatteryInfo) -> some View {
        let color = b.percent < 0.2 && !b.onAC ? coral : Color(hex: 0x5BE38F)
        return MiniCard(title: "Pil", icon: b.charging ? "battery.100.bolt" : "battery.75", tint: color) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.percent(b.percent)).font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    Spacer()
                    Text(b.charging ? "Şarj oluyor" : (b.onAC ? "Prize takılı" : b.minutesLeft.map { "\($0 / 60) sa \($0 % 60) dk" } ?? "Pilde"))
                        .font(.system(size: 10)).foregroundStyle(color)
                }
                Bar(value: b.percent, tint: color, height: 5)
                Text([b.health.map { "Sağlık \(Fmt.percent($0))" }, b.cycles.map { "\($0) döngü" },
                      b.temperature.map { String(format: "%.0f°C", $0) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
        } action: {
            MiniAction(title: "Pil ayarları", tint: color) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
            }
        }
    }

    private var uptimeCard: some View {
        MiniCard(title: "Sistem", icon: "desktopcomputer", tint: Color(hex: 0x5BE38F)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Fmt.duration(monitor.uptime)).font(.system(size: 18, weight: .bold, design: .rounded))
                Text("açık kalma süresi").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                Text("Takas: \(Fmt.bytes(monitor.swapUsed))").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
        } action: {
            MiniAction(title: "Bakım görevleri", tint: Color(hex: 0x5BE38F)) { openMain(.performance) }
        }
    }

    private var networkCard: some View {
        let blue = Color(hex: 0x5CC8FF)
        let violet = Color(hex: 0xA48BFF)
        let top = max(monitor.downHistory.max() ?? 1, monitor.upHistory.max() ?? 1, 1024)
        return GlassCard(padding: 12, radius: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Ağ", systemImage: "wifi").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(monitor.ipAddress).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
                }
                HStack(spacing: 14) {
                    speed("arrow.down", monitor.down, blue)
                    speed("arrow.up", monitor.up, violet)
                    ZStack {
                        Sparkline(values: monitor.downHistory, tint: blue, maxValue: top)
                        Sparkline(values: monitor.upHistory, tint: violet, maxValue: top)
                    }
                    .frame(height: 30)
                }
            }
        }
    }

    private func speed(_ icon: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
            Text(Fmt.rate(value)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        .frame(width: 96, alignment: .leading)
    }

    private var trashCard: some View {
        GlassCard(padding: 12, radius: 14) {
            HStack(spacing: 10) {
                Image(systemName: "trash").font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Çöp Kutusu").font(.system(size: 12, weight: .semibold))
                    Text(monitor.trashSize.map { $0 == 0 ? "Boş" : Fmt.bytes($0) } ?? "Boyut için Tam Disk Erişimi gerekir")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                MiniAction(title: trashBusy ? "Boşaltılıyor…" : "Boşalt", tint: coral, disabled: trashBusy || monitor.trashSize == 0) {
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
                .frame(width: 110)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button { openMain(nil) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "macwindow")
                    Text("Ferah'ı Aç")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.black.opacity(0.8))
                .frame(maxWidth: .infinity).frame(height: 32)
                .background(Capsule().fill(mint))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func openMain(_ module: Module?) {
        if let module { model.selection = module }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct MiniCard<Content: View, Action: View>: View {
    let title: String
    let icon: String
    let tint: Color
    @ViewBuilder var content: Content
    @ViewBuilder var action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Spacer()
            }
            content.frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            action
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }
}

struct MiniAction: View {
    let title: String
    let tint: Color
    var disabled = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity).frame(height: 26)
                .background(Capsule().fill(tint.opacity(hover ? 0.24 : 0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
        .onHover { hover = $0 }
    }
}
