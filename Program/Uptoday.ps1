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

function Show-BaslangicHatasi([string]$Metin) {
    try {
        $raporlar = Join-Path $env:ProgramData 'Uptoday\Raporlar'
        New-Item -ItemType Directory -Path $raporlar -Force | Out-Null
        Add-Content -Path (Join-Path $raporlar 'Hata.log') -Value "$(Get-Date -Format 's')  $Metin" -Encoding UTF8
    } catch {}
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
$script:TekKopya = New-Object System.Threading.Mutex($false, 'Global\Uptoday')
$sahip = $false
try { $sahip = $script:TekKopya.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $sahip = $true }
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
    $sonuc = Invoke-BakimAdimlari -Adimlar $ayar.SeciliAdimlar -RaporSaklamaGun $ayar.RaporSaklamaGun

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
    [void](Send-HataRaporu -Bolum Baslangic -Kod $_.Exception.HResult -Bekle)
    Show-BaslangicHatasi ("Arayüz açılamadı:`n$($_.Exception.Message)`n`n$($_.InvocationInfo.PositionMessage)`n`n" +
                          "Arayüzsüz bakım için: Uptoday.exe -Otomatik")
    exit 1
}
