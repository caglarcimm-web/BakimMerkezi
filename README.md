# Uptoday 6.0.1

Uptoday, Windows Update, Microsoft Store, sürücüler ve WinGet ile eşleşen programları arka planda denetler. Desteklenen güncellemeleri sessizce kurar. Yeniden başlatma kararı size aittir.

## Beş bölüm

- **Genel Bakış** dört kaynağın durumunu ve yeniden başlatma ihtiyacını gösterir. **Tümünü denetle** kurulum yapmadan tarar. **Tümünü güncelle** onaydan sonra dört kaynağı tarar, uygun paketleri kurar ve tekrar denetler. Atlanan paketlerin nedenleri listelenir. İsteğe bağlı sürücüler ve Windows Kurulumu için dinamik paketler toplu kurulmaz.
- **Güncellemeler** Windows Update ve Store bağlantılarını, program güncellemelerini ve sürücü seçeneklerini bir araya getirir.
- **Temizlik** yalnızca iki günden eski geçici dosyaları listeler. Silme için seçim ve onay gerekir.
- **Geçmiş** paket sonuçlarını, atlama nedenlerini ve eski bakım raporlarını gösterir.
- **Ayarlar** bölümünden dili, geri bildirimi ve arka plan görevlerini yönetebilirsiniz.

Pencereyi kapattıktan sonra tepsi simgesinden son taramanın sonucuna bakabilir, tarama başlatabilir veya pencereyi yeniden açabilirsiniz. **Tepsiden çık** zamanlanmış görevleri kapatmaz. 6.0'a yükseltildiğinde haftalık tam bakım görevi kaldırılır. Güncelleme görevlerinin etkinlik durumu korunur.

*Uptoday checks Windows Update, Microsoft Store, drivers and installed programs in the background. Turkish and English interfaces are included.*


## Kurulum

1. [Son sürümden](../../releases/latest) `Uptoday-Kurulum-<sürüm>.exe` dosyasını indirip çalıştırın.
2. Yönetici iznine "Evet" deyin ve sihirbazı izleyin.
3. Program Başlat menüsüne ve masaüstüne "Uptoday" olarak eklenir.

Kurulu program yeni sürümleri kendisi bulur ve "Şimdi güncelle" ile kurar; ayarlar korunur.
Zip ile kurulum da desteklenir: zip'i çıkarıp `Kur.cmd`'yi çalıştırın.
Ayrıntılar: [OKUBENI.txt](OKUBENI.txt)

### Sessiz güncelleme taraması

Kurulan Uptoday, oturum açıldıktan bir dakika sonra **Uptoday Guncelleme Taramasi** adlı görevle Windows Update, Microsoft Store, sürücüler ve kurulu programları arka planda kontrol eder. Bu tarama görevi paket kurmaz ya da bilgisayarı yeniden başlatmaz. Taşınabilir kullanımda görev eklenmez.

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

**Uptoday Surucu Guncellemeleri** görevi bilgisayar açıldıktan sekiz dakika sonra başlayıp normal aralıklarla Windows Update'in otomatik dağıtıma sunduğu sürücüleri denetler. Tam donanım kimliği, aygıt durumu ve hedef sürüm doğrulanır. Firmware, BIOS ve UEFI paketleri sessiz kurulmaz. İsteğe bağlı sürücüler **Güncellemeler > Sürücüler** bölümünde kullanıcı onayı bekler.

Kurulumdan sonra aygıttaki etkin sürüm yeniden okunur. Yeniden başlatma gerekirse Uptoday bildirir ve bilgisayarı yeniden başlatmaz. Bekleyen sürüm doğrulaması bir sonraki Windows açılışında sürücü görevi tarafından yeniden ele alınır. Sonuçlar **Genel Bakış > Güncelleme geçmişi** bölümündedir. Görev, Windows Görev Zamanlayıcı'dan devre dışı bırakılabilir.

## Gereksinimler

Windows 10/11, Windows PowerShell 5.1 (Windows ile gelir). Yönetici hesabı.

## Gizlilik ve lisans

Geri bildirim açıksa hata ve sonuç özetleri geliştiriciye gönderilebilir (Ayarlar'dan kapatılabilir); ağ bağlantılarının ve gönderilenlerin tam listesi: [GIZLILIK.md](GIZLILIK.md).
Lisans: [MIT](LICENSE).

## Geliştirme

- `Program\` — PowerShell + WPF uygulaması (`Motor\UptodayMotoru.psm1` bakım işlemleri, `Arayuz\` pencere)
- `Kaynak\` — `Uptoday.exe` başlatıcısının kaynağı; `Kaynak\Derle.ps1` ile derlenir (Windows'taki yerleşik C# derleyicisi)
- `Kaynak\Kurulum\Uptoday.iss` — kurulum sihirbazı (Inno Setup 6); `Kaynak\KurulumDerle.ps1` ile derlenir

Yeni sürüm: `UptodayMotoru.psm1` içindeki `$script:Surum` değerini ve `Kaynak\` içindeki exe/manifest sürümünü artırıp
`main`'e gönderin; GitHub Actions test eder, zip'i ve kurulum sihirbazını derleyip `v<sürüm>` Release'ini oluşturur. Kurulu programlar yeni sürümü günde bir kez denetler.
