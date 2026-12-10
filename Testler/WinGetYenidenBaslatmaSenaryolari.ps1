#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$oncekiKultur = [Threading.Thread]::CurrentThread.CurrentCulture
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayWinGet-' + [guid]::NewGuid().ToString('N'))
try {
    [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('tr-TR')
    & (Get-Module UptodayMotoru) {
        param($klasor)
        $test = @{ Acilis=[DateTime]::UtcNow.AddDays(-1); Tara=$true; Kurulum=0; Dogrulama=0 }
        $surumler = @{ 'Microsoft.AppInstaller'='1.0'; 'Test.Yanlis'='1.0'; 'Test.Ertelendi'='1.0'; 'Test.Erisilemedi'='1.0'; 'Test.İzin'='1.0'; '9WZDNCRFIVN1'='1.0' }
        function Get-WindowsAcilisZamani { $test.Acilis }
        function Get-WingetYolu { 'fixture' }
        function Assert-ResmiWinGetKaynagi {}
        function Test-ArkaPlanAgBaglantisi { $true }
        function Get-WinGetSabitlemeNedeni {}
        function Get-SessizProgramKurucu { 'msix' }
        function Get-WingetTablosu($Kaynak, [switch]$Etkilesimsiz) {
            if (-not $test.Tara) {
                if ($test.YinelenenAday) {
                    $id = if ($Kaynak -eq 'winget') { 'Microsoft.AppInstaller' } else { '9WZDNCRFIVN1' }
                    [pscustomobject]@{ Id=$id; Ad=$id; Kurulu='1.0'; Yeni='2.0' }
                }
                return
            }
            foreach ($id in $surumler.Keys | Sort-Object) {
                if (($id -eq '9WZDNCRFIVN1') -ne ($Kaynak -eq 'msstore')) { continue }
                [pscustomobject]@{ Id=$id; Ad=$id; Kurulu='1.0'; Yeni='2.0' }
            }
        }
        function Get-KuruluPaketSurumu($Yol, $Id, $Kaynak, [switch]$Etkilesimsiz, [switch]$KullaniciKapsami) {
            if (-not $test.Tara) {
                if (-not $Etkilesimsiz -or
                    (-not $test.YinelenenAday -and $KullaniciKapsami.IsPresent -ne ($Kaynak -eq 'winget')) -or
                    ($Id -eq '9WZDNCRFIVN1') -ne ($Kaynak -eq 'msstore')) { throw 'Doğrulama, kaynağı veya kullanıcı kapsamını değiştirdi.' }
                $test.Dogrulama++
            }
            $surumler[$Id]
        }
        function Invoke-Harici($Dosya, $Arguman, [switch]$Sessiz) {
            if (-not $Sessiz) { throw 'Kurulum sessiz çalışmadı.' }
            $test.Kurulum++
            if ($Arguman[2] -eq 'Test.Ertelendi') { return [int]0x8A15010A }
            return 3010
        }

        $program = Join-Path $klasor 'ProgramGuncellemeleri'
        $store = Join-Path $klasor 'StoreGuncellemeleri'
        $deneme = @{ YenidenBaslat=$false }
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program -Deneme $deneme
        if (-not $deneme.YenidenBaslat) { throw 'Program kurulumu yeniden başlatma ihtiyacını kaydetmedi.' }
        $deneme.YenidenBaslat = $false
        Invoke-SessizWinGetGuncellemeleri -Kaynak msstore -RaporKlasoru $store -Deneme $deneme
        if (-not $deneme.YenidenBaslat) { throw 'Store kurulumu yeniden başlatma ihtiyacını kaydetmedi.' }

        $programDosyasi = Get-GuncellemeKayitDosyalari $program 'Programlar-'
        $storeDosyasi = Get-GuncellemeKayitDosyalari $store 'Store-'
        $ilk = Read-GuncellemeKaydi $programDosyasi
        if (($ilk.Paketler | Where-Object Id -ceq 'Microsoft.AppInstaller').Durum -ne 'Sürüm doğrulaması bekliyor') {
            throw 'Türkçe Windows kültüründe geçerli WinGet kimliği elendi.'
        }
        if (@($ilk.Paketler | Where-Object Durum -eq 'Sürüm doğrulaması bekliyor').Count -ne 3 -or
            ($ilk.Paketler | Where-Object Id -eq 'Test.Ertelendi').Durum -ne 'Ertelendi' -or
            ($ilk.Paketler | Where-Object Id -ceq 'Test.İzin').Durum -ne 'Atlandı' -or $test.Kurulum -ne 5) {
            throw 'Yeniden başlatma sonucu kurulum öncesi ve sonrası için doğru ayrılmadı.'
        }
        # Önceki Uptoday sürümünün yazdığı kaydın da uzlaştırıldığını kontrol et.
        $eskiStore = Read-GuncellemeKaydi $storeDosyasi
        $eskiStore.Paketler[0].Durum = 'Doğrulanamadı'
        $eskiStore.Paketler[0].SonrakiSurum = '1.0'
        $eskiStore.Paketler[0] | Add-Member -NotePropertyName DogrulamaUtc -NotePropertyValue ([DateTime]::UtcNow.ToString('o'))
        Save-SessizGuncellemeRaporu $eskiStore $storeDosyasi.FullName

        $test.Tara = $false
        $surumler['Microsoft.AppInstaller'] = '1.0'
        $surumler['Test.Yanlis'] = '3.0'
        $surumler['Test.Ertelendi'] = '2.0'
        $surumler['Test.Erisilemedi'] = $null
        $surumler['9WZDNCRFIVN1'] = '2.0'

        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        if ($test.Dogrulama -ne 0) { throw 'Aynı Windows oturumunda doğrulama denendi.' }
        $test.YinelenenAday = $true
        $deneme.YenidenBaslat = $false
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program -Deneme $deneme
        if ($test.Kurulum -ne 5 -or $test.Dogrulama -ne 0 -or -not $deneme.YenidenBaslat) {
            throw 'Aynı oturumda bekleyen paket yeniden işlendi.'
        }
        $test.Acilis = [DateTime]::UtcNow.AddMilliseconds(1)
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        Invoke-SessizWinGetGuncellemeleri -Kaynak msstore -RaporKlasoru $store
        $ilkKontrol = Read-GuncellemeKaydi $programDosyasi
        $eskiSurum = $ilkKontrol.Paketler | Where-Object Id -ceq 'Microsoft.AppInstaller'
        if ($eskiSurum.Durum -ne 'Sürüm doğrulaması bekliyor' -or $eskiSurum.SonrakiSurum -ne '1.0') {
            throw 'Yeniden başlatma sonrası eski sürüm görüldüğünde kayıt sonraki göreve bırakılmalı.'
        }
        $sonrakiKayitlar = @((Get-GuncellemeGecmisi -MakineKlasoru $klasor -KullaniciKlasoru $klasor).Gecmis.Paketler |
            Where-Object Ad -eq 'Microsoft.AppInstaller')
        if ($test.Kurulum -ne 5 -or $sonrakiKayitlar.Count -ne 1) {
            throw 'Eski sürüm görünürken yeniden kurulum veya ikinci paket kaydı oluştu.'
        }
        $surumler['Microsoft.AppInstaller'] = '2.0.0.0'
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $test.YinelenenAday = $false
        $son = Read-GuncellemeKaydi $programDosyasi
        $storeSon = Read-GuncellemeKaydi $storeDosyasi
        $paketler = @{}
        foreach ($p in $son.Paketler) { $paketler[$p.Id] = $p }
        if ($test.Kurulum -ne 5 -or $test.Dogrulama -ne 6 -or $son.BitisUtc -ne $ilk.BitisUtc -or
            $paketler['Microsoft.AppInstaller'].Durum -ne 'Güncellendi' -or $paketler['Microsoft.AppInstaller'].SonrakiSurum -ne '2.0.0.0' -or
            $paketler['Test.Yanlis'].Durum -ne 'Doğrulanamadı' -or $paketler['Test.Ertelendi'].Durum -ne 'Ertelendi' -or
            $paketler['Test.Erisilemedi'].Durum -ne 'Sürüm doğrulaması bekliyor' -or $storeSon.Paketler[0].Durum -ne 'Güncellendi') {
            throw 'Yeniden başlatma sonrası sürüm doğrulaması özgün kayıtları beklenen şekilde güncellemedi.'
        }

        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $klasor -KullaniciKlasoru $klasor
        $kurulan = @($gecmis.Gecmis | Where-Object Kurulan -gt 0)
        if (@($gecmis.Gecmis.Paketler | Where-Object Ad -eq 'Microsoft.AppInstaller').Count -ne 1 -or
            @($gecmis.Gecmis.Paketler | Where-Object Ad -eq '9WZDNCRFIVN1').Count -ne 1) {
            throw 'Doğrulanan paketin özgün kaydı dışında ikinci bir kayıt oluştu.'
        }
        if ($kurulan.Count -ne 2 -or ($kurulan.Paketler | Where-Object Kuruldu).Ad -notcontains 'Microsoft.AppInstaller') {
            throw 'Doğrulanan paketler geçmişte güncellenmiş olarak görünmüyor.'
        }

        $surumler['Test.Erisilemedi'] = '1.0'
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $sonDeneme = (Read-GuncellemeKaydi $programDosyasi).Paketler | Where-Object Id -eq 'Test.Erisilemedi'
        if ($sonDeneme.Durum -ne 'Doğrulanamadı' -or $test.Dogrulama -ne 8) {
            throw 'İki kontrolde de eski sürüm görüldüğünde doğrulama sonuçlanmalı.'
        }
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        if ($test.Dogrulama -ne 8) { throw 'Sonuçlanmış doğrulama tekrar çalıştırıldı.' }
    } $klasor
} finally {
    [Threading.Thread]::CurrentThread.CurrentCulture = $oncekiKultur
    foreach ($alt in 'ProgramGuncellemeleri','StoreGuncellemeleri') {
        $dizin = Join-Path $klasor $alt
        if (-not [IO.Directory]::Exists($dizin)) { continue }
        foreach ($dosya in [IO.Directory]::GetFiles($dizin)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($dizin)
    }
    if ([IO.Directory]::Exists($klasor)) { [IO.Directory]::Delete($klasor) }
}
$global:LASTEXITCODE = 0
Write-Host 'WinGet yeniden başlatma doğrulaması ve güncelleme geçmişi doğrulandı.'
