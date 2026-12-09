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
    $satirlar = @(& (Get-WingetYolu) upgrade --accept-source-agreements --disable-interactivity 2>$null | ForEach-Object { "$_" })
    $kod = $LASTEXITCODE
    if ($kod -eq $script:WingetGuncelYok) { return @() }
    if ($kod -ne 0) { throw [ComponentModel.Win32Exception]::new($kod, "winget taraması başarısız (kod $kod).") }
    # İlerleme göstergesi satırın başına \r ile yazılır; yalnızca son \r'den sonrası gerçek satırdır
    $satirlar = @($satirlar | ForEach-Object { $_.Substring($_.LastIndexOf("`r") + 1) })
    # Başlık, altında "-----" çizgisi olan satırdır (dilden bağımsız: Name/Id/Version/Available/Source)
    $no = -1
    for ($i = 0; $i -lt $satirlar.Count - 1; $i++) { if ($satirlar[$i + 1] -match '^-{10,}\s*$' -and $satirlar[$i].Trim()) { $no = $i; break } }
    # Bazı winget sürümleri güncelleme yokken tablo yerine tek bir bilgi satırı yazıp 0 ile çıkar
    if ($no -lt 0) { return @() }
    $sutun = @([regex]::Matches($satirlar[$no], '\S+') | ForEach-Object Index)
    if ($sutun.Count -lt 4) { throw 'winget tablo biçimi tanınmadı.' }
    $pAd, $pId, $pVer, $pAv = $sutun[0..3]; $pSrc = if ($sutun.Count -ge 5) { $sutun[4] } else { -1 }
    for ($i = $no + 2; $i -lt $satirlar.Count; $i++) {
        $s = $satirlar[$i]
        if (-not $s.Trim()) { break }   # tablo boş satırda biter; sonrası özet ve "açık hedefleme gerekenler" bölümü
        if ($s.Length -le $pAv -or $s -match '^-+\s*$') { continue }
        $id = $s.Substring($pId, $pVer - $pId).Trim()
        if (-not $id -or $id.Contains(' ') -or $id.EndsWith([string][char]0x2026)) { continue }
        $yeni = if ($pSrc -gt 0 -and $s.Length -gt $pSrc) { $s.Substring($pAv, $pSrc - $pAv).Trim() } else { $s.Substring($pAv).Trim() }
        $kaynak = if ($pSrc -gt 0 -and $s.Length -gt $pSrc) { $s.Substring($pSrc).Trim() } else { '' }
        [pscustomobject]@{ Id = $id; Ad = $s.Substring($pAd, $pId - $pAd).Trim(); Kurulu = $s.Substring($pVer, $pAv - $pVer).Trim(); Yeni = $yeni; Kaynak = $kaynak }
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
        Uyari "Uygulama taraması tamamlanamadı: $($_.Exception.Message)"
        $hata = $_.Exception
        # WinHTTP zaman aşımı, ad çözümleme, bağlantı kurma ve bağlantının kesilmesi.
        $durum = if ($hata -is [ComponentModel.Win32Exception] -and
            ('{0:X8}' -f $hata.NativeErrorCode) -in @('80072EE2','80072EE7','80072EFD','80072EFE')) { 'Baglanti' } else { 'Denetlenemedi' }
        return [pscustomobject]@{ Durum = $durum; Liste = @() }
    }
}

function Invoke-UygulamaGuncelleme {
    param([Parameter(Mandatory)][string]$Id, [string]$Ad = $Id, [string]$Kaynak, [string]$Surum)
    $engel = Get-BakimAdimiEngeli 'Uygulama' (Get-BakimDurumu)
    if ($engel) {
        Uyari "Uygulama güncellemesi ertelendi: $engel"
        return [pscustomobject]@{ Durum='Atlandı'; Neden=$engel; YenidenDenenebilir=$true }
    }
    $yol = Get-WingetYolu
    if (-not $yol) { return [pscustomobject]@{ Durum='Atlandı'; Neden='WinGet bulunamadı.'; YenidenDenenebilir=$true } }
    Bilgi "Güncelleniyor: $Ad"
    $arguman = @('upgrade', '--id', $Id, '--exact', '--silent',
        '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if ($Kaynak) { $arguman += @('--source', $Kaynak) }
    if ($Surum) { $arguman += @('--version', $Surum) }
    $kod = Invoke-Harici $yol $arguman
    if ($null -ne $kod -and $kod -eq 0) {
        Tamam "Güncellendi: $Ad"
        return [pscustomobject]@{ Durum='Güncellendi'; Neden='WinGet kurulumu başarıyla tamamladı.'; YenidenDenenebilir=$false }
    }
    if ($kod -eq $script:WingetGuncelYok) {
        Bilgi "Uygulanabilir güncelleme kalmadı: $Ad"
        return [pscustomobject]@{ Durum='Güncelleme yok'; Neden='WinGet uygulanabilir güncelleme bulamadı.'; YenidenDenenebilir=$false }
    }
    $neden = if ($null -eq $kod -or $kod -eq -1) { 'WinGet başlatılamadı. Windows uygulama yükleyicisini kontrol edin.' }
    elseif (('{0:X8}' -f $kod) -in '80072EE2','80072EE7','80072EFD','80072EFE') {
        "WinGet ağ bağlantısını tamamlayamadı (kod $kod). Bağlantınızı kontrol edin."
    } else { "WinGet kurulumu tamamlayamadı (kod $kod). Ayrıntılar işlem kaydında." }
    Uyari "$Ad — $neden"
    [pscustomobject]@{ Durum='Başarısız'; Neden=$neden; YenidenDenenebilir=$true }
}

function Update-Uygulama {
    param([Parameter(Mandatory)][string]$Id, [string]$Ad = $Id)
    (Invoke-UygulamaGuncelleme -Id $Id -Ad $Ad).Durum -in 'Güncellendi','Güncelleme yok'
}

function Invoke-SeciliUygulamaGuncellemeleri {
    param([Parameter(Mandatory)][object[]]$Secilenler)
    $tarama = Get-UygulamaTaramaSonucu
    $taramaNedeni = switch ($tarama.Durum) {
        'Tamam' { $null }
        'WingetYok' { 'WinGet bulunamadı. Windows uygulama yükleyicisini kontrol edin.' }
        'Baglanti' { 'Güncelleme doğrulanamadı. İnternet bağlantınızı kontrol edin.' }
        default { 'Güncelleme listesi doğrulanamadı. İşlem kaydını kontrol edin.' }
    }
    foreach ($aday in $Secilenler) {
        $islem = [pscustomobject]@{ Durum='Atlandı'; Neden=$taramaNedeni; YenidenDenenebilir=[bool]$taramaNedeni }
        if (-not $taramaNedeni) {
            $eslesen = @($tarama.Liste | Where-Object {
                $_.Id -eq $aday.Id -and $_.Kaynak -eq $aday.Kaynak -and $_.Kurulu -eq $aday.Kurulu -and $_.Yeni -eq $aday.Yeni
            })
            if ($aday.Id -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Id.StartsWith('-') -or
                $aday.Kaynak -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Kaynak.StartsWith('-') -or
                $aday.Yeni -notmatch '^[^\s"\x00-\x1f]+$' -or $aday.Yeni.StartsWith('-') -or $aday.Yeni -eq 'Unknown') {
                $islem.Neden = 'Paket kimliği, kaynağı veya hedef sürümü doğrulanamadı.'
            } elseif ($eslesen.Count -ne 1) {
                $islem.Neden = 'Önizlemedeki paket, kaynak ve sürümler güncel taramada eşleşmedi. Yeni listeyi gözden geçirin.'
            } else {
                try { $islem = Invoke-UygulamaGuncelleme -Id $aday.Id -Ad $aday.Ad -Kaynak $aday.Kaynak -Surum $aday.Yeni }
                catch {
                    $islem.Durum = 'Başarısız'
                    $islem.Neden = "Güncelleme tamamlanamadı: $($_.Exception.Message)"
                    $islem.YenidenDenenebilir = $true
                }
            }
        }
        [pscustomobject]@{
            Id=$aday.Id; Ad=$aday.Ad; Kaynak=$aday.Kaynak; Kurulu=$aday.Kurulu; Yeni=$aday.Yeni
            Durum=$islem.Durum; Neden=$islem.Neden; YenidenDenenebilir=$islem.YenidenDenenebilir
        }
    }
}

function Invoke-UygulamaBakimi {
    Yaz 'ADIM' 'Uygulama güncellemeleri'
    # Store'un kendi taraması (Fotoğraflar, Hesap Makinesi gibi Windows uygulamaları)
    try {
        Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop |
            Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction Stop | Out-Null
        Tamam 'Microsoft Store güncelleme taraması başlatıldı.'
    } catch { Uyari 'Store taraması başlatılamadı. Başlat menüsünden Microsoft Store uygulamasını açıp güncellemeleri denetleyin.' }

    Bilgi 'Kurulu tüm uygulamalar taranıyor...'
    try {
        if (-not (Test-Winget)) { throw 'winget bulunamadı.' }
        $liste = @(Get-UygulamaGuncellemeleri)
    } catch {
        Uyari "Uygulama güncellemeleri doğrulanamadı: $($_.Exception.Message)"
        return
    }
    $temel = @($liste | Where-Object { $_.Tur -eq 'Temel' })
    $diger = @($liste | Where-Object { $_.Tur -ne 'Temel' })

    if ($temel.Count -eq 0) { Tamam 'Windows temel bileşenleri (Visual C++, .NET, WebView2...) güncel.' }
    else {
        Bilgi "$($temel.Count) Windows temel bileşeni güncelleniyor."
        foreach ($p in $temel) { [void](Update-Uygulama -Id $p.Id -Ad "$($p.Ad) $($p.Kurulu) → $($p.Yeni)") }
    }

    if ($diger.Count -eq 0) { Tamam 'Dışarıdan kurduğunuz uygulamaların hepsi güncel.' }
    else {
        foreach ($p in $diger) { Bilgi "Güncellemesi var: $($p.Ad)  $($p.Kurulu) → $($p.Yeni)"; $script:BekleyenUygulamalar.Add($p) }
        Bildir "$($diger.Count) uygulamanın yeni sürümü var (otomatik güncellenmedi; Uygulamalar sayfasından seçip güncelleyebilirsiniz)."
    }
}

