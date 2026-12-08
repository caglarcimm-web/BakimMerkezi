#Requires -Version 5.1
<#
    Uptoday - Bakım Motoru
    ---------------------------------------
    Tüm bakım işlemleri burada. Arayüz (Arayuz.ps1) ve otomatik/konsol modu (Uptoday.ps1)
    bu modülü kullanır. Modül ekrana doğrudan yazmaz; her mesajı Initialize-Bakim ile verilen
    "Cikis" fonksiyonuna gönderir. Mesaj türleri:
        ADIM      yeni bir bakım adımı başladı
        ILERLEME  genel ilerleme yüzdesi (Yuzde alanında)
        BILGI     bilgi satırı (özete girmez)
        HAM       harici programın (DISM, SFC, winget) çıktısı (özete girmez)
        OK / UYARI / HATA / NOT   sonuç satırları (özete ve rapora girer)
#>

$script:Surum   = '5.6.7'
$script:Kok     = $null   # program dosyaları (Program\)
$script:Veri    = $null   # ayarlar, listeler, raporlar (varsayılan: %ProgramData%\Uptoday)
$script:Cikis   = $null
$script:Ozet    = New-Object System.Collections.Generic.List[object]
$script:BekleyenUygulamalar  = New-Object System.Collections.Generic.List[object]
$script:BaslangicProgramlari = New-Object System.Collections.Generic.List[object]
$script:YenidenBaslatGerekli = $false
$script:GorevAdi = 'Uptoday'
$script:WingetGuncelYok = -1978335189   # 0x8A15002B: uygulanabilir güncelleme yok

# =====================================================================================
#  Temel altyapı
# =====================================================================================
function Initialize-Bakim {
    param(
        [Parameter(Mandatory)] [string]$Kok,
        [scriptblock]$Cikis,
        [string]$Veri = (Join-Path $env:ProgramData 'Uptoday'),
        [switch]$KorumaAtla   # arayüzün arka plan işleri: izinler ana süreç açılırken zaten kuruldu (~1 sn/iş)
    )
    # 5.4'ten önceki ("Bakım Merkezi") ayar klasörünü bir kez yeni adına taşı; taşınamazsa eskisiyle devam et.
    # Yeni klasör zaten varsa hiçbir şey birleştirilmez.
    $eskiVeri = Join-Path $env:ProgramData 'BakimMerkezi'
    if (-not $PSBoundParameters.ContainsKey('Veri') -and -not (Test-Path -LiteralPath $Veri) -and (Test-Path -LiteralPath $eskiVeri)) {
        $tasindi = $false
        try {
            Move-Item -LiteralPath $eskiVeri -Destination $Veri -ErrorAction Stop
            $tasindi = $true
        } catch { $Veri = $eskiVeri }
        if ($tasindi) {
            # A report-path correction failure must not revert to the old, now missing directory.
            try {
            $durum = Join-Path $Veri 'Durum.json'   # son raporun yolu JSON'da kaçışlı (\\) olarak durur
            if (Test-Path -LiteralPath $durum) {
                $t = [IO.File]::ReadAllText($durum)
                [IO.File]::WriteAllText($durum, $t.Replace('ProgramData\\BakimMerkezi\\', 'ProgramData\\Uptoday\\'), (New-Object Text.UTF8Encoding $true))
            }
            } catch {}
        }
    }
    $script:Kok   = $Kok
    $script:Veri  = $Veri
    $script:Cikis = $Cikis
    $script:Ozet.Clear()
    $script:BekleyenUygulamalar.Clear()
    $script:BaslangicProgramlari.Clear()
    $script:YenidenBaslatGerekli = $false
    New-Item -ItemType Directory -Path $script:Veri -Force -ErrorAction Stop | Out-Null
    if (-not $KorumaAtla) { Protect-VeriKlasoru }
    New-Item -ItemType Directory -Path (Get-RaporKlasoru) -Force -ErrorAction Stop | Out-Null
    # İlk çalıştırmada varsayılan listeleri veri klasörüne kopyala (kullanıcı orada düzenler)
    foreach ($ad in 'TemelGuncellemeler.txt', 'HaricTutulanlar.txt') {
        $hedef = Join-Path $script:Veri $ad
        $kaynak = Join-Path $script:Kok "Varsayilanlar\$ad"
        if (-not (Test-Path $hedef) -and (Test-Path $kaynak)) { Copy-Item $kaynak $hedef -ErrorAction SilentlyContinue }
    }
}

function Test-Yonetici {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Veri klasörünü (ayarlar, güncelleme listeleri) yalnızca yöneticiler ve SYSTEM yazabilsin; kullanıcılar okuyabilsin.
# Yoksa standart bir kullanıcı listelere winget Id yazıp yönetici olarak çalışan bakıma istediğini kurdurabilir.
function Protect-VeriKlasoru {
    if (-not (Test-Yonetici)) { return }
    $v = $script:Veri
    # Bağlantı içeren veri dizininde yönetici izinlerini değiştirme.
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $kuyruk.Enqueue($v)
    while ($kuyruk.Count -gt 0) {
        $yol = $kuyruk.Dequeue()
        $oge = Get-Item -LiteralPath $yol -Force -ErrorAction Stop
        if ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Uptoday veri klasörü bağlantı içeriyor; işlem durduruldu.' }
        foreach ($alt in Get-ChildItem -LiteralPath $yol -Force -ErrorAction Stop) {
            if ($alt.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Uptoday veri klasörü bağlantı içeriyor; işlem durduruldu.' }
            if ($alt.PSIsContainer) { $kuyruk.Enqueue($alt.FullName) }
        }
    }
    # Başka klasörden taşınan dosyalar eski izinlerini taşır ve yöneticiye kapalı olabilir:
    # takeown sahiplik ayrıcalığını kullanarak her durumda sahipliği Yöneticiler grubuna alır.
    & "$env:SystemRoot\System32\takeown.exe" /F $v /R /A 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Veri klasörü sahipliği doğrulanamadı.' }
    # Yalnızca kök klasöre izin ver; içindekiler izinleri buradan devralsın (eski açık izinler sıfırlanır)
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner([System.Security.Principal.SecurityIdentifier]'S-1-5-32-544')
    foreach ($sid in 'S-1-5-18','S-1-5-32-544','S-1-5-32-545') {
        $hak = if ($sid -eq 'S-1-5-32-545') { 'ReadAndExecute' } else { 'FullControl' }
        $kural = New-Object System.Security.AccessControl.FileSystemAccessRule ([System.Security.Principal.SecurityIdentifier]$sid),$hak,'ContainerInherit,ObjectInherit','None','Allow'
        $acl.AddAccessRule($kural)
    }
    Set-Acl -LiteralPath $v -AclObject $acl -ErrorAction Stop
    if (Get-ChildItem -LiteralPath $v -Force -ErrorAction Stop | Select-Object -First 1) {
        & "$env:SystemRoot\System32\icacls.exe" "$v\*" /reset /T /C /Q 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Veri dosyalarının izinleri doğrulanamadı.' }
    }
}

function Get-BakimSurumu { $script:Surum }
function Get-VeriKlasoru { $script:Veri }
function Get-RaporKlasoru { Join-Path $script:Veri 'Raporlar' }

function Yaz {
    param([string]$Tur, [string]$Metin, [double]$Yuzde = -1)
    $o = [pscustomobject]@{ Tur = $Tur; Metin = $Metin; Yuzde = $Yuzde; Zaman = Get-Date }
    if ($Tur -in 'OK', 'UYARI', 'HATA', 'NOT') { $script:Ozet.Add($o) }
    if ($script:Cikis) { try { & $script:Cikis $o | Out-Null } catch {} }
}
function Bilgi($m)  { Yaz 'BILGI' $m }
function Tamam($m)  { Yaz 'OK' $m }
function Uyari($m)  { Yaz 'UYARI' $m }
function Hata($m)   { Yaz 'HATA' $m }
function Bildir($m) { Yaz 'NOT' $m }

function Test-Winget { [bool](Get-Command winget.exe -ErrorAction SilentlyContinue) }

# Harici bir programı çalıştırır, çıktısını satır satır HAM mesaj olarak iletir, çıkış kodunu döndürür.
# İlerleme çubukları, dönen çizgiler ve SFC'nin UTF-16 boşlukları temizlenir.
function Invoke-Harici {
    param([Parameter(Mandatory)][string]$Dosya, [string[]]$Arguman = @(), [switch]$Sessiz)
    $bloklar = '[\u2588\u2589\u258A\u258B\u258C\u258D\u258E\u258F\u2592\u2591\u2593]'
    try {
        & $Dosya @Arguman 2>&1 | ForEach-Object {
            $satir = ("$_" -replace "`0", '' -replace "`r", '').Trim()
            if (-not $satir) { return }
            if ($satir -match '^[\-\\\|/\s]+$') { return }          # winget dönen çizgi
            if ($satir -match $bloklar) { return }                  # winget ilerleme çubuğu
            if ($satir -match '^\[[=\s\d\.%]*\]?$') { return }      # DISM ilerleme çubuğu
            # SFC/DISM ilerleme satırı ("Verification 45% complete", "Doğrulama %45 tamamlandı"; Türkçe karakterler bozuk gelebilir)
            if ($satir.Length -lt 60 -and $satir -match '(%\s?\d{1,3}\b|\b\d{1,3}(\.\d)?\s?%)') { return }
            if (-not $Sessiz) { Yaz 'HAM' $satir }
        }
        return $LASTEXITCODE
    } catch {
        Yaz 'HAM' "Çalıştırılamadı: $Dosya ($($_.Exception.Message))"
        return -1
    }
}

function Read-Liste([string]$DosyaAdi) {
    $yol = Join-Path $script:Veri $DosyaAdi
    if (-not (Test-Path $yol)) { return @() }
    @(Get-Content $yol -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

function Test-Eslesme([string]$Id, $Desenler) {
    foreach ($d in $Desenler) { if (Test-Desen $Id $d) { return $true } }
    return $false
}

# -like tr-TR kültüründe 'I' ile 'i'yi eşleştirmez ('INTEL' -like '*intel*' = False); kültürden bağımsız karşılaştır.
$script:DesenOnbellegi = @{}   # her çağrıda yeni WildcardPattern kurmak uygulama taramalarında saniyeler harcıyordu
function Test-Desen([string]$Metin, [string]$Desen) {
    $d = $script:DesenOnbellegi[$Desen]
    if (-not $d) { $d = [System.Management.Automation.WildcardPattern]::new($Desen, [System.Management.Automation.WildcardOptions]'IgnoreCase,CultureInvariant'); $script:DesenOnbellegi[$Desen] = $d }
    $d.IsMatch($Metin)
}
function Test-Desenle([string]$Metin, [string]$Desen) {   # kültürden bağımsız, büyük/küçük harf duyarsız regex
    [regex]::IsMatch($Metin, $Desen, [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant')
}
function Test-Icerir([string]$Metin, [string]$Aranan) {
    $Metin -and $Metin.IndexOf($Aranan, [StringComparison]::OrdinalIgnoreCase) -ge 0
}

# =====================================================================================
#  Ayarlar ve son bakım durumu (JSON)
# =====================================================================================
function Get-VarsayilanAdimlar { @('GeriYukleme', 'WindowsUpdate', 'Surucu', 'Uygulama', 'Saglik', 'Temizlik') }

function Get-BakimAyarlari {
    $varsayilan = [pscustomobject]@{
        RaporuOtomatikAc = $true
        RaporSaklamaGun  = 60
        SeciliAdimlar    = Get-VarsayilanAdimlar
        HataRaporuIzni  = $false
        BakimOzetiIzni  = $true    # bakım özeti geliştiriciye gider; Ayarlar'dan kapatılabilir
    }
    $yol = Join-Path $script:Veri 'Ayarlar.json'
    if (Test-Path $yol) {
        try {
            $okunan = Get-Content $yol -Raw -Encoding UTF8 | ConvertFrom-Json
            if (-not $okunan) { throw 'Ayar dosyası boş.' }
            foreach ($ad in 'RaporuOtomatikAc', 'SeciliAdimlar') {
                if ($null -ne $okunan.$ad) { $varsayilan.$ad = $okunan.$ad }
            }
            $gun = 0
            if ([int]::TryParse("$($okunan.RaporSaklamaGun)", [ref]$gun)) { $varsayilan.RaporSaklamaGun = [math]::Max(0, [math]::Min(3650, $gun)) }
            $varsayilan.HataRaporuIzni = ($okunan.HataRaporuIzni -is [bool] -and $okunan.HataRaporuIzni)
            if ($okunan.BakimOzetiIzni -is [bool]) { $varsayilan.BakimOzetiIzni = $okunan.BakimOzetiIzni }
        } catch {
            $varsayilan.BakimOzetiIzni = $false   # dosya var ama okunamıyor: kullanıcının kapattığı gönderim kendiliğinden açılmasın
        }
    }
    $varsayilan.SeciliAdimlar = @($varsayilan.SeciliAdimlar)
    return $varsayilan
}

function Save-BakimAyarlari($Ayarlar) {
    $yol = Join-Path $script:Veri 'Ayarlar.json'
    # Önce geçici dosyaya yaz, sonra değiştir: yazma yarıda kalırsa eski ayarlar bozulmaz
    $gecici = "$yol.yeni"
    [IO.File]::WriteAllText($gecici, ($Ayarlar | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $true))
    if (Test-Path -LiteralPath $yol) { [IO.File]::Replace($gecici, $yol, [NullString]::Value) } else { [IO.File]::Move($gecici, $yol) }
}

# The public DSN permits event ingestion only. No account token is needed.
$script:HataDsn = 'https://52f21a861fdf3b119425700eaebec52b@o4512560038543360.ingest.de.sentry.io/4512560099033168'
$script:HataEndpoint = 'https://o4512560038543360.ingest.de.sentry.io/api/4512560099033168/envelope/'
$script:HataSonGonderim = @{}
$script:HataIstekleri = @()
$script:HataHttp = $null

function New-HataRaporu {
    param([ValidateSet('Arayuz','ArkaPlan','Baslangic','GeriYukleme','WindowsUpdate','Surucu','Uygulama','Saglik','Temizlik','Rapor','Test')][string]$Bolum,[int]$Kod=0)
    $id = [guid]::NewGuid().ToString('N')
    $zaman = [datetime]::UtcNow.ToString('o')
    $event = @{
        event_id=$id; timestamp=$zaman; platform='other'; level='error'; release="Uptoday@$script:Surum"
        message="Uptoday: $Bolum ($Kod)"; tags=@{ bolum=$Bolum; hata_kodu="$Kod" }
        fingerprint=@('Uptoday',$Bolum,"$Kod")
        contexts=@{ os=@{ name='Windows'; version=[Environment]::OSVersion.Version.ToString() } }
        user=@{ ip_address=$null }
    }
    # Explicitly disable automatic IP association instead of supplying user data.
    $payload = $event | ConvertTo-Json -Depth 6 -Compress
    $header = @{event_id=$id;dsn=$script:HataDsn;sent_at=$zaman} | ConvertTo-Json -Compress
    $item = @{type='event';length=[Text.Encoding]::UTF8.GetByteCount($payload)} | ConvertTo-Json -Compress
    "$header`n$item`n$payload`n"
}

# Bakım bittiğinde geliştiriciye giden özet (Sentry'de "info" olayı). Bilgisayar adı, sürümler, adım sonuçları, C: doluluğu.
function New-BakimOzeti {
    param($Sonuc)
    $id = [guid]::NewGuid().ToString('N')
    $zaman = [datetime]::UtcNow.ToString('o')
    $satirlar = @($Sonuc.Ozet | Select-Object -First 80 | ForEach-Object {
        $m = "$($_.Metin)"; if ($m.Length -gt 300) { $m = $m.Substring(0, 300) + '…' }; "[$($_.Tur)] $m" })
    $disk = try { $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
                  if ($d.Size) { "%$([math]::Round(100 - $d.FreeSpace / $d.Size * 100)) dolu, $([math]::Round($d.FreeSpace / 1GB)) GB boş" } else { '' } } catch { '' }
    $event = @{
        event_id=$id; timestamp=$zaman; platform='other'; level='info'; release="Uptoday@$script:Surum"
        message="Uptoday bakım: $env:COMPUTERNAME — $($Sonuc.Hata) hata, $($Sonuc.Uyari) uyarı"
        tags=@{ tur='bakim'; bilgisayar=$env:COMPUTERNAME; hata="$($Sonuc.Hata)"; uyari="$($Sonuc.Uyari)"; yeniden_baslat="$([bool]$Sonuc.YenidenBaslat)" }
        fingerprint=@('Uptoday','bakim',$env:COMPUTERNAME)
        extra=@{ adimlar=($Sonuc.Adimlar -join ', '); sure="$($Sonuc.Sure)"; disk=$disk; sonuclar=($satirlar -join "`n") }
        contexts=@{ os=@{ name='Windows'; version=[Environment]::OSVersion.Version.ToString() } }
        user=@{ ip_address=$null }
    }
    $payload = $event | ConvertTo-Json -Depth 6 -Compress
    $header = @{event_id=$id;dsn=$script:HataDsn;sent_at=$zaman} | ConvertTo-Json -Compress
    $item = @{type='event';length=[Text.Encoding]::UTF8.GetByteCount($payload)} | ConvertTo-Json -Compress
    "$header`n$item`n$payload`n"
}

function Send-BakimOzeti {
    param($Sonuc)
    try {
        if (-not (Get-BakimAyarlari).BakimOzetiIzni) { return $false }
        Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
        $handler = New-Object System.Net.Http.HttpClientHandler
        $handler.AllowAutoRedirect = $false; $handler.UseCookies = $false
        $http = New-Object System.Net.Http.HttpClient($handler)
        $http.Timeout = [timespan]::FromSeconds(10)
        $content = New-Object System.Net.Http.StringContent((New-BakimOzeti $Sonuc),[Text.Encoding]::UTF8,'application/x-sentry-envelope')
        # Otomatik bakımda süreç hemen kapanır; gönderimin bitmesini bekle (en çok 10 sn)
        try { $r = $http.PostAsync($script:HataEndpoint,$content).GetAwaiter().GetResult(); try { return [bool]$r.IsSuccessStatusCode } finally { $r.Dispose() } }
        finally { $content.Dispose(); $http.Dispose() }
    } catch { return $false }
}

function Send-HataRaporu {
    param([ValidateSet('Arayuz','ArkaPlan','Baslangic','GeriYukleme','WindowsUpdate','Surucu','Uygulama','Saglik','Temizlik','Rapor','Test')][string]$Bolum,[int]$Kod=0,[switch]$Bekle)
    try {
        if (-not (Get-BakimAyarlari).HataRaporuIzni) { return $false }
        $anahtar = "$Bolum/$Kod"
        if ($Bolum -ne 'Test' -and $script:HataSonGonderim.ContainsKey($anahtar) -and ((Get-Date)-$script:HataSonGonderim[$anahtar]).TotalMinutes -lt 15) { return $false }
        $script:HataIstekleri = @($script:HataIstekleri | Where-Object { -not $_.IsCompleted })
        if ($script:HataIstekleri.Count -ge 4) { return $false }
        if (-not $script:HataHttp) {
            Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
            $handler = New-Object System.Net.Http.HttpClientHandler
            $handler.AllowAutoRedirect = $false
            $handler.UseCookies = $false
            $script:HataHttp = New-Object System.Net.Http.HttpClient($handler)
            $script:HataHttp.Timeout = [timespan]::FromSeconds(5)
        }
        $envelope = New-HataRaporu $Bolum $Kod
        $content = New-Object System.Net.Http.StringContent($envelope,[Text.Encoding]::UTF8,'application/x-sentry-envelope')
        $task = $script:HataHttp.PostAsync($script:HataEndpoint,$content)
        $script:HataSonGonderim[$anahtar] = Get-Date
        if ($Bekle) {
            $response = $task.GetAwaiter().GetResult()
            try { return [bool]$response.IsSuccessStatusCode } finally { $response.Dispose(); $content.Dispose() }
        }
        $script:HataIstekleri += $task
        return $true
    } catch { return $false }
}

function Get-SonBakimDurumu {
    $yol = Join-Path $script:Veri 'Durum.json'
    if (-not (Test-Path $yol)) { return $null }
    try { return (Get-Content $yol -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

function Get-SonBakimOzetMetni($SonBakim) {
    if (-not $SonBakim) { return 'Henüz bakım kaydı yok.' }
    $parcalar = New-Object 'System.Collections.Generic.List[string]'
    if ($SonBakim.Hata -gt 0) { $parcalar.Add("$($SonBakim.Hata) hata") }
    if ($SonBakim.Uyari -gt 0) { $parcalar.Add("$($SonBakim.Uyari) uyarı") }
    if ($SonBakim.BekleyenSayisi -gt 0) { $parcalar.Add("$($SonBakim.BekleyenSayisi) uygulama güncellemesi bulundu") }
    if ($parcalar.Count) { return ($parcalar.ToArray() -join ' · ') }
    if ($null -ne $SonBakim.Hata -and $null -ne $SonBakim.Uyari -and $null -ne $SonBakim.BekleyenSayisi) { return 'Bakımda bildirilen sorun yok.' }
    return 'Sonuç ayrıntıları bulunamadı.'
}

function Save-SonBakimDurumu($Sonuc) {
    $yol = Join-Path $script:Veri 'Durum.json'
    [pscustomobject]@{
        Tarih          = (Get-Date).ToString('o')
        Hata           = $Sonuc.Hata
        Uyari          = $Sonuc.Uyari
        BekleyenSayisi = $Sonuc.Bekleyen.Count
        Rapor          = $Sonuc.RaporYolu
    } | ConvertTo-Json | Set-Content -LiteralPath $yol -Encoding UTF8 -ErrorAction Stop
}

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

function Get-SistemOzeti {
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
        RamGB          = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
        RamKullanim    = $(if ($null -ne $os.FreePhysicalMemory -and $os.FreePhysicalMemory -ge 0 -and $os.FreePhysicalMemory -le $os.TotalVisibleMemorySize) { [math]::Round((1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize) * 100) } else { $null })
        EkranKartlari  = $ekranKartlari
        AcikGun        = $acik.Days
        AcikSaat       = $acik.Hours
        Diskler        = $diskler
        FizikselDisk   = $fiziksel
        DefenderAcik   = $defAcik
        DefenderModu   = $defModu
        DefenderImzaGun = $defImzaGun
        YenidenBaslat  = Test-YenidenBaslatmaBekliyor
        SonBakim       = Get-SonBakimDurumu
        Haftalik       = Get-HaftalikBakim
        Puan           = 100
        Oneriler       = @()
    }
    Set-SaglikPuani $ozet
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
    if ($o.DefenderAcik -eq $false) { $puan -= 25; $oneri.Add('Windows Defender gerçek zamanlı koruma kapalı.') }
    if ($o.DefenderImzaGun -gt 7) { $puan -= 5; $oneri.Add("Virüs tanımları $($o.DefenderImzaGun) gündür güncellenmemiş.") }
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

    $cpu = try { Get-CimInstance Win32_Processor -Property Name -ErrorAction Stop | Select-Object -First 1 } catch { $null }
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

# --- Uygulama güncellemeleri -----------------------------------------------------------
function Get-UygulamaGuncellemeleri {
    if (-not (Test-Winget)) { Uyari 'winget (Uygulama Yükleyicisi) bulunamadı. Microsoft Store''dan "Uygulama Yükleyicisi"ni kurun/güncelleyin.'; return @() }

    $ham = $null
    # Yöntem 1: Microsoft'un resmi winget PowerShell modülü
    try {
        if (-not (Get-Module -ListAvailable -Name Microsoft.WinGet.Client)) {
            throw 'İsteğe bağlı winget modülü mevcut değil'
        }
        Import-Module Microsoft.WinGet.Client -ErrorAction Stop
        $ham = @(Get-WinGetPackage -ErrorAction Stop | Where-Object { $_.IsUpdateAvailable } | ForEach-Object {
            [pscustomobject]@{ Id = "$($_.Id)"; Ad = "$($_.Name)"; Kurulu = "$($_.InstalledVersion)"; Yeni = "$(@($_.AvailableVersions)[0])"; Kaynak = "$($_.Source)" }
        })
    } catch {
        Bilgi "winget modülü kullanılamadı, yedek yöntemle taranıyor ($($_.Exception.Message))."
        $ham = @(Get-WingetTablosu)
    }

    $temel = Read-Liste 'TemelGuncellemeler.txt'
    $haric = Read-Liste 'HaricTutulanlar.txt'
    $sonuc = foreach ($p in $ham) {
        if (-not $p.Id -or (Test-Eslesme $p.Id $haric)) { continue }
        $tur = if (Test-Eslesme $p.Id $temel) { 'Temel' } else { 'Diğer' }
        $p | Add-Member -NotePropertyName Tur -NotePropertyValue $tur -PassThru
    }
    return @($sonuc | Sort-Object Tur, Ad)
}

# Yedek yöntem: "winget upgrade" tablosunu sütun başlıklarının konumuna göre okur
function Get-WingetTablosu {
    $satirlar = @(& winget.exe upgrade --accept-source-agreements --disable-interactivity 2>$null | ForEach-Object { "$_" })
    $kod = $LASTEXITCODE
    if ($kod -eq $script:WingetGuncelYok) { return @() }
    if ($kod -ne 0) { throw "winget taraması başarısız (kod $kod)." }
    # İlerleme göstergesi satırın başına \r ile yazılır; yalnızca son \r'den sonrası gerçek satırdır
    $satirlar = @($satirlar | ForEach-Object { $_.Substring($_.LastIndexOf("`r") + 1) })
    # Başlık, altında "-----" çizgisi olan satırdır (dilden bağımsız: Name/Id/Version/Available/Source)
    $no = -1
    for ($i = 0; $i -lt $satirlar.Count - 1; $i++) { if ($satirlar[$i + 1] -match '^-{10,}\s*$' -and $satirlar[$i].Trim()) { $no = $i; break } }
    if ($no -lt 0) { throw 'winget tarama sonucu doğrulanamadı.' }
    $sutun = @([regex]::Matches($satirlar[$no], '\S+') | ForEach-Object Index)
    if ($sutun.Count -lt 4) { throw 'winget tablo biçimi tanınmadı.' }
    $pAd, $pId, $pVer, $pAv = $sutun[0..3]; $pSrc = if ($sutun.Count -ge 5) { $sutun[4] } else { -1 }
    foreach ($s in $satirlar[($no + 2)..($satirlar.Count - 1)]) {
        if (-not $s.Trim()) { break }   # tablo boş satırda biter; sonrası özet ve "açık hedefleme gerekenler" bölümü
        if ($s.Length -le $pAv -or $s -match '^-+\s*$') { continue }
        $id = $s.Substring($pId, $pVer - $pId).Trim()
        if (-not $id -or $id.Contains(' ') -or $id.EndsWith([string][char]0x2026)) { continue }
        $yeni = if ($pSrc -gt 0 -and $s.Length -gt $pSrc) { $s.Substring($pAv, $pSrc - $pAv).Trim() } else { $s.Substring($pAv).Trim() }
        [pscustomobject]@{ Id = $id; Ad = $s.Substring($pAd, $pId - $pAd).Trim(); Kurulu = $s.Substring($pVer, $pAv - $pVer).Trim(); Yeni = $yeni; Kaynak = 'winget' }
    }
}

function Update-Uygulama {
    param([Parameter(Mandatory)][string]$Id, [string]$Ad = $Id)
    $engel = Get-BakimAdimiEngeli 'Uygulama' (Get-BakimDurumu)
    if ($engel) { Uyari "Uygulama güncellemesi ertelendi: $engel"; return $false }
    Bilgi "Güncelleniyor: $Ad"
    $kod = Invoke-Harici 'winget.exe' @('upgrade', '--id', $Id, '--exact', '--silent',
            '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if ($kod -eq 0) { Tamam "Güncellendi: $Ad"; return $true }
    if ($kod -eq $script:WingetGuncelYok) { Tamam "Zaten güncel: $Ad"; return $true }
    Uyari "Güncellenemedi: $Ad (kod $kod). Program açıksa kapatıp tekrar deneyin."
    return $false
}

function Invoke-UygulamaBakimi {
    Yaz 'ADIM' 'Uygulama güncellemeleri'
    # Store'un kendi taraması (Fotoğraflar, Hesap Makinesi gibi Windows uygulamaları)
    try {
        Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop |
            Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction Stop | Out-Null
        Tamam 'Microsoft Store güncelleme taraması başlatıldı.'
    } catch { Bilgi 'Store taraması başlatılamadı (Araçlar > Microsoft Store ile elle yapabilirsiniz).' }

    Bilgi 'Kurulu tüm uygulamalar taranıyor...'
    try {
        if (-not (Test-Winget)) { throw 'winget bulunamadı.' }
        $liste = @(Get-UygulamaGuncellemeleri)
    } catch {
        Uyari "Uygulama güncellemeleri doğrulanamadı: $($_.Exception.Message)"
        return
    }
    $temel = @($liste | Where-Object { $_.Tur -eq 'Temel' })
    $diger = @($liste | Where-Object { $_.Tur -ne 'Temel' })

    if ($temel.Count -eq 0) { Tamam 'Windows temel bileşenleri (Visual C++, .NET, WebView2...) güncel.' }
    else {
        Bilgi "$($temel.Count) Windows temel bileşeni güncelleniyor."
        foreach ($p in $temel) { [void](Update-Uygulama -Id $p.Id -Ad "$($p.Ad) $($p.Kurulu) → $($p.Yeni)") }
    }

    if ($diger.Count -eq 0) { Tamam 'Dışarıdan kurduğunuz uygulamaların hepsi güncel.' }
    else {
        foreach ($p in $diger) { Bilgi "Güncellemesi var: $($p.Ad)  $($p.Kurulu) → $($p.Yeni)"; $script:BekleyenUygulamalar.Add($p) }
        Bildir "$($diger.Count) uygulamanın yeni sürümü var (otomatik güncellenmedi; Uygulamalar sayfasından seçip güncelleyebilirsiniz)."
    }
}

# Registry and Store inventory only; do not query Win32_Product (it can repair MSI installations).
function ConvertTo-KuruluProgram($Kayit,[string]$Kapsam) {
    if (-not $Kayit.DisplayName -or $Kayit.SystemComponent -eq 1 -or $Kayit.ReleaseType -match 'Update|Hotfix|Security Update') { return }
    $boyut = $null
    try { if ($null -ne $Kayit.EstimatedSize -and [int64]$Kayit.EstimatedSize -gt 0) { $boyut = [int64]$Kayit.EstimatedSize * 1KB } } catch {}
    $tarih = [datetime]::MinValue
    $tarihMetni = if ([datetime]::TryParseExact("$($Kayit.InstallDate)",'yyyyMMdd',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$tarih)) { $tarih.ToString('dd.MM.yyyy') } else { 'Bilinmiyor' }
    $msi = $Kapsam -eq 'Bilgisayar' -and $Kayit.WindowsInstaller -eq 1 -and $Kayit.PSChildName -match '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$'
    $korunan = $Kayit.NoRemove -eq 1 -or (Test-Desenle "$($Kayit.DisplayName)" '^(Microsoft Visual C\+\+|Microsoft \.NET|Microsoft Windows|Windows Driver|Windows Software Development Kit|Microsoft Edge WebView2|Uptoday|Bakim Merkezi)') -or (Test-Desenle "$($Kayit.DisplayName)" '\b(driver|chipset|firmware|bluetooth|wireless|wi-?fi|wlan|ethernet|audio|graphics|touchpad|thunderbolt|management engine|serial io|rapid storage)\b') -or (Test-Desenle "$($Kayit.Publisher)" '^(Intel|Advanced Micro Devices|AMD|NVIDIA|Realtek|Qualcomm|MediaTek|Broadcom|Synaptics|ELAN|Dolby|Waves)\b')
    $yontem = if ($korunan) { 'Korunuyor' } elseif ($msi) { 'MSI' } else { 'Ayarlar' }
    [pscustomobject]@{Kimlik="$($Kayit.PSPath)";Ad="$($Kayit.DisplayName)";Surum="$($Kayit.DisplayVersion)";Yayinci="$($Kayit.Publisher)";Kapsam=$Kapsam;Tur=$(if ($msi) {'MSI'} else {'Masaüstü'});BoyutBayt=$boyut;Boyut=$(if($null -ne $boyut){('{0:N1} MB' -f ($boyut/1MB))}else{'Bilinmiyor'});Tarih=$tarihMetni;Yontem=$yontem;UrunKodu="$($Kayit.PSChildName)";Paket='';Pfn=''}
}

function Get-KuruluProgramlar {
    $liste = New-Object 'System.Collections.Generic.List[object]'
    $kismi=$false
    $kaynaklar=@(
        @{Yol='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Bilgisayar'},
        @{Yol='HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Bilgisayar'},
        @{Yol='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall';Kapsam='Kullanıcı'}
    )
    foreach ($k in $kaynaklar) {
        try {
            if (-not (Test-Path -LiteralPath $k.Yol -ErrorAction Stop)) { continue }
            foreach ($anahtar in Get-ChildItem -LiteralPath $k.Yol -ErrorAction Stop) {
                try {
                    $p=Get-ItemProperty -LiteralPath $anahtar.PSPath -ErrorAction Stop
                    $o=ConvertTo-KuruluProgram $p $k.Kapsam
                    if ($o) { $liste.Add($o) }
                } catch { $kismi=$true }
            }
        } catch { $kismi=$true }
    }
    try {
        foreach ($p in Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and -not $_.IsResourcePackage }) {
            $izinli= -not $p.NonRemovable -and ($script:GereksizListe | Where-Object { Test-Desen $p.Name $_[0] } | Select-Object -First 1)
            $yontem=if ($p.NonRemovable) {'Korunuyor'} elseif ($izinli) {'Store'} else {'Ayarlar'}
            $liste.Add([pscustomobject]@{Kimlik="Appx:$($p.PackageFullName)";Ad="$($p.Name)";Surum="$($p.Version)";Yayinci="$($p.Publisher)";Kapsam='Kullanıcı';Tur='Store';BoyutBayt=$null;Boyut='Bilinmiyor';Tarih='Bilinmiyor';Yontem=$yontem;UrunKodu='';Paket="$($p.PackageFullName)";Pfn="$($p.PackageFamilyName)"})
        }
    } catch { $kismi=$true }
    [pscustomobject]@{Liste=@($liste.ToArray() | Sort-Object Ad,Kimlik -Unique);Kismi=$kismi}
}

function Remove-KuruluProgram($Secim) {
    # Always resolve the selected identity again. Never execute registry uninstall strings.
    $envanter=Get-KuruluProgramlar
    $p=@($envanter.Liste | Where-Object { $_.Kimlik -eq $Secim.Kimlik -and $_.Ad -eq $Secim.Ad -and $_.Surum -eq $Secim.Surum })
    if ($p.Count -ne 1 -or $p[0].Yontem -notin 'MSI','Store') { return 'Dogrulanamadi' }
    $p=$p[0]
    if ($p.Yontem -eq 'MSI') {
        if ($p.Kapsam -ne 'Bilgisayar' -or $p.UrunKodu -notmatch '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$') { return 'Dogrulanamadi' }
        $kod=(Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') -ArgumentList @('/x',$p.UrunKodu,'/norestart') -Wait -PassThru -ErrorAction Stop).ExitCode
        if ($kod -eq 1602) { return 'Iptal' }
        if ($kod -notin 0,1605,3010) { return "Hata:$kod" }
        if ($kod -eq 3010) { $script:YenidenBaslatGerekli=$true }
    } else {
        if (-not (Remove-GereksizUygulama -Paket $p.Paket -Ad $p.Ad -Pfn $p.Pfn)) { return 'Hata' }
    }
    $son=Get-KuruluProgramlar
    if ($son.Kismi -or ($son.Liste | Where-Object Kimlik -eq $p.Kimlik)) { return 'Dogrulanamadi' }
    return 'Tamam'
}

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
    $kod = Invoke-Harici "$env:SystemRoot\System32\sfc.exe" @('/scannow')
    if ($kod -eq 0) { Bildir 'SFC tamamlandı. Onarım yapılıp yapılmadığını doğrulamak için CBS.log dosyasını inceleyin.' }
    else { Uyari "SFC bozuk dosya bulmuş olabilir (kod $kod). Ayrıntı: $env:SystemRoot\Logs\CBS\CBS.log" }
    }

    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        if (-not $mp.AMRunningMode -or "$($mp.AMRunningMode)" -eq 'Normal') {
            Bilgi 'Windows Defender virüs tanımları güncelleniyor...'
            Update-MpSignature -ErrorAction Stop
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
    $olaylar = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddDays(-7) } -ErrorAction SilentlyContinue)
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
    if ($liste.Count -gt 12) { Bildir "Açılışta $($liste.Count) program çalışıyor. Gereksizleri Ayarlar > Uygulamalar > Başlangıç'tan kapatabilirsiniz." }
}

# --- Temizlik ----------------------------------------------------------------------------
function Add-AtlananKayit($Liste, [string]$Oge, [string]$Neden) {
    if ($Liste.Count -lt 50) { $Liste.Add([pscustomobject]@{ Oge=$Oge; Neden=$Neden }) }
    elseif ($Liste.Count -eq 50) { $Liste.Add([pscustomobject]@{ Oge='Diğer öğeler'; Neden='Listede ilk 50 ayrıntı gösteriliyor.' }) }
}

function Get-AtlamaNedeni([System.Management.Automation.ErrorRecord]$Hata, [string]$Varsayilan) {
    $kod = $Hata.Exception.HResult -band 0xFFFF
    if ($kod -in 32,33) { return 'Dosya başka bir işlem tarafından kullanılıyor.' }
    switch ($Hata.CategoryInfo.Category) {
        'PermissionDenied' { return 'Erişim izni yok.' }
        'ObjectNotFound' { return 'Öğe artık bulunamıyor.' }
        'ResourceBusy' { return 'Öğe kullanımda.' }
    }
    return $Varsayilan
}

function Invoke-Temizlik {
    param([int]$RaporSaklamaGun = 60, [switch]$GeriDonusumBosalt)
    Yaz 'ADIM' 'Geçici dosya temizliği'
    $surucu = $env:SystemDrive.TrimEnd(':')
    $once = (Get-PSDrive $surucu).Free

    $klasorler = @((Join-Path $env:LOCALAPPDATA 'Temp'), "$env:SystemRoot\Temp")
    # Kurulum yarıdayken indirilen güncelleme dosyalarına dokunma
    if (Test-YenidenBaslatmaBekliyor) { Bilgi 'Windows güncellemesi yeniden başlatma beklediği için güncelleme indirmeleri temizlenmedi.' }
    else { Bilgi 'Windows Update indirme önbelleği Windows tarafından yönetilir; elle silinmedi.' }
    $atlanan = 0
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($k in $klasorler) {
        if (-not $k) { continue }
        try {
            $kok = Get-Item -LiteralPath $k -Force -ErrorAction Stop
            if (-not $kok.PSIsContainer -or ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            foreach ($dosya in @(Get-ChildItem -LiteralPath $kok.FullName -File -Force -ErrorAction Stop)) {
                if ($dosya.LastWriteTime -ge (Get-Date).AddDays(-2) -or ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
                try { Remove-Item -LiteralPath $dosya.FullName -Force -ErrorAction Stop }
                catch { $atlanan++; Add-AtlananKayit $atlananlar $dosya.FullName (Get-AtlamaNedeni $_ 'Dosya silinemedi.') }
            }
        } catch { $atlanan++; Add-AtlananKayit $atlananlar $k (Get-AtlamaNedeni $_ 'Klasör okunamadı.') }
    }
    if ($GeriDonusumBosalt) {
        try { Clear-RecycleBin -Force -ErrorAction Stop; Bilgi 'Geri dönüşüm kutusu boşaltıldı.' } catch { Uyari "Geri dönüşüm kutusu boşaltılamadı: $($_.Exception.Message)" }
    }

    $engel = Get-BakimAdimiEngeli 'BilesenTemizligi' (Get-BakimDurumu)
    if ($engel) { Uyari "Bileşen deposu temizliği ertelendi: $engel" } else {
    Bilgi 'Windows bileşen deposu temizleniyor (eski güncelleme kalıntıları)...'
    Bilgi 'Bileşen deposu temizlik öncesi analiz ediliyor...'
    $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
    if ($analiz -ne 0) { Uyari "Bileşen deposu analizi tamamlanamadı (kod $analiz)." }
    $kod = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/StartComponentCleanup') -Sessiz
    if ($kod -eq 3010) { $script:YenidenBaslatGerekli = $true }
    elseif ($kod -ne 0) { Uyari "Bileşen deposu temizliği tamamlanamadı (kod $kod)." }
    if ($kod -eq 0) {
        Bilgi 'Bileşen deposu temizlik sonrası analiz ediliyor...'
        $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
        if ($analiz -ne 0) { Uyari "Temizlik sonrası analiz tamamlanamadı (kod $analiz)." }
    }
    }
    if ($atlanan -gt 0) { Uyari "$atlanan geçici dosya veya klasör atlandı." }

    $raporKlasoru = Get-Item -LiteralPath (Get-RaporKlasoru) -Force -ErrorAction SilentlyContinue
    # Rapor klasörü bir bağlantıya (junction) çevrilmişse başka bir yerdeki dosyaları silmeyelim
    if ($RaporSaklamaGun -gt 0 -and $raporKlasoru -and -not ($raporKlasoru.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Get-ChildItem -LiteralPath $raporKlasoru.FullName -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$RaporSaklamaGun) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $kazanc = [math]::Max(0, [math]::Round(((Get-PSDrive $surucu).Free - $once) / 1MB))
    $script:BakimAcilanMB = $kazanc
    $script:BakimAtlananlar = $atlananlar.ToArray()
    Tamam "Temizlik tamamlandı, yaklaşık $kazanc MB yer açıldı."
}

# =====================================================================================
#  Tam bakım akışı
# =====================================================================================
function Invoke-BakimAdimlari {
    # GeriDonusumBosalt yalnızca arayüzden, kullanıcı işaretlerse verilir; otomatik bakım kutuyu hiç boşaltmaz.
    param([string[]]$Adimlar = (Get-VarsayilanAdimlar), [int]$RaporSaklamaGun = 60, [switch]$GeriDonusumBosalt)

    $script:Ozet.Clear(); $script:BekleyenUygulamalar.Clear(); $script:YenidenBaslatGerekli = $false
    $script:BakimKurulanWindows = $null
    $script:BakimAcilanMB = $null
    $script:BakimAtlananlar = @()
    $adlar = @{ GeriYukleme = 'Geri yükleme noktası'; WindowsUpdate = 'Windows Update'; Surucu = 'Sürücüler';
                Uygulama = 'Uygulamalar'; Saglik = 'Sağlık kontrolü'; Temizlik = 'Temizlik' }
    $sira = @(Get-VarsayilanAdimlar | Where-Object { $Adimlar -contains $_ })
    if (-not $sira.Count) { throw 'Geçerli bir bakım adımı seçilmedi.' }
    $baslangic = Get-Date

    for ($i = 0; $i -lt $sira.Count; $i++) {
        $once = $script:Ozet.Count
        Yaz 'ILERLEME' "Adım $($i + 1)/$($sira.Count): $($adlar[$sira[$i]])" ([math]::Round($i / $sira.Count * 100))
        $engel = $null
        if ($sira[$i] -in 'WindowsUpdate','Uygulama','GeriYukleme') { $engel = Get-BakimAdimiEngeli $sira[$i] (Get-BakimDurumu) }
        try {
            if ($engel) { Uyari "$($adlar[$sira[$i]]) ertelendi: $engel" } else {
            switch ($sira[$i]) {
                'GeriYukleme'   { Invoke-GeriYuklemeNoktasi }
                'WindowsUpdate' { Invoke-WindowsUpdate }
                'Surucu'        { Invoke-SurucuKontrolu }
                'Uygulama'      { Invoke-UygulamaBakimi }
                'Saglik'        { Invoke-SaglikKontrolu }
                'Temizlik'      { Invoke-Temizlik -RaporSaklamaGun $RaporSaklamaGun -GeriDonusumBosalt:$GeriDonusumBosalt }
            }
            }
        } catch {
            [void](Send-HataRaporu -Bolum $sira[$i] -Kod $_.Exception.HResult)
            Hata "$($adlar[$sira[$i]]) adımında beklenmeyen hata: $($_.Exception.Message)"
        }
        $adimSonuc = @($script:Ozet.ToArray() | Select-Object -Skip $once)
        $durum = if ($engel) { 'Ertelendi' }
                 elseif ($adimSonuc | Where-Object Tur -eq 'HATA') { 'Hata bildirildi' }
                 elseif ($adimSonuc | Where-Object Tur -eq 'UYARI') { 'Uyarıyla tamamlandı' }
                 else { 'Tamamlandı' }
        Yaz 'ADIMSONUC' "$($adlar[$sira[$i]]): $durum"
        Yaz 'ILERLEME' "$($i + 1)/$($sira.Count) adım tamamlandı" ([math]::Round(($i + 1) / $sira.Count * 100))
    }
    Yaz 'ILERLEME' 'Rapor hazırlanıyor...' -1

    $sure = (Get-Date) - $baslangic
    $sonuc = [pscustomobject]@{
        # PS 5.1 hatası: @($List[object]) her yerde "Bağımsız değişken türleri eşleşmiyor" fırlatır; her zaman .ToArray() kullan
        Ozet          = $script:Ozet.ToArray()
        Adimlar       = $sira
        Bekleyen      = $script:BekleyenUygulamalar.ToArray()
        KurulanWindows = $script:BakimKurulanWindows
        AcilanMB       = $script:BakimAcilanMB
        Atlananlar     = $script:BakimAtlananlar
        Hata          = @($script:Ozet | Where-Object { $_.Tur -eq 'HATA' }).Count
        Uyari         = @($script:Ozet | Where-Object { $_.Tur -eq 'UYARI' }).Count
        YenidenBaslat = $script:YenidenBaslatGerekli
        Sure          = ('{0} dk {1} sn' -f [int][math]::Floor($sure.TotalMinutes), $sure.Seconds)
        RaporYolu     = $null
    }
    try { $sonuc.RaporYolu = Write-BakimRaporu -Sonuc $sonuc } catch { [void](Send-HataRaporu -Bolum Rapor -Kod $_.Exception.HResult); Uyari "Rapor yazılamadı: $($_.Exception.Message)" }
    $sonuc.Uyari = @($script:Ozet.ToArray() | Where-Object Tur -eq 'UYARI').Count
    $sonuc.Ozet = $script:Ozet.ToArray()
    try { Save-SonBakimDurumu $sonuc } catch { Uyari "Son bakım durumu kaydedilemedi: $($_.Exception.Message)" }
    $sonuc.Uyari = @($script:Ozet.ToArray() | Where-Object Tur -eq 'UYARI').Count
    $sonuc.Ozet = $script:Ozet.ToArray()
    [void](Send-BakimOzeti $sonuc)
    Yaz 'ILERLEME' 'Bakım tamamlandı' 100
    return $sonuc
}

# =====================================================================================
#  HTML rapor
# =====================================================================================
function ConvertTo-Html2([string]$Metin) { [System.Net.WebUtility]::HtmlEncode($Metin) }

function Write-BakimRaporu {
    param($Sonuc)
    $yol = Join-Path (Get-RaporKlasoru) "Rapor_$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss').html"
    $renk   = @{ OK = '#16a34a'; UYARI = '#d97706'; HATA = '#dc2626'; NOT = '#7c3aed' }
    $etiket = @{ OK = 'Tamam'; UYARI = 'Uyarı'; HATA = 'Hata'; NOT = 'Bilgi' }

    if ($Sonuc.Hata)      { $genel = "<span style='color:#dc2626'>Dikkat gerektiren $($Sonuc.Hata) sorun var</span>" }
    elseif ($Sonuc.Uyari) { $genel = "<span style='color:#d97706'>Genel olarak iyi, $($Sonuc.Uyari) uyarı var</span>" }
    else                  { $genel = "<span style='color:#16a34a'>Seçilen bakım adımlarında sorun bildirilmedi</span>" }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append(@"
<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge"><title>Bakım Raporu - $(ConvertTo-Html2 $env:COMPUTERNAME)</title>
<style>
body{font-family:'Segoe UI',sans-serif;background:#f3f4f6;color:#111827;margin:0;padding:32px}
.kutu{max-width:980px;margin:0 auto 18px;background:#fff;border-radius:12px;padding:22px 28px;border:1px solid #e5e7eb}
h1{margin:0 0 4px;font-size:24px}h2{font-size:17px;margin:0 0 12px}.alt{color:#6b7280}
table{border-collapse:collapse;width:100%}td,th{text-align:left;padding:8px 10px;border-bottom:1px solid #f1f5f9;font-size:14px;vertical-align:top}
th{color:#6b7280;font-weight:600}.rozet{display:inline-block;min-width:54px;text-align:center;color:#fff;border-radius:6px;padding:2px 6px;font-size:12px}
code{background:#f1f5f9;padding:2px 6px;border-radius:4px;font-size:13px}
</style></head><body>
<div class="kutu"><h1>Uptoday Bakım Raporu</h1>
<div class="alt">$(ConvertTo-Html2 $env:COMPUTERNAME) &middot; $(Get-Date -Format 'dd.MM.yyyy HH:mm') &middot; süre: $($Sonuc.Sure)</div>
<h2 style="margin-top:14px">$genel</h2></div>
<div class="kutu"><h2>Sonuçlar</h2><table>
"@)
    foreach ($s in $Sonuc.Ozet) {
        [void]$sb.Append("<tr><td style='width:72px'><span class='rozet' style='background:$($renk[$s.Tur])'>$($etiket[$s.Tur])</span></td><td>$(ConvertTo-Html2 $s.Metin)</td></tr>")
    }
    [void]$sb.Append('</table></div>')

    if ($Sonuc.Atlananlar.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Atlananlar</h2><table><tr><th>Öğe</th><th>Neden</th></tr>")
        foreach ($oge in $Sonuc.Atlananlar) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $oge.Oge)</td><td>$(ConvertTo-Html2 $oge.Neden)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }

    if ($Sonuc.Bekleyen.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Güncellemesi olan uygulamalar (otomatik güncellenmedi)</h2><p class='alt'>Uptoday &gt; Uygulamalar sayfasından seçip güncelleyebilirsiniz.</p>")
        [void]$sb.Append('<table><tr><th>Uygulama</th><th>Kurulu</th><th>Yeni</th><th>Id</th></tr>')
        foreach ($p in ($Sonuc.Bekleyen | Sort-Object Ad)) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $p.Ad)</td><td>$(ConvertTo-Html2 $p.Kurulu)</td><td><b>$(ConvertTo-Html2 $p.Yeni)</b></td><td><code>$(ConvertTo-Html2 $p.Id)</code></td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    if ($script:BaslangicProgramlari.Count) {
        [void]$sb.Append("<div class='kutu'><h2>Açılışta çalışan programlar ($($script:BaslangicProgramlari.Count))</h2><table>")
        foreach ($p in $script:BaslangicProgramlari) {
            [void]$sb.Append("<tr><td>$(ConvertTo-Html2 $p.Ad)</td><td class='alt' style='font-size:12px'>$(ConvertTo-Html2 $p.Komut)</td></tr>")
        }
        [void]$sb.Append('</table></div>')
    }
    [void]$sb.Append("<div class='kutu alt' style='font-size:12px'>Uptoday $script:Surum</div></body></html>")
    [System.IO.File]::WriteAllText($yol, $sb.ToString(), (New-Object System.Text.UTF8Encoding $true))
    return $yol
}

function Get-RaporListesi {
    @(Get-ChildItem (Get-RaporKlasoru) -Filter 'Rapor_*.html' -File -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending | ForEach-Object {
        [pscustomobject]@{ Tarih = $_.LastWriteTime.ToString('dd.MM.yyyy HH:mm'); Dosya = $_.Name; Yol = $_.FullName; BoyutKB = [math]::Round($_.Length / 1KB) }
    })
}

# =====================================================================================
#  Araçlar
# =====================================================================================
# Windows'un ve yaygın programların ortak klasörleri: ad eşleşse bile asla "kalıntı" sayılmaz.
$script:KorunanKlasorler = @('Microsoft*', 'Windows*', 'Packages', 'Programs', 'Common Files', 'Internet Explorer',
    'Reference Assemblies', 'dotnet', 'Package Cache', 'SoftwareDistribution', 'USOShared', 'USOPrivate', 'regid.*',
    'ModifiableWindowsApps', 'Google', 'Mozilla', 'Temp', 'Comms', 'ConnectedDevicesPlatform', 'Intel', 'NVIDIA*', 'AMD',
    'Realtek', 'Package*', 'ssh', 'Ssh', 'chocolatey', 'Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos')

function Get-KurulumKlasorleri {
    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    # Kurulum klasörleri + program adları (adı eşleşen veri klasörleri de korunur).
    # MSI kayıtlarında InstallLocation çoğu zaman boştur; simge ve kaldırıcı yolunun klasörü de alınır.
    @(Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue | ForEach-Object {
        "$($_.InstallLocation)".Trim('"', ' ').TrimEnd('\'); "$($_.DisplayName)".Trim()
        foreach ($yol in "$($_.DisplayIcon)", "$($_.UninstallString)") {
            if ($yol -match '^\s*"?([A-Za-z]:\\[^"]*?\.exe)') { Split-Path $Matches[1] -Parent }
        }
    } | Where-Object { $_ -and $_ -notmatch '^[A-Za-z]:\\Windows(\\|$)' } | Sort-Object -Unique)
}

function ConvertTo-SadeAd([string]$Metin) { ($Metin -replace '[^\p{L}\p{Nd}]', '') }

# Neden silinemeyeceğini döndürür; silinebilirse $null.
function Get-KlasorKorumaNedeni {
    param([Parameter(Mandatory)][string]$Yol, $KurulumKlasorleri = $null)
    $ad = Split-Path $Yol -Leaf
    foreach ($d in $script:KorunanKlasorler) { if (Test-Desen $ad $d) { return 'Windows veya yaygın programların ortak klasörü' } }
    $oge = Get-Item -LiteralPath $Yol -Force -ErrorAction SilentlyContinue
    if ($oge -and ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return 'Bağlantı (junction) klasörü' }
    if ($null -eq $KurulumKlasorleri) { $KurulumKlasorleri = Get-KurulumKlasorleri }
    $tam = $Yol.TrimEnd('\')
    if ($script:Veri -and $tam -ieq $script:Veri.TrimEnd('\')) { return 'Uptoday''in kendi ayar klasörü' }
    $sade = ConvertTo-SadeAd $ad
    foreach ($k in $KurulumKlasorleri) {
        if ($k -ieq $tam -or $k.StartsWith("$tam\", [StringComparison]::OrdinalIgnoreCase) -or ($k -match '^[A-Za-z]:\\' -and $tam.StartsWith($k.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))) { return 'Kurulu bir program bu klasörü kullanıyor' }
        if ($k.Contains('\')) { continue }
        # "nodejs" klasörü ile "Node.js" programı gibi noktalama/boşluk farklarını yok say, iki yönde karşılaştır
        $kSade = ConvertTo-SadeAd $k
        if (($sade.Length -ge 4 -and $kSade.StartsWith($sade, [StringComparison]::OrdinalIgnoreCase)) -or
            ($kSade.Length -ge 4 -and $sade.StartsWith($kSade, [StringComparison]::OrdinalIgnoreCase))) { return "Program hâlâ kurulu ($k); önce programı kaldırın" }
    }
    # Program Files altında çalıştırılabilir dosya varsa büyük olasılıkla kurulu bir programdır
    foreach ($pf in $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs") {
        if ($pf -and $tam.StartsWith("$($pf.TrimEnd('\'))\", [StringComparison]::OrdinalIgnoreCase)) {
            $ozet = Get-KalintiKlasorOzeti -Yol $tam -AzamiOge 200000
            if ($ozet.Eksik) { return 'Program klasörü tam doğrulanamadı' }
            if ($ozet.ExeVar) { return 'Çalışan program dosyaları (.exe) içeriyor; programı Ayarlar > Uygulamalar''dan kaldırın' }
        }
    }
    return $null
}

function Find-ProgramKalinti {
    param([Parameter(Mandatory)][string]$Aranan)
    $aranan = $Aranan.Trim()
    # Joker karakterler (* ? [ ]) -Filter'da her klasörü eşleştirip silinebilir gösterirdi; en az 3 harf/rakam şart
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { return @() }
    $desen = "*$aranan*"
    $sonuc = New-Object System.Collections.Generic.List[object]

    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.DisplayName $aranan } |
        Sort-Object DisplayName -Unique | ForEach-Object {
            $sonuc.Add([pscustomobject]@{ Tur = 'Program'; Ad = $_.DisplayName; Bilgi = "$($_.DisplayVersion) $($_.Publisher)".Trim(); Konum = "$($_.InstallLocation)" })
        }
    Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.Name $aranan } | ForEach-Object {
        $sonuc.Add([pscustomobject]@{ Tur = 'Store'; Ad = $_.Name; Bilgi = "$($_.Version)"; Konum = "$($_.InstallLocation)" })
    }
    $kurulum = Get-KurulumKlasorleri
    $yerler = @($env:APPDATA, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)})
    foreach ($y in $yerler) {
        if (-not $y -or -not (Test-Path $y)) { continue }
        Get-ChildItem $y -Directory -Filter $desen -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $neden = Get-KlasorKorumaNedeni -Yol $_.FullName -KurulumKlasorleri $kurulum
            if ($neden) {
                $sonuc.Add([pscustomobject]@{ Tur = 'Korunuyor'; Ad = $_.Name; Bilgi = $neden; Konum = $_.FullName })
            } else {
                $ozet = Get-KalintiKlasorOzeti -Yol $_.FullName -AzamiOge 200000
                if ($ozet.Eksik) { $sonuc.Add([pscustomobject]@{ Tur = 'Korunuyor'; Ad = $_.Name; Bilgi = 'İçerik tam doğrulanamadı; otomatik silinemez'; Konum = $_.FullName }) }
                else { $sonuc.Add([pscustomobject]@{ Tur = 'Klasör'; Ad = $_.Name; Bilgi = ('{0:N1} MB' -f ($ozet.Bayt / 1MB)); Konum = $_.FullName }) }
            }
        }
    }
    return $sonuc.ToArray()
}

# Sinirli, salt okunur inceleme: alt klasor baglantilarini ve cevrimdisi dosyalari takip etmez.
function Get-KalintiKlasorOzeti {
    param([Parameter(Mandatory)][string]$Yol, [int]$AzamiOge = 5000)
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $kuyruk.Enqueue($Yol)
    $boyut = [int64]0; $adet = 0; $son = [datetime]::MinValue; $eksik = $false; $exeVar = $false
    while ($kuyruk.Count -gt 0) {
        $dizin = $kuyruk.Dequeue()
        try {
            $klasor = Get-Item -LiteralPath $dizin -Force -ErrorAction Stop
            if ($klasor.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { $eksik = $true; continue }
            if ($klasor.LastWriteTime -gt $son) { $son = $klasor.LastWriteTime }
            foreach ($oge in Get-ChildItem -LiteralPath $dizin -Force -ErrorAction Stop) {
                if (++$adet -gt $AzamiOge) { $eksik = $true; $kuyruk.Clear(); break }
                if ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { $eksik = $true; continue }
                if ($oge.LastWriteTime -gt $son) { $son = $oge.LastWriteTime }
                if ($oge.PSIsContainer) { $kuyruk.Enqueue($oge.FullName) }
                else { $boyut += $oge.Length; if ($oge.Extension -ieq '.exe') { $exeVar = $true } }
            }
        } catch { $eksik = $true }
    }
    [pscustomobject]@{ Bayt = $boyut; SonDegisiklik = $son; Eksik = $eksik; Oge = $adet; ExeVar = $exeVar }
}

function Find-GelismisKalinti {
    param([ValidateRange(30,3650)][int]$Gun = 90)
    $esik = (Get-Date).AddDays(-$Gun)
    $kurulum = @(Get-KurulumKlasorleri)
    $baglantilar = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Get-ProgramYolu $_.PathName })
    $baglantilar += @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object ExecutablePath)
    $baglantilar += @(Get-BaslangicProgramlari | ForEach-Object Dosya)
    $baglantilar += @(Get-AppxPackage -ErrorAction Stop | ForEach-Object { $_.InstallLocation; $_.Name; $_.PackageFamilyName })
    $korunacak = @($kurulum + $baglantilar | Where-Object { $_ } | Sort-Object -Unique)
    $kokler = @($env:APPDATA, $env:LOCALAPPDATA, $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs") | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Sort-Object -Unique
    $sonuclar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($kok in $kokler) {
        $ust = Get-Item -LiteralPath $kok -Force -ErrorAction Stop
        if ($ust.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $kok -Directory -Force -ErrorAction Stop) {
            if ($d.LastWriteTime -gt $esik -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
            if (Test-Desenle $d.Name '^(Apple|OneDrive|Dropbox|Google|Mozilla|iCloud|Adobe|Steam|Epic|Riot|NVIDIA|AMD|Intel|Microsoft|Windows|BakimMerkezi|Uptoday|OpenAI|ASUS|ASUSTeK|Armoury|ROG|MSI|Micro-Star|Realtek|Dell|Lenovo|HP|Hewlett)') { continue }
            if (Get-KlasorKorumaNedeni -Yol $d.FullName -KurulumKlasorleri $korunacak) { continue }
            $tam = $d.FullName.TrimEnd('\')
            if ($korunacak | Where-Object { $_ -match '^[A-Za-z]:\\' -and ($tam.StartsWith($_.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -or $_.StartsWith($tam + '\', [StringComparison]::OrdinalIgnoreCase)) } | Select-Object -First 1) { continue }
            $o = Get-KalintiKlasorOzeti -Yol $tam
            # Eksik taramadan veya son degisikligi okunamayan klasorden sonuc cikarma.
            if ($o.Eksik -or $o.SonDegisiklik -eq [datetime]::MinValue -or $o.SonDegisiklik -gt $esik) { continue }
            $sonuclar.Add([pscustomobject]@{
                Tur = 'İnceleme adayı'; Ad = $d.Name; Konum = $tam; Bayt = $o.Bayt
                Bilgi = ('{0:N1} MB | son değişiklik: {1:dd.MM.yyyy} | bilinen kurulum/çalışan süreç bağlantısı bulunamadı; kesin kalıntı değildir' -f ($o.Bayt / 1MB), $o.SonDegisiklik)
            })
        }
    }
    # Store data: only report folders with no matching installed package; never delete them.
    $paketKoku = Join-Path $env:LOCALAPPDATA 'Packages'
    if (Test-Path -LiteralPath $paketKoku -PathType Container) {
        $paketKlasoru = Get-Item -LiteralPath $paketKoku -Force -ErrorAction Stop
        if (-not ($paketKlasoru.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) {
            $aileler = @(Get-AppxPackage -ErrorAction Stop | ForEach-Object PackageFamilyName)
            if ($aileler.Count) {
                foreach ($d in Get-ChildItem -LiteralPath $paketKoku -Directory -Force -ErrorAction Stop) {
                    if ($d.Name -in $aileler -or $d.LastWriteTime -gt $esik -or (Test-Desenle $d.Name '^(Microsoft|Windows|Apple|ASUS|MSI|Intel|AMD|NVIDIA|Realtek)') -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
                    $o = Get-KalintiKlasorOzeti -Yol $d.FullName
                    if (-not $o.Eksik -and $o.SonDegisiklik -ne [datetime]::MinValue -and $o.SonDegisiklik -le $esik) {
                        $sonuclar.Add([pscustomobject]@{ Tur='İnceleme adayı'; Ad=$d.Name; Konum=$d.FullName; Bayt=$o.Bayt; Bilgi=('Store veri klasörü | {0:N1} MB | eşleşen kullanıcı paketi yok; silinmez' -f ($o.Bayt/1MB)) })
                    }
                }
            }
        }
    }
    return @($sonuclar.ToArray() | Sort-Object Bayt -Descending)
}

# Inspect only explicitly named cache/log roots. Report size and completeness, never infer removability.
function Get-GelismisDiskIncelemesi {
    $yerler = @(
        @{Ad='Kullanıcı geçici dosyaları'; Yol=(Join-Path $env:LOCALAPPDATA 'Temp')},
        @{Ad='Windows geçici dosyaları'; Yol=(Join-Path $env:SystemRoot 'Temp')},
        @{Ad='NVIDIA çıkarılmış kurulum dosyaları'; Yol=(Join-Path "$env:SystemDrive\" 'NVIDIA')},
        @{Ad='NVIDIA indirme önbelleği'; Yol=(Join-Path $env:ProgramData 'NVIDIA Corporation\Downloader')},
        @{Ad='iCloud günlükleri'; Yol=(Join-Path $env:LOCALAPPDATA 'Apple Inc\iCloud\Logs')},
        @{Ad='Apple günlükleri'; Yol=(Join-Path $env:APPDATA 'Apple Computer\Logs')}
    )
    foreach ($yer in $yerler) {
        if (-not (Test-Path -LiteralPath $yer.Yol -PathType Container)) { continue }
        $o = Get-KalintiKlasorOzeti -Yol $yer.Yol -AzamiOge 20000
        [pscustomobject]@{Tur='İnceleme';Ad=$yer.Ad;Konum=$yer.Yol;Bilgi=('{0:N1} MB{1} | otomatik silinmez' -f ($o.Bayt/1MB),$(if ($o.Eksik) {' (kısmi)'} else {''}))}
    }
    $temp = Join-Path $env:LOCALAPPDATA 'Temp'
    $k = Get-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    if ($k -and -not ($k.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) {
        foreach ($d in Get-ChildItem -LiteralPath $temp -Directory -Filter 'RarSFX*' -Force -ErrorAction SilentlyContinue) {
            if ($d.LastWriteTime -gt (Get-Date).AddDays(-7) -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
            $o = Get-KalintiKlasorOzeti -Yol $d.FullName
            [pscustomobject]@{Tur='İnceleme';Ad=$d.Name;Konum=$d.FullName;Bilgi=('Eski RarSFX kurulum klasörü | {0:N1} MB{1}' -f ($o.Bayt/1MB),$(if ($o.Eksik) {' (kısmi)'} else {''}))}
        }
    }
}

# Advanced cleanup: a deliberately narrow, explicit file-only allowlist.
function Get-TemizlikKokleri {
    if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Temp' }
    if ($env:SystemRoot) { Join-Path $env:SystemRoot 'Temp' }
}

function Test-TemizlikYolu([string]$Yol) {
    try {
        $tam = [IO.Path]::GetFullPath($Yol)
        if ($tam -notmatch '^[A-Za-z]:\\' -or $tam.Substring(2).Contains(':')) { return $false }
        $kok = @(Get-TemizlikKokleri | Where-Object { $tam.StartsWith(([IO.Path]::GetFullPath($_).TrimEnd('\') + '\'),[StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
        if (-not $kok) { return $false }
        $dizin = [IO.Path]::GetDirectoryName($tam)
        while ($dizin) {
            $oge = Get-Item -LiteralPath $dizin -Force -ErrorAction Stop
            if (-not $oge.PSIsContainer -or ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { return $false }
            $dizin = [IO.Path]::GetDirectoryName($dizin)
        }
        return $true
    } catch { return $false }
}

function Get-TemizlikDosya([string]$Yol, $Beklenen = $null, [ref]$AtlamaNedeni) {
    if (-not (Test-TemizlikYolu $Yol)) {
        if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Konum güvenli temizlik kapsamına uygun bulunmadı.' }
        return
    }
    try {
        $f = Get-Item -LiteralPath $Yol -Force -ErrorAction Stop
        $yasak = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReadOnly
        if ($f.PSIsContainer -or ($f.Attributes -band $yasak) -or $f.Extension -notin '.tmp','.temp') {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya türü veya öznitelikleri temizliğe uygun değil.' }
            return
        }
        if ($Beklenen -and ($f.Length -ne $Beklenen.Bayt -or $f.LastWriteTimeUtc.Ticks -ne $Beklenen.SonYazma -or $f.CreationTimeUtc.Ticks -ne $Beklenen.Olusturma)) {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya taramadan sonra değişti.' }
            return
        }
        if ($f.LastWriteTimeUtc -gt [datetime]::UtcNow.AddDays(-7)) {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya yakın zamanda değiştirildi.' }
            return
        }
        [pscustomobject]@{ Konum=$f.FullName; Ad=$f.Name; Bayt=[int64]$f.Length; SonYazma=$f.LastWriteTimeUtc.Ticks; Olusturma=$f.CreationTimeUtc.Ticks; Boyut=('{0:N2} MB' -f ($f.Length/1MB)) }
    } catch {
        if ($AtlamaNedeni) { $AtlamaNedeni.Value = Get-AtlamaNedeni $_ 'Dosya okunamadı.' }
    }
}

function Find-TemizlikDosyalari {
    $liste = New-Object 'System.Collections.Generic.List[object]'
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    $sinir = $false; $sayac = 0
    foreach ($kok in @(Get-TemizlikKokleri)) {
        try {
            $oge = Get-Item -LiteralPath $kok -Force -ErrorAction Stop
            if ($oge.PSIsContainer) { $kuyruk.Enqueue($kok) }
            else { Add-AtlananKayit $atlananlar $kok 'Bu konum klasör değil.' }
        } catch {
            if ($_.CategoryInfo.Category -ne 'ObjectNotFound') { Add-AtlananKayit $atlananlar $kok (Get-AtlamaNedeni $_ 'Klasör okunamadı.') }
        }
    }
    while ($kuyruk.Count -gt 0 -and $liste.Count -lt 1000) {
        $dizin = $kuyruk.Dequeue()
        # Validate all ancestors, including the root, before enumerating.
        if (-not (Test-TemizlikYolu (Join-Path $dizin 'Kontrol.tmp'))) {
            Add-AtlananKayit $atlananlar $dizin 'Konum güvenli tarama kapsamına uygun bulunmadı.'
            continue
        }
        try {
            foreach ($oge in Get-ChildItem -LiteralPath $dizin -Force -ErrorAction Stop) {
                if (++$sayac -gt 20000 -or $liste.Count -ge 1000) { $sinir=$true; $kuyruk.Clear(); break }
                if ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { continue }
                if ($oge.PSIsContainer) { $kuyruk.Enqueue($oge.FullName); continue }
                if ($oge.Extension -notin '.tmp','.temp' -or $oge.LastWriteTimeUtc -gt [datetime]::UtcNow.AddDays(-7)) { continue }
                $neden = 'Dosyanın temizliğe uygunluğu doğrulanamadı.'
                $aday = Get-TemizlikDosya $oge.FullName -AtlamaNedeni ([ref]$neden)
                if ($aday) { $liste.Add($aday) }
                else { Add-AtlananKayit $atlananlar $oge.FullName $neden }
            }
        } catch { Add-AtlananKayit $atlananlar $dizin (Get-AtlamaNedeni $_ 'Klasör listelenemedi.') }
    }
    if ($sinir -or $kuyruk.Count -gt 0) { Add-AtlananKayit $atlananlar 'Tarama sınırı' 'İncelenecek başka öğeler var. Tarama sınırına ulaşıldı.' }
    [pscustomobject]@{ Dosyalar=$liste.ToArray(); Kismi=($atlananlar.Count -gt 0); Atlananlar=$atlananlar.ToArray() }
}

function Remove-TemizlikDosyalari {
    param([Parameter(Mandatory)]$Secilen)
    # Delete by a locked handle, not by a path that can change after validation.
    if (-not ('Uptoday.SafeTempFile' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace Uptoday {
    public static class SafeTempFile {
        [StructLayout(LayoutKind.Sequential)]
        struct Info {
            public uint Attributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME Creation, Access, Write;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }
        [StructLayout(LayoutKind.Sequential)]
        struct Disposition { public byte DeleteFile; }
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern uint GetFinalPathNameByHandle(SafeFileHandle handle, StringBuilder path, uint length, uint flags);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool GetFileInformationByHandle(SafeFileHandle handle, out Info info);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool SetFileInformationByHandle(SafeFileHandle handle, int infoClass, ref Disposition disposition, uint size);
        static long Ticks(System.Runtime.InteropServices.ComTypes.FILETIME t) {
            return DateTime.FromFileTimeUtc(((long)t.dwHighDateTime << 32) | (uint)t.dwLowDateTime).Ticks;
        }
        public static bool Remove(string path, long bytes, long write, long creation) {
            using (SafeFileHandle h = CreateFile(path, 0x10080, 0, IntPtr.Zero, 3, 0x00200000, IntPtr.Zero)) {
                if (h.IsInvalid) return false;
                StringBuilder resolved = new StringBuilder(32768);
                uint n = GetFinalPathNameByHandle(h, resolved, (uint)resolved.Capacity, 0);
                if (n == 0 || n >= resolved.Capacity) return false;
                string real = resolved.ToString();
                if (!real.StartsWith(@"\\?\", StringComparison.Ordinal)) return false;
                if (!String.Equals(real.Substring(4), Path.GetFullPath(path), StringComparison.OrdinalIgnoreCase)) return false;
                Info i;
                if (!GetFileInformationByHandle(h, out i)) return false;
                const uint forbidden = 0x1 | 0x4 | 0x10 | 0x400 | 0x1000;
                if ((i.Attributes & forbidden) != 0 || i.Links != 1 || (((long)i.SizeHigh << 32) | i.SizeLow) != bytes || Ticks(i.Write) != write || Ticks(i.Creation) != creation) return false;
                Disposition d = new Disposition { DeleteFile=1 };
                return SetFileInformationByHandle(h, 4, ref d, (uint)Marshal.SizeOf(typeof(Disposition)));
            }
        }
    }
}
'@
    }
    $silinen=0; $atlanan=0; $bayt=[int64]0
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($kayit in @($Secilen | Select-Object -First 1000)) {
        $neden = 'Dosyanın uygunluğu doğrulanamadı.'
        $f = Get-TemizlikDosya $kayit.Konum -Beklenen $kayit -AtlamaNedeni ([ref]$neden)
        if (-not $f) { $atlanan++; Add-AtlananKayit $atlananlar $kayit.Konum $neden; continue }
        try {
            if (-not [Uptoday.SafeTempFile]::Remove($f.Konum,$f.Bayt,$f.SonYazma,$f.Olusturma)) {
                $atlanan++; Add-AtlananKayit $atlananlar $f.Konum 'Dosya güvenli biçimde silinemedi.'; continue
            }
            $silinen++; $bayt += $f.Bayt
        } catch { $atlanan++; Add-AtlananKayit $atlananlar $kayit.Konum (Get-AtlamaNedeni $_ 'Dosya silinemedi.') }
    }
    [pscustomobject]@{ Silinen=$silinen; Atlanan=$atlanan; Bayt=$bayt; Atlananlar=$atlananlar.ToArray() }
}

# Kalıntı klasörü Geri Dönüşüm Kutusu'na taşır. Yalnızca izinli kök klasörlerin hemen ALTINDAKİ,
# korunmayan klasörlere izin verilir (arayüzden gelen yol burada yeniden denetlenir).
# Sürücünün geri dönüşüm kutusu kapasitesi (bayt). Ayar yoksa Windows varsayılanı: sürücünün ~%5'i.
function Get-GeriDonusumKapasitesi([string]$Yol) {
    $harf = [System.IO.Path]::GetPathRoot($Yol).TrimEnd('\')
    $hacim = Get-CimInstance Win32_Volume -Filter "DriveLetter='$harf'" -ErrorAction SilentlyContinue
    if (-not $hacim) { return 0 }
    $guid = [regex]::Match("$($hacim.DeviceID)", '\{[0-9A-Fa-f-]+\}').Value
    $ayar = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$guid" -ErrorAction SilentlyContinue
    if ($ayar -and $ayar.NukeOnDelete -eq 1) { return 0 }   # "dosyaları geri dönüşüm kutusuna taşıma" açık
    if ($ayar -and $ayar.MaxCapacity) { return [int64]$ayar.MaxCapacity * 1MB }
    return [int64]($hacim.Capacity * 0.05)
}

# Dönüş: 'Tamam', 'Hata' ya da 'Buyuk' (geri dönüşüm kutusuna sığmaz; -Kalici ile ve kullanıcı onayıyla silinebilir)
function Remove-KalintiKlasoru {
    param([Parameter(Mandatory)][string]$Yol, [switch]$Kalici)
    $izinli = @($env:APPDATA, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
    $tam = [System.IO.Path]::GetFullPath($Yol).TrimEnd('\')
    $ust = [System.IO.Path]::GetDirectoryName($tam)
    if (-not ($izinli | Where-Object { $_.TrimEnd('\') -ieq $ust })) { Hata "Bu klasör güvenlik nedeniyle silinemez: $tam"; return 'Hata' }
    $neden = Get-KlasorKorumaNedeni -Yol $tam
    if ($neden) { Hata "Bu klasör silinemez ($neden): $tam"; return 'Hata' }
    try {
        $kok = Get-Item -LiteralPath $ust -Force -ErrorAction Stop
        if ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Üst klasör bağlantı içeriyor.' }
        $baglantilar = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Get-ProgramYolu $_.PathName })
        $baglantilar += @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object ExecutablePath)
        $baglantilar += @(Get-BaslangicProgramlari | ForEach-Object Dosya)
        $baglantilar += @(Get-AppxPackage -ErrorAction Stop | ForEach-Object InstallLocation)
        if ($baglantilar | Where-Object { $_ -and ($_.StartsWith($tam + '\', [StringComparison]::OrdinalIgnoreCase) -or $_ -ieq $tam) } | Select-Object -First 1) { throw 'Klasör çalışan yazılım, hizmet veya başlangıç kaydı tarafından kullanılıyor.' }
        $ozet = Get-KalintiKlasorOzeti -Yol $tam -AzamiOge 200000
        if ($ozet.Eksik -or $ozet.SonDegisiklik -eq [datetime]::MinValue) { throw 'Klasör içeriği tam doğrulanamadı.' }
    } catch { Hata "Silme güvenlik kontrolü başarısız: $($_.Exception.Message)"; return 'Hata' }
    # Geri dönüşüm kutusuna sığmayan klasörü Windows sormadan kalıcı siler; bunu önceden yakala
    if (-not $Kalici) {
        $boyut = $ozet.Bayt
        if ($boyut -ge (Get-GeriDonusumKapasitesi $tam) * 0.9) { return 'Buyuk' }
    }
    try {
        Add-Type -AssemblyName Microsoft.VisualBasic
        $nereye = if ($Kalici) { 'DeletePermanently' } else { 'SendToRecycleBin' }
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($tam, 'OnlyErrorDialogs', $nereye)
        if ($Kalici) { Tamam "Kalıcı olarak silindi: $tam" } else { Tamam "Geri Dönüşüm Kutusu'na taşındı: $tam" }
        return 'Tamam'
    } catch { Hata "Silinemedi: $tam ($($_.Exception.Message))"; return 'Hata' }
}

# --- Gereksiz (Windows ile gelen) uygulamalar ------------------------------------------
# Yalnızca bu listedekiler önerilir. Store, Uygulama Yükleyicisi (winget), Fotoğraflar, Hesap Makinesi,
# Not Defteri, Terminal, Windows Güvenliği, Xbox kimlik bileşenleri ve çerçeve paketleri bilerek listede YOK.
# Oneri: 'Önerilir' = çoğu kişi kullanmaz (varsayılan seçili); 'İsteğe bağlı' = bazı kişiler kullanır (seçili gelmez).
$script:GereksizListe = @(
    ,@('Microsoft.BingNews',                    'Haberler',                     'Önerilir',     'Haber akışı uygulaması.')
    ,@('Microsoft.BingWeather',                 'Hava Durumu',                  'İsteğe bağlı', 'Hava durumu uygulaması.')
    ,@('Microsoft.BingSearch',                  'Bing Arama',                   'Önerilir',     'Bing arama uygulaması.')
    ,@('Microsoft.GetHelp',                     'Yardım Alın',                  'Önerilir',     'Microsoft destek sohbeti.')
    ,@('Microsoft.Getstarted',                  'İpuçları',                     'Önerilir',     'Windows tanıtım ipuçları.')
    ,@('Microsoft.MicrosoftSolitaireCollection','Solitaire Collection',         'İsteğe bağlı', 'Kart oyunları (reklamlı); oynuyorsanız bırakın.')
    ,@('Microsoft.MicrosoftOfficeHub',          'Microsoft 365 (Office) tanıtımı','Önerilir',   'Office satın alma/başlatma kısayolu; kurulu Office''i etkilemez.')
    ,@('Microsoft.WindowsFeedbackHub',          'Geri Bildirim Merkezi',        'Önerilir',     'Microsoft''a geri bildirim gönderme.')
    ,@('Microsoft.WindowsMaps',                 'Haritalar',                    'Önerilir',     'Çevrimdışı haritalar.')
    ,@('Microsoft.Microsoft3DViewer',           '3D Görüntüleyici',             'Önerilir',     '3D model görüntüleyici.')
    ,@('Microsoft.MixedReality.Portal',         'Karma Gerçeklik Portalı',      'Önerilir',     'VR gözlük kurulumu.')
    ,@('Microsoft.People',                      'Kişiler',                      'Önerilir',     'Eski kişi listesi uygulaması.')
    ,@('Microsoft.SkypeApp',                    'Skype',                        'Önerilir',     'Skype kapatıldı.')
    ,@('Microsoft.Messaging',                   'Mesajlaşma',                   'Önerilir',     'Eski mesajlaşma uygulaması.')
    ,@('Microsoft.OneConnect',                  'Mobil Planlar',                'Önerilir',     'Hücresel veri planları.')
    ,@('Microsoft.Wallet',                      'Cüzdan',                       'Önerilir',     'Eski ödeme uygulaması.')
    ,@('Microsoft.549981C3F5F10',               'Cortana',                      'Önerilir',     'Kullanımdan kalkan sesli asistan.')
    ,@('Microsoft.ZuneVideo',                   'Filmler ve TV',                'İsteğe bağlı',     'Film kiralama/oynatma; video dosyaları Medya Oynatıcı ile de açılır.')
    ,@('Clipchamp.Clipchamp',                   'Clipchamp',                    'Önerilir',     'Video düzenleyici.')
    ,@('Microsoft.Windows.DevHome',             'Dev Home',                     'Önerilir',     'Yazılımcı panosu.')
    ,@('Microsoft.PowerAutomateDesktop',        'Power Automate',               'Önerilir',     'İş akışı otomasyonu.')
    ,@('MicrosoftCorporationII.MicrosoftFamily','Microsoft Family',             'İsteğe bağlı', 'Ebeveyn denetimi.')
    ,@('Microsoft.Todos',                       'Microsoft To Do',              'İsteğe bağlı', 'Yapılacaklar listesi.')
    ,@('Microsoft.YourPhone',                   'Telefon Bağlantısı',           'İsteğe bağlı', 'Telefonu bilgisayara bağlar.')
    ,@('Microsoft.OutlookForWindows',           'Outlook (yeni)',               'İsteğe bağlı', 'Yeni Outlook posta uygulaması; Office Outlook''unu etkilemez.')
    ,@('MSTeams',                               'Microsoft Teams',              'İsteğe bağlı', 'Görüntülü görüşme. İş veya okul için Teams kullanıyorsanız KALDIRMAYIN.')
    ,@('MicrosoftTeams',                        'Microsoft Teams (kişisel)',    'İsteğe bağlı', 'Görüntülü görüşme.')
    ,@('Microsoft.Copilot',                     'Copilot',                      'İsteğe bağlı', 'Yapay zekâ asistanı.')
    ,@('Microsoft.WindowsSoundRecorder',        'Ses Kaydedici',                'İsteğe bağlı', 'Mikrofon kaydı.')
    ,@('Microsoft.WindowsAlarms',               'Saat (Alarmlar)',              'İsteğe bağlı', 'Alarm, zamanlayıcı, odaklanma.')
    ,@('Microsoft.ZuneMusic',                   'Medya Oynatıcı',               'İsteğe bağlı', 'Müzik/video oynatıcı; başka oynatıcı kullanıyorsanız kaldırılabilir.')
    ,@('Microsoft.GamingApp',                   'Xbox uygulaması',              'İsteğe bağlı', 'Game Pass ve Xbox oyunları için gerekli.')
    ,@('Microsoft.XboxGamingOverlay',           'Xbox Game Bar',                'İsteğe bağlı', 'Oyun içi kayıt/ekran görüntüsü (Win+G). Bazı oyunlar bunu ister.')
    ,@('*CandyCrush*',                          'Candy Crush',                  'Önerilir',     'Önceden yüklenmiş reklam oyunu.')
    ,@('king.com.*',                            'King oyunları',                'Önerilir',     'Önceden yüklenmiş reklam oyunu.')
    ,@('*TikTok*',                              'TikTok',                       'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('Disney.37853FC22B2CE',                  'Disney+',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('*Instagram*',                           'Instagram',                    'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('FACEBOOK.FACEBOOK',                     'Facebook',                     'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('FACEBOOK.317180B0BB486',                'Messenger',                    'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('SpotifyAB.SpotifyMusic',                'Spotify',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir; kullanıyorsanız bırakın.')
    ,@('AmazonVideo.PrimeVideo',                'Prime Video',                  'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('4DF9E0F8.Netflix',                      'Netflix',                      'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('AdobeSystemsIncorporated.AdobePhotoshopExpress','Photoshop Express',   'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
    ,@('Microsoft.BingFinance',                 'Finans',                       'Önerilir',     'Eski borsa/finans uygulaması.')
    ,@('Microsoft.BingSports',                  'Spor',                         'Önerilir',     'Eski spor haberleri uygulaması.')
    ,@('Microsoft.Office.Sway',                 'Sway',                         'İsteğe bağlı', 'Sunum/hikâye uygulaması.')
    ,@('Microsoft.XboxApp',                     'Xbox Console Companion',       'Önerilir',     'Eski Xbox uygulaması (yerini Xbox uygulaması aldı).')
    ,@('microsoft.windowscommunicationsapps',   'Posta ve Takvim (eski)',       'İsteğe bağlı', 'Microsoft desteği bitti; postanızı başka uygulamada okuyorsanız kaldırılabilir.')
    ,@('7EE7776C.LinkedInforWindows',           'LinkedIn',                     'İsteğe bağlı', 'Önceden yüklenmiş olabilir.')
)

function Get-GereksizUygulamalar {
    $kurulu = @(Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable })
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($s in $script:GereksizListe) {
        foreach ($p in @($kurulu | Where-Object { Test-Desen $_.Name $s[0] })) {
            if ($sonuc | Where-Object { $_.Paket -eq $p.PackageFullName }) { continue }
            $sonuc.Add([pscustomobject]@{ Ad = $s[1]; Oneri = $s[2]; Aciklama = $s[3]; Paket = $p.PackageFullName; Isim = $p.Name
                Pfn = $p.PackageFamilyName; GeriYuklenebilir = ($script:GeriYuklenemez -notcontains $p.Name) })
        }
    }
    return $sonuc.ToArray()
}

# Microsoft'un kullanımdan kaldırdığı, Store'dan artık geri yüklenemeyen uygulamalar
$script:GeriYuklenemez = 'Microsoft.SkypeApp','Microsoft.549981C3F5F10','Microsoft.People','Microsoft.Messaging',
    'Microsoft.Wallet','Microsoft.OneConnect','Microsoft.MixedReality.Portal','Microsoft.Microsoft3DViewer','microsoft.windowscommunicationsapps'

# Yalnızca bu kullanıcı için kaldırır; Microsoft Store'dan tekrar kurulabilir.
function Remove-GereksizUygulama {
    param([Parameter(Mandatory)][string]$Paket, [string]$Ad = $Paket, [string]$Pfn)
    # Güvenlik: yalnızca listede olan bir paket kaldırılabilir
    $isim = ($Paket -split '_')[0]
    if (-not ($script:GereksizListe | Where-Object { Test-Desen $isim $_[0] })) { Hata "Bu paket kaldırma listesinde değil: $isim"; return $false }
    try {
        Remove-AppxPackage -Package $Paket -ErrorAction Stop
        Tamam "Kaldırıldı: $Ad"
        # Geri yükleyebilmek için kayıt: tarih <tab> ad <tab> paket ailesi
        if (-not $Pfn) { $Pfn = ($isim + '_' + ($Paket -split '_')[-1]) }
        try { Add-Content -LiteralPath (Join-Path $script:Veri 'Kaldirilanlar.txt') -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm')`t$Ad`t$Pfn" -Encoding UTF8 } catch {}
        return $true
    }
    catch { Uyari "Kaldırılamadı: $Ad ($($_.Exception.Message))"; return $false }
}

# --- Haftalık zamanlanmış bakım ---------------------------------------------------------
function Get-HaftalikBakim {
    param([string]$GorevAdi = $script:GorevAdi)
    # Görev Zamanlayıcı COM nesnesi Get-ScheduledTask'tan ~20 kat hızlı (Ayarlar sayfası donmasın); hata olursa eski yola düş
    try {
        $servis = New-Object -ComObject Schedule.Service
        $servis.Connect()
        $gorev = try { $servis.GetFolder('\').GetTask($GorevAdi) } catch { $null }
        if (-not $gorev) { return [pscustomobject]@{ Kurulu = $false; Sonraki = $null; Gun = $null; Saat = $null } }
        $tetik = $null
        foreach ($x in $gorev.Definition.Triggers) { $tetik = $x; break }
        $saat = $null
        try { $saat = ([datetime]$tetik.StartBoundary).ToString('HH:mm') } catch {}
        $gun = $null
        try {
            $maske = [int]$tetik.DaysOfWeek
            for ($i = 0; $i -lt 7; $i++) { if ($maske -band (1 -shl $i)) { $gun = [System.DayOfWeek]$i; break } }
        } catch {}
        $sonraki = $gorev.NextRunTime
        if ($sonraki -isnot [datetime] -or $sonraki.Year -lt 2000) { $sonraki = $null }
        return [pscustomobject]@{ Kurulu = $true; Sonraki = $sonraki; Gun = $gun; Saat = $saat }
    } catch {}
    $g = Get-ScheduledTask -TaskName $GorevAdi -ErrorAction SilentlyContinue
    if (-not $g) { return [pscustomobject]@{ Kurulu = $false; Sonraki = $null; Gun = $null; Saat = $null } }
    $bilgi = $g | Get-ScheduledTaskInfo -ErrorAction SilentlyContinue
    $tetik = @($g.Triggers)[0]
    $saat = $null
    try { $saat = ([datetime]$tetik.StartBoundary).ToString('HH:mm') } catch {}
    $gun = $null   # DaysOfWeek bit maskesidir: Pazar=1, Pazartesi=2, Salı=4 ...
    try {
        $maske = [int]$tetik.DaysOfWeek
        for ($i = 0; $i -lt 7; $i++) { if ($maske -band (1 -shl $i)) { $gun = [System.DayOfWeek]$i; break } }
    } catch {}
    [pscustomobject]@{ Kurulu = $true; Sonraki = $bilgi.NextRunTime; Gun = $gun; Saat = $saat }
}

function Set-HaftalikBakim {
    param([Parameter(Mandatory)][System.DayOfWeek]$Gun, [Parameter(Mandatory)][string]$Saat, [Parameter(Mandatory)][string]$BetikYolu)
    $zaman = [datetime]::ParseExact($Saat.Trim().PadLeft(5, '0'), 'HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    # Program kuruluysa görev her zaman korumalı kurulum klasöründeki kopyayı çalıştırsın
    $kurulu = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' -ErrorAction SilentlyContinue).InstallLocation
    $beklenen = Join-Path $env:ProgramFiles 'Uptoday'
    if (-not $kurulu -or $kurulu.TrimEnd('\') -ine $beklenen -or -not (Test-Path -LiteralPath (Join-Path $beklenen 'Program\Uptoday.ps1') -PathType Leaf)) {
        throw 'Haftalık bakım için Uptoday önce Program Files klasörüne kurulmalıdır.'
    }
    $BetikYolu = Join-Path $beklenen 'Program\Uptoday.ps1'
    $eylem = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$BetikYolu`" -Otomatik"
    $tetik = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Gun -At $zaman
    $ayar  = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 4)
    $kim   = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-544' -RunLevel Highest   # oturum açmış herhangi bir yönetici
    Register-ScheduledTask -TaskName $script:GorevAdi -Action $eylem -Trigger $tetik -Settings $ayar -Principal $kim `
        -Description 'Uptoday - haftalık tam bakım' -Force -ErrorAction Stop | Out-Null
}

function Remove-HaftalikBakim {
    foreach ($g in $script:GorevAdi, 'Bilgisayar Bakim Araci') { Unregister-ScheduledTask -TaskName $g -Confirm:$false -ErrorAction SilentlyContinue }
}

# --- Windows bildirimi (otomatik bakım bitince) ------------------------------------------
function Show-WindowsBildirimi {
    param([string]$Baslik, [string]$Metin)
    try {
        $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$([Security.SecurityElement]::Escape($Baslik))</text><text>$([Security.SecurityElement]::Escape($Metin))</text></binding></visual></toast>")
        $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
    } catch {}
}

# --- Başlangıç programları ---------------------------------------------------------------
# Görev Yöneticisi'nin "Başlangıç" sekmesiyle aynı yöntem: kayıt silinmez, yalnızca
# StartupApproved altında açık/kapalı işaretlenir; istenince geri açılabilir.
$script:BaslangicKaynaklari = @(
    @{ Kaynak = 'Kullanıcı';         Tur = 'Kayit';  Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Onay = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Kaynak = 'Tüm kullanıcılar';  Tur = 'Kayit';  Yol = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run';             Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Kaynak = 'Tüm kullanıcılar';  Tur = 'Kayit';  Yol = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' }
    @{ Kaynak = 'Başlangıç klasörü'; Tur = 'Klasor'; Yol = [Environment]::GetFolderPath('Startup');                           Onay = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
    @{ Kaynak = 'Başlangıç klasörü'; Tur = 'Klasor'; Yol = [Environment]::GetFolderPath('CommonStartup');                     Onay = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
)

# Öneri: ilk eşleşen kazanır. Güvenlik ve donanım yazılımları kapatılmamalı.
$script:BaslangicOnerileri = @(
    ,@('Kapatmayın',    'Güvenlik yazılımı',             @('SecurityHealth', 'Windows Defender', 'Windows Security', 'Bitdefender', 'Kaspersky', 'ESET', 'Avast', 'AVG', 'Norton', 'McAfee', 'Malwarebytes', 'Sophos', 'Trend Micro', 'Vanguard', 'vgtray'))
    ,@('Kapatmayın',    'Ses, dokunmatik yüzey veya ekran sürücüsü yardımcısı', @('Realtek', 'RtkAud', 'Waves', 'Nahimic', 'Dolby', 'Synaptics', 'ELAN', 'ETDCtrl', 'igfx', 'Intel', 'AMD', 'Radeon', 'NVIDIA'))
    ,@('İsteğe bağlı', 'Fare/klavye/kulaklık ya da üretici yazılımı; kapatılırsa ışık, makro veya kısayol ayarları çalışmayabilir', @('Logitech', 'Razer', 'SteelSeries', 'Corsair', 'HyperX', 'ASUS', 'Armoury', 'MSI', 'Lenovo', 'Dell', 'HP '))
    ,@('İsteğe bağlı', 'Dosya eşitleme; kapatılırsa dosyalarınız eşitlenmez', @('OneDrive', 'Dropbox', 'Google Drive', 'GoogleDrive', 'iCloud', 'Microsoft.Lists'))
    ,@('Kapatılabilir', 'Oyun mağazası; oyun açınca kendisi başlar', @('Steam', 'EpicGames', 'Epic Games', 'Battle.net', 'EADesktop', 'EA Desktop', 'Origin', 'Ubisoft', 'GalaxyClient', 'GOG Galaxy', 'RiotClient', 'Riot Client', 'Blitz', 'Overwolf', 'Medal'))
    ,@('Kapatılabilir', 'Mesajlaşma/görüşme; açtığınızda başlar', @('Discord', 'Skype', 'Teams', 'Zoom', 'WhatsApp', 'Telegram', 'Slack', 'Viber'))
    ,@('Kapatılabilir', 'Müzik/video uygulaması', @('Spotify', 'iTunes', 'VLC'))
    ,@('Kapatılabilir', 'Tarayıcı ön yüklemesi; tarayıcı yine çalışır', @('MicrosoftEdgeAutoLaunch', 'Opera', 'Brave', 'Chrome'))
    ,@('Kapatılabilir', 'Güncelleyici veya yardımcı; açılışta gerekmez', @('Adobe', 'Acrobat', 'CCleaner', 'Java', 'jusched', 'uTorrent', 'BitTorrent', 'qBittorrent', 'Cortana'))
)

function Get-BaslangicOnerisi([string]$Metin) {
    foreach ($o in $script:BaslangicOnerileri) {
        foreach ($d in $o[2]) { if (Test-Icerir $Metin $d) { return $o } }
    }
    return @('İsteğe bağlı', '')
}

function Get-ProgramYolu([string]$Komut) {
    $k = [Environment]::ExpandEnvironmentVariables("$Komut").Trim()
    if ($k.StartsWith('"')) { return $k.Substring(1, [math]::Max(0, $k.IndexOf('"', 1) - 1)) }
    $i = $k.IndexOf('.exe', [StringComparison]::OrdinalIgnoreCase)
    if ($i -gt 0) { return $k.Substring(0, $i + 4) }
    return ($k -split ' ')[0]
}

# Yalnizca kesin olarak yerel bir dosyaya isaret eden kayitlari degerlendir.
# Bagil komutlar, UNC, bilinmeyen degiskenler ve erisim hatalari sonuc vermez.
function Get-YolDenetimi([string]$Komut) {
    $yol = Get-ProgramYolu $Komut
    if ($yol -notmatch '^[A-Za-z]:\\' -or $yol -match '%' -or $yol -match '[*?]' -or $yol -notmatch '\.(exe|com|bat|cmd|ps1|vbs|js|lnk|sys|dll)$') { return 'Belirsiz' }
    try {
        $kok = [IO.Path]::GetPathRoot($yol)
        if (-not (Test-Path -LiteralPath $kok -PathType Container -ErrorAction Stop)) { return 'Belirsiz' }
        $dosya = Get-Item -LiteralPath $yol -ErrorAction Stop
        if ($dosya.PSIsContainer) { return 'Belirsiz' }
        return 'Mevcut'
    } catch [System.Management.Automation.ItemNotFoundException] { return 'Bulunamadi' }
    catch { return 'Belirsiz' }
}

function Get-HizmetDenetimi {
    $liste = @(Get-CimInstance Win32_Service -ErrorAction Stop)
    foreach ($s in $liste) {
        $durum = Get-YolDenetimi $s.PathName
        $oneri = if ($durum -eq 'Bulunamadi') { 'Dosya bulunamadı; inceleyin' }
                 elseif ($s.StartMode -eq 'Auto' -and $s.State -ne 'Running') { 'Otomatik, şu an çalışmıyor; normal olabilir' }
                 else { 'Bilgi' }
        [pscustomobject]@{ Ad = $s.DisplayName; Kayit = $s.Name; Durum = $s.State; Baslangic = $s.StartMode; Oneri = $oneri; Dosya = $s.PathName; Incele = ($oneri -ne 'Bilgi') }
    }
}

function Get-BaslangicKalintilari {
    foreach ($s in $script:BaslangicKaynaklari) {
        $kayitlar = @()
        if ($s.Yol -and (Test-Path -LiteralPath $s.Yol -ErrorAction Stop)) {
            if ($s.Tur -eq 'Kayit') {
                $anahtar = Get-Item -LiteralPath $s.Yol -ErrorAction Stop
                $kayitlar = @($anahtar.GetValueNames() | Where-Object { $_ })
                foreach ($ad in $kayitlar) {
                    $komut = [string]$anahtar.GetValue($ad)
                    if ((Get-YolDenetimi $komut) -eq 'Bulunamadi') {
                        [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Hedef dosyası bulunamadı; inceleyin'; Konum = $komut; Silinebilir = $false }
                    }
                }
            } else {
                $dosyalar = @(Get-ChildItem -LiteralPath $s.Yol -File -Force -ErrorAction Stop | Where-Object Name -ne 'desktop.ini')
                $kayitlar = @($dosyalar | ForEach-Object Name)
                $kabuk = New-Object -ComObject WScript.Shell
                foreach ($f in $dosyalar | Where-Object Extension -eq '.lnk') {
                    try { $hedef = $kabuk.CreateShortcut($f.FullName).TargetPath } catch { continue }
                    if ($hedef -and (Get-YolDenetimi ('"' + $hedef + '"')) -eq 'Bulunamadi') {
                        [pscustomobject]@{ Ad = $f.Name; Kaynak = $s.Kaynak; Aciklama = 'Kısayolun hedefi bulunamadı; inceleyin'; Konum = $f.FullName; Silinebilir = $false }
                    }
                }
            }
        }
        if (Test-Path -LiteralPath $s.Onay -ErrorAction Stop) {
            $onay = Get-Item -LiteralPath $s.Onay -ErrorAction Stop
            foreach ($ad in @($onay.GetValueNames() | Where-Object { $_ -and $_ -notin $kayitlar })) {
                $silinebilir = $s.Yol -and ($ad -notmatch '[*?\[\]]') -and ($onay.GetValueKind($ad) -eq [Microsoft.Win32.RegistryValueKind]::Binary)
                if ($s.Tur -eq 'Klasor' -and -not (Test-Path -LiteralPath $s.Yol -PathType Container -ErrorAction Stop)) { $silinebilir = $false }
                [pscustomobject]@{ Ad = $ad; Kaynak = $s.Kaynak; Aciklama = 'Başlangıç onayı var, ilgili kayıt yok; inceleyin'; Konum = $s.Onay; Silinebilir = [bool]$silinebilir }
            }
        }
    }
}

function Remove-BaslangicOnayKalintisi {
    param([Parameter(Mandatory)][string]$Onay,[Parameter(Mandatory)][string]$Ad)
    if ([string]::IsNullOrWhiteSpace($Ad) -or $Ad -match '[*?\[\]]' -or -not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw 'Geçersiz başlangıç onay kaydı.' }
    # Kaynak yeniden okunur; yalnızca gerçekten karşılığı olmayan Binary onay değeri kaldırılabilir.
    $aday = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Ad -ieq $Ad -and $_.Konum -ieq $Onay })
    if ($aday.Count -ne 1) { throw 'Kayıt artık doğrulanmış bir kalıntı değil. Yeniden denetleyin.' }
    $anahtar = Get-Item -LiteralPath $Onay -ErrorAction Stop
    if ($anahtar.GetValueKind($Ad) -ne [Microsoft.Win32.RegistryValueKind]::Binary) { throw 'Başlangıç onay değeri doğrulanamadı.' }
    $deger = $anahtar.GetValue($Ad)
    if ($deger -isnot [byte[]]) { throw 'Başlangıç onay değeri yedeklenemedi.' }
    $yedekKok = Join-Path (Get-VeriKlasoru) 'BaslangicYedekleri'
    New-Item -ItemType Directory -Path $yedekKok -Force -ErrorAction Stop | Out-Null
    if ((Get-Item -LiteralPath $yedekKok -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Yedek klasörü doğrulanamadı.' }
    $yedek = Join-Path $yedekKok ('Onay-' + [guid]::NewGuid().ToString('N') + '.json')
    [pscustomobject]@{ Tarih=(Get-Date).ToString('o'); Anahtar=$Onay; Ad=$Ad; Tur='Binary'; Deger=[Convert]::ToBase64String($deger) } | ConvertTo-Json | Set-Content -LiteralPath $yedek -Encoding UTF8 -ErrorAction Stop
    $sonKontrol = @(Get-BaslangicKalintilari | Where-Object { $_.Silinebilir -and $_.Ad -ieq $Ad -and $_.Konum -ieq $Onay })
    if ($sonKontrol.Count -ne 1) { throw 'Kayıt değişti; silme işlemi durduruldu.' }
    $simdiki = (Get-Item -LiteralPath $Onay -ErrorAction Stop).GetValue($Ad)
    if ($simdiki -isnot [byte[]] -or [Convert]::ToBase64String($simdiki) -ne [Convert]::ToBase64String($deger)) { throw 'Onay değeri değişti; silme işlemi durduruldu.' }
    Remove-ItemProperty -LiteralPath $Onay -Name $Ad -ErrorAction Stop
    if ((Get-Item -LiteralPath $Onay -ErrorAction Stop).GetValueNames() -contains $Ad) { throw 'Başlangıç onayı kaldırılamadı.' }
    return $yedek
}

function Get-BaslangicProgramlari {
    $kabuk = New-Object -ComObject WScript.Shell
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($s in $script:BaslangicKaynaklari) {
        if (-not $s.Yol -or -not (Test-Path -LiteralPath $s.Yol)) { continue }
        $onay = Get-ItemProperty -LiteralPath $s.Onay -ErrorAction SilentlyContinue
        $girdiler = if ($s.Tur -eq 'Kayit') {
            $anahtar = Get-Item -LiteralPath $s.Yol
            foreach ($ad in $anahtar.GetValueNames()) { if ($ad) { @{ Ad = $ad; Komut = "$($anahtar.GetValue($ad))" } } }
        } else {
            foreach ($f in Get-ChildItem -LiteralPath $s.Yol -File -Force -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini') {
                $hedef = if ($f.Extension -ieq '.lnk') { try { $kabuk.CreateShortcut($f.FullName).TargetPath } catch { '' } } else { $f.FullName }
                @{ Ad = $f.Name; Komut = $hedef }
            }
        }
        foreach ($g in $girdiler) {
            $exe = Get-ProgramYolu $g.Komut
            $yolDurumu = Get-YolDenetimi $g.Komut
            $var = $yolDurumu -eq 'Mevcut'
            $bilgi = if ($var) { (Get-Item -LiteralPath $exe).VersionInfo } else { $null }
            $gorunen = if ($bilgi -and $bilgi.FileDescription -and $bilgi.FileDescription.Trim().Length -gt 2) { $bilgi.FileDescription.Trim() } else { [IO.Path]::GetFileNameWithoutExtension($g.Ad) }
            $durum = $onay.($g.Ad)
            $acik = -not ($durum -is [byte[]] -and $durum.Length -gt 0 -and ($durum[0] -band 1))
            $oneri = if ($yolDurumu -eq 'Bulunamadi') { @('İnceleyin', 'Hedef dosyası bulunamadı; kaldırılmış olabilir.') } else { Get-BaslangicOnerisi "$($g.Ad) $exe $gorunen" }
            $sonuc.Add([pscustomobject]@{
                Ad = $gorunen; Kayit = $g.Ad; Acik = $acik; Yayinci = if ($bilgi) { "$($bilgi.CompanyName)".Trim() } else { '' }
                Oneri = $oneri[0]; Aciklama = $oneri[1]; Kaynak = $s.Kaynak; Onay = $s.Onay; Dosya = $exe; Komut = $g.Komut
            })
        }
    }
    return $sonuc.ToArray()
}

function Set-BaslangicDurumu {
    param([Parameter(Mandatory)][string]$Onay, [Parameter(Mandatory)][string]$Kayit, [Parameter(Mandatory)][bool]$Acik)
    # Yalnızca bilinen StartupApproved anahtarlarına yazılır
    if (-not ($script:BaslangicKaynaklari | Where-Object { $_.Onay -eq $Onay })) { throw "Geçersiz başlangıç anahtarı: $Onay" }
    if (-not (Test-Path -LiteralPath $Onay)) { New-Item -Path $Onay -Force | Out-Null }
    # 12 bayt: [0]=2 açık / 3 kapalı, [4..11]=kapatılma zamanı (FILETIME)
    $deger = New-Object byte[] 12
    $deger[0] = if ($Acik) { 2 } else { 3 }
    if (-not $Acik) { [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()).CopyTo($deger, 4) }
    Set-ItemProperty -LiteralPath $Onay -Name $Kayit -Value $deger -Type Binary
}

# --- Güncelleme denetimi -----------------------------------------------------------------
# GitHub deposu ("kullanıcı/depo"). Boşsa denetim yapılmaz. Sürümler GitHub Releases'ta
# "v4.3" gibi etiketlerle yayımlanır; program yeni sürümü kendisi indirip doğrular ve kurar.
$script:GuncellemeKaynagi = 'caglarcimm-web/BakimMerkezi'
# Depo "Uptoday" adına taşınınca GitHub eski adresi yönlendirir ve indirme adresleri yeni adla gelir; ikisi de kabul edilir
$script:GuncellemeDepolari = @('caglarcimm-web/BakimMerkezi', 'caglarcimm-web/Uptoday')
function Get-GuncellemeKaynagi { $script:GuncellemeKaynagi }

# '5.5' ile 'v5.5.0' eşit sayılsın ([version]'5.5.0' -gt '5.5' doğru döner)
function ConvertTo-UcParcaliSurum([string]$Metin) {
    $v = "$Metin".Trim().TrimStart('v', 'V') -as [version]
    if (-not $v) { return $null }
    [version]::new($v.Major, $v.Minor, [math]::Max(0, $v.Build))
}
function Get-YeniSurum {
    param([switch]$Zorla)
    if (-not $script:GuncellemeKaynagi) { return $null }
    $kayit = Join-Path $script:Veri 'GuncellemeDenetimi.json'
    if (-not $Zorla -and (Test-Path $kayit)) {
        $eski = try { Get-Content $kayit -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
        $eskiTarih = if ($eski) { "$($eski.Tarih)" -as [datetime] } else { $null }
        if ($eskiTarih -and $eskiTarih -gt (Get-Date).AddDays(-1)) {   # günde bir kez
            # Kayıt eski sürümdeyken yazılmış olabilir: program o arada güncellendiyse "yeni sürüm var" deme
            if ($eski.Sonuc -and (ConvertTo-UcParcaliSurum $eski.Sonuc.Surum) -gt (ConvertTo-UcParcaliSurum $script:Surum)) { return $eski.Sonuc }
            return $null
        }
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$script:GuncellemeKaynagi/releases/latest" -UserAgent 'Uptoday' -TimeoutSec 8 -ErrorAction Stop
    $yeni = ConvertTo-UcParcaliSurum $r.tag_name
    $sonuc = $null
    if ($yeni -and $yeni -gt (ConvertTo-UcParcaliSurum $script:Surum)) {
        $etiketSurumu = "$($r.tag_name)".TrimStart('v','V')
        $zipler = @($r.assets | Where-Object { $_.name -eq "Uptoday-$etiketSurumu.zip" })
        if ($zipler.Count -ne 1 -or "$($zipler[0].digest)" -notmatch '^sha256:[0-9a-fA-F]{64}$') { throw 'Yeni sürümün doğrulanabilir güncelleme paketi henüz hazır değil.' }
        $zip = $zipler[0]
        $sonuc = [pscustomobject]@{ Surum = "$yeni"; Adres = "$($r.html_url)"; Notlar = "$($r.body)"
                                    ZipAdres = "$($zip.browser_download_url)"; ZipOzet = "$($zip.digest)" -replace '^sha256:', '' }
    }
    try { @{ Tarih = (Get-Date).ToString('s'); Sonuc = $sonuc } | ConvertTo-Json -Depth 3 | Set-Content $kayit -Encoding UTF8 } catch {}
    return $sonuc
}
# Yeni sürümü indirir, doğrular ve geçici klasöre açar; kurulum betiğinin yolunu döndürür.
# Kurulumu ayrı bir işlem yapar (Kurulum.ps1 -Sessiz): bu program kapanınca dosyaları değiştirir ve yeniden açar.
function Get-GuncellemePaketi {
    param([Parameter(Mandatory)]$Yeni)
    $adres = [uri]"$($Yeni.ZipAdres)"
    # Yalnızca GitHub'dan, bu programın kendi deposundan indir
    if ($adres.Scheme -ne 'https' -or $adres.Host -ne 'github.com' -or
        -not ($script:GuncellemeDepolari | Where-Object { $adres.AbsolutePath.StartsWith("/$_/releases/download/", [StringComparison]::OrdinalIgnoreCase) })) {
        throw "Güncelleme dosyası beklenmeyen bir adreste: $adres"
    }
    if ($Yeni.ZipOzet -notmatch '^[0-9a-fA-F]{64}$') { throw 'Güncelleme dosyasının doğrulama özeti (SHA-256) yok; güvenlik için otomatik kurulmadı.' }

    $klasor = Join-Path $script:Veri ('Guncelleme-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $klasor -ErrorAction Stop | Out-Null
    $zip = Join-Path $klasor 'paket.zip'
    Bilgi "İndiriliyor: Uptoday $($Yeni.Surum)"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $eskiIlerleme = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'   # PS 5.1'de ilerleme çubuğu indirmeyi çok yavaşlatır
    try { Invoke-WebRequest -Uri $adres -OutFile $zip -UserAgent 'Uptoday' -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop }
    finally { $ProgressPreference = $eskiIlerleme }

    $ozet = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    if ($ozet -ne $Yeni.ZipOzet.ToUpperInvariant()) { Remove-Item -LiteralPath $zip -Force; throw 'İndirilen dosya doğrulanamadı (SHA-256 eşleşmedi). Güncelleme kurulmadı.' }
    Tamam 'İndirilen dosya doğrulandı.'

    $acik = Join-Path $klasor 'dosyalar'
    Expand-Archive -LiteralPath $zip -DestinationPath $acik -Force -ErrorAction Stop
    foreach ($gerekli in 'Uptoday.exe', 'OKUBENI.txt', 'Program\Kurulum.ps1', 'Program\Uptoday.ps1', 'Program\Motor\UptodayMotoru.psm1', 'Program\Arayuz\Arayuz.ps1', 'Program\Arayuz\AnaPencere.xaml') {
        if (-not (Test-Path -LiteralPath (Join-Path $acik $gerekli) -PathType Leaf)) { throw "Güncelleme paketi eksik: $gerekli" }
    }
    $surum = ConvertTo-UcParcaliSurum $Yeni.Surum
    $motorMetni = Get-Content -LiteralPath (Join-Path $acik 'Program\Motor\UptodayMotoru.psm1') -Raw -Encoding UTF8 -ErrorAction Stop
    if (-not $surum -or $motorMetni -notmatch '\$script:Surum\s*=\s*''([^'']+)''' -or (ConvertTo-UcParcaliSurum $Matches[1]) -ne $surum) { throw 'Güncelleme paketinin sürümü uyuşmuyor.' }
    $beklenen = '{0}.{1}.{2}.0' -f $surum.Major,$surum.Minor,$surum.Build
    if ((Get-Item -LiteralPath (Join-Path $acik 'Uptoday.exe') -ErrorAction Stop).VersionInfo.FileVersion -ne $beklenen) { throw 'Güncelleme EXE sürümü uyuşmuyor.' }
    Get-ChildItem -LiteralPath $acik -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
    return (Join-Path $acik 'Program\Kurulum.ps1')
}
Export-ModuleMember -Function * -Variable @()

