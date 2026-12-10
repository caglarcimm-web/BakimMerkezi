#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayWinGetOrtak-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($kok)
        $program = Join-Path $kok 'ProgramGuncellemeleri'
        $store = Join-Path $kok 'StoreGuncellemeleri'
        $programId = 'Microsoft.WindowsTerminal'
        $storeId = '9N0DX20HK701'
        $test = @{ Destek=$true; Kurulumlar=[Collections.Generic.List[string]]::new() }
        foreach ($klasor in $program,$store) { [void][IO.Directory]::CreateDirectory($klasor) }
        function Get-WingetYolu { 'Invoke-TestOrtakWinGet' }
        function Assert-ResmiWinGetKaynagi {}
        function Invoke-TestOrtakWinGet {
            if (-not $test.Destek -or $args -notcontains '--details') { $global:LASTEXITCODE = 1; return }
            if ($args -notcontains '--exact' -or $args -notcontains '--disable-interactivity' -or $args -contains '--accept-source-agreements') {
                throw 'Yerel kimlik yalnızca tam eşleşme ve sessiz seçeneklerle okunmalı.'
            }
            $kaynak = $args[5]
            if (($args -contains '--scope') -ne ($kaynak -eq 'winget')) { throw 'Yerel kimlik yanlış kullanıcı kapsamında okundu.' }
            $id = $args[2]
            $global:LASTEXITCODE = 0
            "Windows Terminal [$id]"
            'Version: 1.0'
            if ($id -in $programId,$storeId) { 'Package Family Name: microsoft.windowsterminal_8wekyb3d8bbwe' }
            else { 'Local Identifier: ARP\User\X64\Other Terminal' }
        }
        function Get-WingetTablosu($Kaynak) {
            $id = if ($Kaynak -eq 'msstore') { $storeId } else { $programId }
            $diger = if ($Kaynak -eq 'msstore') { '9N0DX20HK702' } else { 'Diger.Terminal' }
            foreach ($kimlik in $id,$diger) {
                [pscustomobject]@{ Id=$kimlik; Ad='Windows Terminal'; Kurulu='1.0'; Yeni='2.0' }
            }
        }
        function Invoke-TekSessizWinGetGuncellemesi($Yol,$Kaynak,$Paket) {
            $test.Kurulumlar.Add($Paket.Id)
            $Paket.Durum = 'Güncellendi'
        }
        $tarih = [DateTime]::UtcNow.AddMinutes(-1)
        function Write-OrtakBekleyen($Klasor,$Onek,$Id) {
            $ad = $Onek + '-' + $tarih.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json'
            $dosya = Join-Path $Klasor $ad
            Save-SessizGuncellemeRaporu @{
                Bicim=1; BaslangicUtc=$tarih.ToString('o'); BitisUtc=$tarih.ToString('o'); Durum='Atlanan veya tamamlanamayan paketler var'
                Paketler=@(@{ Ad='Windows Terminal'; Id=$Id; Durum='Sürüm doğrulaması bekliyor'; OncekiSurum='1.0'; HedefSurum='2.0'; WinGetKodu='0x00000BC2' })
            } $dosya
            $dosya
        }

        $onceki = Write-OrtakBekleyen $program Programlar $programId
        Invoke-SessizStoreGuncellemeleri -RaporKlasoru $store -DigerRaporKlasoru $program
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $kok -KullaniciKlasoru $kok
        if (($test.Kurulumlar -join ',') -ne '9N0DX20HK702' -or
            @($gecmis.Gecmis.Paketler | Where-Object Durum -eq 'Sürüm doğrulaması bekliyor').Count -ne 1 -or
            $storeId -in ((Read-GuncellemeKaydi (Get-GuncellemeKayitDosyalari $store 'Store-' | Select-Object -First 1)).Paketler.Id)) {
            throw 'Ortak Windows paket kimliği engellenmeli ve aynı adlı farklı paket kurulabilmeli.'
        }
        [IO.File]::Delete($onceki)
        [void](Write-OrtakBekleyen $store Store $storeId)
        $test.Kurulumlar.Clear()
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program -DigerRaporKlasoru $store
        if (($test.Kurulumlar -join ',') -ne 'Diger.Terminal') { throw 'Store kaydı beklerken WinGet aynı uygulamayı tekrar işledi.' }

        $test.Destek = $false
        $test.Kurulumlar.Clear()
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program -DigerRaporKlasoru $store
        if ($test.Kurulumlar.Count) { throw 'Kurulu kimlik okunamadığında doğrulama bekleyen uygulama yeniden kurulabilir.' }
    } $kok
} finally {
    foreach ($alt in 'ProgramGuncellemeleri','StoreGuncellemeleri') {
        $klasor = Join-Path $kok $alt
        if (-not [IO.Directory]::Exists($klasor)) { continue }
        foreach ($dosya in [IO.Directory]::GetFiles($klasor)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($klasor)
    }
    if ([IO.Directory]::Exists($kok)) { [IO.Directory]::Delete($kok) }
}
$global:LASTEXITCODE=0
Write-Host 'WinGet ve Store: ortak kurulu kimlik, farklı paketler ve kimlik okunamadığında erteleme doğrulandı.'
