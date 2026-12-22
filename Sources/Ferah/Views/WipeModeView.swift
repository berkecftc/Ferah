import SwiftUI

/// Explains wipe mode before the screen goes dark, so the user already knows how to get out.
struct WipeModeView: View {
    var body: some View {
        LandingView(module: .wipe,
                    headline: "Ekranınızı ve klavyenizi rahatça silin",
                    detail: "Mac'inizi kapatmadan temizleyin. Dosyalarınıza dokunulmaz; yalnızca ekran kararır ve klavye geçici olarak kilitlenir.",
                    features: [
                        Feature(icon: "moon.fill", title: "Ekran kararır", detail: "Toz ve parmak izleri siyah ekranda daha kolay görünür."),
                        Feature(icon: "keyboard", title: "Klavye kilitlenir", detail: "Silerken bastığınız tuşlar yazı yazmaz. Güç ve parlaklık gibi sistem tuşları çalışmaya devam eder."),
                        Feature(icon: "hand.tap", title: "Çıkmak için basılı tutun", detail: "Ekrandaki düğmeyi fareyle yaklaşık iki saniye basılı tutun."),
                    ],
                    buttonTitle: "Başlat") {
            WipeMode.start()
        }
    }
}
