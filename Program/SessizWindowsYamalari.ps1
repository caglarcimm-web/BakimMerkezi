#Requires -Version 5.1
param([switch]$Suruculer)
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')
$ErrorActionPreference = 'Stop'
if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne 'S-1-5-18') {
    throw 'Bu görev yalnızca Windows sistem hesabıyla çalışır.'
}
Set-Location -LiteralPath $PSScriptRoot
Import-Module (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -DisableNameChecking
$tur = if ($Suruculer) { 'Suruculer' } else { 'Windows' }
Invoke-ZamanliGuncelleme -Tur $tur -Calistir {
    param($deneme)
    Initialize-Bakim -Kok $PSScriptRoot -Veri (Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday')
    if ($Suruculer) {
        Invoke-SessizSurucuGuncellemeleri -RaporKlasoru (Join-Path (Get-VeriKlasoru) 'SurucuGuncellemeleri') -Deneme $deneme
    } else {
        Invoke-SessizWindowsYamalari -RaporKlasoru (Join-Path (Get-VeriKlasoru) 'WindowsGuncellemeleri') -Deneme $deneme
    }
}
