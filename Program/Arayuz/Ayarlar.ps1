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
    $UI.AyarGeriBildirim.IsChecked = [bool]$a.GeriBildirimIzni
}

function Test-AyarDegisti {
    $a = Get-BakimAyarlari
    return ($UI.AyarDil.SelectedItem.Tag -ne $a.ArayuzDili -or
            [bool]$UI.AyarGeriBildirim.IsChecked -ne [bool]$a.GeriBildirimIzni)
}
function Confirm-AyarKaydi {
    if ($UI.SayfaAyar.Visibility -ne 'Visible' -or -not (Test-AyarDegisti)) { return }
    if (Confirm-Kutu (Get-UptodayText "Ayarlar sayfasındaki değişiklikler kaydedilmedi.`n`nKaydedilsin mi? Hayır derseniz değişiklikler geri alınır." "You have unsaved settings.`n`nSave them now? Choosing No discards the changes.")) { Save-Secenekler } else { Update-AyarSayfasi }
}

function Save-Secenekler {
    if (-not (Test-AyarDegisti)) { return }
    $a = Get-BakimAyarlari
    $dil = $UI.AyarDil.SelectedItem.Tag
    $dilDegisti = $dil -in 'auto','tr','en' -and $a.ArayuzDili -ne $dil
    if ($dilDegisti) { $a.ArayuzDili = $dil }
    $a.GeriBildirimIzni = [bool]$UI.AyarGeriBildirim.IsChecked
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
