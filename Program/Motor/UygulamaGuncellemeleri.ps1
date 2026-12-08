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
    } catch { Uyari 'Store taraması başlatılamadı (Araçlar > Microsoft Store ile elle yapabilirsiniz).' }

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

# Registry and Store inventory only; do not query Win32_Product (it can repair MSI installations).
function ConvertTo-KuruluProgram($Kayit,[string]$Kapsam) {
    if (-not $Kayit.DisplayName -or $Kayit.SystemComponent -eq 1 -or $Kayit.ReleaseType -match 'Update|Hotfix|Security Update') { return }
    $boyut = $null
    try { if ($null -ne $Kayit.EstimatedSize -and [int64]$Kayit.EstimatedSize -gt 0) { $boyut = [int64]$Kayit.EstimatedSize * 1KB } } catch {}
    $tarih = [datetime]::MinValue
    $tarihMetni = if ([datetime]::TryParseExact("$($Kayit.InstallDate)",'yyyyMMdd',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$tarih)) { $tarih.ToString('dd.MM.yyyy') } else { 'Bilinmiyor' }
    $msi = $Kapsam -eq 'Bilgisayar' -and $Kayit.WindowsInstaller -eq 1 -and $Kayit.PSChildName -match '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$'
    $korunan = $Kayit.NoRemove -eq 1 -or (Test-Desenle "$($Kayit.DisplayName)" '^(Microsoft Visual C\+\+|Microsoft \.NET|Microsoft Windows|Windows Driver|Windows Software Development Kit|Microsoft Edge WebView2|Uptoday|Bakim Merkezi)') -or (Test-Desenle "$($Kayit.DisplayName)" '\b(driver|chipset|firmware|bluetooth|wireless|wi-?fi|wlan|ethernet|audio|graphics|touchpad|thunderbolt|management engine|serial io|rapid storage)\b') -or (Test-Desenle "$($Kayit.Publisher)" '^(Intel|Advanced Micro Devices|AMD|NVIDIA|Realtek|Qualcomm|MediaTek|Broadcom|Synaptics|ELAN|Dolby|Waves)\b')
    $yontem = if ($korunan) { 'Korunuyor' } elseif ($msi) { 'MSI' } else { 'Ayarlar' }
    [pscustomobject]@{Kimlik="$($Kayit.PSPath)";Ad="$($Kayit.DisplayName)";Surum="$($Kayit.DisplayVersion)";Yayinci="$($Kayit.Publisher)";Kapsam=$Kapsam;Tur=$(if ($msi) {'MSI'} else {'Masaüstü'});BoyutBayt=$boyut;Boyut=$(if($null -ne $boyut){('{0:N1} MB' -f ($boyut/1MB))}else{'Bilinmiyor'});Tarih=$tarihMetni;Yontem=$yontem;UrunKodu="$($Kayit.PSChildName)";Paket='';Pfn='';KurulumYolu="$($Kayit.InstallLocation)"}
}

function Get-KuruluProgramlar {
    $liste = New-Object 'System.Collections.Generic.List[object]'
    $kismi=$false
    $kaynaklar=@(
        @{Yol='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Bilgisayar'},
        @{Yol='HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Bilgisayar'},
        @{Yol='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Kullanıcı'}
    )
    foreach ($k in $kaynaklar) {
        try {
            if (-not (Test-Path -LiteralPath $k.Yol -ErrorAction Stop)) { continue }
            foreach ($anahtar in Get-ChildItem -LiteralPath $k.Yol -ErrorAction Stop) {
                try {
                    $p=Get-ItemProperty -LiteralPath $anahtar.PSPath -ErrorAction Stop
                    $o=ConvertTo-KuruluProgram $p $k.Kapsam
                    if ($o) { $liste.Add($o) }
                } catch { $kismi=$true }
            }
        } catch { $kismi=$true }
    }
    try {
        foreach ($p in Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and -not $_.IsResourcePackage }) {
            $izinli= -not $p.NonRemovable -and ($script:GereksizListe | Where-Object { Test-Desen $p.Name $_[0] } | Select-Object -First 1)
            $yontem=if ($p.NonRemovable) {'Korunuyor'} elseif ($izinli) {'Store'} else {'Ayarlar'}
            $liste.Add([pscustomobject]@{Kimlik="Appx:$($p.PackageFullName)";Ad="$($p.Name)";Surum="$($p.Version)";Yayinci="$($p.Publisher)";Kapsam='Kullanıcı';Tur='Store';BoyutBayt=$null;Boyut='Bilinmiyor';Tarih='Bilinmiyor';Yontem=$yontem;UrunKodu='';Paket="$($p.PackageFullName)";Pfn="$($p.PackageFamilyName)";KurulumYolu=""})
        }
    } catch { $kismi=$true }
    [pscustomobject]@{Liste=@($liste.ToArray() | Sort-Object Ad,Kimlik -Unique);Kismi=$kismi}
}

function Test-KuruluProgramKaydi($Program) {
    if ($Program.Yontem -eq 'Store') {
        # Paket güncellenmişse tam paket adı değişebilir; aynı aile hâlâ varsa kaldırılmış sayılmaz.
        return [bool](Get-AppxPackage -ErrorAction Stop | Where-Object {
            -not $_.IsResourcePackage -and -not $_.IsFramework -and $_.PackageFamilyName -eq $Program.Pfn
        } | Select-Object -First 1)
    }
    try {
        [void](Get-Item -LiteralPath $Program.Kimlik -ErrorAction Stop)
        return $true
    } catch {
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { return $false }
        throw
    }
}

function Remove-KuruluProgram($Secim) {
    $sonuc = [pscustomobject]@{
        Durum='Dogrulanamadi'; Neden='Seçilen uygulama güncel envanterde aynı kimlik, yayıncı, sürüm ve yöntemle doğrulanamadı.'
        YenidenBaslat=$false; Uygulama=$null
    }
    # Seçilen kayıt yeniden çözülür; kayıt defterindeki kaldırma komutları çalıştırılmaz.
    $envanter = Get-KuruluProgramlar
    $eslesen = @($envanter.Liste | Where-Object {
        $_.Kimlik -eq $Secim.Kimlik -and $_.Ad -eq $Secim.Ad -and $_.Surum -eq $Secim.Surum -and
        $_.Yayinci -eq $Secim.Yayinci -and $_.Yontem -eq $Secim.Yontem
    })
    if ($eslesen.Count -ne 1 -or $eslesen[0].Yontem -notin 'MSI','Store') { return $sonuc }
    $p = $eslesen[0]
    $sonuc.Uygulama = $p
    try {
        if ($p.Yontem -eq 'MSI') {
            if ($p.Kapsam -ne 'Bilgisayar' -or $p.UrunKodu -notmatch '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$') { return $sonuc }
            $kod = (Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') -ArgumentList @('/x',$p.UrunKodu,'/norestart') -Wait -PassThru -ErrorAction Stop).ExitCode
            if ($kod -eq 1602) {
                $sonuc.Durum = 'Iptal'
                $sonuc.Neden = 'Windows Installer işlemi iptal edildi olarak bildirdi.'
                return $sonuc
            }
            if ($kod -notin 0,1605,3010) {
                $sonuc.Durum = 'Hata'
                $sonuc.Neden = "Windows Installer kaldırmayı tamamlayamadı (kod $kod)."
                return $sonuc
            }
            if ($kod -eq 3010) {
                $script:YenidenBaslatGerekli = $true
                $sonuc.YenidenBaslat = $true
            }
        } elseif (-not $p.Pfn -or -not (Remove-GereksizUygulama -Paket $p.Paket -Ad $p.Ad -Pfn $p.Pfn)) {
            $sonuc.Durum = 'Hata'
            $sonuc.Neden = 'Store paketi kaldırılamadı. Ayrıntılar işlem kaydında.'
            return $sonuc
        }
    } catch {
        $sonuc.Durum = 'Hata'
        $sonuc.Neden = "Kaldırma işlemi tamamlanamadı: $($_.Exception.Message)"
        return $sonuc
    }

    try {
        if (Test-KuruluProgramKaydi $p) {
            $sonuc.Durum = if ($sonuc.YenidenBaslat) { 'YenidenBaslat' } else { 'KayitDuruyor' }
            $sonuc.Neden = if ($sonuc.YenidenBaslat) { 'Uygulama kaydı hâlâ var. Windows Installer yeniden başlatma istiyor. Yeniden başlattıktan sonra listeyi tarayın.' }
                else { 'Uygulama kaydı hâlâ var. Windows uygulama ayarlarından kaldırma durumunu kontrol edin.' }
        } else {
            $sonuc.Durum = 'Tamam'
            $sonuc.Neden = if ($p.Yontem -eq 'Store') { 'Paket ailesi geçerli kullanıcının kurulu Store paketlerinde bulunamadı.' }
                else { 'Uygulamanın Windows Installer envanter kaydı artık bulunmuyor.' }
        }
    } catch { $sonuc.Neden = "Uygulamanın kaldırıldığı doğrulanamadı: $($_.Exception.Message)" }
    $sonuc
}
