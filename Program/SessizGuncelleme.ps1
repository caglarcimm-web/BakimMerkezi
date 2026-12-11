#Requires -Version 5.1
param([switch]$StoreGuncelle, [switch]$ProgramlariGuncelle, [switch]$YalnizTara)
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell\Modules') + ';' +
                    [IO.Path]::Combine([Environment]::GetFolderPath('System'), 'WindowsPowerShell\v1.0\Modules')
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Motor\UptodayMotoru.psm1') -DisableNameChecking
$profil = [Environment]::GetFolderPath('LocalApplicationData')
if (-not $profil) { throw 'Yerel kullanıcı profili bulunamadı.' }
$kullaniciVerisi = Join-Path $profil 'Uptoday'
$kilit = Join-Path $kullaniciVerisi 'UygulamaGuncelleme.lock'
if ($YalnizTara) {
    if (-not (Invoke-SessizGuncellemeTaramasi -RaporKlasoru (Join-Path $kullaniciVerisi 'GuncellemeTaramasi') -SonucDondur)) { exit 2 }
    exit 0
}
if ($StoreGuncelle) {
    Invoke-ZamanliGuncelleme -Tur Store -Calistir {
        param($deneme)
        Invoke-SessizStoreGuncellemeleri -RaporKlasoru (Join-Path $kullaniciVerisi 'StoreGuncellemeleri') -DigerRaporKlasoru (Join-Path $kullaniciVerisi 'ProgramGuncellemeleri') -KilitDosyasi $kilit -Deneme $deneme
    }
} elseif ($ProgramlariGuncelle) {
    Invoke-ZamanliGuncelleme -Tur Programlar -Calistir {
        param($deneme)
        $veri = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday'
        $haric = @(Read-Liste 'HaricTutulanlar.txt' -Klasor $veri)
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru (Join-Path $kullaniciVerisi 'ProgramGuncellemeleri') -DigerRaporKlasoru (Join-Path $kullaniciVerisi 'StoreGuncellemeleri') -KilitDosyasi $kilit -HaricTutulanlar $haric -Deneme $deneme
    }
} else {
    Send-BekleyenYenidenBaslatmaBildirimi -KullaniciKlasoru $kullaniciVerisi
    Invoke-ZamanliGuncelleme -Tur Tarama -Calistir {
        param($deneme)
        Invoke-SessizGuncellemeTaramasi -RaporKlasoru (Join-Path $kullaniciVerisi 'GuncellemeTaramasi') -Deneme $deneme
    }
}
