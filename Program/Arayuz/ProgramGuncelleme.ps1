# ------------------------------------------------------------ Güncelleme --------
$script:GuncellemeAdresi = $null
function Show-GuncellemeBandi($Yeni) {
    if (-not $Yeni -or $script:GuncellemeGizli) { $UI.GuncellemeBant.Visibility = 'Collapsed'; return }
    $script:GuncellemeAdresi = $Yeni.Adres; $script:YeniSurumBilgisi = $Yeni
    $UI.GuncellemeMetni.Text = (Get-UptodayText "Uptoday'in yeni sürümü var: $($Yeni.Surum) (kullandığınız: $(Get-BakimSurumu)). Güncelleme birkaç saniye sürer; ayarlarınız korunur." "Uptoday $($Yeni.Surum) is available. You are running $(Get-BakimSurumu). Updating takes a few seconds and keeps your settings.")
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
    if (-not (Confirm-Kutu ((Get-UptodayText "Uptoday $($Yeni.Surum) sürümüne güncellensin mi? (Kullandığınız: $(Get-BakimSurumu))`n`n" "Update to Uptoday $($Yeni.Surum)? You are running $(Get-BakimSurumu).`n`n") +
            (Get-UptodayText 'Yeni sürüm indirilip doğrulanacak, program kapanıp birkaç saniye içinde yeniden açılacak. Ayarlarınız ve raporlarınız korunur.' 'Uptoday will download and verify the new version, then close and reopen in a few seconds. Your settings and reports will be kept.')))) { return }
    [void](Start-Is -Baslik 'Güncelleme indiriliyor' -Parametre "$($Yeni.Surum)" -Kod {
            try {
                $Sync.GuncellemeBetigi = $null; $Sync.FarkliSurum = $null
                $y = Get-YeniSurum -Zorla   # önbellekteki eski bilgi yerine güncel indirme adresini al
                # Onaydan sonra daha yeni bir sürüm yayımlandıysa onu onaysız indirme; kullanıcıya yeniden sor
                if ($y -and "$($y.Surum)" -ne $P) { $Sync.FarkliSurum = $y }
                elseif ($y) { $Sync.GuncellemeBetigi = Get-GuncellemePaketi $y }
                $Sync.GuncellemeHatasi = $null
            } catch { $Sync.GuncellemeBetigi = $null; $Sync.GuncellemeHatasi = $_.Exception.Message }
        } -Bitince {
            if ($Sync.GuncellemeHatasi) { Show-Kutu (Get-UptodayText "Güncelleme yapılamadı:`n`n$($Sync.GuncellemeHatasi)`n`nDaha sonra tekrar deneyin." "The update failed:`n`n$($Sync.GuncellemeHatasi)`n`nTry again later.") 'Warning'; return }
            if ($Sync.FarkliSurum) { Show-GuncellemeBandi $Sync.FarkliSurum; Start-GuncellemeKurulumu $Sync.FarkliSurum; return }
            if (-not $Sync.GuncellemeBetigi) { $UI.GuncellemeBant.Visibility = 'Collapsed'; Show-Kutu (Get-UptodayText 'Uptoday zaten güncel.' 'Uptoday is already up to date.'); return }
            try {
                Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden `
                    -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$($Sync.GuncellemeBetigi)`" -Sessiz -BekleId $PID" -ErrorAction Stop
            } catch {
                $paketKlasoru = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $Sync.GuncellemeBetigi))
                Remove-GuncellemeKlasoru $paketKlasoru
                Show-Kutu (Get-UptodayText "Güncelleme kurulumu başlatılamadı: $($_.Exception.Message)" "Could not start the update installer: $($_.Exception.Message)") 'Warning'
                return
            }
            $Pencere.Close()
        })
}
