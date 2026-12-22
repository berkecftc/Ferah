<div align="center">

<img src="docs/logo.png" width="160" alt="Ferah logosu">

# Ferah

**Mac'ine nefes aldır.**<br>
Gereksiz dosyaları temizler, güvenliği denetler, Mac'i hızlandırır ve diskini haritalar. Menü çubuğundan da her şeyi bir bakışta gösterir.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white)
![Bağımlılık yok](https://img.shields.io/badge/ba%C4%9F%C4%B1ml%C4%B1l%C4%B1k-yok-2EA44F)
[![Lisans: MIT](https://img.shields.io/badge/lisans-MIT-3B82F6)](LICENSE)

<img src="docs/modules.gif" width="820" alt="Ferah'ın yedi modülü arasında geçiliyor: Akıllı Bakım, Temizlik, Koruma, Performans, Uygulamalar, Dosyalarım ve Disk Haritası">

</div>

## Neden Ferah?

Mac'te yer kaplayan önbellekler, geliştirici araçlarının artıkları, silinmiş uygulamalardan kalan dosyalar ve kimsenin bakmadığı başlangıç öğeleri zamanla birikir. Ferah bunları bulur, ne olduklarını açıkça gösterir ve neyin silineceğine sen karar verirsin. Her şey Mac'inin içinde olur; hiçbir dosyan dışarı gönderilmez.

## Özellikler

### ✨ Akıllı Bakım

Önce Mac'ini tarar ve ne yapacağını sade bir dille listeler. Başlattığında Temizlik, Koruma ve Performans adımlarını sırayla yapar; o an hangi adımda olduğunu, ne işe yaradığını ve sonucunu canlı gösterir.

<div align="center">
<img src="docs/smartcare.gif" width="780" alt="Akıllı Bakım çalışıyor: her adımın adı, açıklaması ve sonucu canlı gösteriliyor">
</div>

- İstemediğin adımın işaretini kaldırırsın; geri alınamayan ya da yan etkisi olan adımlar seçilmeden gelir
- Yönetici izni isteyen adımların hepsi için **parola bir kez** sorulur
- Çöp Kutusu boşaltılmadan önce ayrıca onay istenir
- Sonunda neyin yapıldığını, neyin sana kaldığını özetler

<div align="center">
<img src="docs/smartcare.png" width="820" alt="Bakım planı: temizlik, koruma ve performans adımları açıklamalarıyla listeleniyor">
</div>

### 🧹 Temizlik

- Uygulama ve tarayıcı önbellekleri, günlükler, çökme raporları
- Xcode derleme dosyaları, eski cihaz destek dosyaları, simülatör önbellekleri
- npm, pnpm, Bun, Gradle, Cargo, Go ve `~/.cache` altındaki paket yöneticisi önbellekleri
- Posta ekleri, kullanılmış `.dmg`/`.pkg` dosyaları, eski iOS yazılımları, cihaz yedekleri ve Çöp Kutusu

Ne olduğu belli olmayan klasörler (model ağırlıkları, vektör veritabanları gibi) listelenir ama **seçilmeden** gelir.

<div align="center">
<img src="docs/cleanup.png" width="820" alt="Temizlik sonuçları: geliştirici önbellekleri listesinde bilinen paket önbellekleri seçili, diğerleri seçili değil">
</div>

### 🛡️ Koruma

- **SIP, Gatekeeper, FileVault, Güvenlik Duvarı, XProtect** ve otomatik güncellemelerin durumu, ayarlara giden kısayollarla
- Tüm başlangıç öğelerinin **kod imzası doğrulaması**: imzasız, geliştiricisi doğrulanmamış ya da programı silinmiş olanlar öne çıkar
- Tarayıcı geçmişi, çerezler ve son kullanılan öğeler gibi gizlilik izleri
- **Canlı koruma:** Başlangıç öğeleri, Uygulamalar ve İndirilenler klasörlerini izler; sonradan eklenen imzasız öğeler için anında uyarır

### ⚡ Performans

- RAM boşaltma, DNS önbelleği, Hızlı Bakış, Spotlight dizini, "Birlikte Aç" menüsü, Dock ve Finder, yazı tipi önbelleği gibi bakım görevleri
- Başlangıç öğelerini tek anahtarla açıp kapatma
- İşlemciyi ve belleği en çok kullanan uygulamalar, tek tıkla kapatma

<div align="center">
<img src="docs/performance.png" width="820" alt="Performans ekranı: işlemci, bellek ve disk göstergeleri ile önerilen bakım görevleri">
</div>

### 📦 Uygulamalar

- Uygulamayı **tüm destek dosyalarıyla** birlikte kaldırma ya da yalnızca ayarlarını sıfırlama
- Kendi güncelleyicisi olan uygulamalar için **güncelleme kontrolü**
- Silinmiş uygulamalardan kalan **kalıntılar**

### 🗂️ Dosyalarım ve Disk Haritası

- Büyük ve bir yıldır açılmamış dosyalar; İndirilenler ve 1 GB üstü filtreleri
- SHA-256 ile doğrulanan **kopya dosyalar**; en son kullanılan kopyayı bırakıp gerisini seçen akıllı seçim
- Klasörleri boyutlarıyla orantılı kutular hâlinde gösteren **disk haritası**; çift tıklayarak derinlere inilir

## Menü çubuğu

<img src="docs/menubar.png" width="320" align="right" alt="Ferah menü çubuğu paneli">

Mac'inin durumunu tek bakışta gösterir:

- **Mac sağlığı** özeti ve canlı koruma durumu
- **Disk:** kullanılabilir alan, tek tıkla önbellek temizliği
- **Bellek baskısı** ve RAM boşaltma
- **Pil:** şarj durumu, pil sağlığı ve şarj döngüsü
- **İşlemci:** yük ve performans çekirdeklerinin sıcaklığı
- **Wi-Fi:** anlık indirme/yükleme hızı ve hız testi
- **Bağlı cihazlar** ve **günün önerisi**
- Ekranı karartıp klavyeyi kilitleyen **silme modu** (uygulamanın yan menüsünde de var)

Panel kapalıyken hiçbir ölçüm yapılmaz; Ferah boştayken işlemci kullanmaz.

<br clear="right">

## Güvenlik ilkeleri

- Yalnızca yeniden oluşturulabilen veriler (önbellekler, günlükler) doğrudan silinir.
- Kişisel dosyalar, uygulamalar ve kalıntılar her zaman **Çöp Kutusu'na** taşınır; geri alınabilir.
- Çöp Kutusu'nu boşaltmadan, gizlilik izlerini silmeden ve uygulama sıfırlamadan önce onay istenir.
- Yönetici gerektiren işlemler macOS'un kendi parola penceresiyle yapılır.
- Ağ yalnızca uygulama güncellemelerini kontrol etmek ve isteğe bağlı hız testi (macOS `networkQuality`) için kullanılır.

## Kurulum

Gereksinimler: macOS 14 veya üzeri, Xcode komut satırı araçları (Swift 5.10+).

```bash
git clone https://github.com/berkecftc/Ferah.git
cd Ferah
./scripts/build.sh --install
```

`build.sh` simgeyi üretir, evrensel (Apple silikon + Intel) uygulamayı derler ve `/Applications/Ferah.app` olarak kurar. Yalnızca derlemek için `--install` olmadan çalıştır; uygulama `build/Ferah.app` altında oluşur.

Çöp Kutusu, Mail ekleri ve tarayıcı verileri gibi korunan konumların taranabilmesi için **Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi** bölümünden Ferah'a izin ver. Bu izni bir kez vermen yeter; macOS klasörler için ayrı ayrı sormaz. İzin yokken Ferah korunan klasörleri atlar. Uygulamayı yeniden derlersen macOS onu yeni bir uygulama sayar ve izni bir kez daha vermen gerekir.

## Proje yapısı

```
Sources/Ferah/
  FerahApp.swift          Uygulama, pencere, menü çubuğu ve ayarlar sahneleri
  Core/                   Tema, ortak bileşenler, dosya işlemleri, sistem izleyici, canlı koruma
  Engines/                Her modülün tarama ve temizlik mantığı
  Views/                  Modül ekranları ve menü çubuğu paneli
scripts/
  build.sh                Derleme, simge üretimi, paketleme ve kurulum
  make-icon.swift         Uygulama simgesini çizer
docs/                     README görselleri
```

## Lisans

[MIT](LICENSE)
