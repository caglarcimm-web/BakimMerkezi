#Requires -Version 5.1
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -DisableNameChecking
$profil = [Environment]::GetFolderPath('LocalApplicationData')
if (-not $profil) { throw 'Yerel kullanıcı profili bulunamadı.' }
Invoke-SessizGuncellemeTaramasi -RaporKlasoru (Join-Path $profil 'Uptoday\GuncellemeTaramasi')
