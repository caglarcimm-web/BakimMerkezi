# Uptoday


Windows için tek tıkla bilgisayar bakımı: Windows güncellemeleri, sistem sağlığı (DISM, SFC, disk, Defender),
geçici dosya temizliği, uygulama güncellemeleri (winget), gereksiz Windows uygulamaları ve başlangıç programları.
Her bilgisayarda o bilgisayarın kendi donanımını, uygulamalarını ve güncellemelerini tarar.

![Uptoday - Genel Bakış](Belgeler/ekran-genel-bakis.png)

## Neler yapar

- **Tek tıkla tam bakım:** geri yükleme noktası, Windows Update, sürücü denetimi, uygulama güncellemeleri, sağlık kontrolü (DISM, SFC, Defender taraması) ve temizlik; her adımın sonucu canlı işlem kaydında görünür.
- **Genel bakış:** tahmini sistem sağlığı puanı, Defender ve yeniden başlatma durumu, disk doluluğu ve fiziksel disk sağlığı, sistem bilgileri.
- **Uygulamalar:** güncellemesi olan uygulamalar (winget), kurulu uygulamalar ve güvenli kaldırma.
- **Başlangıç programları:** bilgisayarla açılan programları silmeden kapatma.
- **Araçlar:** Windows ile gelen gereksiz uygulamaları kaldırma (geri yüklenebilir), program ve kalıntı arama, sistem denetimi.
- **Haftalık otomatik bakım** ve HTML bakım raporları.
- **Kendini günceller:** yeni sürümü kendisi bulur, doğrular (SHA-256) ve kurar; ayarlar korunur.

| Bakım | Uygulama güncellemeleri |
|---|---|
| ![Bakım](Belgeler/ekran-bakim.png) | ![Uygulamalar](Belgeler/ekran-uygulamalar.png) |

*Görüntülerdeki bilgisayar bilgileri örnektir.*

*English: a one-click Windows maintenance tool (Windows Update, system health checks with DISM/SFC/Defender,
temp file cleanup, winget app updates, removal of preinstalled Windows apps, startup programs). Turkish UI,
Windows PowerShell 5.1 + WPF, MIT licensed.*

## Kurulum

1. [Son sürümden](../../releases/latest) `Uptoday-Kurulum-<sürüm>.exe` dosyasını indirip çalıştırın.
2. Yönetici iznine "Evet" deyin ve sihirbazı izleyin.
3. Program Başlat menüsüne ve masaüstüne "Uptoday" olarak eklenir.

Kurulu program yeni sürümleri kendisi bulur ve "Şimdi güncelle" ile kurar; ayarlar korunur.
Zip ile kurulum da desteklenir: zip'i çıkarıp `Kur.cmd`'yi çalıştırın.
Ayrıntılar: [OKUBENI.txt](OKUBENI.txt)

### Sessiz güncelleme taraması

Kurulan Uptoday, oturum açıldıktan bir dakika sonra **Uptoday Guncelleme Taramasi** adlı görevle Windows Update, Microsoft Store, sürücüler ve kurulu programları arka planda kontrol eder. Görev, haftalık bakımdan bağımsızdır ve paket kurmaz ya da bilgisayarı yeniden başlatmaz. Taşınabilir kullanımda görev eklenmez.

Son tarama %LOCALAPPDATA%\Uptoday\GuncellemeTaramasi\SonTarama.json dosyasına yazılır. Rapor her kaynağın kapsamını, adaylarını ve tamamlanamadıysa nedenini gösterir. Store ve program taramaları WinGet'in eşleştirebildiği paketleri, sürücü taraması Windows Update kataloğunu kapsar. Görevi Windows Görev Zamanlayıcı'dan devre dışı bırakabilirsiniz.

### Sessiz Windows yama kurulumu

**Uptoday Windows Yamalari** görevi bilgisayar açıldıktan beş dakika sonra Windows Update'in otomatik dağıtıma sunduğu, isteğe bağlı olmayan güvenlik ve toplu güncellemeleri kontrol eder. Önizlemeler, büyük Windows sürüm yükseltmeleri ve sürücüler bu işin kapsamı dışındadır. Uptoday Windows'u yeniden başlatmaz. Windows'un kendi yeniden başlatma ilkeleri yürürlükte kalır.

Son 30 görev çalışmasının raporu %ProgramData%\Uptoday\WindowsGuncellemeleri klasöründe saklanır. Raporda paketlerin sonucu, Windows Update kodları ve yeniden başlatma gereksinimi görünür. Otomatik kurulumu kapatmak için Görev Zamanlayıcı'da **Uptoday Windows Yamalari** görevini devre dışı bırakabilirsiniz. Dört kaynaklı tarama ayrı görev olarak çalışmaya devam eder.

### Sessiz Microsoft Store güncellemeleri

**Uptoday Microsoft Store** görevi, kullanıcı oturum açtıktan iki dakika sonra eşleşen Store paketlerini arar. Uygun paketleri oturum açan kullanıcı adına, yönetici izni istemeden işleme alır. Sabitlenmiş, sürümü doğrulanamayan veya etkileşim gerektiren paketler atlanır. Store kataloğundaki Win32 yükleyicileri bu görevin kapsamı dışındadır.

Son 30 çalışmanın kaydı %LOCALAPPDATA%\Uptoday\StoreGuncellemeleri klasöründedir. Her aday için önceki ve hedef sürüm, doğrulanabilen yeni sürüm ve işlem sonucu kaydedilir. WinGet'in eşleştiremediği veya listesinde göstermediği uygulamalar rapora girmez. Görevi Windows Görev Zamanlayıcı'dan devre dışı bırakabilirsiniz.

### Sessiz program güncellemeleri

**Uptoday Program Guncellemeleri** görevi oturum açıldıktan üç dakika sonra resmi WinGet kataloğunda eşleşen programları kontrol eder. İlk aşamada kullanıcı hesabına kurulduğu doğrulanan, karşılaştırılabilir sürümü olan MSIX, AppX, MSI ve WiX paketleri desteklenir. Sistem genelindeki kurulumlar, uyumsuz yükleyiciler ve etkileşim bekleyen paketler raporda gerekçesiyle gösterilir. WinGet kataloğunda eşleştirilemeyen programlar rapora girmez.

Son 30 çalışma %LOCALAPPDATA%\Uptoday\ProgramGuncellemeleri klasöründe saklanır. Yeni kurulu sürüm yeniden okunur. Hariç tutulan paketlerin yalnızca toplamı gösterilir. Görev, Microsoft Store güncellemeleriyle aynı anda kurulum yapmaz ve Görev Zamanlayıcı üzerinden devre dışı bırakılabilir.

### Genel Bakış ve güncelleme geçmişi

Genel Bakış, dört kaynağın son kontrolünü, en son doğrulanan kurulumu ve bekleyen yeniden başlatma durumunu gösterir. **Güncelleme geçmişi** içinden bir işlem seçerek paketleri, kurulum sonuçlarını ve atlama nedenlerini inceleyebilirsiniz. Önceki sürümlerdeki kayıtlı arka plan sonuçları da görünür. Elle yapılan sürücü ve program işlemleri ile bakımda kaydedilen Windows Update ve uygulama sonuçları bu sürümden itibaren geçmişe yazılır.

### Arka plan çalışma aralıkları

Windows yama görevi bilgisayar açıldığında, tarama, Store ve program görevleri kullanıcı oturumu açıldığında tetiklenir. Bilgisayar açık kaldığında görevler 15 dakikada bir çalışma zamanının gelip gelmediğine bakar. Normal kontroller yaklaşık altı saatte bir yapılır. Uptoday bu aralıkta açık kalmaz.

Bağlantı kesintisi veya başka bir kurulum nedeniyle ertelenen işlem yaklaşık 15, 30, 60 ve 120 dakika arayla yeniden denenir. Sorun sürerse görev normal aralığa döner. İşlem sonucu ve planlanan deneme zamanı güncelleme geçmişine yazılır. Oturum kapalıyken kullanıcıya ait görevler çalışmaz.

### Önerilen sürücülerin sessiz kurulumu

**Uptoday Surucu Guncellemeleri** görevi bilgisayar açıldıktan sekiz dakika sonra başlayıp normal aralıklarla Windows Update'in otomatik dağıtıma sunduğu sürücüleri denetler. Tam donanım kimliği, aygıt durumu ve hedef sürüm doğrulanır. Firmware, BIOS ve UEFI paketleri sessiz kurulmaz. İsteğe bağlı sürücüler **Uygulamalar > Sürücüler** bölümünde kullanıcı onayı bekler.

Kurulumdan sonra aygıttaki etkin sürüm yeniden okunur. Yeniden başlatma gerekirse Uptoday bildirir ve bilgisayarı yeniden başlatmaz. Bekleyen sürüm doğrulaması bir sonraki Windows açılışında sürücü görevi tarafından yeniden ele alınır. Sonuçlar **Genel Bakış > Güncelleme geçmişi** bölümündedir. Görev, Windows Görev Zamanlayıcı'dan devre dışı bırakılabilir.

## Gereksinimler

Windows 10/11, Windows PowerShell 5.1 (Windows ile gelir). Yönetici hesabı.

## Gizlilik ve lisans

Bakım bitince kısa bir özet geliştiriciye gönderilir (Ayarlar'dan kapatılabilir); ağ bağlantılarının ve gönderilenlerin tam listesi: [GIZLILIK.md](GIZLILIK.md).
Lisans: [MIT](LICENSE).

## Geliştirme

- `Program\` — PowerShell + WPF uygulaması (`Motor\UptodayMotoru.psm1` bakım işlemleri, `Arayuz\` pencere)
- `Kaynak\` — `Uptoday.exe` başlatıcısının kaynağı; `Kaynak\Derle.ps1` ile derlenir (Windows'taki yerleşik C# derleyicisi)
- `Kaynak\Kurulum\Uptoday.iss` — kurulum sihirbazı (Inno Setup 6); `Kaynak\KurulumDerle.ps1` ile derlenir

Yeni sürüm: `UptodayMotoru.psm1` içindeki `$script:Surum` değerini ve `Kaynak\` içindeki exe/manifest sürümünü artırıp
`main`'e gönderin; GitHub Actions test eder, zip'i ve kurulum sihirbazını derleyip `v<sürüm>` Release'ini oluşturur. Kurulu programlar yeni sürümü günde bir kez denetler.
