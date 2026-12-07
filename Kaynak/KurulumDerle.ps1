#Requires -Version 5.1
# Kurulum sihirbazını derler: cikti\BakimMerkezi-Kurulum-<sürüm>.exe
# Gereken: Inno Setup 6 (https://jrsoftware.org/isinfo.php) ve önceden Kaynak\Derle.ps1 ile üretilmiş BakimMerkezi.exe
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $kok 'BakimMerkezi.exe'))) { throw 'Önce Kaynak\Derle.ps1 ile BakimMerkezi.exe derlenmeli.' }

$iscc = @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 bulunamadı (ISCC.exe).' }

$kaynak = Get-Content (Join-Path $kok 'Program\Motor\BakimMotoru.psm1') -Raw -Encoding UTF8
if ($kaynak -notmatch "\`$script:Surum\s*=\s*'(\d+\.\d+(\.\d+)?)'") { throw 'Sürüm okunamadı.' }
$surum = $Matches[1]

& $iscc /Q "/DSurum=$surum" (Join-Path $PSScriptRoot 'Kurulum.iss')
if ($LASTEXITCODE -ne 0) { throw "Kurulum derlenemedi (ISCC kodu $LASTEXITCODE)." }
$cikti = Join-Path $kok "cikti\BakimMerkezi-Kurulum-$surum.exe"
if (-not (Test-Path -LiteralPath $cikti)) { throw "Kurulum dosyası oluşmadı: $cikti" }
Write-Host "Kurulum: $cikti"
$cikti
