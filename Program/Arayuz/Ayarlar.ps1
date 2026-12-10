# ------------------------------------------------------------ Ayarlar -----------
function Invoke-MakineAyari([string]$Islem, $Veri, [scriptblock]$YerelCalistir) {
    if (-not $script:SaltOkunur) {
        & $YerelCalistir | Out-Null
        return $true
    }
    try {
        [void](Invoke-UptodayElevatedOperation -Islem $Islem -Veri $Veri -Kok $Kok)
        return $true
    } catch [OperationCanceledException] {
        Show-Kutu (Get-UptodayText 'Yönetici onayı iptal edildi. Ayar değiştirilmedi.' 'Administrator approval was canceled. The setting was not changed.')
        return $false
    }
}

function Update-ArkaPlanBaslangicAyari {
    $UI.BtnArkaPlanBaslangicAc.IsEnabled = $false
    $UI.BtnArkaPlanBaslangicKapat.IsEnabled = $false
    try { $durum = Get-UptodayBackgroundStartup }
    catch {
        $UI.ArkaPlanBaslangicDurum.Text = Get-UptodayText 'Başlangıç görevlerinin durumu okunamadı.' 'Could not read the startup task status.'
        return
    }
    $eksik = $durum.Gorevler.Count -ne $durum.Toplam
    $UI.BtnArkaPlanBaslangicAc.IsEnabled = -not $eksik -and $durum.Etkin -lt $durum.Toplam
    $UI.BtnArkaPlanBaslangicKapat.IsEnabled = $durum.Etkin -gt 0
    $UI.ArkaPlanBaslangicDurum.Text = if ($eksik) {
        Get-UptodayText "Bazı görevler eksik. $($durum.Toplam) görevden $($durum.Etkin) tanesi etkin. Eksik görevler için Uptoday kurulumunu tekrar çalıştırın." "Some tasks are missing. $($durum.Etkin) of $($durum.Toplam) tasks are active. Run Uptoday Setup again to restore missing tasks."
    } elseif ($durum.Etkin -eq $durum.Toplam) {
        Get-UptodayText 'Açık. Zamanlanmış görevler Windows açılışında kullanıcı onayı beklemeden çalışır.' 'On. Scheduled tasks run at Windows startup without waiting for approval.'
    } elseif ($durum.Etkin -eq 0) {
        Get-UptodayText 'Kapalı. Yeni arka plan kontrolleri otomatik başlamaz.' 'Off. No new background checks will start automatically.'
    } else {
        Get-UptodayText "Kısmen açık. $($durum.Toplam) görevden $($durum.Etkin) tanesi etkin." "Partially on. $($durum.Etkin) of $($durum.Toplam) tasks are active."
    }
}

function Save-ArkaPlanBaslangicAyari([bool]$Etkin) {
    try { [void](Invoke-MakineAyari 'ArkaPlanBaslangic' $Etkin { Set-UptodayBackgroundStartup -Etkin $Etkin }) }
    finally { Update-ArkaPlanBaslangicAyari }
}

function Update-AyarSayfasi {
    Update-ArkaPlanBaslangicAyari
    $a = Get-BakimAyarlari
    foreach ($item in $UI.AyarDil.Items) {
        if ($item.Tag -eq $a.ArayuzDili) { $UI.AyarDil.SelectedItem = $item; break }
    }
    $UI.AyarRaporAc.IsChecked = [bool]$a.RaporuOtomatikAc
    $UI.AyarGeriBildirim.IsChecked = [bool]$a.GeriBildirimIzni
    $UI.AyarRaporGun.Text = "$($a.RaporSaklamaGun)"

    $h = Get-HaftalikBakim
    if ($h.Kurulu) {
        if ($h.Etkin) {
            $sonraki = if ($h.Sonraki) { ([datetime]$h.Sonraki).ToString('dd.MM.yyyy HH:mm') } else { '-' }
            $UI.HaftalikDurum.Text = (Get-UptodayText "Açık: her $(Get-GunAdi $h.Gun) saat $($h.Saat). Sonraki bakım: $sonraki" "On: every $(Get-GunAdi $h.Gun) at $($h.Saat). Next maintenance: $sonraki")
            $UI.HaftalikDurum.Foreground = Get-Firca '#16A34A'
        } else {
            $UI.HaftalikDurum.Text = (Get-UptodayText "Devre dışı: görev Görev Zamanlayıcı'da kapatılmış, bakım yapılmıyor. Yeniden açmak için ""Otomatik bakımı aç"" düğmesine basın." "Disabled in Task Scheduler. Click ""Enable automatic maintenance"" to turn it back on.")
            $UI.HaftalikDurum.Foreground = Get-Firca '#D97706'
        }
        if ($null -ne $h.Gun) { $UI.HaftalikGun.SelectedIndex = ([int]$h.Gun + 6) % 7 }
        if ($h.Saat) { $UI.HaftalikSaat.Text = $h.Saat }
        $UI.BtnHaftalikKaldir.IsEnabled = -not $script:FarkliHesap
    } else {
        $UI.HaftalikDurum.Text = (Get-UptodayText 'Kapalı. Gün ve saati seçip "Otomatik bakımı aç" düğmesine basın.' 'Off. Select a day and time, then click "Enable automatic maintenance".')
        $UI.HaftalikDurum.Foreground = Get-Firca '#6B7280'
        $UI.BtnHaftalikKaldir.IsEnabled = $false
    }
}

function Save-HaftalikAyar {
    $saat = $UI.HaftalikSaat.Text.Trim()
    if ($saat -notmatch '^([01]?\d|2[0-3]):[0-5]\d$') { Show-Kutu (Get-UptodayText 'Saati SS:DD biçiminde yazın (örn: 20:00).' 'Enter a time in HH:MM format (for example, 20:00).') 'Warning'; return }
    $gun = $UI.HaftalikGun.SelectedItem.Tag
    $istek = @{ Gun = [string]$gun; Saat = $saat }
    if (-not (Invoke-MakineAyari 'HaftalikKur' $istek {
        Set-HaftalikBakim -Gun $gun -Saat $saat -BetikYolu $BetikYolu
    })) { return }
    Update-AyarSayfasi
    $script:SonOzetZamani = [datetime]::MinValue
    Show-Kutu (Get-UptodayText "Haftalık otomatik bakım ayarlandı: her $(Get-GunAdi $gun) saat $saat." "Weekly maintenance scheduled for every $(Get-GunAdi $gun) at $saat.")
}

# Seçenekler "Kaydet" düğmesiyle saklanır; sayfadan çıkarken kaydedilmemiş değişiklik sessizce kaybolmasın
function Test-AyarDegisti {
    $a = Get-BakimAyarlari
    return ($UI.AyarDil.SelectedItem.Tag -ne $a.ArayuzDili -or
            [bool]$UI.AyarRaporAc.IsChecked -ne [bool]$a.RaporuOtomatikAc -or [bool]$UI.AyarGeriBildirim.IsChecked -ne [bool]$a.GeriBildirimIzni -or
            $UI.AyarRaporGun.Text.Trim() -ne "$($a.RaporSaklamaGun)")
}
function Confirm-AyarKaydi {
    if ($UI.SayfaAyar.Visibility -ne 'Visible' -or -not (Test-AyarDegisti)) { return }
    if (Confirm-Kutu (Get-UptodayText "Ayarlar sayfasındaki değişiklikler kaydedilmedi.`n`nKaydedilsin mi? Hayır derseniz değişiklikler geri alınır." "You have unsaved settings.`n`nSave them now? Choosing No discards the changes.")) { Save-Secenekler } else { Update-AyarSayfasi }
}

function Save-Secenekler {
    if (-not (Test-AyarDegisti)) { return }
    $gun = 0
    if (-not [int]::TryParse($UI.AyarRaporGun.Text.Trim(), [ref]$gun) -or $gun -lt 0 -or $gun -gt 3650) {
        Show-Kutu (Get-UptodayText 'Rapor saklama süresi 0 ile 3650 gün arasında bir sayı olmalı (0 = hiç silme).' 'Enter a report retention period between 0 and 3650 days (0 keeps reports indefinitely).') 'Warning'; return
    }
    $a = Get-BakimAyarlari
    $dil = $UI.AyarDil.SelectedItem.Tag
    $dilDegisti = $dil -in 'auto','tr','en' -and $a.ArayuzDili -ne $dil
    if ($dilDegisti) { $a.ArayuzDili = $dil }
    $a.RaporuOtomatikAc = [bool]$UI.AyarRaporAc.IsChecked
    $a.RaporSaklamaGun = $gun
    $a.GeriBildirimIzni = [bool]$UI.AyarGeriBildirim.IsChecked
    if (Test-UptodayMagazaKurulumu) { $a.MagazaGeriBildirimOnayi = $a.GeriBildirimIzni }
    $istek = @{
        ArayuzDili = $a.ArayuzDili
        RaporuOtomatikAc = $a.RaporuOtomatikAc
        RaporSaklamaGun = $a.RaporSaklamaGun
        GeriBildirimIzni = $a.GeriBildirimIzni
    }
    if (-not (Invoke-MakineAyari 'AyarlariKaydet' $istek { Save-BakimAyarlari $a })) { return }
    if ($dilDegisti) {
        Show-Kutu (Get-UptodayText 'Dil tercihi kaydedildi. Yeni dili kullanmak için Uptoday''i kapatıp yeniden açın.' 'Language saved. Close and reopen Uptoday to use the new language.')
    } else {
        Show-Kutu (Get-UptodayText 'Ayarlar kaydedildi.' 'Settings saved.')
    }
}

function Open-ListeDosyasi([string]$Ad) {
    if ($script:SaltOkunur) {
        [void](Invoke-MakineAyari 'ListeDuzenle' $Ad {})
        return
    }
    $yol = Join-Path (Get-VeriKlasoru) $Ad
    if (-not (Test-Path $yol)) { Set-Content -Path $yol -Value (Get-UptodayText '# Her satıra bir winget Id yazın.' '# Enter one WinGet package ID per line.') -Encoding UTF8 }
    # Liste klasörü yalnızca yöneticilere yazılabilir; bu yüzden düzenleyici de yönetici olarak açılır
    Start-Process -FilePath "$env:SystemRoot\System32\notepad.exe" -ArgumentList "`"$yol`""
}
