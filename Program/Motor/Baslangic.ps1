# --- Başlangıç programları ---------------------------------------------------------------
# Görev Yöneticisi'nin "Başlangıç" sekmesiyle aynı yöntem: kayıt silinmez, yalnızca
# StartupApproved altında açık/kapalı işaretlenir; istenince geri açılabilir.
$script:BaslangicKaynaklari = @(
    @{ Kaynak = 'Kullanıcı';         Tur = 'Kayit';  Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Onay = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Kaynak = 'Tüm kullanıcılar';  Tur = 'Kayit';  Yol = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run';             Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Kaynak = 'Tüm kullanıcılar';  Tur = 'Kayit';  Yol = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' }
    @{ Kaynak = 'Başlangıç klasörü'; Tur = 'Klasor'; Yol = [Environment]::GetFolderPath('Startup');                           Onay = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
    @{ Kaynak = 'Başlangıç klasörü'; Tur = 'Klasor'; Yol = [Environment]::GetFolderPath('CommonStartup');                     Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
)

# Öneri yalnızca doğrulanmış hedefin tam dosya adına ve varsa sürüm bilgisindeki yayıncıya bakar.
$script:BaslangicOnerileri = @(
    @{ Oneri = 'Kapatmayın'; Aciklama = 'Güvenlik durumunu izler. Kapatırsanız uyarılar veya durum simgesi görünmeyebilir.'; Dosyalar = @{
        'SecurityHealthSystray.exe' = '^Microsoft\b'
        'vgtray.exe'                = '^Riot Games\b'
        'egui.exe'                  = '^ESET\b'
        'AvastUI.exe'               = '^(Avast|Gen Digital)\b'
        'mbamtray.exe'              = '^Malwarebytes\b'
        'bdagent.exe'               = '^Bitdefender\b'
        'seccenter.exe'             = '^Bitdefender\b'
        'avpui.exe'                 = '^(AO |JSC )?Kaspersky\b'
        'avp.exe'                   = '^(AO |JSC )?Kaspersky\b'
        'NortonUI.exe'              = '^(Gen Digital|NortonLifeLock|Symantec|Norton)\b'
        'AVGUI.exe'                 = '^(AVG|Avast|Gen Digital)\b'
        'mcuicnt.exe'               = '^McAfee\b'
        'uiSeAgnt.exe'              = '^Trend Micro\b'
    }}
    @{ Oneri = 'Kapatmayın'; Aciklama = 'Donanım sürücüsü yardımcısı. Kapatırsanız ses ayarları, ekran profilleri veya dokunmatik yüzey hareketleri yüklenmeyebilir.'; Dosyalar = @{
        'RtkAudUService64.exe' = '^Realtek\b'
        'RAVBg64.exe'          = '^Realtek\b'
        'igfxtray.exe'         = '^Intel\b'
        'igfxpers.exe'         = '^Intel\b'
        'ETDCtrl.exe'          = '^ELAN\b'
        'SynTPEnh.exe'         = '^Synaptics\b'
        'nvcontainer.exe'      = '^NVIDIA\b'
        'NVIDIA Share.exe'     = '^NVIDIA\b'
        'NVIDIA app.exe'       = '^NVIDIA\b'
        'RtkNGUI64.exe'        = '^Realtek\b'
    }}
    @{ Oneri = 'İsteğe bağlı'; Aciklama = 'Donanım ayarlarını yönetir. Açılışta kapatılırsa bazı ayarlar, ışıklar veya kısayollar yüklenmeyebilir.'; Dosyalar = @{
        'lghub.exe'          = '^Logitech\b'
        'lghub_agent.exe'    = '^Logitech\b'
        'ArmouryCrate.exe'   = '^ASUS(?:TEK)?\b'
        'iCUE.exe'           = '^Corsair\b'
        'RadeonSoftware.exe' = '^(Advanced Micro Devices|AMD)\b'
        'RazerCentral.exe'   = '^Razer\b'
        'RazerAppEngine.exe' = '^Razer\b'
        'SteelSeriesGG.exe'  = '^SteelSeries\b'
        'SteelSeriesEngine.exe' = '^SteelSeries\b'
        'SteelSeriesGGEZ.exe' = '^SteelSeries\b'
    }}
    @{ Oneri = 'İsteğe bağlı'; Aciklama = 'Dosya eşitleme ve yedekleme yapar. Kapatırsanız değişiklikler uygulamayı açana kadar diğer cihazlara aktarılmayabilir.'; Dosyalar = @{
        'OneDrive.exe'       = '^Microsoft\b'
        'OneDrive.Sync.Service.exe' = '^Microsoft\b'
        'Dropbox.exe'        = '^Dropbox\b'
        'GoogleDriveFS.exe'  = '^Google\b'
        'iCloudDrive.exe'    = '^Apple\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Oyun istemcisi. Kapatırsanız oyun güncellemeleri ve arkadaş bildirimleri istemciyi açana kadar bekleyebilir.'; Dosyalar = @{
        'steam.exe'               = '^Valve\b'
        'EpicGamesLauncher.exe'   = '^Epic Games\b'
        'Battle.net.exe'          = '^Blizzard\b'
        'EADesktop.exe'           = '^(Electronic Arts|EA)\b'
        'Origin.exe'              = '^(Electronic Arts|EA)\b'
        'UbisoftConnect.exe'      = '^Ubisoft\b'
        'upc.exe'                = '^Ubisoft\b'
        'GalaxyClient.exe'        = '^GOG\b'
        'RiotClientServices.exe'  = '^Riot Games\b'
        'Blitz.exe'               = '^Blitz\b'
        'Overwolf.exe'            = '^Overwolf\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Mesajlaşma veya görüşme uygulaması. Uygulamayı açana kadar bildirim alamayabilirsiniz.'; Dosyalar = @{
        'Discord.exe'    = '^Discord\b'
        'Skype.exe'      = '^(Skype|Microsoft)\b'
        'Teams.exe'      = '^Microsoft\b'
        'ms-teams.exe'   = '^Microsoft\b'
        'Zoom.exe'       = '^Zoom\b'
        'WhatsApp.exe'   = '^(WhatsApp|Meta)\b'
        'Telegram.exe'   = '^Telegram\b'
        'Slack.exe'      = '^Slack\b'
        'Viber.exe'      = '^Viber\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Müzik veya video oynatır. Kapatırsanız oturum açınca hazır olmaz, gerektiğinde elle açabilirsiniz.'; Dosyalar = @{
        'Spotify.exe' = '^Spotify\b'
        'iTunes.exe'  = '^Apple\b'
        'vlc.exe'     = '^VideoLAN\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Tarayıcıyı önceden yükler. Kapatırsanız ilk açılış uzayabilir ve arka plan bildirimleri gecikebilir.'; Dosyalar = @{
        'msedge.exe' = '^Microsoft\b'
        'chrome.exe' = '^Google\b'
        'opera.exe'  = '^Opera\b'
        'brave.exe'  = '^Brave\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Güncelleyici veya arka plan yardımcısı. Kapatırsanız zamanlanmış kontroller ve eşitleme gecikebilir.'; Dosyalar = @{
        'AdobeCollabSync.exe' = '^Adobe\b'
        'Creative Cloud.exe'  = '^Adobe\b'
        'CCXProcess.exe'      = '^Adobe\b'
        'AdobeARM.exe'        = '^Adobe\b'
        'CCleaner.exe'        = '^(Piriform|Gen Digital|CCleaner)\b'
        'CCleaner64.exe'      = '^(Piriform|Gen Digital|CCleaner)\b'
        'jusched.exe'         = '^Oracle\b'
        'uTorrent.exe'        = '^BitTorrent\b'
        'BitTorrent.exe'      = '^BitTorrent\b'
        'qbittorrent.exe'     = '^(The qBittorrent project|qBittorrent)\b'
    }}
)

function Get-BaslangicOnerisi([string]$Yol, [string]$YolDurumu, [string]$Yayinci) {
    if ($YolDurumu -eq 'Bulunamadi') { return @('İnceleyin', 'Hedef dosyası bulunamadı; kaldırılmış veya taşınmış olabilir.') }
    if ($YolDurumu -ne 'Mevcut') { return @('İnceleyin', 'Başlangıç kaydının hedef dosyası doğrulanamadı.') }

    $dosya = [IO.Path]::GetFileName($Yol)
    foreach ($kural in $script:BaslangicOnerileri) {
        $beklenenYayinci = $kural.Dosyalar[$dosya]
        if (-not $beklenenYayinci) { continue }
        if ($Yayinci -and $Yayinci -notmatch $beklenenYayinci) {
            return @('İnceleyin', "Dosya adı ($dosya) ile sürüm bilgisindeki yayıncı ($Yayinci) uyuşmuyor.")
        }
        $gorev = switch -Regex ($dosya) {
            '^SecurityHealthSystray\.exe$' { 'Windows güvenlik durumunu bildirim alanında gösterir. Kapatırsanız durum simgesi görünmeyebilir.' }
            '^(SynTPEnh|ETDCtrl)\.exe$' { 'Dokunmatik yüzey hareketlerini yönetir. Kapatırsanız çok parmaklı hareketler çalışmayabilir.' }
            '^(RAVBg64|RtkAudUService64|RtkNGUI64)\.exe$' { 'Realtek ses sürücüsüne yardımcı olur. Kapatırsanız jak algılama ve ses profilleri etkilenebilir.' }
            '^NVIDIA (Share|app)\.exe$' { 'NVIDIA oyun içi araçlarını başlatır. Kapatırsanız kayıt kısayolları veya sürücü bildirimleri gecikebilir.' }
            '^(AdobeARM|jusched)\.exe$' { 'Güncelleyici yeni sürümleri denetler. Kapatırsanız güvenlik güncellemelerini elle kontrol edin.' }
            '^(uTorrent|BitTorrent|qbittorrent)\.exe$' { 'İndirmeleri ve paylaşımı sürdürür. Kapatırsanız aktarım uygulamayı açana kadar bekler.' }
            default { $kural.Aciklama }
        }
        return @($kural.Oneri, "$gorev Hedef: $dosya.")
    }
    return @('İnceleyin', "Hedef dosyası ($dosya) bilinen bir başlangıç uygulamasıyla eşleşmedi.")
}

function Get-ProgramYolu([string]$Komut) {
    $k = [Environment]::ExpandEnvironmentVariables("$Komut").Trim()
    if ($k.StartsWith('"')) { return $k.Substring(1, [math]::Max(0, $k.IndexOf('"', 1) - 1)) }
    $i = $k.IndexOf('.exe', [StringComparison]::OrdinalIgnoreCase)
    if ($i -gt 0) { return $k.Substring(0, $i + 4) }
    return ($k -split ' ')[0]
}

# Yalnizca kesin olarak yerel bir dosyaya isaret eden kayitlari degerlendir.
# Bagil komutlar, UNC, bilinmeyen degiskenler ve erisim hatalari sonuc vermez.
function Get-YolDenetimi([string]$Komut) {
    $yol = Get-ProgramYolu $Komut
    if ($yol -notmatch '^[A-Za-z]:\\' -or $yol -match '%' -or $yol -match '[*?]' -or $yol -notmatch '\.(exe|com|bat|cmd|ps1|vbs|js|lnk|sys|dll)$') { return 'Belirsiz' }
    try {
        $kok = [IO.Path]::GetPathRoot($yol)
        if (-not (Test-Path -LiteralPath $kok -PathType Container -ErrorAction Stop)) { return 'Belirsiz' }
        $dosya = Get-Item -LiteralPath $yol -ErrorAction Stop
        if ($dosya.PSIsContainer) { return 'Belirsiz' }
        return 'Mevcut'
    } catch [System.Management.Automation.ItemNotFoundException] { return 'Bulunamadi' }
    catch { return 'Belirsiz' }
}

function Get-BaslangicKalintilari {
    $magaza = Test-UptodayMagazaKurulumu
    foreach ($s in $script:BaslangicKaynaklari) {
        $kayitlar = @()
        if ($s.Yol -and (Test-Path -LiteralPath $s.Yol -ErrorAction Stop)) {
            if ($s.Tur -eq 'Kayit') {
                $anahtar = Get-Item -LiteralPath $s.Yol -ErrorAction Stop
                $kayitlar = @($anahtar.GetValueNames() | Where-Object { $_ })
                foreach ($ad in $kayitlar) {
                    $komut = [string]$anahtar.GetValue($ad)
                    if ((Get-YolDenetimi $komut) -eq 'Bulunamadi') {
                        # 32 bit kayıtta System32 yolu SysWOW64'e yönlenir; orada "bulunamadı" yanıltıcı olabilir
                        $silinebilir = ($ad -notmatch '[*?\[\]]') -and -not ($s.Yol -match 'WOW6432Node' -and $komut -match '\\System32\\')
                        [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Hedef dosyası bulunamadı'; Konum = $komut; Silinebilir = [bool]$silinebilir; Tur = 'Kayit'; Anahtar = $s.Yol }
                    }
                }
            } else {
                $dosyalar = @(Get-ChildItem -LiteralPath $s.Yol -File -Force -ErrorAction Stop | Where-Object Name -ne 'desktop.ini')
                $kayitlar = @($dosyalar | ForEach-Object Name)
                $kabuk = New-Object -ComObject WScript.Shell
                foreach ($f in $dosyalar | Where-Object Extension -eq '.lnk') {
                    try { $hedef = $kabuk.CreateShortcut($f.FullName).TargetPath } catch { continue }
                    if ($hedef -and (Get-YolDenetimi ('"' + $hedef + '"')) -eq 'Bulunamadi') {
                        [pscustomobject]@{ Ad = $f.Name; Kaynak = $s.Kaynak; Aciklama = 'Kısayolun hedefi bulunamadı'; Konum = $f.FullName; Silinebilir = $true; Tur = 'Kisayol'; Anahtar = $s.Yol }
                    }
                }
            }
        }
        if (-not $magaza -and (Test-Path -LiteralPath $s.Onay -ErrorAction Stop)) {
            $onay = Get-Item -LiteralPath $s.Onay -ErrorAction Stop
            foreach ($ad in @($onay.GetValueNames() | Where-Object { $_ -and $_ -notin $kayitlar })) {
                $silinebilir = $s.Yol -and ($ad -notmatch '[*?\[\]]') -and ($onay.GetValueKind($ad) -eq [Microsoft.Win32.RegistryValueKind]::Binary)
                if ($s.Tur -eq 'Klasor' -and -not (Test-Path -LiteralPath $s.Yol -PathType Container -ErrorAction Stop)) { $silinebilir = $false }
                [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Başlangıç onayı var, ilgili kayıt yok'; Konum = $s.Onay; Silinebilir = [bool]$silinebilir; Tur = 'Onay'; Anahtar = $s.Onay }
            }
        }
    }
}

function Remove-BaslangicOnayKalintisi {
    param([Parameter(Mandatory)][string]$Onay,[Parameter(Mandatory)][string]$Ad)
    if (Test-UptodayMagazaKurulumu) { throw (Get-UptodayText 'Başlangıç onayını Windows Ayarları üzerinden yönetin.' 'Manage startup approval in Windows Settings.') }
    if ([string]::IsNullOrWhiteSpace($Ad) -or $Ad -match '[*?\[\]]' -or -not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw 'Geçersiz başlangıç onay kaydı.' }
    # Kaynak yeniden okunur; yalnızca gerçekten karşılığı olmayan Binary onay değeri kaldırılabilir.
    $aday = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Ad -ieq $Ad -and $_.Konum -ieq $Onay })
    if ($aday.Count -ne 1) { throw 'Kayıt artık doğrulanmış bir kalıntı değil. Yeniden denetleyin.' }
    $anahtar = Get-Item -LiteralPath $Onay -ErrorAction Stop
    if ($anahtar.GetValueKind($Ad) -ne [Microsoft.Win32.RegistryValueKind]::Binary) { throw 'Başlangıç onay değeri doğrulanamadı.' }
    # Kullanıcı isteği: yedek tutulmaz, doğrudan silinir
    Remove-ItemProperty -LiteralPath $Onay -Name $Ad -ErrorAction Stop
    if ((Get-Item -LiteralPath $Onay -ErrorAction Stop).GetValueNames() -contains $Ad) { throw 'Başlangıç onayı kaldırılamadı.' }
    return $true
}

# Hedefi silinmiş Run kaydı ya da Başlangıç klasörü kısayolu doğrudan silinir (yedek tutulmaz)
function Remove-BaslangicKalintisi {
    param([Parameter(Mandatory)]$Kalinti)
    if ($Kalinti.Tur -eq 'Onay') { return Remove-BaslangicOnayKalintisi -Onay $Kalinti.Konum -Ad $Kalinti.Ad }
    if ($Kalinti.Tur -notin 'Kayit', 'Kisayol') { throw 'Geçersiz başlangıç kalıntısı.' }
    # Kaynak yeniden okunur; arada hedef dosya geri geldiyse silinmez
    $aday = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Tur -eq $Kalinti.Tur -and $_.Ad -ieq $Kalinti.Ad -and $_.Anahtar -ieq $Kalinti.Anahtar -and $_.Konum -eq $Kalinti.Konum })
    if ($aday.Count -ne 1) { throw 'Kayıt artık doğrulanmış bir kalıntı değil. Yeniden denetleyin.' }
    if ($Kalinti.Tur -eq 'Kayit') { Remove-ItemProperty -LiteralPath $Kalinti.Anahtar -Name $Kalinti.Ad -ErrorAction Stop }
    else { Remove-Item -LiteralPath $Kalinti.Konum -Force -ErrorAction Stop }
    return $true
}

# Kaldırılabilir tüm adaylar. Kayıt ve kısayollar önce gider; ardından boşta kalan onay değerleri de temizlenir.
function Test-BaslangicKalintisiMakine($Kalinti) {
    $Kalinti.Anahtar -like 'HKLM:\*' -or
        ($Kalinti.Tur -eq 'Kisayol' -and $Kalinti.Anahtar -and $Kalinti.Anahtar -ieq [Environment]::GetFolderPath('CommonStartup'))
}

function Remove-SeciliBaslangicKalintilari($Kayitlar) {
    $sayi = 0
    $hatalar = [Collections.Generic.List[string]]::new()
    foreach ($tur in 'Kayit','Kisayol','Onay') {
        foreach ($k in @($Kayitlar | Where-Object Tur -eq $tur)) {
            try { if (Remove-BaslangicKalintisi $k) { $sayi++ } }
            catch { $hatalar.Add("$($k.Ad): $($_.Exception.Message)") }
        }
    }
    [pscustomobject]@{ Kaldirilan=$sayi; Hatalar=$hatalar.ToArray() }
}

function Remove-BaslangicKalintilari {
    param([switch]$YalnizKullanici)
    $sayi = 0; $hatalar = New-Object System.Collections.Generic.List[string]
    foreach ($tur in 'Kayit', 'Kisayol', 'Onay') {
        foreach ($k in @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Tur -eq $tur -and (-not $YalnizKullanici -or -not (Test-BaslangicKalintisiMakine $_)) })) {
            try { [void](Remove-BaslangicKalintisi $k); $sayi++ } catch { $hatalar.Add("$($k.Ad): $($_.Exception.Message)") }
        }
    }
    [pscustomobject]@{ Kaldirilan = $sayi; Hatalar = @($hatalar) }
}

# Olay 101 yalnızca Windows'un olağandan yavaş bulduğu başlangıçları bildirir.
function Get-BaslangicGecikmeleri {
    $son = @{}
    $filtre = @{ LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=101; StartTime=(Get-Date).AddDays(-30) }
    try {
        $olaylar = Get-WinEvent -FilterHashtable $filtre -MaxEvents 300 -ErrorAction Stop
    } catch { return $son }
    foreach ($olay in $olaylar) {
        try {
            $alan = @{}
            foreach ($veri in ([xml]$olay.ToXml()).Event.EventData.Data) { $alan[$veri.Name] = $veri.InnerText }
            $yol = "$($alan.Path)".Trim()
            $ms = 0
            if ($yol -notmatch '^[A-Za-z]:\\' -or $son.ContainsKey($yol) -or
                -not [int]::TryParse($alan.DegradationTime, [ref]$ms) -or $ms -le 0) { continue }
            $son[$yol] = [pscustomobject]@{ Ms=$ms; Tarih=$olay.TimeCreated }
        } catch { continue }
    }
    return $son
}

function Get-BaslangicProgramlari {
    param([switch]$EtkiyiOku)
    $gecikmeler = if ($EtkiyiOku) { Get-BaslangicGecikmeleri } else { @{} }
    $kabuk = New-Object -ComObject WScript.Shell
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($s in $script:BaslangicKaynaklari) {
        if (-not $s.Yol -or -not (Test-Path -LiteralPath $s.Yol)) { continue }
        $onay = Get-ItemProperty -LiteralPath $s.Onay -ErrorAction SilentlyContinue
        $girdiler = if ($s.Tur -eq 'Kayit') {
            $anahtar = Get-Item -LiteralPath $s.Yol
            foreach ($ad in $anahtar.GetValueNames()) { if ($ad) { @{ Ad = $ad; Komut = "$($anahtar.GetValue($ad))" } } }
        } else {
            foreach ($f in Get-ChildItem -LiteralPath $s.Yol -File -Force -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini') {
                $hedef = if ($f.Extension -ieq '.lnk') { try { $kabuk.CreateShortcut($f.FullName).TargetPath } catch { '' } } else { $f.FullName }
                @{ Ad = $f.Name; Komut = $hedef }
            }
        }
        foreach ($g in $girdiler) {
            $exe = Get-ProgramYolu $g.Komut
            $yolDurumu = Get-YolDenetimi $g.Komut
            $bilgi = if ($yolDurumu -eq 'Mevcut') { (Get-Item -LiteralPath $exe -ErrorAction SilentlyContinue).VersionInfo }
            $yayinci = if ($bilgi) { "$($bilgi.CompanyName)".Trim() } else { '' }
            $gorunen = if ($bilgi -and $bilgi.FileDescription -and $bilgi.FileDescription.Trim().Length -gt 2) { $bilgi.FileDescription.Trim() } else { [IO.Path]::GetFileNameWithoutExtension($g.Ad) }
            $durum = $onay.($g.Ad)
            $acik = -not ($durum -is [byte[]] -and $durum.Length -gt 0 -and ($durum[0] -band 1))
            $oneri = Get-BaslangicOnerisi -Yol $exe -YolDurumu $yolDurumu -Yayinci $yayinci
            $olcum = if ($acik -and $yolDurumu -eq 'Mevcut') { $gecikmeler[$exe] }
            $etki = if (-not $acik) { 'Kapalı' } elseif ($olcum) { "$($olcum.Ms) ms" } else { 'Veri yok' }
            $detay = if (-not $acik) { 'Bu kayıt oturum açıldığında çalışmayacak.' }
                elseif ($olcum) { "Windows, $($olcum.Tarih.ToString('dd.MM.yyyy')) tarihinde uygulamanın olağan başlangıcına göre $etki ek süre kaydetti." }
                else { 'Son 30 gün için doğrulanmış gecikme verisi yok. Düşük etki varsayılmadı.' }
            $sonuc.Add([pscustomobject]@{
                Etki=$etki; GecikmeMs=[int]$olcum.Ms; EtkiDetayi=$detay
                Ad = $gorunen; Kayit = $g.Ad; Acik = $acik; Yayinci = $yayinci
                Oneri = $oneri[0]; Aciklama = $oneri[1]; Kaynak = $s.Kaynak; Onay = $s.Onay; Dosya = $exe; Komut = $g.Komut
            })
        }
    }
    return $sonuc.ToArray()
}

function Set-BaslangicDurumu {
    param([Parameter(Mandatory)][string]$Onay, [Parameter(Mandatory)][string]$Kayit, [Parameter(Mandatory)][bool]$Acik)
    if (Test-UptodayMagazaKurulumu) {
        throw (Get-UptodayText 'Microsoft Store sürümünde başlangıç uygulamalarını Windows Ayarları üzerinden değiştirin.' 'Use Windows Settings to change startup apps in the Microsoft Store edition.')
    }
    # Yalnızca bilinen StartupApproved anahtarlarına yazılır
    if (-not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw "Geçersiz başlangıç anahtarı: $Onay" }
    if (-not (Test-Path -LiteralPath $Onay)) { New-Item -Path $Onay -Force | Out-Null }
    # 12 bayt: [0]=2 açık / 3 kapalı, [4..11]=kapatılma zamanı (FILETIME)
    $deger = New-Object byte[] 12
    $deger[0] = if ($Acik) { 2 } else { 3 }
    if (-not $Acik) { [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()).CopyTo($deger, 4) }
    Set-ItemProperty -LiteralPath $Onay -Name $Kayit -Value $deger -Type Binary -ErrorAction Stop
    $okunan = Get-ItemPropertyValue -LiteralPath $Onay -Name $Kayit -ErrorAction Stop
    if ($okunan[0] -ne $deger[0]) { throw 'Başlangıç tercihi doğrulanamadı.' }
}
