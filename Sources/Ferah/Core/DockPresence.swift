import AppKit
import SwiftUI

/// Keeps the Dock icon only while a Ferah window is open.
/// Closing the last window leaves the app running in the menu bar.
@MainActor
enum DockPresence {
    private static var started = false
    private static var openMainWindow: (() -> Void)?

    /// Keeps SwiftUI's window action, so the app delegate can reopen the main window.
    static func remember(_ openWindow: OpenWindowAction) {
        openMainWindow = { openWindow(id: "main") }
    }

    /// Opened again from Finder, Launchpad, Spotlight or the Dock. Returns false when handled here.
    static func reopen() -> Bool {
        guard let openMainWindow, !hasOpenWindow(except: nil) else { return true }
        show()
        openMainWindow()
        NSApp.activate(ignoringOtherApps: true)
        return false
    }

    static func start() {
        guard !started else { return }
        started = true
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            let closing = note.object as? NSWindow
            // The window still counts as visible while it is closing, so look again on the next turn.
            DispatchQueue.main.async { MainActor.assumeIsolated { hideIfNoWindows(except: closing) } }
        }
        // Covers windows opened from Finder, Launchpad or Spotlight.
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated { if let window, isAppWindow(window) { show() } }
        }
        // Without the menu bar icon the Dock is the only way back into the app.
        center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if !menuBarShown { show() } }
        }
    }

    /// Call before opening a window, so it comes to the front as a regular app window.
    static func show() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }

    private static func hideIfNoWindows(except closing: NSWindow?) {
        guard menuBarShown, NSApp.activationPolicy() == .regular else { return }
        if !hasOpenWindow(except: closing) { NSApp.setActivationPolicy(.accessory) }
    }

    private static func hasOpenWindow(except closing: NSWindow?) -> Bool {
        NSApp.windows.contains { window in
            isAppWindow(window) && (window.isMiniaturized || (window.isVisible && window !== closing))
        }
    }

    private static var menuBarShown: Bool {
        UserDefaults.standard.object(forKey: "showMenuBar") as? Bool ?? true
    }

    /// The main and settings windows; not the menu bar panel, alerts or the wipe-mode overlay.
    private static func isAppWindow(_ window: NSWindow) -> Bool {
        !(window is NSPanel) && window.styleMask.contains(.titled)
    }
}

/// The menu bar icon. It is always alive, even when the app starts without a window.
struct MenuBarIcon: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: "wind").onAppear { DockPresence.remember(openWindow) }
    }
}

/// Remembers the window action when the menu bar icon is turned off.
struct WindowOpenerCapture: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear { DockPresence.remember(openWindow) }
    }
}
