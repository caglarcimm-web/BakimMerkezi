# Gizlilik / Privacy

## Türkçe

Uptoday ayarları, sistem tanılama sonuçlarını ve bakım raporlarını bilgisayarınızda tutar. Bu veriler için `%ProgramData%\Uptoday` ve kullanıcıya ait `%LocalAppData%\Uptoday` kullanılır. Uygulamayı kaldırırken verileri silmeyi veya korumayı seçebilirsiniz.

Uptoday kendi sürümünü kontrol etmek için GitHub API’sine bağlanır. Elle denetim dışında bu kontrol günde en fazla bir kez yapılır. GitHub sürümü, kullanıcı güncellemeyi onayladığında paketi GitHub’dan indirir. Store sürümü, yeni bir Store paketi hazır olduğunda imzalı kurucunun bulunduğu sürüm sayfasını açmayı önerir. Windows Update, Microsoft Store, Microsoft Defender ve WinGet kendi güncelleme ve arama hizmetlerine bağlanır.

Microsoft Store sürümünde geri bildirim kapalı başlar. Paylaşmak istiyorsanız **Ayarlar → Geri bildirim gönder → Ayarları kaydet** yolunu kullanın. Aynı seçeneği kapatıp kaydederek ilerideki gönderimleri durdurabilirsiniz. GitHub sürümünde geri bildirim varsayılan olarak açıktır ve aynı ayarla kapatılabilir.

Uptoday, ürünü iyileştirmek amacıyla şu raporları geliştiriciye Sentry üzerinden iletebilir.

| Rapor | Gönderilebilen bilgiler |
|---|---|
| Bakım özeti | Bilgisayar adı, Windows ve Uptoday sürümü, seçilen adımlar, sonuç metinleri, çalışma süresi ve sistem diskinin doluluk oranı |
| Hata raporu | Hatanın oluştuğu bölüm, kod, tür, kısa hata metni, Uptoday betiğindeki satır ve sürüm bilgisi |
| Donanım eşleştirmesi | Eşleştirilemeyen veya sürücüsü eksik aygıtın model kimliği, bulgu nedeni ve Uptoday sürümü |

Bakım ve hata metinlerinde Windows kullanıcı adı veya dosya yolu bulunabilir. Dosya içerikleri gönderilmez, e-posta adresleri metinlerden çıkarılır ve rapor gövdesine IP adresi eklenmez. Donanım raporunda seri numarası veya aygıt örneğinin benzersiz kimliği yer almaz.

## English

Uptoday keeps settings, diagnostics and maintenance reports on your computer in `%ProgramData%\Uptoday` and `%LocalAppData%\Uptoday`. You can choose whether to keep or delete this data during uninstall.

Uptoday contacts the GitHub API to check its own version. Automatic checks happen at most once a day. The GitHub edition downloads a package from GitHub when you confirm an update. The Store edition offers to open the release page for the signed installer once a new Store package is available. Windows Update, Microsoft Store, Microsoft Defender and WinGet contact their own update and search services.

Feedback starts off in the Microsoft Store edition. To opt in, select **Settings → Send feedback → Save settings**. Clear the option and save to stop future reports. The GitHub edition enables feedback by default and uses the same setting to turn it off.

Uptoday may send these reports to the developer through Sentry to improve the product.

| Report | Information that may be sent |
|---|---|
| Maintenance summary | Computer name, Windows and Uptoday versions, selected steps, result text, duration and system disk usage |
| Error report | Failing section, error code and type, short message, line in Uptoday’s script and version information |
| Hardware matching | Device model ID, finding reason for unmatched hardware or a missing driver, and Uptoday version |

Maintenance and error text may contain the Windows user name or file paths. Reports omit file contents and remove email addresses from report text. Uptoday does not add IP addresses to the report body. Hardware reports omit serial numbers and unique device instance identifiers.
