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
    if ($Durum.DusukPil) { return 'Pil seviyesi düşük ve bilgisayar prize bağlı değil. Güç bağlayıp yeniden deneyin.' }
    if ($Durum.YenidenBaslat -and $Adim -in 'WindowsUpdate','Onarim','BilesenTemizligi') { return 'Bekleyen Windows işlemleri var; önce yeniden başlatın.' }
    if ($null -ne $Durum.SistemBosGB -and $Durum.SistemBosGB -lt 5 -and $Adim -in 'WindowsUpdate','Uygulama','GeriYukleme','Onarim') { return 'Sistem diskinde 5 GB altında boş alan var. Önce yer açın.' }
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
        $s.CokmeSayisi = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001; StartTime = (Get-Date).AddDays(-7)
            ProviderName = 'Microsoft-Windows-Kernel-Power', 'Microsoft-Windows-WER-SystemErrorReporting' } -ErrorAction Stop).Count
    } catch { if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') { $s.CokmeSayisi = 0 } }

    # 22 = kullanıcının kapattığı aygıt; sorun sayılmaz
    try { $s.SorunluAygit = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0 AND ConfigManagerErrorCode <> 22' -ErrorAction Stop).Count } catch {}

    try {
        $tasarim = (@(Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -ErrorAction Stop) | Measure-Object DesignedCapacity -Sum).Sum
        $dolu = (@(Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop) | Measure-Object FullChargedCapacity -Sum).Sum
        if ($tasarim -gt 0 -and $dolu -gt 0) { $s.PilSagligi = [int][math]::Min(100, [math]::Round($dolu * 100 / $tasarim)) }
    } catch {}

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
function Save-SaglikTaramasi($Ozet) {
    [pscustomobject]@{ Tarih = (Get-Date).ToString('o'); Puan = $Ozet.Puan; UygulamaGuncelleme = $Ozet.UygulamaGuncelleme } |
        ConvertTo-Json | Set-Content -LiteralPath (Join-Path $script:Veri 'Tarama.json') -Encoding UTF8 -ErrorAction Stop
}

function Get-SistemOzeti {
    param([switch]$Tarama)   # Tarama: uygulama güncellemelerini de sayar (winget, 10-60 sn) ve sonucu kaydeder
    $os  = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $cpu = Get-CimInstance Win32_Processor -Property Name, Manufacturer -ErrorAction Stop | Select-Object -First 1   # özellik listesi olmadan ~1 sn sürer
    $cs  = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    if (-not $os -or -not $os.TotalVisibleMemorySize -or -not $os.LastBootUpTime) { throw 'Sistem bilgileri doğrulanamadı.' }
    $nt  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $acik = (Get-Date) - $os.LastBootUpTime

    $diskler = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object { $_.Size } | ForEach-Object {
        $toplam = [double]$_.Size
        [pscustomobject]@{
            Harf       = $_.DeviceID
            Etiket     = $_.VolumeName
            ToplamGB   = [math]::Round($toplam / 1GB, 0)
            BosGB      = $(if ($null -ne $_.FreeSpace) { [math]::Round($_.FreeSpace / 1GB, 1) } else { $null })
            DoluYuzde  = $(if ($null -ne $_.FreeSpace) { [math]::Round((1 - $_.FreeSpace / $toplam) * 100) } else { $null })
        }
    })

    $fiziksel = @(Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object {
        $sicaklik = $null; $asinma = $null
        try {
            $rc = $_ | Get-StorageReliabilityCounter -ErrorAction Stop
            if ($rc.Temperature) { $sicaklik = $rc.Temperature }
            if ("$($_.MediaType)" -eq 'SSD' -and $null -ne $rc.Wear -and $rc.Wear -ge 0 -and $rc.Wear -le 100) { $asinma = $rc.Wear }
        } catch {}
        [pscustomobject]@{
            Ad       = $_.FriendlyName
            Saglik   = "$($_.HealthStatus)"
            Tur      = "$($_.MediaType)"
            BoyutGB  = [math]::Round($_.Size / 1GB, 0)
            Sicaklik = $sicaklik
            Asinma   = $asinma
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
        SurucuUreticisi = $(try { Get-SurucuUreticisi -Sistem $cs } catch { $null })
        RamGB          = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        RamKullanim    = $(if ($null -ne $os.FreePhysicalMemory -and $os.FreePhysicalMemory -ge 0 -and $os.FreePhysicalMemory -le $os.TotalVisibleMemorySize) { [math]::Round((1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize) * 100) } else { $null })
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
        Puan           = 100
        Oneriler       = @()
    }
    foreach ($k in ($ek = Get-EkSaglikDenetimleri $nt $fiziksel).Keys) { $ozet | Add-Member -NotePropertyName $k -NotePropertyValue $ek[$k] }
    if ($Tarama) {
        $u = Get-UygulamaTaramaSonucu
        if ($u.Durum -eq 'Tamam') { $ozet.UygulamaGuncelleme = @($u.Liste).Count }
    } elseif ($ozet.SonTarama -and [datetime]$ozet.SonTarama.Tarih -gt (Get-Date).AddDays(-7) -and
              -not ($ozet.SonBakim.Tarih -as [datetime] -and [datetime]$ozet.SonBakim.Tarih -gt [datetime]$ozet.SonTarama.Tarih)) {
        # shortcut: Uygulamalar sekmesinden yapılan güncellemeler bu sayıyı düşürmez; bir sonraki taramaya ya da bakıma kadar (en çok 7 gün) eski sayı kullanılır
        $ozet.UygulamaGuncelleme = $ozet.SonTarama.UygulamaGuncelleme
    }
    Set-SaglikPuani $ozet
    if ($Tarama) { Save-SaglikTaramasi $ozet; $ozet.SonTarama = Get-SaglikTaramasi }
    return $ozet
}

function Set-SaglikPuani($o) {
    $puan = 100
    $oneri = New-Object System.Collections.Generic.List[string]

    foreach ($d in $o.FizikselDisk) {
        # 'Unknown' (RAID, USB köprüsü, sanal disk) arıza değildir
        if ("$($d.Saglik)" -in 'Warning', 'Unhealthy') { $puan -= 40; $oneri.Add("Disk sorunlu görünüyor: $($d.Ad). Hemen yedek alın.") }
        if ($d.Sicaklik -ge 70) { $puan -= 10; $oneri.Add("$($d.Ad) çok sıcak ($($d.Sicaklik)°C). Kasa havalandırmasını kontrol edin.") }
        if ($d.Tur -eq 'SSD' -and $null -ne $d.Asinma -and $d.Asinma -ge 80 -and $d.Asinma -le 100) { $puan -= 15; $oneri.Add("$($d.Ad) ömrünün sonuna yaklaşıyor (%$($d.Asinma) aşınma).") }
    }
    foreach ($d in $o.Diskler) {
        $alan = Get-DiskAlanDurumu $d.Harf $d.ToplamGB $d.BosGB
        if ($alan -eq 'Kritik') { $puan -= 15; $oneri.Add("$($d.Harf) sürücüsünde kritik boş alan: $($d.BosGB) GB.") }
        elseif ($alan -eq 'Az') { $puan -= 5; $oneri.Add("$($d.Harf) sürücüsünde yer azalıyor ($($d.BosGB) GB boş).") }
    }
    if ($o.DefenderAcik -eq $false -and -not $o.DigerAntivirus) { $puan -= 25; $oneri.Add('Windows Defender gerçek zamanlı koruma kapalı.') }
    if ($o.DefenderImzaGun -gt 30) { $puan -= 15; $oneri.Add("Virüs tanımları $($o.DefenderImzaGun) gündür güncellenmemiş. Bilgisayar yeni tehditlere karşı korunmuyor olabilir.") }
    elseif ($o.DefenderImzaGun -gt 7) { $puan -= 5; $oneri.Add("Virüs tanımları $($o.DefenderImzaGun) gündür güncellenmemiş.") }
    # Uzun süre güncellenmeyen Windows'ta bilinen güvenlik açıkları kapanmamıştır
    if ($o.SonGuncellemeGun -gt 120) { $puan -= 25; $oneri.Add("Windows $($o.SonGuncellemeGun) gündür güncellenmemiş. Bilinen güvenlik açıkları kapanmamış olabilir; bakımı başlatın.") }
    elseif ($o.SonGuncellemeGun -gt 45) { $puan -= 10; $oneri.Add("Windows $($o.SonGuncellemeGun) gündür güncellenmemiş. Bakımı başlatarak güncelleyin.") }
    if ($o.GeciciGB -ge 5) { $puan -= 10; $oneri.Add("Yaklaşık $($o.GeciciGB) GB geçici dosya birikmiş. Bakım ya da Araçlar > Temizlik ile yer açabilirsiniz.") }
    elseif ($o.GeciciGB -ge 1) { $puan -= 5; $oneri.Add("Yaklaşık $($o.GeciciGB) GB geçici dosya birikmiş. Bakım ya da Araçlar > Temizlik ile yer açabilirsiniz.") }
    if ($o.DestekBitti -eq $true) { $puan -= 20; $oneri.Add('Windows 10 için Microsoft desteği 14 Ekim 2025''te sona erdi; artık güvenlik güncellemesi gelmiyor. Windows 11''e geçin ya da Genişletilmiş Güvenlik Güncellemeleri''ne (ESU) kaydolun.') }
    if ($o.GuvenlikDuvariKapali -eq $true) { $puan -= 15; $oneri.Add('Windows Güvenlik Duvarı kapalı. Bilgisayar ağdan gelen saldırılara açık olabilir.') }
    if ($o.UacKapali -eq $true) { $puan -= 10; $oneri.Add('Kullanıcı Hesabı Denetimi (UAC) kapalı. Programlar izin sormadan sistemde değişiklik yapabilir.') }
    if ($o.CokmeSayisi -ge 3) { $puan -= 15; $oneri.Add("Son 7 günde $($o.CokmeSayisi) kez mavi ekran ya da beklenmedik kapanma oldu. Sürücüleri güncelleyin; sürerse disk, bellek ve ısınmayı kontrol edin.") }
    elseif ($o.CokmeSayisi -ge 1) { $puan -= 5; $oneri.Add("Son 7 günde $($o.CokmeSayisi) kez mavi ekran ya da beklenmedik kapanma oldu (elektrik kesintisi de sayılır).") }
    if ($o.SorunluAygit -gt 0) { $puan -= 5; $oneri.Add("$($o.SorunluAygit) aygıt düzgün çalışmıyor (sürücü eksik ya da hatalı). Bakımdaki sürücü kontrolü ayrıntıyı gösterir.") }
    if ($o.UygulamaGuncelleme -ge 10) { $puan -= 10; $oneri.Add("$($o.UygulamaGuncelleme) uygulamanın güncellemesi var. Eski uygulamalar güvenlik açığı taşıyabilir.") }
    elseif ($o.UygulamaGuncelleme -ge 1) { $puan -= 5; $oneri.Add("$($o.UygulamaGuncelleme) uygulamanın güncellemesi var.") }
    if ($o.PilSagligi -gt 0 -and $o.PilSagligi -lt 50) { $puan -= 10; $oneri.Add("Pil kapasitesi ilk haline göre %$($o.PilSagligi) seviyesine düşmüş. Pili değiştirmeyi düşünün.") }
    elseif ($o.PilSagligi -gt 0 -and $o.PilSagligi -lt 70) { $oneri.Add("Pil kapasitesi ilk haline göre %$($o.PilSagligi) seviyesinde; şarj süresi kısalmış olabilir.") }
    # Donanım önerileri: arıza değil, puanı düşürmez
    if ($o.SistemDiskiHDD -eq $true) { $oneri.Add('Windows sabit diskte (HDD) kurulu. SSD''ye geçmek bilgisayarı belirgin biçimde hızlandırır.') }
    if ($o.RamGB -gt 0 -and $o.RamGB -lt 4) { $oneri.Add("Bellek (RAM) az: $($o.RamGB) GB. Günümüz Windows'u için en az 8 GB önerilir.") }
    if ($o.YenidenBaslat) { $puan -= 5; $oneri.Add('Windows güncellemeleri için yeniden başlatma bekleniyor.') }
    if ($null -ne $o.RamKullanim -and $o.RamKullanim -ge 90) { $oneri.Add('Anlık bellek kullanımı yüksek. Görev Yöneticisi üzerinden kullanılan uygulamaları kontrol edin.') }
    # Bakım tarihi ve çalışma süresi tek başına sistem arızası değildir.
    if ($o.SonBakim -and $o.SonBakim.Hata -gt 0) { $oneri.Add("Son bakımda $($o.SonBakim.Hata) hata bulundu. Raporu inceleyin.") }

    $o.Puan = [math]::Max(0, [math]::Min(100, $puan))
    $o.Oneriler = @($oneri)
}

# Donanim ozeti ayrintilari istege bagli okunur; kimlik ve seri numaralari kaydedilmez.
function New-DonanimSatiri([string]$Ad, [object[]]$Bilgiler) {
    $parcalar = @($Bilgiler | ForEach-Object { "$_".Trim() } | Where-Object { $_ -and $_ -notmatch '^(Unknown|Not Specified|To Be Filled By O\.E\.M\.)$' })
    [pscustomobject]@{ Ad = if ($Ad.Trim()) { $Ad.Trim() } else { 'Model bilgisi alınamadı' }; Bilgi = ($parcalar -join ' · ') }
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
    Get-DonanimKategori 'Pil' { Get-CimInstance Win32_Battery -ErrorAction Stop } {
        param($d) New-DonanimSatiri "$($d.Name)" @($(if ($null -ne $d.EstimatedChargeRemaining -and $d.EstimatedChargeRemaining -le 100) { "%$($d.EstimatedChargeRemaining) şarj" }))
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
