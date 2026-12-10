#Requires -Version 5.1
param(
    [Parameter(Mandatory)][string]$Islem,
    [Parameter(Mandatory)][ValidatePattern('^UptodayAdmin-[a-f0-9]{32}$')][string]$Boru,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$IsteyenPID,
    [Parameter(Mandatory)][ValidateLength(4,24576)][ValidatePattern('\A[A-Za-z0-9+/]+={0,2}\z', Options = [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)][string]$Icerik
)
$ErrorActionPreference = 'Stop'
$env:SystemRoot = [Environment]::GetFolderPath('Windows')
$env:windir = $env:SystemRoot
$env:SystemDrive = [IO.Path]::GetPathRoot($env:SystemRoot).TrimEnd('\')
$env:ProgramFiles = [Environment]::GetFolderPath('ProgramFiles')
$env:ProgramW6432 = $env:ProgramFiles
${env:ProgramFiles(x86)} = [Environment]::GetFolderPath('ProgramFilesX86')
$env:CommonProgramFiles = [Environment]::GetFolderPath('CommonProgramFiles')
${env:CommonProgramFiles(x86)} = [Environment]::GetFolderPath('CommonProgramFilesX86')
$env:ProgramData = [Environment]::GetFolderPath('CommonApplicationData')
$env:USERPROFILE = [Environment]::GetFolderPath('UserProfile')
$env:LOCALAPPDATA = [Environment]::GetFolderPath('LocalApplicationData')
$env:APPDATA = [Environment]::GetFolderPath('ApplicationData')
$sistem = [Environment]::SystemDirectory
$env:ComSpec = Join-Path $sistem 'cmd.exe'
$env:PATHEXT = '.COM;.EXE;.BAT;.CMD'
$env:PATH = @($sistem, $env:SystemRoot, (Join-Path $sistem 'Wbem'), $PSHOME) -join ';'
$env:PSModulePath = Join-Path $PSHOME 'Modules'
$beklenen = Join-Path $env:ProgramFiles 'Uptoday\Program'
if ($PSScriptRoot -ine $beklenen) { exit 1 }
$kayit = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' -Name InstallLocation
if (-not $kayit -or $kayit.TrimEnd('\') -ine (Split-Path -Parent $beklenen)) { exit 1 }
$guvenilir = 'S-1-5-18','S-1-5-32-544','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'
foreach ($korunan in $env:ProgramFiles, $PSCommandPath, $beklenen, (Split-Path -Parent $beklenen), (Join-Path $beklenen 'Motor'), (Join-Path $beklenen 'Motor\UptodayMotoru.psm1')) {
    $acl = Get-Acl -LiteralPath $korunan
    if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin $guvenilir) { exit 1 }
    foreach ($kural in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
        if ($kural.AccessControlType -eq 'Allow' -and
            -not ($kural.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -and
            $kural.IdentityReference.Value -notin $guvenilir -and ([int]$kural.FileSystemRights -band 0x500D0156)) { exit 1 }
    }
}
for ($yol = (Get-Item -LiteralPath (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -Force); $yol;
     $yol = $(if ($yol -is [IO.FileInfo]) { $yol.Directory } else { $yol.Parent })) {
    if ($yol.Attributes -band [IO.FileAttributes]::ReparsePoint) { exit 1 }
}
# The compiler and child tools must not stage elevated code in a user-writable temp directory.
$env:TEMP = Split-Path -Parent $beklenen
$env:TMP = $env:TEMP
Set-Location -LiteralPath $beklenen
Import-Module (Join-Path $beklenen 'Motor\UptodayMotoru.psm1') -DisableNameChecking -ErrorAction Stop
if (-not (Test-Yonetici)) { exit 1 }
[void](Get-UptodayTrustedProgramRoot $beklenen)
Initialize-UptodayAdminPipe
$istemci = [IO.Pipes.NamedPipeClientStream]::new('.', $Boru, [IO.Pipes.PipeDirection]::Out,
    [IO.Pipes.PipeOptions]::Asynchronous, [Security.Principal.TokenImpersonationLevel]::Identification)
$yazici = $null
try {
    $istemci.Connect(10000)
    if ([Uptoday.AdminPipe]::Peer($istemci.SafePipeHandle,$false) -ne $IsteyenPID) { exit 1 }
    $sid = [Uptoday.AdminPipe]::UserSid([uint32]$IsteyenPID)
    $yazici = [IO.StreamWriter]::new($istemci,[Text.UTF8Encoding]::new($false),4096,$true)
    $yazici.AutoFlush = $true
    try {
        $istek = ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Icerik))) -ErrorAction Stop
        if ($istek.Dil -isnot [string] -or $istek.Dil -cnotin 'tr','en') { throw 'Invalid Uptoday language.' }
        $sonuc = Invoke-UptodayAdminAction -Islem $Islem -Veri $istek.Veri -Kok $beklenen -ArayuzDili $istek.Dil -IsteyenPID $IsteyenPID -IsteyenSid $sid -Cikis {
            param($mesaj)
            try { $yazici.WriteLine((@{Tur='Log'; Veri=$mesaj} | ConvertTo-Json -Depth 6 -Compress)) } catch [IO.IOException] {}
        }
        $yazici.WriteLine((@{Tur='Sonuc'; Veri=$sonuc} | ConvertTo-Json -Depth 8 -Compress))
    } catch {
        try { $yazici.WriteLine((@{Tur='Hata'; Veri=$_.Exception.Message} | ConvertTo-Json -Compress)) } catch {}
        exit 1
    }
} finally {
    if ($yazici) { $yazici.Dispose() }
    $istemci.Dispose()
}
