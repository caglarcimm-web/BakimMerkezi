#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$program = Join-Path (Split-Path -Parent $PSScriptRoot) 'Program'
$motor = Import-Module (Join-Path $program 'Motor\UptodayMotoru.psm1') -Force -DisableNameChecking -PassThru
$root = Join-Path ([IO.Path]::GetTempPath()) ('UptodayYetki-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
$makine = Join-Path $root 'Uptoday'
$eski = Join-Path $root 'BakimMerkezi'
$ayar = Join-Path $eski 'Ayarlar.json'
$oncekiProgramData = $env:ProgramData
try {
    $env:ProgramData = $root
    Initialize-Bakim -Kok $program -SaltOkunur
    if ([IO.Directory]::Exists($makine) -or (Get-VeriKlasoru) -ne $makine) {
        throw 'Opening without elevation created or changed the machine data directory.'
    }
    [void][IO.Directory]::CreateDirectory($eski)
    [IO.File]::WriteAllText($ayar, '{"ArayuzDili":"en","RaporuOtomatikAc":false}')
    Initialize-Bakim -Kok $program -SaltOkunur
    if ((Get-BakimAyarlari).RaporuOtomatikAc -or (Get-UptodayLanguage) -ne 'en' -or
        [IO.Directory]::Exists($makine) -or (Get-VeriKlasoru) -ne $eski -or
        [IO.Directory]::Exists((Join-Path $eski 'Raporlar'))) {
        throw 'Standard startup failed to read legacy settings without moving or writing data.'
    }

    $rejected = $false
    try { Invoke-UptodayElevatedOperation -Islem 'UnknownOperation' -Kok $program | Out-Null }
    catch { $rejected = $_.Exception.Message -eq 'Unknown Uptoday administrative operation.' }
    if (-not $rejected) { throw 'An unknown request reached the elevation path.' }
    $rejected = $false
    try { Get-UptodayTrustedProgramRoot $root | Out-Null } catch { $rejected = $true }
    if (-not $rejected) { throw 'The elevation path accepted a portable folder.' }

    $script:SaltOkunur = $true
    $Kok = $program
    $script:Istekler = @()
    $script:Mesajlar = @()
    $script:IzinIptal = $false
    function Show-Kutu($Metin) { $script:Mesajlar += $Metin }
    function Invoke-UptodayElevatedOperation {
        param($Islem,$Veri,$Kok)
        $script:Istekler += $Islem
        if ($script:IzinIptal) { throw [OperationCanceledException]::new() }
        return $true
    }
    . (Join-Path $program 'Arayuz\Ayarlar.ps1')
    if (-not (Invoke-MakineAyari 'ArkaPlanBaslangic' $true { throw 'Machine work ran with the UI token.' })) {
        throw 'The existing startup setting was not routed to the elevated operation.'
    }
    $script:IzinIptal = $true
    if (Invoke-MakineAyari 'AyarlariKaydet' $null { throw 'Machine settings were written after cancellation.' }) {
        throw 'Canceling UAC reported a settings change.'
    }
    $script:SaltOkunur = $false
    $yerel = @{ Sayac = 0 }
    if (-not (Invoke-MakineAyari 'ArkaPlanBaslangic' $false { $yerel.Sayac++ }) -or $yerel.Sayac -ne 1 -or
        ($script:Istekler -join ',') -ne 'ArkaPlanBaslangic,AyarlariKaydet' -or $script:Mesajlar.Count -ne 1) {
        throw 'Privilege routing or cancellation reporting is incorrect.'
    }
} finally {
    $env:ProgramData = $oncekiProgramData
    [IO.File]::Delete($ayar)
    if ([IO.Directory]::Exists($eski)) { [IO.Directory]::Delete($eski,$false) }
    [IO.Directory]::Delete($root,$false)
}
Write-Host 'Standard startup read existing settings without writes; explicit machine settings used on-demand elevation and handled cancellation.'
