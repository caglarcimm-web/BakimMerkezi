# ------------------------------------------------------------ Disk alanı ----------
$script:DiskSonuc = $null
$script:DiskGecerli = $null

# Elle silinmemesi gereken bilinen klasörler için kısa açıklama
$script:DiskKlasorNotlari = @{
    'Windows' = (Get-UptodayText 'Windows sistem dosyaları; elle silmeyin. Temizlik sekmesini kullanın.' 'Windows system files. Use the Cleanup tab to safely free space.')
    'WinSxS' = (Get-UptodayText 'Windows bileşen deposu; sabit bağlantılar nedeniyle olduğundan büyük görünür.' 'Windows component store. Hard links can make its size look larger.')
    'Program Files' = (Get-UptodayText 'Kurulu programlar; Windows Ayarları > Uygulamalar''dan kaldırın.' 'Installed programs. Uninstall them from Windows Settings > Apps.')
    'Program Files (x86)' = (Get-UptodayText 'Kurulu programlar; Windows Ayarları > Uygulamalar''dan kaldırın.' 'Installed programs. Uninstall them from Windows Settings > Apps.')
    'ProgramData' = (Get-UptodayText 'Programların ortak verisi; elle silmeyin.' 'Shared program data. Keep this folder.')
    'AppData' = (Get-UptodayText 'Uygulama verisi ve önbellekler; Temizlik ve kalıntı araçlarını kullanın.' 'App data and caches. Use the Cleanup and leftovers tools.')
    '$Recycle.Bin' = (Get-UptodayText 'Geri Dönüşüm Kutusu; Temizlik sekmesinden boşaltın.' 'Recycle Bin. Empty it from the Cleanup tab.')
    'System Volume Information' = (Get-UptodayText 'Geri yükleme noktaları; Windows yönetir.' 'System restore points managed by Windows.')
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
    if (-not $s) { Show-Kutu (Get-UptodayText 'Önce bir sürücü seçin.' 'Select a drive first.') 'Warning'; return }
    $UI.DiskCozumOzet.Text = (Get-UptodayText "$($s.Kok) çözümleniyor... Büyük bir sürücü bir iki dakika sürebilir." "Analyzing $($s.Kok)... Large drives may take a minute or two.")
    [void](Start-Is -Baslik 'Disk alanı çözümleniyor' -Parametre $s.Kok -Kod {
        $Sync.Sonuc = Invoke-DiskCozumlemesi -Yol $P
    } -Bitince { Set-DiskSonucu $Sync.Sonuc })
}

function Set-DiskSonucu($Sonuc) {
    if (-not $Sonuc) { return }
    $script:DiskSonuc = $Sonuc
    Update-DiskSurucuListesi
    $surucu = @($UI.DiskSurucuSecim.ItemsSource | Where-Object { $_.Kok -eq $Sonuc.Kok.Yol }) | Select-Object -First 1
    $metin = (Get-UptodayText "$('{0:N0}' -f $Sonuc.Klasor) klasör ve $('{0:N0}' -f $Sonuc.Dosya) dosya çözümlendi. Mantıksal boyut: $(Format-Boyut $Sonuc.Kok.Bayt) ($('{0:N0}' -f $Sonuc.Sure.TotalSeconds) sn)." "Analyzed $('{0:N0}' -f $Sonuc.Klasor) folders and $('{0:N0}' -f $Sonuc.Dosya) files. Logical size: $(Format-Boyut $Sonuc.Kok.Bayt) ($('{0:N0}' -f $Sonuc.Sure.TotalSeconds) sec).")
    if ($surucu) {
        $kullanilan = $surucu.Toplam - $surucu.Bos
        $metin += (Get-UptodayText " Sürücüde $(Format-Boyut $kullanilan) dolu, $(Format-Boyut $surucu.Bos) boş." " Drive space: $(Format-Boyut $kullanilan) used, $(Format-Boyut $surucu.Bos) free.")
        $UI.DiskDoluluk.Value = 100.0 * $kullanilan / [math]::Max([long]1, [long]$surucu.Toplam)
        $UI.DiskDoluluk.Visibility = 'Visible'
    }
    if ($Sonuc.Durduruldu) { $metin += (Get-UptodayText ' Çözümleme durduruldu; boyutlar eksik.' ' Analysis stopped. Sizes are incomplete.') }
    if ($Sonuc.Erisilemeyen) { $metin += (Get-UptodayText " $('{0:N0}' -f $Sonuc.Erisilemeyen) klasöre erişilemedi. Toplam eksik olabilir." " Could not access $('{0:N0}' -f $Sonuc.Erisilemeyen) folders. The total may be incomplete.") }
    $UI.DiskCozumOzet.Text = $metin
    Set-DiskDosyaTablosu
    Show-DiskKlasoru $Sonuc.Kok
}

function Set-DiskDosyaTablosu {
    $dosyalar = @($script:DiskSonuc.Dosyalar)
    $UI.DiskDosyaGrid.ItemsSource = @(foreach ($dosya in $dosyalar) {
        if (-not $dosya) { continue }
        $gorunum = $dosya.PSObject.Copy()
        $gorunum.Tur = @($dosya.Tur -split ' · ' | ForEach-Object { Get-UptodayUiStatus $_ }) -join ' · '
        $gorunum.Not = Get-UptodayUiStatus $dosya.Not
        $gorunum.Engel = Get-UptodayUiStatus $dosya.Engel
        $gorunum
    })
    $UI.DiskSekmeDosya.Header = (Get-UptodayText "Büyük ve gereksiz dosyalar ($($dosyalar.Count))" "Large and unnecessary files ($($dosyalar.Count))")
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
        $not = if ($a.Baglanti) { (Get-UptodayText 'Bağlantı veya çevrimdışı klasör. İçerik sayılmadı.' 'Linked or offline folder. Contents were excluded from the size.') }
               elseif ($a.Kismi -or $a.Erisilemedi) { (Get-UptodayText 'Kısmi sonuç. Yalnızca okunabilen içerik sayıldı.' 'Partial result. Includes only readable content.') }
               else { $script:DiskKlasorNotlari[$a.Ad] }
        & $satir $a.Ad $a.Yol $a.Bayt ('{0:N0}' -f $a.DosyaSayisi) $a.SonDegisiklik $not $a
    })
    if ($Dugum.DogrudanSayi) {
        $satirlar += & $satir (Get-UptodayText '(Bu klasördeki dosyalar)' '(Files in this folder)') $Dugum.Yol $Dugum.DogrudanBayt ('{0:N0}' -f $Dugum.DogrudanSayi) ([datetime]::MinValue) (Get-UptodayText 'Büyükleri "Büyük ve gereksiz dosyalar" sekmesinde.' 'See the Large and unnecessary files tab for large files.') $null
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
        $m = (Get-UptodayText "$($secili.Count) dosya seçildi · $(Format-Boyut $bayt)." "$($secili.Count) files selected · $(Format-Boyut $bayt).")
        $engelli = @($secili | Where-Object { -not $_.KutuyaUygun })
        if ($engelli.Count) { $m += (Get-UptodayText " $($engelli.Count) dosya taşınamaz: $($engelli[0].Engel)" " $($engelli.Count) files cannot be moved: $($engelli[0].Engel)") }
        $m
    } else { '' }
}

function Open-DiskKonumu {
    $s = if ($UI.DiskSekmeDosya.IsSelected) { $UI.DiskDosyaGrid.SelectedItem } else { $UI.DiskKlasorGrid.SelectedItem }
    if (-not $s -or -not $s.Yol) { return }
    $gezgin = "$env:SystemRoot\explorer.exe"
    if ($UI.DiskSekmeDosya.IsSelected -and (Test-Path -LiteralPath $s.Yol -PathType Leaf)) { Start-Process -FilePath $gezgin -ArgumentList "/select,`"$($s.Yol)`"" }
    elseif (Test-Path -LiteralPath $s.Yol -PathType Container) { Start-Process -FilePath $gezgin -ArgumentList "`"$($s.Yol)`"" }
    else { Show-Kutu (Get-UptodayText 'Bu konum artık bulunamıyor. Yeniden çözümleyin.' 'This location is no longer available. Run the analysis again.') 'Warning' }
}

function Start-DiskTasima {
    if ($script:Is -or $script:FarkliHesap) { return }
    $uygun = @($UI.DiskDosyaGrid.SelectedItems | Where-Object { $_.KutuyaUygun })
    if (-not $uygun.Count) { return }
    $bayt = ($uygun | Measure-Object -Property Bayt -Sum).Sum
    $liste = @($uygun | Select-Object -First 8 | ForEach-Object { "• $($_.Ad) · $($_.Boyut)" }) -join "`n"
    if ($uygun.Count -gt 8) { $liste += (Get-UptodayText "`n• ve $($uygun.Count - 8) dosya daha" "`n• and $($uygun.Count - 8) more files") }
    $onay = (Get-UptodayText "$($uygun.Count) dosya ($(Format-Boyut $bayt)) yeniden doğrulanıp Geri Dönüşüm Kutusu'na taşınacak. " "Uptoday will verify $($uygun.Count) files ($(Format-Boyut $bayt)) again before moving them to the Recycle Bin. ") +
            (Get-UptodayText "Kutudan geri alabilirsiniz; yer, kutu boşaltılınca açılır.`n`n$liste`n`nDevam edilsin mi?" "You can restore them from the Recycle Bin. Disk space is freed when you empty it.`n`n$liste`n`nContinue?")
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
    $mesaj = (Get-UptodayText "$($tasinan.Count) dosya Geri Dönüşüm Kutusu'na taşındı. Klasör boyutları yeniden çözümleyince güncellenir." "Moved $($tasinan.Count) files to the Recycle Bin. Run the analysis again to update folder sizes.")
    if ($kalan.Count) {
        $mesaj += (Get-UptodayText "`n`nTaşınamayan $($kalan.Count) dosya:`n" "`n`nCould not move $($kalan.Count) files:`n") + (@($kalan | Select-Object -First 8 | ForEach-Object { "• $([IO.Path]::GetFileName($_.Yol)) — $(Get-UptodayUiStatus $_.Mesaj)" }) -join "`n")
    }
    Show-Kutu $mesaj $(if ($kalan.Count) { 'Warning' } else { 'Information' })
    Update-DiskSecim
}
