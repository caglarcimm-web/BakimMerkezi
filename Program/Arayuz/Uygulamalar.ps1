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
    $p=$UI.KuruluGrid.SelectedItem
    if (-not $p -or $p.Yontem -notin 'MSI','Store') { return }
    if (-not (Confirm-Kutu -Tehlikeli "'$($p.Ad)' kaldırılacak. Uygulama verileri de kaybolabilir. İşlem geri alınamayabilir. Devam edilsin mi?")) { return }
    $UI.KuruluOzet.Text="Kaldırılıyor: $($p.Ad)"
    [void](Start-Is -Baslik 'Uygulama kaldırılıyor' -Parametre $p -Kod {
        $durum=Remove-KuruluProgram $P
        $envanter=Get-KuruluProgramlar
        $kalintilar=@(); $kalintiHata=$false
        if ($durum -eq 'Tamam' -and $P.Ad.Length -ge 3) {
            try { $kalintilar=@(Find-ProgramKalinti -Aranan $P.Ad) }
            catch { $kalintiHata=$true }
        }
        $Sync.Sonuc=[pscustomobject]@{Durum=$durum;Envanter=$envanter;Kalintilar=$kalintilar;Ad=$P.Ad;KalintiHata=$kalintiHata}
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $r=$Sync.Sonuc
        Set-KuruluTablosu $r.Envanter
        if ($r.Durum -eq 'Tamam') {
            $script:SonArama=$r.Ad; $script:SonTaramaTuru='Arama'; $UI.AramaKutusu.Text=$r.Ad
            $UI.MenuArac.IsChecked=$true
            $UI.AracSekmeKalinti.IsSelected=$true
            Set-AramaTablosu $r.Kalintilar
            $UI.AramaGrid.BringIntoView()
            if ($r.KalintiHata) { Show-Kutu "Uygulama kaldırıldı ancak kalıntı taraması tamamlanamadı. Yeniden tarayabilirsiniz." 'Warning' }
            else { Show-Kutu "Uygulama kaldırıldı. Kalıntı incelemesi tamamlandı; hiçbir kalıntı otomatik silinmedi." }
        } elseif ($r.Durum -eq 'Iptal') { Show-Kutu 'Kaldırma iptal edildi.' }
        else { Show-Kutu "Kaldırma doğrulanamadı ($($r.Durum)). Listeyi yenileyip kontrol edin." 'Warning' }
    })
}

# ------------------------------------------------------------ Sürücüler ---------
$script:SurucuTablosu = $null
$script:SurucuTaramaGuncel = $false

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
    foreach ($k in 'Ad', 'Uretici', 'Yayinci', 'Aygit', 'Kurulu', 'Yeni', 'Sinif', 'Tarih', 'MB', 'Id', 'Revizyon') { [void]$t.Columns.Add($k, [string]) }
    foreach ($s in @($Liste | Where-Object { $_ } | Sort-Object Uretici, Ad)) {
        $r = $t.NewRow()
        $r['Sec'] = $false   # sürücüler hiçbir zaman kendiliğinden seçilmez
        foreach ($k in 'Ad', 'Uretici', 'Yayinci', 'Aygit', 'Kurulu', 'Yeni', 'Sinif', 'Tarih', 'MB', 'Id', 'Revizyon') { $r[$k] = "$($s.$k)" }
        $t.Rows.Add($r)
    }
    $script:SurucuTablosu = $t
    $script:SurucuTaramaGuncel = $true
    $UI.SurucuGrid.ItemsSource = $t.DefaultView
    $UI.SurucuOzet.Text = if ($t.Rows.Count -eq 0) { 'Windows Update''te isteğe bağlı sürücü güncellemesi yok.' } else { "$($t.Rows.Count) isteğe bağlı sürücü bulundu. Kurmak istediklerinizi işaretleyin." }
}

function Start-SurucuTarama {
    if ($script:Is) { return }
    $script:SurucuTaramaGuncel = $false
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
    if (-not $script:SurucuTablosu -or -not $script:SurucuTaramaGuncel) { Show-Kutu 'Geçerli sürücü adaylarını görmek için önce "Tara" düğmesine basın.'; return }
    [void]$UI.SurucuGrid.CommitEdit(); [void]$UI.SurucuGrid.CommitEdit()
    $secili = @($script:SurucuTablosu.Rows | Where-Object { $_['Sec'] -eq $true } | ForEach-Object {
        [pscustomobject]@{
            Id=$_['Id']; Revizyon=[int]$_['Revizyon']; Ad=$_['Ad']; Aygit=$_['Aygit']; Uretici=$_['Uretici']
            Yayinci=$_['Yayinci']; Kurulu=$_['Kurulu']; Yeni=$_['Yeni']; Tarih=$_['Tarih']; MB=$_['MB']
        }
    })
    if ($secili.Count -eq 0) { Show-Kutu 'Kurulacak sürücü seçmediniz.' 'Warning'; return }

    $onizleme = @(foreach ($s in $secili) {
        "• $($s.Ad)"
        $aygit = if ($s.Aygit) { $s.Aygit } else { 'Doğrulanamadı' }
        $yayinci = if ($s.Yayinci) { $s.Yayinci } elseif ($s.Uretici) { $s.Uretici } else { 'Doğrulanamadı' }
        "  Aygıt: $aygit · Yayıncı/üretici: $yayinci"
        "  Kurulu sürüm: $($s.Kurulu) · Başlıktaki paket sürümü: $($s.Yeni)"
        if ($s.Tarih) { "  Sürücü tarihi: $($s.Tarih) · $($s.MB) MB" }
    }) -join "`n"
    $onay = "Windows Update üzerinden $($secili.Count) isteğe bağlı paket seçildi.`n`n$onizleme`n`nKurulumdan önce paketler yeniden doğrulanır ve geri yükleme noktası oluşturulmaya çalışılır. Ekran kısa süre kararabilir veya yeniden başlatma gerekebilir. Devam edilsin mi?"
    if (-not (Confirm-Kutu $onay)) { return }

    $script:SurucuTaramaGuncel = $false
    $UI.SurucuSonucPanel.Visibility = 'Collapsed'
    $UI.SurucuOzet.Text = 'Seçilen sürücüler doğrulanıyor ve kuruluyor...'
    [void](Start-Is -Baslik 'Sürücüler kuruluyor' -Parametre $secili -Kod {
        $kurulum = Install-IstegeBagliSuruculer -Secilenler $P
        $tarama = $null
        # Yeniden başlatma bekleniyorsa veya durum belirsizse listeyi bir sonraki taramada yenile.
        if ($null -ne $kurulum.YenidenBaslat -and -not $kurulum.YenidenBaslat) {
            try { $tarama = [pscustomobject]@{ Liste=@(Get-IstegeBagliSuruculer) } } catch {}
        }
        $Sync.Sonuc = [pscustomobject]@{ Kurulum=$kurulum; Tarama=$tarama }
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $s = $Sync.Sonuc.Kurulum
        if ($Sync.Sonuc.Tarama) { Set-SurucuTablosu $Sync.Sonuc.Tarama.Liste }
        elseif ($s.YenidenBaslat) { $UI.SurucuOzet.Text = 'Güncel liste için bilgisayarı yeniden başlattıktan sonra tarayın.' }
        else { $UI.SurucuOzet.Text = 'Güncel liste için yeniden tarayın.' }

        $kurulan = @($s.Sonuclar | Where-Object Durum -eq 'Kuruldu').Count
        $atlanan = @($s.Sonuclar | Where-Object Durum -eq 'Atlandı').Count
        $basarisiz = @($s.Sonuclar | Where-Object Durum -eq 'Başarısız').Count
        $diger = $s.Sonuclar.Count - $kurulan - $atlanan - $basarisiz
        $UI.SurucuSonucOzet.Text = "$kurulan kuruldu · $atlanan atlandı · $basarisiz başarısız"
        if ($diger) { $UI.SurucuSonucOzet.Text += " · $diger uyarılı veya doğrulanamadı" }
        $UI.SurucuYenidenBaslat.Text = if ($null -eq $s.YenidenBaslat) { 'Yeniden başlatma gereksinimi doğrulanamadı.' }
        elseif ($s.YenidenBaslat) { 'Yeniden başlatma gerekiyor. Açık çalışmalarınızı kaydedin.' }
        else { 'Yeniden başlatma gerekmiyor.' }
        $UI.SurucuSonucMetni.Text = @(foreach ($satir in $s.Sonuclar) {
            "$($satir.Ad) · $($satir.Durum)"
            "  $($satir.Neden)"
            if ($satir.YenidenBaslat) { '  Bu paket yeniden başlatma gerektiriyor.' }
            ''
        }) -join "`n"
        $UI.SurucuSonucAyrinti.IsExpanded = $true
        $UI.SurucuSonucPanel.Visibility = 'Visible'
    })
}

$UI.BtnSurucuTara.Add_Click({ Invoke-Guvenli { Start-SurucuTarama } })
$UI.BtnSurucuKur.Add_Click({ Invoke-Guvenli { Start-SurucuKurulumu } })
$UI.BtnSurucuUretici.Add_Click({ Invoke-Guvenli { if ($UI.BtnSurucuUretici.Tag) { Open-Adres "$($UI.BtnSurucuUretici.Tag)" } } })
