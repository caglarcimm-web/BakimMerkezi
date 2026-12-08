# =====================================================================================
#  Bakım adımları
# =====================================================================================
function Invoke-GeriYuklemeNoktasi {
    Yaz 'ADIM' 'Sistem geri yükleme noktası'
    $engel = Get-BakimAdimiEngeli 'GeriYukleme' (Get-BakimDurumu)
    if ($engel) { Uyari "Geri yükleme noktası ertelendi: $engel"; return }
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description "Uptoday $(Get-Date -Format 'yyyy-MM-dd HH:mm')" -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable uyarilar
        if ($uyarilar) { Bilgi 'Son 24 saat içinde zaten bir geri yükleme noktası var; yenisi oluşturulmadı.'; Tamam 'Geri yükleme noktası mevcut (son 24 saat).' }
        else { Tamam 'Geri yükleme noktası oluşturuldu.' }
    } catch {
        Uyari "Geri yükleme noktası oluşturulamadı: $($_.Exception.Message)"
    }
}

function Invoke-WindowsUpdate {
    Yaz 'ADIM' 'Windows Update'
    try {
        $oturum = New-Object -ComObject Microsoft.Update.Session
        $oturum.ClientApplicationID = 'Uptoday'
        # "Microsoft Update" hizmeti: Office vb. diğer Microsoft ürünleri de güncellensin
        try {
            $sm = New-Object -ComObject Microsoft.Update.ServiceManager
            $sm.AddService2('7971f918-a847-4430-9279-4a52d1efe18d', 7, '') | Out-Null
        } catch {}

        Bilgi 'Güncellemeler aranıyor (birkaç dakika sürebilir)...'
        $sonuc = $oturum.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0")
        if ($sonuc.ResultCode -ne 2) { Uyari "Windows Update taraması tam doğrulanamadı (kod $($sonuc.ResultCode))."; return }
        $liste = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($g in $sonuc.Updates) {
            if ($g.BrowseOnly) { Bilgi "Atlandı (isteğe bağlı/önizleme): $($g.Title)"; continue }
            if (-not $g.EulaAccepted) { try { $g.AcceptEula() } catch {} }
            $tur = if ($g.Type -eq 2) { 'Sürücü' } else { 'Güncelleme' }
            Bilgi "[$tur] $($g.Title)"
            [void]$liste.Add($g)
        }
        if ($liste.Count -eq 0) { Tamam 'Windows güncel, yüklenecek güncelleme yok.'; return }

        Bilgi "$($liste.Count) güncelleme indiriliyor..."
        $indirici = $oturum.CreateUpdateDownloader()
        $indirici.Updates = $liste
        [void]$indirici.Download()

        $kurulacak = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($g in $liste) { if ($g.IsDownloaded) { [void]$kurulacak.Add($g) } else { Uyari "İndirilemedi: $($g.Title)" } }
        if ($kurulacak.Count -eq 0) { Hata 'Güncellemeler indirilemedi. İnternet bağlantısını kontrol edin.'; return }

        Bilgi "$($kurulacak.Count) güncelleme kuruluyor..."
        $kurucu = $oturum.CreateUpdateInstaller()
        $kurucu.Updates = $kurulacak
        $kurSonuc = $kurucu.Install()

        $basarili = 0
        for ($i = 0; $i -lt $kurulacak.Count; $i++) {
            $kod = $kurSonuc.GetUpdateResult($i).ResultCode   # 2 = başarılı, 3 = uyarılarla başarılı
            if ($kod -eq 2) { $basarili++ } elseif ($kod -eq 3) { $basarili++; Uyari "Uyarılarla kuruldu: $($kurulacak.Item($i).Title)" } else { Uyari "Kurulamadı: $($kurulacak.Item($i).Title)" }
        }
        $script:BakimKurulanWindows = $basarili
        if ($basarili -eq $liste.Count) { Tamam "$basarili / $($liste.Count) Windows güncellemesi kuruldu." }
        else { Uyari "$basarili / $($liste.Count) Windows güncellemesi kuruldu." }
        if ($kurSonuc.RebootRequired) { $script:YenidenBaslatGerekli = $true; Uyari 'Güncellemelerin tamamlanması için yeniden başlatma gerekiyor.' }
    } catch {
        Hata "Windows Update hatası: $($_.Exception.Message)"
    }
}

function Invoke-SurucuKontrolu {
    Yaz 'ADIM' 'Sürücü kontrolü'

    try {
        $sorunlu = @(Get-PnpDevice -PresentOnly -ErrorAction Stop | Where-Object { $_.Status -eq 'Error' })
        if ($sorunlu.Count) { foreach ($a in $sorunlu) { Uyari "Sorunlu aygıt: $($a.FriendlyName) [$($a.Class)]" } }
        else { Tamam 'Aygıt Yöneticisi''nde hatalı aygıt yok.' }
    } catch { Uyari "Aygıtlar denetlenemedi: $($_.Exception.Message)" }

    $cpu = try { Get-CimInstance Win32_Processor -Property Name, Manufacturer -ErrorAction Stop | Select-Object -First 1 } catch { $null }
    $sistem = try { Get-CimInstance Win32_ComputerSystem -ErrorAction Stop } catch { $null }
    $pil = try { @(Get-CimInstance Win32_Battery -ErrorAction Stop).Count -gt 0 } catch { $false }
    if ($cpu) { Bilgi "İşlemci: $("$($cpu.Name)".Trim())" }
    else { Bildir 'İşlemci bilgisi doğrulanamadı.' }
    if ($pil -and $sistem.Manufacturer) { Bildir "Dizüstü bilgisayar: $($sistem.Manufacturer) $($sistem.Model). Öncelikle cihaz üreticisinin model uyumlu sürücülerini kontrol edin." }
    if ($cpu.Manufacturer -match 'AMD') {
        Bildir 'AMD yonga seti (chipset) sürücüsü Windows Update ile gelmeyebilir; yılda 1-2 kez amd.com/support adresinden kontrol edin.'
    }

    $intelVar = $cpu.Manufacturer -match 'Intel'
    $gpuListe = try { @(Get-CimInstance Win32_VideoController -ErrorAction Stop) } catch { @() }
    if (-not $gpuListe.Count) { Bildir 'Ekran kartı bilgisi doğrulanamadı.' }
    foreach ($gpu in $gpuListe) {
        $ad = "$($gpu.Name)".Trim()
        if ($ad -match 'Microsoft Basic Display|Microsoft Temel') { Hata "Ekran kartı için doğru sürücü kurulu değil ($ad)."; continue }
        if ($ad -match 'Intel') { $intelVar = $true }
        $gun = 0; $tarihMetin = '?'
        if ($gpu.DriverDate) { $gun = [int]((Get-Date) - $gpu.DriverDate).TotalDays; $tarihMetin = $gpu.DriverDate.ToString('dd.MM.yyyy') }
        Bilgi "Ekran kartı: $ad | sürücü $($gpu.DriverVersion) ($tarihMetin)"

        $kaynak = 'üreticinin sitesi'
        if     ($ad -match 'NVIDIA')     { $kaynak = 'NVIDIA App' }
        elseif ($ad -match 'AMD|Radeon') { $kaynak = 'AMD Software: Adrenalin Edition' }
        elseif ($ad -match 'Intel')      { $kaynak = 'Intel Driver & Support Assistant' }

        if ($gun -gt 180) { Bildir "Ekran kartı sürücüsü $gun günlük ($ad). Güncel sürücü için: $kaynak" }
        else { Bildir "Ekran kartı sürüm tarihi: $tarihMetin ($ad). En yeni sürüm üretici üzerinden doğrulanabilir." }
    }

    # Sormadan program kurmuyoruz; yalnızca yönlendiriyoruz.
    if ($intelVar) {
        Bildir 'Intel sürücüleri için Araçlar sayfasındaki "Intel sürücü tarayıcısı"nı açabilirsiniz.'
    }
}
