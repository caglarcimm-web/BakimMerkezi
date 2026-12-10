$script:UygulamaTekrarAdaylari = @()
# ------------------------------------------------------------ Uygulamalar -------
$script:UygulamaTablosu = $null
$script:SonUygulamaTaramaTarihi = $null

$script:UygulamaTaramaGuncel = $false

function Set-UygulamaTablosu($Liste, [datetime]$Tarih = (Get-Date), [switch]$Secimsiz) {
    $script:UygulamaTaramaGuncel = $true
    $script:SonUygulamaTaramaTarihi = $Tarih   # gÃ¶sterilen liste hangi taramadan geldiyse onun tarihi
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Kurulu', 'Yeni', 'Tur', 'Id', 'Kaynak') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{e={ $_.Tur -ne 'Temel' }},Ad)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        $r['Sec'] = (-not $Secimsiz -and $p.Tur -eq 'Temel')
        $r['Ad'] = "$($p.Ad)"; $r['Kurulu'] = "$($p.Kurulu)"; $r['Yeni'] = "$($p.Yeni)"
        $r['Tur'] = if ($p.Tur) { "$($p.Tur)" } else { 'Diğer' }
        $r['Id'] = "$($p.Id)"
        $r['Kaynak'] = "$($p.Kaynak)"
        $t.Rows.Add($r)
    }
    $script:UygulamaTablosu = $t
    $UI.UygulamaGrid.ItemsSource = $t.DefaultView

    Update-UygulamaTekrar
    $temel = @($Liste | Where-Object { $_ -and $_.Tur -eq 'Temel' }).Count
    $toplam = $t.Rows.Count
    $turler = @()
    if ($temel) { $turler += "$temel temel" }
    if ($toplam -gt $temel) { $turler += "$($toplam - $temel) diğer" }
    $UI.UygulamaOzet.Text = if ($toplam -eq 0) { 'Taranan uygulamalarda yeni sürüm bulunmadı.' } else { "$toplam uygulamanın yeni sürümü var ($($turler -join ', '))." }
}

function Get-UygulamaTekrarSatirlari {
    if (-not $script:UygulamaTaramaGuncel -or -not $script:UygulamaTablosu) { return }
    foreach ($satir in $script:UygulamaTablosu.Rows) {
        if ($script:UygulamaTekrarAdaylari | Where-Object {
            $_.Id -eq $satir['Id'] -and $_.Kaynak -eq $satir['Kaynak'] -and
            $_.Kurulu -eq $satir['Kurulu'] -and $_.Yeni -eq $satir['Yeni']
        }) { $satir }
    }
}

function Update-UygulamaTekrar {
    $UI.BtnUygulamaTekrar.Visibility = if (-not $script:Is -and @(Get-UygulamaTekrarSatirlari).Count) { 'Visible' } else { 'Collapsed' }
}

function Select-UygulamaTekrar {
    if ($script:Is) { return }
    $satirlar = @(Get-UygulamaTekrarSatirlari)
    if (-not $satirlar.Count) { return }
    [void]$UI.UygulamaGrid.CommitEdit()
    foreach ($satir in $script:UygulamaTablosu.Rows) { $satir['Sec'] = ($satir -in $satirlar) }
    $UI.UygulamaOzet.Text = "$($satirlar.Count) güncelleme yeniden denemek üzere seçildi. Sürümleri gözden geçirip Önizle ve güncelle düğmesine basın."
}

function Complete-UygulamaTarama($Sonuc, [switch]$Secimsiz) {
    if ($Sonuc.Durum -eq 'Tamam') {
        Set-UygulamaTablosu $Sonuc.Liste -Secimsiz:$Secimsiz
    } else {
        $script:UygulamaTaramaGuncel = $false
        Update-UygulamaTekrar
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
    $script:UygulamaTaramaGuncel = $false
    Update-UygulamaTekrar
    $UI.UygulamaOzet.Text = 'Uygulamalar taranıyor...'
    [void](Start-Is -Baslik 'Uygulamalar taranıyor' -Kod {
        $Sync.UygulamaTaramaSonucu = Get-UygulamaTaramaSonucu
    } -Bitince { Complete-UygulamaTarama $Sync.UygulamaTaramaSonucu })
}

function Start-SeciliGuncelleme {
    if ($script:Is) { return }
    if (-not $script:UygulamaTablosu -or -not $script:UygulamaTaramaGuncel) { Show-Kutu 'Uygulanabilir sürümleri doğrulamak için önce yeniden tarayın.'; return }
    [void]$UI.UygulamaGrid.CommitEdit(); [void]$UI.UygulamaGrid.CommitEdit()
    $secili = @($script:UygulamaTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object {
                    [pscustomobject]@{ Id=$_['Id']; Ad=$_['Ad']; Kurulu=$_['Kurulu']; Yeni=$_['Yeni']; Kaynak=$_['Kaynak'] }
                })
    if ($secili.Count -eq 0) { Show-Kutu 'Güncellenecek uygulama seçmediniz.' 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad) · $($_.Kurulu) → $($_.Yeni) · $($_.Kaynak)" }) -join "`n"
    if (-not (Confirm-Kutu "Seçilen $($secili.Count) güncelleme:`n`n$adlar`n`nUygulamadan önce paket ve sürümler yeniden doğrulanır. Devam edilsin mi?")) { return }
    $script:UygulamaTaramaGuncel = $false
    Update-UygulamaTekrar
    $UI.UygulamaSonucPanel.Visibility = 'Collapsed'
    $UI.UygulamaOzet.Text = 'Seçilen uygulamalar güncelleniyor...'
    [void](Start-Is -Baslik 'Uygulamalar güncelleniyor' -Parametre $secili -Kod {
        $baslangic = [DateTime]::UtcNow
        $sonuclar = @(Invoke-SeciliUygulamaGuncellemeleri -Secilenler $P)
        Save-UptodayUygulamaSonuclari -Baslangic $baslangic -Sonuclar $sonuclar
        $tarama = try { Get-UygulamaTaramaSonucu } catch { [pscustomobject]@{ Durum='Denetlenemedi'; Liste=@() } }
        $Sync.Sonuc = [pscustomobject]@{ Sonuclar=$sonuclar; Tarama=$tarama }
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $sonuclar = $Sync.Sonuc.Sonuclar
        $script:UygulamaTekrarAdaylari = @($sonuclar | Where-Object YenidenDenenebilir)
        Complete-UygulamaTarama $Sync.Sonuc.Tarama -Secimsiz
        $guncellenen = @($sonuclar | Where-Object Durum -eq 'Güncellendi').Count
        $basarisiz = @($sonuclar | Where-Object Durum -eq 'Başarısız').Count
        $belirsiz = @($sonuclar | Where-Object Durum -eq 'Doğrulanamadı').Count
        $atlanan = $sonuclar.Count - $guncellenen - $basarisiz - $belirsiz
        $UI.UygulamaSonucOzet.Text = "$guncellenen güncellendi · $atlanan atlandı · $basarisiz başarısız"
        if ($belirsiz) { $UI.UygulamaSonucOzet.Text += " · $belirsiz doğrulanamadı" }
        $UI.UygulamaSonucMetni.Text = @(
            foreach ($s in $sonuclar) {
                "$($s.Ad) · $($s.Kurulu) → $($s.Yeni) · $($s.Durum)"
                "  $($s.Neden)"
                if ($s.YenidenDenenebilir) { '  Aynı sürüm güncel taramada görünüyorsa yeniden denenebilir.' }
                ''
            }
        ) -join "`n"
        $UI.UygulamaSonucAyrinti.IsExpanded = $true
        $UI.UygulamaSonucPanel.Visibility = 'Visible'
    })
}

# ------------------------------------------------------------ Sürücüler ---------
$script:SurucuTablosu = $null
$script:SurucuTaramaGuncel = $false

function Set-SurucuUreticisi($Uretici, $Araclar) {
    $UI.SurucuUreticiMetni.Text = if (-not $Uretici) { 'Bilgisayar üreticisi doğrulanamadı; model uyumlu sürücüler için bilgisayarın ya da anakartın üreticisinin destek sayfasına bakın.' }
        elseif ($Uretici.Sanal) { 'Sanal makine: üretici sürücüsü gerekmez.' }
        else {
            $tur = if ($Uretici.Kaynak -eq 'Anakart') { 'Anakart' } else { 'Bilgisayar' }
            $arac = if ($Uretici.Arac) { $Uretici.Arac } else { 'üreticinin destek sayfası' }
            "$tur üreticisi: $("$($Uretici.Ad) $($Uretici.Model)".Trim()) · Model uyumlu sürücüler için: $arac"
        }
    $dugme = $UI.BtnSurucuUretici
    $menu = [Windows.Controls.ContextMenu]::new()
    $menu.PlacementTarget = $dugme
    $menu.Placement = 'Bottom'
    if ($Uretici.Adres) {
        $Araclar = @($Araclar) + @([pscustomobject]@{ Ad="$($Uretici.Ad) · Model desteği"; Hedef=$Uretici.Adres })
    }
    foreach ($arac in $Araclar) {
        if (-not $arac.Hedef) { continue }
        $oge = [Windows.Controls.MenuItem]::new()
        $oge.Header = $arac.Ad
        $oge.Tag = $arac.Hedef
        $oge.Add_Click({
            $hedef = $this.Tag
            Invoke-Guvenli { Open-Adres $hedef }
        })
        [void]$menu.Items.Add($oge)
    }
    $dugme.ContextMenu = $menu
    $dugme.Visibility = if ($menu.Items.Count) { 'Visible' } else { 'Collapsed' }
}

function Set-SurucuTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Uretici', 'Yayinci', 'Aygit', 'Kurulu', 'Yeni', 'Sinif', 'Tarih', 'MB', 'Id', 'Revizyon', 'AygitId', 'Karsilastirma', 'PaketTuru') { [void]$t.Columns.Add($k, [string]) }
    foreach ($s in @($Liste | Where-Object { $_ } | Sort-Object Uretici, Ad)) {
        $r = $t.NewRow()
        $r['Sec'] = $false   # sürücüler hiçbir zaman kendiliğinden seçilmez
        foreach ($k in 'Ad', 'Uretici', 'Yayinci', 'Aygit', 'Kurulu', 'Yeni', 'Sinif', 'Tarih', 'MB', 'Id', 'Revizyon', 'AygitId', 'Karsilastirma', 'PaketTuru') { $r[$k] = "$($s.$k)" }
        $t.Rows.Add($r)
    }
    $script:SurucuTablosu = $t
    $script:SurucuTaramaGuncel = $true
    $UI.SurucuGrid.ItemsSource = $t.DefaultView
    $UI.SurucuOzet.Text = if ($t.Rows.Count -eq 0) { 'Windows Update''te uygulanabilir sürücü paketi yok.' } else { "$($t.Rows.Count) sürücü paketi bulundu. Kurmak istediklerinizi işaretleyin." }
}

function Start-SurucuTarama {
    if ($script:Is) { return }
    $script:SurucuTaramaGuncel = $false
    $UI.SurucuOzet.Text = 'Windows Update taranıyor (birkaç dakika sürebilir)...'
    [void](Start-Is -Baslik 'Sürücüler taranıyor' -Kod {
        $Sync.SurucuHatasi = $null; $Sync.SurucuListesi = $null
        $baslangic = [DateTime]::UtcNow
        try { $Sync.SurucuListesi = @(Get-IstegeBagliSuruculer) } catch { $Sync.SurucuHatasi = $_.Exception.Message }
        $paketler = @(foreach ($s in $Sync.SurucuListesi) {
            [pscustomobject]@{ Ad=$s.Ad; Kurulu=$s.Kurulu; Yeni=$s.Yeni; Durum='Güncelleme adayı'; Neden=$s.Karsilastirma }
        })
        $durum = if ($Sync.SurucuHatasi) { 'Doğrulanamadı' }
            elseif ($paketler.Count) { 'Güncelleme bulundu' } else { 'Bu kapsamda güncelleme bulunmadı' }
        Save-UptodayGuncellemeKaydi -Kaynak Suruculer -Tarama -Baslangic $baslangic -Paketler $paketler -Durum $durum -Neden $Sync.SurucuHatasi -Kapsam 'Windows Update sürücü kataloğu'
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
            AygitId=$_['AygitId']; PaketTuru=$_['PaketTuru']; Karsilastirma=$_['Karsilastirma']
            Yayinci=$_['Yayinci']; Kurulu=$_['Kurulu']; Yeni=$_['Yeni']; Tarih=$_['Tarih']; MB=$_['MB']
        }
    })
    if ($secili.Count -eq 0) { Show-Kutu 'Kurulacak sürücü seçmediniz.' 'Warning'; return }

    $cakisma = $secili | Where-Object AygitId | Group-Object AygitId | Where-Object Count -gt 1
    if ($cakisma) {
        Show-Kutu 'Aynı aygıt için birden fazla paket seçtiniz. Her aygıt için bir paket seçin.' 'Warning'
        return
    }
    $onizleme = @(foreach ($s in $secili) {
        "• $($s.Ad)"
        $aygit = if ($s.Aygit) { $s.Aygit } else { 'Doğrulanamadı' }
        $yayinci = if ($s.Yayinci) { $s.Yayinci } elseif ($s.Uretici) { $s.Uretici } else { 'Doğrulanamadı' }
        "  Aygıt: $aygit · Yayıncı/üretici: $yayinci"
        "  Kurulu sürüm: $($s.Kurulu) · Başlıktaki paket sürümü: $($s.Yeni)"
        if ($s.PaketTuru) { "  Paket: $($s.PaketTuru)" }
        if ($s.Karsilastirma) { "  $($s.Karsilastirma)" }
        if ($s.Tarih) { "  Sürücü tarihi: $($s.Tarih) · $($s.MB) MB" }
    }) -join "`n"
    $onay = "Windows Update üzerinden $($secili.Count) sürücü paketi seçildi.`n`n$onizleme`n`nKurulumdan önce paketler yeniden doğrulanır ve geri yükleme noktası oluşturulmaya çalışılır. Ekran kısa süre kararabilir veya yeniden başlatma gerekebilir. Devam edilsin mi?"
    if (-not (Confirm-Kutu $onay)) { return }

    $script:SurucuTaramaGuncel = $false
    $UI.SurucuSonucPanel.Visibility = 'Collapsed'
    $UI.SurucuOzet.Text = 'Seçilen sürücüler doğrulanıyor ve kuruluyor...'
    [void](Start-Is -Baslik 'Sürücüler kuruluyor' -Parametre $secili -Kod {
        $baslangic = [DateTime]::UtcNow
        $kurulum = Install-IstegeBagliSuruculer -Secilenler $P
        Save-UptodayGuncellemeKaydi -Kaynak Suruculer -Baslangic $baslangic -Paketler @($kurulum.Sonuclar) -YenidenBaslat:([bool]$kurulum.YenidenBaslat)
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
$UI.BtnSurucuUretici.Add_Click({ Invoke-Guvenli { $UI.BtnSurucuUretici.ContextMenu.IsOpen = $true } })
