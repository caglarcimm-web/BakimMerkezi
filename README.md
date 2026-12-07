# Bilgisayar Bakım Merkezi

Windows için tek tıkla bilgisayar bakımı: Windows güncellemeleri, sistem sağlığı (DISM, SFC, disk, Defender),
geçici dosya temizliği, uygulama güncellemeleri (winget), gereksiz Windows uygulamaları ve başlangıç programları.
Her bilgisayarda o bilgisayarın kendi donanımını, uygulamalarını ve güncellemelerini tarar.

## Kurulum

1. [Son sürümün](../../releases/latest) zip dosyasını indirin ve bir klasöre çıkarın.
2. `Kur.cmd` dosyasına çift tıklayıp yönetici iznine "Evet" deyin.
3. Program Başlat menüsüne ve masaüstüne "Bakım Merkezi" olarak eklenir.

Güncellemek için yeni sürümün zip'ini çıkarıp `Kur.cmd`'yi tekrar çalıştırın; ayarlar korunur.
Ayrıntılar: [OKUBENI.txt](OKUBENI.txt)

## Gereksinimler

Windows 10/11, Windows PowerShell 5.1 (Windows ile gelir). Yönetici hesabı.

## Geliştirme

- `Program\` — PowerShell + WPF uygulaması (`Motor\BakimMotoru.psm1` bakım işlemleri, `Arayuz\` pencere)
- `Kaynak\` — `BakimMerkezi.exe` başlatıcısının kaynağı; `Kaynak\Derle.ps1` ile derlenir (Windows'taki yerleşik C# derleyicisi)

Yeni sürüm: `BakimMotoru.psm1` içindeki `$script:Surum` değerini artırın, exe'yi derleyin ve GitHub'da
`v<sürüm>` etiketiyle bir Release oluşturup zip'i ekleyin. Kurulu programlar yeni sürümü günde bir kez denetler.