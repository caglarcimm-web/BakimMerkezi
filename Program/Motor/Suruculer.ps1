# --- Sürücü kaynakları: bilgisayar/anakart üreticisi, donanım firması, isteğe bağlı Windows Update sürücüleri ---

# Üreticinin doldurmadığı yer tutucu adlar (toplama masaüstlerinde sık görülür; gerçek marka anakarttadır)
$script:YerTutucuUretici = '^\s*$|system manufacturer|system product|to be filled|\bo\.e\.m\.|^oem$|default string|not applicable|^none$|^n/?a$|^unknown$|^empty$'

# Bilgisayar ve anakart üreticileri: model uyumlu sürücüler için önerilen araç ve destek adresi. Sıra önemli: ilk eşleşen kullanılır.
$script:UreticiAraclari = @(
    @{ Desen='\bdell\b|alienware';        Ad='Dell';      Arac='Dell Command | Update veya SupportAssist';   Adres='https://www.dell.com/support/home' }
    # IBM'in ThinkPad/ThinkCentre işi Lenovo'ya, Compaq HP'ye, Gateway/eMachines/Packard Bell Acer'a geçti; eski sürücüleri yeni sahibinde
    @{ Desen='lenovo|\bibm\b';            Ad='Lenovo';    Arac='Lenovo Vantage veya Lenovo System Update';    Adres='https://pcsupport.lenovo.com' }
    @{ Desen='hewlett|\bhp\b|compaq';     Ad='HP';        Arac='HP Support Assistant';                       Adres='https://support.hp.com/drivers' }
    @{ Desen='asus';                      Ad='ASUS';      Arac='MyASUS (dizüstü) veya ASUS İndirme Merkezi';  Adres='https://www.asus.com/support/download-center/' }
    @{ Desen='\bacer\b|gateway|emachines|packard ?bell'; Ad='Acer'; Arac='Acer Care Center (Gateway, eMachines ve Packard Bell dahil)'; Adres='https://www.acer.com/support' }
    @{ Desen='\bsony\b|\bvaio\b';         Ad='VAIO (Sony)'; Arac='Sony destek sayfası (eski VAIO modelleri)'; Adres='https://www.sony.com/electronics/support' }
    @{ Desen='\bnec\b';                   Ad='NEC';       Arac='NEC destek sayfası';                         Adres=$null }
    @{ Desen='panasonic';                 Ad='Panasonic'; Arac='Panasonic destek sayfası (Toughbook/Let''s note)'; Adres=$null }
    @{ Desen='getac';                     Ad='Getac';     Arac='Getac destek sayfası';                       Adres=$null }
    @{ Desen='clevo';                     Ad='Clevo';     Arac='Bilgisayarı satan markanın destek sayfası (Clevo kasası birçok markaya üretir)'; Adres=$null }
    @{ Desen='\bexper\b';                 Ad='Exper';     Arac='Exper destek sayfası';                       Adres=$null }
    @{ Desen='vestel';                    Ad='Vestel';    Arac='Vestel destek sayfası';                      Adres='https://www.vestel.com.tr' }
    @{ Desen='grundig';                   Ad='Grundig';   Arac='Grundig destek sayfası';                     Adres=$null }
    @{ Desen='elitegroup|\becs\b';        Ad='ECS';       Arac='ECS destek sayfası';                         Adres='https://www.ecs.com.tw' }
    @{ Desen='foxconn';                   Ad='Foxconn';   Arac='Foxconn destek sayfası';                     Adres=$null }
    @{ Desen='zotac';                     Ad='ZOTAC';     Arac='ZOTAC destek sayfası';                       Adres='https://www.zotac.com/support' }
    @{ Desen='shuttle';                   Ad='Shuttle';   Arac='Shuttle destek sayfası';                     Adres='https://global.shuttle.com' }
    @{ Desen='\bevga\b';                  Ad='EVGA';      Arac='EVGA destek sayfası';                        Adres='https://www.evga.com/support' }
    @{ Desen='\babit\b|\bdfi\b|jetway|pegatron|wistron|compal|inventec|quanta'; Ad=$null; Arac='Bilgisayarı satan markanın destek sayfası (anakart/kasa üreticisi)'; Adres=$null }
    @{ Desen='chuwi|teclast|jumper|beelink|minisforum|\bgpd\b|trigkey|\bacemagic'; Ad=$null; Arac='Üreticinin destek sayfası; bulunamazsa Windows Update > İsteğe bağlı güncellemeler'; Adres=$null }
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
    @{ Desen='toshiba|dynabook';          Ad='Dynabook (Toshiba)'; Arac='Dynabook destek sayfası (eski Toshiba modelleri dahil)'; Adres='https://support.dynabook.com' }
    @{ Desen='fujitsu';                 Ad='Fujitsu';   Arac='Fujitsu destek sayfası';                     Adres='https://www.fujitsu.com/global/support/' }
    @{ Desen='medion';                    Ad='MEDION';    Arac='MEDION destek sayfası';                      Adres='https://www.medion.com' }
    @{ Desen='razer';                     Ad='Razer';     Arac='Razer Synapse veya Razer destek sayfası';    Adres='https://mysupport.razer.com' }
    @{ Desen='\blg\b|lg electronics';     Ad='LG';        Arac='LG Update';                                  Adres='https://www.lg.com/support' }
    @{ Desen='casper';                    Ad='Casper';    Arac='Casper destek sayfası';                      Adres='https://www.casper.com.tr' }
    @{ Desen='monster';                   Ad='Monster';   Arac='Monster destek sayfası';                     Adres='https://www.monsternotebook.com.tr' }
    @{ Desen='framework';                 Ad='Framework'; Arac='Framework destek sayfası';                   Adres='https://knowledgebase.frame.work' }
    @{ Desen='^intel';                    Ad='Intel';     Arac='Intel Driver & Support Assistant';           Adres='https://www.intel.com/content/www/us/en/support/intel-driver-support-assistant.html' }
)

# Donanım kimliğindeki firma numaraları. Satır başına "numara firma"; yeni firma eklemek için satır eklemek yeter.
# PCI ve HD Audio (VEN_xxxx) aynı numara listesini kullanır; USB ve HID (VID_xxxx) ayrı listedir. Eski donanımlar bilerek dahil.
function ConvertFrom-FirmaListesi([string]$Metin) {
    $t = @{}
    foreach ($s in $Metin -split "`r?`n") { if ($s -cmatch '^\s*([0-9A-Fa-f]{4})\s+(.+?)\s*$') { $t[$Matches[1].ToUpperInvariant()] = $Matches[2] } }
    $t
}
$script:PciFirmalari = ConvertFrom-FirmaListesi @'
8086 Intel
8087 Intel
1022 AMD
1002 AMD (ATI)
10DE NVIDIA
10EC Realtek
14E4 Broadcom
10B5 Broadcom (PLX)
168C Qualcomm Atheros
1969 Qualcomm Atheros (Attansic / Killer)
17CB Qualcomm
5143 Qualcomm
14C3 MediaTek
1814 Ralink (MediaTek)
1B21 ASMedia
1D6A Marvell (Aquantia)
11AB Marvell
1B4B Marvell
144D Samsung
15B7 Western Digital (SanDisk)
1C58 Western Digital (HGST)
1BB1 Seagate
1344 Micron (Crucial)
1C5C SK hynix
1987 Phison
126F Silicon Motion
1179 Toshiba (Kioxia)
1E0F Kioxia
1CC1 ADATA
2646 Kingston
1E4B Maxio
1D79 Transcend
1217 O2Micro
1180 Ricoh
1524 ENE Technology
104C Texas Instruments
1106 VIA
1039 SiS
10B9 ALi (ULi)
1912 Renesas (NEC)
1033 NEC
1B73 Fresco Logic
1B6F Etron
197B JMicron
1095 Silicon Image
105A Promise
1103 HighPoint
9004 Adaptec
9005 Adaptec
1000 LSI (Broadcom)
1283 ITE
14F1 Conexant (Synaptics)
111D IDT
8384 SigmaTel (IDT)
11D4 Analog Devices (SoundMAX)
13F6 C-Media
1102 Creative
125D ESS
4005 Avance Logic
1013 Cirrus Logic
1023 Trident
5333 S3 Graphics
102B Matrox
121A 3dfx
1D17 Zhaoxin
11C1 Agere (LSI)
134D PCTEL
163C Smart Link
1057 Motorola
10B7 3Com
1186 D-Link
1385 Netgear
1282 Davicom
100B National Semiconductor
1260 Intersil
1799 Belkin
1737 Linksys
109E Brooktree (Conexant)
1131 Philips (NXP)
0070 Hauppauge
1461 AVerMedia
1AE9 Wilocity (Qualcomm)
10EE Xilinx
1043 ASUS
1462 MSI
1458 GIGABYTE
1849 ASRock
1028 Dell
103C HP
17AA Lenovo
1025 Acer
104D Sony
10CF Fujitsu
1734 Fujitsu
152D Quanta
1558 Clevo
1AF4 Red Hat VirtIO (sanal makine)
1B36 QEMU (sanal makine)
1234 QEMU (sanal makine)
15AD VMware (sanal makine)
80EE VirtualBox (sanal makine)
1AB8 Parallels (sanal makine)
1414 Microsoft (Hyper-V)
1AE0 Google
1D0F Amazon
'@
$script:UsbFirmalari = ConvertFrom-FirmaListesi @'
8087 Intel
1022 AMD
1002 AMD
10DE NVIDIA
0BDA Realtek
0A5C Broadcom
0CF3 Qualcomm Atheros
05C6 Qualcomm
0E8D MediaTek
148F Ralink (MediaTek)
0ACE ZyDAS
0A12 Cambridge Silicon Radio (CSR)
13D3 AzureWave (IMC)
0489 Foxconn
04CA Lite-On
2357 TP-Link
2001 D-Link
07D1 D-Link
0846 Netgear
7392 Edimax
050D Belkin
13B1 Linksys
0B95 ASIX
0A46 Davicom
9710 MosChip
0424 Microchip (SMSC)
05E3 Genesys Logic
058F Alcor Micro
090C Silicon Motion
2109 VIA Labs
1A40 Terminus Technology
152D JMicron
174C ASMedia
0781 SanDisk
0951 Kingston
0930 Toshiba
0BC2 Seagate
1058 Western Digital
18A5 Verbatim
13FE Phison
046D Logitech
045E Microsoft
1532 Razer
1038 SteelSeries
1B1C Corsair
09DA A4Tech
0458 KYE (Genius)
145F Trust
04D9 Holtek
258A Sinowealth
3434 Keychron
056E Elecom
054C Sony
057E Nintendo
28DE Valve
041E Creative
0D8C C-Media
08BB Texas Instruments (USB ses)
0763 M-Audio
1235 Focusrite
0582 Roland
0499 Yamaha
1397 Behringer
0572 Conexant
0471 Philips
0C45 Microdia (Sonix)
04F2 Chicony
064E Suyin
5986 Acer (Bison)
0408 Quanta
174F Syntek
27C6 Goodix
138A Synaptics (Validity)
06CB Synaptics
04F3 Elan
1C7A EgisTec
08FF AuthenTec
147E UPEK
2808 FocalTech
056A Wacom
03EB Atmel (Microchip)
04D8 Microchip
0483 STMicroelectronics
1FC9 NXP
0451 Texas Instruments
04B4 Cypress (Infineon)
1A86 QinHeng (CH340)
10C4 Silicon Labs (CP210x)
0403 FTDI
067B Prolific
2341 Arduino
2E8A Raspberry Pi
04A9 Canon
04B8 Epson
03F0 HP
04F9 Brother
043D Lexmark
0924 Xerox
0482 Kyocera
04DA Panasonic
04E8 Samsung
091E Garmin
12D1 Huawei
19D2 ZTE
1199 Sierra Wireless
1410 Novatel
2C7C Quectel
1BC7 Telit
18D1 Google (Android)
2717 Xiaomi
22B8 Motorola
0FCE Sony Ericsson
1004 LG
0BB4 HTC
2A70 OnePlus
05AC Apple
17EF Lenovo
413C Dell
0502 Acer
0B05 ASUS
1462 MSI
048D ITE
0E0F VMware (sanal makine)
80EE VirtualBox (sanal makine)
'@
# ACPI aygıt kimliklerinin firma ön ekleri (ör. ACPI\INT33A1, ACPI\VEN_INTC&DEV_1043). Uzun ön ek önce denenir.
$script:AcpiFirmalari = [ordered]@{
    'INTC'='Intel'; 'INT'='Intel'; 'AMDI'='AMD'; 'AMD'='AMD'; 'NVDA'='NVIDIA'; 'QCOM'='Qualcomm'; 'MTK'='MediaTek'; 'ELAN'='Elan'; 'ETD'='Elan'
    'SYNA'='Synaptics'; 'GDIX'='Goodix'; 'GXTP'='Goodix'; 'MSFT'='Microsoft'; 'MSHW'='Microsoft'; 'DELL'='Dell'; 'LEN'='Lenovo'; 'IBM'='IBM (Lenovo)'
    'HPQ'='HP'; 'CPQ'='Compaq (HP)'; 'ASUS'='ASUS'; 'ATK'='ASUS'; 'ACER'='Acer'; 'TOS'='Toshiba'; 'SNY'='Sony'; 'FUJ'='Fujitsu'; 'SAM'='Samsung'
    'ALPS'='Alps'; 'WCOM'='Wacom'; 'ITE'='ITE'; 'NTN'='Nuvoton'; 'FTSC'='FocalTech'; 'BCM'='Broadcom'; 'RTL'='Realtek'; 'RTK'='Realtek'
    'IFX'='Infineon'; 'STM'='STMicroelectronics'; 'ATML'='Atmel'; 'CYAP'='Cypress'; 'NXP'='NXP'; 'PNP'='Windows standart aygıtı'
}
# Sürücüsü genelde bilgisayar/anakart üreticisinden ya da Windows Update'ten gelen bileşen (yonga) firmaları.
# Bu listede olmayan tanınmış firmaların (yazıcı, fare, telefon vb.) sürücüsü firmanın kendi sitesinden alınır.
$script:BilesenFirmalari = 'Realtek|Broadcom|Qualcomm|Atheros|MediaTek|Ralink|ZyDAS|Cambridge Silicon|Marvell|ASMedia|Renesas|^NEC|Fresco|Etron|^VIA|^SiS|^ALi|JMicron|Silicon Image|Ricoh|O2Micro|ENE Tech|Texas Instruments|Conexant|IDT|SigmaTel|Analog Devices|C-Media|Synaptics|^Elan|Goodix|EgisTec|AuthenTec|UPEK|FocalTech|Alps|^ITE|Nuvoton|Infineon|AzureWave|Foxconn|Lite-On|Chicony|Suyin|Bison|Quanta|Microdia|Syntek|Intersil|Agere|PCTEL|Smart Link|Motorola|Alcor|Genesys|Silicon Motion|Terminus|Phison|Maxio|Kioxia|SK hynix|Wilocity|Standart|^Dell|^HP|^Lenovo|^IBM|^Compaq|^Acer|^ASUS|^MSI|^GIGABYTE|^ASRock|^Sony|^Toshiba|^Fujitsu|^Clevo'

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
        Ad = if ($e -and $e.Ad) { $e.Ad } else { $uretici }; Model = $model; Kaynak = $kaynak; Sanal = $false
        Arac = if ($e) { $e.Arac } else { $null }; Adres = if ($e) { $e.Adres } else { $null }
    }
}

$script:UreticiGuncellemeAraclari = @(
    @{ Marka='Dell'; Ad='Dell Command | Update'; Desen='^Dell Command\s*\|?\s*Update( for Windows Universal)?$' }
    @{ Marka='Lenovo'; Ad='Lenovo System Update'; Desen='^Lenovo System Update$' }
    @{ Marka='Lenovo'; Ad='Lenovo Vantage'; Desen='^Lenovo (Commercial )?Vantage$'; Adres='https://www.lenovo.com/us/en/software/vantage/' }
    @{ Marka='Dell'; Ad='Dell SupportAssist'; Desen='^(Dell )?SupportAssist$'; Adres='https://www.dell.com/support/contents/en-us/article/product-support/self-support-knowledgebase/software-and-downloads/support-assist/supportassist-for-home' }
    @{ Marka='ASUS'; Ad='MyASUS'; Desen='^MyASUS$'; Adres='https://www.asus.com/support/faq/1039718/' }
    @{ Marka='HP'; Ad='HP Support Assistant'; Desen='^HP Support Assistant$'; Adres='https://support.hp.com/us-en/help/hp-support-assistant' }
    @{ Marka='Intel'; Ad='Intel Driver & Support Assistant'; Desen='^Intel[® ]*Driver & Support Assistant$'; Adres='https://www.intel.com/content/www/us/en/support/detect.html' }
    @{ Marka='AMD'; Ad='AMD Auto-Detect'; Desen='^AMD Software(: Adrenalin Edition)?$'; Adres='https://www.amd.com/en/support/download/drivers.html' }
    @{ Marka='NVIDIA'; Ad='NVIDIA App'; Desen='^NVIDIA App$'; Adres='https://www.nvidia.com/en-us/software/nvidia-app/' }
)

function Test-SurucuAraciHedefi([string]$Hedef) {
    if ($Hedef -cmatch '\Ashell:AppsFolder\\[a-zA-Z0-9_.!{}-]+\z') { return $true }
    return $Hedef -cin @($script:UreticiAraclari.Adres + $script:UreticiGuncellemeAraclari.Adres | Where-Object { $_ })
}

# Kurulu araçlar Başlat menüsündeki uygulama kimliğiyle normal kullanıcı oturumunda açılır.
function Get-SurucuAraclari($Uretici, $Islemci, $Aygitlar, $Uygulamalar) {
    if ($Uretici.Sanal) { return }
    $markalar = @($Uretici.Ad)
    foreach ($aygit in $Aygitlar) {
        if ($aygit.PNPClass -eq 'Display') {
            if ($aygit.DeviceID -match '^PCI\\VEN_10DE&') { $markalar += 'NVIDIA' }
            if ($aygit.DeviceID -match '^PCI\\VEN_1002&') { $markalar += 'AMD' }
        }
        if ($aygit.PNPClass -in 'Net','Display' -and $aygit.DeviceID -match '^PCI\\VEN_8086&') { $markalar += 'Intel' }
    }
    if (Test-Desenle $Islemci 'GenuineIntel|Intel') { $markalar += 'Intel' }
    if (Test-Desenle $Islemci 'AuthenticAMD|Advanced Micro Devices') { $markalar += 'AMD' }

    foreach ($arac in $script:UreticiGuncellemeAraclari) {
        if ($arac.Marka -notin $markalar) { continue }
        $kayit = @($Uygulamalar | Where-Object {
            $_.AppID -cmatch '^[a-zA-Z0-9_.!{}-]+$' -and (Test-Desenle $_.Name $arac.Desen)
        })
        if ($kayit.Count -eq 1) {
            [pscustomobject]@{ Ad="$($kayit[0].Name) · Aç"; Hedef="shell:AppsFolder\$($kayit[0].AppID)" }
        }
        if ($arac.Adres -and ($kayit.Count -ne 1 -or $arac.Marka -eq 'AMD')) {
            if ($arac.Marka -eq 'ASUS' -and $Uretici.Kaynak -eq 'Anakart') { continue }
            [pscustomobject]@{ Ad="$($arac.Ad) · Resmi sayfa"; Hedef=$arac.Adres }
        }
    }
}

function Get-AygitFirmasi($Aygit) {
    $firma = Get-DonanimFirmasi "$($Aygit.InstanceId)"
    if ($firma) { return $firma }
    $kayitli = "$($Aygit.Manufacturer)".Trim()
    if ($kayitli -and -not (Test-Desenle $kayitli '^\(|^standard|^standart|^microsoft$|^generic|^unknown|^bilinmeyen|^\s*$')) { return $kayitli }
    $null
}

# Tanınmayan aygıt için aranabilir kısa kimlik (ör. PCI\VEN_1234&DEV_5678); seri numarası gibi örneğe özgü kısım atılır.
function Get-KisaKimlik([string]$Kimlik) {
    $parca = @($Kimlik -split '\\')
    if ($parca.Count -lt 2) { return $Kimlik }
    "$($parca[0])\$((@($parca[1] -split '&') | Select-Object -First 2) -join '&')"
}

# Bir donanım firmasının sürücüsü nereden alınmalı: yonga üreticisinin kendi aracı varsa o; bileşen yongalarında bilgisayar/anakart
# üreticisi; yazıcı, fare, telefon gibi çevre birimlerinde firmanın kendi sitesi.
# Yalnızca model kimliği alınır; örnek kimliğinin aygıta özel son bölümü rapora girmez.
function Get-DonanimGeriBildirimAdaylari($Aygitlar) {
    foreach ($aygit in $Aygitlar) {
        $kod = $aygit.ConfigManagerErrorCode
        if ($kod -eq 22) { continue }
        $parcalar = ([string]$aygit.InstanceId).ToUpperInvariant().Split('\')
        if ($parcalar.Count -lt 2) { continue }

        $model = $parcalar[1]
        $kimlik = switch -CaseSensitive ($parcalar[0]) {
            'PCI' { if ($model -cmatch '\AVEN_(?!0000|FFFF)[0-9A-F]{4}&DEV_[0-9A-F]{4}(?:&SUBSYS_[0-9A-F]{8})?(?:&REV_[0-9A-F]{2})?\z') { "PCI\$model" } }
            'USB' { if ($model -cmatch '\AVID_(?!0000|FFFF)[0-9A-F]{4}&PID_[0-9A-F]{4}(?:&MI_[0-9A-F]{2})?\z') { "USB\$model" } }
            'ACPI' {
                if ($model -cmatch '\A(?:VEN_[A-Z0-9]{3,4}&DEV_[A-F0-9]{4}|[A-Z]{3,4}[A-F0-9]{4})\z' -and
                    ($kod -eq 28 -or $model -cnotmatch '\A(?:PNP|ACPI)')) { "ACPI\$model" }
            }
        }
        if (-not $kimlik) { continue }
        $neden = if ($kod -eq 28) { 'SurucuEksik' } elseif (-not (Get-DonanimFirmasi $kimlik)) { 'UreticiEslesmiyor' }
        if ($neden) { [pscustomobject]@{ Kimlik=$kimlik; Neden=$neden } }
    }
}

function Get-SurucuKaynagi([string]$Firma, $Uretici) {
    if (Test-Desenle $Firma '^Intel') { return 'Intel Driver & Support Assistant' }
    if (Test-Desenle $Firma '^AMD') { return 'AMD Software (amd.com/support)' }
    if (Test-Desenle $Firma '^NVIDIA') { return 'NVIDIA App' }
    if (Test-Desenle $Firma 'sanal makine|Hyper-V') { return 'sanal makine yazılımının konuk araçları (Guest Additions / VMware Tools / Hyper-V)' }
    if ($Firma -and -not (Test-Desenle $Firma $script:BilesenFirmalari)) { return "$Firma destek sayfası veya Windows Update > İsteğe bağlı güncellemeler" }
    $oem = if ($Uretici -and $Uretici.Arac) { if ($Uretici.Adres) { "$($Uretici.Arac) ($($Uretici.Adres))" } else { $Uretici.Arac } }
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

# --- Windows Update sürücüleri ---
function New-WuOturumu {
    $o = New-Object -ComObject Microsoft.Update.Session
    $o.ClientApplicationID = 'Uptoday'
    $o
}

function Get-SurucuEnvanteri {
    [pscustomobject]@{
        Aygitlar = @(Get-CimInstance Win32_PnPEntity -Filter 'Present=TRUE' -Property Name,DeviceID,HardwareID,CompatibleID,ConfigManagerErrorCode -ErrorAction Stop)
        Suruculer = @(Get-CimInstance Win32_PnPSignedDriver -Property DeviceID,DriverVersion -ErrorAction Stop)
    }
}

function ConvertTo-SurucuSurumu([string]$Metin) {
    if ($Metin -notmatch '^\d+(?:\.\d+){1,3}$') { return }
    $parcalar = $Metin.Split('.')
    try { [version](($parcalar + @('0') * (4 - $parcalar.Count)) -join '.') } catch { return }
}

function ConvertTo-SurucuGuncellemesi($Guncelleme, $Aygitlar, $KuruluSuruculer) {
    $tarih = try { ([datetime]$Guncelleme.DriverVerDate).ToString('dd.MM.yyyy') } catch { '' }
    $ad = "$($Guncelleme.Title)"
    $donanimId = "$($Guncelleme.DriverHardwareID)"
    $aygit = @($Aygitlar | Where-Object { $donanimId -and $donanimId -in $_.HardwareID })
    $eslesme = 'Donanım kimliği eşleşti'
    if (-not $aygit.Count) {
        $aygit = @($Aygitlar | Where-Object { $donanimId -and $donanimId -in $_.CompatibleID })
        $eslesme = 'Uyumlu kimlik eşleşti'
    }
    $kurulu = if ($aygit.Count -eq 1 -and $aygit[0].DeviceID) {
        @($KuruluSuruculer | Where-Object DeviceID -eq $aygit[0].DeviceID | Where-Object DriverVersion | Select-Object -ExpandProperty DriverVersion -Unique)
    }
    $kimlik = if ($aygit.Count -eq 1) { $aygit[0].DeviceID }
    $eksik = $kimlik -and $aygit[0].ConfigManagerErrorCode -eq 28 -and -not $kurulu
    $hedef = if ($ad -match '(?:\s[-–—]\s*|\bversion\s*[:=]?\s*|\bsürüm\s*[:=]?\s*)v?(\d+(?:\.\d+){1,3})\s*$') { $Matches[1] } else { 'Başlıkta belirtilmemiş' }
    $once = ConvertTo-SurucuSurumu "$kurulu"
    $sonra = ConvertTo-SurucuSurumu $hedef
    $engel = if ($aygit.Count -gt 1) { 'Birden fazla aygıt eşleşti.' }
        elseif (-not $kimlik) { 'Bağlı aygıt doğrulanamadı.' }
        elseif (-not $sonra) { 'Paket sürümü doğrulanamadı.' }
        elseif ($eksik) { $null }
        elseif (-not $once) { 'Kurulu sürüm karşılaştırılamadı.' }
        elseif ($sonra -lt $once) { 'Paket sürümü kurulu sürümden eski.' }
        elseif ($sonra -eq $once) { 'Aynı sürüm zaten kurulu.' }
    [pscustomobject]@{
        AygitId = $kimlik
        SorunKodu = if ($kimlik) { $aygit[0].ConfigManagerErrorCode } else { $null }
        Engel = $engel
        Karsilastirma = if ($engel) { "$engel Kurulum atlanacak." }
            elseif ($eksik) { "$eslesme. Windows sürücünün eksik olduğunu bildirdi (kod 28)." }
            else { "$eslesme. Paket sürümü daha yeni." }
        PaketTuru = if ($Guncelleme.BrowseOnly) { 'İsteğe bağlı' } else { 'Windows Update' }
        Id = "$($Guncelleme.Identity.UpdateID)"; Revizyon = [int]$Guncelleme.Identity.RevisionNumber; Ad = $ad
        Uretici = "$($Guncelleme.DriverManufacturer)"; Yayinci = "$($Guncelleme.DriverProvider)"
        Aygit = if ($aygit.Count -eq 1 -and $aygit[0].Name) { $aygit[0].Name } else { "$($Guncelleme.DriverModel)" }
        Kurulu = if ($eksik) { 'Kurulu değil' } elseif (@($kurulu | Where-Object { $_ }).Count -eq 1) { "$kurulu" } else { 'Doğrulanamadı' }
        Yeni = $hedef
        Sinif = "$($Guncelleme.DriverClass)"; Tarih = $tarih; MB = [math]::Round([double]$Guncelleme.MaxDownloadSize / 1MB, 1)
    }
}

function Find-WuSurucuPaketleri {
    param($Oturum, [ValidateSet('Tumu','Onerilen','IstegeBagli')][string]$Tur = 'Tumu')
    $sorgu = "IsInstalled=0 and IsHidden=0 and Type='Driver'"
    if ($Tur -eq 'Onerilen') { $sorgu += ' and IsAssigned=1 and BrowseOnly=0' }
    if ($Tur -eq 'IstegeBagli') { $sorgu += ' and BrowseOnly=1' }
    $arayici = $Oturum.CreateUpdateSearcher()
    if ($Tur -ne 'Tumu') { $arayici.CanAutomaticallyUpgradeService = $false }
    $sonuc = $arayici.Search($sorgu)
    if ($sonuc.ResultCode -ne 2) {
        foreach ($uyari in $sonuc.Warnings) {
            if (Get-ArkaPlanGeciciNedeni $uyari.HResult) {
                throw [Runtime.InteropServices.COMException]::new('Windows Update sürücü araması geçici olarak tamamlanamadı.', [int]$uyari.HResult)
            }
        }
        throw "Windows Update taraması tamamlanamadı (kod $($sonuc.ResultCode))."
    }
    foreach ($g in $sonuc.Updates) {
        if ($g.IsHidden -or $g.IsInstalled) { continue }
        if ($Tur -eq 'Onerilen' -and ($g.Type -ne 2 -or $g.BrowseOnly -ne $false)) { continue }
        if ($Tur -eq 'IstegeBagli' -and $g.BrowseOnly -ne $true) { continue }
        $g
    }
}

function Get-IstegeBagliSuruculer {
    $guncellemeler = @(Find-WuSurucuPaketleri (New-WuOturumu))
    if (-not $guncellemeler.Count) { return }
    $envanter = Get-SurucuEnvanteri
    foreach ($g in $guncellemeler) { ConvertTo-SurucuGuncellemesi $g $envanter.Aygitlar $envanter.Suruculer }
}

function Format-WuSurucuSonucu($Sonuc) {
    if ($null -eq $Sonuc) { return 'Windows Update paket sonucu bildirmedi.' }
    $kod = '{0:X8}' -f [int]$Sonuc.HResult
    $ayrinti = switch ($kod) {
        '80240016' { 'Başka bir kurulum sürüyor veya Windows yeniden başlatma bekliyor.' }
        '80240017' { 'Paket artık bu bilgisayarda uygulanabilir görünmüyor.' }
        '80072EE2' { 'Windows Update bağlantısı zaman aşımına uğradı.' }
        '80072EE7' { 'Windows Update sunucusunun adresi çözümlenemedi.' }
    }
    if ($ayrinti) { "$ayrinti (0x$kod)" }
    else { "Windows Update sonuç kodu $($Sonuc.ResultCode) (HRESULT 0x$kod)." }
}

function Install-IstegeBagliSuruculer {
    param([Parameter(Mandatory)][object[]]$Secilenler)
    $satirlar = @(foreach ($s in $Secilenler) {
        [pscustomobject]@{ Id=$s.Id; Revizyon=$s.Revizyon; Ad=$s.Ad; AygitId=$s.AygitId; Kurulu=$s.Kurulu; Yeni=$s.Yeni; Durum='Atlandı'; Neden=''; YenidenBaslat=$null }
    })
    $sonuc = [pscustomobject]@{ Sonuclar=$satirlar; YenidenBaslat=$false }
    $durum = Get-BakimDurumu
    $engel = Get-BakimAdimiEngeli 'WindowsUpdate' $durum
    if ($engel) {
        Uyari "Sürücü kurulumu ertelendi: $engel"
        foreach ($satir in $satirlar) { $satir.Neden = $engel }
        $sonuc.YenidenBaslat = [bool]$durum.YenidenBaslat
        return $sonuc
    }

    try {
        $oturum = New-WuOturumu
        $adaylar = @(Find-WuSurucuPaketleri $oturum)
        $envanter = Get-SurucuEnvanteri
        $liste = New-Object -ComObject Microsoft.Update.UpdateColl -ErrorAction Stop
    } catch {
        $neden = "Kurulum öncesi sürücü listesi doğrulanamadı: $($_.Exception.Message)"
        foreach ($satir in $satirlar) { $satir.Neden = $neden }
        return $sonuc
    }

    $indirilecekSatirlar = [System.Collections.Generic.List[object]]::new()
    $hedefler = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($satir in $satirlar) {
        $ayniId = @($adaylar | Where-Object { $_.Identity.UpdateID -eq $satir.Id })
        $eslesen = @($ayniId | Where-Object { $_.Identity.RevisionNumber -eq $satir.Revizyon })
        if ($eslesen.Count -ne 1) {
            $satir.Neden = if ($ayniId.Count) { 'Önizlenen paket revizyonu doğrulanamadı. Yeni listeyi inceleyin.' }
                else { 'Sürücü artık uygulanabilir güncellemeler arasında görünmüyor.' }
            continue
        }
        $g = $eslesen[0]
        $aday = ConvertTo-SurucuGuncellemesi $g $envanter.Aygitlar $envanter.Suruculer
        if ($aday.Engel) { $satir.Neden = $aday.Engel; continue }
        if ($aday.AygitId -ne $satir.AygitId -or $aday.Kurulu -ne $satir.Kurulu -or $aday.Yeni -ne $satir.Yeni) {
            $satir.Neden = 'Aygıt veya sürüm önizlemeden sonra değişti. Yeniden tarayın.'
            continue
        }
        try {
            if (-not $hedefler.Add($aday.AygitId)) {
                $satir.Neden = 'Bu aygıt için başka bir paket seçildi. Kurulumdan sonra yeniden tarayın.'
                continue
            }
            if (-not $g.EulaAccepted) { [void]$g.AcceptEula() }
            [void]$liste.Add($g)
            $indirilecekSatirlar.Add($satir)
        } catch { $satir.Neden = "Paket kuruluma hazırlanamadı: $($_.Exception.Message)" }
    }
    if (-not $liste.Count) { return $sonuc }

    try {
        Bilgi "$($liste.Count) sürücü indiriliyor..."
        $indirici = $oturum.CreateUpdateDownloader()
        $indirici.Updates = $liste
        $indirme = $indirici.Download()
        $kurulacak = New-Object -ComObject Microsoft.Update.UpdateColl -ErrorAction Stop
    } catch {
        foreach ($satir in $indirilecekSatirlar) { $satir.Neden = "İndirme tamamlanamadı: $($_.Exception.Message)" }
        return $sonuc
    }
    $kurulacakSatirlar = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $liste.Count; $i++) {
        $satir = $indirilecekSatirlar[$i]
        try {
            $g = $liste.Item($i)
            if ($g.IsDownloaded) {
                [void]$kurulacak.Add($g)
                $kurulacakSatirlar.Add($satir)
            } else {
                $satir.Neden = "Paket indirilemedi. $(Format-WuSurucuSonucu ($indirme.GetUpdateResult($i)))"
            }
        } catch { $satir.Neden = "Paket indirmesi doğrulanamadı: $($_.Exception.Message)" }
    }
    if (-not $kurulacak.Count) { return $sonuc }

    try { Invoke-GeriYuklemeNoktasi }
    catch { Uyari "Geri yükleme noktası oluşturulamadı: $($_.Exception.Message)" }

    $sonuc.YenidenBaslat = $null
    try {
        Bilgi "$($kurulacak.Count) sürücü kuruluyor..."
        $kurucu = $oturum.CreateUpdateInstaller()
        $kurucu.Updates = $kurulacak
        $kur = $kurucu.Install()
        if ($null -ne $kur.RebootRequired) { $sonuc.YenidenBaslat = [bool]$kur.RebootRequired }
    } catch {
        foreach ($satir in $kurulacakSatirlar) {
            $satir.Durum = 'Doğrulanamadı'
            $satir.Neden = "Kurulum sonucu alınamadı: $($_.Exception.Message)"
        }
        return $sonuc
    }
    $sonEnvanter = try { Get-SurucuEnvanteri } catch { $null }
    for ($i = 0; $i -lt $kurulacak.Count; $i++) {
        $satir = $kurulacakSatirlar[$i]
        try {
            $r = $kur.GetUpdateResult($i)
            if ($null -ne $r.RebootRequired) { $satir.YenidenBaslat = [bool]$r.RebootRequired }
            if ($satir.YenidenBaslat) { $sonuc.YenidenBaslat = $true }
            $satir.Durum = switch ($r.ResultCode) {
                2 { 'Kuruldu' }
                3 { 'Uyarıyla tamamlandı' }
                4 { 'Başarısız' }
                5 { 'Atlandı' }
                default { 'Doğrulanamadı' }
            }
            $satir.Neden = switch ($r.ResultCode) {
                2 { 'Windows Update kurulumu tamamladı.' }
                3 { "Windows Update kurulumda hata bildirdi. $(Format-WuSurucuSonucu $r)" }
                4 { "Kurulum başarısız. $(Format-WuSurucuSonucu $r)" }
                5 { "Kurulum tamamlanmadan durduruldu. $(Format-WuSurucuSonucu $r)" }
                default { Format-WuSurucuSonucu $r }
            }
            if ($r.ResultCode -eq 2) {
                $son = ConvertTo-SurucuGuncellemesi ($kurulacak.Item($i)) $sonEnvanter.Aygitlar $sonEnvanter.Suruculer
                if ($son.AygitId -eq $satir.AygitId -and $null -ne $son.SorunKodu -and $son.SorunKodu -eq 0 -and
                    (ConvertTo-SurucuSurumu $son.Kurulu) -eq (ConvertTo-SurucuSurumu $satir.Yeni)) {
                    $satir.Neden = "$($son.Aygit) üzerinde $($son.Kurulu) sürümü doğrulandı."
                } else {
                    $satir.Durum = 'Doğrulanamadı'
                    $satir.Neden = "Windows Update kurulumu tamamladı. Hedef sürüm $($satir.Yeni)."
                    if (-not $sonEnvanter) { $satir.Neden += ' Kurulum sonrası aygıt bilgileri okunamadı.' }
                    elseif ($son.AygitId -eq $satir.AygitId) {
                        $satir.Neden += " Görünen sürüm: $($son.Kurulu)."
                        if ($son.SorunKodu) { $satir.Neden += " Aygıt sorun kodu: $($son.SorunKodu)." }
                    } else { $satir.Neden += ' Önizlenen aygıt bulunamadı.' }
                    $satir.Neden += if ($sonuc.YenidenBaslat) { ' Yeniden başlattıktan sonra tarayın.' } else { ' Aygıt Yöneticisi üzerinden kontrol edin.' }
                }
            }
        } catch {
            $satir.Durum = 'Doğrulanamadı'
            $satir.Neden = "Paketin kurulum sonucu okunamadı: $($_.Exception.Message)"
        }
    }
    if ($sonuc.YenidenBaslat) {
        $script:YenidenBaslatGerekli = $true
        Uyari 'Sürücülerin etkinleşmesi için yeniden başlatma gerekiyor.'
    }
    $sonuc
}
