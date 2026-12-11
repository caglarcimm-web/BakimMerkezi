#Requires -Version 5.1
# Run the WinForms tray with isolated files and intercept launches before they reach Windows.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$temp = Join-Path ([IO.Path]::GetTempPath()) ('UptodayTray-' + [guid]::NewGuid().ToString('N'))
$program = Join-Path $temp 'Program'
$motor = Join-Path $program 'Motor'
try {
    [void][IO.Directory]::CreateDirectory($motor)
    Copy-Item (Join-Path $root 'Program\Motor\Dil.ps1') $motor
    Copy-Item "$PSHOME\powershell.exe" (Join-Path $temp 'Uptoday.exe')
    $src = [IO.File]::ReadAllText((Join-Path $root 'Program\Tepsi.ps1'))
    $src = $src.Replace('[Environment]::GetFolderPath(''LocalApplicationData'')','$temp').Replace('$env:ProgramData','$temp')
    $checks = @'
    if (-not $simge.Visible -or $menu.Items.Count -ne 4) { throw 'Missing tray or menu' }
    $ikinci = $true
    $m = [Threading.Mutex]::new($false, "Local\Uptoday.Tepsi.$($kimlik.User.Value)", [ref]$ikinci)
    $m.Dispose()
    if ($ikinci) { throw 'Missing single instance guard' }
    [void][IO.Directory]::CreateDirectory((Split-Path $rapor))
    Set-Content $ayar '{"ArayuzDili":"tr"}' -Encoding UTF8
    $data = @{ BaslangicUtc='2026-01-01T01:00:00Z'; BitisUtc='2026-01-01T01:15:00Z'; Kaynaklar=@{} }
    foreach ($key in 'Windows','Suruculer','Programlar','Store') {
        $data.Kaynaklar[$key] = @{ Durum='Güncelleme bulundu'; Adaylar=@('fixture') }
    }
    $data | ConvertTo-Json -Depth 6 | Set-Content $rapor -Encoding UTF8
    Update-Tepsi
    if ($simge.Text -notlike '*4 aday, 0 atlandı' -or $tara.Text -ne 'Tümünü denetle') { throw $simge.Text }
    $data.Kaynaklar.Windows.Adaylar = @(@{Engel='skip'})
    $data | ConvertTo-Json -Depth 6 | Set-Content $rapor -Encoding UTF8
    Update-Tepsi
    if ($simge.Text -notlike '*3 aday, 1 atlandı') { throw $simge.Text }
    $data.Kaynaklar.Store.Durum = 'Ertelendi'
    $data | ConvertTo-Json -Depth 6 | Set-Content $rapor -Encoding UTF8
    Set-Content $ayar '{"ArayuzDili":"en"}' -Encoding UTF8
    Update-Tepsi
    if ($simge.Text -notlike '*Incomplete scan' -or $cik.Text -ne 'Exit tray') { throw $simge.Text }
    $script:calls = @()
    function Start-Process {
        param($FilePath,$WindowStyle,[switch]$PassThru,$ArgumentList)
        $script:calls += "$FilePath $ArgumentList"
        if ($PassThru) { return [Diagnostics.Process]::GetCurrentProcess() }
    }
    $ac.PerformClick()
    $tara.PerformClick()
    if ($calls.Count -ne 2 -or $calls[0] -notlike '*Uptoday.exe *' -or $calls[1] -notlike '*SessizGuncelleme.ps1" -YalnizTara' -or $tara.Enabled) { throw "Unexpected actions $calls" }
    $timer = [Windows.Forms.Timer]::new()
    $timer.Interval = 100
    $timer.Add_Tick({ $timer.Stop(); $cik.PerformClick() })
    $timer.Start()
    [Windows.Forms.Application]::Run()
    $timer.Dispose()
'@
    $tag = [guid]::NewGuid().ToString('N')
    $src = $src.Replace('[Windows.Forms.Application]::Run()', $checks).Replace('Local\Uptoday.Tepsi.', "Local\Uptoday.Tepsi.$tag.")
    $file = Join-Path $program 'Tepsi.ps1'
    [IO.File]::WriteAllText($file,$src,[Text.Encoding]::UTF8)
    & $file
    Write-Host 'Tray singleton, language, complete/partial status, open, check and exit passed.'
} finally {
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
