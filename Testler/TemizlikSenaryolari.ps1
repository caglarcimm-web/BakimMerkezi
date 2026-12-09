#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\Program\Motor\UptodayMotoru.psm1') -DisableNameChecking
& (Get-Module UptodayMotoru) {
    function Get-TemizlikKategorileri {
        @{ Kod='Denied'; Ad='Denied'; Kokler=@('C:\Denied','C:\Missing'); Gun=0 }
    }
    function Get-Item {
        [CmdletBinding()]param($LiteralPath,[switch]$Force)
        if ($LiteralPath -eq 'C:\Denied') {
            Write-Error 'Denied' -Category PermissionDenied
        } else {
            Write-Error 'Missing' -Category ObjectNotFound
        }
    }
    $r = Find-TemizlikKategorileri
    if (-not $r.Kismi -or @($r.Kategoriler).Count -or $r.Atlananlar[0].Oge -ne 'C:\Denied') { throw 'Incomplete zero-byte scan was reported as complete.' }
    $r = Invoke-TemizlikTaramasi @{Kokler=@('C:\Missing');Gun=0}
    if ($r.Kismi) { throw 'A missing optional location was reported as an incomplete scan.' }
}
& (Get-Module UptodayMotoru) {
    function Invoke-TemizlikTaramasi {
        [pscustomobject]@{ Bayt=5GB; Sayi=2; Kismi=$true; Atlanan=0; Atlananlar=@() }
    }
    function Clear-RecycleBin { $script:kutuCagrildi = $true }
    $script:kutuCagrildi = $false
    $r = Invoke-TemizlikKategorisi @{ Kod='GeriDonusum'; Tur='GeriDonusum' } -Sil
    if ($script:kutuCagrildi -or $r.Bayt -or -not $r.Kismi) { throw 'Incomplete bulk cleanup was not blocked.' }
}
& (Get-Module UptodayMotoru) {
    $vc = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
    $previous = "$vc\Previous Installations"
    $setup = "$vc\Temporary Setup Files"
    $other = "$vc\Another Handler"
    $registry = @{
        $previous = @{ StateFlags0071 = 1 }
        $setup = @{}
        $other = @{ StateFlags0071 = 2; StateFlags0001 = 2 }
    }
    $calls = [Collections.Generic.List[string]]::new()
    $scans = [Collections.Generic.List[bool]]::new()
    function Invoke-TemizlikTaramasi {
        $scans.Add($true)
        $empty = $scans.Count -gt 1 -and -not $fail
        [pscustomobject]@{ Bayt=if($empty){0}else{5GB}; Sayi=[int](-not $empty); Kismi=$false; Atlanan=0; Atlananlar=@() }
    }
    function Test-Path { param($LiteralPath) return $registry.ContainsKey($LiteralPath) -or $LiteralPath -like '*\cleanmgr.exe' }
    function Get-ChildItem {
        [CmdletBinding()]param($LiteralPath)
        if ($LiteralPath -ne $vc) { throw 'Unexpected registry location.' }
        foreach ($path in $registry.Keys) { [pscustomobject]@{ PSPath=$path; Property=@($registry[$path].Keys) } }
    }
    function Set-ItemProperty { throw 'A profile was overwritten.' }
    function New-ItemProperty {
        [CmdletBinding()]param($LiteralPath,$Name,$Value,$PropertyType)
        if ($fail -eq 'Create' -and $LiteralPath -eq $setup) { throw 'Registry write failed.' }
        $registry[$LiteralPath].Add($Name,$Value)
    }
    function Remove-ItemProperty {
        [CmdletBinding()]param($LiteralPath,$Name)
        if (-not $registry[$LiteralPath].ContainsKey($Name)) { throw 'Removed a flag this run did not create.' }
        $registry[$LiteralPath].Remove($Name)
    }
    function Start-Process {
        [CmdletBinding()]param($FilePath,$ArgumentList,[switch]$Wait,[switch]$PassThru,$WindowStyle)
        $calls.Add($ArgumentList)
        if ($ArgumentList -notmatch '^/sagerun:(\d+)$') { throw 'Unexpected cleanmgr arguments.' }
        $name = 'StateFlags{0:D4}' -f [int]$Matches[1]
        if ($name -in 'StateFlags0071','StateFlags0001' -or $registry[$other].ContainsKey($name) -or
            $registry[$previous][$name] -ne 2 -or $registry[$setup][$name] -ne 2) { throw 'Disk Cleanup profile collided or was incomplete.' }
        if ($fail -eq 'Launch') { throw 'Could not start Disk Cleanup.' }
        [pscustomobject]@{ ExitCode=0 }
    }
    foreach ($fail in '', 'Create', 'Launch') {
        $calls.Clear()
        $scans.Clear()
        $r = Invoke-TemizlikKategorisi @{ Kod='EskiWindows'; Ad='Windows.old'; Tur='EskiWindows' } -Sil
        if (-not $fail -and $r.Bayt -ne 5GB) { throw 'Large cleanup size lost.' }
        if ([bool]$r.Durum -ne [bool]$fail -or $calls.Count -ne [int]($fail -ne 'Create')) { throw "Unexpected result for '$fail': $($r.Durum)" }
        if ($registry[$previous].Count -ne 1 -or $registry[$previous].StateFlags0071 -ne 1 -or
            $registry[$setup].Count -or $registry[$other].Count -ne 2 -or $registry[$other].StateFlags0071 -ne 2 -or
            $registry[$other].StateFlags0001 -ne 2) { throw 'Existing flags were modified or temporary flags were left behind.' }
    }
}
Write-Host 'Cleanup profile and partial scan regression tests passed.'
