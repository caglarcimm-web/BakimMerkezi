# ------------------------------------------------------------ Araçlar -----------
$script:AramaTablosu = $null
$script:SonArama = ''
$script:SonTaramaTuru = 'Arama'   # klasör silindikten sonra aynı tarama yenilenir

function Start-ProgramArama {
    if ($script:Is) { return }
    $aranan = $UI.AramaKutusu.Text.Trim()
    # Reddedilen aramada önceki sonuç seçili kalıp yanlış klasör silinmesin.
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { Show-Kutu 'Program adından en az 3 harf yazın; * ve ? gibi işaretler kullanılamaz (örn: Chrome, Steam, Path of).' 'Warning'; return }
    $script:SonArama = $aranan; $script:SonTaramaTuru = 'Arama'
    [void](Start-Is -Baslik "'$aranan' aranıyor" -Parametre $aranan -Kod { $Sync.Sonuc = @(Find-ProgramKalinti -Aranan $P) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

function Start-GelismisKalintiTarama {
    if ($script:Is) { return }
    $script:SonArama = 'Gelişmiş kalıntı taraması'; $script:SonTaramaTuru = 'Gelismis'
    $script:AramaTablosu = $null
    $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Gelişmiş kalıntı taraması' -Kod { $Sync.Sonuc = @(Find-GelismisKalinti) } -Bitince {
        if ($Sync.Hata) { return }
        Set-AramaTablosu $Sync.Sonuc
        if (@($Sync.Sonuc).Count -gt 0) { Show-Kutu "$(@($Sync.Sonuc).Count) inceleme adayı bulundu. Klasörlerin kullanılmadığı kesin değildir; otomatik silme yapılmaz." 'Information' }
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
        foreach ($k in 'Tur','Ad','Bilgi','Konum','ProgramAdayi') { $r[$k] = "$($p.$k)" }
        $r['Program'] = if ($p.Program) { $p.Program } else { 'İlişki saptanamadı' }
        $r['Boyut'] = if ($null -eq $p.Bayt -or ($p.Kismi -and -not $p.Bayt)) { 'Bilinmiyor' }
            else {
                $r['Bayt'] = [long]$p.Bayt
                $boyut = if ($p.Bayt -lt 1MB) { '{0:N1} KB' -f ($p.Bayt / 1KB) } else { Format-Boyut $p.Bayt }
                if ($p.Kismi) { "En az $boyut" } else { $boyut }
            }
        $r['KutuyaUygun'] = [bool]$p.KutuyaUygun
        foreach ($k in 'SonDegisiklik', 'Olusturma') { if ($p.$k) { $r[$k] = [long]$p.$k.Ticks } }
        $t.Rows.Add($r)
    }
    $script:AramaTablosu = $t
    $UI.AramaGrid.ItemsSource = $t.DefaultView
    Update-KalintiTasimaSecimi
    if ($t.Rows.Count -eq 0 -and -not $Sessiz) { Show-Kutu "'$($script:SonArama)' ile ilgili kurulu program veya kalıntı klasör bulunamadı." }
}

function Start-DiskInceleme {
    if ($script:Is) { return }
    $script:SonArama = 'Disk temizlik adayları'; $script:SonTaramaTuru = 'Disk'
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Disk temizlik adayları' -Kod { $Sync.Sonuc = @(Get-GelismisDiskIncelemesi) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

$script:TemizlikTekrarKodlari = @()

function Set-TemizlikKategoriSecimi([switch]$Tekrar) {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.UnselectAll()
    foreach ($kategori in $UI.TemizlikGrid.Items) {
        if (($Tekrar -and $kategori.Kod -in $script:TemizlikTekrarKodlari) -or
            (-not $Tekrar -and $kategori.Otomatik -and -not $kategori.Durum)) {
            [void]$UI.TemizlikGrid.SelectedItems.Add($kategori)
        }
    }
}

function Update-TemizlikSecim {
    $secili = @($UI.TemizlikGrid.SelectedItems)
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikSecim.Text = if ($secili.Count) { "$($secili.Count) kategori seçildi · yaklaşık $(Format-Boyut $bayt)" } else { 'Seçili kategori yok.' }
    $hazir = -not $script:Is -and -not $script:FarkliHesap
    $UI.BtnTemizlikTum.IsEnabled = [bool]($hazir -and @($UI.TemizlikGrid.Items | Where-Object { $_.Otomatik -and -not $_.Durum }).Count)
    $UI.BtnTemizlikTekrar.IsEnabled = [bool]($hazir -and @($UI.TemizlikGrid.Items | Where-Object { $_.Kod -in $script:TemizlikTekrarKodlari }).Count)
    $UI.BtnTemizlikSecimYok.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
    $UI.BtnTemizlikUygula.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
}

function Set-TemizlikTablosu($Sonuc) {
    $UI.TemizlikGrid.ItemsSource = @($Sonuc.Kategoriler)
    $UI.TemizlikGrid.UnselectAll()
    $bayt = ($Sonuc.Kategoriler | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikOzet.Text = if ($Sonuc.Kismi) {
        if (@($Sonuc.Kategoriler).Count) { "Taranabilen konumlarda yaklaşık $(Format-Boyut $bayt) temizlenebilir. Tarama tamamlanamadı." }
        else { 'Temizlik taraması tamamlanamadı; sonuç doğrulanamadı.' }
    } elseif (@($Sonuc.Kategoriler).Count) { "Taramada yaklaşık $(Format-Boyut $bayt) bulundu. Temizlemek istediğiniz kategorileri seçin." }
    else { 'Temizlenecek bir şey bulunmadı.' }
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni $Sonuc.Atlananlar
    Update-TemizlikSecim
}

function Start-TemizlikTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Silmeden taranıyor...'
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni @()
    Update-TemizlikSecim
    [void](Start-Is -Baslik 'Gelişmiş temizlik taraması' -Kod { $Sync.Sonuc = Find-TemizlikKategorileri } -Bitince { if ($Sync.Sonuc) { Set-TemizlikTablosu $Sync.Sonuc } })
}

function Get-TemizlikOnayMetni($Secili) {
    $bayt = ($Secili | Measure-Object -Property Bayt -Sum).Sum
    @(
        "Seçilen kategorilerdeki uygun dosyalar kalıcı olarak silinecek. Tarama tahmini: $(Format-Boyut $bayt)."
        foreach ($s in $Secili) {
            "• $($s.Ad) ($($s.Boyut))"
            if ($s.Durum) { "  $($s.Durum)" }
        }
        if ($Secili | Where-Object Kod -eq 'EskiWindows') { ''; 'Önceki Windows kurulumu silinince eski Windows sürümüne geri dönülemez. Bu işlem birkaç dakika sürebilir.' }
        if ($Secili | Where-Object Kod -eq 'GeriDonusum') { ''; 'Geri Dönüşüm Kutusu boşaltılınca buradaki dosyalar geri getirilemez.' }
        ''; 'İşlemden önce seçilen kategoriler yeniden kontrol edilir. Devam edilsin mi?'
    ) -join "`n"
}

function Start-SeciliTemizlik {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = @($UI.TemizlikGrid.SelectedItems)
    if (-not $secili.Count) { return }
    if (-not (Confirm-Kutu -Tehlikeli (Get-TemizlikOnayMetni $secili))) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Temizleniyor...'
    $UI.TemizlikSonucPanel.Visibility = 'Collapsed'
    $script:TemizlikTekrarKodlari = @()
    Set-AtlananAyrintilari $UI.TemizlikTaramaAyrinti $UI.TemizlikTaramaMetni @()
    [void](Start-Is -Baslik 'Gelişmiş temizlik uygulanıyor' -Parametre @($secili | ForEach-Object Kod) -Kod {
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
            $UI.TemizlikOzet.Text = 'Kalan öğeler taranamadı. Listeyi yenilemek için Tara düğmesine basın.'
            Update-TemizlikSecim
        }
        $fark = $Sync.Sonuc.BosAlanFarki
        $bosAlan = if ($null -eq $fark) { 'Sistem diskinin boş alanı ölçülemedi.' }
        elseif ($fark -gt 0) { "Sistem diskinde ölçülen boş alan $(Format-Boyut $fark) arttı." }
        elseif ($fark -lt 0) { "Sistem diskinde ölçülen boş alan $(Format-Boyut (-$fark)) azaldı." }
        else { 'Sistem diskinin boş alanı değişmedi.' }
        $UI.TemizlikSonucOzet.Text = "$bosAlan Silinen dosyaların hesaplanan boyutu: $(Format-Boyut $r.Bayt) ($($r.Silinen) dosya)."
        $UI.TemizlikSonucMetni.Text = @(
            foreach ($s in $r.Sonuclar) {
                "$($s.Ad) — $(Format-Boyut $s.Bayt) silindi ($($s.Sayi) dosya), $($s.Atlanan) dosya atlandı."
                if ($s.Durum) { "  $($s.Durum)" }
                if ($s.YenidenDenenebilir) {
                    if ($s.Kod -in @($Sync.Sonuc.Tarama.Kategoriler | ForEach-Object Kod)) { '  Kalan öğeler yeniden denenebilir.' }
                    else { '  Yeniden denemek için önce tekrar tarayın.' }
                }
                foreach ($atlanan in $s.Atlananlar) { "  $($atlanan.Oge) — $($atlanan.Neden)" }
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
    if (-not $s) { Show-Kutu 'Önce listeden bir satır seçin.' 'Warning'; return $null }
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
    $onay = "$($r['Ad']) · $($r['Boyut'])`n$($r['Program'])`n$($aday.Konum)`n`nKlasör yeniden doğrulanıp Geri Dönüşüm Kutusu’na taşınacak. Devam edilsin mi?"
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
        '^geriyukleme$' {
            $UI.MenuBakim.IsChecked = $true
            [void](Start-Is -Baslik 'Geri yükleme noktası oluşturuluyor' -Kod { Invoke-GeriYuklemeNoktasi })
            break
        }
        '^intel$' { Open-Adres 'https://www.intel.com/content/www/us/en/support/intel-driver-support-assistant.html'; break }
        '^[\w\-]+:' { Open-Adres $Komut; break }
        default {
            $parca = $Komut -split ' ', 2
            if ($parca.Count -gt 1) { Start-Process -FilePath $parca[0] -ArgumentList $parca[1] } else { Start-Process -FilePath $parca[0] }
        }
    }
}
