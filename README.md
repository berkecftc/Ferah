# Ferah

Ferah, SwiftUI ile yazılmış, açık kaynaklı bir macOS bakım aracıdır. Gereksiz dosyaları temizler, güvenlik durumunu denetler, sistemi hızlandırır, uygulamaları eksiksiz kaldırır ve diskinizin haritasını çıkarır. Menü çubuğundaki panelden de Mac'inizin anlık durumunu izleyebilirsiniz.

## Modüller

| Modül | Ne yapar |
| --- | --- |
| **Akıllı Bakım** | Temizlik, koruma, performans ve uygulama denetimlerini tek taramada birleştirir; güvenli adımları tek tıkla uygular. |
| **Temizlik** | Uygulama ve tarayıcı önbellekleri, günlükler, Xcode ve paket yöneticisi artıkları, posta ekleri, kurulum dosyaları, eski iOS yazılımları, cihaz yedekleri ve Çöp Kutusu. |
| **Koruma** | SIP, Gatekeeper, FileVault, Güvenlik Duvarı ve XProtect durumu; başlangıç öğelerinin kod imzası doğrulaması; tarayıcı geçmişi, çerezler ve son kullanılan öğeler. |
| **Performans** | RAM boşaltma, DNS, Spotlight, Hızlı Bakış, Launch Services gibi bakım görevleri; başlangıç öğelerini açma/kapatma; işlemci ve belleği en çok kullanan uygulamalar. |
| **Uygulamalar** | Destek dosyalarıyla birlikte kaldırma, uygulama sıfırlama, güncelleme kontrolü, silinmiş uygulamalardan kalan kalıntılar. |
| **Dosyalarım** | Büyük ve uzun süredir açılmamış dosyalar; SHA-256 ile doğrulanan kopya dosyalar ve akıllı seçim. |
| **Disk Haritası** | Klasör boyutlarını orantılı kutularla (treemap) gösterir; çift tıklayarak derinlere inilir. |
| **Menü çubuğu** | Mac sağlığı özeti; canlı koruma durumu; disk, bellek baskısı, pil, işlemci yükü ve sıcaklığı; Wi-Fi hızı ve hız testi; bağlı Bluetooth cihazları; günün önerisi; ekran ve klavye silme modu. |
| **Canlı koruma** | Başlangıç öğeleri, Uygulamalar ve İndirilenler klasörlerini izler; sonradan eklenen imzasız ya da doğrulanmamış öğeler için uyarır. |

## Güvenlik ilkeleri

- Yalnızca yeniden oluşturulabilen veriler (önbellekler, günlükler) doğrudan silinir.
- Kişisel dosyalar, uygulamalar ve kalıntılar her zaman **Çöp Kutusu'na** taşınır; geri alınabilir.
- Çöp Kutusu'nu boşaltmadan önce onay istenir.
- Yönetici gerektiren işlemler macOS'un standart parola penceresiyle yapılır.
- Hiçbir kişisel veri dışarı gönderilmez. Ağ yalnızca uygulama güncellemelerini kontrol etmek ve isteğe bağlı hız testi (macOS networkQuality) için kullanılır.

## Derleme

Gereksinimler: macOS 14 veya üzeri, Xcode komut satırı araçları (Swift 5.10+).

```bash
./scripts/build.sh            # build/Ferah.app oluşturur
./scripts/build.sh --install  # /Applications/Ferah.app olarak kurar
```

Mail ekleri, Çöp Kutusu boyutu ve tarayıcı verileri gibi korunan konumların taranabilmesi için **Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi** bölümünden Ferah'a izin verin.

## Proje yapısı

```
Sources/Ferah/
  FerahApp.swift          Uygulama, pencere, menü çubuğu ve ayarlar sahneleri
  Core/                   Tema, ortak bileşenler, dosya işlemleri, sistem izleyici
  Engines/                Her modülün tarama ve temizlik mantığı
  Views/                  Modül ekranları ve menü çubuğu paneli
scripts/
  build.sh                Derleme, simge üretimi, paketleme ve kurulum
  make-icon.swift         Uygulama simgesini çizer
Resources/Info.plist
```

## Lisans

MIT
