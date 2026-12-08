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
    foreach ($k in 'Tur', 'Ad', 'Bilgi', 'Konum') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste)) {
        if (-not $p) { continue }
        $r = $t.NewRow(); $r['Tur'] = $p.Tur; $r['Ad'] = $p.Ad; $r['Bilgi'] = $p.Bilgi; $r['Konum'] = $p.Konum
        $t.Rows.Add($r)
    }
    $script:AramaTablosu = $t
    $UI.AramaGrid.ItemsSource = $t.DefaultView
    if ($t.Rows.Count -eq 0 -and -not $Sessiz) { Show-Kutu "'$($script:SonArama)' ile ilgili kurulu program veya kalıntı klasör bulunamadı." }
}

function Start-DiskInceleme {
    if ($script:Is) { return }
    $script:SonArama = 'Disk temizlik adayları'; $script:SonTaramaTuru = 'Disk'
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Disk temizlik adayları' -Kod { $Sync.Sonuc = @(Get-GelismisDiskIncelemesi) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

function Update-TemizlikSecim {
    $secili = @($UI.TemizlikGrid.SelectedItems)
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikSecim.Text = if ($secili.Count) { ('{0} dosya seçildi · yaklaşık {1:N2} MB' -f $secili.Count,($bayt/1MB)) } else { 'Seçili dosya yok.' }
    $hazir = -not $script:Is -and -not $script:FarkliHesap
    $UI.BtnTemizlikTum.IsEnabled = [bool]($hazir -and $UI.TemizlikGrid.Items.Count -gt 0)
    $UI.BtnTemizlikSecimYok.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
    $UI.BtnTemizlikUygula.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
}

function Set-TemizlikTablosu($Sonuc) {
    $UI.TemizlikGrid.ItemsSource = @($Sonuc.Dosyalar)
    $UI.TemizlikGrid.UnselectAll()
    $bayt = ($Sonuc.Dosyalar | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikOzet.Text = ('{0} uygun dosya · yaklaşık {1:N2} MB' -f @($Sonuc.Dosyalar).Count,($bayt/1MB))
    if ($Sonuc.Kismi) { $UI.TemizlikOzet.Text += ' · Tarama kısmi; erişilemeyen veya sınır dışında kalan konumlar olabilir.' }
    Update-TemizlikSecim
}

function Start-TemizlikTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Adaylar taranıyor...'
    [void](Start-Is -Baslik 'Gelişmiş temizlik taraması' -Kod { $Sync.Sonuc = Find-TemizlikDosyalari } -Bitince { if ($Sync.Sonuc) { Set-TemizlikTablosu $Sync.Sonuc } })
}

function Start-SeciliTemizlik {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = @($UI.TemizlikGrid.SelectedItems)
    if (-not $secili.Count) { return }
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    if (-not (Confirm-Kutu -Tehlikeli ('{0} seçili geçici dosya (yaklaşık {1:N2} MB) KALICI olarak silinecek. Değişen veya kullanımda olan dosyalar atlanacak. Devam edilsin mi?' -f $secili.Count,($bayt/1MB)))) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Seçili dosyalar işleniyor...'
    [void](Start-Is -Baslik 'Gelişmiş temizlik uygulanıyor' -Parametre $secili -Kod {
        $sonuc = Remove-TemizlikDosyalari -Secilen $P
        $Sync.Sonuc = [pscustomobject]@{ Islem=$sonuc; Tarama=(Find-TemizlikDosyalari) }
    } -Bitince {
        if ($Sync.Sonuc) {
            Set-TemizlikTablosu $Sync.Sonuc.Tarama
            $r = $Sync.Sonuc.Islem
            Show-Kutu ('{0} dosya silindi, {1} atlandı. Silinen dosyaların toplam boyutu: {2:N2} MB.' -f $r.Silinen,$r.Atlanan,($r.Bayt/1MB))
        }
    })
}

function Get-SeciliArama {
    $s = $UI.AramaGrid.SelectedItem
    if (-not $s) { Show-Kutu 'Önce listeden bir satır seçin.' 'Warning'; return $null }
    return $s.Row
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
