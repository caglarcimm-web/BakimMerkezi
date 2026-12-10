#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$gecici = Join-Path ([IO.Path]::GetTempPath()) ('UptodayGecmis-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($gecici)
        $makine = Join-Path $gecici 'Makine'
        $kullanici = Join-Path $gecici 'Kullanici'
        $simdi = [datetime]::UtcNow
        $test = @{ Acilis=$simdi.AddHours(-1); Windows=$false }
        function Get-CimInstance { [pscustomobject]@{ LastBootUpTime=$test.Acilis } }
        function Test-YenidenBaslatmaBekliyor { $test.Windows }
        function Test-WindowsYamaYenidenBaslatma { $false }
        function Write-TestKaydi($Kok, $Klasor, $Onek, $Kayit) {
            $yol = Join-Path $Kok $Klasor
            [void][IO.Directory]::CreateDirectory($yol)
            $dosya = if ($Onek) { $Onek + $simdi.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json' }
                else { 'SonTarama.json' }
            Save-SessizGuncellemeRaporu $Kayit (Join-Path $yol $dosya)
            Join-Path $yol $dosya
        }
        $bos = Get-GuncellemeGecmisi -MakineKlasoru $makine -KullaniciKlasoru $kullanici
        if ($bos.Kaynaklar.Count -ne 4 -or $bos.Gecmis.Count -or $bos.Kaynaklar[0].Durum -ne 'Henüz kayıt yok') {
            throw 'Boş güncelleme geçmişi yanlış gösterildi.'
        }

        $bitis = $simdi.AddMinutes(-10).ToString('o')
        $baslangic = $simdi.AddMinutes(-11).ToString('o')
        $windowsDosya = Write-TestKaydi $makine 'WindowsGuncellemeleri' 'Windows-' @{
            Bicim=1; BaslangicUtc=$baslangic; BitisUtc=$bitis; Durum='Yeniden başlatma bekliyor'; YenidenBaslatGerekli=$true
            Paketler=@([pscustomobject]@{ Ad='Windows KB Test'; KB=@('12345'); Durum='Yeniden başlatma bekliyor'; KurulumKodu=2 })
        }
        [void](Write-TestKaydi $kullanici 'StoreGuncellemeleri' 'Store-' @{
            Bicim=1; BaslangicUtc=$baslangic; BitisUtc=$bitis; Durum='Atlanan veya tamamlanamayan paketler var'
            Paketler=@([pscustomobject]@{ Ad='Store Test'; Durum='Atlandı'; Neden='Paket sabitlendi' })
        })
        [void](Write-TestKaydi $kullanici 'ProgramGuncellemeleri' 'Programlar-' @{
            Bicim=1; BaslangicUtc=$simdi.AddMinutes(-2).ToString('o'); BitisUtc=$null; Durum='İşleniyor'; HaricTutulanSayisi=1
            Paketler=@([pscustomobject]@{ Ad='Program Test'; Durum='Doğrulanamadı'; OncekiSurum='1.0'; HedefSurum='2.0'; Neden='Kurulu sürüm henüz doğrulanmadı' })
        })
        [void](Write-TestKaydi $kullanici 'GuncellemeTaramasi' '' @{
            Bicim=1; BaslangicUtc=$simdi.AddMinutes(-5).ToString('o')
            Kaynaklar=@{
                Windows=@{ Durum='Bu kapsamda güncelleme bulunmadı'; BitisUtc=$simdi.AddMinutes(-4).ToString('o'); Adaylar=@() }
                Store=@{ Durum='Doğrulanamadı'; Neden='Ağ yok'; BitisUtc=$simdi.AddMinutes(-4).ToString('o'); Adaylar=@() }
                Suruculer=@{ Durum='Taranıyor'; Adaylar=@() }
                Programlar=@{ Durum='Bekliyor'; Adaylar=@() }
            }
        })
        $oncekiVeri = $script:Veri
        try {
            $script:Veri = $makine
            $surucuPaketi = [pscustomobject]@{ Ad='Sürücü Test'; Durum='Kuruldu'; Neden='Etkin sürüm doğrulandı'; Yeni='2.1' }
            Save-UptodayGuncellemeKaydi -Kaynak Suruculer -Baslangic $simdi.AddMinutes(-1) -Paketler @($surucuPaketi)
            $programPaketi = [pscustomobject]@{ Ad='Elle kurulan'; Durum='Güncellendi'; SonrakiSurum='2.0' }
            Save-UptodayGuncellemeKaydi -Kaynak Programlar -Baslangic $simdi.AddMinutes(-1) -Kullanici -Paketler @($programPaketi)
        } finally { $script:Veri = $oncekiVeri }
        $sonuc = Get-GuncellemeGecmisi -MakineKlasoru $makine -KullaniciKlasoru $kullanici
        $win = $sonuc.Gecmis | Where-Object Anahtar -eq ([IO.Path]::GetFileName($windowsDosya))
        $store = $sonuc.Gecmis | Where-Object { $_.Kaynak -eq 'Store' -and $_.Islem -ne 'Otomatik tarama' }
        $program = $sonuc.Gecmis | Where-Object { $_.Kaynak -eq 'Programlar' -and $_.Islem -eq 'Arka plan kurulumu' }
        if ($sonuc.Okunamayan -or $sonuc.Gecmis.Count -ne 8 -or $sonuc.YenidenBaslat -ne 'Gerekli' -or
            $win.Kurulan -ne 1 -or $win.Paketler[0].Surum -ne 'KB12345' -or $store.Atlanan -ne 1 -or $store.Paketler[0].Neden -ne 'Paket sabitlendi' -or
            $program.Durum -ne 'Tamamlanma kaydı yok' -or $program.Kurulan -ne 0 -or $program.Paketler[0].Surum -ne '1.0 → Hedef 2.0' -or
            $sonuc.Kaynaklar[0].Durum -ne 'Bu kapsamda güncelleme bulunmadı' -or $sonuc.Kaynaklar[0].Kurulum -notmatch '^1 paket' -or
            $sonuc.Kaynaklar[1].Durum -ne 'Doğrulanamadı' -or $sonuc.Kaynaklar[2].Kurulum -notmatch '^1 paket') {
            throw "Dört kaynak, sonuç veya yeniden başlatma yanlış birleştirildi ($($sonuc.Gecmis.Count) kayıt, $($sonuc.Okunamayan) okunamadı)."
        }
        $test.Acilis = $simdi.AddMinutes(-6)
        $gizli = Get-GuncellemeGecmisi -MakineKlasoru $makine -KullaniciKlasoru $kullanici -KullaniciKayitlariniGizle
        if ($gizli.YenidenBaslat -ne 'Bekleyen yeniden başlatma yok' -or
            ($gizli.Gecmis | Where-Object Kaynak -in 'Programlar','Store') -or -not $gizli.FarkliHesap) {
            throw 'Eski yeniden başlatma bildirimi veya farklı hesap kayıtları yanlış gösterildi.'
        }
        [IO.File]::WriteAllText($windowsDosya,'bozuk-json')
        $test.Windows = $true
        $bozuk = Get-GuncellemeGecmisi -MakineKlasoru $makine -KullaniciKlasoru $kullanici
        if ($bozuk.Okunamayan -ne 1 -or $bozuk.YenidenBaslat -ne 'Gerekli' -or $bozuk.Gecmis.Count -ne 7) {
            throw 'Bozuk kayıt diğer kaynakları veya canlı yeniden başlatma durumunu gizledi.'
        }
        $yerelKayitDizini = $kullanici
        function Get-UptodayUserHistoryFolder { param([switch]$Olustur) $yerelKayitDizini }
        function Test-Yonetici { $false }
        $yerelPaket = [pscustomobject]@{ Ad='Normal kullanıcı işlemi'; Durum='Güncellendi'; Kaynak='winget'; SonrakiSurum='3.0' }
        Save-UptodayUygulamaSonuclari -Baslangic $simdi.AddMinutes(-1) -Sonuclar @($yerelPaket)
        $karisik = Get-GuncellemeGecmisi -MakineKlasoru $makine -KullaniciKlasoru $kullanici
        $elle = @($karisik.Gecmis | Where-Object { $_.Kaynak -eq 'Programlar' -and $_.Islem -eq 'Elle güncelleme' })
        if ($elle.Count -ne 2 -or -not ($elle.Paketler | Where-Object { $_.Ad -eq $yerelPaket.Ad -and $_.Surum -eq '3.0' })) {
            throw "Yerel geçmiş kaydı bulunamadı ($($elle.Count) elle güncelleme, $($karisik.Okunamayan) okunamadı): $($elle.Paketler | ConvertTo-Json -Compress)"
        }
    } $gecici
} finally {
    $kok = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $yol = [IO.Path]::GetFullPath($gecici)
    if ($yol.StartsWith($kok,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $yol -Leaf) -match '^UptodayGecmis-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $yol)) {
        Remove-Item -LiteralPath $yol -Recurse -Force
    }
}
Write-Host 'Güncelleme geçmişi: dört kaynak, sonuç, bozuk kayıt ve yeniden başlatma doğrulandı.'
