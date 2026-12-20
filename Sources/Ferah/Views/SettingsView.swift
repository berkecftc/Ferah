import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("largeFileMB") private var largeFileMB = 50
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
            }
            Section("Dağınıklık") {
                Stepper("Büyük dosya eşiği: \(largeFileMB) MB", value: $largeFileMB, in: 10...2000, step: 10)
            }
            Section("İzinler") {
                Text("Mail ekleri, Çöp Kutusu boyutu ve tarayıcı verileri gibi korunan konumları tarayabilmesi için Ferah'a Tam Disk Erişimi verin.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Tam Disk Erişimi ayarlarını aç") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                }
            }
            Section("Hakkında") {
                LabeledContent("Sürüm", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                Text("Ferah açık kaynaklı bir Mac bakım aracıdır. Kişisel dosyalar her zaman önce Çöp Kutusu'na taşınır.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 470)
    }
}
