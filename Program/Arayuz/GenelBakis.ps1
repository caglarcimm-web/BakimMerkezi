# ------------------------------------------------------------ Genel Bakış -------
# Güncelleme geçmişinin özgün kayıtları ve durumları korunur.
$script:UptodayUiTextEnglish = @{
    'Sürücüler' = 'Drivers'
    'Kurulu programlar' = 'Installed programs'
    'Arka plan kurulumu' = 'Background installation'
    'Bakım' = 'Maintenance'
    'Sürücü işlemi' = 'Driver operation'
    'Elle güncelleme' = 'Manual update'
    'Otomatik tarama' = 'Automatic scan'
    'Tarama' = 'Scan'
    'İşlem tamamlandı' = 'Operation complete'
    'Güncelleme bulundu' = 'Update available'
    'Bu kapsamda güncelleme bulunmadı' = 'No updates found in this scope'
    'Bu oturumun kayıtları gösterilemiyor' = 'History for this session is unavailable'
    'Henüz kayıt yok' = 'No records yet'
    'Tamamlanma kaydı yok' = 'Completion not recorded'
    'Güncelleme adayı' = 'Update candidate'
    'Güncellendi' = 'Updated'
    'Kuruldu' = 'Installed'
    'Atlandı' = 'Skipped'
    'Ertelendi' = 'Deferred'
    'Güncelleme yok' = 'No update'
    'Başarısız' = 'Failed'
    'Tamamlanamadı' = 'Could not complete'
    'Doğrulanamadı' = 'Could not verify'
    'Kurulamadı' = 'Could not install'
    'İndirilemedi' = 'Could not download'
    'Onay bekliyor' = 'Awaiting approval'
    'Sürüm doğrulaması bekliyor' = 'Awaiting version verification'
    'Yeniden başlatma bekliyor' = 'Restart pending'
    'Yeniden başlatma sonrası sürüm doğrulanamadı' = 'Could not verify version after restart'
    'Taranıyor' = 'Scanning'
    'Bekliyor' = 'Pending'
    'İşleniyor' = 'In progress'
    'Kurulum uyarılı' = 'Installed with warnings'
    'Kurulacak uygun yama bulunmadı' = 'No eligible patches to install'
    'Kurulacak önerilen sürücü bulunmadı' = 'No recommended drivers to install'
    'Atlanan veya doğrulanamayan sürücüler var' = 'Some drivers were skipped or could not be verified'
    'Güncellemeler tamamlandı' = 'Updates complete'
    'İsteğe bağlı' = 'Optional'
    'Önerilir' = 'Recommended'
    'İnceleyin' = 'Review'
    'Kapatılabilir' = 'Can be disabled'
    'Kapatmayın' = 'Keep enabled'
    'Yüksek' = 'High'
    'Orta' = 'Medium'
    'Düşük' = 'Low'
    'Bilinmiyor' = 'Unknown'
    'Ölçülmedi' = 'Not measured'
    'Windows Update sürücü kataloğu' = 'Windows Update driver catalog'
    'Windows Update Agent sürücü kataloğu' = 'Windows Update Agent driver catalog'
    'Windows Update Agent yazılım kataloğu' = 'Windows Update Agent software catalog'
    'Microsoft Store: WinGet msstore kaynağında eşleşen paketler' = 'Microsoft Store: packages matched in the WinGet msstore source'
    'WinGet kaynağında eşleşen kurulu programlar' = 'Installed programs matched in the WinGet source'
    'Windows Update tarafından otomatik dağıtıma sunulan uyumlu sürücüler' = 'Compatible drivers offered by Windows Update for automatic installation'
    'Windows Update kurulumu tamamladı. Etkin sürüm yeniden başlatmadan sonra kontrol edilecek.' = 'Windows Update completed the installation. Uptoday will check the active version after a restart.'
    'Windows Update kurulumu bildirdi ancak beklenen etkin sürüm veya aygıt durumu doğrulanamadı.' = 'Windows Update reported an installation, but Uptoday could not verify the expected active version or device status.'
    'Önceki güncellemeler için Windows yeniden başlatılmalı.' = 'Restart Windows to finish applying earlier updates.'
    'Ağ bağlantısı yok.' = 'No network connection.'
    'İsteğe bağlı sürücü. Uygulamalar > Sürücüler bölümünde seçip onaylayabilirsiniz.' = 'Optional driver. Select and approve it under Apps > Drivers.'
    'İsteğe bağlı sürücü listesi doğrulanamadı.' = 'The optional driver list could not be verified.'
    'Paketin otomatik kurulum kapsamı doğrulanamadı.' = 'Uptoday could not verify whether the package qualifies for automatic installation.'
    'BIOS, UEFI ve firmware paketleri sessizce kurulmaz.' = 'BIOS, UEFI, and firmware packages require manual installation.'
    'Etkileşimsiz kurulum desteği doğrulanamadı.' = 'Uptoday could not verify support for unattended installation.'
    'Aygıtın tam donanım kimliği veya durumu doğrulanamadı.' = 'The full hardware ID or device status could not be verified.'
    'Bu çalışmada aynı aygıt için bir paket işlendi.' = 'A package for the same device was already processed during this run.'
    'Sürücünün etkin sürümü henüz doğrulanmadı.' = 'The active driver version is still unverified.'
    'Windows önce yeniden başlatılmalı.' = 'Restart Windows first.'
    'Başka bir Windows güncellemesi kuruluyor.' = 'Another Windows update is installing.'
    'Windows Update indirmeyi tamamlamadı.' = 'Windows Update did not finish the download.'
    'Windows Update kurulumu uyarılarla tamamladı.' = 'Windows Update completed the installation with warnings.'
    'Windows Update kurulumu tamamlamadı.' = 'Windows Update did not finish the installation.'
    'Kalan yamalar yeniden başlatmadan sonra değerlendirilecek.' = 'Uptoday will check the remaining patches after a restart.'
    'Önceki paketin bağlantı veya kurulum engeli devam ediyor.' = 'The previous package is still blocked by a connection or installation issue.'
    'Kurulu sürüm değişti veya yeniden doğrulanamadı.' = 'The installed version changed or could not be verified again.'
    'Kurulumun bu kullanıcıya ait olduğu doğrulanamadı.' = 'Uptoday could not verify that the installation belongs to this user.'
    'Kullanıcı kapsamında HTTPS ve SHA-256 bilgisi olan desteklenen sessiz yükleyici bulunamadı.' = 'No supported silent installer with HTTPS and SHA-256 was found for this user.'
    'Kurulu sürüm güncellemeden sonra doğrulandı.' = 'The installed version was verified after the update.'
    'WinGet başarılı döndü ancak yeni kurulu sürüm doğrulanamadı.' = 'WinGet reported success, but Uptoday could not verify the new installed version.'
    'Başka bir sessiz uygulama güncellemesi sürüyor.' = 'Another background app update is in progress.'
    'Paket uygulanabilir bir zorunlu yazılım güncellemesi değil.' = 'The package is not an applicable mandatory software update.'
    'Kullanıcı geçici dosyaları' = 'User temporary files'
    'Windows geçici dosyaları' = 'Windows temporary files'
    'Windows hata raporları' = 'Windows error reports'
    'Çökme dökümleri' = 'Crash dumps'
    'Ekran kartı gölgelendirici önbelleği' = 'GPU shader cache'
    'Eski Windows günlükleri' = 'Old Windows logs'
    'Teslim İyileştirme önbelleği' = 'Delivery Optimization cache'
    'Geri Dönüşüm Kutusu' = 'Recycle Bin'
    'Önceki Windows kurulumu' = 'Previous Windows installation'
    'Sitelerden indirilmiş geçici dosyalar. Şifreler, geçmiş ve oturumlar silinmez.' = 'Temporary website files. Passwords, browsing history, and sessions are kept.'
    'Programların bıraktığı geçici dosyalar (2 günden eski).' = 'Temporary files left by apps (older than two days).'
    'Windows ve kurulumların geçici dosyaları (2 günden eski).' = 'Temporary Windows and setup files (older than two days).'
    'Çöken programlar için oluşturulmuş hata raporları.' = 'Error reports created for apps that crashed.'
    'Mavi ekran ve program çökmesi dökümleri. Yalnızca çökmenin nedeni araştırılacaksa gerekir.' = 'Crash dumps from blue screens and app crashes. Keep them to investigate crashes.'
    'Oyunların derlenmiş grafik önbelleği; yeniden oluşturulur (oyunlar ilk açılışta kısa süre takılabilir).' = 'Games rebuild this graphics cache. The first launch may stutter briefly.'
    'Windows kurulum ve bakım günlükleri (30 günden eski).' = 'Windows setup and maintenance logs (older than 30 days).'
    'Windows güncellemelerinin paylaşım önbelleği; gerekirse yeniden indirilir.' = 'Shared Windows Update cache. Windows downloads needed files again.'
    'Silinmiş dosyalar. Boşaltılınca geri getirilemez.' = 'Deleted files. Emptying the Recycle Bin permanently deletes them.'
    'Windows.old ve yükseltme artıkları. Silinince önceki Windows sürümüne geri dönülemez.' = 'Windows.old and upgrade leftovers. Deleting them prevents rollback to the previous version.'
    'Disk Temizleme bu Windows''ta bulunamadı.' = 'Disk Cleanup is unavailable on this PC.'
    'Temizlenen miktar doğrulanamadı.' = 'The amount cleaned could not be verified.'
    'Bazı konumlara erişilemedi ya da tarama sınırına ulaşıldı.' = 'Some locations were inaccessible, or the scan reached its limit.'
    'Windows bazı öğeleri bırakmış; Windows bu öğeler için ayrı bir neden bildirmedi.' = 'Windows kept some items without giving a reason.'
    'Diğer öğeler' = 'Other items'
    'Listede ilk 50 ayrıntı gösteriliyor.' = 'Showing the first 50 details.'
    'Program' = 'App'
    'Uyarı' = 'Warning'
    'Eksik tarama' = 'Incomplete scan'
    'Korunuyor' = 'Protected'
    'Klasör' = 'Folder'
    'İnceleme adayı' = 'Review candidate'
    'Kurulu program kaydının adı aramayla eşleşiyor.' = 'The installed program name matches the search.'
    'Kurulu Store paketinin adı aramayla eşleşiyor.' = 'The installed Store package name matches the search.'
    'Bazı konumlar tam okunamadı. Sonuçlar eksik olabilir.' = 'Some locations could not be fully read. Results may be incomplete.'
    'Aynı içerik' = 'Identical content'
    'Muhtemel kopya' = 'Possible duplicate'
    'Yarım indirme adayı' = 'Potential partial download'
    'Eski indirme' = 'Old download'
    'Büyük dosya' = 'Large file'
    '30 gündür değişmeyen indirme parçası. Devam eden indirmeleri kontrol edin.' = 'Partial download unchanged for at least 30 days. Check for active downloads.'
    'İndirilenler klasöründe 30 günden eski kurulum dosyası veya arşiv.' = 'Installer or archive in Downloads that is older than 30 days.'
    'Windows sanal belleği; Windows yönetir, silmeyin.' = 'Windows virtual memory. This file is managed by Windows.'
    'Hazırda bekletme dosyası; Windows yönetir. Hazırda bekletmeyi kapatmak bu yeri boşaltır.' = 'Windows hibernation file. Disabling hibernation frees this space.'
    'Dosya yolu doğrulanamadı.' = 'The file path could not be verified.'
    'Yalnızca dosyalar taşınabilir.' = 'Only files can be moved.'
    'Sistem dosyası taşınmaz.' = 'System files cannot be moved.'
    'Dosya taramadan sonra değişti. Yeniden çözümleyin.' = 'The file changed after the scan. Run the analysis again.'
    'Dosya yolu bağlantı veya çevrimdışı konum içeriyor.' = 'The file path includes a link or an offline location.'
    'Dosya bağlantı veya bulut yer tutucusu.' = 'The file is a link or cloud placeholder.'
    'Bu sürücüde Geri Dönüşüm Kutusu kullanılamıyor veya dosya kapasiteye sığmıyor.' = 'The Recycle Bin is unavailable on this drive or the file is too large for it.'
    'Dosya kaynak konumda duruyor.' = 'The file is still in its original location.'
    'Yerel bir dosya değil.' = 'This is not a local file.'
    'Yalnızca Masaüstü, Belgeler, İndirilenler, Resimler, Videolar ve Müzik klasörlerindeki dosyalar taşınabilir.' = 'Only files in Desktop, Documents, Downloads, Pictures, Videos, and Music can be moved.'
    'Gizli klasördeki dosyalar taşınmaz.' = 'Files in hidden folders cannot be moved.'
    'Program dosyası taşınmaz.' = 'Program files cannot be moved.'
    'Windows veya yaygın programların ortak klasörü' = 'Shared folder used by Windows or common apps'
    'Bağlantı (junction) klasörü' = 'Junction folder'
    'Kurulu bir program bu klasörü kullanıyor' = 'An installed app uses this folder'
    'Program klasörü tam doğrulanamadı' = 'The program folder could not be fully verified'
    'Çalışan program dosyaları (.exe) içeriyor; programı Ayarlar > Uygulamalar''dan kaldırın' = 'Contains executable files (.exe). Uninstall the app from Settings > Apps'
    'Yalnızca kullanıcı uygulama verisi altındaki adaylar taşınabilir.' = 'Only candidates under the user''s app data folder can be moved.'
    'İçerik tam doğrulanamadı.' = 'The contents could not be fully verified.'
    'Çalıştırılabilir dosya veya korumalı öğe içeriyor.' = 'Contains an executable file or protected item.'
    'Son 90 gün içinde değişmiş.' = 'Modified in the last 90 days.'
    'Ortak veri veya paket klasörü. Yalnızca inceleyin.' = 'Shared data or package folder. Review only.'
    'Program ilişkisi taşıma için yeterince belirgin değil.' = 'The association with an app is too uncertain to move it.'
    'Kısmi eşleşme. Yalnızca inceleyin.' = 'Partial match. Review only.'
    'Kaldırma işleminden sonra yeniden kullanılmış. Yalnızca inceleyin.' = 'Used again after uninstallation. Review only.'
    'İçerik en az 90 gündür değişmemiş.' = 'Contents have been unchanged for at least 90 days.'
    'Klasör adı aramayla eşleşiyor.' = 'The folder name matches the search.'
    'Haberler' = 'News'
    'Hava Durumu' = 'Weather'
    'Bing Arama' = 'Bing Search'
    'Yardım Alın' = 'Get Help'
    'İpuçları' = 'Tips'
    'Microsoft 365 (Office) tanıtımı' = 'Microsoft 365 (Office) intro'
    'Geri Bildirim Merkezi' = 'Feedback Hub'
    'Haritalar' = 'Maps'
    '3D Görüntüleyici' = '3D Viewer'
    'Karma Gerçeklik Portalı' = 'Mixed Reality Portal'
    'Kişiler' = 'People'
    'Mesajlaşma' = 'Messaging'
    'Mobil Planlar' = 'Mobile Plans'
    'Cüzdan' = 'Wallet'
    'Filmler ve TV' = 'Movies & TV'
    'Telefon Bağlantısı' = 'Phone Link'
    'Outlook (yeni)' = 'Outlook (new)'
    'Microsoft Teams (kişisel)' = 'Microsoft Teams (personal)'
    'Ses Kaydedici' = 'Sound Recorder'
    'Saat (Alarmlar)' = 'Clock (Alarms)'
    'Medya Oynatıcı' = 'Media Player'
    'Xbox uygulaması' = 'Xbox app'
    'King oyunları' = 'King games'
    'Finans' = 'Finance'
    'Spor' = 'Sports'
    'Posta ve Takvim (eski)' = 'Mail and Calendar (legacy)'
    'Haber akışı uygulaması.' = 'News feed app.'
    'Hava durumu uygulaması.' = 'Weather app.'
    'Bing arama uygulaması.' = 'Bing search app.'
    'Microsoft destek sohbeti.' = 'Microsoft support chat.'
    'Windows tanıtım ipuçları.' = 'Tips for getting started with Windows.'
    'Kart oyunları (reklamlı); oynuyorsanız bırakın.' = 'Ad-supported card games. Keep if you play them.'
    'Office satın alma/başlatma kısayolu; kurulu Office''i etkilemez.' = 'A shortcut to buy or open Office. Removing it leaves installed Office apps intact.'
    'Microsoft''a geri bildirim gönderme.' = 'Sends feedback to Microsoft.'
    'Çevrimdışı haritalar.' = 'Offline maps.'
    '3D model görüntüleyici.' = '3D model viewer.'
    'VR gözlük kurulumu.' = 'Sets up VR headsets.'
    'Eski kişi listesi uygulaması.' = 'Legacy contacts app.'
    'Skype kapatıldı.' = 'Skype has been retired.'
    'Eski mesajlaşma uygulaması.' = 'Legacy messaging app.'
    'Hücresel veri planları.' = 'Cellular data plans.'
    'Eski ödeme uygulaması.' = 'Legacy payments app.'
    'Kullanımdan kalkan sesli asistan.' = 'Retired voice assistant.'
    'Film kiralama/oynatma; video dosyaları Medya Oynatıcı ile de açılır.' = 'Rents and plays movies. Media Player can also open video files.'
    'Video düzenleyici.' = 'Video editor.'
    'Yazılımcı panosu.' = 'Developer dashboard.'
    'İş akışı otomasyonu.' = 'Workflow automation.'
    'Ebeveyn denetimi.' = 'Parental controls.'
    'Yapılacaklar listesi.' = 'To-do list.'
    'Telefonu bilgisayara bağlar.' = 'Links your phone to your PC.'
    'Yeni Outlook posta uygulaması; Office Outlook''unu etkilemez.' = 'New Outlook mail app. Removing it leaves Outlook from Office intact.'
    'Görüntülü görüşme. İş veya okul için Teams kullanıyorsanız KALDIRMAYIN.' = 'Video calls. Keep this app if you use Teams for work or school.'
    'Görüntülü görüşme.' = 'Video calls.'
    'Yapay zekâ asistanı.' = 'AI assistant.'
    'Mikrofon kaydı.' = 'Microphone recording.'
    'Alarm, zamanlayıcı, odaklanma.' = 'Alarms, timers, and focus sessions.'
    'Müzik/video oynatıcı; başka oynatıcı kullanıyorsanız kaldırılabilir.' = 'Music and video player. You can remove it if you use another player.'
    'Game Pass ve Xbox oyunları için gerekli.' = 'Required for Game Pass and Xbox games.'
    'Oyun içi kayıt/ekran görüntüsü (Win+G). Bazı oyunlar bunu ister.' = 'In-game recording and screenshots (Win+G). Some games need it.'
    'Önceden yüklenmiş reklam oyunu.' = 'Preinstalled ad-supported game.'
    'Önceden yüklenmiş olabilir.' = 'May have been preinstalled.'
    'Önceden yüklenmiş olabilir; kullanıyorsanız bırakın.' = 'May have been preinstalled. Keep if you use it.'
    'Eski borsa/finans uygulaması.' = 'Legacy stock market and finance app.'
    'Eski spor haberleri uygulaması.' = 'Legacy sports news app.'
    'Sunum/hikâye uygulaması.' = 'Presentation and storytelling app.'
    'Eski Xbox uygulaması (yerini Xbox uygulaması aldı).' = 'Legacy app replaced by the Xbox app.'
    'Microsoft desteği bitti; postanızı başka uygulamada okuyorsanız kaldırılabilir.' = 'Microsoft support ended. You can remove it if you use another mail app.'
}

function Get-UptodayUiStatus([string]$Text) {
    if (-not $Text -or (Get-UptodayLanguage) -ne 'en') { return $Text }
    if ($script:UptodayUiTextEnglish.ContainsKey($Text)) { return $script:UptodayUiTextEnglish[$Text] }
    if ($Text -match '^(?<app>.+) önbelleği$') { return "$($Matches.app) cache" }
    if ($Text -match '^(?<app>.+) \(bilinen klasör adı\)$') { return "$($Matches.app) (known folder name)" }
    if ($Text -match '^(?<app>.+) \(ad benzerliği\)$') { return "$($Matches.app) (similar name)" }
    if ($Text -match '^(?<date>\d{2}\.\d{2}\.\d{4}) tarihinde kaldırıldı\. İçerik o tarihten beri değişmedi\.$') {
        return "Uninstalled on $($Matches.date). Contents have not changed since then."
    }
    if ($Text -match '^En az (?<days>\d+) gündür değişmemiş\. Kurulu program veya çalışan süreç bağlantısı saptanmadı\.$') {
        return "Unchanged for at least $($Matches.days) days. Uptoday found no associated installed app or running process."
    }
    if ($Text -match '^En az (?<days>\d+) gündür değişmemiş Store veri klasörü\. Eşleşen kurulu kullanıcı paketi bulunamadı\.$') {
        return "Store data folder unchanged for at least $($Matches.days) days. No matching package is installed for this user."
    }
    if ($Text -match '^(?<count>\d+) dosyanın tam SHA-256 özeti eşleşti\. Bir kopyayı saklayın\.$') {
        return "$($Matches.count) files have identical SHA-256 hashes. Keep one copy."
    }
    if ($Text -match '^(?<count>\d+) dosyanın yalnızca boyutu ve içerik örnekleri eşleşti\.$') {
        return "Only the size and sampled content of $($Matches.count) files matched."
    }
    if ($Text -match '^(?<message>.*) (?<code>\(0x[0-9A-F]{8}\))$') {
        $message, $code = $Matches.message, $Matches.code
        if ($script:UptodayUiTextEnglish.ContainsKey($message)) { return "$($script:UptodayUiTextEnglish[$message]) $code" }
    }
    return $Text
}

function Start-SistemOzeti {
    [void](Start-Is -Baslik 'Genel Bakış yükleniyor' -Parametre ([bool]$script:FarkliHesap) -Kod {
        $Sync.Sonuc = [pscustomobject]@{ Gecmis = (Get-GuncellemeGecmisi -KullaniciKayitlariniGizle:$P); Ozet = (Get-KayitliSistemOzeti) }
    } -Bitince {
        Set-GuncellemeGecmisPaneli $Sync.Sonuc.Gecmis
        Update-GenelBakis $Sync.Sonuc.Ozet
    })
}
function Start-SaglikTaramasi {
    [void](Start-Is -Baslik 'Bilgisayar taranıyor' -Kod { $Sync.Sonuc = Get-KayitliSistemOzeti -Yenile } -Bitince { Update-GenelBakis $Sync.Sonuc })
}

function Start-GuncellemeGecmisi {
    [void](Start-Is -Baslik 'Güncelleme kayıtları okunuyor' -Parametre ([bool]$script:FarkliHesap) -Kod {
        $Sync.Sonuc = Get-GuncellemeGecmisi -KullaniciKayitlariniGizle:$P
    } -Bitince { Set-GuncellemeGecmisPaneli $Sync.Sonuc })
}

function Set-GuncellemeGecmisPaneli($Sonuc) {
    if (-not $Sonuc) { return }
    $anahtar = $UI.GuncellemeGecmisSecim.SelectedItem.Anahtar
    $UI.GuncellemeKaynakGrid.ItemsSource = @(foreach ($kaynak in $Sonuc.Kaynaklar) {
        $gorunum = $kaynak.PSObject.Copy()
        $gorunum.Ad = Get-UptodayUiStatus $kaynak.Ad
        $gorunum.Durum = Get-UptodayUiStatus $kaynak.Durum
        $gorunum.Kurulum = Get-UptodayText $kaynak.Kurulum ($kaynak.Kurulum -replace '^(\d+) paket( · )', '$1 packages$2')
        $gorunum
    })
    $UI.GuncellemeYenidenBaslat.Text = switch ($Sonuc.YenidenBaslat) {
        'Gerekli' { (Get-UptodayText 'Yeniden başlatma gerekiyor. Açık çalışmalarınızı kaydedin.' 'A restart is required. Save your open work.') }
        'Doğrulanamadı' { (Get-UptodayText 'Yeniden başlatma durumu doğrulanamadı.' 'The restart status could not be verified.') }
        default { (Get-UptodayText 'Bekleyen yeniden başlatma yok.' 'No restart is pending.') }
    }
    $UI.GuncellemeYenidenBaslat.Foreground = Get-Firca $(if ($Sonuc.YenidenBaslat -eq 'Gerekli') { '#92400E' } else { '#475569' })
    $uyarilar = @(if ($Sonuc.Okunamayan) { (Get-UptodayText 'Bazı güncelleme kayıtları okunamadı.' 'Some update records could not be read.') }
        if ($Sonuc.FarkliHesap) { (Get-UptodayText 'Uptoday farklı bir yönetici hesabıyla çalışıyor. Oturum sahibinin kişisel güncelleme kayıtları gösterilemiyor.' 'Uptoday is running under a different administrator account. The signed-in user''s personal update history cannot be shown.') })
    $UI.GuncellemeKayitUyarisi.Text = $uyarilar -join ' '
    $UI.GuncellemeKayitUyarisi.Visibility = if ($uyarilar.Count) { 'Visible' } else { 'Collapsed' }
    $gecmis = @(foreach ($kayit in $Sonuc.Gecmis) {
        $gorunum = $kayit.PSObject.Copy()
        $gorunum.Etiket = @($kayit.Etiket -split ' · ', 3 | ForEach-Object { Get-UptodayUiStatus $_ }) -join ' · '
        $gorunum
    })
    $UI.GuncellemeGecmisSecim.ItemsSource = $gecmis
    $UI.GuncellemeGecmisSecim.IsEnabled = $gecmis.Count -gt 0
    $secili = $gecmis | Where-Object Anahtar -eq $anahtar | Select-Object -First 1
    if ($secili) { $UI.GuncellemeGecmisSecim.SelectedItem = $secili }
    elseif ($Sonuc.Gecmis.Count) { $UI.GuncellemeGecmisSecim.SelectedIndex = 0 }
    Show-GuncellemeGecmisAyrintisi
}

function Show-GuncellemeGecmisAyrintisi {
    $r = $UI.GuncellemeGecmisSecim.SelectedItem
    $UI.GuncellemePaketGrid.ItemsSource = @(foreach ($paket in $r.Paketler) {
        if (-not $paket) { continue }
        $gorunum = $paket.PSObject.Copy()
        $gorunum.Durum = Get-UptodayUiStatus $paket.Durum
        $gorunum.Neden = Get-UptodayUiStatus $paket.Neden
        $gorunum.Surum = Get-UptodayText $paket.Surum ($paket.Surum -replace '(^| → )Hedef ', '$1Target ')
        $gorunum
    })
    $UI.GuncellemePaketGrid.Visibility = if ($r -and $r.Paketler.Count) { 'Visible' } else { 'Collapsed' }
    if (-not $r) {
        $UI.GuncellemeGecmisOzet.Text = (Get-UptodayText 'Henüz güncelleme kaydı yok.' 'No update history yet.')
        $UI.GuncellemeGecmisNeden.Text = ''
        return
    }
    $UI.GuncellemeGecmisOzet.Text = Get-UptodayUiStatus $r.Durum
    if ($r.Islem -match 'tarama') {
        if ($r.Paketler.Count) { $UI.GuncellemeGecmisOzet.Text += (Get-UptodayText " · $($r.Paketler.Count) aday" " · $($r.Paketler.Count) candidates") }
    } elseif ($r.Paketler.Count -or $r.HaricTutulanSayisi) {
        $UI.GuncellemeGecmisOzet.Text += (Get-UptodayText " · $($r.Kurulan) kuruldu · $($r.Atlanan) atlandı" " · $($r.Kurulan) installed · $($r.Atlanan) skipped")
        if ($r.OnayBekleyen) { $UI.GuncellemeGecmisOzet.Text += (Get-UptodayText " · $($r.OnayBekleyen) onay bekliyor" " · $($r.OnayBekleyen) awaiting approval") }
    }
    $UI.GuncellemeGecmisNeden.Text = @(if ($r.Neden) { Get-UptodayUiStatus $r.Neden }
        if ($r.Kapsam) { Get-UptodayUiStatus $r.Kapsam }
        if ($r.SonrakiDeneme) { (Get-UptodayText "Kayda geçen sonraki deneme zamanı $($r.SonrakiDeneme)." "Next recorded retry: $($r.SonrakiDeneme).") }
        if ($r.HaricTutulanSayisi) { (Get-UptodayText "$($r.HaricTutulanSayisi) paket hariç tutma listesinde." "$($r.HaricTutulanSayisi) packages on the exclusion list.") }
        if ($r.YenidenBaslat) { (Get-UptodayText 'Bu işlem yeniden başlatma gereksinimi bildirdi.' 'This operation reported that a restart was required.') }) -join ' '
}

# Günlük sürüm denetimi ayrı bir arka plan işinde: özet internet yanıtını beklemez, işlem yuvasını da tutmaz
$script:SurumDenetimi = $null
function Start-SurumDenetimi {
    $ss = [hashtable]::Synchronized(@{ Kuyruk = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'); Parametre = $null; YeniSurum = $null })
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $ss)
    $rs.SessionStateProxy.SetVariable('MotorYolu', $MotorYolu)
    $rs.SessionStateProxy.SetVariable('Kok', $Kok)
    $rs.SessionStateProxy.SetVariable('VeriKoku', (Get-VeriKlasoru))
    $rs.SessionStateProxy.SetVariable('ArayuzDili', (Get-UptodayLanguage))
    $rs.SessionStateProxy.SetVariable('SaltOkunur', [bool]$script:SaltOkunur)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($IsOnEki + "`ntry { `$Sync.YeniSurum = Get-YeniSurum } catch { `$Sync.YeniSurum = `$null }")   # günde bir kez, internet yoksa sessizce geçer
    $script:SurumDenetimi = @{ PS = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); Sync = $ss }
}
function Complete-SurumDenetimi {
    $d = $script:SurumDenetimi; $script:SurumDenetimi = $null
    try { [void]$d.PS.EndInvoke($d.Handle) } catch {}
    try { $d.PS.Dispose(); $d.Runspace.Close(); $d.Runspace.Dispose() } catch {}
    Show-GuncellemeBandi $d.Sync.YeniSurum
}

function New-DurumSatiri([int]$Ikon, [string]$Renk, [string]$Baslik, [string]$Deger) {
    $g = New-Object System.Windows.Controls.Grid
    $g.Margin = '0,0,0,6'
    foreach ($w in 'Auto', '*', '*') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new(1, $(if ($w -eq '*') { 'Star' } else { 'Auto' })); $g.ColumnDefinitions.Add($c) }
    $i = New-Ikon $Ikon $Renk 13; $i.Margin = '0,1,8,0'
    $b = New-Metin $Baslik '#1A1A1A'
    $d = New-Metin $Deger $Renk 12 'SemiBold'; $d.TextAlignment = 'Right'; $d.Margin = '12,0,0,0'
    [System.Windows.Controls.Grid]::SetColumn($b, 1); [System.Windows.Controls.Grid]::SetColumn($d, 2)
    [void]$g.Children.Add($i); [void]$g.Children.Add($b); [void]$g.Children.Add($d)
    return $g
}

function Set-DonanimTablosu($Liste) {
    $UI.DonanimPanel.Children.Clear()
    $UI.DonanimPanel.RowDefinitions.Clear()
    $UI.DonanimEkPanel.Children.Clear()
    $sira = @('İşlemci','Ekran kartları','RAM modülleri','Fiziksel depolama','Anakart','BIOS / UEFI','Monitörler','Pil')
    $ekler = @('Ağ bağdaştırıcıları','Ses aygıtları')
    $gruplar = @($Liste | Where-Object { $_ -and $_.Baslik -ne 'Bağlı donanımlar ve denetleyiciler' -and -not ($_.Baslik -eq 'Pil' -and $_.Durum -eq 'Bulunamadı') })
    $ana = @($gruplar | Where-Object { $_.Baslik -notin $ekler } | Sort-Object { $n = $sira.IndexOf($_.Baslik); if ($n -lt 0) { 99 } else { $n } })
    $i = 0
    foreach ($grup in @($ana + @($gruplar | Where-Object { $_.Baslik -in $ekler }))) {
        $ek = $grup.Baslik -in $ekler
        $grupBaslik = switch ($grup.Baslik) {
            'İşlemci' { Get-UptodayText $_ 'Processor' }
            'Ekran kartları' { Get-UptodayText $_ 'Graphics cards' }
            'RAM modülleri' { Get-UptodayText $_ 'Memory modules' }
            'Fiziksel depolama' { Get-UptodayText $_ 'Physical storage' }
            'Anakart' { Get-UptodayText $_ 'Motherboard' }
            'Monitörler' { Get-UptodayText $_ 'Monitors' }
            'Pil' { Get-UptodayText $_ 'Battery' }
            'Ağ bağdaştırıcıları' { Get-UptodayText $_ 'Network adapters' }
            'Ses aygıtları' { Get-UptodayText $_ 'Audio devices' }
            default { $_ }
        }
        $panel = New-Object System.Windows.Controls.StackPanel
        if (-not $ek) {
            $baslik = New-Metin $grupBaslik '#0F766E' 13 'SemiBold'
            $baslik.Margin = '0,0,0,3'
            [void]$panel.Children.Add($baslik)
        }
        if ($grup.Durum -ne 'Tamam') {
            $durum = switch ($grup.Durum) {
                'Doğrulanamadı' { Get-UptodayText $_ 'Could not verify' }
                'Bulunamadı' { Get-UptodayText $_ 'Not found' }
                default { $_ }
            }
            [void]$panel.Children.Add((New-Metin $durum '#6B7280'))
        } else {
            foreach ($d in @($grup.Kayitlar)) {
                $satir = New-Object System.Windows.Controls.StackPanel; $satir.Margin = '0,0,0,2'
                [void]$satir.Children.Add((New-Metin $d.Ad '#111827' 12 'SemiBold'))
                if ($d.Bilgi) { [void]$satir.Children.Add((New-Metin $d.Bilgi '#475569' 11)) }
                [void]$panel.Children.Add($satir)
            }
        }
        if ($ek) {
            $kart = New-Object System.Windows.Controls.Expander
            $kart.Header = $grupBaslik
            $kart.IsExpanded = $false
            $kart.Margin = '3,0,3,4'; $kart.Padding = '8,5'
            $kart.BorderBrush = Get-Firca '#E5E7EB'; $kart.BorderThickness = '1'; $kart.Background = Get-Firca '#FFFFFF'
            $kaydir = New-Object System.Windows.Controls.ScrollViewer
            $kaydir.MaxHeight = 120; $kaydir.VerticalScrollBarVisibility = 'Auto'
            $panel.Margin = '8,4,8,4'; $kaydir.Content = $panel
            $kart.Content = $kaydir
            [void]$UI.DonanimEkPanel.Children.Add($kart)
        } else {
            $kart = New-Object System.Windows.Controls.Border
            $kart.Margin = '3,0,3,6'; $kart.Padding = '10,6'
            $kart.CornerRadius = '10'; $kart.BorderBrush = Get-Firca '#E2E8F0'; $kart.BorderThickness = '1'; $kart.Background = Get-Firca '#FFFFFF'
            $kart.Child = $panel
            $satirNo = [int][math]::Floor($i / 2)
            if (($i % 2) -eq 0) {
                $row = New-Object System.Windows.Controls.RowDefinition; $row.Height = 'Auto'
                $UI.DonanimPanel.RowDefinitions.Add($row)
            }
            [System.Windows.Controls.Grid]::SetRow($kart,$satirNo)
            [System.Windows.Controls.Grid]::SetColumn($kart,($i % 2))
            [void]$UI.DonanimPanel.Children.Add($kart)
            $i++
        }
    }
    $eksik = @($Liste | Where-Object { $_.Durum -eq 'Doğrulanamadı' }).Count
    $UI.DonanimOzet.Text = if ($eksik) { (Get-UptodayText 'Tarama tamamlandı; bazı bileşenler doğrulanamadı.' 'The scan finished. Some components could not be verified.') } else { (Get-UptodayText 'Donanım bilgileri okundu.' 'Hardware information loaded.') }
}

function Restore-DonanimTablosu {
    $kayit = Get-DonanimKaydi
    if ($kayit) {
        Set-DonanimTablosu $kayit.Liste
        $UI.DonanimOzet.Text += (Get-UptodayText ' Son tarama: ' ' Last scan: ') + ([datetime]::Parse($kayit.Tarih)).ToString('dd.MM.yyyy HH:mm')
        $UI.BtnDonanimTara.Content = (Get-UptodayText 'Yeniden tara' 'Scan again')
    }
}

function Start-DonanimTarama {
    if ($script:Is) { return }
    $UI.DonanimOzet.Text = (Get-UptodayText 'Donanım bilgileri okunuyor...' 'Reading hardware information...')
    [void](Start-Is -Baslik 'Donanım ayrıntıları' -Kod {
        $liste = @(Get-DonanimAyrintilari)
        if (-not ($liste | Where-Object { $_.Durum -eq 'Tamam' })) { throw (Get-UptodayText 'Donanım sorguları sonuç vermedi.' 'Hardware queries returned no results.') }
        $Sync.Sonuc = Save-DonanimKaydi $liste
        Send-DonanimGeriBildirimi
    } -Bitince {
        Set-DonanimTablosu $Sync.Sonuc.Liste
        $UI.DonanimOzet.Text += (Get-UptodayText ' Son tarama: ' ' Last scan: ') + ([datetime]::Parse($Sync.Sonuc.Tarih)).ToString('dd.MM.yyyy HH:mm')
        $UI.BtnDonanimTara.Content = (Get-UptodayText 'Yeniden tara' 'Scan again')
    })
}

function Update-GenelBakis($o) {
    if (-not $o) { return }
    $script:SonOzetZamani = Get-Date
    $UI.OzetZamani.Text = if ($o.OlcumZamani) {
        (Get-UptodayText 'Son ölçüm: ' 'Last measured: ') + $o.OlcumZamani.ToString('dd.MM.yyyy HH:mm')
    } else { '' }

    # Sağlık puanı
    $UI.PuanMetin.Text = "$($o.Puan)"
    if ($o.Puan -ge 85)     { $renk = '#14B8A6'; $baslik = (Get-UptodayText 'Sisteminiz iyi durumda' 'Your PC is in good shape') }
    elseif ($o.Puan -ge 65) { $renk = '#D97706'; $baslik = (Get-UptodayText 'Birkaç konuya dikkat edin' 'A few items need attention') }
    else                    { $renk = '#DC2626'; $baslik = (Get-UptodayText 'Bakım gerekiyor' 'Maintenance needed') }
    $UI.PuanHalka.Stroke = Get-Firca $renk
    $oran = [math]::Max(0,[math]::Min(100,[double]$o.Puan)) / 100
    $UI.PuanHalka.Visibility = if ($oran -gt 0) { 'Visible' } else { 'Collapsed' }
    $dash = [System.Windows.Media.DoubleCollection]::new()
    if ($oran -lt 1) { $dash.Add([math]::Max(0.01,31.86*$oran)); $dash.Add([math]::Max(0.01,31.86*(1-$oran))) }
    $UI.PuanHalka.StrokeDashArray = $dash
    $UI.PuanMetin.Foreground = Get-Firca $renk
    $UI.PuanBaslik.Text = $baslik
    $sayi = @($o.Oneriler | Where-Object { $_ }).Count
    $eksik = ($null -eq $o.DefenderAcik -and -not $o.DigerAntivirus) -or (-not @($o.FizikselDisk).Count) -or (@($o.FizikselDisk | Where-Object { $_.Saglik -notin 'Healthy','Warning','Unhealthy' }).Count -gt 0)
    if ($o.UygulamaTaramaDurumu -in 'WingetYok','Baglanti','Denetlenemedi') { $eksik = $true }
    if ($null -eq $o.CokmeSayisi -or $null -eq $o.RamKullanim -or $null -eq $o.IslemciYuku -or
        -not $o.Diskler -or ($o.Diskler | Where-Object { $null -eq $_.BosGB })) { $eksik = $true }
    $UI.PuanAciklama.Text = if ($sayi) { (Get-UptodayText "$sayi bakım önerisi var." "$sayi maintenance recommendations.") } elseif ($eksik) { (Get-UptodayText 'Denetim tüm alanları doğrulayamadı.' 'The check could not verify every area.') } else { (Get-UptodayText 'Denetlenen alanlarda dikkat gerektiren durum görülmedi.' 'No issues found in the areas checked.') }
    if ($eksik) { $UI.PuanAciklama.Text += (Get-UptodayText ' Bazı sağlık bilgileri doğrulanamadı.' ' Some health information could not be verified.') }
    if ($sayi -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = (Get-UptodayText 'İncelenecek durumlar var' 'Some items need review') }
    elseif ($eksik -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = (Get-UptodayText 'Denetim kısmen tamamlandı' 'The check was partially completed') }
    # Hiç tarama ya da bakım yapılmadıysa puan gösterilmez; ilk açılışta "iyi durumda" demek yanıltıcı olur
    $taranmadi = -not ($o.SonTarama -or ($o.SonBakim -and ($o.SonBakim.Tarih -as [datetime])))
    $UI.BtnSaglikTara.Visibility = 'Visible'
    $UI.BtnSaglikTara.Content = if ($taranmadi) { (Get-UptodayText 'Taramayı başlat' 'Start scan') } else { (Get-UptodayText 'Yeniden tara' 'Scan again') }
    $UI.BtnSaglikTara.Style = $Pencere.FindResource($(if ($taranmadi) { 'AnaDugme' } else { 'IkincilDugme' }))
    if ($taranmadi) {
        $UI.PuanMetin.Text = '?'; $UI.PuanMetin.Foreground = Get-Firca '#6B7280'; $UI.PuanHalka.Visibility = 'Collapsed'
        $UI.PuanBaslik.Text = (Get-UptodayText 'Sağlık puanı için tarama yapın' 'Run a scan to see your health score')
        $UI.PuanAciklama.Text = (Get-UptodayText 'Bu bilgisayar henüz taranmadı. Tarama güvenlik, Windows ve uygulama güncellemeleri, çökmeler, aygıtlar ve diskleri denetler; 1-2 dakika sürer ve hiçbir şeyi değiştirmez.' 'This PC has not been scanned yet. The scan checks security, Windows and app updates, crashes, devices, and drives. It takes 1–2 minutes and makes no changes.')
        $sayi = 0   # öneriler de taramadan sonra gösterilir
    }

    # Son bakım
    if ($o.SonBakim -and ($o.SonBakim.Tarih -as [datetime])) {
        $t = [datetime]$o.SonBakim.Tarih
        $gun = [int]((Get-Date).Date - $t.Date).TotalDays
        $once = if ($gun -eq 0) { (Get-UptodayText 'bugün' 'today') } elseif ($gun -eq 1) { (Get-UptodayText 'dün' 'yesterday') } else { (Get-UptodayText "$gun gün önce" "$gun days ago") }
        $UI.SonBakimMetni.Text = "$($t.ToString('dd.MM.yyyy HH:mm')) ($once)"
        $UI.SonBakimDetay.Text = Get-SonBakimOzetMetni $o.SonBakim
        $script:SonRapor = [string]$o.SonBakim.Rapor
        $UI.BtnSonRaporGenel.Visibility = if ($script:SonRapor) { 'Visible' } else { 'Collapsed' }
    } else {
        $UI.SonBakimMetni.Text = (Get-UptodayText 'Henüz bakım yapılmadı' 'No maintenance yet')
        $UI.SonBakimDetay.Text = (Get-UptodayText 'İlk bakım 20-60 dakika sürebilir.' 'Your first maintenance run may take 20–60 minutes.')
        $script:SonRapor = $null
        $UI.BtnSonRaporGenel.Visibility = 'Collapsed'
    }

    # Sistem
    $UI.BilgiIsletim.Text    = (Get-UptodayText "$($o.Isletim) · derleme $($o.Derleme)" "$($o.Isletim) · build $($o.Derleme)")
    $UI.BilgiModel.Text      = $o.Model
    $UI.BilgiIslemci.Text = if ($null -ne $o.IslemciYuku) { (Get-UptodayText "$($o.Islemci) · %$($o.IslemciYuku) kullanımda" "$($o.Islemci) · $($o.IslemciYuku)% in use") } else { (Get-UptodayText "$($o.Islemci) · yük doğrulanamadı" "$($o.Islemci) · usage could not be verified") }
    $UI.BilgiBellek.Text     = if ($null -ne $o.RamKullanim) { (Get-UptodayText "$($o.RamGB) GB · %$($o.RamKullanim) kullanımda" "$($o.RamGB) GB · $($o.RamKullanim)% in use") } else { (Get-UptodayText "$($o.RamGB) GB · kullanım doğrulanamadı" "$($o.RamGB) GB · usage could not be verified") }
    $UI.BilgiEkranKarti.Text = (@($o.EkranKartlari) -join "`n")
    Set-SurucuUreticisi $o.SurucuUreticisi $o.SurucuAraclari
    $UI.BilgiAcikKalma.Text  = (Get-UptodayText "$($o.AcikGun) gün $($o.AcikSaat) saat önce" "$($o.AcikGun) days, $($o.AcikSaat) hours")


    # Güvenlik ve durum
    $UI.DurumPanel.Children.Clear()
    if ($o.DefenderAcik -ne $true -and $o.DigerAntivirus) { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#16A34A' (Get-UptodayText 'Antivirüs' 'Antivirus') $o.DigerAntivirus)) | Out-Null }
    elseif ($null -eq $o.DefenderAcik) { $mod = if ($o.DefenderModu -match 'Passive') { (Get-UptodayText 'Pasif mod' 'Passive mode') } else { (Get-UptodayText 'Doğrulanamadı' 'Could not verify') }; $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#6B7280' 'Windows Defender' $mod)) | Out-Null }
    elseif ($o.DefenderAcik)       { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#16A34A' 'Windows Defender' (Get-UptodayText 'Açık' 'On'))) | Out-Null }
    else                           { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#DC2626' 'Windows Defender' (Get-UptodayText 'KAPALI' 'OFF'))) | Out-Null }
    if ($null -ne $o.DefenderImzaGun) {
        $r = if ($o.DefenderImzaGun -le 3) { '#16A34A' } else { '#D97706' }
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE895 $r (Get-UptodayText 'Virüs tanımları' 'Virus definitions') $(if ($o.DefenderImzaGun -eq 0) { (Get-UptodayText 'Bugün güncellendi' 'Updated today') } else { (Get-UptodayText "$($o.DefenderImzaGun) gün önce" "$($o.DefenderImzaGun) days ago") }))) | Out-Null
    }
    if ($o.Haftalik.Kurulu -and -not $o.Haftalik.Etkin) {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#D97706' (Get-UptodayText 'Haftalık otomatik bakım' 'Weekly automatic maintenance') (Get-UptodayText 'Devre dışı' 'Disabled'))) | Out-Null
    } elseif ($o.Haftalik.Kurulu) {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#16A34A' (Get-UptodayText 'Haftalık otomatik bakım' 'Weekly automatic maintenance') (Get-UptodayText "Açık · $(Get-GunAdi $o.Haftalik.Gun) $($o.Haftalik.Saat)" "On · $(Get-GunAdi $o.Haftalik.Gun) $($o.Haftalik.Saat)"))) | Out-Null
    } else {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#6B7280' (Get-UptodayText 'Haftalık otomatik bakım' 'Weekly automatic maintenance') (Get-UptodayText 'Kapalı' 'Off'))) | Out-Null
    }

    # Diskler
    $UI.DiskPanel.Children.Clear()
    if (-not @($o.Diskler).Count) { [void]$UI.DiskPanel.Children.Add((New-Metin (Get-UptodayText 'Sürücü kullanım bilgisi alınamadı.' 'Drive usage information is unavailable.') '#6B7280')) }
    foreach ($d in $o.Diskler) {
        $s = New-Object System.Windows.Controls.StackPanel
        $s.Margin = '0,0,0,8'
        $ust = New-Object System.Windows.Controls.Grid
        $sol = New-Metin ("$($d.Harf)  $($d.Etiket)".Trim()) '#1A1A1A' 12 'SemiBold'
        $sag = New-Metin $(if ($null -ne $d.BosGB) { (Get-UptodayText "$($d.BosGB) GB boş / $($d.ToplamGB) GB" "$($d.BosGB) GB free / $($d.ToplamGB) GB") } else { (Get-UptodayText 'Boş alan doğrulanamadı' 'Free space could not be verified') }) '#5F5F5F' 12
        $sag.HorizontalAlignment = 'Right'
        foreach ($w in 'Star','Star') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new(1,$w); $ust.ColumnDefinitions.Add($c) }
        [System.Windows.Controls.Grid]::SetColumn($sag,1)
        $sag.TextAlignment = 'Right'; $sag.Margin = '8,0,0,0'
        [void]$ust.Children.Add($sol); [void]$ust.Children.Add($sag)
        $cubuk = New-Object System.Windows.Controls.ProgressBar
        $cubuk.Style = $Pencere.FindResource('DiskCubugu')
        $cubuk.Minimum = 0; $cubuk.Maximum = 100; $cubuk.Value = [double]$d.DoluYuzde; $cubuk.Margin = '0,3,0,0'
        # Gezgin'deki sürücü çubuğu renkleri
        $alan = if ($d.AlanDurumu) { $d.AlanDurumu } else { Get-DiskAlanDurumu $d.Harf $d.ToplamGB $d.BosGB }
        $cubuk.Foreground = Get-Firca $(if ($alan -eq 'Kritik') { '#DC2626' } elseif ($alan -eq 'Az') { '#D97706' } else { '#0EA5E9' })
        if ($null -eq $d.DoluYuzde) { $cubuk.Visibility = 'Collapsed' }
        [void]$s.Children.Add($ust); [void]$s.Children.Add($cubuk)
        [void]$UI.DiskPanel.Children.Add($s)
    }
    foreach ($f in $o.FizikselDisk) {
        $uyari = $f.Sicaklik -ge 70 -or $f.Asinma -ge 80
        $saglikli = $f.Saglik -eq 'Healthy' -and -not $uyari
        $ek = @()
        if ($f.Sicaklik) { $ek += "$($f.Sicaklik)°C" } else { $ek += (Get-UptodayText 'sıcaklık bilinmiyor' 'temperature unknown') }
        if ($null -ne $f.Asinma) { $ek += (Get-UptodayText "aşınma %$($f.Asinma)" "wear $($f.Asinma)%") }
        elseif ($f.Tur -eq 'SSD') { $ek += (Get-UptodayText 'aşınma bilinmiyor' 'wear unknown') }
        $sorunlu = $uyari -or $f.Saglik -in 'Warning','Unhealthy'
        $deger = $(if ($saglikli) { (Get-UptodayText 'Sağlıklı' 'Healthy') } elseif ($sorunlu) { (Get-UptodayText 'İnceleyin' 'Review') } else { (Get-UptodayText 'Doğrulanamadı' 'Could not verify') })
        if ($ek.Count) { $deger += ' · ' + ($ek -join ' · ') }
        [void]$UI.DiskPanel.Children.Add((New-DurumSatiri 0xEDA2 $(if ($saglikli) { '#16A34A' } elseif ($sorunlu) { '#DC2626' } else { '#6B7280' }) $f.Ad $deger))
    }
    if (-not @($o.FizikselDisk).Count) { [void]$UI.DiskPanel.Children.Add((New-Metin (Get-UptodayText 'Fiziksel disk sağlık bilgisi alınamadı.' 'Physical drive health information is unavailable.') '#6B7280')) }

    # Öneriler
    $UI.OneriPanel.Children.Clear()
    $UI.OneriKart.Visibility = if ($sayi) { 'Visible' } else { 'Collapsed' }
    if (-not $sayi) { return }
    $ilk = $true
    foreach ($m in $o.Oneriler) {
        $satir = New-Object System.Windows.Controls.DockPanel
        $satir.Margin = '0,0,0,12'
        $renk = if ($m.Oncelik -lt 30) { '#B91C1C' } elseif ($m.Oncelik -lt 65) { '#92400E' } else { '#475569' }
        $eylem = Get-OneriEylemi $m.Eylem
        if ($eylem) {
            $b = New-Object System.Windows.Controls.Button
            $b.Content = $eylem[0]; $b.Tag = $eylem[1]; $b.Margin = '12,0,0,0'; $b.VerticalAlignment = 'Top'
            $b.IsEnabled = -not $script:Is
            $b.Style = $Pencere.FindResource('IkincilDugme')
            $b.Add_Click({ param($k) Invoke-Guvenli { & $k.Tag } })
            [System.Windows.Controls.DockPanel]::SetDock($b, 'Right')
            [void]$satir.Children.Add($b)
        }

        $metin = New-Object System.Windows.Controls.StackPanel
        $baslik = if ($ilk) { (Get-UptodayText "Önce: $($m.Baslik)" "First: $($m.Baslik)") } else { $m.Baslik }
        [void]$metin.Children.Add((New-Metin $baslik $renk 14 'SemiBold'))
        [void]$metin.Children.Add((New-Metin $m.Neden '#475569' 13))
        [void]$satir.Children.Add($metin)
        [void]$UI.OneriPanel.Children.Add($satir)
        $ilk = $false
    }
}

function Get-OneriEylemi([string]$Eylem) {
    switch ($Eylem) {
        'Temizlik' {
            return @((Get-UptodayText 'Temizliği aç' 'Open cleanup'), { $UI.MenuArac.IsChecked = $true; $UI.AracSekmeTemizlik.IsSelected = $true })
        }
        'Uygulamalar' {
            return @((Get-UptodayText 'Güncellemeleri aç' 'Open updates'), { $UI.MenuUygulama.IsChecked = $true; $UI.UygulamaSekmeGuncelleme.IsSelected = $true })
        }
        'Suruculer' {
            return @((Get-UptodayText 'Sürücüleri aç' 'Open drivers'), { $UI.MenuUygulama.IsChecked = $true; $UI.UygulamaSekmeSurucu.IsSelected = $true })
        }
        'Donanim' { return @((Get-UptodayText 'Donanımı aç' 'Open hardware'), { Show-AltSayfa 'Donanim' }) }
        'Raporlar' { return @((Get-UptodayText 'Raporları aç' 'Open reports'), { Show-AltSayfa 'Rapor' }) }
        'Guvenilirlik' { return @((Get-UptodayText 'Güvenilirlik İzleyicisi' 'Reliability Monitor'), { Invoke-Arac 'perfmon.exe /rel' }) }
        'WindowsUpdate' { return @((Get-UptodayText 'Windows Update ayarları' 'Windows Update settings'), { Open-Adres 'ms-settings:windowsupdate' }) }
        'Guvenlik' { return @((Get-UptodayText 'Windows Güvenliği' 'Windows Security'), { Open-Adres 'windowsdefender:' }) }
        'Depolama' { return @((Get-UptodayText 'Depolama ayarları' 'Storage settings'), { Open-Adres 'ms-settings:storagesense' }) }
        'Uac' { return @((Get-UptodayText 'UAC ayarlarını aç' 'Open UAC settings'), { Invoke-Arac 'UserAccountControlSettings.exe' }) }
        'GorevYoneticisi' { return @((Get-UptodayText 'Görev Yöneticisi' 'Task Manager'), { Invoke-Arac 'taskmgr.exe' }) }
    }
}

function Get-GunAdi($Gun) {
    $adlar = @{ Monday = (Get-UptodayText 'Pazartesi' 'Monday'); Tuesday = (Get-UptodayText 'Salı' 'Tuesday'); Wednesday = (Get-UptodayText 'Çarşamba' 'Wednesday'); Thursday = (Get-UptodayText 'Perşembe' 'Thursday'); Friday = (Get-UptodayText 'Cuma' 'Friday'); Saturday = (Get-UptodayText 'Cumartesi' 'Saturday'); Sunday = (Get-UptodayText 'Pazar' 'Sunday') }
    if ($null -eq $Gun) { return '' }
    $ad = $adlar["$Gun"]
    if ($ad) { return $ad } else { return "$Gun" }
}
