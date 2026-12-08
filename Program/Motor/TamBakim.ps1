# =====================================================================================
#  Tam bakım akışı
# =====================================================================================
function Invoke-BakimAdimlari {
    # GeriDonusumBosalt yalnızca arayüzden, kullanıcı işaretlerse verilir; otomatik bakım kutuyu hiç boşaltmaz.
    param([string[]]$Adimlar = (Get-VarsayilanAdimlar), [int]$RaporSaklamaGun = 60, [switch]$GeriDonusumBosalt)

    $script:Ozet.Clear(); $script:BekleyenUygulamalar.Clear(); $script:YenidenBaslatGerekli = $false
    $script:BakimKurulanWindows = $null
    $script:BakimAcilanMB = $null
    $script:BakimAtlananlar = @()
    $script:BakimIstegeBagliSurucu = 0
    $adlar = @{ GeriYukleme = 'Geri yükleme noktası'; WindowsUpdate = 'Windows Update'; Surucu = 'Sürücüler';
                Uygulama = 'Uygulamalar'; Saglik = 'Sağlık kontrolü'; Temizlik = 'Temizlik' }
    $sira = @(Get-VarsayilanAdimlar | Where-Object { $Adimlar -contains $_ })
    if (-not $sira.Count) { throw 'Geçerli bir bakım adımı seçilmedi.' }
    $script:BaslangicProgramlari.Clear()
    $kayitlar = @{}
    $baslangic = Get-Date

    for ($i = 0; $i -lt $sira.Count; $i++) {
        $once = $script:Ozet.Count
        Yaz 'ILERLEME' "Adım $($i + 1)/$($sira.Count): $($adlar[$sira[$i]])" ([math]::Round($i / $sira.Count * 100))
        $engel = $null
        $script:AdimDurumu = $null   # adım kendi durumunu bildirebilir (ör. Windows Update taraması yarım kaldı)
        if ($sira[$i] -in 'WindowsUpdate','Uygulama','GeriYukleme') { $engel = Get-BakimAdimiEngeli $sira[$i] (Get-BakimDurumu) }
        try {
            if ($engel) { Uyari "$($adlar[$sira[$i]]) ertelendi: $engel" } else {
            switch ($sira[$i]) {
                'GeriYukleme'   { Invoke-GeriYuklemeNoktasi }
                'WindowsUpdate' { Invoke-WindowsUpdate }
                'Surucu'        { Invoke-SurucuKontrolu }
                'Uygulama'      { Invoke-UygulamaBakimi }
                'Saglik'        { Invoke-SaglikKontrolu }
                'Temizlik'      { Invoke-Temizlik -RaporSaklamaGun $RaporSaklamaGun -GeriDonusumBosalt:$GeriDonusumBosalt }
            }
            }
        } catch {
            [void](Send-HataRaporu -Bolum $sira[$i] -Hata $_)
            Hata "$($adlar[$sira[$i]]) adımında beklenmeyen hata: $($_.Exception.Message)"
        }
        $adimSonuc = @($script:Ozet.ToArray() | Select-Object -Skip $once)
        $durum = if ($engel) { 'Ertelendi' }
                 elseif ($adimSonuc | Where-Object Tur -eq 'HATA') { 'Hata bildirildi' }
                 elseif ($script:AdimDurumu) { $script:AdimDurumu }
                 elseif ($adimSonuc | Where-Object Tur -eq 'UYARI') { 'Uyarıyla tamamlandı' }
                 else { 'Tamamlandı' }
        $nedenler = @($adimSonuc | Where-Object { $_.Tur -in 'UYARI','HATA' } | ForEach-Object { $_.Metin })
        $kayitlar[$sira[$i]] = [pscustomobject]@{
            Ad = $adlar[$sira[$i]]
            Durum = $durum
            Neden = if ($engel) { $engel } else { $nedenler -join ' ' }
        }
        Yaz 'ADIMSONUC' "$($adlar[$sira[$i]]): $durum"
        Yaz 'ILERLEME' "$($i + 1)/$($sira.Count) adım değerlendirildi" ([math]::Round(($i + 1) / $sira.Count * 100))
    }
    Yaz 'ILERLEME' 'Rapor hazırlanıyor...' -1

    $sure = (Get-Date) - $baslangic
    $sonuc = [pscustomobject]@{
        # PS 5.1 hatası: @($List[object]) her yerde "Bağımsız değişken türleri eşleşmiyor" fırlatır; her zaman .ToArray() kullan
        Ozet          = $script:Ozet.ToArray()
        Adimlar       = $sira
        AdimSonuclari = @(foreach ($adim in Get-VarsayilanAdimlar) {
            if ($kayitlar.ContainsKey($adim)) { $kayitlar[$adim] }
            else { [pscustomobject]@{ Ad=$adlar[$adim]; Durum='Atlandı'; Neden='Bu bakım için seçilmedi.' } }
        })
        Bekleyen      = $script:BekleyenUygulamalar.ToArray()
        KurulanWindows = $script:BakimKurulanWindows
        IstegeBagliSurucu = $script:BakimIstegeBagliSurucu
        AcilanMB       = $script:BakimAcilanMB
        Atlananlar     = $script:BakimAtlananlar
        Hata          = @($script:Ozet | Where-Object { $_.Tur -eq 'HATA' }).Count
        Uyari         = @($script:Ozet | Where-Object { $_.Tur -eq 'UYARI' }).Count
        YenidenBaslat = $script:YenidenBaslatGerekli
        Sure          = ('{0} dk {1} sn' -f [int][math]::Floor($sure.TotalMinutes), $sure.Seconds)
        RaporYolu     = $null
    }
    try { $sonuc.RaporYolu = Write-BakimRaporu -Sonuc $sonuc } catch { [void](Send-HataRaporu -Bolum Rapor -Hata $_); Uyari "Rapor yazılamadı: $($_.Exception.Message)" }
    $sonuc.Uyari = @($script:Ozet.ToArray() | Where-Object Tur -eq 'UYARI').Count
    $sonuc.Ozet = $script:Ozet.ToArray()
    try { Save-SonBakimDurumu $sonuc } catch { Uyari "Son bakım durumu kaydedilemedi: $($_.Exception.Message)" }
    $sonuc.Uyari = @($script:Ozet.ToArray() | Where-Object Tur -eq 'UYARI').Count
    $sonuc.Ozet = $script:Ozet.ToArray()
    [void](Send-BakimOzeti $sonuc)
    Yaz 'ILERLEME' 'Bakım tamamlandı' 100
    return $sonuc
}
