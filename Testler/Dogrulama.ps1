#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$motor = Join-Path $kok 'Program\Motor\BakimMotoru.psm1'
Import-Module $motor -Force -DisableNameChecking
$surum = Get-BakimSurumu
if ($surum -notmatch '^\d+\.\d+(\.\d+)?
Get-ChildItem (Join-Path $kok 'Program') -Recurse -File -Include *.ps1,*.psm1 | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    if ($e.Count) { throw "Sozdizimi hatasi: $($_.FullName)" }
}
$modul = Get-Module BakimMotoru
& $modul {
    function winget.exe { $global:LASTEXITCODE = 1; 'Unavailable' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Basarisiz winget taramasi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = 0; 'Unexpected output' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Taninmayan winget cikisi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = $script:WingetGuncelYok }
    if (@(Get-WingetTablosu).Count -ne 0) { throw 'Bos guncelleme sonucu hatali.' }
}
Write-Host 'Dogrulamalar basarili. Sistem bakimi veya dosya temizligi yapilmadi.'
$global:LASTEXITCODE = 0
) { throw 'Gecersiz surum.' }
Get-ChildItem (Join-Path $kok 'Program') -Recurse -File -Include *.ps1,*.psm1 | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    if ($e.Count) { throw "Sozdizimi hatasi: $($_.FullName)" }
}
$modul = Get-Module BakimMotoru
& $modul {
    function winget.exe { $global:LASTEXITCODE = 1; 'Unavailable' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Basarisiz winget taramasi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = 0; 'Unexpected output' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Taninmayan winget cikisi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = $script:WingetGuncelYok }
    if (@(Get-WingetTablosu).Count -ne 0) { throw 'Bos guncelleme sonucu hatali.' }
}
Write-Host 'Dogrulamalar basarili. Sistem bakimi veya dosya temizligi yapilmadi.'
$global:LASTEXITCODE = 0
