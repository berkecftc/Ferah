import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("largeFileMB") private var largeFileMB = 50
    @AppStorage("realtimeProtection") private var realtime = true
    @EnvironmentObject var guardian: RealtimeGuard
    @EnvironmentObject var access: AccessModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Genel") {
                Toggle("Oturum açıldığında Ferah'ı başlat", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.orange) }
                Toggle("Menü çubuğunda göster", isOn: $showMenuBar)
                Toggle("Canlı koruma (yeni uygulama ve başlangıç öğelerini denetle)", isOn: $realtime)
                    .onChange(of: realtime) { _, on in if on { guardian.start() } else { guardian.stop() } }
            }
            Section("Dosyalarım") {
                Stepper("Büyük dosya eşiği: \(largeFileMB) MB", value: $largeFileMB, in: 10...2000, step: 10)
            }
            Section("İzinler") {
                LabeledContent("Tam Disk Erişimi", value: access.granted ? "Verildi" : "Verilmedi")
                Text("Bu izni bir kez verdiğinizde macOS klasörler için ayrı ayrı izin sormaz. İzin yokken Ferah korunan klasörleri atlar.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Tam Disk Erişimi ayarlarını aç") { Access.openSettings() }
            }
            Section("Hakkında") {
                LabeledContent("Sürüm", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                Text("Ferah açık kaynaklı bir Mac bakım uygulamasıdır. Kişisel dosyalarınız silinmez, önce Çöp Kutusu'na taşınır.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 500)
    }
}
