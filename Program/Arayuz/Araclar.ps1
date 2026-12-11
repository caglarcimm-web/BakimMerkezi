function Set-AtlananAyrintilari([System.Windows.Controls.Expander]$Bolum, [System.Windows.Controls.TextBox]$Metin, $Atlananlar) {
    $Metin.Text = (@($Atlananlar | Where-Object { $_ } | ForEach-Object { "$(Get-UptodayUiStatus $_.Oge) — $(Get-UptodayUiStatus $_.Neden)" }) -join "`n")
    $Bolum.IsExpanded = $false
    $Bolum.Visibility = if ($Metin.Text) { 'Visible' } else { 'Collapsed' }
}

function Set-TemizlikKategoriSecimi([switch]$Tekrar) {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.UnselectAll()
    foreach ($kategori in $UI.TemizlikGrid.Items) {
        if ($kategori.Durum) { continue }
        if (($Tekrar -and $kategori.Kod -in $script:TemizlikTekrarKodlari) -or
            (-not $Tekrar -and $kategori.Otomatik)) {
            [void]$UI.TemizlikGrid.SelectedItems.Add($kategori)
        }
    }
}

function Update-TemizlikSecim {
    $secili = @($UI.TemizlikGrid.SelectedItems)
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikSecim.Text = if ($secili.Count) { (Get-UptodayText "$($secili.Count) kategori seçildi · yaklaşık $(Format-Boyut $bayt)" "$($secili.Count) categories selected · approximately $(Format-Boyut $bayt)") } else { (Get-UptodayText 'Seçili kategori yok.' 'No categories selected.') }
    $hazir = -not $script:Is -and -not $script:FarkliHesap
    $uygun = @($UI.TemizlikGrid.Items | Where-Object { -not $_.Durum -and $_.Kod -in $script:TemizlikTekrarKodlari })
    $UI.BtnTemizlikTekrar.Visibility = if ($hazir -and $uygun.Count) { 'Visible' } else { 'Collapsed' }
    $UI.BtnTemizlikTum.IsEnabled = [bool]($hazir -and @($UI.TemizlikGrid.Items | Where-Object { $_.Otomatik -and -not $_.Durum }).Count)
    $UI.BtnTemizlikSecimYok.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
    $UI.BtnTemizlikUygula.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
}

function Set-TemizlikTablosu($Sonuc) {
    $UI.TemizlikGrid.ItemsSource = @(foreach ($kategori in $Sonuc.Kategoriler) {
        $gorunum = $kategori.PSObject.Copy()
        foreach ($alan in 'Ad','Aciklama','Durum') { $gorunum.$alan = Get-UptodayUiStatus $kategori.$alan }
        $gorunum
    })
    $UI.TemizlikGrid.UnselectAll()
    $bayt = ($Sonuc.Kategoriler | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikOzet.Text = if ($Sonuc.Kismi) {
        if (@($Sonuc.Kategoriler).Count) { (Get-UptodayText "Taranabilen konumlarda yaklaşık $(Format-Boyut $bayt) temizlenebilir. Tarama tamamlanamadı." "The locations scanned contain about $(Format-Boyut $bayt) of removable data. The scan did not finish.") }
        else { (Get-UptodayText 'Temizlik taraması tamamlanamadı; sonuç doğrulanamadı.' 'The cleanup scan did not finish and the result could not be verified.') }
    } elseif (@($Sonuc.Kategoriler).Count) { (Get-UptodayText "Taramada yaklaşık $(Format-Boyut $bayt) bulundu. Temizlemek istediğiniz kategorileri seçin." "The scan found about $(Format-Boyut $bayt) of removable data. Select the categories to clean.") }
    else { (Get-UptodayText 'Temizlenecek bir şey bulunmadı.' 'Nothing to clean was found.') }
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni $Sonuc.Atlananlar
    Update-TemizlikSecim
}

function Start-TemizlikTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = (Get-UptodayText 'Silmeden taranıyor...' 'Scanning without deleting...')
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni @()
    Update-TemizlikSecim
    [void](Start-Is -Baslik 'Gelişmiş temizlik taraması' -Kod { $Sync.Sonuc = Find-TemizlikKategorileri -SadeceGecici } -Bitince { if ($Sync.Sonuc) { Set-TemizlikTablosu $Sync.Sonuc } })
}

function Get-TemizlikOnayMetni($Secili) {
    $bayt = ($Secili | Measure-Object -Property Bayt -Sum).Sum
    @(
        (Get-UptodayText "Seçilen kategorilerdeki uygun dosyalar kalıcı olarak silinecek. Tarama tahmini: $(Format-Boyut $bayt)." "Eligible files in the selected categories will be permanently deleted. Scan estimate: $(Format-Boyut $bayt).")
        foreach ($s in $Secili) {
            "• $($s.Ad) ($($s.Boyut))"
            if ($s.Durum) { "  $($s.Durum)" }
        }
        ''; (Get-UptodayText 'İşlemden önce seçilen kategoriler yeniden kontrol edilir. Devam edilsin mi?' 'Uptoday will check the selected categories again before deleting files. Continue?')
    ) -join "`n"
}

function Start-SeciliTemizlik {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = @($UI.TemizlikGrid.SelectedItems)
    if (-not $secili.Count) { return }
    if (-not (Confirm-Kutu -Tehlikeli (Get-TemizlikOnayMetni $secili))) { return }
    $kodlar = @($secili | ForEach-Object Kod)
    if (@($kodlar | Where-Object { $_ -notin 'KullaniciTemp','WindowsTemp' }).Count) { throw 'Invalid cleanup selection.' }
    $yoneticiIslemi = if ($kodlar -contains 'WindowsTemp') { 'TemizlikUygula' }
    $oncekiOzet = $UI.TemizlikOzet.Text
    $UI.TemizlikOzet.Text = (Get-UptodayText 'Temizleniyor...' 'Cleaning...')
    $UI.TemizlikSonucPanel.Visibility = 'Collapsed'
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni @()
    [void](Start-Is -Baslik 'Gelişmiş temizlik uygulanıyor' -IptalOlunca ({ $UI.TemizlikOzet.Text = $oncekiOzet }.GetNewClosure()) -YoneticiIslemi $yoneticiIslemi -Parametre $kodlar -Kod {
        $disk = [IO.DriveInfo]::new($env:SystemDrive)
        $once = try { $disk.TotalFreeSpace } catch { $null }
        $sonuc = Remove-TemizlikKategorileri -Kodlar $P
        $sonra = try { $disk.TotalFreeSpace } catch { $null }
        $fark = if ($null -ne $once -and $null -ne $sonra) { $sonra - $once }
        $tarama = try { Find-TemizlikKategorileri -SadeceGecici } catch { $null }
        $Sync.Sonuc = [pscustomobject]@{ Islem=$sonuc; Tarama=$tarama; BosAlanFarki=$fark }
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $r = $Sync.Sonuc.Islem
        $script:TemizlikTekrarKodlari = @($r.Sonuclar | Where-Object YenidenDenenebilir | ForEach-Object Kod)
        if ($Sync.Sonuc.Tarama) { Set-TemizlikTablosu $Sync.Sonuc.Tarama }
        else {
            $UI.TemizlikOzet.Text = (Get-UptodayText 'Kalan öğeler taranamadı. Listeyi yenilemek için Tara düğmesine basın.' 'Uptoday could not scan the remaining items. Select Scan to refresh the list.')
            Update-TemizlikSecim
        }
        $fark = $Sync.Sonuc.BosAlanFarki
        $bosAlan = if ($null -eq $fark) { (Get-UptodayText 'Sistem diskinin boş alanı ölçülemedi.' 'Uptoday could not measure free space on the system drive.') }
        elseif ($fark -gt 0) { (Get-UptodayText "Sistem diskinde ölçülen boş alan $(Format-Boyut $fark) arttı." "Free space on the system drive increased by $(Format-Boyut $fark).") }
        elseif ($fark -lt 0) { (Get-UptodayText "Sistem diskinde ölçülen boş alan $(Format-Boyut (-$fark)) azaldı." "Free space on the system drive decreased by $(Format-Boyut (-$fark)).") }
        else { (Get-UptodayText 'Sistem diskinin boş alanı değişmedi.' 'Free space on the system drive did not change.') }
        $UI.TemizlikSonucOzet.Text = (Get-UptodayText "$bosAlan Silinen dosyaların hesaplanan boyutu: $(Format-Boyut $r.Bayt) ($($r.Silinen) dosya)." "$bosAlan Calculated size of deleted files: $(Format-Boyut $r.Bayt) ($($r.Silinen) files).")
        $UI.TemizlikSonucMetni.Text = @(
            foreach ($s in $r.Sonuclar) {
                $ad = Get-UptodayUiStatus $s.Ad
                (Get-UptodayText "$ad — $(Format-Boyut $s.Bayt) silindi ($($s.Sayi) dosya), $($s.Atlanan) dosya atlandı." "$ad — $(Format-Boyut $s.Bayt) deleted ($($s.Sayi) files), $($s.Atlanan) files skipped.")
                if ($s.Durum) { "  $(Get-UptodayUiStatus $s.Durum)" }
                if ($s.YenidenDenenebilir) {
                    if ($s.Kod -in @($Sync.Sonuc.Tarama.Kategoriler | ForEach-Object Kod)) { (Get-UptodayText '  Kalan öğeler yeniden denenebilir.' '  You can retry the remaining items.') }
                    else { (Get-UptodayText '  Yeniden denemek için önce tekrar tarayın.' '  Scan again before retrying.') }
                }
                foreach ($atlanan in $s.Atlananlar) { "  $(Get-UptodayUiStatus $atlanan.Oge) — $(Get-UptodayUiStatus $atlanan.Neden)" }
                ''
            }
        ) -join "`n"
        $UI.TemizlikSonucAyrinti.IsExpanded = [bool]@($r.Sonuclar | Where-Object { $_.Durum -or $_.Atlanan -or $_.Kismi }).Count
        $UI.TemizlikSonucPanel.Visibility = 'Visible'
    })
}