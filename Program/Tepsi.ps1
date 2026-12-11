#Requires -Version 5.1
param([switch]$Oturum)
$ErrorActionPreference = 'Stop'
$exe = Join-Path (Split-Path $PSScriptRoot) 'Uptoday.exe'
$veri = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday'
$rapor = Join-Path $veri 'GuncellemeTaramasi\SonTarama.json'
$ayar = Join-Path $env:ProgramData 'Uptoday\Ayarlar.json'
$kimlik = [Security.Principal.WindowsIdentity]::GetCurrent()
$oturumSid = $kimlik.Groups | Where-Object Value -like 'S-1-5-5-*' | Select-Object -First 1
$kapali = Join-Path $veri 'TepsiOturum.txt'
if ($Oturum -and $oturumSid -and (Test-Path -LiteralPath $kapali) -and
    (Get-Content -LiteralPath $kapali -First 1) -eq $oturumSid.Value) { return }
$ilk = $false
$kilit = [Threading.Mutex]::new($true, "Local\Uptoday.Tepsi.$($kimlik.User.Value)", [ref]$ilk)
if (-not $ilk) { $kilit.Dispose(); return }

function Get-TepsiDurumu($Kayit) {
    if (-not $Kayit.BaslangicUtc) { return (Get-UptodayText 'Henüz tarama yok' 'No scan yet') }
    $saat = ([datetime]$Kayit.BaslangicUtc).ToLocalTime().ToString('dd.MM HH:mm')
    $sayi = 0; $atlanan = 0
    foreach ($id in 'Windows','Store','Suruculer','Programlar') {
        $k = $Kayit.Kaynaklar.$id
        if (-not $Kayit.BitisUtc -or $k.Durum -notin 'Güncelleme bulundu','Bu kapsamda güncelleme bulunmadı') {
            return (Get-UptodayText "$saat · Eksik tarama" "$saat · Incomplete scan")
        }
        foreach ($aday in $k.Adaylar) {
            if ($aday.Engel -or $aday.IstekUzerine) { $atlanan++ } elseif ($aday) { $sayi++ }
        }
    }
    Get-UptodayText "$saat · $sayi aday, $atlanan atlandı" "$saat · $sayi candidates, $atlanan skipped"
}

function Update-Tepsi {
    $tercih = try { (Get-Content -LiteralPath $ayar -Raw -Encoding UTF8 | ConvertFrom-Json).ArayuzDili } catch { 'auto' }
    $script:UptodayLanguage = Resolve-UptodayLanguage $tercih
    $ac.Text = Get-UptodayText "Uptoday’ı aç" 'Open Uptoday'
    $tara.Text = Get-UptodayText 'Tümünü denetle' 'Check all'
    $cik.Text = Get-UptodayText 'Tepsiden çık' 'Exit tray'
    $durum = try {
        if ($islem -and -not $islem.HasExited) { Get-UptodayText 'Denetleniyor…' 'Checking…' }
        elseif ($islem -and $islem.ExitCode -ne 0) { Get-UptodayText 'Denetleme tamamlanamadı' 'Check not completed' }
        elseif (Test-Path -LiteralPath $rapor) { Get-TepsiDurumu (Get-Content -LiteralPath $rapor -Raw -Encoding UTF8 | ConvertFrom-Json) }
        else { Get-TepsiDurumu $null }
    } catch { Get-UptodayText 'Kayıt okunamadı' 'Record unavailable' }
    $simge.Text = "Uptoday · $durum"
    $bilgi.Text = $durum
    $tara.Enabled = -not $islem -or $islem.HasExited
}

try {
    . (Join-Path $PSScriptRoot 'Motor\Dil.ps1')
    Add-Type -AssemblyName System.Windows.Forms,System.Drawing
    $surum = [IO.File]::GetLastWriteTimeUtc($exe)
    $simge = [Windows.Forms.NotifyIcon]::new()
    $simge.Icon = [Drawing.Icon]::ExtractAssociatedIcon($exe)
    $menu = [Windows.Forms.ContextMenuStrip]::new()
    $bilgi = $menu.Items.Add('Uptoday')
    $bilgi.Enabled = $false
    $ac = $menu.Items.Add('Open')
    $tara = $menu.Items.Add('Check')
    $cik = $menu.Items.Add('Exit')
    $simge.ContextMenuStrip = $menu
    $ac.Add_Click({ if ([IO.File]::Exists($exe)) { Start-Process -FilePath $exe } })
    $simge.Add_DoubleClick({ $ac.PerformClick() })
    $tara.Add_Click({
        try {
            if ($islem) { $islem.Dispose() }
            $script:islem = Start-Process -FilePath "$PSHOME\powershell.exe" -WindowStyle Hidden -PassThru -ArgumentList (
                '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'SessizGuncelleme.ps1') + '" -YalnizTara')
            Update-Tepsi
        } catch { $bilgi.Text = Get-UptodayText 'Tarama başlatılamadı' 'Could not start scan' }
    })
    $cik.Add_Click({
        try {
            if ($oturumSid) {
                [void][IO.Directory]::CreateDirectory($veri)
                [IO.File]::WriteAllText($kapali, $oturumSid.Value)
            }
        } finally { [Windows.Forms.Application]::ExitThread() }
    })
    $menu.Add_Opening({ Update-Tepsi })
    $saatci = [Windows.Forms.Timer]::new()
    $saatci.Interval = 15000
    $saatci.Add_Tick({
        if ([IO.File]::GetLastWriteTimeUtc($exe) -ne $surum) { [Windows.Forms.Application]::ExitThread(); return }
        Update-Tepsi
    })
    Update-Tepsi
    $simge.Visible = $true
    $saatci.Start()
    [Windows.Forms.Application]::Run()
} finally {
    if ($saatci) { $saatci.Dispose() }
    if ($simge) { $simge.Visible = $false; if ($simge.Icon) { $simge.Icon.Dispose() }; $simge.Dispose() }
    if ($menu) { $menu.Dispose() }
    if ($islem) { $islem.Dispose() }
    $kilit.ReleaseMutex()
    $kilit.Dispose()
}
