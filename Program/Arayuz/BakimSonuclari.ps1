# Bakım bitiş kartı ve sonuç düğmeleri.

function Set-AtlananAyrintilari([System.Windows.Controls.Expander]$Bolum, [System.Windows.Controls.TextBox]$Metin, $Atlananlar) {
    $Metin.Text = (@($Atlananlar | Where-Object { $_ } | ForEach-Object { "$(Get-UptodayUiStatus $_.Oge) — $(Get-UptodayUiStatus $_.Neden)" }) -join "`n")
    $Bolum.IsExpanded = $false
    $Bolum.Visibility = if ($Metin.Text) { 'Visible' } else { 'Collapsed' }
}

function Show-BakimSonucKarti($Sonuc, [ValidateSet('Tamam','Durduruldu','Hata')][string]$Durum = 'Tamam') {
    $bekleyen = @($Sonuc.Bekleyen | Where-Object { $_ }).Count
    $yenidenBaslat = $Durum -eq 'Tamam' -and $Sonuc.YenidenBaslat
    $rapor = if ($Sonuc.RaporYolu -and (Test-Path -LiteralPath $Sonuc.RaporYolu -PathType Leaf)) { $Sonuc.RaporYolu }
    $satirlar = @()
    if ($Durum -eq 'Tamam') {
        if (@($Sonuc.AdimSonuclari | Where-Object { $_.Durum -eq 'Tarama tamamlanamadı' }).Count) { $satirlar += (Get-UptodayText 'Windows Update taraması tamamlanamadı; güncellemeler kontrol edilmedi.' 'The Windows Update scan did not finish and did not check for updates.') }
        if ($Sonuc.KurulanWindows -gt 0) { $satirlar += (Get-UptodayText "$($Sonuc.KurulanWindows) Windows güncellemesi kuruldu." "Windows updates installed: $($Sonuc.KurulanWindows).") }
        if ($Sonuc.IstegeBagliSurucu -gt 0) { $satirlar += (Get-UptodayText "İsteğe bağlı $($Sonuc.IstegeBagliSurucu) sürücü güncellemesi Sürücüler sekmesinde incelenebilir." "Review $($Sonuc.IstegeBagliSurucu) optional driver updates on the Drivers tab.") }
        if ($Sonuc.AcilanMB -gt 0) { $satirlar += (Get-UptodayText "Yaklaşık $($Sonuc.AcilanMB) MB yer açıldı." "Approximately $($Sonuc.AcilanMB) MB freed.") }
        if ($bekleyen) { $satirlar += (Get-UptodayText "$bekleyen uygulama güncellemesi bekliyor." "Pending app updates: $bekleyen.") }
        if ($Sonuc.Hata) { $satirlar += (Get-UptodayText "$($Sonuc.Hata) hata bildirildi." "Errors reported: $($Sonuc.Hata).") }
        if ($Sonuc.Uyari) { $satirlar += (Get-UptodayText "$($Sonuc.Uyari) uyarı bildirildi." "Warnings reported: $($Sonuc.Uyari).") }
        if ($yenidenBaslat) { $satirlar += (Get-UptodayText 'Değişikliklerin tamamlanması için yeniden başlatma gerekiyor.' 'Restart your PC to finish applying changes.') }
    }

    $baslik = (Get-UptodayText 'Bakım tamamlandı' 'Maintenance complete')
    $zemin = '#ECFDF5'; $kenarlik = '#A7F3D0'
    if ($Durum -eq 'Durduruldu') {
        $baslik = (Get-UptodayText 'Bakım durduruldu' 'Maintenance stopped')
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
        $satirlar = @((Get-UptodayText 'Uygulanan adımları aşağıdaki işlem kaydında görebilirsiniz.' 'The activity log below lists the steps that ran.'))
    } elseif ($Durum -eq 'Hata') {
        $baslik = (Get-UptodayText 'Bakım tamamlanamadı' 'Maintenance could not finish')
        $zemin = '#FEF2F2'; $kenarlik = '#FECACA'
        $satirlar = @((Get-UptodayText 'Ayrıntılar için aşağıdaki işlem kaydına bak.' 'See the activity log below for details.'))
    } elseif ($Sonuc.Hata -or $Sonuc.Uyari -or $yenidenBaslat -or $bekleyen) {
        $baslik = (Get-UptodayText 'Bakım tamamlandı · kontrol gerekenler var' 'Maintenance complete · some items need attention')
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
    }
    if ($Sonuc.Sure) { $baslik += " · $($Sonuc.Sure)" }
    if (-not $satirlar.Count) { $satirlar = @((Get-UptodayText 'Bakımda bildirilen sorun yok.' 'Maintenance reported no issues.')) }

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
        $UI.UygulamaOzet.Text = (Get-UptodayText 'Bakım sonrası güncelleme durumunu görmek için yeniden tarayın.' 'Scan again to see which updates are available after maintenance.')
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
        else { $UI.BtnSonucRapor.Visibility = 'Collapsed'; Show-Kutu (Get-UptodayText 'Bu bakımın raporu artık bulunamıyor.' 'The report for this maintenance run is no longer available.') }
    }
})
$UI.BtnSonucUygulamalar.Add_Click({ Invoke-Guvenli { $UI.SayfaUygulama.SelectedIndex = 0; $UI.MenuUygulama.IsChecked = $true } })
$UI.BtnYenidenBaslatSonra.Add_Click({ Invoke-Guvenli { $UI.BtnYenidenBaslatSonra.Visibility = 'Collapsed'; $UI.SonucMetin.Text += (Get-UptodayText "`nYeniden başlatma ertelendi." "`nRestart postponed.") } })
$UI.BtnYenidenBaslat.Add_Click({
    Invoke-Guvenli { if (Confirm-Kutu (Get-UptodayText 'Bilgisayar 30 saniye içinde yeniden başlatılsın mı? Açık dosyalarınızı kaydedin.' 'Restart your PC in 30 seconds? Save your open files.')) { Restart-Bilgisayar } }
})
