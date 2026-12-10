#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or -not $env:RUNNER_TEMP) { throw 'Use a disposable GitHub Windows runner.' }
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'Program\Motor\UptodayMotoru.psm1') -DisableNameChecking
$version = Get-BakimSurumu
$setup = Join-Path $root "cikti\Uptoday-Store-Test-$version.exe"
$target = Join-Path $env:ProgramFiles 'Uptoday'
$data = Join-Path $env:ProgramData 'Uptoday'
$local = Join-Path $env:LOCALAPPDATA 'Uptoday'
$key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday'
$userKey = 'HKCU:\Software\Uptoday\ArkaPlanGuncelleme'
$shortcuts = @(foreach ($folder in 'CommonPrograms','CommonDesktopDirectory') { Join-Path ([Environment]::GetFolderPath($folder)) 'Uptoday.lnk' })
$taskNames = 'Uptoday Guncelleme Taramasi','Uptoday Windows Yamalari','Uptoday Microsoft Store','Uptoday Program Guncellemeleri','Uptoday Surucu Guncellemeleri'
$ui = (Get-UICulture).Name
Write-Host "Windows UI culture: $ui"
foreach ($path in $target,$data,$local,$key,$userKey) {
    if (Test-Path -LiteralPath $path) { throw "Expected a clean machine: $path" }
}

function Install-TestPackage([string]$File,[string]$Label,[switch]$Turkish) {
    $log = Join-Path $env:RUNNER_TEMP "Uptoday-$Label.log"
    $options = @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/LOG="' + $log + '"'))
    $expected = if ($ui -like 'tr-*') { 'tr' } else { 'en' }
    if ($Turkish -and $expected -ne 'tr') {
        Write-Host "Windows display language is $ui; testing the installer in Turkish via /LANG=tr."
        $options += '/LANG=tr'; $expected = 'tr'
    }
    $proc = Start-Process -FilePath $File -ArgumentList $options -WindowStyle Hidden -PassThru
    if (-not $proc.WaitForExit(90000) -or $proc.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 35 | Write-Host }
        throw "Setup failed: $Label"
    }
    if (-not (Select-String -LiteralPath $log -Pattern "Uptoday setup language: $expected$" -Quiet)) { throw "Wrong setup language: $Label" }
    Write-Host "$Label selected $expected (Windows UI: $ui)."
}

function Assert-StoreInstall {
    $record = Get-ItemProperty -LiteralPath $key
    if ($record.DisplayVersion -ne $version -or $record.DagitimKanali -cne 'Store') { throw 'Store registration differs.' }
    foreach ($path in $shortcuts + (Join-Path $target 'Uptoday.exe')) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing installation file: $path" }
    }
    if (Get-Process Uptoday -ErrorAction SilentlyContinue) { throw 'Silent setup opened Uptoday.' }
    foreach ($name in $taskNames) {
        if ((Get-ScheduledTask -TaskPath '\' -TaskName $name).State -ne 'Disabled') { throw "Unexpected enabled task: $name" }
    }
    Import-Module (Join-Path $target 'Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
    Initialize-Bakim -Kok (Join-Path $target 'Program') -KorumaAtla
    if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Store feedback was enabled without consent.' }
    Remove-Module UptodayMotoru
}

Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class UptodayUninstallTest {
    public delegate bool Visitor(IntPtr hwnd, IntPtr parameter);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Visitor visitor, IntPtr parameter);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int limit);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hwnd, int id);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);
    public static IntPtr Click(int pid, int button, IntPtr previous) {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr hwnd, IntPtr unused) {
            uint owner;
            GetWindowThreadProcessId(hwnd, out owner);
            if (hwnd == previous || (pid != 0 && owner != pid)) return true;
            var title = new StringBuilder(128);
            GetWindowText(hwnd, title, title.Capacity);
            if (!title.ToString().StartsWith("Uptoday ")) return true;
            var control = GetDlgItem(hwnd, button);
            if (control != IntPtr.Zero && PostMessage(control, 0xf5, IntPtr.Zero, IntPtr.Zero)) {
                found = hwnd;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
'@

function Click-Dialog([int]$OwnerId,[int]$Button,[IntPtr]$Previous) {
    $deadline = [datetime]::UtcNow.AddSeconds(30)
    do {
        $window = [UptodayUninstallTest]::Click($OwnerId,$Button,$Previous)
        if ($window -ne [IntPtr]::Zero) { return $window }
        Start-Sleep -Milliseconds 200
    } while ([datetime]::UtcNow -lt $deadline)
    throw "Uninstall dialog unavailable (button $Button, PID $OwnerId)."
}

function Remove-TestInstall([bool]$DeleteData) {
    $command = (Get-ItemProperty -LiteralPath $key).UninstallString
    if ($command -notmatch '^"([^"]+)" (.+)$') { throw 'Unexpected Windows uninstall command.' }
    $proc = Start-Process -FilePath $Matches[1] -ArgumentList $Matches[2] -WindowStyle Hidden -PassThru
    $first = Click-Dialog $proc.Id 6 ([IntPtr]::Zero)
    $button = if ($DeleteData) { 6 } else { 7 }
    $null = Click-Dialog $proc.Id $button $first
    if (-not $proc.WaitForExit(30000) -or $proc.ExitCode -ne 0) { throw 'Registered uninstaller failed.' }
    $null = Click-Dialog 0 1 ([IntPtr]::Zero)
    foreach ($path in $shortcuts + @($target,$key)) {
        if (Test-Path -LiteralPath $path) { throw "Uninstall left: $path" }
    }
    foreach ($name in $taskNames) {
        if (Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction SilentlyContinue) { throw "Uninstall left task: $name" }
    }
    foreach ($path in $data,$local,$userKey) {
        if ((Test-Path -LiteralPath $path) -eq $DeleteData) { throw "Uninstall did not honor the data choice for $path" }
    }
    Write-Host "Registered uninstaller completed. Delete data: $DeleteData."
}

function New-TestData {
    [void][IO.Directory]::CreateDirectory($data)
    [void][IO.Directory]::CreateDirectory($local)
    [IO.File]::WriteAllText((Join-Path $data 'Ayarlar.json'),'{"ArayuzDili":"tr","GeriBildirimIzni":true,"RaporSaklamaGun":45}')
    [IO.File]::WriteAllText((Join-Path $local 'CI-History.txt'),'preserve')
    [void](New-Item -Path $userKey -Force)
}

Install-TestPackage $setup clean -Turkish
Assert-StoreInstall
New-TestData
Remove-TestInstall $true

$legacy = '5.7.24'
$asset = "Uptoday-Kurulum-$legacy.exe"
$old = Join-Path $env:RUNNER_TEMP $asset
$release = Invoke-RestMethod -Uri "https://api.github.com/repos/$env:GITHUB_REPOSITORY/releases/tags/v$legacy" -UserAgent 'Uptoday-CI'
if (($release.assets | Where-Object Name -CEQ $asset).digest -notmatch '^sha256:([0-9a-fA-F]{64})$') { throw 'Released installer digest unavailable.' }
$digest = $Matches[1]
Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/$env:GITHUB_REPOSITORY/releases/download/v$legacy/$asset" -OutFile $old
if ((Get-FileHash -LiteralPath $old).Hash -ne $digest) { throw 'Released installer digest mismatch.' }
Install-TestPackage $old released -Turkish
if ((Get-ItemProperty -LiteralPath $key).DisplayVersion -ne $legacy) { throw 'Published build was not installed.' }
New-TestData
Install-TestPackage $setup upgrade -Turkish
Assert-StoreInstall
if ((Get-Content -LiteralPath (Join-Path $data 'Ayarlar.json') -Raw | ConvertFrom-Json).RaporSaklamaGun -ne 45 -or
    [IO.File]::ReadAllText((Join-Path $local 'CI-History.txt')) -ne 'preserve') { throw 'Upgrade did not preserve settings and history.' }
Remove-TestInstall $false
