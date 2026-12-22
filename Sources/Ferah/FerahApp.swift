import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { DockPresence.start() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { DockPresence.reopen() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var selection: Module = .smartCare

    let cleanup = CleanupEngine()
    let protection = ProtectionEngine()
    let performance = PerformanceEngine()
    let apps = AppsEngine()
    let clutter = ClutterEngine()
    let lens = SpaceLensEngine()
    let monitor = SystemMonitor()
    let guardian = RealtimeGuard()
    let access = AccessModel()
    lazy var smartCare = SmartCareSession(cleanup: cleanup, protection: protection, performance: performance, apps: apps)

    init() {
        if UserDefaults.standard.object(forKey: "realtimeProtection") as? Bool ?? true { guardian.start() }
        #if DEBUG
        if ProcessInfo.processInfo.environment["FERAH_REHEARSE"] != nil { smartCare.rehearse() }
        #endif
    }
}

extension View {
    func injectEngines(_ model: AppModel) -> some View {
        self
            .environmentObject(model)
            .environmentObject(model.cleanup)
            .environmentObject(model.protection)
            .environmentObject(model.performance)
            .environmentObject(model.apps)
            .environmentObject(model.clutter)
            .environmentObject(model.lens)
            .environmentObject(model.monitor)
            .environmentObject(model.guardian)
            .environmentObject(model.access)
            .environmentObject(model.smartCare)
    }
}

@main
struct FerahApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel()
    @AppStorage("showMenuBar") private var showMenuBar = true

    var body: some Scene {
        Window("Ferah", id: "main") {
            MainView()
                .injectEngines(model)
                .modifier(WindowOpenerCapture())
                .frame(minWidth: 1020, minHeight: 680)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Modüller") {
                ForEach(Array(Module.allCases.enumerated()), id: \.element) { index, module in
                    Button(module.title) { model.selection = module }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }

        MenuBarExtra(isInserted: $showMenuBar) {
            MenuBarView()
                .injectEngines(model)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarIcon()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .injectEngines(model)
                .preferredColorScheme(.dark)
        }
    }
}
