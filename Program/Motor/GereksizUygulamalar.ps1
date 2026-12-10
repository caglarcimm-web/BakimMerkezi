# --- Gereksiz (Windows ile gelen) uygulamalar ------------------------------------------
# Yalnızca bu listedekiler önerilir. Store, Uygulama Yükleyicisi (winget), Fotoğraflar, Hesap Makinesi,
# Not Defteri, Terminal, Windows Güvenliği, Xbox kimlik bileşenleri ve çerçeve paketleri bilerek listede YOK.
# Oneri: 'Önerilir' = çoğu kişi kullanmaz (varsayılan seçili); 'İsteğe bağlı' = bazı kişiler kullanır (seçili gelmez).
$script:GereksizListe = @(
    ,@('Microsoft.BingNews',                    'Haberler',                     'Önerilir',     'Haber akışı uygulaması.')
    ,@('Microsoft.BingWeather',                 'Hava Durumu',                  'İsteğe bağlı', 'Hava durumu uygulaması.')
    ,@('Microsoft.BingSearch',                  'Bing Arama',                   'Önerilir',     'Bing arama uygulaması.')
    ,@('Microsoft.GetHelp',                     'Yardım Alın',                  'Önerilir',     'Microsoft destek sohbeti.')
    ,@('Microsoft.Getstarted',                  'İpuçları',                     'Önerilir',     'Windows tanıtım ipuçları.')
    ,@('Microsoft.MicrosoftSolitaireCollection','Solitaire Collection',         'İsteğe bağlı', 'Kart oyunları (reklamlı); oynuyorsanız bırakın.')
    ,@('Microsoft.MicrosoftOfficeHub',          'Microsoft 365 (Office) tanıtımı','Önerilir',   'Office satın alma/başlatma kısayolu; kurulu Office''i etkilemez.')
    ,@('Microsoft.WindowsFeedbackHub',          'Geri Bildirim Merkezi',        'Önerilir',     'Microsoft''a geri bildirim gönderme.')
    ,@('Microsoft.WindowsMaps',                 'Haritalar',                    'Önerilir',     'Çevrimdışı haritalar.')
    ,@('Microsoft.Microsoft3DViewer',           '3D Görüntüleyici',             'Önerilir',     '3D model görüntüleyici.')
    ,@('Microsoft.MixedReality.Portal',         'Karma Gerçeklik Portalı',      'Önerilir',     'VR gözlük kurulumu.')
    ,@('Microsoft.People',                      'Kişiler',                      'Önerilir',     'Eski kişi listesi uygulaması.')
    ,@('Microsoft.SkypeApp',                    'Skype',                        'Önerilir',     'Skype kapatıldı.')
    ,@('Microsoft.Messaging',                   'Mesajlaşma',                   'Önerilir',     'Eski mesajlaşma uygulaması.')
    ,@('Microsoft.OneConnect',                  'Mobil Planlar',                'Önerilir',     'Hücresel veri planları.')
    ,@('Microsoft.Wallet',                      'Cüzdan',                       'Önerilir',     'Eski ödeme uygulaması.')
    ,@('Microsoft.549981C3F5F10',               'Cortana',                      'Önerilir',     'Kullanımdan kalkan sesli asistan.')
    ,@('Microsoft.ZuneVideo',                   'Filmler ve TV',                'İsteğe bağlı',     'Film kiralama/oynatma; video dosyaları Medya Oynatıcı ile de açılır.')
    ,@('Clipchamp.Clipchamp',                   'Clipchamp',                    'Önerilir',     'Video düzenleyici.')
    ,@('Microsoft.Windows.DevHome',             'Dev Home',                     'Önerilir',     'Yazılımcı panosu.')
    ,@('Microsoft.PowerAutomateDesktop',        'Power Automate',               'Önerilir',     'İş akışı otomasyonu.')
    ,@('MicrosoftCorporationII.MicrosoftFamily','Microsoft Family',             'İsteğe bağlı', 'Ebeveyn denetimi.')
    ,@('Microsoft.Todos',                       'Microsoft To Do',              'İsteğe bağlı', 'Yapılacaklar listesi.')
    ,@('Microsoft.YourPhone',                   'Telefon Bağlantısı',           'İsteğe bağlı', 'Telefonu bilgisayara bağlar.')
    ,@('Microsoft.OutlookForWindows',           'Outlook (yeni)',               'İsteğe bağlı', 'Yeni Outlook posta uygulaması; Office Outlook''unu etkilemez.')
    ,@('MSTeams',                               'Microsoft Teams',              'İsteğe bağlı', 'Görüntülü görüşme. İş veya okul için Teams kullanıyorsanız KALDIRMAYIN.')
    ,@('MicrosoftTeams',                        'Microsoft Teams (kişisel)',    'İsteğe bağlı', 'Görüntülü görüşme.')
    ,@('Microsoft.Copilot',                     'Copilot',                      'İsteğe bağlı', 'Yapay zekâ asistanı.')
    ,@('Microsoft.WindowsSoundRecorder',        'Ses Kaydedici',                'İsteğe bağlı', 'Mikrofon kaydı.')
    ,@('Microsoft.WindowsAlarms',               'Saat (Alarmlar)',              'İsteğe bağlı', 'Alarm, zamanlayıcı, odaklanma.')
    ,@('Microsoft.ZuneMusic',                   'Medya Oynatıcı',               'İsteğe bağlı', 'Müzik/video oynatıcı; başka oynatıcı kullanıyorsanız kaldırılabilir.')
    ,@('Microsoft.GamingApp',                   'Xbox uygulaması',              'İsteğe bağlı', 'Game Pass ve Xbox oyunları için gerekli.')
    ,@('Microsoft.XboxGamingOverlay',           'Xbox Game Bar',                'İsteğe bağlı', 'Oyun içi kayıt/ekran görüntüsü (Win+G). Bazı oyunlar bunu ister.')
    ,@('*CandyCrush*',                          'Candy Crush',                  'Önerilir',     'Önceden yüklenmiş reklam oyunu.')
    ,@('king.com.*',                            'King oyunları',                'Önerilir',     'Önceden yüklenmiş reklam oyunu.')
    ,@('*TikTok*',                              'TikTok',                       'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('Disney.37853FC22B2CE',                  'Disney+',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('*Instagram*',                           'Instagram',                    'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('FACEBOOK.FACEBOOK',                     'Facebook',                     'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('FACEBOOK.317180B0BB486',                'Messenger',                    'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('SpotifyAB.SpotifyMusic',                'Spotify',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir; kullanıyorsanız bırakın.')
    ,@('AmazonVideo.PrimeVideo',                'Prime Video',                  'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('4DF9E0F8.Netflix',                      'Netflix',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('AdobeSystemsIncorporated.AdobePhotoshopExpress','Photoshop Express',   'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('Microsoft.BingFinance',                 'Finans',                       'Önerilir',     'Eski borsa/finans uygulaması.')
    ,@('Microsoft.BingSports',                  'Spor',                         'Önerilir',     'Eski spor haberleri uygulaması.')
    ,@('Microsoft.Office.Sway',                 'Sway',                         'İsteğe bağlı', 'Sunum/hikâye uygulaması.')
    ,@('Microsoft.XboxApp',                     'Xbox Console Companion',       'Önerilir',     'Eski Xbox uygulaması (yerini Xbox uygulaması aldı).')
    ,@('microsoft.windowscommunicationsapps',   'Posta ve Takvim (eski)',       'İsteğe bağlı', 'Microsoft desteği bitti; postanızı başka uygulamada okuyorsanız kaldırılabilir.')
    ,@('7EE7776C.LinkedInforWindows',           'LinkedIn',                     'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
)

function Get-GereksizUygulamalar {
    $kurulu = @(Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable })
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($s in $script:GereksizListe) {
        foreach ($p in @($kurulu | Where-Object { Test-Desen $_.Name $s[0] })) {
            if ($sonuc | Where-Object { $_.Paket -eq $p.PackageFullName }) { continue }
            $sonuc.Add([pscustomobject]@{ Ad = $s[1]; Oneri = $s[2]; Aciklama = $s[3]; Paket = $p.PackageFullName; Isim = $p.Name
                Pfn = $p.PackageFamilyName; GeriYuklenebilir = ($script:GeriYuklenemez -notcontains $p.Name) })
        }
    }
    return $sonuc.ToArray()
}

# Microsoft'un kullanımdan kaldırdığı, Store'dan artık geri yüklenemeyen uygulamalar
$script:GeriYuklenemez = 'Microsoft.SkypeApp','Microsoft.549981C3F5F10','Microsoft.People','Microsoft.Messaging',
    'Microsoft.Wallet','Microsoft.OneConnect','Microsoft.MixedReality.Portal','Microsoft.Microsoft3DViewer','microsoft.windowscommunicationsapps'

# Yalnızca bu kullanıcı için kaldırır; Microsoft Store'dan tekrar kurulabilir.
function Remove-GereksizUygulama {
    param([Parameter(Mandatory)][string]$Paket, [string]$Ad = $Paket, [string]$Pfn)
    # Güvenlik: yalnızca listede olan bir paket kaldırılabilir
    $isim = ($Paket -split '_')[0]
    if (-not ($script:GereksizListe | Where-Object { Test-Desen $isim $_[0] })) { Hata "Bu paket kaldırma listesinde değil: $isim"; return $false }
    try {
        Remove-AppxPackage -Package $Paket -ErrorAction Stop
        Tamam "Kaldırıldı: $Ad"
        # Geri yükleyebilmek için kayıt: tarih <tab> ad <tab> paket ailesi
        if (-not $Pfn) { $Pfn = ($isim + '_' + ($Paket -split '_')[-1]) }
        try {
            $kok = if (Test-Yonetici) { $script:Veri } else { Get-UptodayUserHistoryFolder -Olustur }
            $yol = Join-Path $kok 'Kaldirilanlar.txt'
            $dosya = Get-Item -LiteralPath $yol -Force -ErrorAction SilentlyContinue
            if ($dosya -and ($dosya.PSIsContainer -or ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
                throw 'Kaldırma geçmişi dosyası doğrulanamadı.'
            }
            Add-Content -LiteralPath $yol -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm')`t$Ad`t$Pfn" -Encoding UTF8 -ErrorAction Stop
        } catch { Uyari (Get-UptodayText 'Kaldırma sonucu geçmişe yazılamadı.' 'Could not save the removal to history.') }
        return $true
    }
    catch { Uyari "Kaldırılamadı: $Ad ($($_.Exception.Message))"; return $false }
}
