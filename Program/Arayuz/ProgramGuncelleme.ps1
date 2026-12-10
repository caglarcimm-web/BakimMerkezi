# ------------------------------------------------------------ Güncelleme --------
$script:GuncellemeAdresi = $null
function Show-GuncellemeBandi($Yeni) {
    if (-not $Yeni -or $script:GuncellemeGizli) { $UI.GuncellemeBant.Visibility = 'Collapsed'; return }
    $script:GuncellemeAdresi = $Yeni.Adres; $script:YeniSurumBilgisi = $Yeni
    $UI.GuncellemeMetni.Text = (Get-UptodayText "Uptoday'in yeni sürümü var: $($Yeni.Surum) (kullandığınız: $(Get-BakimSurumu)). Güncelleme birkaç saniye sürer; ayarlarınız korunur." "Uptoday $($Yeni.Surum) is available. You are running $(Get-BakimSurumu). Updating takes a few seconds and keeps your settings.")
    if ($Yeni.Magaza) {
        $UI.GuncellemeMetni.Text = Get-UptodayText "Uptoday $($Yeni.Surum) hazır. İmzalı Microsoft Store kurucusunu sürüm sayfasından indirebilirsiniz." "Uptoday $($Yeni.Surum) is available. Download the signed Microsoft Store installer from the release page."
    }
    $UI.GuncellemeBant.Visibility = 'Visible'
}
function Start-GuncellemeDenetimi {
    [void](Start-Is -Baslik 'Güncellemeler denetleniyor' -Kod {
            try { $Sync.YeniSurum = Get-YeniSurum -Zorla; $Sync.DenetimHatasi = $null } catch { $Sync.YeniSurum = $null; $Sync.DenetimHatasi = $_.Exception.Message }
        } -Bitince {
            if ($Sync.DenetimHatasi) { Show-Kutu (Get-UptodayText "Güncelleme denetlenemedi (internet bağlantısını kontrol edin).`n`n$($Sync.DenetimHatasi)" "Could not check for updates. Check your internet connection.`n`n$($Sync.DenetimHatasi)") 'Warning'; return }
            if ($Sync.YeniSurum) {
                $script:GuncellemeGizli = $false; Show-GuncellemeBandi $Sync.YeniSurum
                Start-GuncellemeKurulumu $Sync.YeniSurum
            } else { $UI.GuncellemeBant.Visibility = 'Collapsed'; Show-Kutu (Get-UptodayText "Uptoday güncel (sürüm $(Get-BakimSurumu))." "Uptoday is up to date (version $(Get-BakimSurumu)).") }
        })
}

# Yeni sürümü indirir, doğrular, programı kapatıp kurulumu sessizce yapar; kurulum bitince program yeniden açılır
function Start-GuncellemeKurulumu($Yeni) {
    if ($Yeni.Magaza) {
        if (Confirm-Kutu (Get-UptodayText 'İmzalı Microsoft Store kurucusunu indirmek için sürüm sayfası açılsın mı?' 'Open the release page to download the signed Microsoft Store installer?')) { Open-Adres $Yeni.Adres }
        return
    }
    if (-not (Confirm-Kutu ((Get-UptodayText "Uptoday $($Yeni.Surum) sürümüne güncellensin mi? (Kullandığınız: $(Get-BakimSurumu))`n`n" "Update to Uptoday $($Yeni.Surum)? You are running $(Get-BakimSurumu).`n`n") +
            (Get-UptodayText 'Yeni sürüm indirilip doğrulanacak, program kapanıp birkaç saniye içinde yeniden açılacak. Ayarlarınız ve raporlarınız korunur.' 'Uptoday will download and verify the new version, then close and reopen in a few seconds. Your settings and reports will be kept.')))) { return }
    [void](Start-Is -Baslik 'Güncelleme indiriliyor' -YoneticiIslemi UptodayGuncelle -Parametre @{ Surum = "$($Yeni.Surum)" } -Bitince {
        if ($Sync.Sonuc.Baslatildi) { $Pencere.Close(); return }
        if ($Sync.Sonuc.FarkliSurum) {
            Show-GuncellemeBandi $Sync.Sonuc.FarkliSurum
            Start-GuncellemeKurulumu $Sync.Sonuc.FarkliSurum
            return
        }
        $UI.GuncellemeBant.Visibility = 'Collapsed'
        Show-Kutu (Get-UptodayText 'Uptoday zaten güncel.' 'Uptoday is already up to date.')
    })
}
