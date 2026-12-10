#Requires -Version 5.1
<#
    Uptoday - Kurulum / Kaldırma
    ---------------------------------------------
    Kur.cmd bu betiği çağırır. Program şuraya kurulur:  %ProgramFiles%\Uptoday
    Ayarlar ve raporlar şurada tutulur:                %ProgramData%\Uptoday
    Başlat menüsü ve masaüstü kısayolu oluşturur, "Yüklü uygulamalar" listesine ekler.
    Kaldırma: Ayarlar > Uygulamalar > Yüklü uygulamalar > Uptoday > Kaldır
              (veya: Kurulum.ps1 -Kaldir)
#>
# -Sessiz: program içinden otomatik güncelleme (soru sormaz, bitince programı yeniden açar)
# -BekleId: güncellemeyi başlatan programın kapanması beklenir
# -Sihirbaz: kurulum sihirbazından (Setup.exe) çağrılır; soru sormaz, hatayı -HataDosyasi'na yazar, programı açmaz
param([switch]$Kaldir, [switch]$Yukseltildi, [switch]$Sessiz, [int]$BekleId = 0, [switch]$Sihirbaz, [switch]$Magaza, [string]$HataDosyasi,
      [ValidateSet('auto', 'tr', 'en')][string]$Dil = 'auto')
# Modüller yalnızca yöneticinin yazabildiği sistem klasörlerinden yüklensin: kullanıcı klasörüne
# (Belgeler\WindowsPowerShell\Modules) konan sahte bir modül yükseltilmiş oturumda çalışmasın.
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')

$ErrorActionPreference = 'Stop'
$UrunAdi   = 'Uptoday'
$KisaAd    = 'Uptoday'
$Hedef     = Join-Path $env:ProgramFiles 'Uptoday'
$Veri      = Join-Path $env:ProgramData 'Uptoday'
$exe       = Join-Path $Hedef 'Uptoday.exe'
$Anahtar   = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday'
$GorevAdi  = 'Uptoday'
$TaramaGoreviAdi = 'Uptoday Guncelleme Taramasi'
$YamaGoreviAdi = 'Uptoday Windows Yamalari'
$SurucuGoreviAdi = 'Uptoday Surucu Guncellemeleri'
$StoreGoreviAdi = 'Uptoday Microsoft Store'
$ProgramGoreviAdi = 'Uptoday Program Guncellemeleri'
# 5.4'ten önceki ("Bakım Merkezi") konumlar: kurulumda yenilerine taşınır, kaldırmada silinir
$EskiHedef    = Join-Path $env:ProgramFiles 'Bakim Merkezi'
$EskiVeri     = Join-Path $env:ProgramData 'BakimMerkezi'
$EskiAnahtar  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\BakimMerkezi'
$EskiGorevAdi = 'Bilgisayar Bakim Araci'
$KisayolKlasorleri = @(
    [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonPrograms),
    [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonDesktopDirectory)
)
$Kisayollar = @($KisayolKlasorleri | Where-Object { $_ } | ForEach-Object { Join-Path $_ "$KisaAd.lnk" })
# 5.3 ve öncesinde kullanılan kısayol adı.
$EskiKisayollar = @($KisayolKlasorleri | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'Bakım Merkezi.lnk' })

function Get-KurulumDili([string]$Secim, [string]$AyarDosyasi, [System.Globalization.CultureInfo]$WindowsDili) {
    if ($Secim -in 'tr', 'en') { return $Secim }
    if ($AyarDosyasi -and (Test-Path -LiteralPath $AyarDosyasi -PathType Leaf)) {
        try {
            $tercih = (Get-Content -LiteralPath $AyarDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json).ArayuzDili
            if ($tercih -is [string] -and $tercih -in 'tr', 'en') { return $tercih }
        } catch {
            # Eski veya bozuk ayarlar kaldırmayı engellemesin.
        }
    }
    if ($WindowsDili.TwoLetterISOLanguageName -eq 'tr') { return 'tr' }
    'en'
}

$ayarDosyasi = if ($Kaldir -or $Sessiz) { Join-Path $Veri 'Ayarlar.json' }
$script:KurulumDili = Get-KurulumDili $Dil $ayarDosyasi ([System.Globalization.CultureInfo]::CurrentUICulture)

function Get-KurulumMetni([string]$Turkce, [string]$Ingilizce) {
    if ($script:KurulumDili -eq 'tr') { return $Turkce }
    $Ingilizce
}

Add-Type -AssemblyName PresentationFramework
function Show-Mesaj([string]$Metin, [string]$Ikon = 'Information', [string]$Dugme = 'OK', [string]$Varsayilan = 'None') {
    # DefaultDesktopOnly: pencere gizli PowerShell'den açıldığında da en önde görünsün
    [System.Windows.MessageBox]::Show($Metin, (Get-KurulumMetni "$KisaAd Kurulumu" "$KisaAd Setup"), $Dugme, $Ikon, $Varsayilan, 'DefaultDesktopOnly')
}

# --- Yönetici değilsek yönetici olarak yeniden başlat ---------------------------------
$kimlik = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($Yukseltildi) { [void](Show-Mesaj (Get-KurulumMetni 'Kurulum yönetici hesabıyla yapılmalıdır.' 'Setup requires an administrator account.') 'Warning'); exit 1 }
    $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Yukseltildi -Dil $script:KurulumDili" + $(if ($Kaldir) { ' -Kaldir' } else { '' })
    try { Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -ArgumentList $arg -ErrorAction Stop }
    catch { [void](Show-Mesaj (Get-KurulumMetni 'Kurulum için yönetici izni gerekiyor. İzin isteğine "Evet" deyin.' 'Setup requires administrator permission. Choose "Yes" at the permission prompt.') 'Warning') }
    exit
}

function Remove-UptodayKullaniciKlasoru([string]$Kok) {
    $tamKok = [IO.Path]::GetFullPath($Kok)
    $hedef = Join-Path $tamKok 'Uptoday'
    $oge = Get-Item -LiteralPath $hedef -Force -ErrorAction Stop
    if (-not $oge.PSIsContainer -or $oge.FullName -ine $hedef) { throw (Get-KurulumMetni 'Kullanıcı veri klasörü doğrulanamadı.' 'The user data folder could not be verified.') }
    for ($ust = $oge; $ust; $ust = $ust.Parent) {
        if ($ust.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw (Get-KurulumMetni 'Kullanıcı veri yolu bağlantı içeriyor.' 'The user data path contains a link.') }
    }
    # .NET alt klasörlerdeki bağlantıların hedeflerine girmez.
    [IO.Directory]::Delete($hedef,$true)
}

# Kurulu program açıksa dosyaları değiştirmeden önce kapatılmasını iste
function Close-AcikProgram {
    $yamaGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $YamaGoreviAdi -ErrorAction SilentlyContinue
    if ($yamaGorevi.State -eq 'Running') { throw (Get-KurulumMetni 'Uptoday Windows yamalarını işliyor. Görev tamamlanınca yeniden deneyin.' 'Uptoday is processing Windows patches. Try again when the task finishes.') }
    $surucuGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $SurucuGoreviAdi -ErrorAction SilentlyContinue
    if ($surucuGorevi.State -eq 'Running') { throw (Get-KurulumMetni 'Uptoday sürücüleri güncelliyor. Görev tamamlanınca yeniden deneyin.' 'Uptoday is updating drivers. Try again when the task finishes.') }
    $storeGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $StoreGoreviAdi -ErrorAction SilentlyContinue
    if ($storeGorevi.State -eq 'Running') { throw (Get-KurulumMetni 'Uptoday Microsoft Store güncellemelerini işliyor. Görev tamamlanınca yeniden deneyin.' 'Uptoday is processing Microsoft Store updates. Try again when the task finishes.') }
    $programGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $ProgramGoreviAdi -ErrorAction SilentlyContinue
    if ($programGorevi.State -eq 'Running') { throw (Get-KurulumMetni 'Uptoday program güncellemelerini işliyor. Görev tamamlanınca yeniden deneyin.' 'Uptoday is processing app updates. Try again when the task finishes.') }
    $acik = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction Stop |
        Where-Object { $k = $_.CommandLine; $_.ProcessId -ne $PID -and $k -and
                       ($Hedef, $EskiHedef | Where-Object {
                           $k.IndexOf("$_\Program\Uptoday.ps1", [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                           $k.IndexOf("$_\Program\SessizGuncelleme.ps1", [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                           $k.IndexOf("$_\Program\BakimAraci.ps1", [StringComparison]::OrdinalIgnoreCase) -ge 0
                       }) })
    if (-not $acik.Count) { return $true }
    if ($Sessiz) { throw (Get-KurulumMetni 'Uptoday henüz kapanmadı; güncelleme ertelendi.' 'Uptoday is still open. The update was postponed.') }
    if ($Sihirbaz) { throw (Get-KurulumMetni 'Uptoday şu anda açık (veya otomatik bakım sürüyor). Programı kapatıp yeniden deneyin.' 'Uptoday is open or running automatic maintenance. Close Uptoday and try again.') }
    $soru = Get-KurulumMetni "$KisaAd şu anda açık (veya otomatik bakım sürüyor).`n`nDevam etmek için kapatılsın mı? Süren bir bakım yarıda kalır." `
                             "$KisaAd is open or running automatic maintenance.`n`nClose it to continue? Any maintenance in progress will be interrupted."
    if ((Show-Mesaj $soru 'Warning' 'YesNo') -ne 'Yes') { return $false }
    # Soru açıkken kullanıcı programı kendisi kapatmış olabilir: zaten kapanmış işlem hata sayılmaz
    foreach ($s in $acik) { Stop-Process -Id $s.ProcessId -Force -ErrorAction SilentlyContinue }
    foreach ($s in $acik) { try { Wait-Process -Id $s.ProcessId -Timeout 10 -ErrorAction Stop } catch {} }
    if (@($acik | Where-Object { Get-Process -Id $_.ProcessId -ErrorAction SilentlyContinue }).Count) { throw (Get-KurulumMetni 'Uptoday kapatılamadı. Programı kapatıp yeniden deneyin.' 'Could not close Uptoday. Close it and try again.') }
    Start-Sleep -Seconds 1
    return $true
}

# Klasördeki betiklerin (Arayuz.ps1, UptodayMotoru.psm1 ve parçaları) yüklediği (. (Join-Path $PSScriptRoot 'X.ps1')) dosya adları
function Get-YuklenenParcalar([string]$Klasor) {
    $adlar = foreach ($b in Get-ChildItem -LiteralPath $Klasor -File | Where-Object { $_.Extension -in '.ps1','.psm1' }) {
        foreach ($m in [regex]::Matches([IO.File]::ReadAllText($b.FullName), "\.\s*\(Join-Path\s+\`$PSScriptRoot\s+'([^']+)'\)")) { $m.Groups[1].Value }
    }
    @($adlar | Sort-Object -Unique)
}

# Copy all incoming files before changing the installed version. Return staging paths
# so the caller can keep the backup until shortcut and registry setup succeeds.
function Install-UptodayDosyalari([string]$Kaynak,[string]$Hedef) {
    $ogeler = @('Program','Uptoday.exe','OKUBENI.txt')
    if ([IO.Path]::GetFullPath($Kaynak).TrimEnd('\') -ieq [IO.Path]::GetFullPath($Hedef).TrimEnd('\')) { throw (Get-KurulumMetni 'Kaynak ve hedef aynı olamaz.' 'The source and destination must be different.') }
    foreach ($d in $ogeler) { if (-not (Test-Path -LiteralPath (Join-Path $Kaynak $d))) { throw (Get-KurulumMetni "Kurulum kaynağı eksik: $d" "Setup source is missing: $d") } }
    New-Item -ItemType Directory -Path $Hedef -Force | Out-Null
    if ((Get-Item -LiteralPath $Hedef -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw (Get-KurulumMetni 'Kurulum hedefi bağlantı olamaz.' 'The installation folder cannot be a link.') }
    $kod=[guid]::NewGuid().ToString('N')
    $hazirlik=Join-Path $Hedef ('Hazirlik-' + $kod)
    $yedek=Join-Path $Hedef ('OncekiSurum-' + $kod)
    $eskiTasindi=New-Object 'System.Collections.Generic.List[string]'
    $yeniTasindi=New-Object 'System.Collections.Generic.List[string]'
    try {
        New-Item -ItemType Directory -Path $hazirlik,$yedek -ErrorAction Stop | Out-Null
        foreach ($d in $ogeler) { Copy-Item -LiteralPath (Join-Path $Kaynak $d) -Destination $hazirlik -Recurse -Force -ErrorAction Stop }
        # Eski güncelleyicinin aradığı dosyalar yalnızca indirme paketinde bulunur.
        foreach ($eskiOge in 'Program\BakimAraci.ps1', 'Program\Motor\BakimMotoru.psm1') {
            $yol = Join-Path $hazirlik $eskiOge
            if (Test-Path -LiteralPath $yol -PathType Leaf) { Remove-Item -LiteralPath $yol -Force -ErrorAction Stop }
        }
        foreach ($d in $ogeler) {
            $hedefOge=Join-Path $Hedef $d
            if (Test-Path -LiteralPath $hedefOge) {
                Move-Item -LiteralPath $hedefOge -Destination (Join-Path $yedek $d) -ErrorAction Stop
                $eskiTasindi.Add($d)
            }
            Move-Item -LiteralPath (Join-Path $hazirlik $d) -Destination $hedefOge -ErrorAction Stop
            $yeniTasindi.Add($d)
        }
    } catch {
        $hata=$_
        $geriAlmaHatalari=New-Object 'System.Collections.Generic.List[string]'
        foreach ($d in $yeniTasindi) {
            try { Move-Item -LiteralPath (Join-Path $Hedef $d) -Destination (Join-Path $hazirlik $d) -ErrorAction Stop }
            catch { $geriAlmaHatalari.Add($d) }
        }
        foreach ($d in $eskiTasindi) {
            try { Move-Item -LiteralPath (Join-Path $yedek $d) -Destination (Join-Path $Hedef $d) -ErrorAction Stop }
            catch { $geriAlmaHatalari.Add($d) }
        }
        if ($geriAlmaHatalari.Count) {
            $script:OncekiSurumKullanilabilir = $false
            throw (Get-KurulumMetni "Kurulum ve geri alma tamamlanamadı. Önceki dosyalar korunuyor: $yedek" "Setup and rollback could not finish. Previous files are kept here: $yedek")
        }
        Remove-Item -LiteralPath $hazirlik,$yedek -Recurse -Force -ErrorAction SilentlyContinue
        throw $hata
    }
    [pscustomobject]@{Hazirlik=$hazirlik;Yedek=$yedek}
}

# Dosyalar yerleştikten sonraki bir adım (kısayol, kayıt, görev) başarısız olursa önceki sürüme dön
function Undo-UptodayDosyalari($Kurulum,[string]$Hedef) {
    $sorun=$false
    foreach ($d in 'Program','Uptoday.exe','OKUBENI.txt') {
        $hedefOge=Join-Path $Hedef $d
        $yedekOge=Join-Path $Kurulum.Yedek $d
        try {
            if (Test-Path -LiteralPath $hedefOge) { Move-Item -LiteralPath $hedefOge -Destination (Join-Path $Kurulum.Hazirlik $d) -ErrorAction Stop }
            if (Test-Path -LiteralPath $yedekOge) { Move-Item -LiteralPath $yedekOge -Destination $hedefOge -ErrorAction Stop }
        } catch { $sorun=$true }
    }
    if (-not $sorun) { Remove-Item -LiteralPath $Kurulum.Hazirlik,$Kurulum.Yedek -Recurse -Force -ErrorAction SilentlyContinue }
    -not $sorun
}


function Get-GuncellemeKlasoru {
    $dosyalar = Split-Path -Parent $PSScriptRoot
    if (-not $dosyalar -or (Split-Path -Leaf $dosyalar) -ine 'dosyalar') { return }
    $aday = Get-Item -LiteralPath (Split-Path -Parent $dosyalar) -Force -ErrorAction SilentlyContinue
    $veriOgesi = Get-Item -LiteralPath $Veri -Force -ErrorAction SilentlyContinue
    if ($aday -and $aday.PSIsContainer -and $veriOgesi -and $veriOgesi.PSIsContainer -and
        $aday.Parent.FullName -ieq $Veri -and $aday.Name -match '^Guncelleme-[0-9a-f]{32}$' -and
        -not (($aday.Attributes -bor $veriOgesi.Attributes) -band [IO.FileAttributes]::ReparsePoint)) {
        return $aday.FullName
    }
}

$paketKlasoru = if ($Sessiz -and -not $Kaldir) { Get-GuncellemeKlasoru }
$script:OncekiSurumKullanilabilir = $Sessiz -and (Test-Path -LiteralPath $exe -PathType Leaf) -and
    (Test-Path -LiteralPath (Join-Path $Hedef 'Program\Uptoday.ps1') -PathType Leaf)
$hataMetni = $null
try {
    # Paket doğrulaması hata verse bile yeniden açmadan önce eski pencerenin kapanmasını bekle.
    if ($BekleId) { try { Wait-Process -Id $BekleId -Timeout 60 -ErrorAction Stop } catch {} }
    # ================================================================ KALDIRMA ===
    if ($Kaldir) {
        $onay = Get-KurulumMetni "$UrunAdi bu bilgisayardan kaldırılsın mı?" "Uninstall $UrunAdi from this computer?"
        if ((Show-Mesaj $onay 'Question' 'YesNo') -ne 'Yes') { exit }
        if (-not (Close-AcikProgram)) { exit }
        # Silinemeyen her öğe sonunda kullanıcıya bildirilir; başarı yalnızca her şey gerçekten silindiyse gösterilir
        $kalanlar = New-Object System.Collections.Generic.List[string]
        foreach ($g in $GorevAdi, $EskiGorevAdi, $TaramaGoreviAdi, $YamaGoreviAdi, $StoreGoreviAdi, $ProgramGoreviAdi, $SurucuGoreviAdi) {
            if (-not (Get-ScheduledTask -TaskName $g -ErrorAction SilentlyContinue)) { continue }
            try { Unregister-ScheduledTask -TaskName $g -Confirm:$false -ErrorAction Stop }
            catch { $kalanlar.Add((Get-KurulumMetni "Zamanlanmış görev: $g" "Scheduled task: $g")) }
        }
        foreach ($k in @($Kisayollar + $EskiKisayollar) + $Anahtar + $EskiAnahtar) {
            if (-not (Test-Path -LiteralPath $k)) { continue }
            try { Remove-Item -LiteralPath $k -Recurse -Force -ErrorAction Stop } catch { $kalanlar.Add($k) }
        }
        $KullaniciVeriKoku = [Environment]::GetFolderPath('LocalApplicationData')
        $KullaniciVeri = if ($KullaniciVeriKoku) { Join-Path $KullaniciVeriKoku 'Uptoday' }
        $KullaniciDurumAnahtari = 'HKCU:\Software\Uptoday\ArkaPlanGuncelleme'
        $DonanimBildirimAnahtari = 'HKCU:\Software\Uptoday\DonanimGeriBildirim'
        $veriler = @($Veri, $EskiVeri, $KullaniciVeri, $KullaniciDurumAnahtari, $DonanimBildirimAnahtari |
            Where-Object { $_ -and (Test-Path -LiteralPath $_) })
        # Veri silme geri alınamaz: Enter'a basmak "Hayır" olsun
        $hesap = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $konumlar = $veriler -join "`n"
        $veriOnayi = Get-KurulumMetni "Ayarlar, bakım raporları ve güncelleme geçmişi de silinsin mi?`nKullanıcı verileri: $hesap`n`n$konumlar" `
                                     "Also remove settings, maintenance reports, and update history?`nUser data: $hesap`n`n$konumlar"
        if ($veriler.Count -and (Show-Mesaj $veriOnayi 'Question' 'YesNo' 'No') -eq 'Yes') {
            foreach ($v in $veriler) {
                try {
                    if ($v -eq $KullaniciVeri) { Remove-UptodayKullaniciKlasoru $KullaniciVeriKoku }
                    else { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction Stop }
                } catch { $kalanlar.Add($v) }
            }
        }
        # Bu betik program klasöründen çalıştığı için klasörü ayrı bir işlem siler ve sonucu o bildirir
        Set-Location $env:TEMP
        $tirnak = { param($s) "'" + ($s -replace "'", "''") + "'" }
        $sonucUyari = Get-KurulumMetni "$UrunAdi kaldırıldı ancak şu öğeler silinemedi. Bunları elle silebilirsiniz:" `
                                      "$UrunAdi was uninstalled, but these items could not be removed. You can remove them manually:"
        $sonucTamam = Get-KurulumMetni "$UrunAdi kaldırıldı." "$UrunAdi was uninstalled."
        $sonucBaslik = Get-KurulumMetni "$KisaAd Kurulumu" "$KisaAd Setup"
        $sonBetik = @"
Add-Type -AssemblyName PresentationFramework
`$kalanlar = @($(@($kalanlar | ForEach-Object { & $tirnak $_ }) -join ','))
foreach (`$k in $(& $tirnak $Hedef), $(& $tirnak $EskiHedef)) {
    for (`$i = 0; `$i -lt 10 -and (Test-Path -LiteralPath `$k); `$i++) { Start-Sleep -Seconds 1; Remove-Item -LiteralPath `$k -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath `$k) { `$kalanlar += `$k }
}
if (`$kalanlar.Count) { `$metin = $(& $tirnak $sonucUyari); `$ikon = 'Warning'; `$metin += "``n``n" + (`$kalanlar -join "``n") }
else { `$metin = $(& $tirnak $sonucTamam); `$ikon = 'Information' }
[void][System.Windows.MessageBox]::Show(`$metin, $(& $tirnak $sonucBaslik), 'OK', `$ikon, 'None', 'DefaultDesktopOnly')
"@
        Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -WorkingDirectory $env:TEMP `
            -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($sonBetik)))
        exit
    }

    # ================================================================ KURULUM ====
    $kaynak = Split-Path (Split-Path $PSCommandPath)   # Uptoday.exe'nin bulunduğu klasör
    foreach ($gerekli in 'Uptoday.exe', 'OKUBENI.txt', 'Program\Uptoday.ps1', 'Program\Kurulum.ps1', 'Program\YoneticiIslemi.ps1', 'Program\SessizGuncelleme.ps1', 'Program\SessizWindowsYamalari.ps1', 'Program\Motor\UptodayMotoru.psm1', 'Program\Arayuz\AnaPencere.xaml', 'Program\Arayuz\Arayuz.ps1', 'Program\Arayuz\Xaml.en.json') {
        if (-not (Test-Path (Join-Path $kaynak $gerekli))) {
            throw (Get-KurulumMetni "Kurulum dosyası eksik: $gerekli. Zip içindeki tüm dosyaları birlikte çıkarın." "Setup file is missing: $gerekli. Extract all files from the ZIP together.")
        }
    }
    foreach ($klasor in 'Program\Arayuz', 'Program\Motor') {
        foreach ($parca in Get-YuklenenParcalar (Join-Path $kaynak $klasor)) {
            if (-not (Test-Path -LiteralPath (Join-Path $kaynak "$klasor\$parca") -PathType Leaf)) {
                throw (Get-KurulumMetni "Kurulum dosyası eksik: $klasor\$parca. Zip içindeki tüm dosyaları birlikte çıkarın." "Setup file is missing: $klasor\$parca. Extract all files from the ZIP together.")
            }
        }
    }
    if ($kaynak.TrimEnd('\') -ieq $Hedef) {
        [void](Show-Mesaj (Get-KurulumMetni "$UrunAdi zaten bu klasörde kurulu.`n$Hedef" "$UrunAdi is already installed in this folder.`n$Hedef")); exit
    }

    $surum = '?'
    if ((Get-Content (Join-Path $kaynak 'Program\Motor\UptodayMotoru.psm1') -Raw -Encoding UTF8) -match "\`$script:Surum\s*=\s*'([^']+)'") { $surum = $Matches[1] }
    $kurulu = Get-ItemProperty -LiteralPath $Anahtar -ErrorAction SilentlyContinue
    $eski = $kurulu.DisplayVersion
    $magazaKurulumu = $Magaza -or $kurulu.DagitimKanali -ceq 'Store'
    $ilkMagazaKurulumu = $magazaKurulumu -and $kurulu.DagitimKanali -cne 'Store'
    if (-not $eski) { $eski = (Get-ItemProperty -Path $EskiAnahtar -ErrorAction SilentlyContinue).DisplayVersion }
    $eskiV = $eski -as [version]; $yeniV = $surum -as [version]
    if ($eskiV) { $eskiV = [version]::new($eskiV.Major,$eskiV.Minor,[math]::Max(0,$eskiV.Build),[math]::Max(0,$eskiV.Revision)) }
    if ($yeniV) { $yeniV = [version]::new($yeniV.Major,$yeniV.Minor,[math]::Max(0,$yeniV.Build),[math]::Max(0,$yeniV.Revision)) }
    if (-not $yeniV) { throw (Get-KurulumMetni 'Kurulum paketinin sürüm bilgisi geçersiz.' 'The setup package version is invalid.') }
    $beklenen = '{0}.{1}.{2}.0' -f $yeniV.Major,$yeniV.Minor,[math]::Max(0,$yeniV.Build)
    if ((Get-Item -LiteralPath (Join-Path $kaynak 'Uptoday.exe') -ErrorAction Stop).VersionInfo.FileVersion -ne $beklenen) {
        throw (Get-KurulumMetni 'Kurulum paketinin EXE sürümü uyuşmuyor.' 'The executable version does not match the setup package.')
    }
    if ($magazaKurulumu -and -not $Magaza) {
        throw (Get-KurulumMetni 'Microsoft Store kurulumu için Store sürümüne ait imzalı kurucuyu kullanın.' 'Use the signed Microsoft Store installer to update this installation.')
    }
    if (($Sessiz -or $Sihirbaz) -and $eskiV -and $eskiV -gt $yeniV) {
        throw (Get-KurulumMetni 'Daha yeni bir sürüm kurulu. Eski sürüm otomatik olarak kurulmadı.' 'A newer version is already installed. Setup skipped the automatic downgrade.')
    }
    $soru = if ($eski -and $eskiV -and $eskiV -eq $yeniV) {
        Get-KurulumMetni "$UrunAdi $eski zaten kurulu. Yeniden kurulsun mu? (Ayarlarınız korunur.)" "$UrunAdi $eski is already installed. Reinstall it? Your settings will be kept."
    } elseif ($eski -and $eskiV -and $eskiV -gt $yeniV) {
        Get-KurulumMetni "Bilgisayarda daha yeni bir sürüm ($eski) kurulu. Eski sürüm $surum kurulsun mu?" "A newer version ($eski) is already installed. Install the older version ($surum)?"
    } elseif ($eski) {
        Get-KurulumMetni "$UrunAdi $eski kurulu. Sürüm $surum ile güncellensin mi? (Ayarlarınız korunur.)" "$UrunAdi $eski is installed. Update to $surum? Your settings will be kept."
    } else {
        Get-KurulumMetni "$UrunAdi $surum şu klasöre kurulacak:`n$Hedef`n`nBaşlat menüsüne ve masaüstüne kısayol eklenecek. Devam edilsin mi?" `
                         "$UrunAdi $surum will be installed here:`n$Hedef`n`nSetup will create Start menu and desktop shortcuts. Continue?"
    }
    if (-not ($Sessiz -or $Sihirbaz) -and (Show-Mesaj $soru 'Question' 'YesNo') -ne 'Yes') { exit }
    if ($Kisayollar.Count -ne 2) { throw (Get-KurulumMetni 'Windows Başlat menüsü veya ortak masaüstü klasörü bulunamadı.' 'Could not find the Windows Start menu or shared desktop folder.') }
    if (-not (Close-AcikProgram)) { exit }

    # Dosyaları kopyala (eski program dosyaları temizlenir; ayarlar ProgramData'da olduğu için korunur)
    # Önce yanına kopyala, sonra değiştir: kopyalama yarıda kalırsa eski kurulum bozulmaz
    $anahtarVardi = Test-Path -Path $Anahtar
    $kurulumDosyalari = Install-UptodayDosyalari $kaynak $Hedef
    # Önceki uygulama içi güncellemelerin indirme klasörleri (ProgramData\Uptoday\Guncelleme-<guid>) birikmesin; bu betiğin çalıştığı klasör kalır
    if (Test-Path -LiteralPath $Veri) {
        Get-ChildItem -LiteralPath $Veri -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^Guncelleme-[0-9a-f]{32}$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
                           -not $PSScriptRoot.StartsWith($_.FullName + '\', [StringComparison]::OrdinalIgnoreCase) } |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
    Get-ChildItem -LiteralPath (Join-Path $Hedef 'Program') -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    Unblock-File -LiteralPath (Join-Path $Hedef 'Uptoday.exe') -ErrorAction SilentlyContinue

    # Kısayollar
    foreach ($k in $EskiKisayollar) { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
    $kabuk = New-Object -ComObject WScript.Shell
    foreach ($k in $Kisayollar) {
        $l = $kabuk.CreateShortcut($k)
        $l.TargetPath = $exe; $l.WorkingDirectory = $Hedef; $l.IconLocation = "$exe,0"
        $l.Description = Get-KurulumMetni 'Windows güncelleme, sağlık kontrolü ve temizlik' 'Windows updates, health checks, and cleanup'
        $l.Save()
        if (-not (Test-Path -LiteralPath $k -PathType Leaf)) { throw (Get-KurulumMetni "Uptoday kısayolu oluşturulamadı: $k" "Could not create the Uptoday shortcut: $k") }
    }

    # "Yüklü uygulamalar" kaydı
    New-Item -Path $Anahtar -Force | Out-Null
    $aktifDosyalar = @((Get-ChildItem -LiteralPath (Join-Path $Hedef 'Program') -Recurse -File); (Get-Item -LiteralPath (Join-Path $Hedef 'Uptoday.exe')); (Get-Item -LiteralPath (Join-Path $Hedef 'OKUBENI.txt')))
    $boyutKB = [int](($aktifDosyalar | Measure-Object Length -Sum).Sum / 1KB)
    $degerler = [ordered]@{
        DisplayName = $UrunAdi; DisplayVersion = $surum; Publisher = $KisaAd; DisplayIcon = "$exe,0"
        InstallLocation = $Hedef; InstallDate = (Get-Date -Format 'yyyyMMdd')
        DagitimKanali = $(if ($magazaKurulumu) { 'Store' } else { 'GitHub' })
        UninstallString = "`"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Hedef\Program\Kurulum.ps1`" -Kaldir"
    }
    foreach ($a in $degerler.Keys) { Set-ItemProperty -Path $Anahtar -Name $a -Value $degerler[$a] }
    foreach ($a in 'NoModify', 'NoRepair') { New-ItemProperty -Path $Anahtar -Name $a -Value 1 -PropertyType DWord -Force | Out-Null }
    New-ItemProperty -Path $Anahtar -Name EstimatedSize -Value $boyutKB -PropertyType DWord -Force | Out-Null

    # Ayarlar ve raporlar (ProgramData\BakimMerkezi -> ProgramData\Uptoday) program ilk açılışta Initialize-Bakim ile taşınır.

    # Haftalık bakım açıksa (eski veya yeni adla) yeni konumu ve adı kullanacak şekilde yeniden kaydet
    $eskiGorev = Get-ScheduledTask -TaskName $EskiGorevAdi -ErrorAction SilentlyContinue
    if ($eskiGorev -or (Get-ScheduledTask -TaskName $GorevAdi -ErrorAction SilentlyContinue)) {
        Import-Module (Join-Path $Hedef 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
        Initialize-Bakim -Kok (Join-Path $Hedef 'Program')
        $h = Get-HaftalikBakim -GorevAdi $(if ($eskiGorev) { $EskiGorevAdi } else { $GorevAdi })
        # Tetikleyici okunamazsa görev silinmiş eski betiği göstermeye devam etmesin: programın varsayılanıyla (Pazar 20:00) yeniden kur
        $gun = if ($null -ne $h.Gun) { $h.Gun } else { [System.DayOfWeek]::Sunday }
        $saat = if ($h.Saat) { $h.Saat } else { '20:00' }
        Set-HaftalikBakim -Gun $gun -Saat $saat -BetikYolu (Join-Path $Hedef 'Program\Uptoday.ps1') -DevreDisi:($ilkMagazaKurulumu -or ($h.Kurulu -and -not $h.Etkin))
        if ($eskiGorev) { Unregister-ScheduledTask -TaskName $EskiGorevAdi -Confirm:$false -ErrorAction SilentlyContinue }
    }

    # Eski kurulum kaydını ve klasörünü kaldır (program dosyaları artık yeni klasörde)
    Remove-Item -Path $EskiAnahtar -Recurse -Force -ErrorAction SilentlyContinue
    if ((Test-Path -LiteralPath $EskiHedef) -and $EskiHedef -ine $Hedef) {
        Remove-Item -LiteralPath $EskiHedef -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $EskiHedef) {   # kilitli bir dosya kaldıysa birkaç saniye sonra yeniden dene
            Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -WindowStyle Hidden `
                -ArgumentList "/c ping 127.0.0.1 -n 6 >nul & rmdir /s /q `"$EskiHedef`""
        }
    }
    Import-Module (Join-Path $Hedef 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
    $eskiTaramaGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $TaramaGoreviAdi -ErrorAction SilentlyContinue
    Set-SessizGuncellemeGorevi -GorevAdi $TaramaGoreviAdi -DevreDisi:(Test-ArkaPlanGoreviDevreDisi $eskiTaramaGorevi $magazaKurulumu $ilkMagazaKurulumu)
    $eskiYamaGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $YamaGoreviAdi -ErrorAction SilentlyContinue
    $eskiStoreGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $StoreGoreviAdi -ErrorAction SilentlyContinue
    $eskiProgramGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $ProgramGoreviAdi -ErrorAction SilentlyContinue
    $eskiSurucuGorevi = Get-ScheduledTask -TaskPath '\' -TaskName $SurucuGoreviAdi -ErrorAction SilentlyContinue
    $surucuGoreviKaydedildi = $false
    $storeGoreviKaydedildi = $false
    $programGoreviKaydedildi = $false
    try {
        Set-SessizGuncellemeGorevi -GorevAdi $StoreGoreviAdi -Tur Store -DevreDisi:(Test-ArkaPlanGoreviDevreDisi $eskiStoreGorevi $magazaKurulumu $ilkMagazaKurulumu)
        $storeGoreviKaydedildi = $true
        Set-SessizGuncellemeGorevi -GorevAdi $ProgramGoreviAdi -Tur Programlar -DevreDisi:(Test-ArkaPlanGoreviDevreDisi $eskiProgramGorevi $magazaKurulumu $ilkMagazaKurulumu)
        $programGoreviKaydedildi = $true
        Set-SessizWindowsYamaGorevi -GorevAdi $SurucuGoreviAdi -Suruculer -DevreDisi:(Test-ArkaPlanGoreviDevreDisi $eskiSurucuGorevi $magazaKurulumu $ilkMagazaKurulumu)
        $surucuGoreviKaydedildi = $true
        Set-SessizWindowsYamaGorevi -GorevAdi $YamaGoreviAdi -DevreDisi:(Test-ArkaPlanGoreviDevreDisi $eskiYamaGorevi $magazaKurulumu $ilkMagazaKurulumu)
    } catch {
        if ($surucuGoreviKaydedildi -and -not $eskiSurucuGorevi) {
            Unregister-ScheduledTask -TaskPath '\' -TaskName $SurucuGoreviAdi -Confirm:$false -ErrorAction SilentlyContinue
        }
        if ($programGoreviKaydedildi -and -not $eskiProgramGorevi) {
            Unregister-ScheduledTask -TaskPath '\' -TaskName $ProgramGoreviAdi -Confirm:$false -ErrorAction SilentlyContinue
        }
        if ($storeGoreviKaydedildi -and -not $eskiStoreGorevi) {
            Unregister-ScheduledTask -TaskPath '\' -TaskName $StoreGoreviAdi -Confirm:$false -ErrorAction SilentlyContinue
        }
        if (-not $eskiTaramaGorevi) {
            Unregister-ScheduledTask -TaskPath '\' -TaskName $TaramaGoreviAdi -Confirm:$false -ErrorAction SilentlyContinue
        }
        throw
    }

    # Only the staging directories created by this successful transaction are removed.
    $kurulumTamam = $true
    Remove-Item -LiteralPath $kurulumDosyalari.Hazirlik,$kurulumDosyalari.Yedek -Recurse -Force -ErrorAction SilentlyContinue

    if ($Sihirbaz) { exit 0 }   # programı sihirbazın son sayfası açar
    $baslatOnay = Get-KurulumMetni "Kurulum tamamlandı.`n`nProgramı Başlat menüsünden veya masaüstündeki `"$KisaAd`" simgesinden açabilirsiniz.`n`nŞimdi açılsın mı?" `
                                  "Setup is complete.`n`nYou can open $KisaAd from the Start menu or desktop.`n`nOpen it now?"
    if (-not $Sessiz -and (Show-Mesaj $baslatOnay 'Information' 'YesNo') -eq 'Yes') {
        Start-Process -FilePath $exe
    }
} catch {
    $hataMetni = $_.Exception.Message
    if ($kurulumDosyalari -and -not $kurulumTamam) {
        if (Undo-UptodayDosyalari $kurulumDosyalari $Hedef) {
            if (-not $anahtarVardi) {
                Remove-Item -Path $Anahtar -Recurse -Force -ErrorAction SilentlyContinue
                if (-not $eski) { foreach ($k in $Kisayollar) { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue } }
            } elseif ($eski) {
                Set-ItemProperty -Path $Anahtar -Name DisplayVersion -Value $eski -ErrorAction SilentlyContinue
                if ($kurulu.DagitimKanali) { Set-ItemProperty -Path $Anahtar -Name DagitimKanali -Value $kurulu.DagitimKanali -ErrorAction SilentlyContinue }
                else { Remove-ItemProperty -Path $Anahtar -Name DagitimKanali -ErrorAction SilentlyContinue }
            }
            $hataMetni += Get-KurulumMetni "`n`nÖnceki sürüm geri yüklendi." "`n`nThe previous version was restored."
        } else {
            $script:OncekiSurumKullanilabilir = $false
            if (Test-Path -LiteralPath $kurulumDosyalari.Yedek) {
                $hataMetni += Get-KurulumMetni "`n`nÖnceki kurulum dosyaları korundu: $($kurulumDosyalari.Yedek)" "`n`nPrevious setup files were kept here: $($kurulumDosyalari.Yedek)"
            }
        }
    }
} finally {
    if ($paketKlasoru) {
        Remove-Item -LiteralPath $paketKlasoru -Recurse -Force -ErrorAction SilentlyContinue
    }
}
if ($hataMetni) {
    if ($Sessiz -and -not $Kaldir -and -not $kurulumTamam -and $script:OncekiSurumKullanilabilir -and
        (-not $BekleId -or -not (Get-Process -Id $BekleId -ErrorAction SilentlyContinue))) {
        try {
            Start-Process -FilePath $exe -WorkingDirectory $Hedef -ErrorAction Stop
            $hataMetni += Get-KurulumMetni "`n`nÖnceki Uptoday sürümü için yeniden başlatma isteği gönderildi." "`n`nSetup requested that the previous version of Uptoday reopen."
        } catch {
            $hataMetni += Get-KurulumMetni "`n`nÖnceki sürüm otomatik açılamadı. Uptoday'i Başlat menüsünden açabilirsiniz." "`n`nThe previous version could not reopen automatically. You can open Uptoday from the Start menu."
        }
    }
    if ($Sihirbaz -or ($Sessiz -and $HataDosyasi)) {
        if ($HataDosyasi) { try { Set-Content -LiteralPath $HataDosyasi -Value $hataMetni -Encoding UTF8 } catch {} }
    } else {
        [void](Show-Mesaj (Get-KurulumMetni "İşlem tamamlanamadı:`n`n$hataMetni" "The operation could not finish:`n`n$hataMetni") 'Error')
    }
    exit 1
}
if ($Sessiz) {
    try {
        Start-Process -FilePath $exe -WorkingDirectory $Hedef -ErrorAction Stop
        exit 0
    } catch {
        $uyari = Get-KurulumMetni "Güncelleme kuruldu ancak Uptoday otomatik açılamadı. Başlat menüsünden açabilirsiniz.`n`n$($_.Exception.Message)" `
                                 "The update was installed, but Uptoday could not reopen automatically. You can open it from the Start menu.`n`n$($_.Exception.Message)"
        [void](Show-Mesaj $uyari 'Warning')
        exit 1
    }
}
