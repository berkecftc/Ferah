import SwiftUI
import AppKit

/// Full-screen black overlay that swallows keystrokes so the screen and keyboard can be wiped safely.
@MainActor
enum WipeMode {
    private static var window: NSWindow?
    private static var monitor: Any?

    static func start() {
        guard window == nil, let screen = NSScreen.main else { return }
        let w = KeyableWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.level = .screenSaver
        w.backgroundColor = .black
        w.isOpaque = true
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.contentView = NSHostingView(rootView: WipeView { stop() })
        w.setFrame(screen.frame, display: true)
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        window = w
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { _ in nil }
    }

    static func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        window?.orderOut(nil)
        window = nil
    }
}

private final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct WipeView: View {
    let onExit: () -> Void
    @State private var hold: CGFloat = 0
    @State private var holding = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "sparkles").font(.system(size: 34)).foregroundStyle(Color.ferahMint.opacity(0.6))
                Text("Silme modu açık").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                Text("Ekran karartıldı ve klavye devre dışı. Ekranınızı ve klavyenizi gönül rahatlığıyla silebilirsiniz.")
                    .font(.system(size: 14)).foregroundStyle(.white.opacity(0.45))
                    .multilineTextAlignment(.center).frame(maxWidth: 460)
                ZStack {
                    Capsule().fill(.white.opacity(0.08))
                    GeometryReader { g in
                        Capsule().fill(Color.ferahMint.opacity(0.55)).frame(width: g.size.width * hold)
                    }
                    Text(holding ? "Bırakmayın…" : "Çıkmak için basılı tutun")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 240, height: 42)
                .clipShape(Capsule())
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: 1.5, maximumDistance: 40) {
                    onExit()
                } onPressingChanged: { pressing in
                    holding = pressing
                    withAnimation(pressing ? .linear(duration: 1.5) : .easeOut(duration: 0.2)) { hold = pressing ? 1 : 0 }
                }
                .padding(.top, 20)
            }
        }
    }
}
