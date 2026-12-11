#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$motor = Join-Path $kok 'Program\Motor\UptodayMotoru.psm1'
Import-Module $motor -Force -DisableNameChecking
$surum = Get-BakimSurumu
if ($surum -notmatch '^\d+\.\d+(\.\d+)?$') { throw 'Gecersiz surum.' }
$tamam = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=0;Uyari=0;BekleyenSayisi=0})
if ($tamam -match '\b0\b' -or -not $tamam) { throw 'Sifir bakim sayaci gosteriliyor.' }
$bekleyen = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=0;Uyari=0;BekleyenSayisi=2})
if ($bekleyen -notmatch '\b2\b' -or $bekleyen -match '\b0\b') { throw 'Bekleyen guncelleme ozeti hatali.' }
$uyari = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=1;Uyari=2;BekleyenSayisi=0})
if ($uyari -notmatch (Get-UptodayText '1 hata' '1 error') -or $uyari -notmatch '\b2\b' -or $uyari -match '\b0\b') { throw 'Bakim hata/uyari ozeti hatali.' }
$ornek = [pscustomobject]@{FizikselDisk=@();Diskler=@();DefenderAcik=$true;DefenderImzaGun=0;YenidenBaslat=$false;AcikGun=10;SonBakim=$null;Puan=0;Oneriler=@()}
Set-SaglikPuani $ornek
if ($ornek.Puan -ne 100 -or $ornek.Oneriler.Count -ne 0) { throw 'Bakim gecmisi veya calisma suresi saglik puanini hatali etkiliyor.' }
& (Get-Module UptodayMotoru) {
    $design = @([pscustomobject]@{InstanceName='A';DesignedCapacity=30000},[pscustomobject]@{InstanceName='B';DesignedCapacity=10000})
    $full = @([pscustomobject]@{InstanceName='B';FullChargedCapacity=5000},[pscustomobject]@{InstanceName='A';FullChargedCapacity=25000})
    if ((Get-PilKapasiteOrani $design $full) -ne 75) { throw 'Weighted capacity incorrect.' }
    $full[0].InstanceName='C'
    if ($null -ne (Get-PilKapasiteOrani $design $full)) { throw 'Unmatched cells counted.' }
    $now = Get-Date
    $events = @(
        [pscustomobject]@{Id=41;ProviderName='Microsoft-Windows-Kernel-Power';TimeCreated=$now;Properties=@(@{Value=123})}
        [pscustomobject]@{Id=1001;ProviderName='Microsoft-Windows-WER-SystemErrorReporting';TimeCreated=$now.AddSeconds(40)}
        [pscustomobject]@{Id=41;ProviderName='Microsoft-Windows-Kernel-Power';TimeCreated=$now.AddDays(-1);Properties=@(@{Value=123})}
    )
    if ((Get-KapanmaOzeti $events).Toplam -ne 2) { throw 'Crash correlation failed.' }
    function Start-Sleep { param($Seconds) }
    $samples = [Collections.Generic.Queue[int]]::new()
    function Get-CimInstance {
        [CmdletBinding()]param($ClassName,$Filter,$Property)
        if ($ClassName -eq 'Win32_OperatingSystem') { return [pscustomobject]@{TotalVisibleMemorySize=1000;FreePhysicalMemory=50} }
        [pscustomobject]@{PercentProcessorTime=$samples.Dequeue()}
    }
    foreach ($v in 100,80,100,90,95,100,101,90,90) { $samples.Enqueue($v) }
    $load = Get-KaynakYuku
    if ($load.IslemciYuksek -or -not $load.BellekYuksek -or $load.Bellek -ne 95) { throw 'Transient load or RAM misclassified.' }
    if (-not (Get-KaynakYuku).IslemciYuksek -or $null -ne (Get-KaynakYuku).Islemci) { throw 'CPU sample validity failed.' }
    function Get-StorageReliabilityCounter {
        [CmdletBinding()]param([Parameter(ValueFromPipeline)]$Disk)
        process { [pscustomobject]@{Temperature=255;Wear=101} }
    }
    $sensor = Get-DiskSensorleri ([pscustomobject]@{MediaType='SSD'})
    if ($null -ne $sensor.Sicaklik -or $null -ne $sensor.Asinma) { throw 'Invalid sensor reading accepted.' }
}
# Bakimsiz bilgisayar: eski Windows guncellemesi, eski virus tanimlari ve biriken gecici dosyalar puani dusurur
$bakimsiz = [pscustomobject]@{FizikselDisk=@();Diskler=@();DefenderAcik=$true;DefenderImzaGun=40;YenidenBaslat=$false;SonBakim=$null;SonGuncellemeGun=200;GeciciGB=6.2;Puan=0;Oneriler=@()}
Set-SaglikPuani $bakimsiz
if ($bakimsiz.Puan -ne 50 -or $bakimsiz.Oneriler.Count -ne 3) { throw "Bakimsiz bilgisayar puani hatali: $($bakimsiz.Puan)" }
$bakimsiz.DefenderImzaGun=8; $bakimsiz.SonGuncellemeGun=60; $bakimsiz.GeciciGB=1.5
Set-SaglikPuani $bakimsiz
if ($bakimsiz.Puan -ne 80) { throw "Hafif ihmal puani hatali: $($bakimsiz.Puan)" }
$bakimsiz.DefenderImzaGun=1; $bakimsiz.SonGuncellemeGun=$null; $bakimsiz.GeciciGB=$null
Set-SaglikPuani $bakimsiz
if ($bakimsiz.Puan -ne 100) { throw 'Dogrulanamayan olcum puani dusurdu.' }
# Eski dizüstü: Windows 10, güvenlik duvarı kapalı, çökmeler, bozuk aygıt, eski uygulamalar, yıpranmış pil, HDD, 2 GB RAM
$eski = [pscustomobject]@{FizikselDisk=@();Diskler=@();DefenderAcik=$true;DefenderImzaGun=0;YenidenBaslat=$false;SonBakim=$null;Puan=0;Oneriler=@()
    DestekBitti=$true;GuvenlikDuvariKapali=$true;UacKapali=$true;CokmeSayisi=4;SorunluAygit=2;UygulamaGuncelleme=12;PilSagligi=40;SistemDiskiHDD=$true;RamGB=2}
Set-SaglikPuani $eski
if ($eski.Puan -ne 15 -or $eski.Oneriler.Count -ne 9) { throw "Ek denetim puani hatali: $($eski.Puan) / $($eski.Oneriler.Count)" }
$eski.DestekBitti=$false;$eski.GuvenlikDuvariKapali=$false;$eski.UacKapali=$false;$eski.CokmeSayisi=0;$eski.SorunluAygit=0;$eski.UygulamaGuncelleme=0;$eski.PilSagligi=95;$eski.SistemDiskiHDD=$false;$eski.RamGB=16
Set-SaglikPuani $eski
if ($eski.Puan -ne 100 -or $eski.Oneriler.Count) { throw 'Sorunsuz ek denetim puani dusurdu.' }
$ek = & (Get-Module UptodayMotoru) { Get-EkSaglikDenetimleri ([pscustomobject]@{CurrentBuild='19045';EditionID='Professional';ProductName='Windows 10 Pro'}) @() }
if ($ek.DestekBitti -ne $true) { throw 'Windows 10 destek sonu algilanmadi.' }
foreach ($b in @(@{CurrentBuild='19044';EditionID='EnterpriseS'}, @{CurrentBuild='26100';EditionID='Professional'})) {
    if ((& (Get-Module UptodayMotoru) { param($n) Get-EkSaglikDenetimleri ([pscustomobject]$n) @() } $b).DestekBitti) { throw "Destek sonu hatali: $($b.CurrentBuild) $($b.EditionID)" }
}
$geciciDeneme = Join-Path ([IO.Path]::GetTempPath()) ("UptodayGecici_" + [guid]::NewGuid().ToString('N'))
try {
    [void][IO.Directory]::CreateDirectory((Join-Path $geciciDeneme 'alt'))
    foreach ($yol in (Join-Path $geciciDeneme 'a.tmp'), (Join-Path $geciciDeneme 'alt\b.tmp')) { $fs = [IO.File]::Create($yol); try { $fs.SetLength(160MB) } finally { $fs.Dispose() } }
    if ((Get-GeciciDosyaGB -Klasorler $geciciDeneme) -ne 0.3) { throw 'Gecici dosya boyutu yanlis olculdu.' }
    if ((Get-GeciciDosyaGB -Klasorler $geciciDeneme -EnCokDosya 1) -gt 0.2) { throw 'Gecici dosya olcum siniri calismadi.' }
} finally { Remove-Item -LiteralPath $geciciDeneme -Recurse -Force -ErrorAction SilentlyContinue }
$normal=[pscustomobject]@{DusukPil=$false;SistemBosGB=100;YenidenBaslat=$false}
$lowBattery=[pscustomobject]@{DusukPil=$true;SistemBosGB=100;YenidenBaslat=$false}
$lowDisk=[pscustomobject]@{DusukPil=$false;SistemBosGB=3;YenidenBaslat=$false}
$reboot=[pscustomobject]@{DusukPil=$false;SistemBosGB=100;YenidenBaslat=$true}
$unknown=[pscustomobject]@{DusukPil=$false;SistemBosGB=$null;YenidenBaslat=$false}
if ((Get-BakimAdimiEngeli WindowsUpdate $normal) -or (Get-BakimAdimiEngeli WindowsUpdate $unknown)) { throw 'Normal or unknown conditions incorrectly deferred.' }
if (-not (Get-BakimAdimiEngeli WindowsUpdate $lowBattery) -or -not (Get-BakimAdimiEngeli Onarim $lowDisk) -or -not (Get-BakimAdimiEngeli BilesenTemizligi $reboot)) { throw 'Adaptive maintenance guard failed.' }
if ((Get-BakimAdimiEngeli Temizlik $lowDisk) -or (Get-BakimAdimiEngeli Surucu $lowBattery)) { throw 'Read-only or space recovery step incorrectly blocked.' }
if ((Get-DiskAlanDurumu $env:SystemDrive 100 3) -ne 'Kritik' -or (Get-DiskAlanDurumu $env:SystemDrive 10000 100) -ne 'Normal') { throw 'Disk threshold does not account for capacity.' }
$ornek.FizikselDisk=@([pscustomobject]@{Tur='HDD';Saglik='Unknown';Asinma=99;Sicaklik=$null})
Set-SaglikPuani $ornek
if ($ornek.Puan -ne 100) { throw 'HDD wear incorrectly interpreted.' }
$ornek.FizikselDisk[0].Tur='SSD'
Set-SaglikPuani $ornek
if ($ornek.Puan -ne 85) { throw 'SSD wear not evaluated.' }
Write-Host 'Adaptive maintenance conditions passed.'
$oncelik = [pscustomobject]@{
    Puan=0;Oneriler=@();DefenderAcik=$false;YenidenBaslat=$true;SonGuncellemeGun=90;GeciciGB=6
    FizikselDisk=@([pscustomobject]@{Ad='Disk fixture';Saglik='Warning'})
    Diskler=@([pscustomobject]@{Harf=$env:SystemDrive;ToplamGB=100;BosGB=3},[pscustomobject]@{Harf='Z:';ToplamGB=100;BosGB=3})
    UygulamaTaramaDurumu='Baglanti'
}
Set-SaglikPuani $oncelik
$oneriler = $oncelik.Oneriler
if ($oneriler[0].Eylem -ne 'Donanim' -or $oneriler[0].Neden -notmatch (Get-UptodayText 'Disk fixture.*yedek' 'Disk fixture.*back up') -or
    $oneriler[1].Eylem -ne 'Temizlik' -or $oneriler[1].Neden -notmatch '3 GB.*6 GB' -or
    @($oneriler | Where-Object Eylem -eq 'Temizlik').Count -ne 1 -or
    @($oneriler | Where-Object Eylem -eq 'Depolama').Count -ne 1) { throw 'Disk warning priority, reason or destination is wrong.' }
$windows = @($oneriler | Where-Object Eylem -eq 'WindowsUpdate')
if ($windows.Count -ne 2 -or $windows[0].Baslik -notmatch (Get-UptodayText 'yeniden başlatma' 'restart') -or $windows[1].Neden -notmatch (Get-UptodayText 'bekleyen yeniden başlatmayı' 'restart your computer')) {
    throw 'Windows Update recommendation did not account for pending restart.'
}
if (($oneriler | Where-Object Eylem -eq 'Uygulamalar').Neden -notmatch (Get-UptodayText 'Bağlantı.*doğrulanamadı' 'could not be verified.*connection')) {
    throw 'Failed application scan was presented as a verified result.'
}
Write-Host 'Prioritized recommendations, dependencies and incomplete scan passed.'
Get-ChildItem (Join-Path $kok 'Program') -Recurse -File -Include *.ps1,*.psm1 | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    if ($e.Count) { throw "Sozdizimi hatasi: $($_.FullName)" }
}
# Yükseltilmiş çalışan giriş betikleri modül yolunu ilk iş sistem klasörleriyle sınırlar; winget PATH'ten çağrılmaz
foreach ($giris in 'Program\Uptoday.ps1', 'Program\Kurulum.ps1') {
    $ilk = @(Get-Content (Join-Path $kok $giris) -Encoding UTF8 | Where-Object { $_ -match '^\$|^[A-Za-z]' -and $_ -notmatch '^param\(' })[0]
    if ($ilk -notmatch '^\$env:PSModulePath = ') { throw "Modul yolu ilk satirda sinirlanmiyor: $giris" }
}
if (Get-ChildItem (Join-Path $kok 'Program') -Recurse -File -Include *.ps1,*.psm1 | Select-String -Pattern "&\s*winget|'winget\.exe'\s*@\(|Get-Command\s+winget") { throw 'winget PATH uzerinden cagriliyor.' }
# Kurulu programların adı programa benzemeyen veri klasörleri "silinebilir" görünmemeli
& (Get-Module UptodayMotoru) {
    $kurulu = @('Microsoft Visual Studio Code', 'Node.js', 'IntelliJ IDEA Community Edition', 'JetBrains s.r.o.')
    foreach ($ad in 'Code', 'npm', 'npm-cache', 'JetBrains') {
        if (-not (Get-KlasorKorumaNedeni -Yol "C:\UptodayTestYok\AppData\Roaming\$ad" -KurulumKlasorleri $kurulu)) { throw "Kurulu programin veri klasoru silinebilir gorunuyor: $ad" }
    }
    if (Get-KlasorKorumaNedeni -Yol 'C:\UptodayTestYok\AppData\Roaming\EskiOyun' -KurulumKlasorleri $kurulu) { throw 'Kaldirilmis programin kalintisi korunuyor.' }
    if (Get-KlasorKorumaNedeni -Yol 'C:\UptodayTestYok\AppData\Roaming\npm' -KurulumKlasorleri @('Microsoft Visual Studio Code')) { throw 'Node.js yokken npm klasoru korunuyor.' }
}
$modul = Get-Module UptodayMotoru
& $modul {
    # winget yalnızca korumalı WindowsApps klasöründen kabul edilir
    function Get-AppxPackage { [pscustomobject]@{ Version = '9.0'; InstallLocation = 'C:\Users\Public\Sahte' } }
    $script:WingetYolu = $null
    if (Get-WingetYolu) { throw 'Korumasiz klasordeki winget kabul edildi.' }
    $korumali = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsApps')
    $gercek = @(Get-ChildItem -LiteralPath $korumali -Directory -Filter 'Microsoft.DesktopAppInstaller_*' -ErrorAction SilentlyContinue |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'winget.exe') })
    if ($gercek) {
        function Get-AppxPackage { [pscustomobject]@{ Version = '9.0'; InstallLocation = $gercek[0].FullName } }
        if ((Get-WingetYolu) -ne (Join-Path $gercek[0].FullName 'winget.exe')) { throw 'Korumali winget bulunamadi.' }
    }
    Remove-Item function:\Get-AppxPackage
    function Get-WingetYolu { 'winget.exe' }
    function winget.exe { $global:LASTEXITCODE = 1; 'Unavailable' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Basarisiz winget taramasi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = 0; 'No installed package found matching input criteria.' }
    if (@(Get-WingetTablosu).Count -ne 0) { throw 'Tablosuz basarili winget cikisi guncelleme yok sayilmadi.' }
    function winget.exe { $global:LASTEXITCODE = $script:WingetGuncelYok }
    if (@(Get-WingetTablosu).Count -ne 0) { throw 'Bos guncelleme sonucu hatali.' }
    if ((Get-YolDenetimi 'cmd.exe /c echo test') -ne 'Belirsiz') { throw 'Bagil komut yanlis siniflandirildi.' }
    if ((Get-YolDenetimi '\\server\share\test.exe') -ne 'Belirsiz') { throw 'Ag yolu yanlis siniflandirildi.' }
    foreach ($ornek in @(
        @{Yol='C:\Steam\Intel\updater.exe';Durum='Mevcut';Yayinci='Valve Corp.';Oneri='İnceleyin';Aciklama='eşleşmedi'},
        @{Yol='C:\Tools\steam-helper.exe';Durum='Mevcut';Yayinci='Valve Corp.';Oneri='İnceleyin';Aciklama='eşleşmedi'},
        @{Yol='C:\Tools\STEAM.EXE';Durum='Mevcut';Yayinci='Valve Corp.';Oneri='Kapatılabilir';Aciklama='Oyun istemcisi'},
        @{Yol='C:\Tools\steam.exe';Durum='Mevcut';Yayinci='Diğer Şirket';Oneri='İnceleyin';Aciklama='uyuşmuyor'},
        @{Yol='C:\Windows\SecurityHealthSystray.exe';Durum='Mevcut';Yayinci='Microsoft Corporation';Oneri='Kapatmayın';Aciklama='güvenlik'},
        @{Yol='C:\Tools\OneDrive.exe';Durum='Mevcut';Yayinci='';Oneri='İsteğe bağlı';Aciklama='eşitleme'},
        @{Yol='C:\Program Files\Bitdefender\seccenter.exe';Durum='Mevcut';Yayinci='Bitdefender SRL';Oneri='Kapatmayın';Aciklama='güvenlik'},
        @{Yol='C:\Program Files\Kaspersky Lab\avpui.exe';Durum='Mevcut';Yayinci='AO Kaspersky Lab';Oneri='Kapatmayın';Aciklama='güvenlik'},
        @{Yol='C:\Program Files\Norton\NortonUI.exe';Durum='Mevcut';Yayinci='Gen Digital Inc.';Oneri='Kapatmayın';Aciklama='güvenlik'},
        @{Yol='C:\Tools\avpui.exe';Durum='Mevcut';Yayinci='Sahte Ltd.';Oneri='İnceleyin';Aciklama='uyuşmuyor'},
        @{Yol='C:\Program Files\NVIDIA Corporation\NVIDIA app.exe';Durum='Mevcut';Yayinci='NVIDIA Corporation';Oneri='Kapatmayın';Aciklama='sürücü'},
        @{Yol='C:\Program Files\Razer\RazerAppEngine.exe';Durum='Mevcut';Yayinci='Razer Inc.';Oneri='İsteğe bağlı';Aciklama='Donanım'},
        @{Yol='C:\Program Files\Adobe\AdobeCollabSync.exe';Durum='Mevcut';Yayinci='Adobe Inc.';Oneri='Kapatılabilir';Aciklama='Güncelleyici'},
        @{Yol='C:\Program Files\CCleaner\CCleaner64.exe';Durum='Mevcut';Yayinci='Piriform Software Ltd';Oneri='Kapatılabilir';Aciklama='Güncelleyici'},
        @{Yol='C:\Tools\steam.exe';Durum='Bulunamadi';Yayinci='';Oneri='İnceleyin';Aciklama='bulunamadı'},
        @{Yol='powershell.exe';Durum='Belirsiz';Yayinci='';Oneri='İnceleyin';Aciklama='doğrulanamadı'}
    )) {
        $oneri = Get-BaslangicOnerisi -Yol $ornek.Yol -YolDurumu $ornek.Durum -Yayinci $ornek.Yayinci
        if ($oneri[0] -ne $ornek.Oneri -or $oneri[1] -notlike "*$($ornek.Aciklama)*") {
            throw "Başlangıç önerisi hatalı: $($ornek.Yol) ($($ornek.Durum))"
        }
    }
    Write-Host 'Startup recommendations passed: exact executable, publisher, missing and ambiguous targets.'
    function Get-CimInstance {
        [CmdletBinding()]param([Parameter(Position=0)]$ClassName,$Namespace,$Filter,$Property)
        switch ($ClassName) {
            'Win32_BaseBoard' { [pscustomobject]@{Manufacturer='Test';Product='Board';Version='1'} }
            'Win32_BIOS' { [pscustomobject]@{Manufacturer='Test';SMBIOSBIOSVersion='1';ReleaseDate=Get-Date} }
            'Win32_Processor' { [pscustomobject]@{Name='Test CPU';NumberOfCores=8;NumberOfLogicalProcessors=16;MaxClockSpeed=4000;SocketDesignation='Test'} }
            'Win32_PhysicalMemory' { [pscustomobject]@{DeviceLocator='DIMM1';Manufacturer='Test';PartNumber='Test';Capacity=16GB;SMBIOSMemoryType=26;ConfiguredClockSpeed=3200} }
            'Win32_VideoController' { [pscustomobject]@{Name='Test GPU';DriverVersion='1';CurrentHorizontalResolution=1920;CurrentVerticalResolution=1080;CurrentRefreshRate=60} }
            'WmiMonitorID' { [pscustomobject]@{Active=$true;UserFriendlyName=[uint16[]]@(84,101,115,116,0);ManufacturerName=[uint16[]]@(84,0);YearOfManufacture=2025} }
            'Win32_NetworkAdapter' { [pscustomobject]@{Name='Test LAN';Manufacturer='Test';Speed=1000000000} }
            'Win32_SoundDevice' { throw 'Test unavailable' }
            'Win32_Battery' { }
        }
    }
    function Get-PhysicalDisk { [CmdletBinding()]param() [pscustomobject]@{FriendlyName='Test SSD';Size=1TB;MediaType='SSD';BusType='NVMe';FirmwareVersion='1'} }
    function Get-PnpDevice { [CmdletBinding()]param([switch]$PresentOnly) [pscustomobject]@{FriendlyName='Test USB';Class='USB';Status='OK'} }
    $donanim = @(Get-DonanimAyrintilari)
    if ($donanim.Count -ne 10 -or @($donanim | Where-Object { $_.Kayitlar.Count -gt 0 }).Count -ne 8) { throw 'Donanim kategorileri eksik.' }
    if (-not ($donanim | Where-Object { $_.Kayitlar.Bilgi -match 'DDR4' })) { throw 'RAM bilgisi hatali.' }
    if (-not ($donanim | Where-Object { $_.Kayitlar.Ad -contains 'Test' })) { throw 'Monitor bilgisi hatali.' }
    $hataKategori = Get-DonanimKategori 'Unavailable' { throw 'Test' } { param($d) $d }
    if ($hataKategori.Kayitlar.Count -ne 0) { throw 'Donanim sorgu hatasi bos olmali.' }
    # Bakim motorunu yalnizca taklit edilen adimlarla calistir; sistem degisikligi yok.
    function Invoke-GeriYuklemeNoktasi { Tamam 'Test adimi' }
    function Invoke-SaglikKontrolu { Uyari 'Test uyarisi' }
    $script:TestLowBattery=$false
    function Get-BakimDurumu { [pscustomobject]@{DusukPil=$script:TestLowBattery;SistemBosGB=100;YenidenBaslat=$false} }
    function Write-BakimRaporu { throw 'Test rapor hatasi' }
    function Save-SonBakimDurumu { param($Sonuc) }
    function Send-BakimOzeti { param($Sonuc) $false }   # testten hiçbir zaman ağa gönderme
    function Send-HataRaporu { param($Bolum, $Kod, $Hata, [switch]$Bekle) $false }
    $script:TestMesajlari = New-Object 'System.Collections.Generic.List[object]'
    $oncekiCikis = $script:Cikis
    try {
        $script:Cikis = { param($o) $script:TestMesajlari.Add($o) }
        $sonuc = Invoke-BakimAdimlari -Adimlar @('GeriYukleme','Saglik')
        if ($sonuc.Uyari -ne 2 -or $sonuc.RaporYolu) { throw 'Rapor hatasi sonuc ozetine yansimadi.' }
        if (@($script:TestMesajlari.ToArray() | Where-Object Tur -eq 'ADIMSONUC').Count -ne 2) { throw 'Adim durumlari eksik.' }
        $sonMesaj = $script:TestMesajlari[$script:TestMesajlari.Count-1]
        if ($sonMesaj.Tur -ne 'ILERLEME' -or $sonMesaj.Yuzde -ne 100) { throw 'Bakim ilerlemesi tamamlanmadi.' }
        if (-not ($script:TestMesajlari.ToArray() | Where-Object { $_.Tur -eq 'ILERLEME' -and $_.Yuzde -eq -1 })) { throw 'Rapor hazirligi belirsiz ilerleme ile gosterilmedi.' }
        $script:TestLowBattery=$true
        function Invoke-WindowsUpdate { throw 'Deferred Windows Update must not run.' }
        $script:TestMesajlari.Clear()
        $ertelenen = Invoke-BakimAdimlari -Adimlar @('WindowsUpdate')
        $ertelenenAdim = @($ertelenen.AdimSonuclari | Where-Object Durum -eq 'Ertelendi')
        if ($ertelenenAdim.Count -ne 1 -or $ertelenenAdim[0].Neden -notmatch (Get-UptodayText 'Pil' 'battery') -or
            @($ertelenen.AdimSonuclari | Where-Object Durum -eq 'Atlandı').Count -ne 5) { throw 'Ertelenme nedeni veya seçim dışı adımlar eksik.' }
        if (-not ($sonuc.AdimSonuclari | Where-Object { $_.Durum -eq 'Uyarıyla tamamlandı' -and $_.Neden -eq 'Test uyarisi' }) -or
            -not ($sonuc.AdimSonuclari | Where-Object Durum -eq 'Tamamlandı')) { throw 'Adım sonuçları birbirine karıştı.' }
        if ($ertelenen.Hata -ne 0 -or $ertelenen.Uyari -lt 1 -or -not ($script:TestMesajlari.ToArray() | Where-Object { $_.Tur -eq 'ADIMSONUC' -and $_.Metin -match 'Ertelendi' })) { throw 'Deferred step did not preserve truthful results.' }
        # Gerçek Invoke-WindowsUpdate, taklit Windows Update COM nesneleriyle: yarım tarama ve yalnızca isteğe bağlı sürücü
        Remove-Item function:\Invoke-WindowsUpdate
        $script:TestLowBattery = $false
        function New-Object {
            param([string]$ComObject)
            switch ($ComObject) {
                'Microsoft.Update.Session' {
                    $arayici = [pscustomobject]@{}; $arayici | Add-Member ScriptMethod Search { param($q) $script:TestWuSonuc }
                    $oturum = [pscustomobject]@{ ClientApplicationID = ''; Arayici = $arayici }
                    $oturum | Add-Member ScriptMethod CreateUpdateSearcher { $this.Arayici }; $oturum
                }
                'Microsoft.Update.UpdateColl' { ,([System.Collections.ArrayList]::new()) }
                default { throw "Unexpected COM object: $ComObject" }
            }
        }
        try {
            $script:TestWuSonuc = [pscustomobject]@{ ResultCode = 4; Updates = @() }
            $yarim = Invoke-BakimAdimlari -Adimlar @('WindowsUpdate')
            $wu = $yarim.AdimSonuclari | Where-Object Ad -eq 'Windows Update'
            if ($wu.Durum -ne 'Tarama tamamlanamadı' -or $wu.Neden -notmatch (Get-UptodayText 'kontrol edilmedi' 'not checked')) { throw "Incomplete Windows Update scan reported as: $($wu.Durum)" }
            $script:TestWuSonuc = [pscustomobject]@{ ResultCode = 2; Updates = @([pscustomobject]@{ BrowseOnly = $true; Type = 2; Title = 'Test sürücü' }) }
            $istege = Invoke-BakimAdimlari -Adimlar @('WindowsUpdate')
            $metinler = @($istege.Ozet | ForEach-Object Metin) -join ' | '
            if (($istege.AdimSonuclari | Where-Object Ad -eq 'Windows Update').Durum -ne 'Tamamlandı' -or $istege.IstegeBagliSurucu -ne 1 -or
                $metinler -match 'yüklenecek güncelleme yok' -or $metinler -notmatch 'Zorunlu Windows güncellemeleri tamam') { throw "Optional driver messages contradictory: $metinler" }
            $script:TestWuSonuc = [pscustomobject]@{ ResultCode = 2; Updates = @([pscustomobject]@{ BrowseOnly = $false; Type = 2; Title = 'Önerilen test sürücüsü' }) }
            $ayri = Invoke-BakimAdimlari -Adimlar @('WindowsUpdate')
            if ($ayri.Hata -or (@($ayri.Ozet | ForEach-Object Metin) -join ' ') -notmatch 'ayrı güncelleme görevine') {
                throw 'Tam bakım sürücü görevinin uyumluluk denetimini atladı.'
            }
        } finally { Remove-Item function:\New-Object }
    } finally { $script:Cikis = $oncekiCikis }
    # Use a nonexistent test provider/key and mocks: no real registry operation.
    $gercekKaynaklar = $script:BaslangicKaynaklari
    $script:TestOnay = 'Test:\FakeApproval'
    $script:BaslangicKaynaklari = @(@{Onay=$script:TestOnay})
    $script:TestOrphan=$false; $script:TestBackup=$false; $script:TestDeleted=$false
    function Get-BaslangicKalintilari { if ($script:TestOrphan -and -not $script:TestDeleted) { [pscustomobject]@{Silinebilir=$true;Ad='Test.lnk';Konum=$script:TestOnay} } }
    function Get-VeriKlasoru { Join-Path $env:TEMP ('NeverWrite-' + [guid]::NewGuid().ToString('N')) }
    function New-Item { [CmdletBinding()]param($ItemType,$Path,[switch]$Force) }
    function Get-Item {
        [CmdletBinding()]param($LiteralPath,[switch]$Force)
        if ($LiteralPath -ne $script:TestOnay) { return [pscustomobject]@{Attributes=[IO.FileAttributes]::Directory} }
        $fake=[pscustomobject]@{}
        $fake | Add-Member ScriptMethod GetValueKind { param($n) [Microsoft.Win32.RegistryValueKind]::Binary }
        $fake | Add-Member ScriptMethod GetValue { param($n) ,([byte[]]@(2,0,0,0,0,0,0,0,0,0,0,0)) }
        $fake | Add-Member ScriptMethod GetValueNames { if (-not $script:TestDeleted) { 'Test.lnk' } }
        return $fake
    }
    function Set-Content { [CmdletBinding()]param($LiteralPath,$Encoding,[Parameter(ValueFromPipeline)]$Value) process { $script:TestBackup=$true } }
    function Remove-ItemProperty { [CmdletBinding()]param($LiteralPath,$Name) if ($LiteralPath -ne $script:TestOnay -or $Name -ne 'Test.lnk') { throw 'Unsafe removal attempt.' }; $script:TestDeleted=$true }
    try {
        $reddedildi=$false
        try { Remove-BaslangicOnayKalintisi -Onay $script:TestOnay -Ad 'Test.lnk' | Out-Null } catch { $reddedildi=$true }
        if (-not $reddedildi -or $script:TestDeleted) { throw 'Valid startup record not protected.' }
        $script:TestOrphan=$true
        $silindi=Remove-BaslangicOnayKalintisi -Onay $script:TestOnay -Ad 'Test.lnk'
        if (-not $silindi -or $script:TestBackup -or -not $script:TestDeleted) { throw 'Orphan removal test failed (must delete without backup).' }
    } finally { $script:BaslangicKaynaklari = $gercekKaynaklar }
}
[xml]$xaml = Get-Content (Join-Path $kok 'Program\Arayuz\AnaPencere.xaml') -Raw -Encoding UTF8
$inventoryTest = Join-Path ([IO.Path]::GetTempPath()) ('BakimInventory-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($inventoryTest)
try {
    & (Get-Module UptodayMotoru) {
        param($dir)
        $oldData=$script:Veri
        try {
            $script:Veri=$dir
            if (Get-SaglikTaramasi) { throw 'Scan record exists before any scan.' }
            Save-SaglikTaramasi ([pscustomobject]@{Puan=72;UygulamaGuncelleme=5})
            $tr = Get-SaglikTaramasi
            if (-not ($tr.Tarih -as [datetime]) -or $tr.Puan -ne 72 -or $tr.UygulamaGuncelleme -ne 5) { throw 'Scan record not saved.' }
            Remove-Item (Join-Path $dir 'Tarama.json')
            if ((Get-BakimAyarlari).GeriBildirimIzni -ne ($env:GITHUB_ACTIONS -ne 'true')) { throw 'Feedback default is wrong (on for users, off in CI).' }
            $ayar = Get-BakimAyarlari; $ayar.GeriBildirimIzni=$false; Save-BakimAyarlari $ayar
            if (Send-HataRaporu -Bolum Test -Bekle) { throw 'Telemetry sent without consent.' }
            $envelope = (New-HataRaporu -Bolum Test -Kod 123) -split "`n"
            $header = $envelope[0] | ConvertFrom-Json
            $item = $envelope[1] | ConvertFrom-Json
            $event = $envelope[2] | ConvertFrom-Json
            if ($header.event_id -ne $event.event_id -or $item.length -ne [Text.Encoding]::UTF8.GetByteCount($envelope[2]) -or $event.tags.hata_kodu -ne '123' -or $event.user.ip_address) { throw 'Invalid telemetry envelope.' }
            if (@($event.PSObject.Properties.Name | Where-Object { $_ -notin 'event_id','timestamp','platform','level','release','message','tags','fingerprint','contexts','user' }).Count) { throw 'Unexpected telemetry data.' }
            if ($event.message -ne 'Uptoday: Test (123)' -or $event.release -ne "Uptoday@$script:Surum") { throw 'Unexpected Uptoday error event identity.' }
            # Gercek hata kaydi: tur, konum ve yigin gider; dosya yolu kalir, e-posta ayiklanir
            $kayit = try { throw "Dosya acilamadi: C:\Users\deneme\x.log ad@ornek.com" } catch { $_ }
            $hz = (New-HataRaporu -Bolum Test -Hata $kayit) -split "`n"
            $ho = $hz[2] | ConvertFrom-Json
            if (($hz[1] | ConvertFrom-Json).length -ne [Text.Encoding]::UTF8.GetByteCount($hz[2]) -or $ho.tags.hata_turu -ne 'System.Management.Automation.RuntimeException' -or -not $ho.exception.values[0].value -or -not $ho.tags.konum) { throw 'Hata kaydi zarfi hatali.' }
            if ($ho.exception.values[0].value -ne 'Dosya acilamadi: C:\Users\deneme\x.log <e-posta>') { throw 'Hata mesaji beklenen bicimde degil (e-posta ayiklanmali, yol kalmali).' }
            if ($ho.extra.yigin -match '[a-zA-Z]:[\\]') { throw 'Hata yigininda tam yol kaldi.' }
            if ((Hide-KisiselBilgi ('x' * 400)).Length -gt 301) { throw 'Uzun metin kisaltilmadi.' }
            $summaryEnvelope = (New-BakimOzeti ([pscustomobject]@{
                Hata=0;Uyari=0;Ozet=@();Adimlar=@();Sure='0 dk';YenidenBaslat=$false
                Atlananlar=@([pscustomobject]@{Oge='private-skipped-item.tmp';Neden='Test'})
            })) -split "`n"
            $summaryHeader = $summaryEnvelope[0] | ConvertFrom-Json
            $summaryEvent = $summaryEnvelope[2] | ConvertFrom-Json
            if ($summaryEnvelope[2] -match 'private-skipped-item|Atlananlar') { throw 'Local skipped-item details leaked into telemetry.' }
            if ($summaryHeader.dsn -cne $header.dsn -or $summaryEvent.message -notlike 'Uptoday bakım:*' -or $summaryEvent.release -cne $event.release) {
                throw 'Maintenance and error events do not share the Uptoday reporting identity.'
            }
            # Bakim ozeti: varsayilan acik, kapatilinca gonderilmez, zarf gecerli ve IP icermez
            $ayar = Get-BakimAyarlari
            $ayar.GeriBildirimIzni=$false; Save-BakimAyarlari $ayar
            if ((Get-BakimAyarlari).GeriBildirimIzni -or (Send-BakimOzeti ([pscustomobject]@{}))) { throw 'Kapatilan bakim ozeti gonderildi.' }
            # Yarim kalmis / bozuk ayar dosyasi izni kendiliginden acmamali; sayi olmayan saklama gunu bakimi bozmamali
            $ayarYolu = Join-Path (Get-VeriKlasoru) 'Ayarlar.json'
            $ayarYedek = [IO.File]::ReadAllText($ayarYolu)
            [IO.File]::WriteAllText($ayarYolu, '{"RaporSaklamaGun":')
            if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Bozuk ayar dosyasi gonderim iznini acti.' }
            [IO.File]::WriteAllText($ayarYolu, '{"BakimOzetiIzni":false,"HataRaporuIzni":true}')
            if ((Get-BakimAyarlari).GeriBildirimIzni) { throw 'Eski bakim ozeti tercihi tasinmadi.' }
            [IO.File]::WriteAllText($ayarYolu, '{"BakimOzetiIzni":true,"HataRaporuIzni":false}')
            if (-not (Get-BakimAyarlari).GeriBildirimIzni) { throw 'Eski bakim ozeti izni tasinmadi.' }
            [IO.File]::WriteAllText($ayarYolu, '{"RaporSaklamaGun":"abc","BakimOzetiIzni":false}')
            if ((Get-BakimAyarlari).RaporSaklamaGun -ne 60) { throw 'Gecersiz saklama gunu kabul edildi.' }
            # Bos veya gecersiz adim listesi otomatik bakimi durdurmamali; gecerli secim sirasiyla korunmali
            foreach ($bozuk in '{"SeciliAdimlar":[]}', '{"SeciliAdimlar":["Yok"]}', '{"SeciliAdimlar":null}') {
                [IO.File]::WriteAllText($ayarYolu, $bozuk)
                if ((@((Get-BakimAyarlari).SeciliAdimlar) -join ',') -ne ((Get-VarsayilanAdimlar) -join ',')) { throw "Gecersiz adim listesi varsayilana donmedi: $bozuk" }
            }
            [IO.File]::WriteAllText($ayarYolu, '{"SeciliAdimlar":["Temizlik","Yok","Saglik"]}')
            if ((@((Get-BakimAyarlari).SeciliAdimlar) -join ',') -ne 'Saglik,Temizlik') { throw 'Gecerli adim secimi korunmadi.' }
            [IO.File]::WriteAllText($ayarYolu, $ayarYedek)
            # Joker karakterli arama her klasoru eslestirmemeli; Turkce I kucuk/buyuk harf eslesmesini bozmamali
            if (@(Find-ProgramKalinti -Aranan '***').Count -or @(Find-ProgramKalinti -Aranan 'a?b?c').Count -or @(Find-ProgramKalinti -Aranan '-.-').Count) { throw 'Joker karakterli arama reddedilmedi.' }
            $eskiKultur = [Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
                if (-not (Test-Desenle 'CONTOSO WIRELESS LAN DRIVER' '\b(driver|wireless)\b') -or -not (Test-Desenle 'INTEL' '^(Intel)')) { throw 'Turkce I eslesmesi hatali.' }
            } finally { [Threading.Thread]::CurrentThread.CurrentCulture = $eskiKultur }
            if ((ConvertTo-UcParcaliSurum 'v5.5.0') -gt (ConvertTo-UcParcaliSurum '5.5') -or -not ((ConvertTo-UcParcaliSurum '5.4.10') -gt (ConvertTo-UcParcaliSurum '5.4.9'))) { throw 'Surum karsilastirmasi hatali.' }
            # Surucu kaynaklari: markali bilgisayar, yer tutucu adli toplama masaustu (anakart), sanal makine, bilinmeyen marka
            $sis = { param($u,$m) [pscustomobject]@{Manufacturer=$u;Model=$m} }
            $ak = { param($u,$p) [pscustomobject]@{Manufacturer=$u;Product=$p} }
            $u = Get-SurucuUreticisi -Sistem (& $sis 'Dell Inc.' 'Latitude 5440')
            if ($u.Ad -ne 'Dell' -or $u.Kaynak -ne 'Sistem' -or -not $u.Adres -or $u.Model -ne 'Latitude 5440') { throw 'Dell taninmadi.' }
            foreach ($hp in 'HP','Hewlett-Packard') { if ((Get-SurucuUreticisi -Sistem (& $sis $hp 'X')).Ad -ne 'HP') { throw "HP taninmadi: $hp" } }
            $u = Get-SurucuUreticisi -Sistem (& $sis 'System manufacturer' 'System Product Name') -Anakart (& $ak 'Micro-Star International Co., Ltd.' 'MAG B550 TOMAHAWK')
            if ($u.Ad -ne 'MSI' -or $u.Kaynak -ne 'Anakart' -or $u.Model -ne 'MAG B550 TOMAHAWK') { throw 'Anakart ureticisi (MSI) taninmadi.' }
            $u = Get-SurucuUreticisi -Sistem (& $sis 'To Be Filled By O.E.M.' 'To Be Filled By O.E.M.') -Anakart (& $ak 'ASRock' 'B450M Pro4')
            if ($u.Ad -ne 'ASRock' -or $u.Kaynak -ne 'Anakart') { throw 'Anakart ureticisi (ASRock) taninmadi.' }
            if (-not (Get-SurucuUreticisi -Sistem (& $sis 'Microsoft Corporation' 'Virtual Machine')).Sanal) { throw 'Hyper-V sanal makinesi taninmadi.' }
            if ((Get-SurucuUreticisi -Sistem (& $sis 'Microsoft Corporation' 'Surface Laptop 5')).Ad -ne 'Microsoft Surface') { throw 'Surface taninmadi.' }
            $u = Get-SurucuUreticisi -Sistem (& $sis 'Acme Computers' 'X1')
            if ($u.Ad -ne 'Acme Computers' -or $u.Arac -or $u.Sanal) { throw 'Bilinmeyen marka yanlis eslesti.' }
            if (Get-SurucuUreticisi -Sistem (& $sis 'Default string' 'Default string') -Anakart (& $ak 'Default string' '')) { throw 'Yer tutucu marka uretici sayildi.' }
            $firmalar = [ordered]@{
                'PCI\VEN_10EC&DEV_8168&SUBSYS_86771043&REV_15\4&1' = 'Realtek'; 'HDAUDIO\FUNC_01&VEN_10EC&DEV_0897&SUBSYS_1043' = 'Realtek'
                'USB\VID_8087&PID_0026\5&2' = 'Intel'; 'ACPI\INT33A1\1' = 'Intel'; 'ACPI\VEN_ELAN&DEV_0001\0' = 'Elan'; 'ACPI\10EC5280\0' = 'Realtek'
                'PCI\VEN_10DE&DEV_2204' = 'NVIDIA'; 'USB\VID_27C6&PID_5395' = 'Goodix'; 'ROOT\LEGACY_X\0000' = $null; 'PCI\VEN_ABCD&DEV_0001' = $null
            }
            # Turkce Windows'ta da (I harfi) dogru calismali; CI Ingilizce oldugu icin kultur burada zorlanir
            $eskiKultur = [Threading.Thread]::CurrentThread.CurrentCulture
            try {
                foreach ($kultur in 'tr-TR','en-US') {
                    [Threading.Thread]::CurrentThread.CurrentCulture = $kultur
                    foreach ($k in $firmalar.Keys) { if ((Get-DonanimFirmasi $k) -ne $firmalar[$k]) { throw "Donanim firmasi yanlis ($kultur): $k -> $(Get-DonanimFirmasi $k)" } }
                    if ((Get-SurucuUreticisi -Sistem (& $sis 'MICRO-STAR INTERNATIONAL CO., LTD' 'MS-7C91')).Ad -ne 'MSI') { throw "Buyuk harfli MSI taninmadi ($kultur)." }
                }
            } finally { [Threading.Thread]::CurrentThread.CurrentCulture = $eskiKultur }
            $dell = Get-SurucuUreticisi -Sistem (& $sis 'Dell Inc.' 'XPS 13')
            if ((Get-SurucuKaynagi 'Realtek' $dell) -notmatch 'Dell Command' -or (Get-SurucuKaynagi 'Intel' $dell) -notmatch '^Intel Driver' -or
                (Get-SurucuKaynagi 'Realtek' $null) -notmatch 'anakart') { throw 'Surucu kaynagi onerisi hatali.' }
            if (-not (Test-TemelEkranSurucusu ([pscustomobject]@{InfFilename='display.inf';Name='Microsoft Basisanzeigeadapter'})) -or
                (Test-TemelEkranSurucusu ([pscustomobject]@{InfFilename='oem12.inf';Name='NVIDIA GeForce RTX 3090'}))) { throw 'Temel ekran surucusu tespiti hatali.' }
            if ((Get-AygitSorunu 28) -ne 'sürücüsü kurulu değil' -or (Get-AygitSorunu 43) -notmatch 'kod 43' -or (Get-AygitSorunu 999) -ne 'sorun kodu 999') { throw 'Aygit sorun aciklamasi hatali.' }
            # Eski bilgisayar markalari yeni sahibine yonlenir; bilinmeyen kasa ureticisi satan markaya yonlendirilir
            $eskiler = [ordered]@{ 'Compaq'='HP'; 'IBM'='Lenovo'; 'Gateway'='Acer'; 'Packard Bell BV'='Acer'; 'eMachines'='Acer'; 'Sony Corporation'='VAIO (Sony)'; 'TOSHIBA'='Dynabook (Toshiba)'; 'FUJITSU SIEMENS'='Fujitsu' }
            foreach ($k in $eskiler.Keys) { if ((Get-SurucuUreticisi -Sistem (& $sis $k 'X')).Ad -ne $eskiler[$k]) { throw "Eski marka taninmadi: $k" } }
            $u = Get-SurucuUreticisi -Sistem (& $sis 'Quanta' 'TW9')
            if ($u.Ad -ne 'Quanta' -or $u.Arac -notmatch 'satan markan' -or $u.Adres) { throw 'Kasa ureticisi yonlendirmesi hatali.' }
            # Eski ve yaygin donanim firmalari
            $eskiFirmalar = [ordered]@{
                'PCI\VEN_1039&DEV_6330' = 'SiS'; 'PCI\VEN_5333&DEV_8C2E' = 'S3 Graphics'; 'PCI\VEN_102B&DEV_0522' = 'Matrox'; 'PCI\VEN_1814&DEV_0781' = 'Ralink (MediaTek)'
                'HDAUDIO\FUNC_01&VEN_8384&DEV_7690' = 'SigmaTel (IDT)'; 'HDAUDIO\FUNC_01&VEN_11D4&DEV_1984' = 'Analog Devices (SoundMAX)'; 'PCI\VEN_1002&DEV_9442' = 'AMD (ATI)'
                'USB\VID_0A12&PID_0001' = 'Cambridge Silicon Radio (CSR)'; 'USB\VID_148F&PID_3070' = 'Ralink (MediaTek)'; 'USB\VID_04A9&PID_1769' = 'Canon'
                'ACPI\TOS6205\2' = 'Toshiba'; 'ACPI\PNP0C0A\1' = 'Windows standart aygıtı'; 'PCI\VEN_11C1&DEV_0630' = 'Agere (LSI)'
            }
            foreach ($k in $eskiFirmalar.Keys) { if ((Get-DonanimFirmasi $k) -ne $eskiFirmalar[$k]) { throw "Eski donanim firmasi yanlis: $k -> $(Get-DonanimFirmasi $k)" } }
            if ($script:PciFirmalari.Count -lt 100 -or $script:UsbFirmalari.Count -lt 120 -or
                @(@($script:PciFirmalari.Keys) + @($script:UsbFirmalari.Keys) | Where-Object { $_ -cnotmatch '^[0-9A-F]{4}$' }).Count) { throw 'Firma tablolari eksik ya da bozuk.' }
            # Tabloda olmayan aygit: Windows'un kayitli ureticisi kullanilir; genel adlar firma sayilmaz; aranabilir kisa kimlik
            if ((Get-AygitFirmasi ([pscustomobject]@{InstanceId='PCI\VEN_ABCD&DEV_0001';Manufacturer='Foo Electronics'})) -ne 'Foo Electronics' -or
                (Get-AygitFirmasi ([pscustomobject]@{InstanceId='ROOT\X';Manufacturer='(Standard system devices)'}))) { throw 'Kayitli uretici yedegi hatali.' }
            if ((Get-KisaKimlik 'PCI\VEN_1234&DEV_5678&SUBSYS_00000000&REV_01\3&11583659&0&E0') -ne 'PCI\VEN_1234&DEV_5678') { throw 'Kisa kimlik hatali.' }
            if ((Get-SurucuKaynagi 'Canon' $dell) -notmatch '^Canon destek' -or (Get-SurucuKaynagi 'SigmaTel (IDT)' $dell) -notmatch 'Dell Command' -or
                (Get-SurucuKaynagi 'VMware (sanal makine)' $dell) -notmatch 'konuk') { throw 'Cevre birimi / bilesen / sanal makine kaynagi hatali.' }
            $ozetSonuc = [pscustomobject]@{ Ozet=@([pscustomobject]@{Tur='OK';Metin='Test'}); Adimlar=@('Saglik'); Hata=0; Uyari=1; YenidenBaslat=$false; Sure='1 dk 0 sn' }
            $oz = (New-BakimOzeti $ozetSonuc) -split "`n"
            $ozOlay = $oz[2] | ConvertFrom-Json
            if (($oz[1] | ConvertFrom-Json).length -ne [Text.Encoding]::UTF8.GetByteCount($oz[2]) -or $ozOlay.level -ne 'info' -or $ozOlay.tags.bilgisayar -ne $env:COMPUTERNAME -or $ozOlay.extra.sonuclar -ne '[OK] Test' -or $ozOlay.user.ip_address) { throw 'Bakim ozeti zarfi hatali.' }
            $ozGizli = (New-BakimOzeti ([pscustomobject]@{ Ozet=@([pscustomobject]@{Tur='UYARI';Metin="Silinemedi: C:\Users\deneme\a.tmp (ad@ornek.com)"}); Adimlar=@(); Hata=0; Uyari=1 })) -split "`n"
            if (($ozGizli[2] | ConvertFrom-Json).extra.sonuclar -ne '[UYARI] Silinemedi: C:\Users\deneme\a.tmp (<e-posta>)') { throw 'Bakim ozetinde e-posta ayiklanmadi.' }
            $ayar = Get-BakimAyarlari; $ayar.GeriBildirimIzni=$true; Save-BakimAyarlari $ayar
            if (-not (Get-BakimAyarlari).GeriBildirimIzni) { throw 'Consent not persisted.' }
            # Synthetic event only, on the dedicated development PR, never on release or normal CI.
            if ($env:GITHUB_ACTIONS -eq 'true' -and $env:GITHUB_HEAD_REF -eq 'donanim-kalici-envanter') {
                if (-not (Send-HataRaporu -Bolum Test -Kod 49 -Bekle)) { throw 'Sentry synthetic event delivery failed.' }
                Write-Host 'Sentry synthetic event accepted.'
            }
            $ayar.GeriBildirimIzni=$false; Save-BakimAyarlari $ayar
            if (Send-HataRaporu -Bolum Test -Bekle) { throw 'Revoked consent ignored.' }
            if (Get-DonanimKaydi) { throw 'Unexpected initial inventory.' }
            $sample=@([pscustomobject]@{Baslik='CPU';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='First';Bilgi='8 cores'})})
            Save-DonanimKaydi $sample | Out-Null
            if ((Get-DonanimKaydi).Liste[0].Kayitlar[0].Ad -ne 'First') { throw 'Inventory persistence failed.' }
            $sample[0].Kayitlar[0].Ad='Second'
            Save-DonanimKaydi $sample | Out-Null
            if ((Get-DonanimKaydi).Liste[0].Kayitlar[0].Ad -ne 'Second') { throw 'Inventory replacement failed.' }
            [IO.File]::WriteAllText((Join-Path $dir 'Donanim.json'),'invalid json')
            if (Get-DonanimKaydi) { throw 'Corrupt inventory accepted.' }
        } finally { $script:Veri=$oldData }
    } $inventoryTest
} finally {
    [IO.File]::Delete((Join-Path $inventoryTest 'Donanim.json'))
    [IO.File]::Delete((Join-Path $inventoryTest 'Ayarlar.json'))
    [IO.Directory]::Delete($inventoryTest)
}
Write-Host 'Hardware inventory persistence passed.'
$donanimBildirimTest = Join-Path ([IO.Path]::GetTempPath()) ('UptodayHardwareFeedback-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($donanimBildirimTest)
try {
    & (Get-Module UptodayMotoru) {
        param($dir)
        $fixture = @{ Izin=$false; Basarili=$false; Zarf=@(); Kayit=$null }
        $eskiSaltOkunur = $script:SaltOkunur
        function Open-DonanimGeriBildirimKaydi {
            $anahtar = [pscustomobject]@{Fixture=$fixture}
            $anahtar | Add-Member -MemberType ScriptMethod -Name GetValue -Value { param($Name) $this.Fixture.Kayit }
            $anahtar | Add-Member -MemberType ScriptMethod -Name SetValue -Value { param($Name,$Value,$Kind) $this.Fixture.Kayit=$Value }
            $anahtar | Add-Member -MemberType ScriptMethod -Name Dispose -Value {}
            $anahtar
        }
        function Get-BakimAyarlari { [pscustomobject]@{ GeriBildirimIzni=$fixture.Izin } }
        function Get-VeriKlasoru { $dir }
        function Get-UptodayUserHistoryFolder { param([switch]$Olustur) $dir }
        function Send-SentryZarfi($Zarf) { $fixture.Zarf += $Zarf; $fixture.Basarili }
        $aygitlar = @(
            [pscustomobject]@{InstanceId='PCI\VEN_10DE&DEV_1234&SUBSYS_01234567&REV_A1\DEVICE-SERIAL';ConfigManagerErrorCode=28}
            [pscustomobject]@{InstanceId='PCI\VEN_10DE&DEV_1234&SUBSYS_01234567&REV_A1\OTHER-SERIAL';ConfigManagerErrorCode=28}
            [pscustomobject]@{InstanceId='USB\VID_ABCD&PID_1234\PRIVATE-USB';ConfigManagerErrorCode=0;FriendlyName='PRIVATE-NAME'}
            [pscustomobject]@{InstanceId='PCI\VEN_10DE&DEV_4321\KNOWN';ConfigManagerErrorCode=0}
            [pscustomobject]@{InstanceId='USB\VID_0000&PID_1234\FAILED';ConfigManagerErrorCode=28}
            [pscustomobject]@{InstanceId='USB\VID_ABCD&PID_5678\DISABLED';ConfigManagerErrorCode=22}
            [pscustomobject]@{InstanceId='ACPI\PNP0C0E\BUILTIN';ConfigManagerErrorCode=0}
            [pscustomobject]@{InstanceId='ROOT\ACME0000\VIRTUAL';ConfigManagerErrorCode=28}
        )
        $ci = $env:GITHUB_ACTIONS
        try {
            $env:GITHUB_ACTIONS = 'true'
            $fixture.Izin=$true
            Send-DonanimGeriBildirimi $aygitlar
            $env:GITHUB_ACTIONS = $null
            $fixture.Izin=$false
            Send-DonanimGeriBildirimi $aygitlar
            $yol=Join-Path $dir 'DonanimGeriBildirim.json'
            if ($fixture.Zarf.Count -or $fixture.Kayit) { throw 'Hardware feedback ignored CI suppression or the user preference.' }
            $fixture.Izin=$true
            $script:SaltOkunur=$true
            Send-DonanimGeriBildirimi $aygitlar
            if ($fixture.Zarf.Count -ne 1 -or $fixture.Kayit) { throw 'A failed upload was marked as delivered.' }
            $fixture.Basarili=$true
            Send-DonanimGeriBildirimi $aygitlar
            $script:SaltOkunur=$false
            Send-DonanimGeriBildirimi $aygitlar
            if ($fixture.Zarf.Count -ne 2 -or -not $fixture.Kayit) { throw 'Maintenance did not honor standard scan delivery history.' }
            $farkli = @([pscustomobject]@{InstanceId='PCI\VEN_10DE&DEV_5678\MISSING';ConfigManagerErrorCode=28})
            Send-DonanimGeriBildirimi $farkli
            $script:SaltOkunur=$true
            Send-DonanimGeriBildirimi $farkli
            Send-DonanimGeriBildirimi $aygitlar
            if ($fixture.Zarf.Count -ne 3) { throw 'The scan did not honor recent deliveries after a different report.' }
            $fixture.Zarf = @($fixture.Zarf[1])
            $fixture.Kayit=$null
            $imza = @((Get-DonanimGeriBildirimAdaylari $aygitlar | Sort-Object Neden,Kimlik -Unique) | ForEach-Object { "$($_.Neden):$($_.Kimlik)" }) -join ';'
            Save-SessizGuncellemeRaporu @{Surum=$script:Surum; Imza=$imza; Tarih=[datetime]::UtcNow.ToString('o')} $yol
            Send-DonanimGeriBildirimi $aygitlar
            if ($fixture.Zarf.Count -ne 1) { throw 'A previously delivered legacy report was sent again.' }
            $lines=$fixture.Zarf[-1] -split [char]10
            $item=$lines[1] | ConvertFrom-Json
            $event=$lines[2] | ConvertFrom-Json
            $devices=@($event.extra.aygitlar)
            if ($item.length -ne [Text.Encoding]::UTF8.GetByteCount($lines[2]) -or $event.tags.tur -ne 'donanim_eslestirme' -or
                $devices.Count -ne 2 -or $devices[0].Neden -ne 'SurucuEksik' -or $devices[1].Neden -ne 'UreticiEslesmiyor' -or
                'PCI\VEN_10DE&DEV_1234&SUBSYS_01234567&REV_A1' -cnotin $devices.Kimlik -or 'USB\VID_ABCD&PID_1234' -cnotin $devices.Kimlik -or
                $lines[2] -match 'SERIAL|PRIVATE|BUILTIN|VIRTUAL|DISABLED|bilgisayar') {
                throw 'Hardware feedback contained incorrect classifications or fields outside the model identity.'
            }
        } finally { $env:GITHUB_ACTIONS=$ci; $script:SaltOkunur=$eskiSaltOkunur }
    } $donanimBildirimTest
} finally {
    [IO.File]::Delete((Join-Path $donanimBildirimTest 'DonanimGeriBildirim.json'))
    [IO.Directory]::Delete($donanimBildirimTest)
}
Write-Host 'Hardware feedback: consent, CI suppression, model-only IDs, failed send retry, shared normal/elevated history and legacy duplicate suppression passed.'
$ozetTest = Join-Path ([IO.Path]::GetTempPath()) ('UptodayOverview-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($ozetTest)
try {
    & (Get-Module UptodayMotoru) {
        param($dir)
        $olcumler = [System.Collections.Generic.List[bool]]::new()
        $durum = @{ BakimHatasi=0; TaramaHatasi=$false }
        function Get-UptodayUserHistoryFolder([switch]$Olustur) { $dir }
        function Get-SonBakimDurumu { [pscustomobject]@{ Hata=$durum.BakimHatasi } }
        function Get-HaftalikBakim { [pscustomobject]@{ Kurulu=$true } }
        function Get-SistemOzeti([switch]$Tarama) {
            if ($durum.TaramaHatasi) { throw 'Simulated measurement failure' }
            $olcumler.Add([bool]$Tarama)
            [pscustomobject]@{
                Isletim='Windows 11'; RamGB=16; Islemci="CPU $($olcumler.Count)"
                Diskler=@([pscustomobject]@{Harf='C:'; ToplamGB=100; BosGB=40; DoluYuzde=60})
                SonTarama=$(if ($Tarama) { [pscustomobject]@{Tarih=(Get-Date).ToString('o')} })
                Puan=100; Oneriler=@(@{Baslik='Measurement language'})
            }
        }
        $dosya = Join-Path $dir 'SistemOzeti.json'
        $ilk = Get-KayitliSistemOzeti
        if ($olcumler.Count -ne 1 -or $olcumler[0] -or -not (Test-Path -LiteralPath $dosya)) { throw 'The first overview did not persist a lightweight measurement.' }
        $durum.BakimHatasi=1
        $kayitli = Get-KayitliSistemOzeti
        if ($olcumler.Count -ne 1 -or $kayitli.Islemci -ne $ilk.Islemci -or
            $kayitli.OlcumZamani -ne $ilk.OlcumZamani -or $kayitli.Diskler[0].DoluYuzde -ne 60 -or
            $kayitli.SonBakim.Hata -ne 1 -or -not $kayitli.Haftalik.Kurulu -or 'Raporlar' -notin $kayitli.Oneriler.Eylem) {
            throw 'Overview did not restore the measurement and refresh maintenance metadata.'
        }
        $yeni = Get-KayitliSistemOzeti -Yenile
        if ($olcumler.Count -ne 2 -or -not $olcumler[1] -or -not $yeni.SonTarama) { throw 'Manual diagnostics did not refresh the overview.' }
        $durum.TaramaHatasi=$true
        try { $null = Get-KayitliSistemOzeti -Yenile; throw 'Expected diagnostics to fail.' }
        catch { if ($_.Exception.Message -ne 'Simulated measurement failure') { throw } }
        $kayitli = Get-KayitliSistemOzeti
        if ($olcumler.Count -ne 2 -or $kayitli.Islemci -ne $yeni.Islemci -or -not $kayitli.SonTarama) { throw 'Failed diagnostics overwrote the last measurement.' }
        [IO.File]::WriteAllText($dosya,'invalid json')
        $durum.TaramaHatasi=$false
        $onarilan = Get-KayitliSistemOzeti
        if ($olcumler.Count -ne 3 -or $olcumler[2] -or $onarilan.Islemci -ne 'CPU 3') { throw 'Invalid overview cache did not recover.' }
    } $ozetTest
} finally {
    [IO.File]::Delete((Join-Path $ozetTest 'SistemOzeti.json'))
    [IO.Directory]::Delete($ozetTest)
}
Write-Host 'System overview: first measurement, cached startup, manual diagnostics, failed refresh and corrupt cache recovery passed.'
$kalintiKoku = Join-Path ([IO.Path]::GetTempPath()) ('UptodayResidue-' + [guid]::NewGuid().ToString('N'))
$eskiYerel = $env:LOCALAPPDATA
$eskiDolasim = $env:APPDATA
try {
    $env:LOCALAPPDATA = Join-Path $kalintiKoku 'Local'
    $env:APPDATA = Join-Path $kalintiKoku 'Roaming'
    $adayYolu = Join-Path $env:LOCALAPPDATA 'ArchiveKit'
    [void][IO.Directory]::CreateDirectory($adayYolu)
    $dosya = Join-Path $adayYolu 'history.log'
    [IO.File]::WriteAllText($dosya, 'fixture')
    $eski = (Get-Date).AddDays(-120)
    [IO.File]::SetLastWriteTime($dosya, $eski)
    [IO.Directory]::SetLastWriteTime($adayYolu, $eski)
    Initialize-KalintiGeriDonusumu
    & (Get-Module UptodayMotoru) {
        param($AdayYolu, $Dosya, $Eski, $Kok)
        $tasinan = Join-Path $Kok 'RecycledFixture'
        $ayar = @{ Kapasite=1MB; Kullaniliyor=$false }
        function Get-KurulumKlasorleri { param([switch]$Dogrula) if ($ayar.Kullaniliyor) { $AdayYolu } }
        function Get-AppxPackage { [CmdletBinding()]param() }
        function Get-CimInstance { [CmdletBinding()]param($ClassName) }
        function Get-BaslangicProgramlari {}
        function Get-GeriDonusumKapasitesi { $ayar.Kapasite }
        function Move-KalintiGeriDonusume([string]$Yol) {
            if ($Yol -ne $AdayYolu) { throw 'Unexpected recycle target.' }
            [IO.Directory]::Move($Yol, $tasinan)
        }

        $olaylar = @()
        function Get-WinEvent { [CmdletBinding()]param($FilterHashtable,$MaxEvents) $olaylar }
        if ((Test-KalintiAdi 'Decoder' 'Code') -or -not (Test-KalintiAdi 'Archive-Kit' 'Archive Kit')) { throw 'Residue name boundary failed.' }
        $aday = Find-ProgramKalinti -Aranan 'ArchiveKit' | Where-Object Konum -eq $AdayYolu
        if (-not $aday.KutuyaUygun -or $aday.Bayt -ne 7 -or $aday.Program -notmatch 'ArchiveKit.*ad benzerliği' -or
            $aday.Bilgi -notmatch '90 gündür') { throw 'Residue scan lost size, reason, association or eligibility.' }
        $belirsiz = Find-ProgramKalinti -Aranan 'Archive' | Where-Object Konum -eq $AdayYolu
        if ($belirsiz.KutuyaUygun) { throw 'A partial name match enabled recycling.' }
        if (-not $belirsiz) { throw 'Camel case match lost.' }
        $olaylar = @([pscustomobject]@{TimeCreated=$Eski.AddDays(2);Properties=@(@{Value='Archive Kit'},$null,$null,@{Value='0'})})
        $msi = Find-ProgramKalinti 'Archive Kit' | Where-Object Konum -eq $AdayYolu
        if ($msi.Program -notmatch 'Windows Installer') { throw 'MSI evidence lost.' }
        $olaylar[0].TimeCreated=$Eski.AddDays(-1)
        if ((Find-ProgramKalinti 'ArchiveKit' | Where-Object Konum -eq $AdayYolu).KutuyaUygun) { throw 'Reused folder offered.' }
        $olaylar[0].Properties[3].Value='1603'
        if ((Get-KalintiKaldirmaKayitlari).Count) { throw 'Failed uninstall accepted.' }
        $olaylar = @()
        $npm = Join-Path $env:LOCALAPPDATA 'npm-cache'
        [void][IO.Directory]::CreateDirectory($npm)
        if (-not (Find-ProgramKalinti 'Node.js' | Where-Object Konum -eq $npm)) { throw 'Known owner missed.' }
        $eskiDurum = Get-KalintiKlasorOzeti -Yol $AdayYolu
        if (-not (Get-KalintiKutuEngeli $AdayYolu '' $eskiDurum)) { throw 'Unassociated folder was offered for recycling.' }
        $exe = Join-Path $AdayYolu 'tool.exe'
        [IO.File]::WriteAllText($exe,'fixture')
        [IO.File]::SetLastWriteTime($exe,$Eski)
        [IO.Directory]::SetLastWriteTime($AdayYolu,$Eski)
        if ((Find-ProgramKalinti -Aranan 'ArchiveKit' | Where-Object Konum -eq $AdayYolu).KutuyaUygun) { throw 'Folder with executable content was offered for recycling.' }
        [IO.File]::Delete($exe)
        [IO.Directory]::SetLastWriteTime($AdayYolu,$Eski)

        [IO.File]::AppendAllText($Dosya, 'changed')
        [IO.File]::SetLastWriteTime($Dosya,$Eski)
        if ((Remove-KalintiKlasoru -Aday $aday) -ne 'Hata' -or (Get-SonSilmeMesaji) -notmatch 'değişti') { throw 'Changed contents were accepted.' }
        [IO.File]::WriteAllText($Dosya,'fixture')
        [IO.File]::SetLastWriteTime($Dosya,$Eski)
        $ayar.Kullaniliyor=$true
        if ((Remove-KalintiKlasoru -Aday $aday) -ne 'Hata' -or (Get-SonSilmeMesaji) -notmatch 'kullanıyor') { throw 'A newly registered install folder was accepted.' }
        $ayar.Kullaniliyor=$false
        $ayar.Kapasite=0
        if ((Remove-KalintiKlasoru -Aday $aday) -ne 'Hata' -or -not [IO.Directory]::Exists($AdayYolu)) { throw 'Unavailable Recycle Bin did not leave the source intact.' }
        $ayar.Kapasite=1MB
        if ((Remove-KalintiKlasoru -Aday $aday) -ne 'Tamam' -or -not [IO.Directory]::Exists($tasinan)) { throw 'Rechecked candidate was not passed to the recycle operation.' }
    } $adayYolu $dosya $eski $kalintiKoku
} finally {
    $env:LOCALAPPDATA = $eskiYerel
    $env:APPDATA = $eskiDolasim
    if ($kalintiKoku.StartsWith([IO.Path]::GetTempPath(),[StringComparison]::OrdinalIgnoreCase) -and [IO.Directory]::Exists($kalintiKoku)) {
        [IO.Directory]::Delete($kalintiKoku,$true)
    }
}
Write-Host 'Residue search and recycle-only validation passed.'
$diskKok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayDisk-' + [guid]::NewGuid().ToString('N'))
try {
    $diskA = Join-Path $diskKok 'A'; $diskB = Join-Path $diskKok 'B'; $diskDis = Join-Path ([IO.Path]::GetTempPath()) ('UptodayDiskDis-' + [guid]::NewGuid().ToString('N'))
    foreach ($k in $diskA, $diskB, $diskDis) { [void][IO.Directory]::CreateDirectory($k) }
    $ornek = New-Object byte[] (3MB); (New-Object Random 7).NextBytes($ornek)
    [IO.File]::WriteAllBytes((Join-Path $diskA 'bir.bin'), $ornek); [IO.File]::WriteAllBytes((Join-Path $diskB 'iki.bin'), $ornek)
    $ornek[1MB + 5] = [byte](($ornek[1MB + 5] + 1) % 256)   # yalnızca orta örnekte fark
    [IO.File]::WriteAllBytes((Join-Path $diskB 'farkli.bin'), $ornek)
    [IO.File]::WriteAllBytes((Join-Path $diskDis 'dis.bin'), (New-Object byte[] 4MB))
    cmd /c mklink /J "$(Join-Path $diskKok 'Bag')" "$diskDis" | Out-Null
    & (Get-Module UptodayMotoru) {
        param($diskKok, $diskA, $diskB)
        $r = Invoke-DiskCozumlemesi -Yol $diskKok -BuyukEsik 2MB -KopyaEsik 2MB
        if ($r.Kok.Bayt -ne 9MB -or $r.Dosya -ne 3) { throw "Disk analyzer counted junction or wrong size: $($r.Kok.Bayt) / $($r.Dosya)" }
        $bag = $r.Kok.Altlar | Where-Object Ad -eq 'Bag'
        if (-not $bag.Baglanti -or $bag.Bayt -ne 0 -or ($r.Kok.Altlar | Select-Object -First 1).Ad -ne 'B') { throw 'Disk analyzer junction or ordering wrong.' }
        if (@($r.Dosyalar).Count -ne 3 -or @($r.Dosyalar | Where-Object KutuyaUygun).Count) { throw 'Disk analyzer big files wrong or temp files marked movable.' }
        $kopya = @(Find-MuhtemelKopyalar @($r.Dosyalar | ForEach-Object { [pscustomobject]@{ Ad=$_.Ad; Yol=$_.Yol; Klasor=$_.Klasor; Bayt=$_.Bayt; SonDegisiklik=$_.SonDegisiklik } }))
        if ((@($kopya | ForEach-Object Ad | Sort-Object) -join ',') -ne 'bir.bin,iki.bin') { throw "Duplicate detection wrong: $(@($kopya | ForEach-Object Ad) -join ',')" }
        function Get-IndirilenlerKlasoru { $diskA }
        $alt = [IO.Directory]::CreateDirectory((Join-Path $diskA 'alt'))
        $eski = Join-Path $alt.FullName 'yarim.crdownload'
        [IO.File]::WriteAllText($eski,'test')
        [IO.File]::SetCreationTimeUtc($eski,[datetime]::UtcNow.AddDays(-45))
        [IO.File]::SetLastWriteTimeUtc($eski,[datetime]::UtcNow.AddDays(-40))
        [IO.File]::WriteAllText((Join-Path $alt.FullName 'yeni.part'),'test')
        $bytes = [byte[]]::new(6MB)
        foreach ($ad in 'a.bin','b.bin','c.bin') {
            if ($ad -eq 'c.bin') { $bytes[2MB] = 1 }
            [IO.File]::WriteAllBytes((Join-Path $diskA $ad),$bytes)
        }
        $scan = Invoke-DiskCozumlemesi -Yol $diskKok -KopyaEsik 5MB
        if ($scan.Kok.Bayt -ne (27MB + 8) -or @($scan.Dosyalar | Where-Object Tur -eq 'Aynı içerik').Count -ne 2 -or
            @($scan.Dosyalar | Where-Object Tur -eq 'Yarım indirme adayı').Count -ne 1 -or $scan.Dosyalar.Ad -contains 'c.bin') {
            throw "Disk content or download detection failed: $($scan.Dosyalar.Ad) $($scan.Dosyalar.Tur)"
        }
        $kisisel = @("$diskA\")
        if (Get-DiskDosyaEngeli (Join-Path $diskA 'bir.bin') $kisisel) { throw 'Personal file rejected.' }
        function Get-IndirilenlerKlasoru { $null }
        foreach ($yol in (Join-Path $diskB 'iki.bin'), (Join-Path $diskA '.gizli\x.bin'), (Join-Path $diskA 'arac.exe')) {
            if (-not (Get-DiskDosyaEngeli $yol $kisisel)) { throw "Unsafe disk move allowed: $yol" }
        }
        $sonuc = Move-DiskDosyasiGeriDonusume ([pscustomobject]@{ Yol = (Join-Path $diskB 'iki.bin'); Bayt = 3MB; SonDegisiklik = (Get-Date) })
        if ($sonuc.Tamam -or -not [IO.File]::Exists((Join-Path $diskB 'iki.bin'))) { throw 'Disk move outside personal folders was not refused.' }
    } $diskKok $diskA $diskB
} finally {
    if ([IO.Directory]::Exists($diskKok)) { [IO.Directory]::Delete((Join-Path $diskKok 'Bag')); [IO.Directory]::Delete($diskKok, $true) }
    if ($diskDis -and [IO.Directory]::Exists($diskDis)) { [IO.Directory]::Delete($diskDis, $true) }
}
Write-Host 'Disk space analyzer passed.'
$cleanupRoot=Join-Path ([IO.Path]::GetTempPath()) ('BakimCleanup-' + [guid]::NewGuid().ToString('N'))
try {
    $ic = Join-Path $cleanupRoot 'Kok'; $alt = Join-Path $ic 'Alt'; $bos = Join-Path $ic 'EskiBos'; $disari = Join-Path $cleanupRoot 'Disari'; $gunluk = Join-Path $cleanupRoot 'Gunluk'
    foreach ($k in $alt, $bos, $disari, $gunluk) { [void][IO.Directory]::CreateDirectory($k) }
    $eski = [datetime]::UtcNow.AddDays(-10)
    $f = @{ Eski = (Join-Path $ic 'eski.tmp'); AltEski = (Join-Path $alt 'eski.dat'); Yeni = (Join-Path $ic 'yeni.tmp'); Kilitli = (Join-Path $ic 'kilitli.tmp')
            SaltOkunur = (Join-Path $ic 'salt.tmp'); Disari = (Join-Path $disari 'disari.tmp'); Log = (Join-Path $gunluk 'a.log'); Txt = (Join-Path $gunluk 'b.txt') }
    foreach ($p in $f.Values) { [IO.File]::WriteAllText($p, 'test') }
    foreach ($p in $f.Values) { if ($p -ne $f.Yeni) { [IO.File]::SetLastWriteTimeUtc($p, $eski) } }
    [IO.File]::SetAttributes($f.SaltOkunur, 'ReadOnly')
    $bag = Join-Path $ic 'Baglanti'
    cmd /c mklink /J "$bag" "$disari" | Out-Null
    foreach ($k in $alt, $bos) { [IO.Directory]::SetLastWriteTimeUtc($k, $eski) }
    & (Get-Module UptodayMotoru) {
        param($ic, $gunluk, $f, $bag)
        function Get-TemizlikKategorileri { @(
            @{ Kod = 'Deneme'; Ad = 'Deneme'; Kokler = @($ic, 'goreli\yol'); Gun = 2; Otomatik = $true }
            @{ Kod = 'Gunluk'; Ad = 'Gunluk'; Kokler = @($gunluk); Desen = @('*.log'); Gun = 2; Otomatik = $true }
            @{ Kod = 'Tarayici'; Ad = 'Tarayici'; Kokler = @($gunluk); Gun = 0; Surec = 'powershell' }
        ) }
        $kutu = Join-Path (Split-Path $ic) 'Kutu'
        [void][IO.Directory]::CreateDirectory($kutu); [IO.File]::WriteAllText((Join-Path $kutu 'desktop.ini'), 'x')
        if ((Invoke-TemizlikTaramasi -Kategori @{ Kod = 'GeriDonusum'; Ad = 'Kutu'; Kokler = @($kutu); Gun = 0 }).Sayi) { throw 'Recycle Bin desktop.ini counted as junk.' }
        $toplu = Invoke-TemizlikTaramasi @{ Kokler=@($ic); Tur='GeriDonusum'; Gun=0 }
        if (-not $toplu.Kismi) { throw 'Nested junction missed in bulk cleanup.' }
        $cift = Invoke-TemizlikTaramasi @{ Kokler=@($gunluk,$gunluk); Gun=0 }
        if ($cift.Bayt -ne 8 -or $cift.Sayi -ne 2 -or (Format-Boyut 8) -ne '8 B' -or (Format-Boyut 1024) -notmatch 'KB$') { throw 'Incorrect byte count or units.' }
        $yonlenen = Invoke-TemizlikTaramasi @{ Kokler=@((Join-Path $bag 'disari.tmp')); Gun=0 } -Sil
        if (-not $yonlenen.Kismi -or $yonlenen.Sayi -or -not [IO.File]::Exists($f.Disari)) { throw 'Redirected parent accepted.' }
        $on = Find-TemizlikKategorileri
        $d = $on.Kategoriler | Where-Object Kod -eq 'Deneme'
        if ($d.Sayi -ne 3 -or $d.Bayt -ne 12 -or $d.Atlanan -ne 1) { throw "Cleanup preview wrong: $($d.Sayi) files / $($d.Bayt) bytes (junction or fresh file counted?)" }
        if (($on.Kategoriler | Where-Object Kod -eq 'Gunluk').Sayi -ne 1) { throw 'Cleanup pattern filter failed.' }
        if (-not ($on.Kategoriler | Where-Object Kod -eq 'Tarayici').Durum) { throw 'Running browser not reported.' }
        if (@($f.Values | Where-Object { [IO.File]::Exists($_) }).Count -ne 8) { throw 'Preview deleted files.' }
        $kilit = [IO.File]::Open($f.Kilitli, 'Open', 'Read', 'Read')
        try { $r = Remove-TemizlikKategorileri -Kodlar 'Deneme', 'Gunluk', 'Tarayici' } finally { $kilit.Dispose() }
        if ($r.Silinen -ne 3 -or $r.Atlanan -lt 3) { throw "Cleanup counts wrong: deleted=$($r.Silinen) skipped=$($r.Atlanan)" }
        $skipped = ($r.Sonuclar | Where-Object Kod -eq 'Deneme').Atlananlar
        if (($skipped | Where-Object Oge -eq $f.Kilitli).Neden -notmatch 'kullanımda' -or
            ($skipped | Where-Object Oge -eq $f.SaltOkunur).Neden -notmatch 'salt okunur') { throw 'Locked and protected files did not get distinct reasons.' }
        if (-not ($r.Sonuclar | Where-Object Kod -eq 'Tarayici').YenidenDenenebilir) { throw 'Running browser should be retryable.' }
        foreach ($p in $f.Eski, $f.AltEski, $f.Log) { if ([IO.File]::Exists($p)) { throw "Old file not cleaned: $p" } }
        foreach ($p in $f.Yeni, $f.Kilitli, $f.SaltOkunur, $f.Disari, $f.Txt) { if (-not [IO.File]::Exists($p)) { throw "Protected file deleted: $p" } }
        if ([IO.Directory]::Exists((Join-Path $ic 'EskiBos')) -or [IO.Directory]::Exists((Join-Path $ic 'Alt'))) { throw 'Old empty folders were not removed.' }
        if (-not [IO.Directory]::Exists($ic) -or -not [IO.Directory]::Exists($bag)) { throw 'Cleanup removed a root folder or junction.' }
    } $ic $gunluk $f $bag
    $kategoriler = & (Get-Module UptodayMotoru) { Get-TemizlikKategorileri }
    foreach ($kod in 'KullaniciTemp','WindowsTemp','HataRaporlari','Gunlukler','TeslimIyilestirme') { if (-not ($kategoriler | Where-Object { $_.Kod -eq $kod -and $_.Otomatik })) { throw "Automatic cleanup category missing: $kod" } }
    foreach ($kod in 'GeriDonusum','EskiWindows','Dokumler','Golgelendirici') { if (-not ($kategoriler | Where-Object { $_.Kod -eq $kod -and -not $_.Otomatik })) { throw "Opt-in cleanup category wrong: $kod" } }
    if ($kategoriler | Where-Object { $_.Kod -like 'Tarayici*' -and ($_.Otomatik -or @($_.Kokler | Where-Object { $_ -notmatch '\\(Cache|Code Cache|GPUCache|ShaderCache|GrShaderCache|GraphiteDawnCache|DawnGraphiteCache|DawnWebGPUCache|cache2|startupCache)$' }).Count) }) { throw 'Browser cleanup reaches beyond cache folders.' }
} finally {
    if (Test-Path (Join-Path $cleanupRoot 'Kok\Baglanti')) { [IO.Directory]::Delete((Join-Path $cleanupRoot 'Kok\Baglanti')) }
    Get-ChildItem $cleanupRoot -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Attributes = 'Normal' } catch {} }
    Remove-Item -LiteralPath $cleanupRoot -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host 'Isolated advanced cleanup passed.'
& (Join-Path $PSScriptRoot 'TemizlikSenaryolari.ps1')

& (Get-Module UptodayMotoru) {
    $var = $true
    $ag = $false
    $kip = 'Bos'
    function Test-Winget { $var }
    function Test-UygulamaAgBaglantisi { $ag }
    function Get-UygulamaGuncellemeleri {
        if (-not $ag) { throw 'Unexpected WinGet invocation without a network interface.' }
        switch ($kip) {
            'Dns' { throw [ComponentModel.Win32Exception]::new([int]0x80072EE7, 'Test: DNS') }
            'Kaynak' { throw 'Test: kaynak okunamadi.' }
        }
    }
    if ((Get-UygulamaTaramaSonucu).Durum -ne 'Baglanti') { throw 'Offline scan attempted WinGet.' }
    $var = $false
    if ((Get-UygulamaTaramaSonucu).Durum -ne 'WingetYok') { throw 'Missing WinGet status lost.' }
    $var = $true; $ag = $true; $kip = 'Dns'
    if ((Get-UygulamaTaramaSonucu).Durum -ne 'Baglanti') { throw 'DNS failure misclassified.' }
    $kip = 'Kaynak'
    if ((Get-UygulamaTaramaSonucu).Durum -ne 'Denetlenemedi') { throw 'Other scan failure misclassified.' }
    $kip = 'Bos'
    $sonuc = Get-UygulamaTaramaSonucu
    if ($sonuc.Durum -ne 'Tamam' -or $sonuc.Liste.Count -ne 0) { throw 'Empty successful scan was treated as a failure.' }
}
& (Get-Module UptodayMotoru) {
    function Get-WinEvent {
        [CmdletBinding()]param($FilterHashtable,$MaxEvents)
        if ($FilterHashtable.Id -ne 101 -or $MaxEvents -ne 300) { throw 'Unexpected query.' }
        foreach ($value in '420','200','invalid') {
            $eventRow = [pscustomobject]@{TimeCreated=Get-Date;Ms=$value}
            $eventRow | Add-Member ScriptMethod ToXml {
                '<Event><EventData><Data Name="Path">C:\Apps\steam.exe</Data><Data Name="DegradationTime">' + $this.Ms + '</Data></EventData></Event>'
            }
            $eventRow
        }
    }
    $times = Get-BaslangicGecikmeleri
    if ($times.Count -ne 1 -or $times['C:\Apps\steam.exe'].Ms -ne 420 -or $times['D:\Apps\steam.exe']) { throw 'Startup event attribution failed.' }
    function Get-WinEvent { throw 'Access denied' }
    if ((Get-BaslangicGecikmeleri).Count) { throw 'Missing log reported as measured.' }
    if ((Get-BaslangicOnerisi 'C:\Apps\steam.exe' 'Mevcut' 'Valve')[1] -notmatch 'güncellemeleri') { throw 'Missing startup consequence.' }
}
Write-Host 'Application scan statuses passed: offline, DNS failure, missing WinGet, other failures and successful empty result.'
& (Get-Module UptodayMotoru) {
    $secimler = @(
        [pscustomobject]@{Id='test.ok';Ad='OK';Kurulu='1';Yeni='2';Kaynak='winget'}
        [pscustomobject]@{Id='test.hata';Ad='Failure';Kurulu='1';Yeni='3';Kaynak='winget'}
        [pscustomobject]@{Id='test.degisti';Ad='Changed';Kurulu='1';Yeni='2';Kaynak='winget'}
        [pscustomobject]@{Id='test.yok';Ad='No longer applicable';Kurulu='1';Yeni='2';Kaynak='winget'}
    )
    $guncel = @($secimler[0], $secimler[1], [pscustomobject]@{Id='test.degisti';Kurulu='1';Yeni='3';Kaynak='winget'}, $secimler[3])
    $calls = [Collections.Generic.List[string]]::new()
    $scanStatus = 'Tamam'
    function Get-UygulamaTaramaSonucu { [pscustomobject]@{Durum=$scanStatus;Liste=$guncel} }
    function Get-BakimDurumu {}
    function Get-BakimAdimiEngeli {}
    function Get-WingetYolu { 'winget.exe' }
    function Start-Sleep { param($Seconds) }
    $testVersion = '2'
    function winget.exe {
        $global:LASTEXITCODE = 0
        if (($args -join ' ') -notmatch '^list --id test.ok --exact --source winget ') { throw 'Wrong verification query.' }
        "Example   test.ok   $testVersion"
    }
    function Invoke-Harici($Dosya,$Arguman) {
        $calls.Add(($Arguman -join ' '))
        switch ($Arguman[2]) {
            'test.ok' { 0 }
            'test.hata' { 34 }
            'test.yok' { $script:WingetGuncelYok }
            default { throw 'Unexpected update requested.' }
        }
    }
    $r = @(Invoke-SeciliUygulamaGuncellemeleri $secimler)
    if ($calls.Count -ne 3 -or $calls[0] -notmatch '--source winget --version 2$') { throw 'Previewed source and version were not passed to WinGet.' }
    if ($r[0].Durum -ne 'Güncellendi' -or $r[1].Durum -ne 'Başarısız' -or -not $r[1].YenidenDenenebilir -or
        $r[2].Durum -ne 'Atlandı' -or $r[2].YenidenDenenebilir -or $r[3].Durum -ne 'Güncelleme yok') { throw 'Application outcome or retry classification failed.' }
    foreach ($testVersion in '1','Unknown','2…') {
        $r = Invoke-SeciliUygulamaGuncellemeleri @($secimler[0])
        if ($r.Durum -ne 'Doğrulanamadı' -or $r.Neden -notmatch (Get-UptodayText 'yeniden tarayın' 'scan again')) { throw 'Unverified install reported as updated.' }
    }
    $testVersion = '2'
    $calls.Clear()
    $testCodes = [Collections.Generic.Queue[int]]::new()
    function Invoke-Harici($Dosya,$Arguman) { $calls.Add($Arguman[2]); $testCodes.Dequeue() }
    $testCodes.Enqueue(0x8A150102)
    $testCodes.Enqueue(0)
    $r = Invoke-SeciliUygulamaGuncellemeleri @($secimler[0])
    if ($calls.Count -ne 2 -or $r.Durum -ne 'Güncellendi') { throw 'Busy installer retry failed.' }
    $testCodes.Enqueue(0x8A15010A)
    $r = Invoke-SeciliUygulamaGuncellemeleri @($secimler[0])
    if ($r.Durum -ne 'Atlandı' -or -not $script:YenidenBaslatGerekli -or $r.YenidenDenenebilir) { throw 'Pending restart missed.' }
    $script:YenidenBaslatGerekli = $false
    $testCodes.Enqueue(0x8A150105)
    $r = Invoke-SeciliUygulamaGuncellemeleri @($secimler[0])
    if ($r.Neden -notmatch (Get-UptodayText 'boş alan' 'free disk space')) { throw 'Disk error missed.' }
    $calls.Clear()
    $scanStatus = 'Baglanti'
    $r = @(Invoke-SeciliUygulamaGuncellemeleri $secimler)
    if ($calls.Count -or @($r | Where-Object YenidenDenenebilir).Count -ne 4) { throw 'Offline preview was applied or was not retryable.' }
}
Write-Host 'Selected application update revalidation and outcomes passed.'
& (Get-Module UptodayMotoru) {
    function New-TestDriver($Id, $Revision, [switch]$Hidden, [switch]$Mandatory, [switch]$DownloadFails) {
        [pscustomobject]@{
            Identity=[pscustomobject]@{UpdateID=$Id;RevisionNumber=$Revision}; Title="Driver $Id - 2.3.4.5"
            DriverHardwareID='PCI\Fixture'; DriverModel='Model fixture'; DriverManufacturer='OEM'; DriverProvider='Publisher fixture'
            DriverClass='Display'; DriverVerDate=[datetime]'2026-10-01'; MaxDownloadSize=1MB
            BrowseOnly=-not $Mandatory; IsHidden=[bool]$Hidden; IsInstalled=$false; EulaAccepted=$true; IsDownloaded=-not $DownloadFails
        }
    }
    $catalog = @(
        (New-TestDriver 'ok' 101)
        (New-TestDriver 'partial' 102)
        (New-TestDriver 'failed' 103)
        (New-TestDriver 'cancelled' 104)
        (New-TestDriver 'download' 105 -DownloadFails)
        (New-TestDriver 'changed' 106)
        (New-TestDriver 'hidden' 107 -Hidden)
        (New-TestDriver 'automatic' 108 -Mandatory)
    )
    $device = [pscustomobject]@{Name='Display fixture';DeviceID='PNP-1';ConfigManagerErrorCode=0;HardwareID=@('PCI\Fixture');CompatibleID=@()}
    $installed = [pscustomobject]@{DeviceID='PNP-1';DriverVersion='1.2.3.4'}
    $candidate = ConvertTo-SurucuGuncellemesi $catalog[0] @($device) @($installed)
    if ($candidate.Kurulu -ne '1.2.3.4' -or $candidate.Yeni -ne '2.3.4.5' -or $candidate.Aygit -ne 'Display fixture' -or $candidate.Yayinci -ne 'Publisher fixture' -or $candidate.Revizyon -ne 101) {
        throw 'Driver preview lost identity, device or version metadata.'
    }
    if ((ConvertTo-SurucuGuncellemesi $catalog[0] @($device,$device) @($installed)).Kurulu -ne 'Doğrulanamadı') {
        throw 'Ambiguous hardware match was shown as verified.'
    }

    $generic = [pscustomobject]@{DeviceID='PNP-2';CompatibleID=@('PCI\Fixture')}
    if ((ConvertTo-SurucuGuncellemesi $catalog[0] @($generic,$device) @($installed)).AygitId -ne 'PNP-1') { throw 'Exact device match lost.' }
    if ((ConvertTo-SurucuSurumu '1.10') -le (ConvertTo-SurucuSurumu '1.9.99') -or
        (ConvertTo-SurucuSurumu '2.3') -ne (ConvertTo-SurucuSurumu '2.3.0.0')) { throw 'Driver comparison failed.' }
    $missing = [pscustomobject]@{DeviceID='PNP-1';HardwareID=@('PCI\Fixture');ConfigManagerErrorCode=28}
    $missingPackage = New-TestDriver 'missing' 109
    $missingPackage.Title = 'USB Device Version: 10.4.1'
    $firstInstall = ConvertTo-SurucuGuncellemesi $missingPackage @($missing) @()
    if ($firstInstall.Engel -or $firstInstall.Kurulu -ne 'Kurulu değil' -or $firstInstall.Yeni -ne '10.4.1') { throw 'Missing driver not recognized.' }
    $missing.ConfigManagerErrorCode=0
    if (-not (ConvertTo-SurucuGuncellemesi $missingPackage @($missing) @()).Engel) { throw 'Unknown inventory treated as missing driver.' }
    $devices = @($device)
    foreach ($index in 1..4) {
        $catalog[$index].DriverHardwareID = "USB\Fixture$index"
        $devices += [pscustomobject]@{DeviceID="USB-$index";HardwareID=@($catalog[$index].DriverHardwareID);ConfigManagerErrorCode=0}
    }
    $searcher = [pscustomobject]@{ Catalog=$catalog; ResultCode=2 }
    $searcher | Add-Member ScriptMethod Search {
        param($Query)
        if ($Query -notmatch 'IsHidden=0') { throw 'Driver search does not exclude hidden updates.' }
        [pscustomobject]@{ ResultCode=$this.ResultCode; Updates=$this.Catalog }
    }
    $downloadResult = [pscustomobject]@{}
    $downloadResult | Add-Member ScriptMethod GetUpdateResult { param($Index) [pscustomobject]@{ResultCode=4; HResult=[int]0x80072EE2} }
    $downloader = [pscustomobject]@{ Updates=$null; Result=$downloadResult }
    $downloader | Add-Member ScriptMethod Download { $this.Result }
    $installResult = [pscustomobject]@{ RebootRequired=$false; Codes=@(2,3,4,5) }
    $installResult | Add-Member ScriptMethod GetUpdateResult {
        param($Index) [pscustomobject]@{ ResultCode=$this.Codes[$Index]; RebootRequired=($Index -eq 0); HResult=0 }
    }
    $installer = [pscustomobject]@{ Updates=$null; Result=$installResult; Fails=$false }
    $installer | Add-Member ScriptMethod Install {
        if ($this.Fails) { throw 'Fixture installer failed to return a result.' }
        $this.Result
    }
    $session = [pscustomobject]@{ Searcher=$searcher; Downloader=$downloader; Installer=$installer }
    $session | Add-Member ScriptMethod CreateUpdateSearcher { $this.Searcher }
    $session | Add-Member ScriptMethod CreateUpdateDownloader { $this.Downloader }
    $session | Add-Member ScriptMethod CreateUpdateInstaller { $this.Installer }
    $condition = [pscustomobject]@{DusukPil=$false;SistemBosGB=15;YenidenBaslat=$false}
    $restore = [Collections.Generic.List[bool]]::new()
    function New-WuOturumu { $session }
    function New-Object { [CmdletBinding()]param($ComObject) if ($ComObject -ne 'Microsoft.Update.UpdateColl') { throw 'Unexpected COM object.' }; ,([Collections.ArrayList]::new()) }
    function Invoke-GeriYuklemeNoktasi { $restore.Add($true) }
    function Get-BakimDurumu { $condition }

    $inventoryState = @{ Reads=0; Active='2.3.4.5' }
    function Get-SurucuEnvanteri {
        $inventoryState.Reads++
        $version = if ($inventoryState.Reads -eq 1) { $installed.DriverVersion } else { $inventoryState.Active }
        $records = foreach ($item in $devices) { [pscustomobject]@{ DeviceID=$item.DeviceID; DriverVersion=$version } }
        [pscustomobject]@{ Aygitlar=$devices; Suruculer=$records }
    }
    $selected = @(foreach ($g in $catalog) {
        $target = ($devices | Where-Object { $g.DriverHardwareID -in $_.HardwareID }).DeviceID
        [pscustomobject]@{AygitId=$target; Kurulu='1.2.3.4'; Yeni='2.3.4.5'; Id=$g.Identity.UpdateID; Revizyon=if($g.Identity.UpdateID -eq 'changed'){105}else{$g.Identity.RevisionNumber}; Ad=$g.Title}
    })
    $r = Install-IstegeBagliSuruculer $selected
    if ($r.Sonuclar.Count -ne 8 -or -not $r.YenidenBaslat -or -not $r.Sonuclar[0].YenidenBaslat -or $restore.Count -ne 1 -or
        ($r.Sonuclar.Durum -join '|') -ne 'Kuruldu|Uyarıyla tamamlandı|Başarısız|Atlandı|Atlandı|Atlandı|Atlandı|Atlandı' -or
        $r.Sonuclar[4].Neden -notmatch '80072EE2' -or $r.Sonuclar[5].Neden -notmatch 'revizyon' -or
        ($installer.Updates | ForEach-Object { $_.Identity.UpdateID }) -join ',' -ne 'ok,partial,failed,cancelled') {
        throw 'Driver batch lost status, download reason, revision filtering or reboot information.'
    }
    if ($r.Sonuclar[7].Neden -notmatch 'başka bir paket') { throw 'Competing packages were not detected.' }
    $inventoryState.Reads=0
    $r = Install-IstegeBagliSuruculer @($selected[7])
    if ($r.Sonuclar[0].Durum -ne 'Kuruldu') { throw 'Regular Windows Update driver was not verified.' }
    $inventoryState.Reads=0
    $inventoryState.Active='1.2.3.4'
    $r = Install-IstegeBagliSuruculer @($selected[0])
    if ($r.Sonuclar[0].Durum -ne 'Doğrulanamadı' -or $r.Sonuclar[0].Neden -notmatch 'Yeniden başlat') { throw 'Old active driver reported installed.' }
    foreach ($version in '2.3.4.5','10.0.0.0') {
        $inventoryState.Reads=0
        $installed.DriverVersion=$version
        $r = Install-IstegeBagliSuruculer @($selected[0])
        if ($r.Sonuclar[0].Durum -ne 'Atlandı' -or $r.Sonuclar[0].Neden -notmatch 'eski|zaten') { throw 'Duplicate or downgrade allowed.' }
    }
    $installed.DriverVersion='1.2.3.4'
    $inventoryState.Reads=0
    $installer.Fails = $true
    $r = Install-IstegeBagliSuruculer @($selected[0])
    if ($r.Sonuclar[0].Durum -ne 'Doğrulanamadı' -or $null -ne $r.YenidenBaslat) { throw 'An interrupted driver installation reported a definite outcome.' }

    $restore.Clear()
    $condition.YenidenBaslat = $true
    $r = Install-IstegeBagliSuruculer @($selected[0])
    if (-not $r.YenidenBaslat -or $r.Sonuclar[0].Neden -notmatch (Get-UptodayText 'yeniden başlat' 'restart') -or $restore.Count) { throw 'A pending restart did not defer driver installation.' }
    $condition.YenidenBaslat = $false
    $searcher.ResultCode = 3
    $r = Install-IstegeBagliSuruculer @($selected[0])
    if ($r.Sonuclar[0].Durum -ne 'Atlandı' -or $r.Sonuclar[0].Neden -notmatch 'doğrulanamadı' -or $restore.Count) { throw 'A partial driver scan was used for installation.' }
}
Write-Host 'Driver preview, batch results, revision checks and reboot outcomes passed.'
# Tek kopya kilidi: yonetici izinleriyle acilir, baska is parcacigi ayni kilidi alamaz (sistemde kalici bir sey olusturmaz)
$baslaticiAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $kok 'Program\Uptoday.ps1'), [ref]$null, [ref]$null)
$kilitAdi = 'Local\UptodayTest-' + [guid]::NewGuid().ToString('N')
$kilit = Open-TekKopyaKilidi $kilitAdi
try {
    if (-not $kilit.WaitOne(0)) { throw 'Bos tek kopya kilidi alinamadi.' }
    $digerIs = [powershell]::Create().AddScript({ param($ad) $m = [System.Threading.Mutex]::OpenExisting($ad); try { $m.WaitOne(0) } finally { $m.Dispose() } }).AddArgument($kilitAdi)
    try { if (@($digerIs.Invoke())[0]) { throw 'Tutulan tek kopya kilidi ikinci kez alindi.' } } finally { $digerIs.Dispose() }
    $kilit.ReleaseMutex()
} finally { $kilit.Dispose() }
Write-Host 'Single instance lock passed.'

# Ana pencerenin kullandığı salt okunur başlangıç yeni veya eski makine verisine yazmaz.
& (Get-Module UptodayMotoru) {
    param([string]$programKoku)
    $yol = Join-Path ([IO.Path]::GetTempPath()) ('UptodayReadOnly-' + [guid]::NewGuid().ToString('N'))
    $eski = Join-Path $yol 'BakimMerkezi'
    $yeni = Join-Path $yol 'Uptoday'
    $ayarYolu = Join-Path $eski 'Ayarlar.json'
    $oncekiPD = $env:ProgramData
    $oncekiKok = $script:Kok
    $oncekiVeri = $script:Veri
    $oncekiDil = $script:UptodayLanguage
    $oncekiSaltOkunur = $script:SaltOkunur
    try {
        [void][IO.Directory]::CreateDirectory($yol)
        $env:ProgramData = $yol
        Initialize-Bakim -Kok $programKoku -SaltOkunur
        if ((Get-VeriKlasoru) -ne $yeni -or (Test-Path -LiteralPath $yeni)) {
            throw 'Read-only startup created a shared data directory.'
        }
        [void][IO.Directory]::CreateDirectory($eski)
        [IO.File]::WriteAllText($ayarYolu,'{"ArayuzDili":"en","RaporSaklamaGun":37}')
        Initialize-Bakim -Kok $programKoku -SaltOkunur
        if ((Get-VeriKlasoru) -ne $eski -or (Get-UptodayLanguage) -ne 'en' -or (Get-BakimAyarlari).RaporSaklamaGun -ne 37 -or (Test-Path -LiteralPath $yeni)) {
            throw 'Read-only startup did not preserve and read the existing settings.'
        }
        $tarama = Save-SaglikTaramasi ([pscustomobject]@{Puan=72;UygulamaGuncelleme=5}) -PassThru
        $donanim = Save-DonanimKaydi @()
        if ($tarama.Puan -ne 72 -or -not $donanim.Tarih -or @(Get-ChildItem -LiteralPath $eski -Force).Count -ne 1) {
            throw 'A read-only scan tried to persist machine data or lost its result.'
        }
    } finally {
        $env:ProgramData = $oncekiPD
        $script:Kok = $oncekiKok
        $script:Veri = $oncekiVeri
        $script:UptodayLanguage = $oncekiDil
        $script:SaltOkunur = $oncekiSaltOkunur
        if ([IO.File]::Exists($ayarYolu)) { [IO.File]::Delete($ayarYolu) }
        if ([IO.Directory]::Exists($eski)) { [IO.Directory]::Delete($eski, $false) }
        if ([IO.Directory]::Exists($yol)) { [IO.Directory]::Delete($yol, $false) }
    }
} (Join-Path $kok 'Program')
Write-Host 'Read-only startup preserved language/settings without writing to ProgramData.'

# Başlatıcıdan yalnızca günlük ve mesaj işlevlerini yükle; EXE veya yönetici istemi açılmaz.
& {
    foreach ($ad in 'Write-BaslangicGunlugu','Show-BaslangicHatasi') {
        $islev = $baslaticiAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $ad }, $true)
        . ([scriptblock]::Create($islev.Extent.Text))
    }
    $testKoku = Join-Path ([IO.Path]::GetTempPath()) ('UpTest-' + [guid]::NewGuid().ToString('N'))
    $raporlar = Join-Path $testKoku 'Raporlar'
    $gunluk = Join-Path $raporlar 'Hata.log'
    $script:BaslangicRaporKlasoru = $null
    function Add-Type { throw 'Test: iletişim kutusu yerine konsol bildirimi' }
    function Write-Host($Object, $ForegroundColor) { $script:TestBaslangicMesaji = $Object }
    try {
        Show-BaslangicHatasi 'Erken başlangıç hatası'
        if ($script:TestBaslangicMesaji -ne 'Erken başlangıç hatası' -or (Test-Path -LiteralPath $testKoku)) {
            throw 'Başlangıç hatası gösterilmedi veya doğrulamadan önce günlük yazıldı.'
        }
        [void][IO.Directory]::CreateDirectory($raporlar)
        $script:BaslangicRaporKlasoru = $raporlar
        Show-BaslangicHatasi 'Doğrulama sonrası başlangıç hatası'
        if ((Get-Content -LiteralPath $gunluk -Raw -Encoding UTF8) -notmatch 'Doğrulama sonrası başlangıç hatası') {
            throw 'Doğrulama sonrası günlük yazılmadı.'
        }
    } finally {
        $script:BaslangicRaporKlasoru = $null
        $script:TestBaslangicMesaji = $null
        if (Test-Path -LiteralPath $testKoku) { [IO.Directory]::Delete($testKoku, $true) }
    }
}
$baslatma = $baslaticiAst.Extent.Text
if ($baslatma -notmatch 'Initialize-Bakim -Kok \$Kok -SaltOkunur:\$script:SaltOkunur\s+if \(-not \$script:SaltOkunur\) \{\s+\$script:BaslangicRaporKlasoru = Get-RaporKlasoru\s+Write-BaslangicGunlugu \$kilitUyarisi') {
    throw 'Başlangıç günlüğü veri koruması tamamlandıktan sonra etkinleşmeli.'
}
Write-Host 'Startup error display and deferred logging passed.'

& (Get-Module UptodayMotoru) {
    $onceki = $script:Veri
    $testKoku = Join-Path ([IO.Path]::GetTempPath()) ('UpTest-' + [guid]::NewGuid().ToString('N'))
    $script:Veri = $testKoku
    $raporlar = Get-RaporKlasoru
    $bag = Join-Path $raporlar 'Rapor_bag.html'
    $klasorBag = Join-Path $testKoku 'Raporlar'
    $oncekiDil = $script:UptodayLanguage
    try {
        [void][IO.Directory]::CreateDirectory($raporlar)
        $script:UptodayLanguage = 'tr'
        $ornek = @{
            AdimSonuclari = @(@{ Ad='Windows Update'; Durum='Ertelendi'; Neden='Pil < 20' })
            YenidenBaslat=$true; Hata=0; Uyari=1; Sure='1 dk'; Bekleyen=@(); Atlananlar=@(); Ozet=@()
        }
        $html = [IO.File]::ReadAllText((Write-BakimRaporu $ornek))
        if ($html -notmatch 'Sırada ne var' -or $html -notmatch 'yeniden başlatın' -or
            $html -notmatch 'Ertelendi</td><td>Pil &lt; 20' -or $html -match 'ek işlem gerekmiyor') {
            throw 'Bakım raporunda sonraki eylem veya ertelenme nedeni hatalı.'
        }
        $ornek2 = @{
            AdimSonuclari = @(@{ Ad='Windows Update'; Durum='Tarama tamamlanamadı'; Neden='kod 4' })
            IstegeBagliSurucu=1; YenidenBaslat=$false; Hata=0; Uyari=1; Sure='1 dk'; Bekleyen=@(); Atlananlar=@(); Ozet=@()
        }
        $ilk = Write-BakimRaporu $ornek2; $ikinci = Write-BakimRaporu $ornek2
        $html = [IO.File]::ReadAllText($ikinci)
        if ($ilk -eq $ikinci -or -not [IO.File]::Exists($ilk) -or $html -notmatch 'taraması tamamlanamadı' -or $html -notmatch 'İsteğe bağlı 1 s' -or $html -match 'ek işlem gerekmiyor') {
            throw 'Rapor çakışması veya yarım tarama / isteğe bağlı sürücü önerisi hatalı.'
        }
        [IO.File]::Delete($ilk); [IO.File]::Delete($ikinci)
        $script:UptodayLanguage = 'en'
        $ornek.Sure = '1 dk 3 sn'
        $ingilizce = Write-BakimRaporu $ornek
        $html = [IO.File]::ReadAllText($ingilizce)
        if ($html -notmatch '<html lang="en">' -or $html -notmatch 'What to do next' -or
            $html -notmatch 'Save your work and restart the PC' -or $html -notmatch 'duration: 1m 3s' -or
            $html -notmatch 'Deferred</td><td>Pil &lt; 20' -or $html -match 'Sırada ne var') {
            throw 'English report lost its translated labels, recommendation, duration or encoded detail.'
        }
        [IO.File]::Delete($ingilizce)
        $iyi = Join-Path $raporlar 'Rapor_test.html'
        $dis = Join-Path $testKoku 'Rapor_dis.html'
        $metin = Join-Path $raporlar 'Rapor_not.txt'
        [IO.File]::WriteAllText($iyi, '<html></html>')
        [IO.File]::WriteAllText($dis, '<html></html>')
        [IO.File]::WriteAllText($metin, 'test')
        if ((Resolve-RaporYolu $iyi) -ne $iyi) { throw 'Geçerli rapor yolu reddedildi.' }
        foreach ($yol in $dis, $metin, (Join-Path $raporlar '..\Rapor_dis.html'), (Join-Path $raporlar 'Rapor_yok.html'), 'Rapor_test.html') {
            if (Resolve-RaporYolu $yol) { throw "Geçersiz rapor yolu kabul edildi: $yol" }
        }
        if ($env:GITHUB_ACTIONS -eq 'true') {
            New-Item -ItemType SymbolicLink -Path $bag -Target $dis -ErrorAction Stop | Out-Null
            try { if (Resolve-RaporYolu $bag) { throw 'Rapor dosyası bağlantısı kabul edildi.' } }
            finally { [IO.File]::Delete($bag) }

            $disKlasor = Join-Path $testKoku 'DisKlasor'
            Move-Item -LiteralPath $raporlar -Destination $disKlasor
            New-Item -ItemType Junction -Path $klasorBag -Target $disKlasor -ErrorAction Stop | Out-Null
            try { if (Resolve-RaporYolu $iyi) { throw 'Rapor klasörü bağlantısı kabul edildi.' } }
            finally { [IO.Directory]::Delete($klasorBag) }
        }
    } finally {
        $script:UptodayLanguage = $oncekiDil
        $script:Veri = $onceki
        if (Test-Path -LiteralPath $testKoku) { [IO.Directory]::Delete($testKoku, $true) }
    }
}
Write-Host 'Bilingual maintenance report and report path containment passed.'
# Pil raporu Raporlar listesinde görünmeli ve açılabilmeli
& (Get-Module UptodayMotoru) {
    $onceki = $script:Veri
    $testKoku = Join-Path ([IO.Path]::GetTempPath()) ('UpTest-' + [guid]::NewGuid().ToString('N'))
    $script:Veri = $testKoku
    try {
        $raporlar = Get-RaporKlasoru
        [void][IO.Directory]::CreateDirectory($raporlar)
        $pil = Join-Path $raporlar 'Pil_2026-01-01_10-00.html'
        foreach ($ad in 'Rapor_a.html', 'Pil_2026-01-01_10-00.html', 'Baska.html', 'Bakim_x.log') { [IO.File]::WriteAllText((Join-Path $raporlar $ad), 'x') }
        $liste = @(Get-RaporListesi | ForEach-Object Dosya | Sort-Object)
        if (($liste -join ',') -ne 'Pil_2026-01-01_10-00.html,Rapor_a.html') { throw "Rapor listesi hatali: $($liste -join ',')" }
        if ((Resolve-RaporYolu $pil) -ne $pil) { throw 'Pil raporu acilamiyor.' }
    } finally {
        $script:Veri = $onceki
        if (Test-Path -LiteralPath $testKoku) { [IO.Directory]::Delete($testKoku, $true) }
    }
}
Write-Host 'Battery report listing passed.'

# Olay günlüğü okunamazsa "ciddi sorun yok" denmemeli
& (Get-Module UptodayMotoru) {
    $mesajlar = New-Object 'System.Collections.Generic.List[object]'
    $oncekiCikis = $script:Cikis
    try {
        $script:Cikis = { param($o) $mesajlar.Add($o) }
        function Get-WinEvent { [CmdletBinding()]param($FilterHashtable)
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([UnauthorizedAccessException]::new('Erisim reddedildi'), 'LogAccessDenied', 'PermissionDenied', $null)) }
        Invoke-OlayGunluguKontrolu
        if ($mesajlar | Where-Object { $_.Tur -eq 'OK' }) { throw 'Okunamayan olay gunlugu basarili gosterildi.' }
        if (-not ($mesajlar | Where-Object { $_.Tur -eq 'UYARI' -and $_.Metin -match 'doğrulanamadı' })) { throw 'Olay gunlugu okuma hatasi bildirilmedi.' }
        $mesajlar.Clear()
        function Get-WinEvent { [CmdletBinding()]param($FilterHashtable)
            $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([Exception]::new('Yok'), 'NoMatchingEventsFound', 'ObjectNotFound', $null)) }
        Invoke-OlayGunluguKontrolu
        if (-not ($mesajlar | Where-Object { $_.Tur -eq 'OK' })) { throw 'Kayit olmayan olay gunlugu temiz gosterilmedi.' }
    } finally { $script:Cikis = $oncekiCikis; Remove-Item Function:\Get-WinEvent -ErrorAction SilentlyContinue }
}
Write-Host 'Event log failure reporting passed.'

# Haftalık görev: devre dışı durumu okunmalı, yükseltmede korunmalı; kapsam elle seçilen adımlara bağlı olmamalı
$zamanlamaGovde = (Get-Command Get-HaftalikBakim).Definition
if (([regex]::Matches($zamanlamaGovde, 'Etkin =')).Count -lt 4) { throw 'Haftalik gorev etkinlik durumu okunmuyor.' }
if ((Get-Command Set-HaftalikBakim).Definition -notmatch '-Disable:\$DevreDisi') { throw 'Haftalik gorev devre disi kaydedilemiyor.' }
$kurulumMetni = [IO.File]::ReadAllText((Join-Path $kok 'Program\Kurulum.ps1'))
if ($kurulumMetni -match 'Set-HaftalikBakim ' -or $kurulumMetni -notmatch 'Unregister-ScheduledTask -TaskName \$ad ' -or $kurulumMetni -notmatch 'eskiTaramaGorevi.State -eq ''Disabled''') { throw 'Legacy task migration or startup preference missing.' }
$anaBetik = [IO.File]::ReadAllText((Join-Path $kok 'Program\Uptoday.ps1'))
if ($anaBetik -match 'Invoke-BakimAdimlari' -or $anaBetik -notmatch 'SessizGuncelleme.ps1.*-YalnizTara') { throw 'Legacy invocation must only scan.' }
Write-Host 'Weekly task state and scope passed.'
# Sürücü adımı işlemci üreticisini okumalı; SFC çıktısı UTF-16 olarak çözülmeli ve kodlama geri alınmalı
if ((Get-Command Invoke-SurucuKontrolu).Definition -notmatch 'Win32_Processor -Property Name, Manufacturer') { throw 'Islemci ureticisi okunmuyor.' }
if ((Get-Command Invoke-SaglikKontrolu).Definition -notmatch "sfc\.exe`" @\('/scannow'\) -Utf16") { throw 'SFC ciktisi UTF-16 okunmuyor.' }
& (Get-Module UptodayMotoru) {
    $mesajlar = New-Object 'System.Collections.Generic.List[object]'
    $oncekiCikis = $script:Cikis
    try {
        $script:Cikis = { param($o) $mesajlar.Add($o) }
        $once = try { [Console]::OutputEncoding.WebName } catch { $null }
        [void](Invoke-Harici "$env:SystemRoot\System32\cmd.exe" @('/u', '/c', 'echo Doğrulama çalıştı') -Utf16)
        $sonra = try { [Console]::OutputEncoding.WebName } catch { $null }
        if ($once -ne $sonra) { throw "Konsol kodlamasi geri alinmadi: $once -> $sonra" }
        if ($once -and -not ($mesajlar | Where-Object { $_.Metin -eq 'Doğrulama çalıştı' })) { throw "UTF-16 cikti bozuk: $(($mesajlar | ForEach-Object Metin) -join ' | ')" }
    } finally { $script:Cikis = $oncekiCikis }
}
# Başka bir etkin antivirüs varken Defender kapalı sayılıp puan düşmemeli
if ((Get-Command Get-SistemOzeti).Definition -notmatch 'SecurityCenter2') { throw 'Diger antivirus denetlenmiyor.' }
if (-not (Get-Command Get-SonSilmeMesaji -ErrorAction SilentlyContinue)) { throw 'Klasor silme sonucu arayuze iletilmiyor.' }
Write-Host 'CPU vendor, SFC encoding, third-party antivirus and folder deletion feedback passed.'
# Haftalık temizlik de dosyaları yol adıyla değil, doğrulanmış tutamaçla silmeli (gerçek Temp klasörlerine dokunmadan denetlenir)
$temizlikGovde = (Get-Command Invoke-TemizlikTaramasi).Definition
if ($temizlikGovde -notmatch '\[Uptoday\.SafeTempFile\]::Remove\(\$f\.FullName' -or $temizlikGovde -match 'Remove-Item') { throw 'Haftalik temizlik guvenli silme kullanmiyor.' }
# Veri klasoru korumasi: yalnizca yonetici olarak (CI) gecici klasorlerde denenir; gercek ProgramData'ya dokunulmaz
$veriTestKok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayVeri-' + [guid]::NewGuid().ToString('N'))
if (& (Get-Module UptodayMotoru) { Test-Yonetici }) {
    try {
        [void][IO.Directory]::CreateDirectory($veriTestKok)
        & (Get-Module UptodayMotoru) {
            param($kokYol)
            $onceki = $script:Veri
            try {
                $herkes = New-Object System.Security.AccessControl.FileSystemAccessRule ([System.Security.Principal.SecurityIdentifier]'S-1-1-0'),'FullControl','Allow'
                # 1) Yoksa korumali olusturulur
                $script:Veri = Join-Path $kokYol 'Yeni'
                Protect-VeriKlasoru
                $acl = Get-Acl -LiteralPath $script:Veri
                if (-not $acl.AreAccessRulesProtected -or ($acl.Access | Where-Object { $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-545' -and "$($_.FileSystemRights)" -notlike 'ReadAndExecute*' })) { throw 'Yeni veri klasoru korumali olusturulmadi.' }
                # 2) Guvenilir klasordeki acik izinler sifirlanir, icerik korunur
                $dosya = Join-Path $script:Veri 'Ayarlar.json'
                [IO.File]::WriteAllText($dosya, '{}')
                $a = Get-Acl -LiteralPath $dosya; $a.SetAccessRuleProtection($true, $true); $a.AddAccessRule($herkes); Set-Acl -LiteralPath $dosya -AclObject $a
                Protect-VeriKlasoru
                $a = Get-Acl -LiteralPath $dosya
                if (-not [IO.File]::Exists($dosya) -or $a.AreAccessRulesProtected -or @($a.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier])).Count) { throw 'Veri dosyasinin acik izinleri sifirlanmadi.' }
                # 3) Baglanti iceren klasor kenara alinir; baglantinin hedefine dokunulmaz
                $hedef = Join-Path $kokYol 'Hedef'
                [void][IO.Directory]::CreateDirectory($hedef)
                $hedefDosya = Join-Path $hedef 'korunan.txt'
                [IO.File]::WriteAllText($hedefDosya, 'x')
                $a = Get-Acl -LiteralPath $hedefDosya; $a.SetAccessRuleProtection($true, $true); $a.AddAccessRule($herkes); Set-Acl -LiteralPath $hedefDosya -AclObject $a
                & "$env:SystemRoot\System32\cmd.exe" /c mklink /J "$(Join-Path $script:Veri 'Baglanti')" "$hedef" | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'Test baglantisi olusturulamadi.' }
                Protect-VeriKlasoru
                $kenar = @(Get-ChildItem -LiteralPath $kokYol -Directory -Filter 'Yeni.guvenilmez-*')
                if ($kenar.Count -ne 1 -or -not [IO.File]::Exists((Join-Path $kenar[0].FullName 'Ayarlar.json'))) { throw 'Baglanti iceren veri klasoru kenara alinmadi.' }
                if (Get-ChildItem -LiteralPath $script:Veri -Force) { throw 'Kenara alinan klasorun yerine bos klasor acilmadi.' }
                if (-not (Get-Acl -LiteralPath $hedefDosya).AreAccessRulesProtected) { throw 'Baglantinin hedefindeki izinler degistirildi.' }
                [IO.Directory]::Delete((Join-Path $kenar[0].FullName 'Baglanti'))
                # 4) Yonetici disinda birine ait klasor kenara alinir
                $script:Veri = Join-Path $kokYol 'Yabanci'
                [void][IO.Directory]::CreateDirectory($script:Veri)
                [IO.File]::WriteAllText((Join-Path $script:Veri 'TemelGuncellemeler.txt'), 'Zararli.Paket')
                & "$env:SystemRoot\System32\icacls.exe" $script:Veri /setowner '*S-1-5-32-545' /Q | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'Test sahibi degistirilemedi.' }
                Protect-VeriKlasoru
                if (@(Get-ChildItem -LiteralPath $kokYol -Directory -Filter 'Yabanci.guvenilmez-*').Count -ne 1 -or (Get-ChildItem -LiteralPath $script:Veri -Force)) { throw 'Yabanci sahipli veri klasoru kenara alinmadi.' }
            } finally { $script:Veri = $onceki }
        } $veriTestKok
        Write-Host 'Data folder protection passed.'
    } finally {
        & "$env:SystemRoot\System32\takeown.exe" /F $veriTestKok /R /A /D Y 2>&1 | Out-Null
        & "$env:SystemRoot\System32\icacls.exe" $veriTestKok /reset /T /C /Q 2>&1 | Out-Null
        Remove-Item -LiteralPath $veriTestKok -Recurse -Force -ErrorAction SilentlyContinue
    }
} else { Write-Host 'Data folder protection skipped (requires administrator; runs in CI).' }
$adlar = @($xaml.SelectNodes("//*[not(ancestor::*[local-name()='ControlTemplate'])]") | ForEach-Object { $_.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml') } | Where-Object { $_ })
if (@($adlar | Group-Object | Where-Object Count -gt 1).Count) { throw 'Tekrarlanan XAML kontrol adi.' }
$uiScripts = Get-ChildItem -LiteralPath (Join-Path $kok 'Program\Arayuz') -Filter '*.ps1' -File
$arayuz = (Get-Content -LiteralPath $uiScripts.FullName -Raw -Encoding UTF8) -join "`n"
foreach ($ref in [regex]::Matches($arayuz,'\$UI\.([A-Za-z0-9_]+)')) {
    if ($ref.Groups[1].Value -notin $adlar) { throw "Baglantisi olmayan arayuz kontrolu: $($ref.Groups[1].Value)" }
}
if ($env:GITHUB_ACTIONS -eq 'true' -and $PSVersionTable.PSEdition -eq 'Desktop') {
    & (Join-Path $PSScriptRoot 'ArayuzSenaryolari.ps1')
    & (Join-Path $PSScriptRoot 'TepsiSenaryolari.ps1')
    $donanimGercek = @(Get-DonanimAyrintilari)
    if ($donanimGercek.Count -ne 10) { throw 'Gercek Windows donanim taramasi tamamlanmadi.' }
    if (-not ($donanimGercek | Where-Object { $_.Kayitlar.Count -gt 0 })) { throw 'Windows donanim sorgularinin hicbiri sonuc vermedi.' }
    # Isolated CI registry fixture; never points to the host's actual startup keys.
    $testRoot = 'HKCU:\Software\Uptoday-Integration-' + [guid]::NewGuid().ToString('N')
    $testRun = Join-Path $testRoot 'Run'; $testApproval = Join-Path $testRoot 'Approval'
    $testData = Join-Path $env:RUNNER_TEMP ('BakimRegistry-' + [guid]::NewGuid().ToString('N'))
    New-Item -Path $testRoot -ErrorAction Stop | Out-Null
    New-Item -Path $testRun,$testApproval -ErrorAction Stop | Out-Null
    New-Item -ItemType Directory -Path $testData -ErrorAction Stop | Out-Null
    New-ItemProperty -LiteralPath $testRun -Name 'Valid.lnk' -PropertyType String -Value 'cmd.exe' -ErrorAction Stop | Out-Null
    New-ItemProperty -LiteralPath $testRun -Name 'Dead' -PropertyType String -Value "`"$env:SystemDrive\UptodayYok-$([guid]::NewGuid().ToString('N'))\yok.exe`" /min" -ErrorAction Stop | Out-Null
    $bytes=[byte[]]@(2,0,0,0,0,0,0,0,0,0,0,0)
    New-ItemProperty -LiteralPath $testApproval -Name 'Valid.lnk' -PropertyType Binary -Value $bytes -ErrorAction Stop | Out-Null
    New-ItemProperty -LiteralPath $testApproval -Name 'Orphan.lnk' -PropertyType Binary -Value $bytes -ErrorAction Stop | Out-Null
    $currentModule=Get-Module UptodayMotoru
    & $currentModule {
        param($run,$approval,$data)
        $oldSources=$script:BaslangicKaynaklari; $oldData=$script:Veri
        try {
            $script:BaslangicKaynaklari=@(@{Kaynak='CI';Tur='Kayit';Yol=$run;Onay=$approval})
            $script:Veri=$data
            $items=@(Get-BaslangicKalintilari | Sort-Object Ad)
            if ($items.Count -ne 2 -or $items[0].Ad -ne 'Dead' -or $items[0].Tur -ne 'Kayit' -or $items[1].Ad -ne 'Orphan.lnk' -or @($items | Where-Object Silinebilir).Count -ne 2) { throw 'Registry orphan discovery failed.' }
            $denied=$false
            try { Remove-BaslangicOnayKalintisi -Onay $approval -Ad 'Valid.lnk' | Out-Null } catch { $denied=$true }
            if (-not $denied) { throw 'Valid registry value was not protected.' }
            $r=Remove-BaslangicKalintilari
            if ($r.Kaldirilan -ne 2 -or @($r.Hatalar).Count) { throw "Bulk startup removal failed: $($r.Hatalar -join '; ')" }
            $remaining=(Get-Item -LiteralPath $approval -ErrorAction Stop).GetValueNames()
            if ($remaining -contains 'Orphan.lnk' -or $remaining -notcontains 'Valid.lnk') { throw 'Registry removal scope incorrect.' }
            $runLeft=(Get-Item -LiteralPath $run -ErrorAction Stop).GetValueNames()
            if ($runLeft -contains 'Dead' -or $runLeft -notcontains 'Valid.lnk') { throw 'Dead Run entry removal scope incorrect.' }
            if (Test-Path (Join-Path $data 'BaslangicYedekleri')) { throw 'Startup removal must not keep backups.' }
        } finally { $script:BaslangicKaynaklari=$oldSources; $script:Veri=$oldData }
    } $testRun $testApproval $testData
    Write-Host 'Isolated registry discovery and bulk removal passed.'
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
    $pencere = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    if (-not $pencere.FindName('BtnTumunuTara') -or $pencere.FindName('BtnGelismisKalinti')) { throw 'XAML kontrolu yuklenemedi.' }
    $pencere.Close()
    if ((Test-Yonetici) -and $env:RUNNER_TEMP) {
        $testVeri = Join-Path $env:RUNNER_TEMP ('BakimTest-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $testVeri -ErrorAction Stop | Out-Null
        New-Item -ItemType File -Path (Join-Path $testVeri 'test.txt') -ErrorAction Stop | Out-Null
        & $modul { param($yol) $script:Veri = $yol; Protect-VeriKlasoru } $testVeri
        $izin = Get-Acl -LiteralPath $testVeri
        if (-not $izin.AreAccessRulesProtected) { throw 'Veri klasoru erisim kurallari korunmuyor.' }
    }
}
foreach ($ad in 'MenuRapor','BtnTumunuTara','BtnKaynakTara','GuncellemeKaynakGrid','GuncellemePaketGrid','TemizlikGrid','AyarDil','BtnArkaPlanBaslangicAc','BtnSurucuKur','BtnUygulamaGuncelle') {
    if (-not ($xaml.SelectNodes('//*') | Where-Object { $_.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml') -eq $ad })) { throw "Arayuz eksik: $ad" }
}
$ozet = Get-KalintiKlasorOzeti -Yol (Join-Path $kok 'Program')
if ($ozet.Eksik -or $ozet.Bayt -le 0) { throw 'Klasor ozeti hatali.' }
$sinirli = Get-KalintiKlasorOzeti -Yol (Join-Path $kok 'Program') -AzamiOge 1
if (-not $sinirli.Eksik) { throw 'Tarama siniri uygulanmadi.' }
# Guncelleme yalnizca bu programin deposundan (eski veya yeni adiyla) kabul edilir
foreach ($r in @(@{A='https://github.com/caglarcimm-web/Uptoday/releases/download/v9.9/BakimMerkezi-9.9.zip';K=$true},
                 @{A='https://github.com/caglarcimm-web/Uptoday/releases/download/v9.9/BakimMerkezi-9.9.zip';K=$true},
                 @{A='https://github.com/baskasi/Uptoday/releases/download/v9.9/BakimMerkezi-9.9.zip';K=$false},
                 @{A='https://example.com/caglarcimm-web/Uptoday/releases/download/v9.9/x.zip';K=$false})) {
    $mesaj = try { Get-GuncellemePaketi -Yeni ([pscustomobject]@{ZipAdres=$r.A;ZipOzet='gecersiz';Surum='9.9'}); '' } catch { $_.Exception.Message }
    $reddedildi = $mesaj -like (Get-UptodayText '*beklenmeyen*' 'Unexpected update file address:*')
    if ($reddedildi -eq $r.K) { throw "Guncelleme adresi denetimi hatali: $($r.A)" }
}
# Eski ad (ProgramData\BakimMerkezi) ayar klasoru bir kez Uptoday'e tasinir; sahte ProgramData ile, sistem degismez
$gercekPD = $env:ProgramData
$sahtePD = Join-Path ([IO.Path]::GetTempPath()) ('UptodayGecis-' + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path (Join-Path $sahtePD 'BakimMerkezi') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sahtePD 'BakimMerkezi\Durum.json') -Value '{"SonRapor":"C:\\ProgramData\\BakimMerkezi\\Raporlar\\r.html"}' -Encoding UTF8
    $env:ProgramData = $sahtePD
    Initialize-Bakim -Kok (Join-Path $kok 'Program')
    $durum = Get-Content -LiteralPath (Join-Path $sahtePD 'Uptoday\Durum.json') -Raw -ErrorAction Stop
    if ((Test-Path -LiteralPath (Join-Path $sahtePD 'BakimMerkezi')) -or $durum -notlike '*ProgramData\\Uptoday\\Raporlar*') { throw 'Eski veri klasoru tasinmadi.' }
    # Simulate a successful directory move followed by a report-path correction failure.
    $ikinci = Join-Path $sahtePD 'Ikinci'
    New-Item -ItemType Directory -Path (Join-Path $ikinci 'BakimMerkezi\Durum.json') -Force | Out-Null
    $env:ProgramData = $ikinci
    Initialize-Bakim -Kok (Join-Path $kok 'Program') -KorumaAtla
    if ((Get-VeriKlasoru) -ne (Join-Path $ikinci 'Uptoday') -or (Test-Path -LiteralPath (Join-Path $ikinci 'BakimMerkezi'))) { throw 'Successful data migration was incorrectly reverted.' }
} finally {
    $env:ProgramData = $gercekPD
    Remove-Item -LiteralPath $sahtePD -Recurse -Force -ErrorAction SilentlyContinue
}
# Test the real file transaction in an isolated directory; never run the installer entry point.
$kurulumAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $kok 'Program\Kurulum.ps1'),[ref]$null,[ref]$null)
$kurulumFn = $kurulumAst.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Install-UptodayDosyalari'},$true)
if (-not $kurulumFn) { throw 'Installer transaction missing.' }
. ([scriptblock]::Create($kurulumFn.Extent.Text))
$geriAlFn = $kurulumAst.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Undo-UptodayDosyalari'},$true)
if (-not $geriAlFn) { throw 'Installer post-install rollback missing.' }
. ([scriptblock]::Create($geriAlFn.Extent.Text))
$kurulumTest = Join-Path ([IO.Path]::GetTempPath()) ('UptodayKurulum-' + [guid]::NewGuid().ToString('N'))
try {
    $src=Join-Path $kurulumTest 'Source'; $dst=Join-Path $kurulumTest 'Target'
    foreach ($r in $src,$dst) {
        [void][IO.Directory]::CreateDirectory((Join-Path $r 'Program'))
        foreach ($f in 'Uptoday.exe','OKUBENI.txt','Program\marker.txt') { [IO.File]::WriteAllText((Join-Path $r $f),$(if ($r -eq $src) {'new'} else {'old'})) }
    }
    $r=Install-UptodayDosyalari $src $dst
    if ([IO.File]::ReadAllText((Join-Path $dst 'Program\marker.txt')) -ne 'new' -or [IO.File]::ReadAllText((Join-Path $r.Yedek 'Program\marker.txt')) -ne 'old') { throw 'Install transaction did not preserve previous version.' }
    foreach ($f in 'Uptoday.exe','OKUBENI.txt','Program\marker.txt') { [IO.File]::WriteAllText((Join-Path $src $f),'next') }
    & {
        function Move-Item {
            [CmdletBinding()]param($LiteralPath,$Destination)
            if ($LiteralPath -match 'Hazirlik-[0-9a-f]{32}\\Uptoday\.exe$') { throw 'Simulated interrupted swap.' }
            Microsoft.PowerShell.Management\Move-Item @PSBoundParameters
        }
        $failed=$false
        try { Install-UptodayDosyalari $src $dst | Out-Null } catch { $failed=$true }
        if (-not $failed) { throw 'Installer failure was not reported.' }
    }
    foreach ($f in 'Uptoday.exe','OKUBENI.txt','Program\marker.txt') {
        if ([IO.File]::ReadAllText((Join-Path $dst $f)) -ne 'new') { throw 'Old installation was not restored after failure.' }
    }
    # Dosyalar yerleştikten sonraki bir adım başarısız olursa önceki sürüm geri gelmeli
    $r=Install-UptodayDosyalari $src $dst
    if (-not (Undo-UptodayDosyalari $r $dst)) { throw 'Post-install rollback reported failure.' }
    foreach ($f in 'Uptoday.exe','OKUBENI.txt','Program\marker.txt') {
        if ([IO.File]::ReadAllText((Join-Path $dst $f)) -ne 'new') { throw 'Post-install rollback did not restore previous version.' }
    }
    if ((Test-Path -LiteralPath $r.Hazirlik) -or (Test-Path -LiteralPath $r.Yedek)) { throw 'Post-install rollback left staging folders.' }
} finally {
    Remove-Item -LiteralPath $kurulumTest -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host 'Installer staging and rollback passed.'
# Arayüz klasöründeki her betik yüklenmeli ve yüklenen her betik pakette bulunmalı (kurulum bu listeyi kullanır)
$parcaFn = $kurulumAst.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-YuklenenParcalar'},$true)
if (-not $parcaFn) { throw 'Installer file discovery missing.' }
. ([scriptblock]::Create($parcaFn.Extent.Text))
foreach ($k in @(@('Program\Arayuz','Arayuz.ps1',6), @('Program\Motor','UptodayMotoru.psm1',14))) {
    $klasor = Join-Path $kok $k[0]
    $yuklenen = Get-YuklenenParcalar $klasor
    $mevcut = @(Get-ChildItem -LiteralPath $klasor -Filter '*.ps1' -File | Where-Object Name -ne $k[1] | ForEach-Object Name | Sort-Object)
    if ($yuklenen.Count -lt $k[2] -or (Compare-Object $yuklenen $mevcut)) { throw "File list mismatch in $($k[0]). Loaded: $($yuklenen -join ', ') Present: $($mevcut -join ', ')" }
}
Write-Host 'UI and engine part files discovered.'
$updateTest=Join-Path ([IO.Path]::GetTempPath()) ('UptodayUpdate-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($updateTest)
try {
    & (Get-Module UptodayMotoru) {
        param($dir)
        $onceki=$script:Veri
        try {
            $script:Veri=$dir
            [IO.File]::WriteAllText((Join-Path $dir 'GuncellemeDenetimi.json'),'{"Tarih":"invalid"}')
            $script:MockAssets=@([pscustomobject]@{name='Uptoday-99.0.zip';digest=('sha256:' + ('a'*64));browser_download_url='https://github.com/caglarcimm-web/Uptoday/releases/download/v99.0/Uptoday-99.0.zip'})
            function Invoke-RestMethod { [CmdletBinding()]param($Uri,$UserAgent,$TimeoutSec) if ($Uri -ne 'https://api.github.com/repos/caglarcimm-web/Uptoday/releases/latest') { throw "Beklenmeyen sürüm adresi: $Uri" }; [pscustomobject]@{tag_name='v99.0';assets=$script:MockAssets;html_url='https://github.com/caglarcimm-web/Uptoday/releases/tag/v99.0';body='Test release'} }
            $y=Get-YeniSurum
            if (-not $y -or $y.ZipOzet -ne ('a'*64)) { throw 'Invalid update cache did not recover.' }
            $script:MockAssets=@([pscustomobject]@{name='Uptoday-98.0.zip';digest=('sha256:' + ('a'*64))})
            $failed=$false
            try { Get-YeniSurum -Zorla | Out-Null } catch { $failed=$true }
            if (-not $failed) { throw 'Mismatched release asset accepted.' }
            $script:MockAssets=@([pscustomobject]@{name='Uptoday-99.0.zip';digest=''})
            $failed=$false
            try { Get-YeniSurum -Zorla | Out-Null } catch { $failed=$true }
            if (-not $failed) { throw 'Missing release digest accepted.' }
        } finally { $script:Veri=$onceki }
    } $updateTest
} finally { [IO.File]::Delete((Join-Path $updateTest 'GuncellemeDenetimi.json')); [IO.Directory]::Delete($updateTest) }
Write-Host 'Update metadata and cache recovery passed.'
. (Join-Path $PSScriptRoot 'SessizGuncellemeSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'WindowsYamaSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'StoreGuncellemeSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'ProgramGuncellemeSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'GuncellemeGecmisiSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'WinGetYenidenBaslatmaSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'WinGetKayitSaklamaSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'WinGetOrtakKimlikSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'YenidenBaslatmaBildirimSenaryolari.ps1')
& (Join-Path $PSScriptRoot 'KaldirmaVeriSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'ArkaPlanGorevSenaryolari.ps1')
. (Join-Path $PSScriptRoot 'SessizSurucuSenaryolari.ps1')
& (Join-Path $PSScriptRoot 'DilSenaryolari.ps1')
& (Join-Path $PSScriptRoot 'YoneticiOnayiSenaryolari.ps1')
& (Join-Path $PSScriptRoot 'TopluGuncellemeSenaryolari.ps1')
Write-Host 'Dogrulamalar basarili. Sistem bakimi veya dosya temizligi yapilmadi.'
$global:LASTEXITCODE = 0

