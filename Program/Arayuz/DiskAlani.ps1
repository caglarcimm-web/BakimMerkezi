# ------------------------------------------------------------ Disk alanı ----------
$script:DiskSonuc = $null
$script:DiskGecerli = $null

# Elle silinmemesi gereken bilinen klasörler için kısa açıklama
$script:DiskKlasorNotlari = @{
    'Windows' = 'Windows sistem dosyaları; elle silmeyin. Temizlik sekmesini kullanın.'
    'WinSxS' = 'Windows bileşen deposu; sabit bağlantılar nedeniyle olduğundan büyük görünür.'
    'Program Files' = 'Kurulu programlar; Windows Ayarları > Uygulamalar''dan kaldırın.'
    'Program Files (x86)' = 'Kurulu programlar; Windows Ayarları > Uygulamalar''dan kaldırın.'
    'ProgramData' = 'Programların ortak verisi; elle silmeyin.'
    'AppData' = 'Uygulama verisi ve önbellekler; Temizlik ve kalıntı araçlarını kullanın.'
    '$Recycle.Bin' = 'Geri Dönüşüm Kutusu; Temizlik sekmesinden boşaltın.'
    'System Volume Information' = 'Geri yükleme noktaları; Windows yönetir.'
}

function Update-DiskSurucuListesi {
    $onceki = "$($UI.DiskSurucuSecim.SelectedItem.Kok)"
    $liste = @(Get-DiskSuruculeri)
    $UI.DiskSurucuSecim.ItemsSource = $liste
    $eski = @($liste | Where-Object { $_.Kok -eq $onceki })
    if ($eski.Count) { $UI.DiskSurucuSecim.SelectedItem = $eski[0] } elseif ($liste.Count) { $UI.DiskSurucuSecim.SelectedIndex = 0 }
}

function Start-DiskCozumleme {
    if ($script:Is) { return }
    $s = $UI.DiskSurucuSecim.SelectedItem
    if (-not $s) { Show-Kutu 'Önce bir sürücü seçin.' 'Warning'; return }
    $UI.DiskCozumOzet.Text = "$($s.Kok) çözümleniyor... Büyük bir sürücü bir iki dakika sürebilir."
    [void](Start-Is -Baslik 'Disk alanı çözümleniyor' -Parametre $s.Kok -Kod {
        $Sync.Sonuc = Invoke-DiskCozumlemesi -Yol $P
    } -Bitince { Set-DiskSonucu $Sync.Sonuc })
}

function Set-DiskSonucu($Sonuc) {
    if (-not $Sonuc) { return }
    $script:DiskSonuc = $Sonuc
    Update-DiskSurucuListesi
    $surucu = @($UI.DiskSurucuSecim.ItemsSource | Where-Object { $_.Kok -eq $Sonuc.Kok.Yol }) | Select-Object -First 1
    $metin = "$('{0:N0}' -f $Sonuc.Klasor) klasör ve $('{0:N0}' -f $Sonuc.Dosya) dosya çözümlendi. Mantıksal boyut: $(Format-Boyut $Sonuc.Kok.Bayt) ($('{0:N0}' -f $Sonuc.Sure.TotalSeconds) sn)."
    if ($surucu) {
        $kullanilan = $surucu.Toplam - $surucu.Bos
        $metin += " Sürücüde $(Format-Boyut $kullanilan) dolu, $(Format-Boyut $surucu.Bos) boş."
        $UI.DiskDoluluk.Value = 100.0 * $kullanilan / [math]::Max([long]1, [long]$surucu.Toplam)
        $UI.DiskDoluluk.Visibility = 'Visible'
    }
    if ($Sonuc.Durduruldu) { $metin += ' Çözümleme durduruldu; boyutlar eksik.' }
    if ($Sonuc.Erisilemeyen) { $metin += " $('{0:N0}' -f $Sonuc.Erisilemeyen) klasöre erişilemedi. Toplam eksik olabilir." }
    $UI.DiskCozumOzet.Text = $metin
    Set-DiskDosyaTablosu
    Show-DiskKlasoru $Sonuc.Kok
}

function Set-DiskDosyaTablosu {
    $dosyalar = @($script:DiskSonuc.Dosyalar)
    $UI.DiskDosyaGrid.ItemsSource = $dosyalar
    $UI.DiskSekmeDosya.Header = "Büyük ve gereksiz dosyalar ($($dosyalar.Count))"
}

function Show-DiskKlasoru($Dugum) {
    if (-not $Dugum) { return }
    $script:DiskGecerli = $Dugum
    $toplam = [math]::Max([long]1, [long]$Dugum.Bayt)   # 1 ile int sürümü seçilir; 2 GB üstünde taşar
    $satir = {
        param([string]$Ad, [string]$Yol, [long]$Bayt, $Sayi, [datetime]$Tarih, [string]$Not, $Alt)
        [pscustomobject]@{
            Ad = $Ad; Yol = $Yol; Bayt = $Bayt; Boyut = Format-Boyut $Bayt; Oran = 100.0 * $Bayt / $toplam
            Yuzde = '{0:N0}' -f (100.0 * $Bayt / $toplam); Sayi = $Sayi; SonDegisiklik = $Tarih
            Tarih = if ($Tarih -gt [datetime]::MinValue) { $Tarih.ToString('dd.MM.yyyy') } else { '' }; Not = $Not; Dugum = $Alt
        }
    }
    $satirlar = @(foreach ($a in $Dugum.Altlar) {
        $not = if ($a.Baglanti) { 'Bağlantı veya çevrimdışı klasör. İçerik sayılmadı.' }
               elseif ($a.Kismi -or $a.Erisilemedi) { 'Kısmi sonuç. Yalnızca okunabilen içerik sayıldı.' }
               else { $script:DiskKlasorNotlari[$a.Ad] }
        & $satir $a.Ad $a.Yol $a.Bayt ('{0:N0}' -f $a.DosyaSayisi) $a.SonDegisiklik $not $a
    })
    if ($Dugum.DogrudanSayi) {
        $satirlar += & $satir '(Bu klasördeki dosyalar)' $Dugum.Yol $Dugum.DogrudanBayt ('{0:N0}' -f $Dugum.DogrudanSayi) ([datetime]::MinValue) 'Büyükleri "Büyük ve gereksiz dosyalar" sekmesinde.' $null
    }
    $UI.DiskKlasorGrid.ItemsSource = @($satirlar | Sort-Object Bayt -Descending)
    $UI.DiskYol.Text = "$($Dugum.Yol) · $(Format-Boyut $Dugum.Bayt)"
    $UI.DiskSekmeKlasor.IsSelected = $true
    Update-DiskSecim
}

function Enter-DiskKlasoru {
    $s = $UI.DiskKlasorGrid.SelectedItem
    if ($s -and $s.Dugum -and -not $s.Dugum.Baglanti -and ($s.Dugum.Altlar.Count -or $s.Dugum.DogrudanSayi)) { Show-DiskKlasoru $s.Dugum }
}

function Update-DiskSecim {
    $dosyaSekmesi = [bool]$UI.DiskSekmeDosya.IsSelected
    $secili = if ($dosyaSekmesi) { @($UI.DiskDosyaGrid.SelectedItems) } else { @($UI.DiskKlasorGrid.SelectedItems) }
    $uygun = @($secili | Where-Object { $_.KutuyaUygun })
    $UI.BtnDiskKonumAc.IsEnabled = $secili.Count -eq 1
    $UI.BtnDiskTasi.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $dosyaSekmesi -and $uygun.Count)
    $UI.BtnDiskUst.IsEnabled = [bool](-not $script:Is -and $script:DiskGecerli -and $script:DiskGecerli.Ust)
    $UI.DiskSecim.Text = if ($dosyaSekmesi -and $secili.Count) {
        $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
        $m = "$($secili.Count) dosya seçildi · $(Format-Boyut $bayt)."
        $engelli = @($secili | Where-Object { -not $_.KutuyaUygun })
        if ($engelli.Count) { $m += " $($engelli.Count) dosya taşınamaz: $($engelli[0].Engel)" }
        $m
    } else { '' }
}

function Open-DiskKonumu {
    $s = if ($UI.DiskSekmeDosya.IsSelected) { $UI.DiskDosyaGrid.SelectedItem } else { $UI.DiskKlasorGrid.SelectedItem }
    if (-not $s -or -not $s.Yol) { return }
    $gezgin = "$env:SystemRoot\explorer.exe"
    if ($UI.DiskSekmeDosya.IsSelected -and (Test-Path -LiteralPath $s.Yol -PathType Leaf)) { Start-Process -FilePath $gezgin -ArgumentList "/select,`"$($s.Yol)`"" }
    elseif (Test-Path -LiteralPath $s.Yol -PathType Container) { Start-Process -FilePath $gezgin -ArgumentList "`"$($s.Yol)`"" }
    else { Show-Kutu 'Bu konum artık bulunamıyor. Yeniden çözümleyin.' 'Warning' }
}

function Start-DiskTasima {
    if ($script:Is -or $script:FarkliHesap) { return }
    $uygun = @($UI.DiskDosyaGrid.SelectedItems | Where-Object { $_.KutuyaUygun })
    if (-not $uygun.Count) { return }
    $bayt = ($uygun | Measure-Object -Property Bayt -Sum).Sum
    $liste = @($uygun | Select-Object -First 8 | ForEach-Object { "• $($_.Ad) · $($_.Boyut)" }) -join "`n"
    if ($uygun.Count -gt 8) { $liste += "`n• ve $($uygun.Count - 8) dosya daha" }
    $onay = "$($uygun.Count) dosya ($(Format-Boyut $bayt)) yeniden doğrulanıp Geri Dönüşüm Kutusu'na taşınacak. " +
            "Kutudan geri alabilirsiniz; yer, kutu boşaltılınca açılır.`n`n$liste`n`nDevam edilsin mi?"
    if (-not (Confirm-Kutu $onay)) { return }
    $adaylar = @($uygun | ForEach-Object { [pscustomobject]@{ Yol = $_.Yol; Bayt = $_.Bayt; SonDegisiklik = $_.SonDegisiklik } })
    [void](Start-Is -Baslik 'Dosyalar Geri Dönüşüm Kutusuna taşınıyor' -Parametre $adaylar -Kod {
        $Sync.Sonuc = @(foreach ($a in $P) { Move-DiskDosyasiGeriDonusume -Aday $a })
    } -Bitince { Complete-DiskTasima $Sync.Sonuc })
}

function Complete-DiskTasima($Sonuclar) {
    $tasinan = @($Sonuclar | Where-Object { $_.Tamam })
    $kalan = @($Sonuclar | Where-Object { -not $_.Tamam })
    if ($script:DiskSonuc -and $tasinan.Count) {
        $yollar = @($tasinan | ForEach-Object { $_.Yol })
        $script:DiskSonuc.Dosyalar = @($script:DiskSonuc.Dosyalar | Where-Object { $_.Yol -notin $yollar })
        Set-DiskDosyaTablosu
    }
    $mesaj = "$($tasinan.Count) dosya Geri Dönüşüm Kutusu'na taşındı. Klasör boyutları yeniden çözümleyince güncellenir."
    if ($kalan.Count) {
        $mesaj += "`n`nTaşınamayan $($kalan.Count) dosya:`n" + (@($kalan | Select-Object -First 8 | ForEach-Object { "• $([IO.Path]::GetFileName($_.Yol)) — $($_.Mesaj)" }) -join "`n")
    }
    Show-Kutu $mesaj $(if ($kalan.Count) { 'Warning' } else { 'Information' })
    Update-DiskSecim
}
