import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var access: AccessModel

    var body: some View {
        ZStack {
            ModuleBackground(module: model.selection)
            HStack(spacing: 0) {
                Sidebar()
                    .frame(width: 232)
                ZStack {
                    content
                        .id(model.selection)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }
                .animation(.easeInOut(duration: 0.25), value: model.selection)
            }
        }
        .background(Color.ferahBase)
        .ignoresSafeArea()
        .sheet(isPresented: $access.showGuide, onDismiss: access.guideClosed) { AccessGuide().environmentObject(access) }
    }

    @ViewBuilder private var content: some View {
        switch model.selection {
        case .smartCare: SmartCareView()
        case .cleanup: CleanupView()
        case .protection: ProtectionView()
        case .performance: PerformanceView()
        case .applications: ApplicationsView()
        case .clutter: ClutterView()
        case .spaceLens: SpaceLensView()
        case .wipe: WipeModeView()
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var apps: AppsEngine
    @EnvironmentObject var clutter: ClutterEngine
    @State private var volume = FileOps.volumeInfo()

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ferah").font(.system(size: 15, weight: .bold))
                    Text("Mac bakım uygulaması").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 50)
            .padding(.bottom, 18)

            // Scrolls when a short window can't fit every module.
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Module.allCases) { m in
                        if let section = m.section {
                            Text(section)
                                .font(.system(size: 10, weight: .bold)).kerning(1.2)
                                .foregroundStyle(.white.opacity(0.38))
                                .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 4)
                        }
                        SidebarRow(module: m, selected: model.selection == m, badge: badge(for: m)) {
                            model.selection = m
                        }
                    }
                }
            }
            .scrollIndicators(.never)

            AccessCard()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "internaldrive").foregroundStyle(.white.opacity(0.6))
                    Text(volume.name).font(.system(size: 11, weight: .semibold))
                    Spacer()
                }
                Bar(value: volume.total > 0 ? Double(volume.total - volume.free) / Double(volume.total) : 0,
                    tint: .ferahMint, height: 5)
                Text("\(Fmt.bytes(volume.free)) boş · \(Fmt.bytes(volume.total))")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)))
            .padding(10)
            .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { _ in
                volume = FileOps.volumeInfo()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.22))
        .overlay(alignment: .trailing) { Rectangle().fill(.white.opacity(0.08)).frame(width: 1) }
    }

    private func badge(for m: Module) -> String? {
        switch m {
        case .cleanup: return cleanup.phase == .results && cleanup.totalFound > 0 ? Fmt.bytes(cleanup.totalFound) : nil
        case .protection: return protection.phase == .results && protection.issueCount > 0 ? "\(protection.issueCount)" : nil
        case .applications: return apps.updates.isEmpty ? nil : "\(apps.updates.count)"
        case .clutter: return clutter.phase == .results && !clutter.large.isEmpty ? "\(clutter.large.count)" : nil
        default: return nil
        }
    }
}

struct SidebarRow: View {
    let module: Module
    let selected: Bool
    let badge: String?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [module.tint, module.tint.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                    Image(systemName: module.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 26, height: 26)
                Text(module.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(module.tint.opacity(0.22)))
                        .foregroundStyle(module.tint)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(selected ? 0.16 : (hover ? 0.07 : 0)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}
