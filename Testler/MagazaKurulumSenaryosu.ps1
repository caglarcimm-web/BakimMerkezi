#Requires -Version 5.1
param([Parameter(Mandatory)][ValidateSet('Clean','Upgrade')][string]$Scenario)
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

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class SetupQaWindow {
    public delegate bool EnumProc(IntPtr h,IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc proc,IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h,EnumProc proc,IntPtr p);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int n);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr h,uint m,IntPtr w,StringBuilder l,uint f,uint t,out IntPtr r);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr h,int id);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
    public static IntPtr[] Windows() { var a=new List<IntPtr>(); EnumWindows((h,p)=>{if(IsWindowVisible(h))a.Add(h);return true;},IntPtr.Zero);return a.ToArray(); }
    public static IntPtr[] Children(IntPtr h) { var a=new List<IntPtr>(); EnumChildWindows(h,(c,p)=>{if(IsWindowVisible(c))a.Add(c);return true;},IntPtr.Zero);return a.ToArray(); }
    public static string Class(IntPtr h) { var s=new StringBuilder(256); GetClassName(h,s,s.Capacity); return s.ToString(); }
    public static string Title(IntPtr h) { var s=new StringBuilder(512); GetWindowText(h,s,s.Capacity); return s.ToString(); }
    public static string Text(IntPtr h) { var s=new StringBuilder(2048); IntPtr r; SendMessageTimeout(h,13,(IntPtr)s.Capacity,s,2,500,out r);return s.ToString(); }
    public static bool Click(IntPtr h) { return h!=IntPtr.Zero && IsWindowEnabled(h) && PostMessage(h,245,IntPtr.Zero,IntPtr.Zero); }
}
'@
function Wait-UninstallDialog([string]$Pattern) {
    $deadline = [datetime]::UtcNow.AddSeconds(40)
    do {
        foreach ($window in [SetupQaWindow]::Windows()) {
            if ([SetupQaWindow]::Class($window) -ne '#32770' -or [SetupQaWindow]::Title($window) -notmatch '^Uptoday ') { continue }
            $message = ([SetupQaWindow]::Children($window) | ForEach-Object { [SetupQaWindow]::Text($_) }) -join ' '
            if ($message -match $Pattern) { return @{ Handle = $window; Text = $message } }
        }
        Start-Sleep -Milliseconds 250
    } while ([datetime]::UtcNow -lt $deadline)
    foreach ($window in [SetupQaWindow]::Windows()) {
        $title = [SetupQaWindow]::Title($window)
        if ($title -notmatch 'Uptoday') { continue }
        $message = ([SetupQaWindow]::Children($window) | ForEach-Object { [SetupQaWindow]::Text($_) }) -join ' '
        Write-Host "Uptoday dialog: $title | $message"
    }
    throw "Uninstall dialog unavailable: $Pattern"
}

function Remove-TestInstall([bool]$DeleteData) {
    $command = (Get-ItemProperty -LiteralPath $key).UninstallString
    if ($command -notmatch '^"([^"]+)" (.+)$') { throw 'Unexpected Windows uninstall command.' }
    $proc = Start-Process -FilePath $Matches[1] -ArgumentList $Matches[2] -WindowStyle Hidden -PassThru
    $confirmation = Wait-UninstallDialog 'kaldır[ıi]ls[ıi]n'
    if (-not [SetupQaWindow]::Click([SetupQaWindow]::GetDlgItem($confirmation.Handle,6))) { throw 'Uninstall confirmation click failed.' }
    $question = Wait-UninstallDialog 'güncelleme geçmişi de silinsin'
    $button = if ($DeleteData) { 6 } else { 7 }
    if (-not [SetupQaWindow]::Click([SetupQaWindow]::GetDlgItem($question.Handle,$button))) { throw 'Uninstall data choice click failed.' }
    $result = Wait-UninstallDialog 'kald[ıi]r[ıi]ld[ıi]'
    [void][SetupQaWindow]::PostMessage($result.Handle,273,[IntPtr]1,[SetupQaWindow]::GetDlgItem($result.Handle,1))
    if (-not $proc.WaitForExit(10000) -or $proc.ExitCode -ne 0 -or $result.Text -match 'silinemedi') { throw "Registered uninstaller failed: $($result.Text)" }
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

if ($Scenario -eq 'Clean') {
    Install-TestPackage $setup clean -Turkish
    Assert-StoreInstall
    New-TestData
    Remove-TestInstall $true
    return
}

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
