#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\Program\Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
$gecici = Join-Path ([IO.Path]::GetTempPath()) ('UptodayStoreTest-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($gecici)
$ayarlar = Join-Path $gecici 'Ayarlar.json'
try {
    & (Get-Module UptodayMotoru) {
        param($klasor,$ayarDosyasi)
        $eskiVeri = $script:Veri
        try {
            $script:Veri = $klasor
            $etkin = [pscustomobject]@{State='Ready'}
            $devreDisi = [pscustomobject]@{State='Disabled'}
            if (-not (Test-ArkaPlanGoreviDevreDisi $null $true $true)) { throw 'Clean Store setup enables background work.' }
            if (-not (Test-ArkaPlanGoreviDevreDisi $etkin $true $true)) { throw 'GitHub-to-Store upgrade keeps a legacy task enabled.' }
            if (Test-ArkaPlanGoreviDevreDisi $etkin $true $false) { throw 'Store upgrade disables a previously enabled task.' }
            if (-not (Test-ArkaPlanGoreviDevreDisi $devreDisi $true $false)) { throw 'Store upgrade enables a previously disabled task.' }
            if (-not (Test-ArkaPlanGoreviDevreDisi $null $true $false)) { throw 'Store upgrade enables a newly registered task.' }
            if (Test-ArkaPlanGoreviDevreDisi $null $false $false) { throw 'GitHub default changed.' }

            function Test-UptodayMagazaKurulumu { $true }
            if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Store feedback enabled on clean install.' }
            [IO.File]::WriteAllText($ayarDosyasi,'{"GeriBildirimIzni":true}')
            if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Legacy feedback settings treated as Store consent.' }
            [IO.File]::WriteAllText($ayarDosyasi,'{"GeriBildirimIzni":true,"MagazaGeriBildirimOnayi":true}')
            if (-not (Get-BakimAyarlari).GeriBildirimIzni) { throw 'Saved Store consent ignored.' }
            [IO.File]::WriteAllText($ayarDosyasi,'{"GeriBildirimIzni":false,"MagazaGeriBildirimOnayi":true}')
            if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Store feedback withdrawal ignored.' }

            function Invoke-RestMethod {
                [CmdletBinding()]
                param($Uri,$UserAgent,$TimeoutSec)
                [pscustomobject]@{tag_name='v99.0.0';assets=$varliklar}
            }
            $varliklar = @([pscustomobject]@{name='Uptoday-99.0.0.zip'})
            if (Get-YeniSurum -Zorla) { throw 'The GitHub ZIP was advertised as a Store update.' }
            $ad = 'Uptoday-Store-99.0.0.exe'
            $varliklar = @([pscustomobject]@{name=$ad;browser_download_url="https://github.com/caglarcimm-web/Uptoday/releases/download/v99.0.0/$ad"})
            $yeni = Get-YeniSurum -Zorla
            if (-not $yeni.Magaza -or $yeni.Surum -ne '99.0.0' -or $yeni.Adres -ne 'https://github.com/caglarcimm-web/Uptoday/releases/tag/v99.0.0') {
                throw 'The Store installer was not advertised correctly.'
            }
            $zipEngellendi = $false
            try { Get-GuncellemePaketi $yeni | Out-Null } catch { $zipEngellendi = $_.Exception.Message -match 'Microsoft Store' }
            if (-not $zipEngellendi) { throw 'The embedded ZIP updater was not blocked on the Store channel.' }
        } finally {
            $script:Veri = $eskiVeri
        }
    } $gecici $ayarlar
} finally {
    [IO.File]::Delete($ayarlar)
    [IO.File]::Delete((Join-Path $gecici 'MagazaGuncellemeDenetimi.json'))
    [IO.Directory]::Delete($gecici)
}
Write-Host 'Store update channel and feedback consent passed.'
