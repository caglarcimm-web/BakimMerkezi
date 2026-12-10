# --- Uygulama güncellemeleri -----------------------------------------------------------
function Get-UygulamaGuncellemeleri {
    if (-not (Test-Winget)) { Uyari 'winget (Uygulama Yükleyicisi) bulunamadı. Microsoft Store''dan "Uygulama Yükleyicisi"ni kurun/güncelleyin.'; return @() }

    $ham = $null
    # Yöntem 1: Microsoft'un resmi winget PowerShell modülü
    try {
        if (-not (Get-Module -ListAvailable -Name Microsoft.WinGet.Client)) {
            throw 'İsteğe bağlı winget modülü mevcut değil'
        }
        Import-Module Microsoft.WinGet.Client -ErrorAction Stop
        $ham = @(Get-WinGetPackage -ErrorAction Stop | Where-Object { $_.IsUpdateAvailable } | ForEach-Object {
            [pscustomobject]@{ Id = "$($_.Id)"; Ad = "$($_.Name)"; Kurulu = "$($_.InstalledVersion)"; Yeni = "$(@($_.AvailableVersions)[0])"; Kaynak = "$($_.Source)" }
        })
    } catch {
        Bilgi "winget modülü kullanılamadı, yedek yöntemle taranıyor ($($_.Exception.Message))."
        $ham = @(Get-WingetTablosu)
    }

    $temel = Read-Liste 'TemelGuncellemeler.txt'
    $haric = Read-Liste 'HaricTutulanlar.txt'
    $sonuc = foreach ($p in $ham) {
        if (-not $p.Id -or (Test-Eslesme $p.Id $haric)) { continue }
        $tur = if (Test-Eslesme $p.Id $temel) { 'Temel' } else { 'Diğer' }
        $p | Add-Member -NotePropertyName Tur -NotePropertyValue $tur -PassThru
    }
    return @($sonuc | Sort-Object Tur, Ad)
}

# Yedek yöntem: "winget upgrade" tablosunu sütun başlıklarının konumuna göre okur
function Get-WingetTablosu {
    param([ValidateSet('msstore','winget')][string]$Kaynak, [switch]$Etkilesimsiz)
    $yol = Get-WingetYolu
    if (-not $yol) { throw 'WinGet (Uygulama Yükleyicisi) bulunamadı.' }
    # Kimlik veya --all verilmeden upgrade komutu yalnızca adayları listeler.
    $argumanlar = @('upgrade', '--disable-interactivity')
    if ($Kaynak) { $argumanlar += @('--source', $Kaynak) }
    else { $argumanlar += '--accept-source-agreements' }
    if ($Etkilesimsiz) {
        $argumanlar += @('--include-unknown', '--authentication-mode', 'silent', '--output-locale', 'en-US')
        if ($Kaynak -eq 'winget') { $argumanlar += '--include-pinned' }
    }
    $satirlar = @(& $yol @argumanlar 2>$null | ForEach-Object { "$_" })
    $kod = $LASTEXITCODE
    if ($kod -eq $script:WingetGuncelYok) { return @() }
    if ($Etkilesimsiz -and $kod -eq 0x8A150046) { throw "WinGet kaynak koşulları etkileşimli oturumda onaylanmalı: $Kaynak." }
    if ($kod -ne 0) { throw [ComponentModel.Win32Exception]::new($kod, "winget taraması başarısız (kod $kod).") }
    # İlerleme göstergesi satırın başına \r ile yazılır; yalnızca son \r'den sonrası gerçek satırdır
    $satirlar = @($satirlar | ForEach-Object { $_.Substring($_.LastIndexOf("`r") + 1) })
    # Başlık, altında "-----" çizgisi olan satırdır (dilden bağımsız: Name/Id/Version/Available/Source)
    $no = -1
    for ($i = 0; $i -lt $satirlar.Count - 1; $i++) { if ($satirlar[$i + 1] -match '^-{10,}\s*$' -and $satirlar[$i].Trim()) { $no = $i; break } }
    # Bazı winget sürümleri güncelleme yokken tablo yerine tek bir bilgi satırı yazıp 0 ile çıkar
    if ($no -lt 0) {
        if ($satirlar -match 'No installed package found|No applicable upgrade found|No available upgrade found|uygulanabilir yükseltme bulunamadı|yüklü paket bulunamadı') { return @() }
        throw 'WinGet çıktısında güncelleme tablosu doğrulanamadı.'
    }
    $sutun = @([regex]::Matches($satirlar[$no], '\S+') | ForEach-Object Index)
    if ($sutun.Count -lt 4) { throw 'winget tablo biçimi tanınmadı.' }
    $pAd, $pId, $pVer, $pAv = $sutun[0..3]; $pSrc = if ($sutun.Count -ge 5) { $sutun[4] } else { -1 }
    for ($i = $no + 2; $i -lt $satirlar.Count; $i++) {
        $s = $satirlar[$i]
        if (-not $s.Trim()) { break }   # tablo boş satırda biter; sonrası özet ve "açık hedefleme gerekenler" bölümü
        if ($s.Length -le $pAv -or $s -match '^-+\s*$') { continue }
        $id = $s.Substring($pId, $pVer - $pId).Trim()
        if (-not $Etkilesimsiz -and (-not $id -or $id.Contains(' ') -or $id.EndsWith([string][char]0x2026))) {
            if ($Kaynak) { throw 'WinGet çıktısında bazı paket kimlikleri okunamadı.' }
            continue
        }
        $yeni = if ($pSrc -gt 0 -and $s.Length -gt $pSrc) { $s.Substring($pAv, $pSrc - $pAv).Trim() } else { $s.Substring($pAv).Trim() }
        $paketKaynagi = if ($Kaynak) { $Kaynak }
            elseif ($pSrc -gt 0 -and $s.Length -gt $pSrc) { $s.Substring($pSrc).Trim() }
            else { '' }
        [pscustomobject]@{ Id = $id; Ad = $s.Substring($pAd, $pId - $pAd).Trim(); Kurulu = $s.Substring($pVer, $pAv - $pVer).Trim(); Yeni = $yeni; Kaynak = $paketKaynagi }
    }
}

# Bağdaştırıcı yoksa winget çağrılmaz. Bağdaştırıcı varsa, erişimi winget'in kendi isteği sınar.
function Test-UygulamaAgBaglantisi {
    [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()
}

function Get-UygulamaTaramaSonucu {
    if (-not (Test-Winget)) { return [pscustomobject]@{ Durum = 'WingetYok'; Liste = @() } }
    if (-not (Test-UygulamaAgBaglantisi)) { return [pscustomobject]@{ Durum = 'Baglanti'; Liste = @() } }

    try {
        return [pscustomobject]@{ Durum = 'Tamam'; Liste = @(Get-UygulamaGuncellemeleri) }
    } catch {
        Uyari (Get-UptodayText "Uygulama taraması tamamlanamadı: $($_.Exception.Message)" "The application scan did not complete: $($_.Exception.Message)")
        $hata = $_.Exception
        # WinHTTP zaman aşımı, ad çözümleme, bağlantı kurma ve bağlantının kesilmesi.
        $durum = if ($hata -is [ComponentModel.Win32Exception] -and
            ('{0:X8}' -f $hata.NativeErrorCode) -in @('80072EE2','80072EE7','80072EFD','80072EFE')) { 'Baglanti' } else { 'Denetlenemedi' }
        return [pscustomobject]@{ Durum = $durum; Liste = @() }
    }
}

# Güncelleme listesinden kaybolmak, hedef sürümün kurulduğunu kanıtlamaz.
function Get-KuruluPaketSurumu($Yol, $Id, $Kaynak, [switch]$Etkilesimsiz, [switch]$KullaniciKapsami) {
    try {
        $argumanlar = @('list', '--id', $Id, '--exact', '--source', $Kaynak, '--disable-interactivity')
        if ($Etkilesimsiz) { $argumanlar += @('--authentication-mode', 'silent', '--output-locale', 'en-US') }
        else { $argumanlar += '--accept-source-agreements' }
        if ($KullaniciKapsami) { $argumanlar += @('--scope','user') }
        $liste = @(& $Yol @argumanlar 2>$null)
        if ($Etkilesimsiz -and (Get-ArkaPlanGeciciNedeni $LASTEXITCODE)) {
            throw [ComponentModel.Win32Exception]::new($LASTEXITCODE, 'Kurulu sürüm geçici olarak okunamadı.')
        }
        if ($LASTEXITCODE -ne 0) { return }
        # --source ile sınırlandırılmış listede WinGet kaynak sütununu gizleyebilir.
        $desen = '\s+' + [regex]::Escape($Id) + '\s+([^\s…]+)(?:\s+\S+)?(?:\s+' + [regex]::Escape($Kaynak) + ')?\s*$'
        $surumler = @(foreach ($satir in $liste) {
            if ($satir -match $desen) { $Matches[1] }
        })
        if ($surumler.Count -eq 1 -and $surumler[0] -notin 'Unknown','<','>') { return $surumler[0] }
    } catch {
        if ($Etkilesimsiz -and (Get-ArkaPlanIstisnaNedeni $_.Exception)) { throw }
        Bilgi "Kurulu sürüm okunamadı: $($_.Exception.Message)"
    }
}

function Invoke-UygulamaGuncelleme {
    param([Parameter(Mandatory)][string]$Id, [string]$Ad = $Id, [string]$Kaynak, [string]$Surum)
    $engel = Get-BakimAdimiEngeli 'Uygulama' (Get-BakimDurumu)
    if ($engel) {
        Uyari (Get-UptodayText "Uygulama güncellemesi ertelendi: $engel" "Application update deferred: $engel")
        return [pscustomobject]@{ Durum='Atlandı'; Neden=$engel; YenidenDenenebilir=$true }
    }
    $yol = Get-WingetYolu
    if (-not $yol) { return [pscustomobject]@{ Durum='Atlandı'; Neden=(Get-UptodayText 'WinGet bulunamadı.' 'WinGet was not found.'); YenidenDenenebilir=$true } }
    Bilgi (Get-UptodayText "Güncelleniyor: $Ad" "Updating: $Ad")
    $arguman = @('upgrade', '--id', $Id, '--exact', '--silent',
        '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if ($Kaynak) { $arguman += @('--source', $Kaynak) }
    if ($Surum) { $arguman += @('--version', $Surum) }
    $kod = Invoke-Harici $yol $arguman
    if ($kod -in 1618,0x8A150102) {
        Bilgi (Get-UptodayText 'Başka bir kurulum sürüyor. Beş saniye sonra bir kez daha denenecek.' 'Another installation is running. Retrying once in five seconds.')
        Start-Sleep -Seconds 5
        $kod = Invoke-Harici $yol $arguman
    }
    if ($kod -eq 0x8A15010A) {
        $script:YenidenBaslatGerekli = $true
        $neden = (Get-UptodayText 'Kuruluma başlamadan önce Windows sistemini yeniden başlatıp tekrar tarayın.' 'Restart Windows and scan again before installing.')
        Uyari "$Ad — $neden"
        return [pscustomobject]@{ Durum='Atlandı'; Neden=$neden; YenidenDenenebilir=$false; YenidenBaslat=$true }
    }
    if ($kod -in 0,3010,1641,0x8A150109,0x8A15010B) {
        $yeniden = $kod -ne 0
        if ($yeniden) { $script:YenidenBaslatGerekli = $true }
        $kurulu = Get-KuruluPaketSurumu $yol $Id $Kaynak
        if (-not $yeniden -and $kurulu -ne $Surum) {
            Start-Sleep -Seconds 2
            $kurulu = Get-KuruluPaketSurumu $yol $Id $Kaynak
        }
        if ($kurulu -and $kurulu -eq $Surum) {
            $neden = (Get-UptodayText "Kurulu sürüm doğrulandı: $kurulu." "Installed version verified: $kurulu.")
            if ($yeniden) { $neden += (Get-UptodayText ' Windows yeniden başlatılmalı.' ' Windows must be restarted.') }
            Tamam "$Ad — $neden"
            return [pscustomobject]@{ Durum='Güncellendi'; Neden=$neden; YenidenDenenebilir=$false; YenidenBaslat=$yeniden; SonrakiSurum=$kurulu }
        }
        $neden = if ($kurulu) { (Get-UptodayText "Hedef sürüm $Surum, görünen sürüm $kurulu." "Expected version $Surum, found $kurulu.") } else { (Get-UptodayText "Hedef sürüm $Surum kurulu paketler arasında doğrulanamadı." "Version $Surum could not be verified among installed packages.") }
        $neden += if ($yeniden) { (Get-UptodayText ' Windows sistemini yeniden başlatıp tarayın.' ' Restart Windows and scan again.') } else { (Get-UptodayText ' Uygulamayı kapatıp yeniden tarayın.' ' Close the app and scan again.') }
        Uyari "$Ad — $neden"
        return [pscustomobject]@{ Durum='Doğrulanamadı'; Neden=$neden; YenidenDenenebilir=(-not $yeniden); YenidenBaslat=$yeniden; SonrakiSurum=$kurulu }
    }
    if ($kod -eq $script:WingetGuncelYok) {
        Bilgi (Get-UptodayText "Uygulanabilir güncelleme kalmadı: $Ad" "No applicable update remains: $Ad")
        return [pscustomobject]@{ Durum='Güncelleme yok'; Neden=(Get-UptodayText 'WinGet uygulanabilir güncelleme bulamadı.' 'WinGet found no applicable update.'); YenidenDenenebilir=$false }
    }
    $neden = if ($null -eq $kod -or $kod -eq -1) { (Get-UptodayText 'WinGet başlatılamadı. Windows uygulama yükleyicisini kontrol edin.' 'WinGet could not start. Check Windows App Installer.') }
    elseif (('{0:X8}' -f $kod) -in '80072EE2','80072EE7','80072EFD','80072EFE') {
        (Get-UptodayText "WinGet ağ bağlantısını tamamlayamadı (kod $kod). Bağlantınızı kontrol edin." "WinGet could not complete the network request (code $kod). Check your connection.")
    } elseif ($kod -in 5,-2147024891) { (Get-UptodayText 'Erişim reddedildi. Kurulum izinlerini kontrol edin.' 'Access denied. Check installation permissions.') }
    elseif ($kod -in 112,-2147024784,0x8A150105) { (Get-UptodayText 'Diskte yeterli boş alan yok. Temizlik bölümünde yer açıp yeniden deneyin.' 'There is not enough free disk space. Free up space in Cleanup and try again.') }
    elseif ($kod -in 1618,0x8A150102) { (Get-UptodayText 'Başka bir kurulum sürüyor. Bittiğinde yeniden deneyin.' 'Another installation is running. Try again when it finishes.') }
    elseif ($kod -in 0x8A150101,0x8A150103,0x8A150111) { (Get-UptodayText 'Uygulama veya bir dosyası kullanımda. Uygulamayı kapatıp yeniden deneyin.' 'The app or one of its files is in use. Close the app and try again.') }
    elseif ($kod -in 0x8A150104,0x8A150110) { (Get-UptodayText 'Gerekli bileşen kurulamadı. İşlem kaydındaki bağımlılıkları kontrol edin.' 'A required component could not be installed. Check the log for dependencies.') }
    elseif ($kod -eq 0x8A150107) { (Get-UptodayText 'Ağ bağlantısı kurulamadı. İnternet bağlantısını kontrol edin.' 'Could not connect to the network. Check your Internet connection.') }
    elseif ($kod -eq 0x8A15010F) { (Get-UptodayText 'Kurulum sistem ilkesiyle engellendi. Sistem yöneticinize başvurun.' 'System policy blocked installation. Contact your administrator.') }
    elseif ($kod -in 1602,0x8A15010C) { (Get-UptodayText 'Kurulum kullanıcı tarafından iptal edildi.' 'You canceled the installation.') }
    elseif ($kod -eq 1603) { (Get-UptodayText 'Windows Installer kurulumu tamamlayamadı (1603). Uygulamayı kapatıp yükleyici kaydını kontrol edin.' 'Windows Installer did not complete (1603). Close the app and check the installer log.') }
    else { (Get-UptodayText "WinGet kurulumu tamamlayamadı (kod $kod). Ayrıntılar işlem kaydında." "WinGet did not complete installation (code $kod). See the log for details.") }
    Uyari "$Ad — $neden"
    [pscustomobject]@{ Durum='Başarısız'; Neden=$neden; YenidenDenenebilir=($kod -notin 0x8A15010F,1602,0x8A15010C) }
}

function Update-Uygulama {
    param([Parameter(Mandatory)][string]$Id, [string]$Ad = $Id)
    $tarama = Get-UygulamaTaramaSonucu
    $aday = @($tarama.Liste | Where-Object Id -eq $Id)
    if ($tarama.Durum -ne 'Tamam' -or $aday.Count -ne 1) { return $false }
    (Invoke-SeciliUygulamaGuncellemeleri -Secilenler $aday).Durum -in 'Güncellendi','Güncelleme yok'
}

function Invoke-SeciliUygulamaGuncellemeleri {
    param([Parameter(Mandatory)][object[]]$Secilenler)
    $tarama = Get-UygulamaTaramaSonucu
    $taramaNedeni = switch ($tarama.Durum) {
        'Tamam' { $null }
        'WingetYok' { (Get-UptodayText 'WinGet bulunamadı. Windows uygulama yükleyicisini kontrol edin.' 'WinGet was not found. Check Windows App Installer.') }
        'Baglanti' { (Get-UptodayText 'Güncelleme doğrulanamadı. İnternet bağlantınızı kontrol edin.' 'The update could not be verified. Check your Internet connection.') }
        default { (Get-UptodayText 'Güncelleme listesi doğrulanamadı. İşlem kaydını kontrol edin.' 'The update list could not be verified. Check the log.') }
    }
    foreach ($aday in $Secilenler) {
        $islem = [pscustomobject]@{ Durum='Atlandı'; Neden=$taramaNedeni; YenidenDenenebilir=[bool]$taramaNedeni }
        if (-not $taramaNedeni) {
            $eslesen = @($tarama.Liste | Where-Object {
                $_.Id -eq $aday.Id -and $_.Kaynak -eq $aday.Kaynak -and $_.Kurulu -eq $aday.Kurulu -and $_.Yeni -eq $aday.Yeni
            })
            if ($aday.Id -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Id.StartsWith('-') -or
                $aday.Kaynak -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Kaynak.StartsWith('-') -or
                $aday.Yeni -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Yeni.StartsWith('-') -or $aday.Yeni -eq 'Unknown' -or $aday.Yeni.Contains('…')) {
                $islem.Neden = (Get-UptodayText 'Paket kimliği, kaynağı veya hedef sürümü doğrulanamadı.' 'The package ID, source, or target version could not be verified.')
            } elseif ($eslesen.Count -ne 1) {
                $islem.Neden = (Get-UptodayText 'Önizlemedeki paket, kaynak ve sürümler güncel taramada eşleşmedi. Yeni listeyi gözden geçirin.' 'The package, source, or versions in the preview did not match the latest scan. Review the refreshed list.')
            } else {
                try { $islem = Invoke-UygulamaGuncelleme -Id $aday.Id -Ad $aday.Ad -Kaynak $aday.Kaynak -Surum $aday.Yeni }
                catch {
                    $islem.Durum = 'Başarısız'
                    $islem.Neden = (Get-UptodayText "Güncelleme tamamlanamadı: $($_.Exception.Message)" "The update did not complete: $($_.Exception.Message)")
                    $islem.YenidenDenenebilir = $true
                }
            }
        }
        [pscustomobject]@{
            Id=$aday.Id; Ad=$aday.Ad; Kaynak=$aday.Kaynak; Kurulu=$aday.Kurulu; Yeni=$aday.Yeni
            Durum=$islem.Durum; Neden=$islem.Neden; YenidenDenenebilir=$islem.YenidenDenenebilir
            YenidenBaslat=$islem.YenidenBaslat; SonrakiSurum=$islem.SonrakiSurum
        }
    }
}

function Invoke-UygulamaBakimi {
    Yaz 'ADIM' (Get-UptodayText 'Uygulama güncellemeleri' 'Application updates')
    $gecmisBaslangic = [DateTime]::UtcNow
    $gecmisSonuclari = @()
    # Store'un kendi taraması (Fotoğraflar, Hesap Makinesi gibi Windows uygulamaları)
    try {
        Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop |
            Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction Stop | Out-Null
        Tamam (Get-UptodayText 'Microsoft Store güncelleme taraması başlatıldı.' 'Microsoft Store update scan started.')
    } catch { Uyari (Get-UptodayText 'Store taraması başlatılamadı. Başlat menüsünden Microsoft Store uygulamasını açıp güncellemeleri denetleyin.' 'The Store scan did not start. Open Microsoft Store from Start and check for updates.') }

    Bilgi 'Kurulu tüm uygulamalar taranıyor...'
    try {
        if (-not (Test-Winget)) { throw 'winget bulunamadı.' }
        $liste = @(Get-UygulamaGuncellemeleri)
    } catch {
        Uyari (Get-UptodayText "Uygulama güncellemeleri doğrulanamadı: $($_.Exception.Message)" "Application updates could not be verified: $($_.Exception.Message)")
        return
    }
    $temel = @($liste | Where-Object { $_.Tur -eq 'Temel' })
    $diger = @($liste | Where-Object { $_.Tur -ne 'Temel' })

    if ($temel.Count -eq 0) { Tamam (Get-UptodayText 'Windows temel bileşenleri (Visual C++, .NET, WebView2...) güncel.' 'Windows components (Visual C++, .NET, WebView2, and others) are up to date.') }
    else {
        Bilgi "$($temel.Count) Windows temel bileşeni güncelleniyor."
        foreach ($sonuc in Invoke-SeciliUygulamaGuncellemeleri -Secilenler $temel) {
            $gecmisSonuclari += $sonuc
            if ($sonuc.Durum -eq 'Atlandı') { Uyari "$($sonuc.Ad) — $($sonuc.Neden)" }
        }
    }

    if ($diger.Count -eq 0) { Tamam (Get-UptodayText 'Dışarıdan kurduğunuz uygulamaların hepsi güncel.' 'All installed third-party apps are up to date.') }
    else {
        foreach ($p in $diger) {
            Bilgi "Güncellemesi var: $($p.Ad)  $($p.Kurulu) → $($p.Yeni)"
            $script:BekleyenUygulamalar.Add($p)
            $gecmisSonuclari += [pscustomobject]@{
                Id=$p.Id; Ad=$p.Ad; Kaynak=$p.Kaynak; Kurulu=$p.Kurulu; Yeni=$p.Yeni
                Durum='Atlandı'; Neden=(Get-UptodayText 'Tam bakımda yalnızca temel bileşenler otomatik kurulur.' 'Full maintenance automatically installs updates for essential components only.')
            }
        }
        Bildir "$($diger.Count) uygulamanın yeni sürümü var (otomatik güncellenmedi; Uygulamalar sayfasından seçip güncelleyebilirsiniz)."
    }
    Save-UptodayUygulamaSonuclari -Baslangic $gecmisBaslangic -Sonuclar $gecmisSonuclari -Bakim
}

