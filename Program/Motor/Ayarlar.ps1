# =====================================================================================
#  Ayarlar ve son bakım durumu (JSON)
# =====================================================================================
function Get-VarsayilanAdimlar { @('GeriYukleme', 'WindowsUpdate', 'Surucu', 'Uygulama', 'Saglik', 'Temizlik') }

function Get-BakimAyarlari {
    $varsayilan = [pscustomobject]@{
        RaporuOtomatikAc = $true
        RaporSaklamaGun  = 60
        SeciliAdimlar    = Get-VarsayilanAdimlar
        # Hata raporları programı geliştirmek için önemli: varsayılan açık, Ayarlar'dan kapatılabilir.
        # GitHub Actions'taki test kurulumları gerçek rapor göndermesin.
        HataRaporuIzni  = ($env:GITHUB_ACTIONS -ne 'true')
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
            if ($okunan.HataRaporuIzni -is [bool]) { $varsayilan.HataRaporuIzni = $okunan.HataRaporuIzni }
            if ($okunan.BakimOzetiIzni -is [bool]) { $varsayilan.BakimOzetiIzni = $okunan.BakimOzetiIzni }
        } catch {
            # dosya var ama okunamıyor: kullanıcının kapattığı gönderimler kendiliğinden açılmasın
            $varsayilan.BakimOzetiIzni = $false; $varsayilan.HataRaporuIzni = $false
        }
    }
    # Arayüz boş seçimi kaydetmez; elle düzenlenmiş veya bozuk liste otomatik bakımı durdurmasın, varsayılana dönsün
    $gecerli = @(Get-VarsayilanAdimlar | Where-Object { @($varsayilan.SeciliAdimlar) -contains $_ })
    $varsayilan.SeciliAdimlar = if ($gecerli.Count) { $gecerli } else { Get-VarsayilanAdimlar }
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
