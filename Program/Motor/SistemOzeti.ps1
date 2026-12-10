# =====================================================================================
#  Sistem özeti ve sağlık puanı (Genel Bakış ekranı)
# =====================================================================================
function Test-YenidenBaslatmaBekliyor {
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
}

# Read current conditions, not the cached inventory. Unknown measurements stay unknown.
function Get-BakimDurumu {
    $pilDusuk = $false
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $guc = [System.Windows.Forms.SystemInformation]::PowerStatus
        $pilDusuk = ($guc.PowerLineStatus -eq 'Offline' -and -not ($guc.BatteryChargeStatus -band [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) -and $guc.BatteryLifePercent -ge 0 -and $guc.BatteryLifePercent -le 0.20)
    } catch {}
    $bos = $null
    try {
        $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
        if ($null -ne $disk.FreeSpace -and $disk.Size -gt 0) { $bos = [double]$disk.FreeSpace / 1GB }
    } catch {}
    $yeniden = try { [bool](Test-YenidenBaslatmaBekliyor) } catch { $false }
    [pscustomobject]@{ DusukPil=$pilDusuk; SistemBosGB=$bos; YenidenBaslat=$yeniden }
}

function Get-BakimAdimiEngeli($Adim,$Durum) {
    if ($Adim -notin 'WindowsUpdate','Uygulama','GeriYukleme','Onarim','BilesenTemizligi','VirusTarama') { return }
    if ($Durum.DusukPil) { return (Get-UptodayText 'Pil seviyesi düşük ve bilgisayar prize bağlı değil. Güç bağlayıp yeniden deneyin.' 'The battery is low and the computer is unplugged. Connect power and try again.') }
    if ($Durum.YenidenBaslat -and $Adim -in 'WindowsUpdate','Onarim','BilesenTemizligi') { return (Get-UptodayText 'Bekleyen Windows işlemleri var; önce yeniden başlatın.' 'Windows has pending operations. Restart first.') }
    if ($null -ne $Durum.SistemBosGB -and $Durum.SistemBosGB -lt 5 -and $Adim -in 'WindowsUpdate','Uygulama','GeriYukleme','Onarim') { return (Get-UptodayText 'Sistem diskinde 5 GB altında boş alan var. Önce yer açın.' 'The system drive has less than 5 GB of free space. Free up space first.') }
}

function Get-DiskAlanDurumu($Harf,$ToplamGB,$BosGB) {
    if ($null -eq $BosGB -or $null -eq $ToplamGB -or $ToplamGB -le 0 -or $BosGB -lt 0 -or $BosGB -gt $ToplamGB) { return 'Bilinmiyor' }
    $oran = $BosGB / $ToplamGB
    if ($Harf -ieq $env:SystemDrive) {
        if ($BosGB -lt 5) { return 'Kritik' }
        if ($BosGB -lt 15 -or ($oran -le 0.05 -and $BosGB -lt 30)) { return 'Az' }
    } else {
        if ($oran -le 0.05 -and $BosGB -lt 5) { return 'Kritik' }
        if ($oran -le 0.10 -and $BosGB -lt 15) { return 'Az' }
    }
    return 'Normal'
}

# Son Windows (işletim sistemi) güncellemesinden bu yana geçen gün. Get-HotFix yalnızca sistem güncellemelerini listeler;
# her gün gelen Defender tanım güncellemeleri sayılmaz. Doğrulanamazsa boş döner (bilinmeyen, iyi sayılmaz ama cezalandırılmaz).
function Get-SonWindowsGuncellemeGunu {
    $tarih = try { @(Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | ForEach-Object { [datetime]$_.InstalledOn }) | Sort-Object -Descending | Select-Object -First 1 } catch { $null }
    if (-not $tarih -or $tarih -gt (Get-Date).AddDays(1)) { return $null }
    [int]((Get-Date) - $tarih).TotalDays
}

# Geçici dosya klasörlerinin yaklaşık boyutu (GB). Hızlı tahmin: süre ve dosya sayısı sınırlı; sınıra ulaşılırsa gerçek boyut daha büyüktür.
function Get-GeciciDosyaGB {
    param([string[]]$Klasorler = @($env:TEMP, (Join-Path $env:SystemRoot 'Temp')), [int]$EnCokDosya = 100000, [int]$EnCokMs = 4000)
    $bayt = 0L; $sayi = 0; $sure = [Diagnostics.Stopwatch]::StartNew()
    $yigin = New-Object System.Collections.Generic.Stack[string]
    foreach ($k in @($Klasorler | Where-Object { $_ } | Select-Object -Unique)) { if ([IO.Directory]::Exists($k)) { $yigin.Push($k) } }
    while ($yigin.Count -and $sayi -lt $EnCokDosya -and $sure.ElapsedMilliseconds -lt $EnCokMs) {
        $d = New-Object IO.DirectoryInfo ($yigin.Pop())
        try {
            foreach ($o in $d.EnumerateFileSystemInfos()) {
                # Bağlantı noktalarına (junction) girilmez; başka diske ya da döngüye gidebilir
                if ($o.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                if ($o -is [IO.DirectoryInfo]) { $yigin.Push($o.FullName) } else { $bayt += $o.Length; $sayi++ }
            }
        } catch {}   # erişilemeyen klasör atlanır
    }
    [math]::Round($bayt / 1GB, 1)
}

# Hızlı ek denetimler (birkaç saniye). Okunamayan değer $null kalır ve puanı etkilemez.
function Get-PilKapasiteOrani($Tasarim, $Dolu) {
    if (-not $Tasarim -or @($Tasarim).Count -ne @($Dolu).Count) { return }
    $toplam = 0.0
    $mevcut = 0.0
    $gorulen = @{}
    foreach ($pil in $Tasarim) {
        $id = "$($pil.InstanceName)"
        if (-not $id -or $gorulen.ContainsKey($id)) { return }
        $gorulen[$id] = $true
        $kayit = @($Dolu | Where-Object InstanceName -eq $id)
        if ($kayit.Count -ne 1) { return }
        $ilk = [double]$pil.DesignedCapacity
        $tam = [double]$kayit[0].FullChargedCapacity
        if ($ilk -le 0 -or $tam -le 0 -or $ilk -ge 4294967295 -or $tam -ge 4294967295) { return }
        $toplam += $ilk
        $mevcut += $tam
    }
    if ($toplam -gt 0) { [int][math]::Min(100.0, [math]::Round(100 * $mevcut / $toplam)) }
}

function Get-PilSaglikOlcumu {
    try {
        $tasarimlar = @(Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -ErrorAction Stop)
        $kapasiteler = @(Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop)
        Get-PilKapasiteOrani $tasarimlar $kapasiteler
    } catch { return $null }
}

function Get-KaynakYuku([int]$OrnekSayisi = 3) {
    $islemci = @()
    $bellek = @()
    for ($i=0; $i -lt $OrnekSayisi; $i++) {
        if ($i) { Start-Sleep -Seconds 1 }
        try {
            $yuk = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop).PercentProcessorTime
            if ($null -ne $yuk -and $yuk -ge 0 -and $yuk -le 100) { $islemci += [double]$yuk }
        } catch {}
        try {
            $os = Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize,FreePhysicalMemory -ErrorAction Stop
            if ($os.TotalVisibleMemorySize -gt 0 -and $null -ne $os.FreePhysicalMemory -and $os.FreePhysicalMemory -ge 0 -and $os.FreePhysicalMemory -le $os.TotalVisibleMemorySize) {
                $bellek += 100 * (1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize)
            }
        } catch {}
    }
    [pscustomobject]@{
        Islemci = if ($islemci.Count -eq $OrnekSayisi) { [math]::Round(($islemci | Measure-Object -Average).Average) } else { $null }
        Bellek = if ($bellek.Count -eq $OrnekSayisi) { [math]::Round(($bellek | Measure-Object -Average).Average) } else { $null }
        IslemciYuksek = $islemci.Count -eq 3 -and ($islemci | Measure-Object -Minimum).Minimum -ge 90
        BellekYuksek = $bellek.Count -eq 3 -and ($bellek | Measure-Object -Minimum).Minimum -ge 90
    }
}

function Get-DiskSensorleri($Disk) {
    $rc = try { $Disk | Get-StorageReliabilityCounter -ErrorAction Stop } catch { $null }
    [pscustomobject]@{
        Sicaklik = if ($rc.Temperature -gt 0 -and $rc.Temperature -le 125) { $rc.Temperature } else { $null }
        Asinma = if ("$($Disk.MediaType)" -eq 'SSD' -and $null -ne $rc.Wear -and $rc.Wear -ge 0 -and $rc.Wear -le 100) { $rc.Wear } else { $null }
    }
}

function Get-KapanmaOzeti($Olaylar) {
    $mavi = @($Olaylar | Where-Object { $_.Id -eq 1001 -and $_.ProviderName -eq 'Microsoft-Windows-WER-SystemErrorReporting' })
    $ani = 0
    foreach ($olay in $Olaylar) {
        if ($olay.Id -ne 41 -or $olay.ProviderName -ne 'Microsoft-Windows-Kernel-Power') { continue }
        $kod = if ($olay.Properties.Count) { $olay.Properties[0].Value }
        if ($kod -gt 0 -and $olay.TimeCreated -and ($mavi | Where-Object {
            $_.TimeCreated -and [math]::Abs(($_.TimeCreated - $olay.TimeCreated).TotalMinutes) -le 5
        })) { continue }
        $ani++
    }
    [pscustomobject]@{ Mavi=$mavi.Count; Ani=$ani; Toplam=$mavi.Count + $ani }
}

function Get-EkSaglikDenetimleri($Nt, $FizikselDisk) {
    $s = @{ DestekBitti = $null; GuvenlikDuvariKapali = $null; UacKapali = $null; CokmeSayisi = $null; SorunluAygit = $null; PilSagligi = $null; SistemDiskiHDD = $null }

    # Windows 10 ve öncesi 14.10.2025'ten beri güvenlik güncellemesi almıyor (LTSC/IoT ve sunucu sürümleri hariç)
    if ("$($Nt.CurrentBuild)" -as [int]) { $s.DestekBitti = ([int]$Nt.CurrentBuild -lt 22000) -and "$($Nt.EditionID)" -notmatch 'EnterpriseS|IoT|Server' -and "$($Nt.ProductName)" -notmatch 'Server' }

    try {
        $kapali = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { "$($_.Enabled)" -eq 'False' })
        $baska = $false
        if ($kapali.Count) {
            # Başka bir güvenlik duvarı etkinse Windows Güvenlik Duvarı'nın kapalı olması normaldir
            $baska = [bool]@(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName FirewallProduct -ErrorAction SilentlyContinue |
                Where-Object { ((([int]$_.productState) -shr 12) -band 0xF) -eq 1 }).Count
        }
        $s.GuvenlikDuvariKapali = $kapali.Count -gt 0 -and -not $baska
    } catch {}

    $lua = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name EnableLUA -ErrorAction SilentlyContinue).EnableLUA
    if ($null -ne $lua) { $s.UacKapali = [int]$lua -eq 0 }

    # Son 7 günde mavi ekran (BugCheck 1001) ya da beklenmedik kapanma (Kernel-Power 41)
    try {
        $olaylar = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001; StartTime = (Get-Date).AddDays(-7)
            ProviderName = 'Microsoft-Windows-Kernel-Power', 'Microsoft-Windows-WER-SystemErrorReporting' } -ErrorAction Stop)
        $s.CokmeSayisi = (Get-KapanmaOzeti $olaylar).Toplam
    } catch { if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') { $s.CokmeSayisi = 0 } }

    # 22 = kullanıcının kapattığı aygıt; sorun sayılmaz
    try { $s.SorunluAygit = @(Get-CimInstance Win32_PnPEntity -Filter 'Present=TRUE AND ConfigManagerErrorCode <> 0 AND ConfigManagerErrorCode <> 22' -ErrorAction Stop).Count } catch {}

    $s.PilSagligi = Get-PilSaglikOlcumu

    try {
        $no = (Get-Partition -DriveLetter $env:SystemDrive[0] -ErrorAction Stop | Select-Object -First 1).DiskNumber
        $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.DeviceId)" -eq "$no" } | Select-Object -First 1
        if ($pd -and "$($pd.MediaType)" -in 'HDD', 'SSD') { $s.SistemDiskiHDD = "$($pd.MediaType)" -eq 'HDD' }
    } catch {}
    return $s
}

# Sağlık puanı ancak kullanıcı tarattıktan (ya da bakım yaptıktan) sonra gösterilir
function Get-SaglikTaramasi {
    $yol = Join-Path $script:Veri 'Tarama.json'
    if (-not (Test-Path $yol)) { return $null }
    try { $t = Get-Content $yol -Raw -Encoding UTF8 | ConvertFrom-Json; if ($t.Tarih -as [datetime]) { return $t } } catch {}
    return $null
}
function Save-SaglikTaramasi($Ozet, [switch]$PassThru) {
    $kayit = [pscustomobject]@{ Tarih = (Get-Date).ToString('o'); Puan = $Ozet.Puan; UygulamaGuncelleme = $Ozet.UygulamaGuncelleme; UygulamaTaramaDurumu = $Ozet.UygulamaTaramaDurumu }
    if (-not $script:SaltOkunur) {
        $kayit | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $script:Veri 'Tarama.json') -Encoding UTF8 -ErrorAction Stop
    }
    if ($PassThru) { $kayit }
}

function Get-SistemOzeti {
    param([switch]$Tarama)   # Tarama: uygulama güncellemelerini de sayar (winget, 10-60 sn) ve sonucu kaydeder
    $os  = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $cpu = Get-CimInstance Win32_Processor -Property Name, Manufacturer -ErrorAction Stop | Select-Object -First 1   # özellik listesi olmadan ~1 sn sürer
    $cs  = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    if (-not $os -or -not $os.TotalVisibleMemorySize -or -not $os.LastBootUpTime) { throw 'Sistem bilgileri doğrulanamadı.' }
    $nt  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $acik = (Get-Date) - $os.LastBootUpTime
    $yuk = if ($Tarama) { Get-KaynakYuku } else { Get-KaynakYuku 1 }

    $diskler = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object { $_.Size } | ForEach-Object {
        $toplam = [double]$_.Size
        [pscustomobject]@{
            Harf       = $_.DeviceID
            Etiket     = $_.VolumeName
            AlanDurumu = if ($null -ne $_.FreeSpace) { Get-DiskAlanDurumu $_.DeviceID ($toplam / 1GB) ($_.FreeSpace / 1GB) } else { 'Bilinmiyor' }
            ToplamGB   = [math]::Round($toplam / 1GB, 0)
            BosGB      = $(if ($null -ne $_.FreeSpace -and $_.FreeSpace -ge 0 -and $_.FreeSpace -le $toplam) { [math]::Round($_.FreeSpace / 1GB, 1) } else { $null })
            DoluYuzde  = $(if ($null -ne $_.FreeSpace -and $_.FreeSpace -ge 0 -and $_.FreeSpace -le $toplam) { [math]::Round((1 - $_.FreeSpace / $toplam) * 100) } else { $null })
        }
    })

    $fiziksel = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object {
        $sensor = Get-DiskSensorleri $_
        [pscustomobject]@{
            Ad       = $_.FriendlyName
            Saglik   = "$($_.HealthStatus)"
            Tur      = "$($_.MediaType)"
            BoyutGB  = [math]::Round($_.Size / 1GB, 0)
            Sicaklik = $sensor.Sicaklik
            Asinma   = $sensor.Asinma
        }
    })

    $defAcik = $null; $defImzaGun = $null; $defModu = 'Bilinmiyor'
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        # Başka antivirüs varken Defender pasif çalışır; bu "kapalı" değildir
        $defModu = if ($mp.AMRunningMode) { "$($mp.AMRunningMode)" } elseif ($null -ne $mp.RealTimeProtectionEnabled) { 'Normal' } else { 'Bilinmiyor' }
        if ($defModu -eq 'Normal' -and $null -ne $mp.RealTimeProtectionEnabled) { $defAcik = [bool]$mp.RealTimeProtectionEnabled }
        if ($null -ne $defAcik -and $mp.AntivirusSignatureLastUpdated) { $defImzaGun = [int]((Get-Date) - $mp.AntivirusSignatureLastUpdated).TotalDays }
    } catch {}
    # Defender açık değilse Windows Güvenlik Merkezi'nde etkin başka bir antivirüs var mı? (varsa koruma kapalı sayılmaz)
    $digerAntivirus = $null
    if ($defAcik -ne $true) {
        try {
            $digerAntivirus = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop |
                Where-Object { $_.displayName -notmatch 'Windows Defender|Microsoft Defender' -and ((([int]$_.productState) -shr 12) -band 0xF) -eq 1 } |
                ForEach-Object { "$($_.displayName)" }) -join ', '
            if (-not $digerAntivirus) { $digerAntivirus = $null }
        } catch {}
    }

    $surucuUreticisi = try { Get-SurucuUreticisi -Sistem $cs } catch { $null }
    $aygitlar = try {
        @(Get-CimInstance Win32_PnPEntity -Filter "Present=TRUE AND (PNPClass='Display' OR PNPClass='Net')" -Property DeviceID,PNPClass -ErrorAction Stop)
    } catch { @() }
    $uygulamalar = try { @(Get-StartApps -ErrorAction Stop) } catch { @() }
    $surucuAraclari = @(Get-SurucuAraclari $surucuUreticisi $cpu.Manufacturer $aygitlar $uygulamalar)

    $ekranKartlari = @(Get-CimInstance Win32_VideoController | ForEach-Object {
        $tarih = if ($_.DriverDate) { $_.DriverDate.ToString('dd.MM.yyyy') } else { '?' }
        "$("$($_.Name)".Trim()) (sürücü $tarih)"
    })

    $isletim = "$($os.Caption)".Replace('Microsoft ', '')
    if ($nt.DisplayVersion) { $isletim += " $($nt.DisplayVersion)" }
    $derleme = "$($nt.CurrentBuild)"
    if ($nt.UBR) { $derleme += ".$($nt.UBR)" }

    $ozet = [pscustomobject]@{
        Bilgisayar     = $env:COMPUTERNAME
        Kullanici      = $env:USERNAME
        Model          = "$($cs.Manufacturer) $($cs.Model)".Trim()
        Isletim        = $isletim
        Derleme        = $derleme
        Islemci        = "$($cpu.Name)".Trim()
        IslemciUretici = "$($cpu.Manufacturer)"
        SurucuUreticisi = $surucuUreticisi
        SurucuAraclari = $surucuAraclari
        RamGB          = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        RamKullanim    = $yuk.Bellek
        IslemciYuku    = $yuk.Islemci
        KaynakYuku     = $yuk
        EkranKartlari  = $ekranKartlari
        AcikGun        = $acik.Days
        AcikSaat       = $acik.Hours
        Diskler        = $diskler
        FizikselDisk   = $fiziksel
        DefenderAcik   = $defAcik
        DefenderModu   = $defModu
        DigerAntivirus = $digerAntivirus
        DefenderImzaGun = $defImzaGun
        YenidenBaslat  = Test-YenidenBaslatmaBekliyor
        SonBakim       = Get-SonBakimDurumu
        SonGuncellemeGun = Get-SonWindowsGuncellemeGunu
        GeciciGB       = $(try { Get-GeciciDosyaGB } catch { $null })
        Haftalik       = Get-HaftalikBakim
        SonTarama      = Get-SaglikTaramasi
        UygulamaGuncelleme = $null
        UygulamaTaramaDurumu = $null
        Puan           = 100
        Oneriler       = @()
    }
    foreach ($k in ($ek = Get-EkSaglikDenetimleri $nt $fiziksel).Keys) { $ozet | Add-Member -NotePropertyName $k -NotePropertyValue $ek[$k] }
    if ($Tarama) {
        $u = Get-UygulamaTaramaSonucu
        $ozet.UygulamaTaramaDurumu = $u.Durum
        if ($u.Durum -eq 'Tamam') { $ozet.UygulamaGuncelleme = @($u.Liste).Count }
    } elseif ($ozet.SonTarama -and [datetime]$ozet.SonTarama.Tarih -gt (Get-Date).AddDays(-7) -and
              -not ($ozet.SonBakim.Tarih -as [datetime] -and [datetime]$ozet.SonBakim.Tarih -gt [datetime]$ozet.SonTarama.Tarih)) {
        # shortcut: Uygulamalar sekmesinden yapılan güncellemeler bu sayıyı düşürmez; bir sonraki taramaya ya da bakıma kadar (en çok 7 gün) eski sayı kullanılır
        $ozet.UygulamaGuncelleme = $ozet.SonTarama.UygulamaGuncelleme
        $ozet.UygulamaTaramaDurumu = $ozet.SonTarama.UygulamaTaramaDurumu
    }
    Set-SaglikPuani $ozet
    if ($Tarama) { $ozet.SonTarama = Save-SaglikTaramasi $ozet -PassThru }
    return $ozet
}

function Get-KayitliSistemOzeti {
    param([switch]$Yenile)

    $dosyaAdi = 'SistemOzeti.json'
    if (-not $Yenile) {
        $kayit = try {
            $yol = Join-Path (Get-UptodayUserHistoryFolder) $dosyaAdi
            $dosya = Get-Item -LiteralPath $yol -ErrorAction Stop
            if ($dosya -is [IO.FileInfo] -and $dosya.Length -le 1MB -and
                -not ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Get-Content -LiteralPath $yol -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            }
        } catch { $null }
        if ($kayit.Sema -eq 1 -and ($kayit.Tarih -as [datetime]) -and
            $kayit.Ozet.Isletim -and $kayit.Ozet.RamGB -gt 0) {
            $ozet = $kayit.Ozet
            $ozet | Add-Member -NotePropertyMembers @{ SonBakim=(Get-SonBakimDurumu); Haftalik=(Get-HaftalikBakim); Oneriler=@() } -Force
            Set-SaglikPuani $ozet  # Öneriler kayıtlı ölçümlerden, arayüzün geçerli dilinde oluşturulur.
            $ozet | Add-Member -NotePropertyName OlcumZamani -NotePropertyValue ([datetime]$kayit.Tarih)
            return $ozet
        }
    }

    $ozet = Get-SistemOzeti -Tarama:$Yenile
    $tarih = Get-Date
    try {
        $yol = Join-Path (Get-UptodayUserHistoryFolder -Olustur) $dosyaAdi
        $veri = $ozet | Select-Object -Property * -ExcludeProperty SonBakim,Haftalik,Oneriler
        Save-SessizGuncellemeRaporu @{ Sema=1; Tarih=$tarih.ToString('o'); Ozet=$veri } $yol
    } catch { Uyari (Get-UptodayText 'Sistem bilgileri yerel kayda yazılamadı.' 'System information could not be saved locally.') }
    $ozet | Add-Member -NotePropertyName OlcumZamani -NotePropertyValue $tarih
    return $ozet
}

function Set-SaglikPuani($o) {
    $puan = 100
    $oneriler = New-Object 'System.Collections.Generic.List[object]'
    function Add-Oneri([int]$Oncelik, [string]$Baslik, [string]$Neden, [string]$Eylem) {
        $oneriler.Add([pscustomobject]@{ Oncelik=$Oncelik; Baslik=$Baslik; Neden=$Neden; Eylem=$Eylem })
    }

    foreach ($d in $o.FizikselDisk) {
        if ($d.Saglik -in 'Warning', 'Unhealthy') {
            $puan -= 40
            Add-Oneri 10 (Get-UptodayText 'Önemli dosyalarınızı yedekleyin' 'Back up important files') (Get-UptodayText "$($d.Ad) diskinde sağlık uyarısı var. Dosya kaybı riskine karşı diğer bakım işlemlerinden önce yedek alın." "$($d.Ad) reports a health warning. Back up your files before running other maintenance.") 'Donanim'
        }
        if ($d.Sicaklik -ge 70) {
            $puan -= 10
            Add-Oneri 25 (Get-UptodayText 'Diskin soğutmasını kontrol edin' 'Check drive cooling') (Get-UptodayText "$($d.Ad) $($d.Sicaklik)°C ölçüldü. Havalandırmayı kontrol edin." "$($d.Ad) reached $($d.Sicaklik)°C. Check ventilation.") 'Donanim'
        }
        if ($d.Tur -eq 'SSD' -and $d.Asinma -ge 80 -and $d.Asinma -le 100) {
            $puan -= 15
            Add-Oneri 28 (Get-UptodayText 'SSD aşınmasını inceleyin' 'Review SSD wear') (Get-UptodayText "$($d.Ad) için %$($d.Asinma) aşınma bildirildi. Yedeğinizi kontrol edip disk değişimini planlayın." "$($d.Ad) reports $($d.Asinma)% wear. Check that you have a backup and plan a replacement.") 'Donanim'
        }
    }

    $sistemDiskiAz = $false
    foreach ($d in $o.Diskler) {
        $alan = if ($d.AlanDurumu) { $d.AlanDurumu } else { Get-DiskAlanDurumu $d.Harf $d.ToplamGB $d.BosGB }
        if ($alan -notin 'Kritik','Az') { continue }
        $sistemDiski = $d.Harf -eq $env:SystemDrive
        $eylem = if ($sistemDiski) { $sistemDiskiAz = $true; 'Temizlik' } else { 'Depolama' }
        $neden = (Get-UptodayText "$($d.Harf) sürücüsünde $($d.BosGB) GB boş alan kaldı." "$($d.Harf) has $($d.BosGB) GB of free space left.")
        if ($sistemDiski) {
            $neden += (Get-UptodayText ' Windows güncellemeleri ve bakım işlemleri boş alana ihtiyaç duyar.' ' Windows updates and maintenance need free disk space.')
            if ($o.GeciciGB -ge 1) { $neden += (Get-UptodayText " Geçici dosyalar yaklaşık $($o.GeciciGB) GB yer kaplıyor." " Temporary files use about $($o.GeciciGB) GB.") }
        }
        if ($alan -eq 'Kritik') {
            $puan -= 15
            Add-Oneri $(if($sistemDiski){15}else{29}) (Get-UptodayText "$($d.Harf) sürücüsünde yer açın" "Free up space on $($d.Harf)") $neden $eylem
        } else {
            $puan -= 5
            Add-Oneri 60 (Get-UptodayText "$($d.Harf) sürücüsündeki alanı inceleyin" "Review space on $($d.Harf)") $neden $eylem
        }
    }

    if ($o.DefenderAcik -eq $false -and -not $o.DigerAntivirus) {
        $puan -= 25
        Add-Oneri 20 (Get-UptodayText 'Gerçek zamanlı korumayı kontrol edin' 'Check real-time protection') (Get-UptodayText 'Defender gerçek zamanlı koruması kapalı ve etkin başka bir antivirüs saptanmadı.' 'Defender real-time protection is off and no other active antivirus was detected.') 'Guvenlik'
    }
    if ($o.DefenderImzaGun -gt 7) {
        $puan -= $(if($o.DefenderImzaGun -gt 30){15}else{5})
        Add-Oneri 42 (Get-UptodayText 'Virüs tanımlarını güncelleyin' 'Update virus definitions') (Get-UptodayText "Tanımlar $($o.DefenderImzaGun) gündür güncellenmemiş. Yeni tehditlerin tanınması için güncellemeleri kontrol edin." "Virus definitions have not been updated in $($o.DefenderImzaGun) days. Check for updates to detect newer threats.") 'Guvenlik'
    }
    if ($o.SonGuncellemeGun -gt 45) {
        $puan -= $(if($o.SonGuncellemeGun -gt 120){25}else{10})
        $neden = (Get-UptodayText "Son Windows güncellemesinin üzerinden $($o.SonGuncellemeGun) gün geçti." "The last Windows update was $($o.SonGuncellemeGun) days ago.")
        if ($o.YenidenBaslat) { $neden += (Get-UptodayText ' Yeni güncellemeleri denetlemeden önce bekleyen yeniden başlatmayı tamamlayın.' ' Restart your computer before checking for newer updates.') }
        Add-Oneri 45 (Get-UptodayText 'Windows güncellemelerini denetleyin' 'Check for Windows updates') $neden 'WindowsUpdate'
    }
    if ($o.GeciciGB -ge 1) {
        $puan -= $(if($o.GeciciGB -ge 5){10}else{5})
        if (-not $sistemDiskiAz) {
            Add-Oneri 70 (Get-UptodayText 'Geçici dosyaları gözden geçirin' 'Review temporary files') (Get-UptodayText "Yaklaşık $($o.GeciciGB) GB geçici dosya birikmiş. Temizlik taraması silinebilecek kategorileri gösterir." "About $($o.GeciciGB) GB of temporary files have accumulated. Run a cleanup scan to review what can be removed.") 'Temizlik'
        }
    }
    if ($o.DestekBitti -eq $true) {
        $puan -= 20
        Add-Oneri 36 (Get-UptodayText 'Windows güvenlik güncellemesi seçeneklerini inceleyin' 'Review Windows security update options') (Get-UptodayText 'Bu Windows sürümü standart desteğin dışında görünüyor. Windows Update üzerinden yükseltme veya genişletilmiş güvenlik güncellemesi seçeneklerini kontrol edin.' 'This Windows version appears to be out of standard support. Check Windows Update for upgrade or extended security update options.') 'WindowsUpdate'
    }
    if ($o.GuvenlikDuvariKapali -eq $true) {
        $puan -= 15
        Add-Oneri 22 (Get-UptodayText 'Güvenlik duvarını kontrol edin' 'Check the firewall') (Get-UptodayText 'Güvenlik duvarı kapalı görünüyor. Ağdan gelen bağlantılara karşı korumayı inceleyin.' 'The firewall appears to be off. Review protection against incoming connections.') 'Guvenlik'
    }
    if ($o.UacKapali -eq $true) {
        $puan -= 10
        Add-Oneri 52 (Get-UptodayText 'Kullanıcı Hesabı Denetimi ayarını inceleyin' 'Review User Account Control') (Get-UptodayText 'UAC kapalı. Programlar yönetici izni için onay istemeden değişiklik yapabilir.' 'UAC is off. Apps can make administrative changes without prompting.') 'Uac'
    }
    if ($o.CokmeSayisi -ge 1) {
        $puan -= $(if($o.CokmeSayisi -ge 3){15}else{5})
        Add-Oneri $(if($o.CokmeSayisi -ge 3){33}else{58}) (Get-UptodayText 'Beklenmedik kapanmaları inceleyin' 'Review unexpected shutdowns') (Get-UptodayText "Son 7 günde $($o.CokmeSayisi) çökme veya beklenmedik kapanma kaydedildi. Ayrıntılar Güvenilirlik İzleyicisi'nde." "$($o.CokmeSayisi) crashes or unexpected shutdowns were logged in the last 7 days. See Reliability Monitor for details.") 'Guvenilirlik'
    }
    if ($o.SorunluAygit -gt 0) {
        $puan -= 5
        Add-Oneri 55 (Get-UptodayText 'Sorunlu aygıtları inceleyin' 'Review devices with issues') (Get-UptodayText "Windows $($o.SorunluAygit) aygıt için sorun bildirdi. Sürücüler sayfasından ilgili aygıtların durumunu inceleyin." "Windows reported issues with $($o.SorunluAygit) devices. Check the Drivers page for their status.") 'Suruculer'
    }
    if ($o.UygulamaGuncelleme -ge 1) {
        $puan -= $(if($o.UygulamaGuncelleme -ge 10){10}else{5})
        Add-Oneri 62 (Get-UptodayText 'Uygulama güncellemelerini gözden geçirin' 'Review application updates') (Get-UptodayText "Son taramada $($o.UygulamaGuncelleme) uygulama için güncelleme bulundu. Uygulamadan önce güncel sürümleri yeniden tarayın." "The last scan found updates for $($o.UygulamaGuncelleme) apps. Scan for the latest versions before installing.") 'Uygulamalar'
    } elseif ($o.UygulamaTaramaDurumu -in 'WingetYok','Baglanti','Denetlenemedi') {
        $neden = switch ($o.UygulamaTaramaDurumu) {
            'WingetYok' { (Get-UptodayText 'WinGet bulunamadığı için uygulama güncellemeleri doğrulanamadı. Windows uygulama yükleyicisini kontrol edin.' 'Application updates could not be verified because WinGet was unavailable. Check Windows App Installer.') }
            'Baglanti' { (Get-UptodayText 'Bağlantı nedeniyle uygulama güncellemeleri doğrulanamadı. Bağlantıyı kontrol edip yeniden tarayın.' 'Application updates could not be verified. Check your connection and scan again.') }
            default { (Get-UptodayText 'Uygulama güncellemeleri doğrulanamadı. Güncellemeler ekranından yeniden tarayın.' 'Application updates could not be verified. Scan again on the Updates screen.') }
        }
        Add-Oneri 65 (Get-UptodayText 'Uygulama taramasını tamamlayın' 'Complete the application scan') $neden 'Uygulamalar'
    }
    if ($o.PilSagligi -gt 0 -and $o.PilSagligi -lt 70) {
        if ($o.PilSagligi -lt 50) { $puan -= 10 }
        Add-Oneri 78 (Get-UptodayText 'Pil durumunu inceleyin' 'Review battery health') (Get-UptodayText "Pil kapasitesi ilk kapasitesinin %$($o.PilSagligi) seviyesinde. Tek şarjla kullanım süresi kısalmış olabilir." "The battery holds $($o.PilSagligi)% of its original capacity. It may not last as long on one charge.") 'Donanim'
    }
    if ($o.SistemDiskiHDD -eq $true) {
        Add-Oneri 90 (Get-UptodayText 'Sistem diskinin türünü inceleyin' 'Review the system drive type') (Get-UptodayText 'Windows mekanik diskte kurulu. SSD ile yükseltme açılış ve dosya erişimini hızlandırabilir.' 'Windows is installed on a mechanical drive. Upgrading to an SSD can speed up startup and file access.') 'Donanim'
    }
    if ($o.RamGB -gt 0 -and $o.RamGB -lt 4) {
        Add-Oneri 91 (Get-UptodayText 'Bellek kapasitesini inceleyin' 'Review memory capacity') (Get-UptodayText "Bilgisayarda $($o.RamGB) GB RAM var. Birden fazla uygulama açıkken bellek yetersiz kalabilir." "This computer has $($o.RamGB) GB of RAM. Running several apps at once may use all available memory.") 'Donanim'
    }
    if ($o.YenidenBaslat) {
        $puan -= 5
        Add-Oneri 32 (Get-UptodayText 'Bekleyen yeniden başlatmayı tamamlayın' 'Complete the pending restart') (Get-UptodayText 'Windows güncellemeleri yeniden başlatma bekliyor. Açık çalışmalarınızı kaydedip Windows Update ekranındaki durumu kontrol edin.' 'Windows updates are waiting for a restart. Save your work and check Windows Update.') 'WindowsUpdate'
    }
    if ($o.KaynakYuku.IslemciYuksek) {
        Add-Oneri 73 (Get-UptodayText 'İşlemci kullanan uygulamaları inceleyin' 'Review apps using the CPU') (Get-UptodayText "Üç ölçümde de işlemci kullanımı en az %90 oldu. Ortalama %$($o.IslemciYuku). Yük devam ederse Görev Yöneticisi'nde CPU sütununu kontrol edin." "CPU usage reached at least 90% in three readings, averaging $($o.IslemciYuku)%. If it stays high, check the CPU column in Task Manager.") 'GorevYoneticisi'
    }
    if ($o.KaynakYuku.BellekYuksek) {
        Add-Oneri 74 (Get-UptodayText 'Bellek kullanan uygulamaları inceleyin' 'Review apps using memory') (Get-UptodayText "RAM kullanımı üç ölçümde de en az %90 oldu. Ortalama %$($o.RamKullanim) ölçüldü. Hangi uygulamaların bellek kullandığını kontrol edin." "Memory usage reached at least 90% in three readings, averaging $($o.RamKullanim)%. Check which apps are using the most memory.") 'GorevYoneticisi'
    }
    if ($o.SonBakim -and $o.SonBakim.Hata -gt 0) {
        Add-Oneri 57 (Get-UptodayText 'Son bakım raporunu inceleyin' 'Review the last maintenance report') (Get-UptodayText "Son bakımda $($o.SonBakim.Hata) hata kaydedildi. Başarısız adımları ve nedenlerini raporda kontrol edin." "The last run recorded $($o.SonBakim.Hata) errors. See the report for the affected steps and reasons.") 'Raporlar'
    }

    $o.Puan = [math]::Max(0, [math]::Min(100, $puan))
    $o.Oneriler = @($oneriler | Sort-Object Oncelik, Baslik)
}

# Donanim ozeti ayrintilari istege bagli okunur; kimlik ve seri numaralari kaydedilmez.
function New-DonanimSatiri([string]$Ad, [object[]]$Bilgiler) {
    $parcalar = @($Bilgiler | ForEach-Object { "$_".Trim() } | Where-Object { $_ -and $_ -notmatch '^(Unknown|Not Specified|To Be Filled By O\.E\.M\.)$' })
    [pscustomobject]@{ Ad = if ($Ad.Trim()) { $Ad.Trim() } else { (Get-UptodayText 'Model bilgisi alınamadı' 'Model information unavailable') }; Bilgi = ($parcalar -join ' · ') }
}

function Get-DonanimKategori {
    param([string]$Baslik,[scriptblock]$Oku,[scriptblock]$Donustur)
    $ErrorActionPreference = 'Stop'
    try {
        $kayitlar = @(& $Oku | ForEach-Object { & $Donustur $_ })
        [pscustomobject]@{ Baslik=$Baslik; Kayitlar=$kayitlar; Durum=if ($kayitlar.Count) { 'Tamam' } else { 'Bulunamadı' } }
    } catch { [pscustomobject]@{ Baslik=$Baslik; Kayitlar=@(); Durum='Doğrulanamadı' } }
}

function Get-DonanimAyrintilari {
    Get-DonanimKategori 'Anakart' { Get-CimInstance Win32_BaseBoard -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Manufacturer) $($d.Product)" @($(if ($d.Version) { "Revizyon: $($d.Version)" }))
    }
    Get-DonanimKategori 'BIOS / UEFI' { Get-CimInstance Win32_BIOS -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Manufacturer) $($d.SMBIOSBIOSVersion)" @($(if ($d.ReleaseDate -is [datetime]) { "Yayın: $($d.ReleaseDate.ToString('dd.MM.yyyy'))" }))
    }
    Get-DonanimKategori 'İşlemci' { Get-CimInstance Win32_Processor -Property Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed, SocketDesignation -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($(if ($d.NumberOfCores) { "$($d.NumberOfCores) çekirdek" }),$(if ($d.NumberOfLogicalProcessors) { "$($d.NumberOfLogicalProcessors) mantıksal işlemci" }),$(if ($d.MaxClockSpeed) { ('{0:N2} GHz (bildirilen azami hız)' -f ($d.MaxClockSpeed/1000)) }),$d.SocketDesignation)
    }
    Get-DonanimKategori 'RAM modülleri' { Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop } {
        param($d)
        $tip = @{20='DDR';21='DDR2';24='DDR3';26='DDR4';30='LPDDR4';34='DDR5';35='LPDDR5'}[[int]$d.SMBIOSMemoryType]
        New-DonanimSatiri "$($d.DeviceLocator) $($d.Manufacturer) $($d.PartNumber)" @($(if ($d.Capacity) { ('{0:N1} GB' -f ($d.Capacity/1GB)) }),$tip,$(if ($d.ConfiguredClockSpeed) { "$($d.ConfiguredClockSpeed) (Windows yapılandırılmış hız bilgisi)" } elseif ($d.Speed) { "$($d.Speed) (bildirilen hız)" }))
    }
    Get-DonanimKategori 'Ekran kartları' { Get-CimInstance Win32_VideoController -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($(if ($d.DriverVersion) { "Sürücü: $($d.DriverVersion)" }),$(if ($d.CurrentHorizontalResolution -and $d.CurrentVerticalResolution) { "$($d.CurrentHorizontalResolution) × $($d.CurrentVerticalResolution)" }),$(if ($d.CurrentRefreshRate -gt 0 -and $d.CurrentRefreshRate -lt 1000) { "$($d.CurrentRefreshRate) Hz" }))
    }
    $diskKategori = Get-DonanimKategori 'Fiziksel depolama' { Get-PhysicalDisk -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.FriendlyName)" @($(if ($d.Size) { ('{0:N1} GB' -f ($d.Size/1GB)) }),$d.MediaType,$d.BusType,$(if ($d.FirmwareVersion) { "Firmware: $($d.FirmwareVersion)" }))
    }
    if ($diskKategori.Durum -ne 'Tamam') {
        $diskKategori = Get-DonanimKategori 'Fiziksel depolama' { Get-CimInstance Win32_DiskDrive -ErrorAction Stop } {
            param($d) New-DonanimSatiri "$($d.Model)" @($(if ($d.Size) { ('{0:N1} GB' -f ($d.Size/1GB)) }),$(if ($d.FirmwareRevision) { "Firmware: $($d.FirmwareRevision)" }))
        }
    }
    $diskKategori
    Get-DonanimKategori 'Monitörler' { Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorID -ErrorAction Stop | Where-Object Active } {
        param($d)
        $model = -join ($d.UserFriendlyName | Where-Object { $_ -gt 0 } | ForEach-Object { [char]$_ })
        $uretici = -join ($d.ManufacturerName | Where-Object { $_ -gt 0 } | ForEach-Object { [char]$_ })
        New-DonanimSatiri $model @($uretici,$(if ($d.YearOfManufacture) { "Üretim yılı: $($d.YearOfManufacture)" }))
    }
    Get-DonanimKategori 'Ağ bağdaştırıcıları' { Get-CimInstance Win32_NetworkAdapter -Filter 'PhysicalAdapter=True' -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($d.Manufacturer,$(if ($d.Speed -gt 0 -and $d.Speed -lt 1000000000000) { ('{0:N0} Mbps (bildirilen bağlantı)' -f ($d.Speed/1000000)) }))
    }
    Get-DonanimKategori 'Ses aygıtları' { Get-CimInstance Win32_SoundDevice -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($d.Manufacturer)
    }
    $pilOrani = Get-PilSaglikOlcumu
    Get-DonanimKategori 'Pil' { Get-CimInstance Win32_Battery -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($(if ($null -ne $d.EstimatedChargeRemaining -and $d.EstimatedChargeRemaining -le 100) { "%$($d.EstimatedChargeRemaining) şarj" }),
            $(if ($null -ne $pilOrani) { "Toplam tam dolum kapasitesi tasarımın %$pilOrani kadarı" } else { 'Pil kapasitesi doğrulanamadı' }))
    }
}

function Get-DonanimKaydi {
    try {
        $yol = Join-Path $script:Veri 'Donanim.json'
        if (-not (Test-Path -LiteralPath $yol -PathType Leaf)) { return }
        $kayit = Get-Content -LiteralPath $yol -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($kayit.Sema -ne 1 -or -not $kayit.Liste -or -not $kayit.Tarih) { return }
        [void][datetime]::Parse($kayit.Tarih)
        $kayit
    } catch { return }
}

function Save-DonanimKaydi($Liste) {
    $kayit = [pscustomobject]@{ Sema=1; Tarih=(Get-Date).ToString('o'); Liste=@($Liste) }
    if ($script:SaltOkunur) { return $kayit }
    $yol = Join-Path $script:Veri 'Donanim.json'
    $gecici = Join-Path $script:Veri ('Donanim-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        $kayit | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $gecici -Encoding UTF8 -ErrorAction Stop
        if ([IO.File]::Exists($yol)) { [IO.File]::Replace($gecici,$yol,[NullString]::Value) } else { [IO.File]::Move($gecici,$yol) }
    } finally {
        if ([IO.File]::Exists($gecici)) { [IO.File]::Delete($gecici) }
    }
    $kayit
}
