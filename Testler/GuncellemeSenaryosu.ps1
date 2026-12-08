#Requires -Version 5.1
# Upgrade from the previous published release to this build. Only GitHub's disposable
# Windows runner; never call this on a user PC. Runs after KurulumSenaryolari.ps1.
$ErrorActionPreference='Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or -not $env:RUNNER_TEMP) { throw 'Upgrade test runs only on the CI runner.' }
$kok=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $kok 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
function ConvertTo-TestSurum([string]$s) { $v=[version]$s; [version]::new($v.Major,$v.Minor,[math]::Max(0,$v.Build)) }
$surum=Get-BakimSurumu
$yeniV=ConvertTo-TestSurum $surum
$yeniKurulum=Join-Path $kok "cikti\Uptoday-Kurulum-$surum.exe"
$hedef=Join-Path $env:ProgramFiles 'Uptoday'
$veri=Join-Path $env:ProgramData 'Uptoday'
$anahtar='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday'
$gorev='Uptoday'
if (-not (Test-Path -LiteralPath $yeniKurulum -PathType Leaf)) { throw 'Setup package missing.' }

# Previous published release (strictly older than this build)
$etiketler=@(gh release list --exclude-drafts --exclude-pre-releases --limit 50 --json tagName --jq '.[].tagName')
if ($LASTEXITCODE -ne 0) { throw 'Release list could not be read.' }
$onceki=$etiketler | Where-Object { $_ -match '^v\d+\.\d+(\.\d+)?$' } |
    ForEach-Object { [pscustomobject]@{Etiket=$_; Surum=(ConvertTo-TestSurum $_.Substring(1))} } |
    Where-Object { $_.Surum -lt $yeniV -and $_.Surum -ge [version]'5.6.4' } | Sort-Object Surum | Select-Object -Last 1
if (-not $onceki) { Write-Host 'No previous release with a setup package; upgrade test skipped.'; return }
$indirme=Join-Path $env:RUNNER_TEMP ('UptodayOnceki-' + [guid]::NewGuid().ToString('N'))
gh release download $onceki.Etiket --pattern 'Uptoday-Kurulum-*.exe' --dir $indirme
if ($LASTEXITCODE -ne 0) { throw "Previous setup could not be downloaded: $($onceki.Etiket)" }
$eskiKurulum=@(Get-ChildItem -LiteralPath $indirme -Filter 'Uptoday-Kurulum-*.exe')[0].FullName

function Invoke-Kurulum([string]$Dosya) {
    $log=Join-Path $env:RUNNER_TEMP ('UptodaySetup-' + [guid]::NewGuid().ToString('N') + '.log')
    $p=Start-Process -FilePath $Dosya -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/LOG="' + $log + '"')) -Wait -PassThru
    if ($p.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 25 | Write-Host }
        throw "Setup failed ($Dosya): $($p.ExitCode)"
    }
}

# Start clean: the previous test left the new build installed
Unregister-ScheduledTask -TaskName $gorev -Confirm:$false -ErrorAction SilentlyContinue
foreach ($folder in 'CommonPrograms','CommonDesktopDirectory') { Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath($folder)) 'Uptoday.lnk') -Force -ErrorAction SilentlyContinue }
foreach ($p in $hedef,$veri) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
Remove-Item -LiteralPath $anahtar -Recurse -Force -ErrorAction SilentlyContinue

Invoke-Kurulum $eskiKurulum
$eskiSurum=(Get-ItemProperty -LiteralPath $anahtar).DisplayVersion
if ((ConvertTo-TestSurum $eskiSurum) -ne $onceki.Surum) { throw "Previous version not installed: $eskiSurum" }
Write-Host "Previous release $eskiSurum installed."

# User state created by the previous version: a changed setting, weekly maintenance and a report
$hazirla=@'
param($Hedef)
$ErrorActionPreference='Stop'
Import-Module (Join-Path $Hedef 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
Initialize-Bakim -Kok (Join-Path $Hedef 'Program') -KorumaAtla
$a=Get-BakimAyarlari; $a.RaporSaklamaGun=45; Save-BakimAyarlari $a
Set-HaftalikBakim -Gun Wednesday -Saat '09:30' -BetikYolu (Join-Path $Hedef 'Program\Uptoday.ps1')
'@
$hazirlaYolu=Join-Path $env:RUNNER_TEMP 'UptodayOncekiDurum.ps1'
[IO.File]::WriteAllText($hazirlaYolu,$hazirla,(New-Object Text.UTF8Encoding $true))
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hazirlaYolu -Hedef $hedef
if ($LASTEXITCODE -ne 0) { throw 'Previous version state could not be prepared.' }
$rapor=Join-Path $veri 'Raporlar\CI-onceki-rapor.html'
[void][IO.Directory]::CreateDirectory((Split-Path $rapor))
[IO.File]::WriteAllText($rapor,'<html>previous</html>')

Invoke-Kurulum $yeniKurulum

$kayit=Get-ItemProperty -LiteralPath $anahtar
if ($kayit.DisplayVersion -ne $surum -or $kayit.InstallLocation -ine $hedef) { throw "Upgrade registration incorrect: $($kayit.DisplayVersion)" }
$beklenenExe='{0}.{1}.{2}.0' -f $yeniV.Major,$yeniV.Minor,$yeniV.Build
if ((Get-Item -LiteralPath (Join-Path $hedef 'Uptoday.exe')).VersionInfo.FileVersion -ne $beklenenExe) { throw 'Upgraded EXE version mismatch.' }
foreach ($k in 'Arayuz','Motor') {
    foreach ($f in Get-ChildItem -LiteralPath (Join-Path $kok "Program\$k") -File) {
        $kurulu=Join-Path $hedef "Program\$k\$($f.Name)"
        if (-not (Test-Path -LiteralPath $kurulu -PathType Leaf)) { throw "Upgraded file missing: Program\$k\$($f.Name)" }
        if ((Get-FileHash -LiteralPath $kurulu).Hash -ne (Get-FileHash -LiteralPath $f.FullName).Hash) { throw "Upgraded file is not from this build: Program\$k\$($f.Name)" }
    }
}
foreach ($eskiOge in 'Program\BakimAraci.ps1','Program\Motor\BakimMotoru.psm1') {
    if (Test-Path -LiteralPath (Join-Path $hedef $eskiOge)) { throw "Legacy update marker installed: $eskiOge" }
}
$artik=@(Get-ChildItem -LiteralPath $hedef -Directory | Where-Object { $_.Name -match '^(Hazirlik|OncekiSurum)-' })
if ($artik.Count) { throw "Upgrade left staging folders: $($artik.Name -join ', ')" }

$ayar=[IO.File]::ReadAllText((Join-Path $veri 'Ayarlar.json'),[Text.Encoding]::UTF8) | ConvertFrom-Json
if ($ayar.RaporSaklamaGun -ne 45) { throw 'Upgrade did not preserve settings.' }
if ([IO.File]::ReadAllText($rapor) -ne '<html>previous</html>') { throw 'Upgrade did not preserve reports.' }

$g=Get-ScheduledTask -TaskName $gorev -ErrorAction SilentlyContinue
if (-not $g) { throw 'Weekly maintenance task lost during upgrade.' }
$arg="$(@($g.Actions)[0].Arguments)"
if ($arg.IndexOf("$hedef\Program\Uptoday.ps1",[StringComparison]::OrdinalIgnoreCase) -lt 0) { throw "Weekly task points to the wrong script: $arg" }
$tetik=@($g.Triggers)[0]
if ([int]$tetik.DaysOfWeek -ne 8 -or ([datetime]$tetik.StartBoundary).ToString('HH:mm') -ne '09:30') { throw "Weekly task schedule changed: $($tetik.DaysOfWeek) $($tetik.StartBoundary)" }
Unregister-ScheduledTask -TaskName $gorev -Confirm:$false
Write-Host "Upgrade from $eskiSurum to $surum passed: files, settings, reports and weekly task preserved."
