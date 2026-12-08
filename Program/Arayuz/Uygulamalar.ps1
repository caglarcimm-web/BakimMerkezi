# ------------------------------------------------------------ Uygulamalar -------
$script:UygulamaTablosu = $null
$script:SonUygulamaTaramaTarihi = $null

function Set-UygulamaTablosu($Liste, [datetime]$Tarih = (Get-Date)) {
    $script:SonUygulamaTaramaTarihi = $Tarih   # gÃ¶sterilen liste hangi taramadan geldiyse onun tarihi
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Kurulu', 'Yeni', 'Tur', 'Id') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{e={ $_.Tur -ne 'Temel' }},Ad)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        $r['Sec'] = ($p.Tur -eq 'Temel')
        $r['Ad'] = "$($p.Ad)"; $r['Kurulu'] = "$($p.Kurulu)"; $r['Yeni'] = "$($p.Yeni)"
        $r['Tur'] = if ($p.Tur) { "$($p.Tur)" } else { 'Diğer' }
        $r['Id'] = "$($p.Id)"
        $t.Rows.Add($r)
    }
    $script:UygulamaTablosu = $t
    $UI.UygulamaGrid.ItemsSource = $t.DefaultView

    $temel = @($Liste | Where-Object { $_ -and $_.Tur -eq 'Temel' }).Count
    $toplam = $t.Rows.Count
    $turler = @()
    if ($temel) { $turler += "$temel temel" }
    if ($toplam -gt $temel) { $turler += "$($toplam - $temel) diğer" }
    $UI.UygulamaOzet.Text = if ($toplam -eq 0) { 'Taranan uygulamalarda yeni sürüm bulunmadı.' } else { "$toplam uygulamanın yeni sürümü var ($($turler -join ', '))." }
}

function Complete-UygulamaTarama($Sonuc) {
    if ($Sonuc.Durum -eq 'Tamam') {
        Set-UygulamaTablosu $Sonuc.Liste
    } else {
        $UI.UygulamaOzet.Text = switch ($Sonuc.Durum) {
            'WingetYok' { 'Uygulama güncelleme aracı (winget / Uygulama Yükleyicisi) bulunamadı. Microsoft Store''dan "Uygulama Yükleyicisi"ni güncelleyip tekrar deneyin.' }
            'Baglanti'  { 'Güncellemeler denetlenemedi. İnternet bağlantınızı kontrol edip yeniden tarayın.' }
            default    { 'Uygulama güncellemeleri denetlenemedi. Bağlantınızı ve Bakım sayfasındaki işlem kaydını kontrol edip yeniden deneyin.' }
        }
    }
    if ($script:SonUygulamaTaramaTarihi) {
        $tarih = $script:SonUygulamaTaramaTarihi.ToString('dd.MM.yyyy HH:mm')
        $UI.UygulamaOzet.Text += " Son başarılı tarama: $tarih."
    }
}

function Start-UygulamaTarama {
    if ($script:Is) { return }
    $UI.UygulamaOzet.Text = 'Uygulamalar taranıyor...'
    [void](Start-Is -Baslik 'Uygulamalar taranıyor' -Kod {
        $Sync.UygulamaTaramaSonucu = Get-UygulamaTaramaSonucu
    } -Bitince { Complete-UygulamaTarama $Sync.UygulamaTaramaSonucu })
}

function Start-SeciliGuncelleme {
    if ($script:Is) { return }
    if (-not $script:UygulamaTablosu) { Show-Kutu 'Önce "Tara" ile uygulamaları listeleyin.'; return }
    [void]$UI.UygulamaGrid.CommitEdit(); [void]$UI.UygulamaGrid.CommitEdit()
    $secili = @($script:UygulamaTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object { [pscustomobject]@{ Id = $_['Id']; Ad = $_['Ad'] } })
    if ($secili.Count -eq 0) { Show-Kutu 'Güncellenecek uygulama seçmediniz.' 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad)" }) -join "`n"
    if (-not (Confirm-Kutu "Şu uygulamalar güncellenecek:`n`n$adlar`n`nAçık olanları kapatmanız önerilir. Devam edilsin mi?")) { return }
    $UI.UygulamaOzet.Text = 'Seçilen uygulamalar güncelleniyor...'
    [void](Start-Is -Baslik 'Uygulamalar güncelleniyor' -Parametre $secili `
        -Kod {
            $Sync.Toplam = @($P).Count
            $Sync.Basarili = @(foreach ($p in $P) { if (Update-Uygulama -Id $p.Id -Ad $p.Ad) { $p.Ad } }).Count
            $Sync.UygulamaTaramaSonucu = Get-UygulamaTaramaSonucu
        } `
        -Bitince {
            Complete-UygulamaTarama $Sync.UygulamaTaramaSonucu
            $hatali = $Sync.Toplam - $Sync.Basarili
            if ($hatali -gt 0) { Show-Kutu "$($Sync.Basarili) / $($Sync.Toplam) uygulama güncellendi. $hatali uygulama güncellenemedi (program açık olabilir; kapatıp tekrar deneyin).`n`nAyrıntılar Bakım sayfasındaki işlem kaydında." 'Warning' }
            else { Show-Kutu "$($Sync.Toplam) uygulamanın tümü güncellendi." }
        })
}

$script:KuruluEnvanter = $null
function Update-KuruluSecim {
    $p=$UI.KuruluGrid.SelectedItem
    $hazir=-not $script:Is -and -not $script:FarkliHesap
    $UI.BtnKuruluKaldir.IsEnabled=[bool]($hazir -and $p -and $p.Yontem -in 'MSI','Store')
    $UI.BtnKuruluKalinti.IsEnabled=[bool]($hazir -and $p -and $p.Ad.Length -ge 3)
}

function Update-KuruluFiltre {
    if (-not $script:KuruluEnvanter) { return }
    $q=$UI.KuruluFiltre.Text.Trim()
    $liste=@($script:KuruluEnvanter.Liste | Where-Object { -not $q -or $_.Ad.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or $_.Yayinci.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0 })
    $UI.KuruluGrid.ItemsSource=$liste
    $UI.KuruluOzet.Text="$($liste.Count) / $(@($script:KuruluEnvanter.Liste).Count) uygulama"
    if ($script:KuruluEnvanter.Kismi) { $UI.KuruluOzet.Text += ' · Envanter kısmi; bazı kaynaklar okunamadı.' }
    Update-KuruluSecim
}

function Set-KuruluTablosu($Sonuc) {
    $script:KuruluEnvanter=$Sonuc
    Update-KuruluFiltre
}

function Start-KuruluTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.KuruluOzet.Text='Kurulu uygulamalar taranıyor...'
    [void](Start-Is -Baslik 'Kurulu uygulamalar taranıyor' -Kod { $Sync.Sonuc=Get-KuruluProgramlar } -Bitince { if ($Sync.Sonuc) { Set-KuruluTablosu $Sync.Sonuc } })
}

function Start-KuruluKalinti {
    if ($script:Is -or $script:FarkliHesap) { return }
    $p=$UI.KuruluGrid.SelectedItem
    if (-not $p -or $p.Ad.Length -lt 3) { return }
    $UI.AramaKutusu.Text=(($p.Ad -replace '[\*\?\[\]]',' ') -replace '\s+',' ').Trim()   # "Ad [x64]" gibi adlar aramada reddedilmesin
    $UI.MenuArac.IsChecked=$true
    $UI.AracSekmeKalinti.IsSelected=$true
    Start-ProgramArama
    $UI.AramaGrid.BringIntoView()
}

function Start-KuruluKaldir {
    if ($script:Is -or $script:FarkliHesap) { return }
    $p = $UI.KuruluGrid.SelectedItem
    if (-not $p -or $p.Yontem -notin 'MSI','Store') { return }
    $yayinci = if ($p.Yayinci) { $p.Yayinci } else { 'Bilinmiyor' }
    $surum = if ($p.Surum) { $p.Surum } else { 'Bilinmiyor' }
    $yontem = if ($p.Yontem -eq 'MSI') { 'Windows Installer (MSI, bilgisayar genelinde)' } else { 'Microsoft Store (yalnızca bu kullanıcı)' }
    $onay = "Uygulama: $($p.Ad)`nYayıncı: $yayinci`nSürüm: $surum`nKaldırma yöntemi: $yontem`n`nKaldırıcı uygulama verilerini de silebilir. Devam edilsin mi?"
    if (-not (Confirm-Kutu -Tehlikeli $onay)) { return }

    $UI.KuruluSonucPanel.Visibility = 'Collapsed'
    $UI.KuruluOzet.Text = "Kaldırılıyor: $($p.Ad)"
    [void](Start-Is -Baslik 'Uygulama kaldırılıyor' -Parametre $p -Kod {
        $sonuc = Remove-KuruluProgram $P
        $envanter = try { Get-KuruluProgramlar } catch { $null }
        $kalintilar = if ($sonuc.Durum -eq 'Tamam') {
            try { Find-KaldirmaKalintilari $sonuc.Uygulama } catch { [pscustomobject]@{ Liste=@(); Kismi=$true } }
        }
        $Sync.Sonuc = [pscustomobject]@{ Islem=$sonuc; Ad=$P.Ad; Envanter=$envanter; Kalintilar=$kalintilar }
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $r = $Sync.Sonuc
        if ($r.Envanter) { Set-KuruluTablosu $r.Envanter }
        else { $UI.KuruluOzet.Text = 'Kurulu uygulama listesi yenilenemedi. Tara / Yenile düğmesine basın.' }
        $durum = switch ($r.Islem.Durum) {
            'Tamam' { 'Kaldırıldığı doğrulandı' }
            'Iptal' { 'Kaldırma iptal edildi' }
            'YenidenBaslat' { 'Yeniden başlatma bekleniyor' }
            'KayitDuruyor' { 'Uygulama kaydı hâlâ var' }
            'Hata' { 'Kaldırma başarısız' }
            default { 'Kaldırma doğrulanamadı' }
        }
        $UI.KuruluSonucBaslik.Text = "$($r.Ad) · $durum"
        $UI.KuruluSonucNedeni.Text = $r.Islem.Neden
        if ($r.Islem.Durum -eq 'Tamam' -and $r.Islem.YenidenBaslat) {
            $UI.KuruluSonucNedeni.Text += ' Windows Installer yeniden başlatma istiyor.'
        }
        $adaylar = @($r.Kalintilar.Liste | Where-Object { $_ })
        $UI.KuruluKalintiGrid.ItemsSource = $adaylar
        $UI.KuruluKalintiGrid.Visibility = if ($adaylar.Count) { 'Visible' } else { 'Collapsed' }
        $UI.KuruluSonucKalinti.Visibility = if ($r.Kalintilar) { 'Visible' } else { 'Collapsed' }
        if ($r.Kalintilar) {
            $UI.KuruluSonucKalinti.Header = if ($adaylar.Count) { "Kalan dosya ve klasör adayları ($($adaylar.Count))" } else { 'Kalan dosya ve klasör incelemesi' }
            $UI.KuruluSonucKalinti.IsExpanded = $true
            $UI.KuruluKalintiOzet.Text = if ($r.Kalintilar.Kismi) {
                'Bazı konumlar taranamadı. Görünen adaylar incelenebilen konumlardan geliyor.'
            } elseif ($adaylar.Count) {
                'Bu konumlar inceleme amacıyla listelendi. Uptoday bu adayları otomatik silmedi.'
            } else { 'Kontrol edilen konumlarda kalıntı adayı bulunmadı.' }
        }
        $UI.KuruluSonucPanel.Visibility = 'Visible'
    })
}

# ------------------------------------------------------------ Sürücüler ---------
$script:SurucuTablosu = $null

function Set-SurucuUreticisi($Uretici) {
    $UI.SurucuUreticiMetni.Text = if (-not $Uretici) { 'Bilgisayar üreticisi doğrulanamadı; model uyumlu sürücüler için bilgisayarın ya da anakartın üreticisinin destek sayfasına bakın.' }
        elseif ($Uretici.Sanal) { 'Sanal makine: üretici sürücüsü gerekmez.' }
        else {
            $tur = if ($Uretici.Kaynak -eq 'Anakart') { 'Anakart' } else { 'Bilgisayar' }
            $arac = if ($Uretici.Arac) { $Uretici.Arac } else { 'üreticinin destek sayfası' }
            "$tur üreticisi: $("$($Uretici.Ad) $($Uretici.Model)".Trim()) · Model uyumlu sürücüler için: $arac"
        }
    $UI.BtnSurucuUretici.Tag = if ($Uretici) { $Uretici.Adres }
    $UI.BtnSurucuUretici.Visibility = if ($UI.BtnSurucuUretici.Tag) { 'Visible' } else { 'Collapsed' }
}

function Set-SurucuTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Uretici', 'Sinif', 'Tarih', 'MB', 'Id') { [void]$t.Columns.Add($k, [string]) }
    foreach ($s in @($Liste | Where-Object { $_ } | Sort-Object Uretici, Ad)) {
        $r = $t.NewRow()
        $r['Sec'] = $false   # sürücüler hiçbir zaman kendiliğinden seçilmez
        foreach ($k in 'Ad', 'Uretici', 'Sinif', 'Tarih', 'MB', 'Id') { $r[$k] = "$($s.$k)" }
        $t.Rows.Add($r)
    }
    $script:SurucuTablosu = $t
    $UI.SurucuGrid.ItemsSource = $t.DefaultView
    $UI.SurucuOzet.Text = if ($t.Rows.Count -eq 0) { 'Windows Update''te isteğe bağlı sürücü güncellemesi yok.' } else { "$($t.Rows.Count) isteğe bağlı sürücü bulundu. Kurmak istediklerinizi işaretleyin." }
}

function Start-SurucuTarama {
    if ($script:Is) { return }
    $UI.SurucuOzet.Text = 'Windows Update taranıyor (birkaç dakika sürebilir)...'
    [void](Start-Is -Baslik 'Sürücüler taranıyor' -Kod {
        $Sync.SurucuHatasi = $null; $Sync.SurucuListesi = $null
        try { $Sync.SurucuListesi = @(Get-IstegeBagliSuruculer) } catch { $Sync.SurucuHatasi = $_.Exception.Message }
    } -Bitince {
        if ($null -ne $Sync.SurucuListesi) { Set-SurucuTablosu $Sync.SurucuListesi }
        else { $UI.SurucuOzet.Text = "Sürücüler denetlenemedi: $($Sync.SurucuHatasi) İnternet bağlantınızı kontrol edip yeniden tarayın." }
    })
}

function Start-SurucuKurulumu {
    if ($script:Is) { return }
    if (-not $script:SurucuTablosu) { Show-Kutu 'Önce "Tara" ile sürücüleri listeleyin.'; return }
    [void]$UI.SurucuGrid.CommitEdit(); [void]$UI.SurucuGrid.CommitEdit()
    $secili = @($script:SurucuTablosu.Rows | Where-Object { $_['Sec'] -eq $true } | ForEach-Object { [pscustomobject]@{ Id = $_['Id']; Ad = $_['Ad'] } })
    if ($secili.Count -eq 0) { Show-Kutu 'Kurulacak sürücü seçmediniz.' 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad)" }) -join "`n"
    if (-not (Confirm-Kutu "Şu sürücüler kurulacak:`n`n$adlar`n`nÖnce geri yükleme noktası oluşturulur. Kurulum sırasında ekran kısa süre kararabilir ve yeniden başlatma gerekebilir. Devam edilsin mi?")) { return }
    $UI.SurucuOzet.Text = 'Seçilen sürücüler kuruluyor...'
    [void](Start-Is -Baslik 'Sürücüler kuruluyor' -Parametre $secili -Kod {
        $Sync.SurucuKurulum = $null; $Sync.SurucuListesi = $null
        $Sync.SurucuKurulum = Install-IstegeBagliSuruculer -Idler @($P | ForEach-Object { $_.Id })
        try { $Sync.SurucuListesi = @(Get-IstegeBagliSuruculer) } catch {}
    } -Bitince {
        $s = $Sync.SurucuKurulum
        if ($null -ne $Sync.SurucuListesi) { Set-SurucuTablosu $Sync.SurucuListesi } else { $UI.SurucuOzet.Text = 'Güncel liste için yeniden tarayın.' }
        if (-not $s) { return }
        $ek = if ($s.YenidenBaslat) { "`n`nSürücülerin etkinleşmesi için bilgisayarı yeniden başlatın." } else { '' }
        if ($s.Ertelendi) { Show-Kutu 'Sürücü kurulumu ertelendi. Nedeni Bakım sayfasındaki işlem kaydında.' 'Warning' }
        elseif ($s.Kurulan -lt $s.Toplam) { Show-Kutu "$($s.Kurulan) / $($s.Toplam) sürücü kuruldu. Ayrıntılar Bakım sayfasındaki işlem kaydında.$ek" 'Warning' }
        else { Show-Kutu "$($s.Toplam) sürücünün tümü kuruldu.$ek" }
    })
}

$UI.BtnSurucuTara.Add_Click({ Invoke-Guvenli { Start-SurucuTarama } })
$UI.BtnSurucuKur.Add_Click({ Invoke-Guvenli { Start-SurucuKurulumu } })
$UI.BtnSurucuUretici.Add_Click({ Invoke-Guvenli { if ($UI.BtnSurucuUretici.Tag) { Open-Adres "$($UI.BtnSurucuUretici.Tag)" } } })
