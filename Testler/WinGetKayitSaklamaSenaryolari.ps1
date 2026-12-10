#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayWinGetSaklama-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($kok)
        $test = @{ Acilis=[DateTime]::UtcNow.AddDays(-30); Surum=$null }
        function Get-WindowsAcilisZamani { $test.Acilis }
        function Get-WingetYolu { 'fixture' }
        function Assert-ResmiWinGetKaynagi {}
        function Get-WingetTablosu {}
        function Get-KuruluPaketSurumu { $test.Surum }

        function Write-SaklamaKaydi($Zaman, [object[]]$Paketler = @()) {
            $ad = 'Programlar-' + $Zaman.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json'
            $yol = Join-Path $program $ad
            Save-SessizGuncellemeRaporu @{
                Bicim=1; BaslangicUtc=$Zaman.AddMinutes(-1).ToString('o'); BitisUtc=$Zaman.ToString('o')
                Durum='Atlanan veya tamamlanamayan paketler var'; Paketler=$Paketler
            } $yol
            return $yol
        }

        $program = Join-Path $kok 'ProgramGuncellemeleri'
        [void][IO.Directory]::CreateDirectory($program)
        $eski = [DateTime]::UtcNow.AddDays(-10)
        $normal = Write-SaklamaKaydi $eski.AddMinutes(-1)
        $bekleyen = Write-SaklamaKaydi $eski @(@{
            Durum='Sürüm doğrulaması bekliyor'; Ad='Bekleyen paket'; Id='Test.Bekleyen'
            OncekiSurum='1.0'; HedefSurum='2.0'; SonrakiSurum=$null; Neden=$null; WinGetKodu='0x00000BC2'
        })
        foreach ($i in 1..30) { [void](Write-SaklamaKaydi $eski.AddHours($i)) }

        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $kok -KullaniciKlasoru $kok
        if ([IO.File]::Exists($normal) -or -not [IO.File]::Exists($bekleyen) -or
            [IO.Path]::GetFileName($bekleyen) -notin $gecmis.Gecmis.Anahtar -or $gecmis.Gecmis.Count -ne 31) {
            throw '30 rapor sınırı yalnızca sonuçlanmış kayıtları kapsamalı ve eski bekleyen kayıt geçmişte görünmeli.'
        }

        $test.Acilis = [DateTime]::UtcNow
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        if (-not [IO.File]::Exists($bekleyen)) { throw 'Yeniden başlatma sonrası sürümü okunamayan paket kayboldu.' }

        $test.Surum = '2.0.0.0'
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $kok -KullaniciKlasoru $kok
        $kurulan = $gecmis.Gecmis | Where-Object Kurulan -gt 0 | Select-Object -First 1
        if (-not [IO.File]::Exists($bekleyen) -or $kurulan.Anahtar -ne [IO.Path]::GetFileName($bekleyen) -or
            $kurulan.Paketler[0].Durum -ne 'Güncellendi' -or $gecmis.Gecmis.Count -lt 30) {
            throw 'Eski bekleyen kayıt doğrulanıp özgün geçmiş kaydında görünür kalmalı.'
        }

        $toplu = @(foreach ($i in 1..33) {
            Write-SaklamaKaydi $eski.AddMinutes(-$i) @(@{
                Durum='Sürüm doğrulaması bekliyor'; Ad='Toplu doğrulama'; Id='Test.Toplu'
                OncekiSurum='1.0'; HedefSurum='2.0'; SonrakiSurum=$null; Neden=$null; WinGetKodu='0x00000BC2'
            })
        })
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $kok -KullaniciKlasoru $kok
        $topluOlaylar = @($gecmis.Gecmis | Where-Object { $_.Kurulan -eq 1 -and $_.Paketler[0].Ad -eq 'Toplu doğrulama' })
        if ($topluOlaylar.Count -ne 33 -or @($toplu | Where-Object { [IO.File]::Exists($_) }).Count -ne 33) {
            throw 'Toplu doğrulanan kayıtların bir kısmı görünümden veya diskten erken silindi.'
        }
        foreach ($dosya in $toplu + $bekleyen) {
            $kayit = Read-GuncellemeKaydi (Get-Item -LiteralPath $dosya)
            $kayit.Paketler[0].DogrulamaUtc = $eski.ToString('o')
            Save-SessizGuncellemeRaporu $kayit $dosya
        }
        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program
        $gecmis = Get-GuncellemeGecmisi -MakineKlasoru $kok -KullaniciKlasoru $kok
        if ($gecmis.Gecmis.Count -ne 30 -or @(Get-ChildItem -LiteralPath $program -Filter '*.json').Count -ne 30) {
            throw 'Koruma süresi dolunca tamamlanmış geçmişin 30 rapor sınırı geri gelmeli.'
        }
    } $kok
} finally {
    $dizin = Join-Path $kok 'ProgramGuncellemeleri'
    if ([IO.Directory]::Exists($dizin)) {
        foreach ($dosya in [IO.Directory]::GetFiles($dizin)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($dizin)
    }
    if ([IO.Directory]::Exists($kok)) { [IO.Directory]::Delete($kok) }
}
Write-Host 'WinGet: açık kayıtların saklanması, eski kaydın doğrulanması ve 30 tamamlanmış rapor sınırı doğrulandı.'
