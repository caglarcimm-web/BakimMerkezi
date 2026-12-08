# --- Sağlık kontrolü -------------------------------------------------------------------
function Invoke-SaglikKontrolu {
    Yaz 'ADIM' 'Windows sağlık kontrolü'

    $os = Get-CimInstance Win32_OperatingSystem
    $acik = (Get-Date) - $os.LastBootUpTime
    if ($acik.Days -ge 7) { Uyari "Bilgisayar $($acik.Days) gündür yeniden başlatılmamış." }

    foreach ($d in Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3') {
        if (-not $d.Size -or $null -eq $d.FreeSpace) { Bildir "$($d.DeviceID) boş alanı doğrulanamadı."; continue }
        $yuzde = [math]::Round(($d.FreeSpace / $d.Size) * 100)
        $bos = [math]::Round($d.FreeSpace / 1GB, 1)
        $alan = Get-DiskAlanDurumu $d.DeviceID ($d.Size/1GB) ($d.FreeSpace/1GB)
        if ($alan -in 'Kritik','Az') { Uyari "$($d.DeviceID) sürücüsünde az yer var: $bos GB (%$yuzde boş)" }
        else { Tamam "$($d.DeviceID) boş alan: $bos GB (%$yuzde)" }
    }

    foreach ($d in Get-PhysicalDisk -ErrorAction SilentlyContinue) {
        $ek = ''
        try {
            $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop
            if ($rc.Temperature) { $ek += " | $($rc.Temperature)°C"; if ($rc.Temperature -ge 70) { Uyari "Disk çok sıcak: $($d.FriendlyName) $($rc.Temperature)°C" } }
            if ("$($d.MediaType)" -eq 'SSD' -and $null -ne $rc.Wear -and $rc.Wear -ge 0 -and $rc.Wear -le 100) { $ek += " | aşınma %$($rc.Wear)"; if ($rc.Wear -ge 80) { Uyari "Disk ömrünün sonuna yaklaşıyor: $($d.FriendlyName) (%$($rc.Wear)). Yedek alın." } }
        } catch {}
        if ("$($d.HealthStatus)" -eq 'Healthy') { Tamam "Disk sağlıklı: $($d.FriendlyName)$ek" }
        elseif ("$($d.HealthStatus)" -in 'Warning', 'Unhealthy') { Hata "Disk sorunlu: $($d.FriendlyName) ($($d.HealthStatus))$ek. Hemen yedek alın!" }
        else { Bilgi "Disk sağlık durumu okunamadı: $($d.FriendlyName) ($($d.HealthStatus))$ek" }
    }

    try {
        $tarama = Repair-Volume -DriveLetter $env:SystemDrive.TrimEnd(':') -Scan -ErrorAction Stop
        if ("$tarama" -eq 'NoErrorsFound') { Tamam 'Sistem diski dosya sistemi hatasız.' }
        else { Uyari "Dosya sistemi taraması: $tarama. Gerekirse $env:SystemDrive sürücüsü için Windows hata denetimini kullanın." }
    } catch { Bilgi "Dosya sistemi taranamadı: $($_.Exception.Message)" }

    $engel = Get-BakimAdimiEngeli 'Onarim' (Get-BakimDurumu)
    if ($engel) { Uyari "DISM/SFC ertelendi: $engel" } else {
    Bilgi 'DISM: Windows görüntüsü denetleniyor ve onarılıyor (10-20 dakika sürebilir)...'
    $kod = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/RestoreHealth', '/NoRestart')
    if ($kod -eq 0) { Tamam 'DISM: Windows görüntüsü sağlıklı.' }
    elseif ($kod -eq 3010) { Tamam 'DISM: onarım yapıldı (yeniden başlatma gerekiyor).'; $script:YenidenBaslatGerekli = $true }
    else { Hata "DISM tamamlanamadı (kod $kod). Ayrıntı: C:\Windows\Logs\DISM\dism.log" }

    Bilgi 'SFC: sistem dosyaları denetleniyor...'
    $kod = Invoke-Harici "$env:SystemRoot\System32\sfc.exe" @('/scannow') -Utf16
    if ($kod -eq 0) { Bildir 'SFC tamamlandı. Onarım yapılıp yapılmadığını doğrulamak için CBS.log dosyasını inceleyin.' }
    else { Uyari "SFC bozuk dosya bulmuş olabilir (kod $kod). Ayrıntı: $env:SystemRoot\Logs\CBS\CBS.log" }
    }

    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        if (-not $mp.AMRunningMode -or "$($mp.AMRunningMode)" -eq 'Normal') {
            Bilgi 'Windows Defender virüs tanımları güncelleniyor...'
            try { Update-MpSignature -ErrorAction Stop }
            catch { Uyari "Defender virüs tanımları güncellenemedi: $($_.Exception.Message)" }
            $mp = Get-MpComputerStatus -ErrorAction Stop
        }
        if ($mp.AMRunningMode -and "$($mp.AMRunningMode)" -ne 'Normal') {
            Bildir "Defender normal modda değil ($($mp.AMRunningMode)). Etkin güvenlik sağlayıcısını Windows Güvenliği üzerinden doğrulayın."
        } else {
            if ($mp.RealTimeProtectionEnabled -eq $true) { Tamam 'Defender gerçek zamanlı koruma açık, tanımlar güncel.' }
            elseif ($mp.RealTimeProtectionEnabled -eq $false) { Hata 'Defender gerçek zamanlı koruma KAPALI!' }
            else { Uyari 'Defender gerçek zamanlı koruma durumu doğrulanamadı.' }
            $engel = Get-BakimAdimiEngeli 'VirusTarama' (Get-BakimDurumu)
            if ($engel) { Uyari "Hızlı tarama ertelendi: $engel" } else {
            Bilgi 'Hızlı virüs taraması yapılıyor...'
            Start-MpScan -ScanType QuickScan -ErrorAction Stop
            $tehdit = @(Get-MpThreatDetection -ErrorAction Stop | Where-Object { $_.InitialDetectionTime -gt (Get-Date).AddDays(-1) })
            if ($tehdit.Count) { Hata "Son 24 saatte $($tehdit.Count) tehdit algılandı! Windows Güvenliği'ni açın." }
            else { Tamam 'Hızlı virüs taramasında tehdit bulunmadı.' }
            }
        }
    } catch {
        Uyari "Defender kullanılamadı (başka bir antivirüs kurulu olabilir): $($_.Exception.Message)"
    }

    Invoke-OlayGunluguKontrolu
    Invoke-BaslangicKontrolu

    if (Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue) {
        $pil = Join-Path (Get-RaporKlasoru) "Pil_$(Get-Date -Format 'yyyy-MM-dd_HH-mm').html"
        [void](Invoke-Harici "$env:SystemRoot\System32\powercfg.exe" @('/batteryreport', '/output', $pil) -Sessiz)
        if (Test-Path $pil) { Tamam "Pil raporu oluşturuldu: $pil" }
    }

    if (Test-YenidenBaslatmaBekliyor) { $script:YenidenBaslatGerekli = $true; Uyari 'Windows yeniden başlatma bekliyor.' }
}

function Invoke-OlayGunluguKontrolu {
    $olayHatasi = $null
    try { $olaylar = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddDays(-7) } -ErrorAction SilentlyContinue -ErrorVariable olayHatasi) }
    catch { Uyari "Olay günlüğü doğrulanamadı: $($_.Exception.Message)"; return }
    # "Kayıt yok" hatası temiz sonuçtur; erişim reddi gibi diğer hatalarda başarı gösterilmesin
    $okumaHatasi = @($olayHatasi | Where-Object { $_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*' }) | Select-Object -First 1
    if ($okumaHatasi) { Uyari "Olay günlüğü doğrulanamadı: $($okumaHatasi.Exception.Message)"; return }
    # Windows'un hemen her bilgisayarda ürettiği zararsız kayıtlar
    $gurultu = @('Microsoft-Windows-DistributedCOM', 'Microsoft-Windows-Windows Firewall With Advanced Security', 'EventLog')
    $onemli = @($olaylar | Where-Object { $gurultu -notcontains $_.ProviderName })
    Bilgi "Olay günlüğü (7 gün): $($olaylar.Count) hata kaydı, zararsızlar çıkarılınca $($onemli.Count)."

    $kapanma  = @($onemli | Where-Object { $_.Id -eq 41 -and $_.ProviderName -eq 'Microsoft-Windows-Kernel-Power' }).Count
    $donanim  = @($onemli | Where-Object { $_.ProviderName -eq 'Microsoft-Windows-WHEA-Logger' }).Count
    $diskHata = @($onemli | Where-Object { $_.ProviderName -in 'disk', 'Ntfs', 'storahci', 'stornvme' }).Count
    $mavi     = @($onemli | Where-Object { $_.Id -eq 1001 -and $_.ProviderName -eq 'Microsoft-Windows-WER-SystemErrorReporting' }).Count

    if ($kapanma)  { Uyari "Son 7 günde $kapanma kez beklenmedik kapanma (elektrik kesintisi / donma / güç düğmesi)." }
    if ($donanim)  { Hata  "$donanim donanım hatası (WHEA) kaydı var. İşlemci, RAM veya ekran kartını kontrol ettirin." }
    if ($diskHata) { Uyari "$diskHata disk / dosya sistemi hata kaydı var. Yedeklerinizi kontrol edin." }
    if ($mavi)     { Hata  "Son 7 günde $mavi kez mavi ekran (BSOD) oluşmuş." }

    $hizmetler = @($onemli | Where-Object { $_.ProviderName -eq 'Service Control Manager' } |
        ForEach-Object { if ($_.Properties.Count -gt 0) { "$($_.Properties[0].Value)" } } |
        Group-Object | Sort-Object Count -Descending | Select-Object -First 5)
    foreach ($h in $hizmetler) { Bilgi ("Hizmet sorunu: {0} ({1} kez)" -f $h.Name, $h.Count) }

    if (-not ($kapanma -or $donanim -or $diskHata -or $mavi)) {
        Tamam 'Olay günlüğünde ciddi sorun yok (kapanma, mavi ekran, donanım / disk hatası).'
    }
}

function Invoke-BaslangicKontrolu {
    $script:BaslangicProgramlari.Clear()
    $liste = @(Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue |
               Where-Object { $_.Name -and $_.Name -ne 'desktop.ini' } | Sort-Object Name -Unique)
    foreach ($p in $liste) { $script:BaslangicProgramlari.Add([pscustomobject]@{ Ad = $p.Name; Komut = $p.Command }) }
    Bilgi "Açılışta çalışan program sayısı: $($liste.Count)"
    if ($liste.Count -gt 12) { Bildir "Açılışta $($liste.Count) program çalışıyor. Gereksizleri Uptoday'deki Başlangıç sayfasından kapatabilirsiniz." }
}
