#Requires -Version 5.1
param([switch]$StoreGuncelle, [switch]$ProgramlariGuncelle)
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -DisableNameChecking
$profil = [Environment]::GetFolderPath('LocalApplicationData')
if (-not $profil) { throw 'Yerel kullanıcı profili bulunamadı.' }
$kullaniciVerisi = Join-Path $profil 'Uptoday'
$kilit = Join-Path $kullaniciVerisi 'UygulamaGuncelleme.lock'
if ($StoreGuncelle) {
    Invoke-SessizStoreGuncellemeleri -RaporKlasoru (Join-Path $kullaniciVerisi 'StoreGuncellemeleri') -KilitDosyasi $kilit
} elseif ($ProgramlariGuncelle) {
    $veri = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday'
    $haric = @(Read-Liste 'HaricTutulanlar.txt' -Klasor $veri)
    Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru (Join-Path $kullaniciVerisi 'ProgramGuncellemeleri') -KilitDosyasi $kilit -HaricTutulanlar $haric
} else {
    Invoke-SessizGuncellemeTaramasi -RaporKlasoru (Join-Path $profil 'Uptoday\GuncellemeTaramasi')
}
