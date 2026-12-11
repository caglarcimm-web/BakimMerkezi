#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$modulYolu = Join-Path (Split-Path -Parent $PSScriptRoot) 'Program\Motor\UptodayMotoru.psm1'
$modul = Import-Module $modulYolu -Force -DisableNameChecking -PassThru
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayTarama-' + [guid]::NewGuid().ToString('N'))
$kok = $klasor
$klasor = Join-Path $kok 'GuncellemeTaramasi'
try {
    & $modul {
        param($klasor)
        $dosya = Join-Path $klasor 'SonTarama.json'
        $profil = Split-Path -Parent $klasor
        function Read-TestRaporu { [IO.File]::ReadAllText($dosya) | ConvertFrom-Json }

        $oncekiBaslangic = [DateTime]::UtcNow.AddDays(-1)
        $oncekiKaynaklar = [ordered]@{}
        foreach ($id in 'Windows','Store','Suruculer','Programlar') {
            $oncekiKaynaklar[$id] = @{
                Durum='Güncelleme bulundu'; BitisUtc=$oncekiBaslangic.AddSeconds(10).ToString('o')
                Adaylar=@(@{ Ad="Önceki $id adayı" })
            }
        }
        [void][IO.Directory]::CreateDirectory($klasor)
        Save-SessizGuncellemeRaporu @{
            Bicim=1; BaslangicUtc=$oncekiBaslangic.ToString('o'); Kaynaklar=$oncekiKaynaklar
        } $dosya

        function New-WuOturumu {
            if ((Read-TestRaporu).Kaynaklar.Windows.Durum -eq 'Taranıyor') {
                $araGecmis = Get-GuncellemeGecmisi -MakineKlasoru $profil -KullaniciKlasoru $profil
                $eskiTaramalar = @($araGecmis.Gecmis | Where-Object { $_.BasariliTarama -and $_.ZamanUtc -lt [DateTime]::UtcNow.AddHours(-1) })
                if ($eskiTaramalar.Count -ne 4 -or ($eskiTaramalar | Where-Object Kaynak -eq 'Store').Paketler[0].Ad -ne 'Önceki Store adayı') {
                    throw 'Yeni tarama yarımken önceki başarılı taramalar ve adayları görünmüyor.'
                }
            }
            $arayici = [pscustomobject]@{ CanAutomaticallyUpgradeService = $true }
            $arayici | Add-Member ScriptMethod Search {
                param($sorgu)
                if ($this.CanAutomaticallyUpgradeService) { throw 'Tarama, hizmet yükseltmesini açık bıraktı.' }
                if ($sorgu -eq "IsInstalled=0 and IsHidden=0 and Type='Driver'") {
                    return [pscustomobject]@{ ResultCode = 2; Updates = @() }
                }
                if ($sorgu -ne "IsInstalled=0 and IsHidden=0 and Type='Software'") { throw 'Hatalı WUA sorgusu.' }
                [pscustomobject]@{ ResultCode = 2; Updates = @([pscustomobject]@{
                    Identity = [pscustomobject]@{ UpdateID = 'KB-test'; RevisionNumber = 4 }
                    Title = 'Dinamik Güncelleştirme Kurulumu (KB5143579)'
                    Type = 1
                    Categories = @([pscustomobject]@{Type='UpdateClassification';CategoryID='0fa1201d-4330-4fa8-8ae9-b877473b6441'})
                    BrowseOnly = $false
                }) }
            }
            $oturum = [pscustomobject]@{ Arayici = $arayici }
            $oturum | Add-Member ScriptMethod CreateUpdateSearcher { $this.Arayici }
            $oturum
        }
        function Get-WingetYolu { 'Invoke-TestWinget' }
        function Invoke-TestWinget {
            $global:LASTEXITCODE = 0
            if ($args.Count -ne 4 -or ($args[0..2] -join ' ') -ne 'upgrade --disable-interactivity --source') {
                throw 'Tarama beklenmedik WinGet argümanları kullandı.'
            }
            if ($args[3] -eq 'msstore') {
                $ara = Read-TestRaporu
                if ($ara.Kaynaklar.Windows.Adaylar[0].Id -ne 'KB-test' -or
                    $ara.Kaynaklar.Store.Durum -ne 'Taranıyor' -or $ara.Kaynaklar.Programlar.Durum -ne 'Bekliyor') {
                    throw 'Ara rapor eksik.'
                }
                $global:LASTEXITCODE = 5
                return
            }
            if ($args[3] -ne 'winget') { throw 'Yanlış kaynak.' }
            '{0,-20}{1,-24}{2,-12}{3}' -f 'Name','Id','Version','Available'
            '-' * 68
            '{0,-20}{1,-24}{2,-12}{3}' -f 'Test Program','Uptoday.Fixture','1.0','1.1'
        }

        if (-not (Invoke-SessizGuncellemeTaramasi -RaporKlasoru $klasor -SonucDondur)) { throw 'No completion signal for manual scan.' }
        $rapor = Read-TestRaporu
        if (-not $rapor.BitisUtc -or $rapor.Kaynaklar.Windows.Durum -ne 'Güncelleme bulundu' -or
            $rapor.Kaynaklar.Suruculer.Durum -ne 'Bu kapsamda güncelleme bulunmadı' -or
            $rapor.Kaynaklar.Store.Durum -ne 'Doğrulanamadı' -or $rapor.Kaynaklar.Store.Neden -notmatch 'kod 5' -or
            $rapor.Kaynaklar.Programlar.Adaylar[0].Kaynak -ne 'winget' -or
            $rapor.Kaynaklar.Programlar.Adaylar[0].Yeni -ne '1.1') {
            throw 'Dört kaynak birbirinden bağımsız raporlanmadı.'
        }
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $profil -KullaniciKlasoru $profil
        $windows = $gecmis.Gecmis | Where-Object Kaynak -eq 'Windows' | Select-Object -First 1
        if ($windows.Durum -ne 'Otomatik kuruluma uygun paket yok' -or $windows.Paketler[0].Neden -notlike '*dinamik paket*' -or $windows.Atlanan -ne 1) { throw 'Blocked Windows patch displayed as eligible' }
        $storeOzeti = $gecmis.Kaynaklar | Where-Object Ad -eq 'Microsoft Store'
        $storeBasarili = $gecmis.Gecmis | Where-Object { $_.Kaynak -eq 'Store' -and $_.BasariliTarama }
        if ($gecmis.Okunamayan -ne 0 -or $storeOzeti.Durum -ne 'Doğrulanamadı' -or
            $storeOzeti.SonBasarili -ne $storeBasarili.Tarih -or $storeBasarili.Paketler[0].Ad -ne 'Önceki Store adayı' -or
            @($gecmis.Gecmis | Where-Object BasariliTarama).Count -ne 4 -or $gecmis.Gecmis.Count -ne 5) {
            throw 'Bir kaynak başarısız olunca son başarısı kayboldu veya taramalar geçmişte yinelendi.'
        }
        $onceki = [IO.File]::ReadAllText($dosya)
        $kilit = [IO.File]::Open((Join-Path $klasor 'Tarama.lock'), 'Open', 'ReadWrite', 'None')
        try { if (Invoke-SessizGuncellemeTaramasi -RaporKlasoru $klasor -SonucDondur) { throw 'Busy scan reported success.' } } finally { $kilit.Dispose() }
        if ([IO.File]::ReadAllText($dosya) -ne $onceki) { throw 'İkinci tarama raporu değiştirdi.' }
    } $klasor
} finally {
    foreach ($ad in 'SonTarama.json','SonBasariliTarama.json','Tarama.lock') { [IO.File]::Delete((Join-Path $klasor $ad)) }
    if ([IO.Directory]::Exists($klasor)) { [IO.Directory]::Delete($klasor) }
    if ([IO.Directory]::Exists($kok)) { [IO.Directory]::Delete($kok) }
}
$global:LASTEXITCODE = 0
Write-Host 'Sessiz tarama: kurulum yapmayan sorgular, dört ayrı sonuç, kaynak hatası ve tarama kilidi doğrulandı.'
