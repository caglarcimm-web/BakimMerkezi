# --- Sürücü kaynakları: bilgisayar/anakart üreticisi, donanım firması, isteğe bağlı Windows Update sürücüleri ---

# Üreticinin doldurmadığı yer tutucu adlar (toplama masaüstlerinde sık görülür; gerçek marka anakarttadır)
$script:YerTutucuUretici = '^\s*$|system manufacturer|system product|to be filled|\bo\.e\.m\.|^oem$|default string|not applicable|^none$|^n/?a$|^unknown$|^empty$'

# Bilgisayar ve anakart üreticileri: model uyumlu sürücüler için önerilen araç ve destek adresi. Sıra önemli: ilk eşleşen kullanılır.
$script:UreticiAraclari = @(
    @{ Desen='\bdell\b|alienware';        Ad='Dell';      Arac='Dell Command | Update veya SupportAssist';   Adres='https://www.dell.com/support/home' }
    @{ Desen='lenovo';                    Ad='Lenovo';    Arac='Lenovo Vantage veya Lenovo System Update';    Adres='https://pcsupport.lenovo.com' }
    @{ Desen='hewlett|\bhp\b';            Ad='HP';        Arac='HP Support Assistant';                       Adres='https://support.hp.com/drivers' }
    @{ Desen='asus';                      Ad='ASUS';      Arac='MyASUS (dizüstü) veya ASUS İndirme Merkezi';  Adres='https://www.asus.com/support/download-center/' }
    @{ Desen='\bacer\b';                  Ad='Acer';      Arac='Acer Care Center';                           Adres='https://www.acer.com/support' }
    @{ Desen='micro-star|\bmsi\b';        Ad='MSI';       Arac='MSI Center';                                 Adres='https://www.msi.com/support' }
    @{ Desen='gigabyte|aorus';            Ad='GIGABYTE';  Arac='GIGABYTE Control Center';                    Adres='https://www.gigabyte.com/Support' }
    @{ Desen='asrock';                    Ad='ASRock';    Arac='ASRock destek sayfası';                      Adres='https://www.asrock.com/support/index.asp' }
    @{ Desen='biostar';                   Ad='BIOSTAR';   Arac='BIOSTAR destek sayfası';                     Adres='https://www.biostar.com.tw' }
    @{ Desen='supermicro|super micro';    Ad='Supermicro'; Arac='Supermicro destek sayfası';                 Adres='https://www.supermicro.com/support' }
    @{ Desen='samsung';                   Ad='Samsung';   Arac='Samsung Update';                             Adres='https://www.samsung.com/support/' }
    @{ Desen='microsoft';                 Ad='Microsoft Surface'; Arac='Windows Update (Surface sürücüleri Windows Update ile gelir)'; Adres='https://support.microsoft.com/surface' }
    @{ Desen='huawei';                    Ad='Huawei';    Arac='Huawei PC Manager';                          Adres='https://consumer.huawei.com/support/' }
    @{ Desen='honor';                     Ad='HONOR';     Arac='HONOR PC Manager';                           Adres='https://www.honor.com/global/support/' }
    @{ Desen='xiaomi|redmi';              Ad='Xiaomi';    Arac='Xiaomi destek sayfası';                      Adres='https://www.mi.com/global/support' }
    @{ Desen='toshiba|dynabook';          Ad='Dynabook (Toshiba)'; Arac='Dynabook destek sayfası';           Adres='https://support.dynabook.com' }
    @{ Desen='fujitsu';                   Ad='Fujitsu';   Arac='Fujitsu destek sayfası';                     Adres='https://www.fujitsu.com/global/support/' }
    @{ Desen='medion';                    Ad='MEDION';    Arac='MEDION destek sayfası';                      Adres='https://www.medion.com' }
    @{ Desen='razer';                     Ad='Razer';     Arac='Razer Synapse veya Razer destek sayfası';    Adres='https://mysupport.razer.com' }
    @{ Desen='\blg\b|lg electronics';     Ad='LG';        Arac='LG Update';                                  Adres='https://www.lg.com/support' }
    @{ Desen='casper';                    Ad='Casper';    Arac='Casper destek sayfası';                      Adres='https://www.casper.com.tr' }
    @{ Desen='monster';                   Ad='Monster';   Arac='Monster destek sayfası';                     Adres='https://www.monsternotebook.com.tr' }
    @{ Desen='framework';                 Ad='Framework'; Arac='Framework destek sayfası';                   Adres='https://knowledgebase.frame.work' }
    @{ Desen='^intel';                    Ad='Intel';     Arac='Intel Driver & Support Assistant';           Adres='https://www.intel.com/content/www/us/en/support/intel-driver-support-assistant.html' }
)

# Donanım kimliğindeki firma numaraları (PCI/HD Audio: VEN_xxxx, USB/HID: VID_xxxx). Yaygın firmalar; bilinmeyen numara boş döner.
$script:PciFirmalari = @{
    '8086'='Intel'; '8087'='Intel'; '1022'='AMD'; '1002'='AMD'; '10DE'='NVIDIA'; '10EC'='Realtek'; '14E4'='Broadcom'; '10B5'='Broadcom'
    '168C'='Qualcomm Atheros'; '1969'='Qualcomm Atheros (Killer)'; '17CB'='Qualcomm'; '5143'='Qualcomm'; '14C3'='MediaTek'; '1B21'='ASMedia'
    '1D6A'='Marvell (Aquantia)'; '11AB'='Marvell'; '1B4B'='Marvell'; '144D'='Samsung'; '15B7'='Western Digital (SanDisk)'; '1C5C'='SK hynix'
    '1987'='Phison'; '126F'='Silicon Motion'; '1179'='Kioxia (Toshiba)'; '1E0F'='Kioxia'; '1CC1'='ADATA'; '2646'='Kingston'; '1217'='O2Micro'
    '1180'='Ricoh'; '104C'='Texas Instruments'; '1106'='VIA'; '1912'='Renesas'; '1B73'='Fresco Logic'; '14F1'='Conexant (Synaptics)'
    '111D'='IDT'; '13F6'='C-Media'; '1102'='Creative'; '1D17'='Zhaoxin'; '1AF4'='Red Hat VirtIO (sanal makine)'; '15AD'='VMware'
    '80EE'='VirtualBox'; '1414'='Microsoft'; '1AE0'='Google'; '1D0F'='Amazon'
}
$script:UsbFirmalari = @{
    '8087'='Intel'; '0BDA'='Realtek'; '0A5C'='Broadcom'; '0CF3'='Qualcomm Atheros'; '0E8D'='MediaTek'; '13D3'='AzureWave'; '0489'='Foxconn'
    '046D'='Logitech'; '045E'='Microsoft'; '1532'='Razer'; '1038'='SteelSeries'; '1B1C'='Corsair'; '0B05'='ASUS'; '1462'='MSI'; '048D'='ITE'
    '27C6'='Goodix'; '138A'='Synaptics (Validity)'; '06CB'='Synaptics'; '04F3'='Elan'; '1C7A'='EgisTec'; '0951'='Kingston'; '2109'='VIA Labs'
    '05AC'='Apple'; '04E8'='Samsung'; '1A86'='QinHeng (CH340)'; '10C4'='Silicon Labs'; '0403'='FTDI'; '067B'='Prolific'; '0B95'='ASIX'
    '17EF'='Lenovo'; '413C'='Dell'; '03F0'='HP'; '0502'='Acer'; '04CA'='Lite-On'; '0C45'='Microdia (Sonix)'; '5986'='Acer (Bison)'; '174F'='Syntek'
    '04B4'='Cypress (Infineon)'; '0451'='Texas Instruments'; '1022'='AMD'; '1002'='AMD'; '10DE'='NVIDIA'; '0763'='M-Audio'; '1235'='Focusrite'
}
# ACPI aygıt kimliklerinin firma ön ekleri (ör. ACPI\INT33A1, ACPI\VEN_INTC&DEV_1043)
$script:AcpiFirmalari = [ordered]@{
    'INTC'='Intel'; 'INT'='Intel'; 'AMDI'='AMD'; 'AMD'='AMD'; 'NVDA'='NVIDIA'; 'QCOM'='Qualcomm'; 'MTK'='MediaTek'; 'ELAN'='Elan'; 'SYNA'='Synaptics'
    'GDIX'='Goodix'; 'GXTP'='Goodix'; 'MSFT'='Microsoft'; 'MSHW'='Microsoft'; 'DELL'='Dell'; 'LEN'='Lenovo'; 'HPQ'='HP'; 'ASUS'='ASUS'; 'ATK'='ASUS'
    'ACER'='Acer'; 'SAM'='Samsung'; 'ALPS'='Alps'; 'WCOM'='Wacom'; 'ITE'='ITE'; 'NTN'='Nuvoton'; 'FTSC'='FocalTech'; 'BCM'='Broadcom'
}

function Get-DonanimFirmasi([string]$Kimlik) {
    if (-not $Kimlik) { return $null }
    # Büyük harfe çevrilip harfe duyarlı (-cmatch) eşlenir: tr-TR'de -match "I" harfini [A-Z] aralığında kaçırır
    $k = $Kimlik.ToUpperInvariant()
    if ($k -cmatch '(?:^|[\\&])(VEN|VID)_([0-9A-F]{4})(?:&|\\|$)') {
        $tablo = if ($Matches[1] -ceq 'VID') { $script:UsbFirmalari } else { $script:PciFirmalari }
        return $tablo[$Matches[2]]
    }
    $acpi = if ($k -cmatch '^ACPI\\VEN_([A-Z0-9]{3,4})&') { $Matches[1] } elseif ($k -cmatch '^ACPI\\([A-Z0-9]{4})') { $Matches[1] }
    if (-not $acpi) { return $null }
    if ($script:PciFirmalari[$acpi]) { return $script:PciFirmalari[$acpi] }   # ör. ACPI\10EC5280 = Realtek kart okuyucu
    foreach ($onEk in $script:AcpiFirmalari.Keys) { if ($acpi.StartsWith($onEk, [StringComparison]::Ordinal)) { return $script:AcpiFirmalari[$onEk] } }
    $null
}

# Sürücü için bakılacak üretici: önce bilgisayar markası; yer tutucuysa (toplama masaüstü) anakart markası.
function Get-SurucuUreticisi {
    param($Sistem, $Anakart)
    if (-not $Sistem) { $Sistem = try { Get-CimInstance Win32_ComputerSystem -Property Manufacturer, Model -ErrorAction Stop } catch { $null } }
    $uretici = "$($Sistem.Manufacturer)".Trim(); $model = "$($Sistem.Model)".Trim()
    if (Test-Desenle "$uretici $model" 'virtual machine|vmware|virtualbox|innotek|qemu|\bkvm\b|\bxen\b|parallels|bochs') {
        return [pscustomobject]@{ Ad='Sanal makine'; Model=$model; Kaynak='Sistem'; Sanal=$true; Arac=$null; Adres=$null }
    }
    $kaynak = 'Sistem'
    if (Test-Desenle $uretici $script:YerTutucuUretici) {
        if (-not $Anakart) { $Anakart = try { Get-CimInstance Win32_BaseBoard -Property Manufacturer, Product -ErrorAction Stop | Select-Object -First 1 } catch { $null } }
        $uretici = "$($Anakart.Manufacturer)".Trim(); $model = "$($Anakart.Product)".Trim(); $kaynak = 'Anakart'
        if (Test-Desenle $uretici $script:YerTutucuUretici) { return $null }
    }
    if (Test-Desenle $model $script:YerTutucuUretici) { $model = '' }
    $e = $script:UreticiAraclari | Where-Object { Test-Desenle $uretici $_.Desen } | Select-Object -First 1
    [pscustomobject]@{
        Ad = if ($e) { $e.Ad } else { $uretici }; Model = $model; Kaynak = $kaynak; Sanal = $false
        Arac = if ($e) { $e.Arac } else { $null }; Adres = if ($e) { $e.Adres } else { $null }
    }
}

# Bir donanım firmasının sürücüsü nereden alınmalı: yonga üreticisinin kendi aracı varsa o, yoksa bilgisayar/anakart üreticisi.
function Get-SurucuKaynagi([string]$Firma, $Uretici) {
    if (Test-Desenle $Firma '^Intel') { return 'Intel Driver & Support Assistant' }
    if (Test-Desenle $Firma '^AMD') { return 'AMD Software (amd.com/support)' }
    if (Test-Desenle $Firma '^NVIDIA') { return 'NVIDIA App' }
    $oem = if ($Uretici -and $Uretici.Arac) { "$($Uretici.Arac) ($($Uretici.Adres))" }
           elseif ($Uretici -and -not $Uretici.Sanal) { "$($Uretici.Ad) destek sayfası" }
           else { 'bilgisayarın ya da anakartın üreticisinin destek sayfası' }
    "$oem veya Windows Update > İsteğe bağlı güncellemeler"
}

# Aygıt Yöneticisi sorun kodunun kullanıcıya anlaşılır karşılığı
function Get-AygitSorunu([int]$Kod) {
    switch ($Kod) {
        28 { 'sürücüsü kurulu değil' }
        43 { 'Windows aygıtı durdurdu (kod 43); USB aygıtıysa çıkarıp başka bir girişe takmayı deneyin' }
        10 { 'aygıt başlatılamadı (kod 10)' }
        1  { 'sürücüsü doğru yapılandırılmamış (kod 1)' }
        3  { 'sürücüsü bozuk olabilir (kod 3)' }
        18 { 'sürücüsü yeniden kurulmalı (kod 18)' }
        19 { 'Windows kayıt bilgileri bozuk (kod 19)' }
        24 { 'aygıt eksik ya da tam kurulmamış (kod 24)' }
        31 { 'sürücüsü yüklenemedi (kod 31)' }
        39 { 'sürücüsü bozuk ya da eksik (kod 39)' }
        52 { 'sürücünün dijital imzası doğrulanamadı (kod 52)' }
        default { "sorun kodu $Kod" }
    }
}

# Windows'un sürücüsüz ekran kartına taktığı temel sürücü; dilden bağımsız olarak INF adından tanınır.
function Test-TemelEkranSurucusu($Gpu) {
    "$($Gpu.InfFilename)" -ieq 'display.inf' -or (Test-Desenle "$($Gpu.Name)" 'Microsoft Basic Display|Microsoft Temel')
}

# --- İsteğe bağlı sürücüler: Windows Update'te bulunan ama otomatik kurulmayan üretici sürücüleri ---
function New-WuOturumu {
    $o = New-Object -ComObject Microsoft.Update.Session
    $o.ClientApplicationID = 'Uptoday'
    $o
}

function ConvertTo-SurucuGuncellemesi($Guncelleme) {
    $tarih = try { ([datetime]$Guncelleme.DriverVerDate).ToString('dd.MM.yyyy') } catch { '' }
    [pscustomobject]@{
        Id = "$($Guncelleme.Identity.UpdateID)"; Ad = "$($Guncelleme.Title)"; Uretici = "$($Guncelleme.DriverManufacturer)"
        Sinif = "$($Guncelleme.DriverClass)"; Tarih = $tarih; MB = [math]::Round([double]$Guncelleme.MaxDownloadSize / 1MB, 1)
    }
}

function Get-IstegeBagliSuruculer {
    $sonuc = (New-WuOturumu).CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Driver'")
    if ($sonuc.ResultCode -ne 2) { throw "Windows Update taraması tamamlanamadı (kod $($sonuc.ResultCode))." }
    @(foreach ($g in $sonuc.Updates) { if ($g.BrowseOnly) { ConvertTo-SurucuGuncellemesi $g } })
}

function Install-IstegeBagliSuruculer {
    param([Parameter(Mandatory)][string[]]$Idler)
    $sonuc = [pscustomobject]@{ Kurulan = 0; Toplam = $Idler.Count; YenidenBaslat = $false; Ertelendi = $false }
    $engel = Get-BakimAdimiEngeli 'WindowsUpdate' (Get-BakimDurumu)
    if ($engel) { Uyari "Sürücü kurulumu ertelendi: $engel"; $sonuc.Ertelendi = $true; return $sonuc }
    # Sürücü değişikliği geri alınabilsin
    Invoke-GeriYuklemeNoktasi
    Yaz 'ADIM' 'İsteğe bağlı sürücüler'
    $oturum = New-WuOturumu
    $arama = $oturum.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver'")
    if ($arama.ResultCode -ne 2) { throw "Windows Update taraması tamamlanamadı (kod $($arama.ResultCode))." }
    $liste = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($g in $arama.Updates) {
        if ("$($g.Identity.UpdateID)" -notin $Idler) { continue }
        if (-not $g.EulaAccepted) { try { $g.AcceptEula() } catch {} }
        [void]$liste.Add($g)
    }
    if ($liste.Count -lt $Idler.Count) { Uyari "$($Idler.Count - $liste.Count) sürücü artık listede yok (kurulmuş ya da Windows Update'ten kaldırılmış olabilir)." }
    if ($liste.Count -eq 0) { return $sonuc }

    Bilgi "$($liste.Count) sürücü indiriliyor..."
    $indirici = $oturum.CreateUpdateDownloader(); $indirici.Updates = $liste; [void]$indirici.Download()
    $kurulacak = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($g in $liste) { if ($g.IsDownloaded) { [void]$kurulacak.Add($g) } else { Uyari "İndirilemedi: $($g.Title)" } }
    if ($kurulacak.Count -eq 0) { Hata 'Sürücüler indirilemedi. İnternet bağlantısını kontrol edin.'; return $sonuc }

    Bilgi "$($kurulacak.Count) sürücü kuruluyor..."
    $kurucu = $oturum.CreateUpdateInstaller(); $kurucu.Updates = $kurulacak
    $kur = $kurucu.Install()
    for ($i = 0; $i -lt $kurulacak.Count; $i++) {
        $kod = $kur.GetUpdateResult($i).ResultCode   # 2 = başarılı, 3 = uyarılarla başarılı
        if ($kod -in 2, 3) { $sonuc.Kurulan++; Tamam "Kuruldu: $($kurulacak.Item($i).Title)" }
        else { Uyari "Kurulamadı: $($kurulacak.Item($i).Title) (kod $kod)" }
    }
    if ($kur.RebootRequired) { $sonuc.YenidenBaslat = $true; $script:YenidenBaslatGerekli = $true; Uyari 'Sürücülerin etkinleşmesi için yeniden başlatma gerekiyor.' }
    $sonuc
}
