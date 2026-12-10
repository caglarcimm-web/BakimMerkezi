# Uptoday Microsoft Store dağıtımı

Uptoday, Microsoft Store’un Win32 EXE başvuru yolunu kullanır. Kurucu ve kurulan EXE, güvenilir bir kod imzalama sertifikasıyla imzalanır. Kurulum Türkçe Windows’ta Türkçe, diğer Windows dillerinde İngilizce başlar. İlk Store kurulumunda arka plan güncellemeleri ve Sentry geri bildirimi kapalıdır. Kullanıcı bunları Uptoday Ayarları’ndan açabilir.

## Paket üretimi

Windows PowerShell 5.1, Inno Setup 6 ve imzalı üretim için Windows SDK SignTool gerekir. Özel anahtar kurulum paketine girmez. Parmak izi ve zaman damgası adresi yayıncının gerçek sertifikasına ve sağlayıcısına ait olmalıdır.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File Kaynak/Derle.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File Kaynak/KurulumDerle.ps1 -MagazaDogrulama
```

Deneme çıktısı `cikti/Uptoday-Store-Test-<sürüm>.exe` olur. Başvuru paketini güvenilir sertifika ile üretin.

```powershell
./Kaynak/KurulumDerle.ps1 -Magaza -SertifikaParmakIzi $sertifikaParmakIzi `
  -ZamanDamgasiAdresi $zamanDamgasiAdresi -ImzaAraci $signToolYolu
```

İmzalı çıktı `cikti/Uptoday-Store-<sürüm>.exe` olur. Derleme hem başlatıcıyı hem kurucuyu doğrular. Çıktı aynı sürümün mevcut imzalı dosyasının üzerine yazılmaz.

## Partner Center

- İmzalı kurucuyu sürüme özgü, herkese açık, doğrudan HTTPS adresinden sunun. GitHub Releases kullanıyorsanız varlık adı `Uptoday-Store-<sürüm>.exe` olmalıdır. Yayınlanmış paket adresindeki dosyayı değiştirmeyin. Uptoday yeni Store paketini GitHub’daki son sürümde bu adla arar ve kullanıcı onayıyla sürüm sayfasını açar.
- EXE için sessiz kurulum parametreleri `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART` olarak girilir. Kurucu Program Files’a yükleme yaptığı için Windows yönetici onayı isteyebilir. Sessiz kurulum tamamlandığında Uptoday penceresi açılmaz.
- Gizlilik politikası olarak yayındaki [Gizlilik / Privacy](https://github.com/caglarcimm-web/Uptoday/blob/main/GIZLILIK.md) sayfasını girin. Türkçe ve İngilizce mağaza bilgilerini doldurun.
- İmzalı paketle ayrı Windows ortamında temiz kurulum, yükseltme ve Windows Ayarları’ndan kaldırmayı doğrulayın. Store’a geçişte eski arka plan görevlerinin kapandığını ve mevcut bir Store kurulumunu yükseltirken kullanıcı tercihinin korunduğunu kontrol edin.

[Microsoft Store EXE paket gereksinimleri](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msi/app-package-requirements) · [Microsoft Store politikaları](https://learn.microsoft.com/en-us/windows/apps/publish/store-policies)
