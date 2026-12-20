import SwiftUI
import AppKit

struct PerformanceView: View {
    @EnvironmentObject var engine: PerformanceEngine
    private let module = Module.performance

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Mac'inizi hızlandırın",
                        detail: "Bakım görevleriyle sistemi tazeleyin, açılışta gereksiz yere başlayan programları kapatın ve Mac'inizi yavaşlatan uygulamaları bulun.",
                        features: [
                            Feature(icon: "wrench.and.screwdriver", title: "Bakım görevleri", detail: "RAM boşaltma, DNS, Spotlight, Hızlı Bakış ve daha fazlası."),
                            Feature(icon: "power", title: "Başlangıç öğeleri", detail: "Mac açılınca kendiliğinden başlayan programları açın ya da kapatın."),
                            Feature(icon: "flame", title: "En çok kaynak kullananlar", detail: "İşlemciyi ve belleği en çok yoran uygulamalar."),
                        ]) {
                Task { await engine.scan() }
            }
        case .scanning:
            ScanningView(module: module, title: "Sistem taranıyor…")
        case .working:
            ScanningView(module: module, title: "Bakım görevleri çalışıyor…", status: "Yönetici parolası istenebilir")
        case .done:
            DoneView(module: module,
                     title: "Bakım görevleri tamamlandı",
                     subtitle: engine.runLog.map { "\($0.1 ? "✓" : "✕") \($0.0)" }.joined(separator: "   ")) {
                engine.phase = .results
            }
        case .results:
            PerformanceResults()
        }
    }
}

struct PerformanceResults: View {
    enum Tab: String { case tasks, agents, heavy }
    @EnvironmentObject var engine: PerformanceEngine
    @EnvironmentObject var monitor: SystemMonitor
    @SceneStorage("performance.tab") private var tab: Tab = .tasks
    private let tint = Module.performance.tint

    var body: some View {
        ReviewShell(module: .performance,
                    title: "Performans",
                    subtitle: "\(engine.tasks.count) bakım görevi · \(engine.launchEntries.count) başlangıç öğesi",
                    onBack: { engine.reset() }) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    gauge("İşlemci", value: monitor.cpu, detail: Fmt.percent(monitor.cpu), spark: monitor.cpuHistory)
                    gauge("Bellek", value: monitor.memoryFraction,
                          detail: "\(Fmt.memory(monitor.memoryUsed)) / \(Fmt.memory(monitor.memoryTotal))", spark: nil)
                    gauge("Disk", value: monitor.diskUsedFraction, detail: "\(Fmt.bytes(monitor.diskFree)) boş", spark: nil)
                }
                TabChips(items: [(Tab.tasks, "Bakım görevleri"), (.agents, "Başlangıç öğeleri"), (.heavy, "En çok kaynak kullananlar")],
                         selection: $tab, tint: tint)
                if let m = engine.message {
                    Text(m).font(.system(size: 12)).foregroundStyle(tint)
                }
                Group {
                    switch tab {
                    case .tasks: tasksList
                    case .agents: agentsList
                    case .heavy: heavyList
                    }
                }
                .frame(maxHeight: .infinity)
            }
        } footer: {
            if tab == .tasks {
                Text("\(engine.selectedTasks.count) görev seçildi").font(.system(size: 13, weight: .semibold))
                Spacer()
                PillButton(title: "Çalıştır", tint: tint, disabled: engine.selectedTasks.isEmpty || engine.busy) {
                    Task { await engine.runSelectedTasks() }
                }
            } else if tab == .agents {
                Button("Oturum Açma Öğeleri ayarlarını aç") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                }
                .buttonStyle(.link)
                Spacer()
            } else {
                Spacer()
                GhostButton(title: "Yenile", icon: "arrow.clockwise") { Task { await engine.refreshProcesses() } }
            }
        }
        .onWindowVisibility { visible in visible ? monitor.start() : monitor.stop() }
    }

    private func gauge(_ title: String, value: Double, detail: String, spark: [Double]?) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(Fmt.percent(value)).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit()
                }
                if let spark {
                    Sparkline(values: spark, tint: tint, maxValue: 1).frame(height: 22)
                } else {
                    Bar(value: value, tint: tint).padding(.vertical, 8)
                }
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var tasksList: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(engine.tasks) { t in
                    HStack(spacing: 12) {
                        CheckBox(isOn: engine.selectedTasks.contains(t.id), tint: tint) { engine.toggleTask(t.id) }
                        Image(systemName: t.icon).font(.system(size: 16)).foregroundStyle(tint).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(t.title).font(.system(size: 13, weight: .semibold))
                                if t.recommended { tag("Önerilen", tint) }
                                if t.admin { tag("Parola gerekir", .white.opacity(0.5)) }
                            }
                            Text(t.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 56)
                    .background(RowBackground())
                    .contentShape(Rectangle())
                    .onTapGesture { engine.toggleTask(t.id) }
                }
            }
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }

    private var agentsList: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if engine.launchEntries.isEmpty {
                    EmptyHint(symbol: "power", text: "Başlangıç öğesi bulunamadı.")
                }
                ForEach(engine.launchEntries) { e in
                    HStack(spacing: 12) {
                        Circle().fill(e.disabled ? Color.gray : (e.running ? tint : tint.opacity(0.4))).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.displayName).font(.system(size: 13, weight: .medium))
                            Text("\(e.scope.rawValue) · \(e.label)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                                .lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(e.disabled ? "Kapalı" : (e.running ? "Çalışıyor" : "Açık"))
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        Toggle("", isOn: Binding(get: { !e.disabled }, set: { v in Task { await engine.setEnabled(e, v) } }))
                            .toggleStyle(.switch).labelsHidden().controlSize(.small).tint(tint)
                            .disabled(engine.busy)
                        Menu {
                            Button("Finder'da Göster") { NSWorkspace.shared.activateFileViewerSelecting([e.plist]) }
                            Button("Kaldır (Çöp Kutusu'na taşı)", role: .destructive) { Task { await engine.remove(e) } }
                        } label: { Image(systemName: "ellipsis.circle") }
                            .menuStyle(.borderlessButton).frame(width: 28)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(RowBackground())
                }
            }
        }
    }

    private var heavyList: some View {
        HStack(alignment: .top, spacing: 12) {
            processColumn("İşlemci", engine.heavyCPU) { "\(String(format: "%.1f", $0.cpu))%" }
            processColumn("Bellek", engine.heavyMemory) { Fmt.memory($0.memory) }
        }
    }

    private func processColumn(_ title: String, _ list: [ProcessUsage], value: @escaping (ProcessUsage) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(list) { p in
                        let app = NSRunningApplication(processIdentifier: p.pid)
                        HStack(spacing: 10) {
                            if let icon = app?.icon {
                                Image(nsImage: icon).resizable().frame(width: 22, height: 22)
                            } else {
                                Image(systemName: "gearshape").frame(width: 22, height: 22).foregroundStyle(.white.opacity(0.5))
                            }
                            Text(app?.localizedName ?? p.name).font(.system(size: 12)).lineLimit(1)
                            Spacer()
                            Text(value(p)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                            if p.user == NSUserName() {
                                Button { Task { await engine.quit(p) } } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.4))
                                }
                                .buttonStyle(.plain).help("Çık")
                            }
                        }
                        .padding(.horizontal, 10).frame(height: 36)
                        .background(RowBackground())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
