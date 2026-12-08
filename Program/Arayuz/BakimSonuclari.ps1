# Bakım bitiş kartı ve sonuç düğmeleri.

function Set-AtlananAyrintilari([System.Windows.Controls.Expander]$Bolum, [System.Windows.Controls.TextBox]$Metin, $Atlananlar) {
    $Metin.Text = (@($Atlananlar | Where-Object { $_ } | ForEach-Object { "$($_.Oge) — $($_.Neden)" }) -join "`n")
    $Bolum.IsExpanded = $false
    $Bolum.Visibility = if ($Metin.Text) { 'Visible' } else { 'Collapsed' }
}

function Show-BakimSonucKarti($Sonuc, [ValidateSet('Tamam','Durduruldu','Hata')][string]$Durum = 'Tamam') {
    $bekleyen = @($Sonuc.Bekleyen | Where-Object { $_ }).Count
    $yenidenBaslat = $Durum -eq 'Tamam' -and $Sonuc.YenidenBaslat
    $rapor = if ($Sonuc.RaporYolu -and (Test-Path -LiteralPath $Sonuc.RaporYolu -PathType Leaf)) { $Sonuc.RaporYolu }
    $satirlar = @()
    if ($Durum -eq 'Tamam') {
        if (@($Sonuc.AdimSonuclari | Where-Object { $_.Durum -eq 'Tarama tamamlanamadı' }).Count) { $satirlar += 'Windows Update taraması tamamlanamadı; güncellemeler kontrol edilmedi.' }
        if ($Sonuc.KurulanWindows -gt 0) { $satirlar += "$($Sonuc.KurulanWindows) Windows güncellemesi kuruldu." }
        if ($Sonuc.IstegeBagliSurucu -gt 0) { $satirlar += "İsteğe bağlı $($Sonuc.IstegeBagliSurucu) sürücü güncellemesi Sürücüler sekmesinde incelenebilir." }
        if ($Sonuc.AcilanMB -gt 0) { $satirlar += "Yaklaşık $($Sonuc.AcilanMB) MB yer açıldı." }
        if ($bekleyen) { $satirlar += "$bekleyen uygulama güncellemesi bekliyor." }
        if ($Sonuc.Hata) { $satirlar += "$($Sonuc.Hata) hata bildirildi." }
        if ($Sonuc.Uyari) { $satirlar += "$($Sonuc.Uyari) uyarı bildirildi." }
        if ($yenidenBaslat) { $satirlar += 'Değişikliklerin tamamlanması için yeniden başlatma gerekiyor.' }
    }

    $baslik = 'Bakım tamamlandı'
    $zemin = '#ECFDF5'; $kenarlik = '#A7F3D0'
    if ($Durum -eq 'Durduruldu') {
        $baslik = 'Bakım durduruldu'
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
        $satirlar = @('Uygulanan adımları aşağıdaki işlem kaydında görebilirsiniz.')
    } elseif ($Durum -eq 'Hata') {
        $baslik = 'Bakım tamamlanamadı'
        $zemin = '#FEF2F2'; $kenarlik = '#FECACA'
        $satirlar = @('Ayrıntılar için aşağıdaki işlem kaydına bak.')
    } elseif ($Sonuc.Hata -or $Sonuc.Uyari -or $yenidenBaslat -or $bekleyen) {
        $baslik = 'Bakım tamamlandı · kontrol gerekenler var'
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
    }
    if ($Sonuc.Sure) { $baslik += " · $($Sonuc.Sure)" }
    if (-not $satirlar.Count) { $satirlar = @('Bakımda bildirilen sorun yok.') }

    $UI.SonucBaslik.Text = $baslik
    $UI.SonucMetin.Text = $satirlar -join "`n"
    Set-AtlananAyrintilari $UI.SonucAtlananBolum $UI.SonucAtlananMetni $Sonuc.Atlananlar
    $UI.SonucBant.Background = Get-Firca $zemin
    $UI.SonucBant.BorderBrush = Get-Firca $kenarlik
    $UI.BtnSonucUygulamalar.Visibility = if ($Durum -eq 'Tamam' -and $bekleyen) { 'Visible' } else { 'Collapsed' }
    $UI.BtnSonucRapor.Tag = $rapor
    $UI.BtnSonucRapor.Visibility = if ($rapor) { 'Visible' } else { 'Collapsed' }
    $UI.BtnYenidenBaslat.Visibility = if ($yenidenBaslat) { 'Visible' } else { 'Collapsed' }
    $UI.BtnYenidenBaslatSonra.Visibility = $UI.BtnYenidenBaslat.Visibility
    $UI.BakimIlerleme.IsIndeterminate = $false
    $UI.BakimIlerlemeAlani.Visibility = 'Collapsed'
    $UI.SonucBant.Visibility = 'Visible'
}

function Complete-Bakim {
    $s = $Sync.Sonuc
    if (-not $s) { Show-BakimSonucKarti $null Hata; return }
    $UI.BakimIlerleme.Value = 100
    $script:SonRapor = $s.RaporYolu

    if (@($s.Bekleyen | Where-Object { $_ }).Count) { $Sync.Denetlenemedi = $false; Set-UygulamaTablosu $s.Bekleyen }
    elseif ($s.Adimlar -contains 'Uygulama') {
        $script:UygulamaTablosu = $null; $UI.UygulamaGrid.ItemsSource = $null; $script:SonUygulamaTaramaTarihi = $null
        $UI.UygulamaOzet.Text = 'Bakım sonrası güncelleme durumunu görmek için yeniden tarayın.'
    }
    Show-BakimSonucKarti $s

    $ayar = Get-BakimAyarlari
    if ($ayar.RaporuOtomatikAc -and $UI.BtnSonucRapor.Tag) { Update-RaporListesi; Show-RaporIcinde $UI.BtnSonucRapor.Tag }
    $script:SonOzetZamani = [datetime]::MinValue
    Start-SistemOzeti
}

$UI.BtnSonucRapor.Add_Click({
    Invoke-Guvenli {
        $yol = $UI.BtnSonucRapor.Tag
        if ($yol -and (Test-Path -LiteralPath $yol -PathType Leaf)) { Show-RaporIcinde $yol }
        else { $UI.BtnSonucRapor.Visibility = 'Collapsed'; Show-Kutu 'Bu bakımın raporu artık bulunamıyor.' }
    }
})
$UI.BtnSonucUygulamalar.Add_Click({ Invoke-Guvenli { $UI.SayfaUygulama.SelectedIndex = 0; $UI.MenuUygulama.IsChecked = $true } })
$UI.BtnYenidenBaslatSonra.Add_Click({ Invoke-Guvenli { $UI.BtnYenidenBaslatSonra.Visibility = 'Collapsed'; $UI.SonucMetin.Text += "`nYeniden başlatma ertelendi." } })
$UI.BtnYenidenBaslat.Add_Click({
    Invoke-Guvenli { if (Confirm-Kutu 'Bilgisayar 30 saniye içinde yeniden başlatılsın mı? Açık dosyalarınızı kaydedin.') { Restart-Bilgisayar } }
})
