#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayBildirim-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($kok)
        $test = @{
            Acilis=[DateTime]::UtcNow.AddHours(-2); Bildirimler=[Collections.Generic.List[string]]::new()
            Gonder=$false; Degerler=@{}
        }
        function Get-WindowsAcilisZamani { $test.Acilis }
        function Show-WindowsBildirimi($Baslik,$Metin,[switch]$Sonuc) {
            $test.Bildirimler.Add($Metin)
            return $test.Gonder
        }
        function Open-YenidenBaslatmaBildirimDurumu {
            $durum = [pscustomobject]@{ Degerler=$test.Degerler }
            $durum | Add-Member ScriptMethod GetValue { param($ad) $this.Degerler[$ad] }
            $durum | Add-Member ScriptMethod SetValue { param($ad,$deger) $this.Degerler[$ad]=$deger }
            $durum | Add-Member ScriptMethod Dispose {}
            return $durum
        }
        function Write-BildirimRaporu($Klasor,$Onek,$Zaman,$Alanlar) {
            $dizin = Join-Path $kok $Klasor
            [void][IO.Directory]::CreateDirectory($dizin)
            $ad = $Onek + '-' + $Zaman.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json'
            $rapor = @{ Bicim=1; BaslangicUtc=$Zaman.ToString('o'); BitisUtc=$Zaman.ToString('o'); Durum='Tamamlandı'; Paketler=@() }
            foreach ($key in $Alanlar.Keys) { $rapor[$key]=$Alanlar[$key] }
            $dosya = Join-Path $dizin $ad
            Save-SessizGuncellemeRaporu $rapor $dosya
            [IO.File]::SetLastWriteTimeUtc($dosya,$Zaman)
            return $ad
        }
        function Send-TestBildirim { Send-BekleyenYenidenBaslatmaBildirimi -MakineKlasoru $kok -KullaniciKlasoru $kok }

        [void][IO.Directory]::CreateDirectory($kok)
        $ayarlar = Join-Path $kok 'Ayarlar.json'
        [IO.File]::WriteAllText($ayarlar, '{"ArayuzDili":"tr"}')
        $simdi = [DateTime]::UtcNow
        [void](Write-BildirimRaporu 'WindowsGuncellemeleri' Windows $simdi.AddDays(-1) @{ YenidenBaslatGerekli=$true })
        [void](Write-BildirimRaporu 'StoreGuncellemeleri' Store $simdi @{ Paketler=@(@{ WinGetKodu='0x00000652' }) })
        Send-TestBildirim
        if ($test.Bildirimler.Count) { throw 'Önceki oturum veya sıradan kurulum hatası bildirim oluşturdu.' }

        [void](Write-BildirimRaporu 'WindowsGuncellemeleri' Windows $simdi @{ YenidenBaslatGerekli=$true })
        [void](Write-BildirimRaporu 'StoreGuncellemeleri' Store $simdi @{ Paketler=@(@{ WinGetKodu='0x00000BC2' }) })
        Send-TestBildirim
        $test.Gonder=$true
        Send-TestBildirim
        Send-TestBildirim
        if ($test.Bildirimler.Count -ne 2 -or $test.Bildirimler[1] -notmatch 'Windows Update' -or
            $test.Bildirimler[1] -notmatch 'Microsoft Store' -or $test.Bildirimler[1] -notmatch '^Yeniden başlatma gerekiyor') {
            throw 'Windows ve Store bildirimi Türkçe gruplanmadı, tekrar denenmedi veya tekrarlandı.'
        }

        $surucu = Write-BildirimRaporu 'SurucuGuncellemeleri' Suruculer $simdi @{ SurucuYenidenBaslat=$true }
        $test.Degerler['SurucuBildirimi']=$surucu
        [void](Write-BildirimRaporu 'ProgramGuncellemeleri' Programlar $simdi @{ Paketler=@(@{ WinGetKodu='0x8A15010A' }) })
        [void](Write-BildirimRaporu 'WindowsGuncellemeleri' Windows $simdi.AddSeconds(1) @{ YenidenBaslatGerekli=$true })
        Send-TestBildirim
        if ($test.Bildirimler.Count -ne 3 -or $test.Bildirimler[2] -notmatch 'WinGet' -or
            $test.Bildirimler[2] -match 'Windows Update|Sürücüler') { throw 'Yeni WinGet bildirimi veya önceki sürücü bildiriminin korunması başarısız.' }

        $test.Acilis=$simdi.AddMinutes(1)
        Send-TestBildirim
        if ($test.Bildirimler.Count -ne 3) { throw 'Yeniden başlatma eski bildirimleri temizlemedi.' }
        [IO.File]::WriteAllText($ayarlar, '{"ArayuzDili":"en"}')
        [void](Write-BildirimRaporu 'SurucuGuncellemeleri' Suruculer $simdi.AddMinutes(2) @{ SurucuYenidenBaslat=$true })
        Send-TestBildirim
        if ($test.Bildirimler.Count -ne 4 -or $test.Bildirimler[3] -notmatch '^Restart required \(Drivers\)') {
            throw 'Yeni oturumdaki sürücü bildirimi İngilizce gösterilmedi.'
        }
    } $kok
} finally {
    foreach ($alt in 'WindowsGuncellemeleri','StoreGuncellemeleri','ProgramGuncellemeleri','SurucuGuncellemeleri') {
        $dizin = Join-Path $kok $alt
        if (-not [IO.Directory]::Exists($dizin)) { continue }
        foreach ($f in [IO.Directory]::GetFiles($dizin)) { [IO.File]::Delete($f) }
        [IO.Directory]::Delete($dizin)
    }
    if ([IO.Directory]::Exists($kok)) {
        [IO.File]::Delete((Join-Path $kok 'Ayarlar.json'))
        [IO.Directory]::Delete($kok)
    }
}
Write-Host 'Yeniden başlatma bildirimi: dört kaynak, birleştirme, yeniden deneme ve yeni oturum doğrulandı.'
