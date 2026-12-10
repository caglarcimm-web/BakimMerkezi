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
        $r['Tur'] = switch ($p.Tur) {
            'Temel' { Get-UptodayText $_ 'Essential' }
            { -not $_ -or $_ -eq 'Diğer' } { Get-UptodayText 'Diğer' 'Other' }
            default { $_ }
        }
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
    if ($temel) { $turler += (Get-UptodayText "$temel temel" "$temel essential") }
    if ($toplam -gt $temel) { $turler += (Get-UptodayText "$($toplam - $temel) diğer" "$($toplam - $temel) other") }
    $UI.UygulamaOzet.Text = if ($toplam -eq 0) { (Get-UptodayText 'Taranan uygulamalarda yeni sürüm bulunmadı.' 'No updates were found for the apps scanned.') } else { (Get-UptodayText "$toplam uygulamanın yeni sürümü var ($($turler -join ', '))." "Updates available for $toplam apps ($($turler -join ', ')).") }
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
    $UI.UygulamaOzet.Text = (Get-UptodayText "$($satirlar.Count) güncelleme yeniden denemek üzere seçildi. Sürümleri gözden geçirip Önizle ve güncelle düğmesine basın." "$($satirlar.Count) updates selected for retry. Review the versions and select Preview and update.")
}

function Complete-UygulamaTarama($Sonuc, [switch]$Secimsiz) {
    if ($Sonuc.Durum -eq 'Tamam') {
        Set-UygulamaTablosu $Sonuc.Liste -Secimsiz:$Secimsiz
    } else {
        $script:UygulamaTaramaGuncel = $false
        Update-UygulamaTekrar
        $UI.UygulamaOzet.Text = switch ($Sonuc.Durum) {
            'WingetYok' { (Get-UptodayText 'Uygulama güncelleme aracı (winget / Uygulama Yükleyicisi) bulunamadı. Microsoft Store''dan "Uygulama Yükleyicisi"ni güncelleyip tekrar deneyin.' 'The app update tool (WinGet / App Installer) was not found. Update App Installer in the Microsoft Store and try again.') }
            'Baglanti'  { (Get-UptodayText 'Güncellemeler denetlenemedi. İnternet bağlantınızı kontrol edip yeniden tarayın.' 'Updates could not be checked. Check your internet connection and scan again.') }
            default    { (Get-UptodayText 'Uygulama güncellemeleri denetlenemedi. Bağlantınızı ve Bakım sayfasındaki işlem kaydını kontrol edip yeniden deneyin.' 'App updates could not be checked. Check your connection and the activity log on the Maintenance page, then try again.') }
        }
    }
    if ($script:SonUygulamaTaramaTarihi) {
        $tarih = $script:SonUygulamaTaramaTarihi.ToString('dd.MM.yyyy HH:mm')
        $UI.UygulamaOzet.Text += (Get-UptodayText " Son başarılı tarama: $tarih." " Last successful scan: $tarih.")
    }
}

function Start-UygulamaTarama {
    if ($script:Is) { return }
    $script:UygulamaTaramaGuncel = $false
    Update-UygulamaTekrar
    $UI.UygulamaOzet.Text = (Get-UptodayText 'Uygulamalar taranıyor...' 'Scanning apps...')
    [void](Start-Is -Baslik 'Uygulamalar taranıyor' -Kod {
        $Sync.UygulamaTaramaSonucu = Get-UygulamaTaramaSonucu
    } -Bitince { Complete-UygulamaTarama $Sync.UygulamaTaramaSonucu })
}

function Start-SeciliGuncelleme {
    if ($script:Is) { return }
    if (-not $script:UygulamaTablosu -or -not $script:UygulamaTaramaGuncel) { Show-Kutu (Get-UptodayText 'Uygulanabilir sürümleri doğrulamak için önce yeniden tarayın.' 'Scan again to verify which versions are available.'); return }
    [void]$UI.UygulamaGrid.CommitEdit(); [void]$UI.UygulamaGrid.CommitEdit()
    $secili = @($script:UygulamaTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object {
                    [pscustomobject]@{ Id=$_['Id']; Ad=$_['Ad']; Kurulu=$_['Kurulu']; Yeni=$_['Yeni']; Kaynak=$_['Kaynak'] }
                })
    if ($secili.Count -eq 0) { Show-Kutu (Get-UptodayText 'Güncellenecek uygulama seçmediniz.' 'Select at least one app to update.') 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad) · $($_.Kurulu) → $($_.Yeni) · $($_.Kaynak)" }) -join "`n"
    if (-not (Confirm-Kutu (Get-UptodayText "Seçilen $($secili.Count) güncelleme:`n`n$adlar`n`nUygulamadan önce paket ve sürümler yeniden doğrulanır. Devam edilsin mi?" "$($secili.Count) selected updates:`n`n$adlar`n`nPackages and versions will be checked again before installation. Continue?"))) { return }
    $script:UygulamaTaramaGuncel = $false
    Update-UygulamaTekrar
    $UI.UygulamaSonucPanel.Visibility = 'Collapsed'
    $UI.UygulamaOzet.Text = (Get-UptodayText 'Seçilen uygulamalar güncelleniyor...' 'Updating the selected apps...')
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
        $UI.UygulamaSonucOzet.Text = (Get-UptodayText "$guncellenen güncellendi · $atlanan atlandı · $basarisiz başarısız" "$guncellenen updated · $atlanan skipped · $basarisiz failed")
        if ($belirsiz) { $UI.UygulamaSonucOzet.Text += (Get-UptodayText " · $belirsiz doğrulanamadı" " · $belirsiz unverified") }
        $UI.UygulamaSonucMetni.Text = @(
            foreach ($s in $sonuclar) {
                "$($s.Ad) · $($s.Kurulu) → $($s.Yeni) · $(Get-UptodayUiStatus $s.Durum)"
                "  $(Get-UptodayUiStatus $s.Neden)"
                if ($s.YenidenDenenebilir) { (Get-UptodayText '  Aynı sürüm güncel taramada görünüyorsa yeniden denenebilir.' '  Retry is available if the same version is in the latest scan.') }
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
    $UI.SurucuUreticiMetni.Text = if (-not $Uretici) { (Get-UptodayText 'Bilgisayar üreticisi doğrulanamadı; model uyumlu sürücüler için bilgisayarın ya da anakartın üreticisinin destek sayfasına bakın.' 'The manufacturer could not be verified. Check your PC or motherboard manufacturer''s support page for compatible drivers.') }
        elseif ($Uretici.Sanal) { (Get-UptodayText 'Sanal makine: üretici sürücüsü gerekmez.' 'Virtual machine: no manufacturer drivers needed.') }
        else {
            $tur = if ($Uretici.Kaynak -eq 'Anakart') { Get-UptodayText 'Anakart' 'Motherboard' } else { (Get-UptodayText 'Bilgisayar' 'PC') }
            $arac = if ($Uretici.Arac) { $Uretici.Arac } else { (Get-UptodayText 'üreticinin destek sayfası' 'manufacturer support site') }
            (Get-UptodayText "$tur üreticisi: $("$($Uretici.Ad) $($Uretici.Model)".Trim()) · Model uyumlu sürücüler için: $arac" "$tur manufacturer: $("$($Uretici.Ad) $($Uretici.Model)".Trim()) · Compatible drivers: $arac")
        }
    $dugme = $UI.BtnSurucuUretici
    $menu = [Windows.Controls.ContextMenu]::new()
    $menu.PlacementTarget = $dugme
    $menu.Placement = 'Bottom'
    if ($Uretici.Adres) {
        $Araclar = @($Araclar) + @([pscustomobject]@{ Ad=(Get-UptodayText "$($Uretici.Ad) · Model desteği" "$($Uretici.Ad) · Model support"); Hedef=$Uretici.Adres })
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
    $UI.SurucuOzet.Text = if ($t.Rows.Count -eq 0) { (Get-UptodayText 'Windows Update''te uygulanabilir sürücü paketi yok.' 'Windows Update has no applicable driver packages.') } else { (Get-UptodayText "$($t.Rows.Count) sürücü paketi bulundu. Kurmak istediklerinizi işaretleyin." "$($t.Rows.Count) driver packages found. Select the ones you want to install.") }
}

function Start-SurucuTarama {
    if ($script:Is) { return }
    $script:SurucuTaramaGuncel = $false
    $UI.SurucuOzet.Text = (Get-UptodayText 'Windows Update taranıyor (birkaç dakika sürebilir)...' 'Scanning Windows Update. This may take a few minutes.')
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
        else { $UI.SurucuOzet.Text = (Get-UptodayText "Sürücüler denetlenemedi: $($Sync.SurucuHatasi) İnternet bağlantınızı kontrol edip yeniden tarayın." "Drivers could not be checked: $($Sync.SurucuHatasi) Check your internet connection and scan again.") }
    })
}

function Start-SurucuKurulumu {
    if ($script:Is) { return }
    if (-not $script:SurucuTablosu -or -not $script:SurucuTaramaGuncel) { Show-Kutu (Get-UptodayText 'Geçerli sürücü adaylarını görmek için önce "Tara" düğmesine basın.' 'Select Scan to find applicable drivers first.'); return }
    [void]$UI.SurucuGrid.CommitEdit(); [void]$UI.SurucuGrid.CommitEdit()
    $secili = @($script:SurucuTablosu.Rows | Where-Object { $_['Sec'] -eq $true } | ForEach-Object {
        [pscustomobject]@{
            Id=$_['Id']; Revizyon=[int]$_['Revizyon']; Ad=$_['Ad']; Aygit=$_['Aygit']; Uretici=$_['Uretici']
            AygitId=$_['AygitId']; PaketTuru=$_['PaketTuru']; Karsilastirma=$_['Karsilastirma']
            Yayinci=$_['Yayinci']; Kurulu=$_['Kurulu']; Yeni=$_['Yeni']; Tarih=$_['Tarih']; MB=$_['MB']
        }
    })
    if ($secili.Count -eq 0) { Show-Kutu (Get-UptodayText 'Kurulacak sürücü seçmediniz.' 'Select at least one driver to install.') 'Warning'; return }

    $cakisma = $secili | Where-Object AygitId | Group-Object AygitId | Where-Object Count -gt 1
    if ($cakisma) {
        Show-Kutu (Get-UptodayText 'Aynı aygıt için birden fazla paket seçtiniz. Her aygıt için bir paket seçin.' 'You selected multiple packages for the same device. Select one package per device.') 'Warning'
        return
    }
    $onizleme = @(foreach ($s in $secili) {
        "• $($s.Ad)"
        $aygit = if ($s.Aygit) { $s.Aygit } else { (Get-UptodayText 'Doğrulanamadı' 'Could not verify') }
        $yayinci = if ($s.Yayinci) { $s.Yayinci } elseif ($s.Uretici) { $s.Uretici } else { (Get-UptodayText 'Doğrulanamadı' 'Could not verify') }
        (Get-UptodayText "  Aygıt: $aygit · Yayıncı/üretici: $yayinci" "  Device: $aygit · Publisher/manufacturer: $yayinci")
        (Get-UptodayText "  Kurulu sürüm: $($s.Kurulu) · Başlıktaki paket sürümü: $($s.Yeni)" "  Installed version: $($s.Kurulu) · Version in package title: $($s.Yeni)")
        if ($s.PaketTuru) { (Get-UptodayText "  Paket: $($s.PaketTuru)" "  Package: $($s.PaketTuru)") }
        if ($s.Karsilastirma) { "  $($s.Karsilastirma)" }
        if ($s.Tarih) { (Get-UptodayText "  Sürücü tarihi: $($s.Tarih) · $($s.MB) MB" "  Driver date: $($s.Tarih) · $($s.MB) MB") }
    }) -join "`n"
    $onay = (Get-UptodayText "Windows Update üzerinden $($secili.Count) sürücü paketi seçildi.`n`n$onizleme`n`nKurulumdan önce paketler yeniden doğrulanır ve geri yükleme noktası oluşturulmaya çalışılır. Ekran kısa süre kararabilir veya yeniden başlatma gerekebilir. Devam edilsin mi?" "$($secili.Count) Windows Update driver packages selected.`n`n$onizleme`n`nUptoday will verify the packages again and try to create a restore point before installation. The screen may briefly go blank or a restart may be required. Continue?")
    if (-not (Confirm-Kutu $onay)) { return }

    $script:SurucuTaramaGuncel = $false
    $UI.SurucuSonucPanel.Visibility = 'Collapsed'
    $UI.SurucuOzet.Text = (Get-UptodayText 'Seçilen sürücüler doğrulanıyor ve kuruluyor...' 'Verifying and installing selected drivers...')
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
        elseif ($s.YenidenBaslat) { $UI.SurucuOzet.Text = (Get-UptodayText 'Güncel liste için bilgisayarı yeniden başlattıktan sonra tarayın.' 'Restart your PC, then scan again to refresh the list.') }
        else { $UI.SurucuOzet.Text = (Get-UptodayText 'Güncel liste için yeniden tarayın.' 'Scan again to refresh the list.') }

        $kurulan = @($s.Sonuclar | Where-Object Durum -eq 'Kuruldu').Count
        $atlanan = @($s.Sonuclar | Where-Object Durum -eq 'Atlandı').Count
        $basarisiz = @($s.Sonuclar | Where-Object Durum -eq 'Başarısız').Count
        $diger = $s.Sonuclar.Count - $kurulan - $atlanan - $basarisiz
        $UI.SurucuSonucOzet.Text = (Get-UptodayText "$kurulan kuruldu · $atlanan atlandı · $basarisiz başarısız" "$kurulan installed · $atlanan skipped · $basarisiz failed")
        if ($diger) { $UI.SurucuSonucOzet.Text += (Get-UptodayText " · $diger uyarılı veya doğrulanamadı" " · $diger with warnings or unverified") }
        $UI.SurucuYenidenBaslat.Text = if ($null -eq $s.YenidenBaslat) { (Get-UptodayText 'Yeniden başlatma gereksinimi doğrulanamadı.' 'Could not verify whether a restart is required.') }
        elseif ($s.YenidenBaslat) { (Get-UptodayText 'Yeniden başlatma gerekiyor. Açık çalışmalarınızı kaydedin.' 'A restart is required. Save your open work.') }
        else { (Get-UptodayText 'Yeniden başlatma gerekmiyor.' 'A restart is not required.') }
        $UI.SurucuSonucMetni.Text = @(foreach ($satir in $s.Sonuclar) {
            "$($satir.Ad) · $(Get-UptodayUiStatus $satir.Durum)"
            "  $(Get-UptodayUiStatus $satir.Neden)"
            if ($satir.YenidenBaslat) { (Get-UptodayText '  Bu paket yeniden başlatma gerektiriyor.' '  This package requires a restart.') }
            ''
        }) -join "`n"
        $UI.SurucuSonucAyrinti.IsExpanded = $true
        $UI.SurucuSonucPanel.Visibility = 'Visible'
    })
}

$UI.BtnSurucuTara.Add_Click({ Invoke-Guvenli { Start-SurucuTarama } })
$UI.BtnSurucuKur.Add_Click({ Invoke-Guvenli { Start-SurucuKurulumu } })
$UI.BtnSurucuUretici.Add_Click({ Invoke-Guvenli { $UI.BtnSurucuUretici.ContextMenu.IsOpen = $true } })
