#Requires -Version 5.1
<#
    Uptoday - Başlatıcı
    ------------------------------------
    Programı açmak için üst klasördeki Uptoday.exe kullanılır (bu betiği çağırır).
      (parametresiz)  -> pencereli arayüz açılır
      -Otomatik       -> eski görevler için yalnızca güncelleme taraması
#>
param([switch]$Otomatik)
# Modüller yalnızca yöneticinin yazabildiği sistem klasörlerinden yüklensin: kullanıcı klasörüne
# (Belgeler\WindowsPowerShell\Modules) konan sahte bir modül yükseltilmiş oturumda çalışmasın.
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')

$ErrorActionPreference = 'Continue'
$BetikYolu = $MyInvocation.MyCommand.Path
$Kok       = Split-Path -Parent $BetikYolu
$MotorYolu = Join-Path $Kok 'Motor\UptodayMotoru.psm1'

function Get-BaslangicMetni([string]$Turkce, [string]$English) {
    # Motor eksik ya da yüklenemiyor olsa bile başlangıç hatası Windows dilinde gösterilebilmeli.
    if ([Globalization.CultureInfo]::CurrentUICulture.Name -match '^tr(?:-|$)') { return $Turkce }
    return $English
}

function Test-Yonetici {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$script:BaslangicRaporKlasoru = $null
function Write-BaslangicGunlugu([string]$Metin) {
    if (-not $Metin -or -not $script:BaslangicRaporKlasoru) { return }
    try {
        $raporlar = Get-Item -LiteralPath $script:BaslangicRaporKlasoru -Force -ErrorAction Stop
        $veri = Get-Item -LiteralPath $raporlar.Parent.FullName -Force -ErrorAction Stop
        if (-not $raporlar.PSIsContainer -or
            (($raporlar.Attributes -bor $veri.Attributes) -band [IO.FileAttributes]::ReparsePoint)) { return }

        $yol = Join-Path $raporlar.FullName 'Hata.log'
        $gunluk = Get-Item -LiteralPath $yol -Force -ErrorAction SilentlyContinue
        if ($gunluk -and ($gunluk.PSIsContainer -or ($gunluk.Attributes -band [IO.FileAttributes]::ReparsePoint))) { return }
        Add-Content -LiteralPath $yol -Value ('{0:s}  {1}' -f (Get-Date), $Metin) -Encoding UTF8 -ErrorAction Stop
    } catch {}
}

function Show-BaslangicHatasi([string]$Metin) {
    Write-BaslangicGunlugu $Metin
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show($Metin, 'Uptoday', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error)
    } catch { Write-Host $Metin -ForegroundColor Red }
}

$script:SaltOkunur = -not (Test-Yonetici)
if ($Otomatik) {
    & (Join-Path $PSScriptRoot 'SessizGuncelleme.ps1') -YalnizTara
    exit $LASTEXITCODE
}

foreach ($gerekli in 'Motor\UptodayMotoru.psm1', 'Motor\Dil.ps1', 'Arayuz\AnaPencere.xaml', 'Arayuz\Xaml.en.json', 'Arayuz\Arayuz.ps1', 'YoneticiIslemi.ps1') {
    if (-not (Test-Path (Join-Path $Kok $gerekli))) {
        Show-BaslangicHatasi (Get-BaslangicMetni "Program dosyası eksik: $gerekli`n`nZip içindeki TÜM dosya ve klasörleri ($Kok) içine kopyaladığınızdan emin olun." `
            "A program file is missing: $gerekli`n`nMake sure you extracted every file and folder from the ZIP into $Kok.")
        exit 1
    }
}

try {
    Import-Module $MotorYolu -Force -DisableNameChecking -ErrorAction Stop
    $sahip = $false
    $kilitUyarisi = $null
    try {
        $kimlik = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $script:TekKopya = [System.Threading.Mutex]::new($false, "Local\Uptoday.UI.$kimlik")
        try { $sahip = $script:TekKopya.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $sahip = $true }
    } catch {
        if ($script:TekKopya) { $script:TekKopya.Dispose() }
        $script:TekKopya = $null
        $sahip = $true
        $kilitUyarisi = "Tek kopya kilidi kullanılamadı, kilitsiz devam edildi: $($_.Exception.Message)"
    }
    if (-not $sahip) {
        # İkinci kopya açılmaz; açık pencere varsa küçültülmüşse geri açılır ve öne getirilir
        Add-Type -Namespace Uptoday -Name Pencere -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string sinif, string baslik);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr p);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr p, int k);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr p);
'@
        # Pencere henüz açılıyor olabilir: birkaç saniye bekle
        for ($i = 0; $i -lt 20; $i++) {
            $p = [Uptoday.Pencere]::FindWindow($null, 'Uptoday')
            if ($p -ne [IntPtr]::Zero) {
                [void][Uptoday.Pencere]::ShowWindow($p, $(if ([Uptoday.Pencere]::IsIconic($p)) { 9 } else { 5 }))
                [void][Uptoday.Pencere]::SetForegroundWindow($p)
                break
            }
            Start-Sleep -Milliseconds 300
        }
        exit 0
    }

    Initialize-Bakim -Kok $Kok -SaltOkunur:$script:SaltOkunur
    if (-not $script:SaltOkunur) {
        $script:BaslangicRaporKlasoru = Get-RaporKlasoru
        Write-BaslangicGunlugu $kilitUyarisi
    }
} catch {
    Show-BaslangicHatasi (Get-BaslangicMetni "Bakım motoru yüklenemedi:`n$($_.Exception.Message)" "The maintenance engine could not load:`n$($_.Exception.Message)")
    exit 1
}


# ================================================================ ARAYÜZ ===========
try {
    . (Join-Path $Kok 'Arayuz\Arayuz.ps1')
} catch {
    [void](Send-HataRaporu -Bolum Baslangic -Hata $_ -Bekle)
    $ayrinti = "$($_.Exception.Message)`n`n$($_.InvocationInfo.PositionMessage)"
    Show-BaslangicHatasi (Get-BaslangicMetni "Arayüz açılamadı. $ayrinti" "The Uptoday window could not open. $ayrinti")
    exit 1
}
