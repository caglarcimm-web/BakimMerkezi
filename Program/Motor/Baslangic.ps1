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
    @{ Oneri = 'Kapatmayın'; Aciklama = 'Windows güvenlik durumu veya güvenlik yazılımı açılışta başlıyor.'; Dosyalar = @{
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
    @{ Oneri = 'Kapatmayın'; Aciklama = 'Ses, ekran veya dokunmatik yüzey sürücüsüne yardımcı olan bir bileşen.'; Dosyalar = @{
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
    @{ Oneri = 'İsteğe bağlı'; Aciklama = 'Dosya eşitleme uygulaması. Eşitleme uygulama açıldığında başlar.'; Dosyalar = @{
        'OneDrive.exe'       = '^Microsoft\b'
        'OneDrive.Sync.Service.exe' = '^Microsoft\b'
        'Dropbox.exe'        = '^Dropbox\b'
        'GoogleDriveFS.exe'  = '^Google\b'
        'iCloudDrive.exe'    = '^Apple\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Oyun istemcisi. Gerektiğinde elle açabilirsiniz.'; Dosyalar = @{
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
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Müzik veya video uygulaması. Gerektiğinde elle açabilirsiniz.'; Dosyalar = @{
        'Spotify.exe' = '^Spotify\b'
        'iTunes.exe'  = '^Apple\b'
        'vlc.exe'     = '^VideoLAN\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Tarayıcı Windows açılışında başlatılıyor. Tarayıcıyı gerektiğinde elle açabilirsiniz.'; Dosyalar = @{
        'msedge.exe' = '^Microsoft\b'
        'chrome.exe' = '^Google\b'
        'opera.exe'  = '^Opera\b'
        'brave.exe'  = '^Brave\b'
    }}
    @{ Oneri = 'Kapatılabilir'; Aciklama = 'Güncelleyici, yardımcı veya indirme aracı. Açılışta gerekmez; program açıldığında çalışır.'; Dosyalar = @{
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
        return @($kural.Oneri, "$($kural.Aciklama) Hedef: $dosya.")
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

function Get-HizmetDenetimi {
    $liste = @(Get-CimInstance Win32_Service -ErrorAction Stop)
    foreach ($s in $liste) {
        $durum = Get-YolDenetimi $s.PathName
        $oneri = if ($durum -eq 'Bulunamadi') { 'Dosya bulunamadı; inceleyin' }
                 elseif ($s.StartMode -eq 'Auto' -and $s.State -ne 'Running') { 'Otomatik, şu an çalışmıyor; normal olabilir' }
                 else { 'Bilgi' }
        [pscustomobject]@{ Ad = $s.DisplayName; Kayit = $s.Name; Durum = $s.State; Baslangic = $s.StartMode; Oneri = $oneri; Dosya = $s.PathName; Incele = ($oneri -ne 'Bilgi') }
    }
}

function Get-BaslangicKalintilari {
    foreach ($s in $script:BaslangicKaynaklari) {
        $kayitlar = @()
        if ($s.Yol -and (Test-Path -LiteralPath $s.Yol -ErrorAction Stop)) {
            if ($s.Tur -eq 'Kayit') {
                $anahtar = Get-Item -LiteralPath $s.Yol -ErrorAction Stop
                $kayitlar = @($anahtar.GetValueNames() | Where-Object { $_ })
                foreach ($ad in $kayitlar) {
                    $komut = [string]$anahtar.GetValue($ad)
                    if ((Get-YolDenetimi $komut) -eq 'Bulunamadi') {
                        [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Hedef dosyası bulunamadı; inceleyin'; Konum = $komut; Silinebilir = $false }
                    }
                }
            } else {
                $dosyalar = @(Get-ChildItem -LiteralPath $s.Yol -File -Force -ErrorAction Stop | Where-Object Name -ne 'desktop.ini')
                $kayitlar = @($dosyalar | ForEach-Object Name)
                $kabuk = New-Object -ComObject WScript.Shell
                foreach ($f in $dosyalar | Where-Object Extension -eq '.lnk') {
                    try { $hedef = $kabuk.CreateShortcut($f.FullName).TargetPath } catch { continue }
                    if ($hedef -and (Get-YolDenetimi ('"' + $hedef + '"')) -eq 'Bulunamadi') {
                        [pscustomobject]@{ Ad = $f.Name; Kaynak = $s.Kaynak; Aciklama = 'Kısayolun hedefi bulunamadı; inceleyin'; Konum = $f.FullName; Silinebilir = $false }
                    }
                }
            }
        }
        if (Test-Path -LiteralPath $s.Onay -ErrorAction Stop) {
            $onay = Get-Item -LiteralPath $s.Onay -ErrorAction Stop
            foreach ($ad in @($onay.GetValueNames() | Where-Object { $_ -and $_ -notin $kayitlar })) {
                $silinebilir = $s.Yol -and ($ad -notmatch '[*?\[\]]') -and ($onay.GetValueKind($ad) -eq [Microsoft.Win32.RegistryValueKind]::Binary)
                if ($s.Tur -eq 'Klasor' -and -not (Test-Path -LiteralPath $s.Yol -PathType Container -ErrorAction Stop)) { $silinebilir = $false }
                [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Başlangıç onayı var, ilgili kayıt yok; inceleyin'; Konum = $s.Onay; Silinebilir = [bool]$silinebilir }
            }
        }
    }
}

function Remove-BaslangicOnayKalintisi {
    param([Parameter(Mandatory)][string]$Onay,[Parameter(Mandatory)][string]$Ad)
    if ([string]::IsNullOrWhiteSpace($Ad) -or $Ad -match '[*?\[\]]' -or -not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw 'Geçersiz başlangıç onay kaydı.' }
    # Kaynak yeniden okunur; yalnızca gerçekten karşılığı olmayan Binary onay değeri kaldırılabilir.
    $aday = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Ad -ieq $Ad -and $_.Konum -ieq $Onay })
    if ($aday.Count -ne 1) { throw 'Kayıt artık doğrulanmış bir kalıntı değil. Yeniden denetleyin.' }
    $anahtar = Get-Item -LiteralPath $Onay -ErrorAction Stop
    if ($anahtar.GetValueKind($Ad) -ne [Microsoft.Win32.RegistryValueKind]::Binary) { throw 'Başlangıç onay değeri doğrulanamadı.' }
    $deger = $anahtar.GetValue($Ad)
    if ($deger -isnot [byte[]]) { throw 'Başlangıç onay değeri yedeklenemedi.' }
    $yedekKok = Join-Path (Get-VeriKlasoru) 'BaslangicYedekleri'
    New-Item -ItemType Directory -Path $yedekKok -Force -ErrorAction Stop | Out-Null
    if ((Get-Item -LiteralPath $yedekKok -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Yedek klasörü doğrulanamadı.' }
    $yedek = Join-Path $yedekKok ('Onay-' + [guid]::NewGuid().ToString('N') + '.json')
    [pscustomobject]@{ Tarih=(Get-Date).ToString('o'); Anahtar=$Onay; Ad=$Ad; Tur='Binary'; Deger=[Convert]::ToBase64String($deger) } | ConvertTo-Json | Set-Content -LiteralPath $yedek -Encoding UTF8 -ErrorAction Stop
    $sonKontrol = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Ad -ieq $Ad -and $_.Konum -ieq $Onay })
    if ($sonKontrol.Count -ne 1) { throw 'Kayıt değişti; silme işlemi durduruldu.' }
    $simdiki = (Get-Item -LiteralPath $Onay -ErrorAction Stop).GetValue($Ad)
    if ($simdiki -isnot [byte[]] -or [Convert]::ToBase64String($simdiki) -ne [Convert]::ToBase64String($deger)) { throw 'Onay değeri değişti; silme işlemi durduruldu.' }
    Remove-ItemProperty -LiteralPath $Onay -Name $Ad -ErrorAction Stop
    if ((Get-Item -LiteralPath $Onay -ErrorAction Stop).GetValueNames() -contains $Ad) { throw 'Başlangıç onayı kaldırılamadı.' }
    return $yedek
}

function Get-BaslangicProgramlari {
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
            $sonuc.Add([pscustomobject]@{
                Ad = $gorunen; Kayit = $g.Ad; Acik = $acik; Yayinci = $yayinci
                Oneri = $oneri[0]; Aciklama = $oneri[1]; Kaynak = $s.Kaynak; Onay = $s.Onay; Dosya = $exe; Komut = $g.Komut
            })
        }
    }
    return $sonuc.ToArray()
}

function Set-BaslangicDurumu {
    param([Parameter(Mandatory)][string]$Onay, [Parameter(Mandatory)][string]$Kayit, [Parameter(Mandatory)][bool]$Acik)
    # Yalnızca bilinen StartupApproved anahtarlarına yazılır
    if (-not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw "Geçersiz başlangıç anahtarı: $Onay" }
    if (-not (Test-Path -LiteralPath $Onay)) { New-Item -Path $Onay -Force | Out-Null }
    # 12 bayt: [0]=2 açık / 3 kapalı, [4..11]=kapatılma zamanı (FILETIME)
    $deger = New-Object byte[] 12
    $deger[0] = if ($Acik) { 2 } else { 3 }
    if (-not $Acik) { [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()).CopyTo($deger, 4) }
    Set-ItemProperty -LiteralPath $Onay -Name $Kayit -Value $deger -Type Binary
}
