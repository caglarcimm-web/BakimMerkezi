#Requires -Version 5.1
param([switch]$StoreGuncelle)
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -DisableNameChecking
$profil = [Environment]::GetFolderPath('LocalApplicationData')
if (-not $profil) { throw 'Yerel kullanıcı profili bulunamadı.' }
if ($StoreGuncelle) {
    Invoke-SessizStoreGuncellemeleri -RaporKlasoru (Join-Path $profil 'Uptoday\StoreGuncellemeleri')
} else {
    Invoke-SessizGuncellemeTaramasi -RaporKlasoru (Join-Path $profil 'Uptoday\GuncellemeTaramasi')
}
