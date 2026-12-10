# =====================================================================================
#  Bakım adımları
# =====================================================================================
function Invoke-GeriYuklemeNoktasi {
    Yaz 'ADIM' (Get-UptodayText 'Sistem geri yükleme noktası' 'System restore point')
    $engel = Get-BakimAdimiEngeli 'GeriYukleme' (Get-BakimDurumu)
    if ($engel) { Uyari (Get-UptodayText "Geri yükleme noktası ertelendi: $engel" "Restore point deferred: $engel"); return }
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description "Uptoday $(Get-Date -Format 'yyyy-MM-dd HH:mm')" -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable uyarilar
        if ($uyarilar) { Bilgi 'Son 24 saat içinde zaten bir geri yükleme noktası var; yenisi oluşturulmadı.'; Tamam (Get-UptodayText 'Geri yükleme noktası mevcut (son 24 saat).' 'A restore point from the last 24 hours already exists.') }
        else { Tamam (Get-UptodayText 'Geri yükleme noktası oluşturuldu.' 'Restore point created.') }
    } catch {
        Uyari (Get-UptodayText "Geri yükleme noktası oluşturulamadı: $($_.Exception.Message)" "Could not create a restore point: $($_.Exception.Message)")
    }
}

function Invoke-WindowsUpdate {
    Yaz 'ADIM' 'Windows Update'
    $gecmisBaslangic = [DateTime]::UtcNow
    $gecmisPaketleri = @{}
    $gecmisDurum = 'İşlem tamamlandı'
    $gecmisNeden = $null
    $gecmisYeniden = $false
    try {
        $oturum = New-Object -ComObject Microsoft.Update.Session
        $oturum.ClientApplicationID = 'Uptoday'
        # "Microsoft Update" hizmeti: Office vb. diğer Microsoft ürünleri de güncellensin
        try {
            $sm = New-Object -ComObject Microsoft.Update.ServiceManager
            $sm.AddService2('7971f918-a847-4430-9279-4a52d1efe18d', 7, '') | Out-Null
        } catch {}

        Bilgi (Get-UptodayText 'Güncellemeler aranıyor (birkaç dakika sürebilir)...' 'Checking for updates. This can take a few minutes…')
        $sonuc = $oturum.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0")
        if ($sonuc.ResultCode -ne 2) {
            # Sonuç listesi eksik olabilir; "güncel" denmez, adım ayrı bir durumla raporlanır
            $script:AdimDurumu = 'Tarama tamamlanamadı'
            $gecmisDurum = $script:AdimDurumu
            $gecmisNeden = "Windows Update taraması eksik kaldı (kod $($sonuc.ResultCode))."
            Uyari (Get-UptodayText "Windows Update taraması tamamlanamadı (kod $($sonuc.ResultCode)); güncellemeler kontrol edilmedi. Bakımı daha sonra yeniden çalıştırın veya Ayarlar > Windows Update'ten denetleyin." "The Windows Update scan could not finish (code $($sonuc.ResultCode)). Updates were not checked. Run maintenance later or check Settings > Windows Update.")
            return
        }
        $liste = New-Object -ComObject Microsoft.Update.UpdateColl
        $istegeBagliSurucu = 0
        $ayriSurucu = 0
        foreach ($g in $sonuc.Updates) {
            $kayit = [pscustomobject]@{
                Ad=$g.Title; KB=@($g.KBArticleIDs | ForEach-Object { [string]$_ })
                Surucu=$g.Type -eq 2; Durum='Bekliyor'; Neden=$null; KurulumKodu=$null; KurulumHResult=$null; YenidenBaslat=$false
            }
            $gecmisPaketleri["$($g.Identity.UpdateID)"] = $kayit
            if ($g.BrowseOnly) {
                $kayit.Durum = 'Atlandı'
                $kayit.Neden = 'İsteğe bağlı veya önizleme paketi.'
                if ($g.Type -eq 2) { $istegeBagliSurucu++ }
                Bildir "Atlandı (isteğe bağlı/önizleme): $($g.Title)"
                continue
            }
            if ($g.Type -eq 2) {
                $ayriSurucu++
                $kayit.Durum = 'Atlandı'
                $kayit.Neden = 'Önerilen sürücüler uyumluluğu denetleyen ayrı sürücü göreviyle işlenir.'
                Bildir "Sürücü tam bakımda kurulmadı: $($g.Title)"
                continue
            }
            if (-not $g.EulaAccepted) { try { $g.AcceptEula() } catch {} }
            Bilgi "[Güncelleme] $($g.Title)"
            [void]$liste.Add($g)
        }
        # Üretici sürücüleri çoğu zaman isteğe bağlı gelir; mevcut sürücünün yerine geçebileceği için sormadan kurulmaz
        $script:BakimIstegeBagliSurucu = $istegeBagliSurucu
        if ($liste.Count -eq 0) {
            $gecmisDurum = if ($gecmisPaketleri.Count) { 'Bu kapsamda kurulacak paket bulunmadı' } else { 'Bu kapsamda güncelleme bulunmadı' }
            if ($istegeBagliSurucu) { Tamam "Zorunlu Windows güncellemeleri tamam. İsteğe bağlı $istegeBagliSurucu sürücü güncellemesini Uygulamalar > Sürücüler sekmesinden inceleyebilirsiniz." }
            elseif ($ayriSurucu) { Tamam "Kurulacak Windows yazılım güncellemesi yok. $ayriSurucu sürücü ayrı güncelleme görevine bırakıldı." }
            else { Tamam (Get-UptodayText 'Windows güncel, yüklenecek güncelleme yok.' 'Windows is up to date. There are no updates to install.') }
            return
        }
        if ($istegeBagliSurucu) { Bildir "$istegeBagliSurucu isteğe bağlı sürücü güncellemesi otomatik kurulmadı; Uygulamalar > Sürücüler sekmesinden inceleyebilirsiniz." }

        Bilgi (Get-UptodayText "$($liste.Count) güncelleme indiriliyor..." "Downloading $($liste.Count) updates…")
        $indirici = $oturum.CreateUpdateDownloader()
        $indirici.Updates = $liste
        [void]$indirici.Download()

        $kurulacak = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($g in $liste) {
            if ($g.IsDownloaded) { [void]$kurulacak.Add($g) }
            else {
                $kayit = $gecmisPaketleri["$($g.Identity.UpdateID)"]
                $kayit.Durum = 'İndirilemedi'
                $kayit.Neden = 'Windows Update indirmeyi tamamlamadı.'
                Uyari "İndirilemedi: $($g.Title)"
            }
        }
        if ($kurulacak.Count -eq 0) { $gecmisDurum = 'Tamamlanamadı'; Hata 'Güncellemeler indirilemedi. İnternet bağlantısını kontrol edin.'; return }

        Bilgi (Get-UptodayText "$($kurulacak.Count) güncelleme kuruluyor..." "Installing $($kurulacak.Count) updates…")
        $kurucu = $oturum.CreateUpdateInstaller()
        $kurucu.Updates = $kurulacak
        $kurSonuc = $kurucu.Install()

        $basarili = 0
        for ($i = 0; $i -lt $kurulacak.Count; $i++) {
            $sonPaket = $kurSonuc.GetUpdateResult($i)
            $kod = $sonPaket.ResultCode   # 2 = başarılı, 3 = uyarılarla başarılı
            $kayit = $gecmisPaketleri["$($kurulacak.Item($i).Identity.UpdateID)"]
            $kayit.KurulumKodu = [int]$kod
            $kayit.KurulumHResult = '0x{0:X8}' -f [int]$sonPaket.HResult
            $kayit.YenidenBaslat = [bool]$sonPaket.RebootRequired
            $kayit.Durum = if ($kod -eq 2) { 'Kuruldu' } elseif ($kod -eq 3) { 'Kurulum uyarılı' } else { 'Kurulamadı' }
            if ($kod -ne 2) { $kayit.Neden = "Windows Update kurulum sonucu $kod." }
            if ($kod -eq 2) { $basarili++ } elseif ($kod -eq 3) { $basarili++; Uyari "Uyarılarla kuruldu: $($kurulacak.Item($i).Title)" } else { Uyari "Kurulamadı: $($kurulacak.Item($i).Title)" }
        }
        $script:BakimKurulanWindows = $basarili
        if ($basarili -eq $liste.Count) { Tamam (Get-UptodayText "$basarili / $($liste.Count) Windows güncellemesi kuruldu." "Installed Windows updates: $basarili of $($liste.Count).") }
        else { Uyari (Get-UptodayText "$basarili / $($liste.Count) Windows güncellemesi kuruldu." "Installed Windows updates: $basarili of $($liste.Count).") }
        if ($kurSonuc.RebootRequired) {
            $gecmisYeniden = $true
            $script:YenidenBaslatGerekli = $true
            Uyari (Get-UptodayText 'Güncellemelerin tamamlanması için yeniden başlatma gerekiyor.' 'Restart your computer to finish installing updates.')
        }
    } catch {
        $gecmisDurum = 'Tamamlanamadı'
        $gecmisNeden = $_.Exception.Message
        Hata (Get-UptodayText "Windows Update hatası: $($_.Exception.Message)" "Windows Update error: $($_.Exception.Message)")
    } finally {
        foreach ($paket in $gecmisPaketleri.Values | Where-Object Durum -eq 'Bekliyor') {
            $paket.Durum = 'Doğrulanamadı'
            $paket.Neden = 'Bu paket için tamamlanan kurulum kaydı yok.'
        }
        $windowsPaketleri = @($gecmisPaketleri.Values | Where-Object { -not $_.Surucu })
        $surucuPaketleri = @($gecmisPaketleri.Values | Where-Object Surucu)
        Save-UptodayGuncellemeKaydi -Kaynak Windows -Baslangic $gecmisBaslangic -Paketler $windowsPaketleri -Durum $gecmisDurum -Neden $gecmisNeden -YenidenBaslat:$gecmisYeniden
        if ($surucuPaketleri.Count) {
            Save-UptodayGuncellemeKaydi -Kaynak Suruculer -Baslangic $gecmisBaslangic -Paketler $surucuPaketleri -Durum $gecmisDurum -Neden $gecmisNeden
        }
    }
}

function Invoke-SurucuKontrolu {
    Yaz 'ADIM' (Get-UptodayText 'Sürücü kontrolü' 'Driver check')

    $uretici = Get-SurucuUreticisi
    try {
        $aygitlar = @(Get-PnpDevice -PresentOnly -ErrorAction Stop)
        $sorunlu = @($aygitlar | Where-Object { $_.Status -eq 'Error' })
        Send-DonanimGeriBildirimi -Aygitlar $aygitlar
        foreach ($a in $sorunlu) {
            $ad = if ($a.FriendlyName) { $a.FriendlyName } else { 'Adı bilinmeyen aygıt' }
            $kod = [int]$a.ConfigManagerErrorCode
            # Kullanıcının kapattığı aygıt sorun sayılmaz (Aygıt Yöneticisi bunu da "hata" durumunda gösterir)
            if ($kod -eq 22) { Bilgi "Devre dışı bırakılmış aygıt: $ad [$($a.Class)]"; continue }
            # VID_0000: USB aygıtı kendini hiç tanıtamadı; sürücü değil kablo/giriş/aygıt sorunudur
            if ("$($a.InstanceId)" -cmatch '^USB\\VID_0000&') { Uyari "Sorunlu aygıt: $ad [$($a.Class)] — USB aygıtı kendini tanıtamadı. Aygıtı çıkarıp başka bir USB girişine takın; düzelmezse kabloyu ya da aygıtı başka bir bilgisayarda deneyin."; continue }
            $firma = Get-AygitFirmasi $a
            # Tanınmayan (çoğu eski ya da az bilinen) donanımda kimlik verilir; bununla internette sürücü aranabilir
            $donanim = if ($firma) { "; donanım: $firma" } else { "; donanım kimliği: $(Get-KisaKimlik $a.InstanceId) (bu kimlikle internette arayabilirsiniz)" }
            Uyari "Sorunlu aygıt: $ad [$($a.Class)] — $(Get-AygitSorunu $kod)$donanim. Sürücü için: $(Get-SurucuKaynagi $firma $uretici)"
        }
        if (-not $sorunlu.Count) { Tamam 'Aygıt Yöneticisi''nde hatalı aygıt yok.' }
    } catch { Uyari "Aygıtlar denetlenemedi: $($_.Exception.Message)" }

    $cpu = try { Get-CimInstance Win32_Processor -Property Name, Manufacturer -ErrorAction Stop | Select-Object -First 1 } catch { $null }
    if ($cpu) { Bilgi "İşlemci: $("$($cpu.Name)".Trim())" }
    else { Bildir 'İşlemci bilgisi doğrulanamadı.' }
    if (-not $uretici) { Bildir 'Bilgisayar üreticisi doğrulanamadı. Model uyumlu sürücüler için bilgisayarın ya da anakartın üreticisinin destek sayfasına bakın.' }
    elseif ($uretici.Sanal) { Bilgi 'Sanal makine: üretici sürücüsü gerekmez; sanal makine araçlarını (Guest Additions / VMware Tools) güncel tutun.' }
    else {
        $tur = if ($uretici.Kaynak -eq 'Anakart') { 'Anakart' } else { 'Bilgisayar' }
        $yer = if (-not $uretici.Arac) { 'üreticinin destek sayfası' } elseif ($uretici.Adres) { "$($uretici.Arac) ($($uretici.Adres))" } else { $uretici.Arac }
        Bildir "$tur üreticisi: $("$($uretici.Ad) $($uretici.Model)".Trim()). Model uyumlu sürücüler için: $yer"
    }
    if ($cpu.Manufacturer -match 'AMD') {
        Bildir 'AMD yonga seti (chipset) sürücüsü Windows Update ile gelmeyebilir; yılda 1-2 kez amd.com/support adresinden kontrol edin.'
    }

    $intelVar = $cpu.Manufacturer -match 'Intel'
    # @() dışarıda olmalı: try içindeki tek sonuç dizi olarak kalmaz ve .Count tek ekran kartında boş döner
    $gpuListe = @(try { Get-CimInstance Win32_VideoController -ErrorAction Stop } catch { })
    if (-not $gpuListe.Count) { Bildir 'Ekran kartı bilgisi doğrulanamadı.' }
    foreach ($gpu in $gpuListe) {
        $ad = "$($gpu.Name)".Trim()
        if (Test-TemelEkranSurucusu $gpu) { Hata "Ekran kartı için doğru sürücü kurulu değil ($ad). Sürücü için: $(Get-SurucuKaynagi (Get-DonanimFirmasi $gpu.PNPDeviceID) $uretici)"; continue }
        if ($ad -match 'Intel') { $intelVar = $true }
        $gun = 0; $tarihMetin = '?'
        if ($gpu.DriverDate) { $gun = [int]((Get-Date) - $gpu.DriverDate).TotalDays; $tarihMetin = $gpu.DriverDate.ToString('dd.MM.yyyy') }
        Bilgi "Ekran kartı: $ad | sürücü $($gpu.DriverVersion) ($tarihMetin)"

        # Firma önce donanım kimliğinden (eski ATI, Matrox, S3, SiS, VIA kartları dahil), sonra addan
        $firma = Get-DonanimFirmasi $gpu.PNPDeviceID
        if (-not $firma) { $firma = if ($ad -match 'NVIDIA|GeForce|Quadro') { 'NVIDIA' } elseif ($ad -match 'AMD|Radeon|\bATI\b|FirePro') { 'AMD' } elseif ($ad -match 'Intel') { 'Intel' } }
        if ($firma -like 'Intel*') { $intelVar = $true }
        $kaynak = if ($firma -like 'AMD*') { 'AMD Software: Adrenalin Edition' } else { Get-SurucuKaynagi $firma $uretici }

        # Üreticiler eski kartlara yeni sürücü yayımlamayı bırakır; o durumda eski sürücü normaldir, kullanıcı boşuna aramasın
        if ($gun -gt 1095) { Bildir "Ekran kartı sürücüsü $([math]::Floor($gun / 365)) yıllık ($ad). Kart eskiyse üretici artık yeni sürücü yayımlamıyor olabilir; bu durumda Windows Update'in sunduğu sürücü yeterlidir. Kontrol için: $kaynak" }
        elseif ($gun -gt 180) { Bildir "Ekran kartı sürücüsü $gun günlük ($ad). Güncel sürücü için: $kaynak" }
        else { Bildir "Ekran kartı sürüm tarihi: $tarihMetin ($ad). En yeni sürüm üretici üzerinden doğrulanabilir." }
    }

    # Sormadan program kurmuyoruz; yalnızca yönlendiriyoruz.
    if ($intelVar) {
        Bildir 'İsteğe bağlı sürücüleri Uygulamalar > Sürücüler bölümünde inceleyin. Intel sürücüleri için Intel Driver & Support Assistant aracını da kullanabilirsiniz.'
    }
}
