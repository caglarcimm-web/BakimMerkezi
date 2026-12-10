#Requires -Version 5.1
# Only GitHub's disposable Windows runner; never call this on a user PC.
$ErrorActionPreference='Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or -not $env:RUNNER_TEMP) { throw 'Installer smoke test runs only on the CI runner.' }
$kok=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $kok 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
$surum=Get-BakimSurumu
$setup=Join-Path $kok "cikti\Uptoday-Kurulum-$surum.exe"
$hedef=Join-Path $env:ProgramFiles 'Uptoday'
$veri=Join-Path $env:ProgramData 'Uptoday'
$anahtar='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday'
$eskiHedef=Join-Path $env:ProgramFiles 'Bakim Merkezi'
$eskiVeri=Join-Path $env:ProgramData 'BakimMerkezi'
$eskiAnahtar='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\BakimMerkezi'
foreach ($p in $hedef,$veri,$anahtar,$eskiHedef,$eskiVeri,$eskiAnahtar) {
    if (Test-Path -LiteralPath $p) { throw "Installer smoke test requires a clean runner: $p" }
}
if (-not (Test-Path -LiteralPath $setup -PathType Leaf)) { throw 'Setup package missing.' }
function Invoke-TestSetup {
    $log=Join-Path $env:RUNNER_TEMP ('UptodaySetup-' + [guid]::NewGuid().ToString('N') + '.log')
    $p=Start-Process -FilePath $setup -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/LOG="' + $log + '"')) -Wait -PassThru
    if ($p.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 25 | Write-Host }
        throw "Setup failed: $($p.ExitCode)"
    }
    $windowsDili = [Globalization.CultureInfo]::CurrentUICulture.Name
    $beklenenDil = if ($windowsDili -match '^tr(?:-|$)') { 'tr' } else { 'en' }
    $dilSatiri = 'Uptoday setup language: ' + $beklenenDil + '$'
    if (-not (Select-String -LiteralPath $log -Pattern $dilSatiri -Quiet)) {
        throw "Setup did not automatically choose $beklenenDil on Windows $windowsDili."
    }
    Write-Host "Setup automatically selected $beklenenDil on Windows $windowsDili."
    $kayit=Get-ItemProperty -LiteralPath $anahtar
    if ($kayit.DisplayVersion -ne $surum -or $kayit.InstallLocation -ine $hedef) { throw 'Uninstall registration incorrect.' }
    foreach ($ad in @('Uptoday.exe','Program\Kurulum.ps1','Program\Uptoday.ps1','Program\YoneticiIslemi.ps1','Program\SessizGuncelleme.ps1','Program\SessizWindowsYamalari.ps1','Program\Motor\UptodayMotoru.psm1','Program\Arayuz\AnaPencere.xaml','Program\Arayuz\Xaml.en.json','Program\Arayuz\Arayuz.ps1') + @(foreach ($k in 'Arayuz','Motor') { Get-ChildItem -LiteralPath (Join-Path $kok "Program\$k") -Filter '*.ps1' -File | ForEach-Object { "Program\$k\$($_.Name)" } })) {
        if (-not (Test-Path -LiteralPath (Join-Path $hedef $ad) -PathType Leaf)) { throw "Installed file missing: $ad" }
    }
    $program = Join-Path $hedef 'Program'
    if ((Get-UptodayTrustedProgramRoot $program) -ine $program) { throw 'Installed administrative operation path is not trusted.' }
    $v=[version]$surum
    foreach ($eskiOge in 'Program\BakimAraci.ps1','Program\Motor\BakimMotoru.psm1') {
        if (Test-Path -LiteralPath (Join-Path $hedef $eskiOge)) { throw "Legacy update marker installed: $eskiOge" }
    }
    $beklenen='{0}.{1}.{2}.0' -f $v.Major,$v.Minor,[math]::Max(0,$v.Build)
    if ((Get-Item -LiteralPath (Join-Path $hedef 'Uptoday.exe')).VersionInfo.FileVersion -ne $beklenen) { throw 'Installed EXE version mismatch.' }
    $tarama = Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Guncelleme Taramasi'
    if ($tarama.Actions.Count -ne 1 -or $tarama.Actions[0].Execute -ine (Join-Path $hedef 'Uptoday.exe') -or
        $tarama.Actions[0].Arguments -ne '-SessizGuncelleme' -or
        $tarama.Triggers.Count -ne 1 -or $tarama.Triggers[0].CimClass.CimClassName -ne 'MSFT_TaskLogonTrigger' -or
        $tarama.Triggers[0].Delay -ne 'PT1M' -or $tarama.Principal.RunLevel -ne 'Limited') {
        throw 'Sessiz tarama görevinin eylemi, oturum tetikleyicisi veya yetkisi yanlış.'
    }
    $yama = Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Windows Yamalari'
    if ($yama.Actions.Count -ne 1 -or
        $yama.Actions[0].Arguments -notlike '*\Program\SessizWindowsYamalari.ps1"' -or
        $yama.Triggers.Count -ne 1 -or $yama.Triggers[0].CimClass.CimClassName -ne 'MSFT_TaskBootTrigger' -or
        $yama.Triggers[0].Delay -ne 'PT5M' -or $yama.Principal.UserId -notin 'SYSTEM','S-1-5-18') {
        throw 'Windows yama görevinin eylemi, açılış tetikleyicisi veya hesabı yanlış.'
    }
    $store = Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Microsoft Store'
    if ($store.Actions.Count -ne 1 -or $store.Actions[0].Execute -ine (Join-Path $hedef 'Uptoday.exe') -or
        $store.Actions[0].Arguments -ne '-SessizStore' -or
        $store.Triggers.Count -ne 1 -or $store.Triggers[0].CimClass.CimClassName -ne 'MSFT_TaskLogonTrigger' -or
        $store.Triggers[0].Delay -ne 'PT2M' -or $store.Principal.RunLevel -ne 'Limited') {
        throw 'Microsoft Store görevinin eylemi, oturum tetikleyicisi veya yetkisi yanlış.'
    }
    $program = Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Program Guncellemeleri'
    if ($program.Actions.Count -ne 1 -or $program.Actions[0].Execute -ine (Join-Path $hedef 'Uptoday.exe') -or
        $program.Actions[0].Arguments -ne '-SessizProgramlar' -or
        $program.Triggers.Count -ne 1 -or $program.Triggers[0].CimClass.CimClassName -ne 'MSFT_TaskLogonTrigger' -or
        $program.Triggers[0].Delay -ne 'PT3M' -or $program.Principal.RunLevel -ne 'Limited') {
        throw 'Program güncelleme görevinin eylemi, tetikleyicisi veya yetkisi yanlış.'
    }
    $surucu = Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Surucu Guncellemeleri'
    if ($surucu.Actions.Count -ne 1 -or
        $surucu.Actions[0].Arguments -notlike '*\Program\SessizWindowsYamalari.ps1" -Suruculer' -or
        $surucu.Triggers.Count -ne 1 -or $surucu.Triggers[0].CimClass.CimClassName -ne 'MSFT_TaskBootTrigger' -or
        $surucu.Triggers[0].Delay -ne 'PT8M' -or $surucu.Principal.UserId -notin 'SYSTEM','S-1-5-18') {
        throw 'Sürücü görevinin eylemi, açılış tetikleyicisi veya hesabı yanlış.'
    }
    foreach ($gorev in $tarama,$yama,$store,$program,$surucu) {
        $tekrar = $gorev.Triggers[0].Repetition
        if ($tekrar.Interval -ne 'PT15M' -or $tekrar.Duration -or $tekrar.StopAtDurationEnd -or -not $gorev.Settings.StartWhenAvailable) {
            throw "Arka plan görevi 15 dakikada bir süresiz tetiklenmiyor: $($gorev.TaskName)"
        }
    }
    $shell=New-Object -ComObject WScript.Shell
    $exe=Join-Path $hedef 'Uptoday.exe'
    foreach ($folder in 'CommonPrograms','CommonDesktopDirectory') {
        $k=Join-Path ([Environment]::GetFolderPath($folder)) 'Uptoday.lnk'
        if (-not (Test-Path -LiteralPath $k -PathType Leaf)) { throw "Shortcut missing: $k" }
        $link=$shell.CreateShortcut($k)
        $iconPath,$iconIndex=$link.IconLocation -split ',\s*(?=[^,]*$)',2
        if ($link.TargetPath -ine $exe -or $link.WorkingDirectory -ine $hedef -or $iconPath.Trim('"') -ine $exe -or $iconIndex -ne '0') {
            throw "Shortcut target, working directory, or icon incorrect: $k"
        }
    }
}
Invoke-TestSetup
Write-Host 'Fresh installer smoke test passed.'
# Exercise the installed worker and its real process-bound response pipe without opening UAC on CI.
$pipeName = 'UptodayAdmin-' + [guid]::NewGuid().ToString('N')
$pipe = [IO.Pipes.NamedPipeServerStream]::new($pipeName,'In',1,'Byte','Asynchronous')
$reader = $null
$child = $null
try {
    $connection = $pipe.WaitForConnectionAsync()
    $worker = Join-Path $hedef 'Program\YoneticiIslemi.ps1'
    $payload = @{Veri=$true; Dil='en'} | ConvertTo-Json -Compress
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -Islem ArkaPlanBaslangic -Boru {1} -IsteyenPID {2} -Icerik {3}' -f $worker,$pipeName,$PID,$encoded
    $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -WindowStyle Hidden -PassThru
    if (-not $connection.Wait([TimeSpan]::FromSeconds(30))) { throw 'The installed administrator worker did not connect.' }
    $reader = [IO.StreamReader]::new($pipe,[Text.Encoding]::UTF8)
    $read = $reader.ReadLineAsync()
    if (-not $read.Wait([TimeSpan]::FromSeconds(35))) { throw 'The installed administrator worker did not return a result.' }
    $report = $read.Result | ConvertFrom-Json
    if ($report.Tur -ne 'Sonuc' -or $report.Veri -ne $true -or -not $child.WaitForExit(10000) -or $child.ExitCode) {
        throw "The installed administrator worker failed: $($read.Result)"
    }
    Write-Host 'The installed administrator worker completed a sanctioned operation over its response pipe.'
} finally {
    if ($reader) { $reader.Dispose() }
    $pipe.Dispose()
    if ($child) { $child.Dispose() }
}

$simdi = [DateTime]::UtcNow
Invoke-ZamanliGuncelleme -Tur Windows -Simdi $simdi -Calistir {}
$durumKaydi = Get-ArkaPlanDurumu Windows
if ((ConvertTo-GuncellemeZamani $durumKaydi.SonrakiUtc) -ne $simdi.AddHours(6)) {
    throw 'Windows görevinin çalışma aralığı kayıt defterinden yeniden okunamadı.'
}
Invoke-ZamanliGuncelleme -Tur Windows -Simdi $simdi.AddMinutes(15) -Calistir { throw 'Yeniden çağrı normal aralıktan önce çalıştı.' }
[void][IO.Directory]::CreateDirectory($veri)
$marker=Join-Path $veri 'CI-settings-preservation.txt'
[IO.File]::WriteAllText($marker,'preserve')
if ((Get-UptodayBackgroundStartup).Etkin -ne 5) { throw 'A clean install did not enable all background update tasks.' }
Set-UptodayBackgroundStartup -Etkin $false
if ((Get-UptodayBackgroundStartup).Etkin -ne 0) { throw 'The startup setting did not disable all five real tasks.' }
Set-UptodayBackgroundStartup -Etkin $true
if ((Get-UptodayBackgroundStartup).Etkin -ne 5) { throw 'The startup setting did not re-enable all five real tasks.' }
Write-Host 'Startup setting disabled and re-enabled all five scheduled tasks on the Windows runner.'
Set-UptodayBackgroundStartup -Etkin $false
Invoke-TestSetup
if ((Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Guncelleme Taramasi').State -ne 'Disabled') {
    throw 'Yeniden kurulum kullanıcının devre dışı bıraktığı görevi açtı.'
}
if ((Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Windows Yamalari').State -ne 'Disabled') {
    throw 'Yeniden kurulum devre dışı bırakılan Windows yama görevini açtı.'
}
if ((Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Microsoft Store').State -ne 'Disabled') {
    throw 'Yeniden kurulum devre dışı bırakılan Microsoft Store görevini açtı.'
}
if ((Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Program Guncellemeleri').State -ne 'Disabled') {
    throw 'Yeniden kurulum devre dışı bırakılan program güncelleme görevini açtı.'
}
if ((Get-ScheduledTask -TaskPath '\' -TaskName 'Uptoday Surucu Guncellemeleri').State -ne 'Disabled') {
    throw 'Yeniden kurulum devre dışı bırakılan sürücü görevini açtı.'
}
if ([IO.File]::ReadAllText($marker) -ne 'preserve') { throw 'Reinstall did not preserve data.' }
Write-Host 'Installer reinstall and data preservation passed.'
# No maintenance, app launch, or uninstall is performed; the runner is discarded.
