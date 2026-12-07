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
param([switch]$Kaldir, [switch]$Yukseltildi, [switch]$Sessiz, [int]$BekleId = 0, [switch]$Sihirbaz, [string]$HataDosyasi)

$ErrorActionPreference = 'Stop'
$UrunAdi   = 'Uptoday'
$KisaAd    = 'Uptoday'
$Hedef     = Join-Path $env:ProgramFiles 'Uptoday'
$Veri      = Join-Path $env:ProgramData 'Uptoday'
$Anahtar   = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday'
$GorevAdi  = 'Uptoday'
# 5.4'ten önceki ("Bakım Merkezi") konumlar: kurulumda yenilerine taşınır, kaldırmada silinir
$EskiHedef    = Join-Path $env:ProgramFiles 'Bakim Merkezi'
$EskiVeri     = Join-Path $env:ProgramData 'BakimMerkezi'
$EskiAnahtar  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\BakimMerkezi'
$EskiGorevAdi = 'Bilgisayar Bakim Araci'
$Kisayollar = @(
    (Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\$KisaAd.lnk"),
    (Join-Path $env:PUBLIC "Desktop\$KisaAd.lnk")
)
# 5.3'ten önceki adla ("Bakım Merkezi") oluşturulmuş kısayollar; kurulum ve kaldırmada silinir
$EskiKisayollar = @(
    (Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Bakım Merkezi.lnk"),
    (Join-Path $env:PUBLIC "Desktop\Bakım Merkezi.lnk")
)

Add-Type -AssemblyName PresentationFramework
function Show-Mesaj([string]$Metin, [string]$Ikon = 'Information', [string]$Dugme = 'OK') {
    # DefaultDesktopOnly: pencere gizli PowerShell'den açıldığında da en önde görünsün
    [System.Windows.MessageBox]::Show($Metin, "$KisaAd Kurulumu", $Dugme, $Ikon, 'None', 'DefaultDesktopOnly')
}

# --- Yönetici değilsek yönetici olarak yeniden başlat ---------------------------------
$kimlik = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($Yukseltildi) { [void](Show-Mesaj 'Kurulum yönetici hesabıyla yapılmalıdır.' 'Warning'); exit 1 }
    $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Yukseltildi" + $(if ($Kaldir) { ' -Kaldir' } else { '' })
    try { Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -ArgumentList $arg -ErrorAction Stop }
    catch { [void](Show-Mesaj 'Kurulum için yönetici izni gerekiyor. İzin isteğine "Evet" deyin.' 'Warning') }
    exit
}

# Kurulu program açıksa dosyaları değiştirmeden önce kapatılmasını iste
function Close-AcikProgram {
    if ($BekleId) { try { Wait-Process -Id $BekleId -Timeout 60 -ErrorAction Stop } catch {} }
    $acik = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $k = $_.CommandLine; $_.ProcessId -ne $PID -and $k -and
                       ($Hedef, $EskiHedef | Where-Object { $k.IndexOf("$_\Program\BakimAraci.ps1", [StringComparison]::OrdinalIgnoreCase) -ge 0 }) })
    if (-not $acik.Count) { return $true }
    if ($Sessiz) { throw 'Uptoday henüz kapanmadı; güncelleme ertelendi.' }
    if ($Sihirbaz) { throw 'Uptoday şu anda açık (veya otomatik bakım sürüyor). Programı kapatıp yeniden deneyin.' }
    if (-not $Sessiz -and (Show-Mesaj "$KisaAd şu anda açık (veya otomatik bakım sürüyor).`n`nDevam etmek için kapatılsın mı? Süren bir bakım yarıda kalır." 'Warning' 'YesNo') -ne 'Yes') { return $false }
    foreach ($s in $acik) { Stop-Process -Id $s.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 1
    return $true
}

try {
    # ================================================================ KALDIRMA ===
    if ($Kaldir) {
        if ((Show-Mesaj "$UrunAdi bu bilgisayardan kaldırılsın mı?" 'Question' 'YesNo') -ne 'Yes') { exit }
        if (-not (Close-AcikProgram)) { exit }
        foreach ($g in $GorevAdi, $EskiGorevAdi) { Unregister-ScheduledTask -TaskName $g -Confirm:$false -ErrorAction SilentlyContinue }
        foreach ($k in $Kisayollar + $EskiKisayollar) { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
        foreach ($a in $Anahtar, $EskiAnahtar) { Remove-Item -Path $a -Recurse -Force -ErrorAction SilentlyContinue }
        $veriler = @($Veri, $EskiVeri | Where-Object { Test-Path -LiteralPath $_ })
        if ($veriler.Count -and (Show-Mesaj "Ayarlar ve bakım raporları da silinsin mi?`n`n$($veriler -join "`n")" 'Question' 'YesNo') -eq 'Yes') {
            foreach ($v in $veriler) { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
        }
        # Bu betik program klasöründen çalıştığı için klasörü birkaç saniye sonra ayrı bir işlem siler
        Set-Location $env:TEMP
        Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -WindowStyle Hidden `
            -ArgumentList "/c ping 127.0.0.1 -n 4 >nul & rmdir /s /q `"$Hedef`" & rmdir /s /q `"$EskiHedef`""
        [void](Show-Mesaj "$UrunAdi kaldırıldı.")
        exit
    }

    # ================================================================ KURULUM ====
    $kaynak = Split-Path (Split-Path $PSCommandPath)   # Uptoday.exe'nin bulunduğu klasör
    foreach ($gerekli in 'Uptoday.exe', 'OKUBENI.txt', 'Program\BakimAraci.ps1', 'Program\Kurulum.ps1', 'Program\Motor\BakimMotoru.psm1', 'Program\Arayuz\AnaPencere.xaml', 'Program\Arayuz\Arayuz.ps1') {
        if (-not (Test-Path (Join-Path $kaynak $gerekli))) { throw "Kurulum dosyası eksik: $gerekli. Zip içindeki tüm dosyaları birlikte çıkarın." }
    }
    if ($kaynak.TrimEnd('\') -ieq $Hedef) { [void](Show-Mesaj "$UrunAdi zaten bu klasörde kurulu.`n$Hedef"); exit }

    $surum = '?'
    if ((Get-Content (Join-Path $kaynak 'Program\Motor\BakimMotoru.psm1') -Raw -Encoding UTF8) -match "\`$script:Surum\s*=\s*'([^']+)'") { $surum = $Matches[1] }
    $eski = (Get-ItemProperty -Path $Anahtar -ErrorAction SilentlyContinue).DisplayVersion
    if (-not $eski) { $eski = (Get-ItemProperty -Path $EskiAnahtar -ErrorAction SilentlyContinue).DisplayVersion }
    $eskiV = $eski -as [version]; $yeniV = $surum -as [version]
    $soru = if ($eski -and $eskiV -and $yeniV -and $eskiV -eq $yeniV) { "$UrunAdi $eski zaten kurulu. Yeniden kurulsun mu? (Ayarlarınız korunur.)" }
            elseif ($eski -and $eskiV -and $yeniV -and $eskiV -gt $yeniV) { "Bilgisayarda daha yeni bir sürüm ($eski) kurulu. Eski sürüm $surum kurulsun mu?" }
            elseif ($eski) { "$UrunAdi $eski kurulu. Sürüm $surum ile güncellensin mi? (Ayarlarınız korunur.)" } else { "$UrunAdi $surum şu klasöre kurulacak:`n$Hedef`n`nBaşlat menüsüne ve masaüstüne kısayol eklenecek. Devam edilsin mi?" }
    if (-not ($Sessiz -or $Sihirbaz) -and (Show-Mesaj $soru 'Question' 'YesNo') -ne 'Yes') { exit }
    if (-not (Close-AcikProgram)) { exit }

    # Dosyaları kopyala (eski program dosyaları temizlenir; ayarlar ProgramData'da olduğu için korunur)
    # Önce yanına kopyala, sonra değiştir: kopyalama yarıda kalırsa eski kurulum bozulmaz
    New-Item -ItemType Directory -Path $Hedef -Force | Out-Null
    $ogeler = @('Program','Uptoday.exe','OKUBENI.txt')
    # Önceki güncellemelerden kalan geçici klasörleri temizle; kurulum eksiksizse yedeklere gerek yoktur
    if (-not ($ogeler | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Hedef $_)) })) {
        Get-ChildItem -LiteralPath $Hedef -Directory -Force | Where-Object Name -match '^(Hazirlik|OncekiSurum)-[0-9a-f]{32}$' |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
    $kimlikKodu = [guid]::NewGuid().ToString('N')
    $yeniKlasor = Join-Path $Hedef ('Hazirlik-' + $kimlikKodu)
    $yedekKlasor = Join-Path $Hedef ('OncekiSurum-' + $kimlikKodu)
    New-Item -ItemType Directory -Path $yeniKlasor,$yedekKlasor -ErrorAction Stop | Out-Null
    foreach ($d in $ogeler) { Copy-Item -LiteralPath (Join-Path $kaynak $d) -Destination $yeniKlasor -Recurse -Force -ErrorAction Stop }
    $eskiTasindi = New-Object 'System.Collections.Generic.List[string]'
    $yeniTasindi = New-Object 'System.Collections.Generic.List[string]'
    try {
        foreach ($d in $ogeler) {
            $hedefOge = Join-Path $Hedef $d
            if (Test-Path -LiteralPath $hedefOge) {
                Move-Item -LiteralPath $hedefOge -Destination (Join-Path $yedekKlasor $d) -ErrorAction Stop
                $eskiTasindi.Add($d)
            }
            Move-Item -LiteralPath (Join-Path $yeniKlasor $d) -Destination $hedefOge -ErrorAction Stop
            $yeniTasindi.Add($d)
        }
    } catch {
        $kurulumHatasi = $_
        foreach ($d in $yeniTasindi) { Move-Item -LiteralPath (Join-Path $Hedef $d) -Destination (Join-Path $yeniKlasor $d) -ErrorAction Stop }
        foreach ($d in $eskiTasindi) { Move-Item -LiteralPath (Join-Path $yedekKlasor $d) -Destination (Join-Path $Hedef $d) -ErrorAction Stop }
        throw $kurulumHatasi
    }
    Remove-Item -LiteralPath $yeniKlasor, $yedekKlasor -Recurse -Force -ErrorAction SilentlyContinue
    # Önceki uygulama içi güncellemelerin indirme klasörleri (ProgramData\Uptoday\Guncelleme-<guid>) birikmesin; bu betiğin çalıştığı klasör kalır
    if (Test-Path -LiteralPath $Veri) {
        Get-ChildItem -LiteralPath $Veri -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^Guncelleme-[0-9a-f]{32}$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
                           -not $PSScriptRoot.StartsWith($_.FullName + '\', [StringComparison]::OrdinalIgnoreCase) } |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
    Get-ChildItem -LiteralPath (Join-Path $Hedef 'Program') -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    Unblock-File -LiteralPath (Join-Path $Hedef 'Uptoday.exe') -ErrorAction SilentlyContinue
    $exe = Join-Path $Hedef 'Uptoday.exe'

    # Kısayollar
    foreach ($k in $EskiKisayollar) { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
    $kabuk = New-Object -ComObject WScript.Shell
    foreach ($k in $Kisayollar) {
        $l = $kabuk.CreateShortcut($k)
        $l.TargetPath = $exe; $l.WorkingDirectory = $Hedef; $l.IconLocation = "$exe,0"
        $l.Description = 'Windows güncelleme, sağlık kontrolü ve temizlik'
        $l.Save()
    }

    # "Yüklü uygulamalar" kaydı
    New-Item -Path $Anahtar -Force | Out-Null
    $boyutKB = [int]((Get-ChildItem -LiteralPath $Hedef -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
    $degerler = [ordered]@{
        DisplayName = $UrunAdi; DisplayVersion = $surum; Publisher = $KisaAd; DisplayIcon = "$exe,0"
        InstallLocation = $Hedef; InstallDate = (Get-Date -Format 'yyyyMMdd')
        UninstallString = "`"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Hedef\Program\Kurulum.ps1`" -Kaldir"
    }
    foreach ($a in $degerler.Keys) { Set-ItemProperty -Path $Anahtar -Name $a -Value $degerler[$a] }
    foreach ($a in 'NoModify', 'NoRepair') { New-ItemProperty -Path $Anahtar -Name $a -Value 1 -PropertyType DWord -Force | Out-Null }
    New-ItemProperty -Path $Anahtar -Name EstimatedSize -Value $boyutKB -PropertyType DWord -Force | Out-Null

    # Ayarlar ve raporlar (ProgramData\BakimMerkezi -> ProgramData\Uptoday) program ilk açılışta Initialize-Bakim ile taşınır.

    # Haftalık bakım açıksa (eski veya yeni adla) yeni konumu ve adı kullanacak şekilde yeniden kaydet
    $eskiGorev = Get-ScheduledTask -TaskName $EskiGorevAdi -ErrorAction SilentlyContinue
    if ($eskiGorev -or (Get-ScheduledTask -TaskName $GorevAdi -ErrorAction SilentlyContinue)) {
        Import-Module (Join-Path $Hedef 'Program\Motor\BakimMotoru.psm1') -Force -DisableNameChecking
        Initialize-Bakim -Kok (Join-Path $Hedef 'Program')
        $h = Get-HaftalikBakim -GorevAdi $(if ($eskiGorev) { $EskiGorevAdi } else { $GorevAdi })
        if ($null -ne $h.Gun -and $h.Saat) {
            Set-HaftalikBakim -Gun $h.Gun -Saat $h.Saat -BetikYolu (Join-Path $Hedef 'Program\BakimAraci.ps1')
            if ($eskiGorev) { Unregister-ScheduledTask -TaskName $EskiGorevAdi -Confirm:$false -ErrorAction SilentlyContinue }
        }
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

    if ($Sessiz) { Start-Process -FilePath $exe; exit 0 }
    if ($Sihirbaz) { exit 0 }   # programı sihirbazın son sayfası açar
    if ((Show-Mesaj "Kurulum tamamlandı.`n`nProgramı Başlat menüsünden veya masaüstündeki `"$KisaAd`" simgesinden açabilirsiniz.`n`nŞimdi açılsın mı?" 'Information' 'YesNo') -eq 'Yes') {
        Start-Process -FilePath $exe
    }
} catch {
    if ($Sihirbaz) {
        if ($HataDosyasi) { try { Set-Content -LiteralPath $HataDosyasi -Value $_.Exception.Message -Encoding UTF8 } catch {} }
        exit 1
    }
    [void](Show-Mesaj "İşlem tamamlanamadı:`n`n$($_.Exception.Message)" 'Error')
    exit 1
}
