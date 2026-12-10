#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$program = Join-Path (Split-Path -Parent $PSScriptRoot) 'Program'
$motor = Import-Module (Join-Path $program 'Motor\UptodayMotoru.psm1') -Force -DisableNameChecking -PassThru
# Exercise the worker's production parameter binder without launching an elevated operation.
$worker = Join-Path $program 'YoneticiIslemi.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($worker, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'The administrator worker could not be parsed.' }
$bindWorker = [scriptblock]::Create($ast.ParamBlock.Extent.Text + [Environment]::NewLine + "'Bound'")
$json = [ordered]@{ Veri=@{Surum='5.7.21'}; Dil='tr' } | ConvertTo-Json -Depth 8 -Compress
$payload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
if (-not $payload.Contains('I')) { throw 'The update test payload must contain an ASCII I.' }
$thread = [Threading.Thread]::CurrentThread
$originalCulture = $thread.CurrentCulture
try {
    foreach ($locale in 'tr-TR','en-US') {
        $thread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($locale)
        $argsForWorker = @{
            Islem='UptodayGuncelle'; Boru='UptodayAdmin-0123456789abcdef0123456789abcdef'
            IsteyenPID=$PID; Icerik=$payload
        }
        if ((& $bindWorker @argsForWorker) -cne 'Bound') { throw "The update payload was rejected in $locale." }
        $argsForWorker.Icerik = $payload.Replace('I', [string][char]0x130)
        $rejected = $false
        try { & $bindWorker @argsForWorker | Out-Null }
        catch [System.Management.Automation.ParameterBindingException] { $rejected = $true }
        if (-not $rejected) { throw "A non-ASCII update payload was accepted in $locale." }
    }
} finally { $thread.CurrentCulture = $originalCulture }
Write-Host 'The real administrator worker parameters accepted the ASCII update payload in Turkish and English and rejected non-ASCII input.'
& $motor {
    $fixture = @{ Directory=$null; Arguments=$null }
    function Test-Yonetici { $true }
    function Open-TekKopyaKilidi($Name) { [Threading.Mutex]::new() }
    function Initialize-Bakim { param($Kok,$ArayuzDili,$Cikis) }
    function Get-YeniSurum([switch]$Zorla) { @{ Surum='5.7.21' } }
    function Get-GuncellemePaketi($Yeni) { 'C:\Staged update\Program\Kurulum.ps1' }
    function Start-Process {
        param($FilePath,$WindowStyle,$WorkingDirectory,$ArgumentList)
        $fixture.Directory=$WorkingDirectory
        $fixture.Arguments=$ArgumentList
    }
    $sonuc = Invoke-UptodayAdminAction -Islem UptodayGuncelle -Veri @{Surum='5.7.21'} -Kok 'C:\Program Files\Uptoday\Program' -ArayuzDili tr -IsteyenPID $PID
    if (-not $sonuc.Baslatildi -or $fixture.Directory -ine [Environment]::SystemDirectory -or
        $fixture.Arguments -notlike '* -Sessiz -BekleId *') {
        throw 'The silent installer did not start from a system directory outside the replaced program and staging folders.'
    }
}
Write-Host 'The in-app updater launches the silent installer outside the program files being replaced.'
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
