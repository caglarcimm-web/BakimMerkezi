# ------------------------------------------------------------ Araçlar -----------
$script:AramaTablosu = $null
$script:SonArama = ''
$script:SonTaramaTuru = 'Arama'   # klasör silindikten sonra aynı tarama yenilenir

function Start-ProgramArama {
    if ($script:Is) { return }
    $aranan = $UI.AramaKutusu.Text.Trim()
    # Reddedilen aramada önceki sonuç seçili kalıp yanlış klasör silinmesin.
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { Show-Kutu (Get-UptodayText 'Program adından en az 3 harf yazın; * ve ? gibi işaretler kullanılamaz (örn: Chrome, Steam, Path of).' 'Enter at least three letters from the program name (for example, Chrome or Steam). Wildcards such as * and ? are unsupported.') 'Warning'; return }
    $script:SonArama = $aranan; $script:SonTaramaTuru = 'Arama'
    [void](Start-Is -Baslik "'$aranan' aranıyor" -Parametre $aranan -Kod { $Sync.Sonuc = @(Find-ProgramKalinti -Aranan $P) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

function Start-GelismisKalintiTarama {
    if ($script:Is) { return }
    $script:SonArama = (Get-UptodayText 'Gelişmiş kalıntı taraması' 'Advanced leftovers scan'); $script:SonTaramaTuru = 'Gelismis'
    $script:AramaTablosu = $null
    $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Gelişmiş kalıntı taraması' -Kod { $Sync.Sonuc = @(Find-GelismisKalinti) } -Bitince {
        if ($Sync.Hata) { return }
        Set-AramaTablosu $Sync.Sonuc
        if (@($Sync.Sonuc).Count -gt 0) { Show-Kutu (Get-UptodayText "$(@($Sync.Sonuc).Count) inceleme adayı bulundu. Klasörlerin kullanılmadığı kesin değildir; otomatik silme yapılmaz." "$(@($Sync.Sonuc).Count) candidates found. These folders may still be in use. Uptoday leaves them for your review.") 'Information' }
    })
}

function Set-AramaTablosu($Liste, [switch]$Sessiz) {
    $t = New-Object System.Data.DataTable
    foreach ($k in 'Tur', 'Ad', 'Bilgi', 'Konum', 'Boyut', 'Program', 'ProgramAdayi') { [void]$t.Columns.Add($k, [string]) }
    [void]$t.Columns.Add('Bayt', [long])
    [void]$t.Columns.Add('KutuyaUygun', [bool])
    foreach ($k in 'SonDegisiklik', 'Olusturma') { [void]$t.Columns.Add($k, [long]) }
    foreach ($p in @($Liste)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        foreach ($k in 'Konum','ProgramAdayi') { $r[$k] = "$($p.$k)" }
        $r['Ad'] = if ($p.Tur -eq 'Uyarı') { Get-UptodayUiStatus $p.Ad } else { "$($p.Ad)" }
        foreach ($k in 'Tur','Bilgi') { $r[$k] = Get-UptodayUiStatus $p.$k }
        $r['Program'] = if ($p.Program) { Get-UptodayUiStatus $p.Program } else { (Get-UptodayText 'İlişki saptanamadı' 'No associated app found') }
        $r['Boyut'] = if ($null -eq $p.Bayt -or ($p.Kismi -and -not $p.Bayt)) { (Get-UptodayText 'Bilinmiyor' 'Unknown') }
            else {
                $r['Bayt'] = [long]$p.Bayt
                $boyut = if ($p.Bayt -lt 1MB) { '{0:N1} KB' -f ($p.Bayt / 1KB) } else { Format-Boyut $p.Bayt }
                if ($p.Kismi) { (Get-UptodayText "En az $boyut" "At least $boyut") } else { $boyut }
            }
        $r['KutuyaUygun'] = [bool]$p.KutuyaUygun
        foreach ($k in 'SonDegisiklik', 'Olusturma') { if ($p.$k) { $r[$k] = [long]$p.$k.Ticks } }
        $t.Rows.Add($r)
    }
    $script:AramaTablosu = $t
    $UI.AramaGrid.ItemsSource = $t.DefaultView
    Update-KalintiTasimaSecimi
    if ($t.Rows.Count -eq 0 -and -not $Sessiz) { Show-Kutu (Get-UptodayText "'$($script:SonArama)' ile ilgili kurulu program veya kalıntı klasör bulunamadı." "No installed apps or leftover folders found for '$($script:SonArama)'.") }
}

$script:TemizlikTekrarKodlari = @()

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
    [void](Start-Is -Baslik 'Gelişmiş temizlik taraması' -Kod { $Sync.Sonuc = Find-TemizlikKategorileri } -Bitince { if ($Sync.Sonuc) { Set-TemizlikTablosu $Sync.Sonuc } })
}

function Get-TemizlikOnayMetni($Secili) {
    $bayt = ($Secili | Measure-Object -Property Bayt -Sum).Sum
    @(
        (Get-UptodayText "Seçilen kategorilerdeki uygun dosyalar kalıcı olarak silinecek. Tarama tahmini: $(Format-Boyut $bayt)." "Eligible files in the selected categories will be permanently deleted. Scan estimate: $(Format-Boyut $bayt).")
        foreach ($s in $Secili) {
            "• $($s.Ad) ($($s.Boyut))"
            if ($s.Durum) { "  $($s.Durum)" }
        }
        if ($Secili | Where-Object Kod -eq 'EskiWindows') { ''; (Get-UptodayText 'Önceki Windows kurulumu silinince eski Windows sürümüne geri dönülemez. Bu işlem birkaç dakika sürebilir.' 'Deleting the previous Windows installation prevents you from rolling back to it. This may take a few minutes.') }
        if ($Secili | Where-Object Kod -eq 'GeriDonusum') { ''; (Get-UptodayText 'Geri Dönüşüm Kutusu boşaltılınca buradaki dosyalar geri getirilemez.' 'You cannot recover files after emptying the Recycle Bin.') }
        ''; (Get-UptodayText 'İşlemden önce seçilen kategoriler yeniden kontrol edilir. Devam edilsin mi?' 'Uptoday will check the selected categories again before deleting files. Continue?')
    ) -join "`n"
}

function Start-SeciliTemizlik {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = @($UI.TemizlikGrid.SelectedItems)
    if (-not $secili.Count) { return }
    if (-not (Confirm-Kutu -Tehlikeli (Get-TemizlikOnayMetni $secili))) { return }
    $kodlar = @($secili | ForEach-Object Kod)
    $yoneticiIslemi = if ($kodlar | Where-Object { $_ -notmatch '^(KullaniciTemp|GeriDonusum|Golgelendirici|Tarayici(?:Chrome|Edge|Brave|Vivaldi|Yandex|Opera|OperaGX|Firefox))$' }) { 'TemizlikUygula' }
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
        $tarama = try { Find-TemizlikKategorileri } catch { $null }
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
function Update-KalintiTasimaSecimi {
    $s = $UI.AramaGrid.SelectedItem   # Get-SeciliArama uyarı kutusu açar; burada yalnızca düğme durumu güncellenir
    $r = if ($s) { $s.Row }
    $UI.BtnKlasorSil.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $r -and $r['KutuyaUygun'])
}

function Get-SeciliArama {
    $s = $UI.AramaGrid.SelectedItem
    if (-not $s) { Show-Kutu (Get-UptodayText 'Önce listeden bir satır seçin.' 'Select an item from the list first.') 'Warning'; return $null }
    return $s.Row
}

function Start-KalintiTasima {
    if ($script:Is -or $script:FarkliHesap) { return }
    $r = Get-SeciliArama
    if (-not $r -or -not $r['KutuyaUygun']) { return }
    $aday = @{
        Konum=$r['Konum']; ProgramAdayi=$r['ProgramAdayi']; Bayt=$r['Bayt']
        SonDegisiklik=[datetime]::new([long]$r['SonDegisiklik']); Olusturma=[datetime]::new([long]$r['Olusturma'], [DateTimeKind]::Utc)
    }
    $onay = (Get-UptodayText "$($r['Ad']) · $($r['Boyut'])`n$($r['Program'])`n$($aday.Konum)`n`nKlasör yeniden doğrulanıp Geri Dönüşüm Kutusu’na taşınacak. Devam edilsin mi?" "$($r['Ad']) · $($r['Boyut'])`n$($r['Program'])`n$($aday.Konum)`n`nUptoday will verify the folder again before moving it to the Recycle Bin. Continue?")
    if (-not (Confirm-Kutu $onay)) { return }
    $parametre = @{ Aday=$aday; Arama=$script:SonArama; Tur=$script:SonTaramaTuru }
    [void](Start-Is -Baslik 'Kalıntı Geri Dönüşüm Kutusuna taşınıyor' -Parametre $parametre -Kod {
        $durum = Remove-KalintiKlasoru -Aday $P.Aday
        $mesaj = Get-SonSilmeMesaji
        $tarama = if ($durum -eq 'Tamam') {
            try {
                $liste = if ($P.Tur -eq 'Gelismis') { @(Find-GelismisKalinti) } else { @(Find-ProgramKalinti -Aranan $P.Arama) }
                [pscustomobject]@{ Liste=@($liste | Where-Object { $_ }) }
            } catch { $null }
        }
        $Sync.Sonuc = [pscustomobject]@{ Durum=$durum; Mesaj=$mesaj; Tarama=$tarama }
    } -Bitince {
        $sonuc = $Sync.Sonuc
        if (-not $sonuc) { return }
        if ($sonuc.Durum -eq 'Tamam') {
            if ($sonuc.Tarama) { Set-AramaTablosu $sonuc.Tarama.Liste -Sessiz }
            else { Set-AramaTablosu @() -Sessiz }
            Show-Kutu $sonuc.Mesaj
        } else { Show-Kutu $sonuc.Mesaj 'Warning' }
    })
}

function Invoke-Arac([string]$Komut) {
    switch -Regex ($Komut) {
        '^[\w\-]+:' { Open-Adres $Komut; break }
        default {
            $parca = $Komut -split ' ', 2
            if ($parca.Count -gt 1) { Start-Process -FilePath $parca[0] -ArgumentList $parca[1] } else { Start-Process -FilePath $parca[0] }
        }
    }
}
