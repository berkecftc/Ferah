import AppKit
import SwiftUI

/// Full Disk Access is the one file permission Ferah asks for, and the user gives it in System
/// Settings. Without it, reading another app's data folder brings up a macOS question on every
/// launch, so those folders are skipped instead (see `FileOps.children` and `FileOps.size`).
enum Access {
    private static let lock = NSLock()
    private static var granted = false
    private static var lastCheck = Date.distantPast

    /// The Trash can be listed only with Full Disk Access; macOS shows no question for it.
    static var fullDisk: Bool {
        lock.lock(); defer { lock.unlock() }
        // macOS quits an app whose access is taken away, so a yes stays valid for this run.
        if granted { return true }
        guard Date().timeIntervalSince(lastCheck) > 1 else { return false }
        lastCheck = Date()
        granted = (try? FileManager.default.contentsOfDirectory(atPath: FileOps.trashURL.path)) != nil
        return granted
    }

    /// Other apps' data: `…/Library/Containers`, `…/Library/Group Containers` and their contents.
    static func isAppData(_ path: String) -> Bool {
        ["/Library/Containers", "/Library/Group Containers", "/Library/Daemon Containers"].contains {
            path.hasSuffix($0) || path.contains($0 + "/")
        }
    }

    static func isSkipped(_ url: URL) -> Bool { isAppData(url.path) && !fullDisk }

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    /// macOS applies Full Disk Access to an app only when it starts.
    @MainActor static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \(Shell.quote(Bundle.main.bundlePath))"]
        try? p.run()
        NSApp.terminate(nil)
    }
}

@MainActor
final class AccessModel: ObservableObject {
    @Published private(set) var granted = Access.fullDisk
    @Published var showGuide = false
    /// Runs once when the guide closes, whatever the user chose.
    var afterGuide: (() -> Void)?

    func guideClosed() {
        let next = afterGuide
        afterGuide = nil
        next?()
    }

    func refresh() {
        let now = Access.fullDisk
        if now != granted { granted = now }
    }
}

/// Explains the permission and takes the user to the settings page where they turn it on.
struct AccessGuide: View {
    @EnvironmentObject var access: AccessModel
    private let tint = Color.ferahMint
    @State private var opened = false

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle().fill(tint.opacity(0.14)).frame(width: 92, height: 92)
                Image(systemName: access.granted ? "checkmark.shield.fill" : "lock.open.fill")
                    .font(.system(size: 38, weight: .semibold)).foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
            VStack(spacing: 8) {
                Text(access.granted ? "İzin verildi" : "Bir kez izin verin, yeter").font(.system(size: 22, weight: .bold))
                Text(access.granted
                     ? "Ferah artık dosya izni sormadan çalışabilir."
                     : "Gereksiz dosyaları bulmak için Ferah'ın diske bakabilmesi gerekir. Bu izni verdiğinizde macOS her klasör için ayrı ayrı sormaz. Dosyalarınız Mac'inizden dışarı çıkmaz.")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !access.granted {
                VStack(alignment: .leading, spacing: 12) {
                    row(1, "“Ayarları aç”a basın", "Tam Disk Erişimi sayfası açılır.")
                    row(2, "Listede Ferah'ın anahtarını açın", "Ferah listede yoksa + düğmesiyle Uygulamalar klasöründen ekleyin. Anahtar zaten açıksa Ferah'ı listeden çıkarıp yeniden ekleyin.")
                    row(3, "Ferah'ı yeniden başlatın", "macOS sorarsa “Çık ve Yeniden Aç”ı seçin ya da aşağıdaki düğmeyi kullanın.")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
            }
            HStack(spacing: 12) {
                if access.granted {
                    PillButton(title: "Tamam", tint: tint) { access.showGuide = false }
                } else {
                    GhostButton(title: "Şimdi değil") { access.showGuide = false }
                    if opened { GhostButton(title: "Yeniden başlat", icon: "arrow.clockwise") { Access.relaunch() } }
                    PillButton(title: "Ayarları aç", tint: tint) { opened = true; Access.openSettings() }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(28)
        .frame(width: 500)
        .background(LinearGradient(colors: Module.smartCare.background, startPoint: .topLeading, endPoint: .bottomTrailing))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: access.granted)
        .onReceive(Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()) { _ in access.refresh() }
    }

    private func row(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(.black.opacity(0.8))
                .frame(width: 22, height: 22).background(Circle().fill(tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Shown in the sidebar until the permission is given.
struct AccessCard: View {
    @EnvironmentObject var access: AccessModel

    var body: some View {
        if !access.granted {
            VStack(alignment: .leading, spacing: 8) {
                Label("Bir kez izin verin", systemImage: "lock.open.fill").font(.system(size: 11, weight: .semibold))
                Text("Ferah gereksiz dosyaların tümünü bulsun, macOS da her seferinde sormasın.")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                GhostButton(title: "İzin ver", small: true) { access.showGuide = true }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.ferahMint.opacity(0.14)))
            .padding(.horizontal, 10)
        }
    }
}
