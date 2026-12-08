#Requires -Version 5.1
<#
    Uptoday - Başlatıcı
    ------------------------------------
    Programı açmak için üst klasördeki Uptoday.exe kullanılır (bu betiği çağırır).
      (parametresiz)  -> pencereli arayüz açılır
      -Otomatik       -> arayüzsüz tam bakım yapar (haftalık zamanlanmış görev bunu kullanır),
                         bitince Windows bildirimi gösterir ve raporu açar.
#>
param([switch]$Otomatik, [switch]$Yukseltildi)
# Modüller yalnızca yöneticinin yazabildiği sistem klasörlerinden yüklensin: kullanıcı klasörüne
# (Belgeler\WindowsPowerShell\Modules) konan sahte bir modül yükseltilmiş oturumda çalışmasın.
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')

$ErrorActionPreference = 'Continue'
$BetikYolu = $MyInvocation.MyCommand.Path
$Kok       = Split-Path -Parent $BetikYolu
$MotorYolu = Join-Path $Kok 'Motor\UptodayMotoru.psm1'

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

# --- Yönetici değilsek kendimizi yönetici olarak yeniden başlat --------------------
if (-not (Test-Yonetici)) {
    # Yükseltilmiş kopya hâlâ yönetici değilse döngüye girmeyelim
    if ($Yukseltildi) { Show-BaslangicHatasi 'Uptoday yönetici hesabıyla çalışmalıdır. Yönetici olarak açmayı deneyin.'; exit 1 }
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$BetikYolu`" -Yukseltildi"
    if ($Otomatik) { $arg += ' -Otomatik' } else { $arg = '-WindowStyle Hidden ' + $arg }
    try { Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -ArgumentList $arg -ErrorAction Stop }
    catch { Show-BaslangicHatasi 'Uptoday yönetici izni olmadan çalışamaz. Lütfen izin isteğine "Evet" deyin.' }
    exit
}

# Aynı anda iki kopya (iki pencere ya da pencere + haftalık görev) çalışmasın
# Kilit yalnızca yöneticilere açık oluşturulur. Gerçek Uptoday hep yönetici olarak çalıştığından kilidin sahibi
# yöneticiler/SYSTEM/bu hesap değilse adı başkası önceden almıştır: bakım sessizce atlanmasın, kilitsiz devam edilir.
function Open-TekKopyaKilidi([string]$Ad) {
    $izin = New-Object System.Security.AccessControl.MutexSecurity
    foreach ($sid in 'S-1-5-32-544', 'S-1-5-18') {
        $izin.AddAccessRule((New-Object System.Security.AccessControl.MutexAccessRule ([System.Security.Principal.SecurityIdentifier]$sid), 'FullControl', 'Allow'))
    }
    $yeni = $false
    $m = [System.Threading.Mutex]::new($false, $Ad, [ref]$yeni, $izin)
    $kimin = $m.GetAccessControl().GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    if ($kimin -notin @('S-1-5-32-544', 'S-1-5-18', [Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) { $m.Dispose(); throw 'Kilit başka bir hesaba ait.' }
    return $m
}
$sahip = $false
$kilitUyarisi = $null
try {
    $script:TekKopya = Open-TekKopyaKilidi 'Global\Uptoday'
    try { $sahip = $script:TekKopya.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $sahip = $true }
} catch {
    $script:TekKopya = $null
    $sahip = $true
    $kilitUyarisi = "Tek kopya kilidi kullanılamadı, kilitsiz devam edildi: $($_.Exception.Message)"
}
# Haftalık bakım zamanı geldiğinde pencere açıksa atlanmaz: kullanıcıya haber verilir ve pencere kapanana kadar beklenir
if (-not $sahip -and $Otomatik) {
    $arayuzAcik = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessId -ne $PID -and "$($_.CommandLine)" -match 'Uptoday\.ps1' -and "$($_.CommandLine)" -notmatch '-Otomatik' }).Count -gt 0
    if ($arayuzAcik) {
        $bildir = { param($b, $m) try { Import-Module $MotorYolu -Force -DisableNameChecking -ErrorAction Stop; Show-WindowsBildirimi -Baslik $b -Metin $m } catch {} }
        & $bildir 'Haftalık bakım bekliyor' 'Uptoday açık. Pencereyi kapattığınızda haftalık bakım başlayacak.'
        try { $sahip = $script:TekKopya.WaitOne([TimeSpan]::FromHours(2)) } catch [System.Threading.AbandonedMutexException] { $sahip = $true }
        if (-not $sahip) {
            & $bildir 'Haftalık bakım yapılamadı' 'Uptoday 2 saat boyunca açık kaldı. Bakımı Uptoday''deki Bakım sayfasından başlatabilirsiniz.'
            exit 1
        }
    }
}
if (-not $sahip) {
    # İkinci kopya açılmaz; açık pencere varsa küçültülmüşse geri açılır ve öne getirilir
    if (-not $Otomatik) {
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
        # Pencere yoksa otomatik bakım arka planda sürüyordur
        if ($p -eq [IntPtr]::Zero) { Show-BaslangicHatasi 'Otomatik bakım şu anda çalışıyor. Bitince Uptoday''i açabilirsiniz.' }
    }
    exit 0
}

foreach ($gerekli in 'Motor\UptodayMotoru.psm1', 'Arayuz\AnaPencere.xaml', 'Arayuz\Arayuz.ps1') {
    if (-not (Test-Path (Join-Path $Kok $gerekli))) {
        Show-BaslangicHatasi "Program dosyası eksik: $gerekli`n`nZip içindeki TÜM dosya ve klasörleri ($Kok) içine kopyaladığınızdan emin olun."
        exit 1
    }
}

try {
    Import-Module $MotorYolu -Force -DisableNameChecking -ErrorAction Stop
    Initialize-Bakim -Kok $Kok
    $script:BaslangicRaporKlasoru = Get-RaporKlasoru
    Write-BaslangicGunlugu $kilitUyarisi
} catch {
    Show-BaslangicHatasi "Bakım motoru yüklenemedi:`n$($_.Exception.Message)"
    exit 1
}

# ================================================================ OTOMATİK MOD ====
if ($Otomatik) {
    try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
    $Host.UI.RawUI.WindowTitle = 'Uptoday - otomatik bakım'
    $renkler = @{ OK = 'Green'; UYARI = 'Yellow'; HATA = 'Red'; NOT = 'Magenta'; BILGI = 'Gray'; HAM = 'DarkGray' }

    Initialize-Bakim -Kok $Kok -Cikis {
        param($o)
        switch ($o.Tur) {
            'ADIM'     { Write-Host ''; Write-Host "==== $($o.Metin) ====" -ForegroundColor Cyan }
            'ADIMSONUC' { Write-Host "  $($o.Metin)" -ForegroundColor Gray }
            'ILERLEME' { if ($o.Yuzde -lt 0) { Write-Host ">> $($o.Metin)" -ForegroundColor DarkCyan } else { Write-Host ">> $($o.Metin) (%$($o.Yuzde))" -ForegroundColor DarkCyan } }
            default    { Write-Host ("  [{0,-5}] {1}" -f $o.Tur, $o.Metin) -ForegroundColor $renkler[$o.Tur] }
        }
    }

    $kayit = Join-Path (Get-RaporKlasoru) "Bakim_$(Get-Date -Format 'yyyy-MM-dd_HH-mm').log"
    try { Start-Transcript -Path $kayit -Append | Out-Null } catch {}

    $ayar = Get-BakimAyarlari
    # Haftalık görev her zaman tam bakımdır; elle seçilen adımlar (ör. yalnızca sağlık) haftalık kapsamı daraltmasın
    try { $sonuc = Invoke-BakimAdimlari -Adimlar (Get-VarsayilanAdimlar) -RaporSaklamaGun $ayar.RaporSaklamaGun }
    catch {
        # Bakım yarıda kalırsa sessizce kapanmasın: kullanıcıya bildir, hatayı kayda yaz, geliştiriciye bildir (süreç kapanacağı için bekle)
        [void](Send-HataRaporu -Bolum Otomatik -Hata $_ -Bekle)
        Write-Host "Bakım tamamlanamadı: $($_.Exception.Message)" -ForegroundColor Red
        Show-WindowsBildirimi -Baslik 'Haftalık bakım tamamlanamadı' -Metin "$($_.Exception.Message) Ayrıntı: $kayit"
        try { Stop-Transcript | Out-Null } catch {}
        exit 1
    }

    $mesaj = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=$sonuc.Hata;Uyari=$sonuc.Uyari;BekleyenSayisi=@($sonuc.Bekleyen).Count})
    if ($sonuc.YenidenBaslat) { $mesaj += '. Yeniden başlatma gerekiyor.' }
    Show-WindowsBildirimi -Baslik 'Bilgisayar bakımı tamamlandı' -Metin $mesaj
    if ($ayar.RaporuOtomatikAc -and $sonuc.RaporYolu) {
        Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$($sonuc.RaporYolu)`""
    }
    Write-Host ''
    Write-Host "Bakım tamamlandı: $mesaj" -ForegroundColor Cyan
    try { Stop-Transcript | Out-Null } catch {}
    exit 0
}

# ================================================================ ARAYÜZ ===========
try {
    . (Join-Path $Kok 'Arayuz\Arayuz.ps1')
} catch {
    [void](Send-HataRaporu -Bolum Baslangic -Hata $_ -Bekle)
    Show-BaslangicHatasi ("Arayüz açılamadı:`n$($_.Exception.Message)`n`n$($_.InvocationInfo.PositionMessage)`n`n" +
                          "Arayüzsüz bakım için: Uptoday.exe -Otomatik")
    exit 1
}
