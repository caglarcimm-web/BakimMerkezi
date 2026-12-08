# ------------------------------------------------------------ Ayarlar -----------
function Update-AyarSayfasi {
    $a = Get-BakimAyarlari
    $UI.AyarRaporAc.IsChecked = [bool]$a.RaporuOtomatikAc
    $UI.AyarHataRaporu.IsChecked = [bool]$a.HataRaporuIzni
    $UI.AyarBakimOzeti.IsChecked = [bool]$a.BakimOzetiIzni
    $UI.AyarRaporGun.Text = "$($a.RaporSaklamaGun)"

    $h = Get-HaftalikBakim
    if ($h.Kurulu) {
        if ($h.Etkin) {
            $sonraki = if ($h.Sonraki) { ([datetime]$h.Sonraki).ToString('dd.MM.yyyy HH:mm') } else { '-' }
            $UI.HaftalikDurum.Text = "Açık: her $(Get-GunAdi $h.Gun) saat $($h.Saat). Sonraki bakım: $sonraki"
            $UI.HaftalikDurum.Foreground = Get-Firca '#16A34A'
        } else {
            $UI.HaftalikDurum.Text = "Devre dışı: görev Görev Zamanlayıcı'da kapatılmış, bakım yapılmıyor. Yeniden açmak için ""Otomatik bakımı aç"" düğmesine basın."
            $UI.HaftalikDurum.Foreground = Get-Firca '#D97706'
        }
        if ($null -ne $h.Gun) { $UI.HaftalikGun.SelectedIndex = ([int]$h.Gun + 6) % 7 }
        if ($h.Saat) { $UI.HaftalikSaat.Text = $h.Saat }
        $UI.BtnHaftalikKaldir.IsEnabled = -not $script:FarkliHesap
    } else {
        $UI.HaftalikDurum.Text = 'Kapalı. Gün ve saati seçip "Otomatik bakımı aç" düğmesine basın.'
        $UI.HaftalikDurum.Foreground = Get-Firca '#6B7280'
        $UI.BtnHaftalikKaldir.IsEnabled = $false
    }
}

function Save-HaftalikAyar {
    $saat = $UI.HaftalikSaat.Text.Trim()
    if ($saat -notmatch '^([01]?\d|2[0-3]):[0-5]\d$') { Show-Kutu 'Saati SS:DD biçiminde yazın (örn: 20:00).' 'Warning'; return }
    $gun = $UI.HaftalikGun.SelectedItem.Tag
    Set-HaftalikBakim -Gun $gun -Saat $saat -BetikYolu $BetikYolu
    Update-AyarSayfasi
    $script:SonOzetZamani = [datetime]::MinValue
    Show-Kutu "Haftalık otomatik bakım ayarlandı: her $(Get-GunAdi $gun) saat $saat."
}

# Seçenekler "Kaydet" düğmesiyle saklanır; sayfadan çıkarken kaydedilmemiş değişiklik sessizce kaybolmasın
function Test-AyarDegisti {
    $a = Get-BakimAyarlari
    return ([bool]$UI.AyarRaporAc.IsChecked -ne [bool]$a.RaporuOtomatikAc -or [bool]$UI.AyarHataRaporu.IsChecked -ne [bool]$a.HataRaporuIzni -or
            [bool]$UI.AyarBakimOzeti.IsChecked -ne [bool]$a.BakimOzetiIzni -or $UI.AyarRaporGun.Text.Trim() -ne "$($a.RaporSaklamaGun)")
}
function Confirm-AyarKaydi {
    if ($UI.SayfaAyar.Visibility -ne 'Visible' -or -not (Test-AyarDegisti)) { return }
    if (Confirm-Kutu "Ayarlar sayfasındaki değişiklikler kaydedilmedi.`n`nKaydedilsin mi? Hayır derseniz değişiklikler geri alınır.") { Save-Secenekler } else { Update-AyarSayfasi }
}

function Save-Secenekler {
    $gun = 0
    if (-not [int]::TryParse($UI.AyarRaporGun.Text.Trim(), [ref]$gun) -or $gun -lt 0 -or $gun -gt 3650) {
        Show-Kutu 'Rapor saklama süresi 0 ile 3650 gün arasında bir sayı olmalı (0 = hiç silme).' 'Warning'; return
    }
    $a = Get-BakimAyarlari
    $a.RaporuOtomatikAc = [bool]$UI.AyarRaporAc.IsChecked
    $a.RaporSaklamaGun = $gun
    $a.HataRaporuIzni = [bool]$UI.AyarHataRaporu.IsChecked
    $a.BakimOzetiIzni = [bool]$UI.AyarBakimOzeti.IsChecked
    Save-BakimAyarlari $a
    Show-Kutu 'Ayarlar kaydedildi.'
}

function Open-ListeDosyasi([string]$Ad) {
    $yol = Join-Path (Get-VeriKlasoru) $Ad
    if (-not (Test-Path $yol)) { Set-Content -Path $yol -Value '# Her satıra bir winget Id yazın.' -Encoding UTF8 }
    # Liste klasörü yalnızca yöneticilere yazılabilir; bu yüzden düzenleyici de yönetici olarak açılır
    Start-Process -FilePath "$env:SystemRoot\System32\notepad.exe" -ArgumentList "`"$yol`""
}
