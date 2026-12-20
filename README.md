# Ferah

Ferah, SwiftUI ile yazılmış, açık kaynaklı bir macOS bakım aracıdır. Gereksiz dosyaları temizler, güvenlik durumunu denetler, sistemi hızlandırır, uygulamaları eksiksiz kaldırır ve diskinizin haritasını çıkarır. Menü çubuğundaki panelden de Mac'inizin anlık durumunu izleyebilirsiniz.

## Modüller

| Modül | Ne yapar |
| --- | --- |
| **Akıllı Bakım** | Temizlik, koruma, performans ve uygulama denetimlerini tek taramada birleştirir; güvenli adımları tek tıkla uygular. |
| **Temizlik** | Uygulama ve tarayıcı önbellekleri, günlükler, Xcode ve paket yöneticisi artıkları, posta ekleri, kurulum dosyaları, eski iOS yazılımları, cihaz yedekleri ve Çöp Kutusu. |
| **Koruma** | SIP, Gatekeeper, FileVault, Güvenlik Duvarı ve XProtect durumu; başlangıç öğelerinin kod imzası doğrulaması; tarayıcı geçmişi, çerezler ve son kullanılan öğeler. |
| **Performans** | RAM boşaltma, DNS, Spotlight, Hızlı Bakış, Launch Services gibi bakım görevleri; başlangıç ajanlarını açma/kapatma; işlemci ve belleği en çok kullanan süreçler. |
| **Uygulamalar** | Destek dosyalarıyla birlikte kaldırma, uygulama sıfırlama, Sparkle akışlarından güncelleme denetimi, silinmiş uygulamalardan kalan artıklar. |
| **Dağınıklık** | Büyük ve uzun süredir açılmamış dosyalar; SHA-256 ile doğrulanan kopya dosyalar ve akıllı seçim. |
| **Alan Haritası** | Klasör boyutlarını orantılı kutularla (treemap) gösterir; çift tıklayarak derinlere inilir. |
| **Menü çubuğu** | Disk, bellek, işlemci, pil, ağ hızı ve Çöp Kutusu kartları; hızlı temizlik, RAM boşaltma ve Çöp Kutusu'nu boşaltma. |

## Güvenlik ilkeleri

- Yalnızca yeniden oluşturulabilen veriler (önbellekler, günlükler) doğrudan silinir.
- Kişisel dosyalar, uygulamalar ve artıklar her zaman **Çöp Kutusu'na** taşınır; geri alınabilir.
- Çöp Kutusu'nu boşaltmadan önce onay istenir.
- Yönetici gerektiren işlemler macOS'un standart parola penceresiyle yapılır.
- Hiçbir veri cihazın dışına gönderilmez. Tek ağ isteği, uygulamaların kendi güncelleme akışlarının okunmasıdır.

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
