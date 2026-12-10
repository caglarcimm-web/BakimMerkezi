# =====================================================================================
#  Ayarlar ve son bakım durumu (JSON)
# =====================================================================================
function Get-VarsayilanAdimlar { @('GeriYukleme', 'WindowsUpdate', 'Surucu', 'Uygulama', 'Saglik', 'Temizlik') }

function Test-UptodayMagazaKurulumu {
    $hklm = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
    try {
        $kurulum = $hklm.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday')
        if (-not $kurulum) { return $false }
        try { return $kurulum.GetValue('DagitimKanali') -ceq 'Store' }
        finally { $kurulum.Dispose() }
    } finally { $hklm.Dispose() }
}

function Test-ArkaPlanGoreviDevreDisi($Gorev, [bool]$MagazaKurulumu, [bool]$IlkMagazaKurulumu) {
    $IlkMagazaKurulumu -or ($MagazaKurulumu -and -not $Gorev) -or $Gorev.State -eq 'Disabled'
}

function Get-BakimAyarlari {
    $magaza = Test-UptodayMagazaKurulumu
    $varsayilan = [pscustomobject]@{
        ArayuzDili      = 'auto'
        RaporuOtomatikAc = $true
        RaporSaklamaGun  = 60
        SeciliAdimlar    = Get-VarsayilanAdimlar
        # Tek izin: hata raporları ve bakım özeti geliştiriciye gider; varsayılan açık, Ayarlar'dan kapatılabilir.
        # GitHub Actions'taki test kurulumları gerçek rapor göndermesin.
        GeriBildirimIzni = (-not $magaza -and $env:GITHUB_ACTIONS -ne 'true')
        MagazaGeriBildirimOnayi = $false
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
            if ($okunan.ArayuzDili -in 'auto','tr','en') { $varsayilan.ArayuzDili = $okunan.ArayuzDili.ToLowerInvariant() }
            if ($okunan.MagazaGeriBildirimOnayi -is [bool]) { $varsayilan.MagazaGeriBildirimOnayi = $okunan.MagazaGeriBildirimOnayi }
            if ($magaza) { $varsayilan.GeriBildirimIzni = $varsayilan.MagazaGeriBildirimOnayi -and $okunan.GeriBildirimIzni -is [bool] -and $okunan.GeriBildirimIzni }
            elseif ($okunan.GeriBildirimIzni -is [bool]) { $varsayilan.GeriBildirimIzni = $okunan.GeriBildirimIzni }
            # 5.6.15 ve öncesi: bakım özetini kapatmış kullanıcının tercihi yeni tek izne taşınır
            elseif ($okunan.BakimOzetiIzni -is [bool]) { $varsayilan.GeriBildirimIzni = $okunan.BakimOzetiIzni }
        } catch {
            # dosya var ama okunamıyor: kullanıcının kapattığı gönderimler kendiliğinden açılmasın
            $varsayilan.GeriBildirimIzni = $false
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

# Geliştiriciye giden her metinden e-posta adreslerini çıkarır ve uzun metni kısaltır.
# Kullanıcı adı ve klasör yolları bilerek bırakılır: hatanın nerede oluştuğunu anlamak için gerekli.
function Hide-KisiselBilgi([string]$Metin, [int]$En = 300) {
    if (-not $Metin) { return '' }
    $m = $Metin -replace '[\w.+-]+@[\w-]+(\.[\w-]+)+', '<e-posta>'
    if ($m.Length -gt $En) { $m = $m.Substring(0, $En) + '…' }
    $m
}

function New-HataRaporu {
    param([ValidateSet('Arayuz','ArkaPlan','Baslangic','Otomatik','GeriYukleme','WindowsUpdate','Surucu','Uygulama','Saglik','Temizlik','Rapor','Test')][string]$Bolum,[int]$Kod=0,
          [System.Management.Automation.ErrorRecord]$Hata)
    $id = [guid]::NewGuid().ToString('N')
    $zaman = [datetime]::UtcNow.ToString('o')
    if ($Hata -and -not $Kod) { $Kod = $Hata.Exception.HResult }
    $event = @{
        event_id=$id; timestamp=$zaman; platform='other'; level='error'; release="Uptoday@$script:Surum"
        message="Uptoday: $Bolum ($Kod)"; tags=@{ bolum=$Bolum; hata_kodu="$Kod" }
        fingerprint=@('Uptoday',$Bolum,"$Kod")
        contexts=@{ os=@{ name='Windows'; version=[Environment]::OSVersion.Version.ToString() } }
        user=@{ ip_address=$null }
    }
    if ($Hata) {
        # Hatanın türü, kısa mesajı ve betikteki yeri; tam yollar dosya adına indirilir, kişisel bilgi ayıklanır
        $tur = $Hata.Exception.GetType().FullName
        $yigin = @("$($Hata.ScriptStackTrace)" -split "`r?`n" | Where-Object { $_ } | Select-Object -First 8 |
            ForEach-Object { $_ -replace '[a-zA-Z]:\\[^,]*\\([^\\,]+\.ps[dm]?1)', '$1' })
        $konum = if ($Hata.InvocationInfo -and $Hata.InvocationInfo.ScriptName) { "$(Split-Path -Leaf $Hata.InvocationInfo.ScriptName):$($Hata.InvocationInfo.ScriptLineNumber)" } else { '' }
        $event.tags.hata_turu = $tur
        if ($konum) { $event.tags.konum = $konum }
        $event.fingerprint = @('Uptoday',$Bolum,$tur,$(if ($konum) { $konum } else { "$Kod" }))
        $event.exception = @{ values=@(@{ type=$tur; value=(Hide-KisiselBilgi $Hata.Exception.Message) }) }
        $event.extra = @{ yigin=(Hide-KisiselBilgi ($yigin -join "`n") 1500) }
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
        "[$($_.Tur)] $(Hide-KisiselBilgi "$($_.Metin)")" })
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

function Send-SentryZarfi([string]$Zarf) {
    try {
        Add-Type -AssemblyName System.Net.Http -ErrorAction Stop
        $handler = New-Object System.Net.Http.HttpClientHandler
        $handler.AllowAutoRedirect = $false; $handler.UseCookies = $false
        $http = New-Object System.Net.Http.HttpClient($handler)
        $http.Timeout = [timespan]::FromSeconds(10)
        $content = New-Object System.Net.Http.StringContent($Zarf,[Text.Encoding]::UTF8,'application/x-sentry-envelope')
        # Otomatik bakımda süreç hemen kapanır; gönderimin bitmesini bekle (en çok 10 sn)
        try { $r = $http.PostAsync($script:HataEndpoint,$content).GetAwaiter().GetResult(); try { return [bool]$r.IsSuccessStatusCode } finally { $r.Dispose() } }
        finally { $content.Dispose(); $http.Dispose() }
    } catch { return $false }
}

function Send-BakimOzeti($Sonuc) {
    try {
        if (-not (Get-BakimAyarlari).GeriBildirimIzni) { return $false }
        return (Send-SentryZarfi (New-BakimOzeti $Sonuc))
    } catch { return $false }
}

function Open-DonanimGeriBildirimKaydi {
    [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Uptoday\DonanimGeriBildirim')
}

function Test-EskiDonanimGonderimi([string]$Imza, [datetime]$Simdi) {
    $kullaniciKoku = try { Get-UptodayUserHistoryFolder } catch { $null }
    foreach ($klasor in @((Get-VeriKlasoru), $kullaniciKoku)) {
        if (-not $klasor) { continue }
        try {
            $dosya = Get-Item -LiteralPath (Join-Path $klasor 'DonanimGeriBildirim.json') -Force -ErrorAction Stop
            if ($dosya -isnot [IO.FileInfo] -or $dosya.Length -gt 8KB -or
                ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
            $kayit = Get-Content -LiteralPath $dosya.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $zaman = ($kayit.Tarih -as [datetimeoffset]).UtcDateTime
            if ($kayit.Surum -ceq $script:Surum -and $kayit.Imza -ceq $Imza -and
                $zaman -and $zaman -ge $Simdi.AddDays(-7) -and $zaman -le $Simdi) { return $true }
        } catch {}
    }
    return $false
}

function Send-DonanimGeriBildirimi {
    param($Aygitlar)
    $kilit = $null; $anahtar = $null; $sahip = $false
    try {
        if ($env:GITHUB_ACTIONS -eq 'true' -or -not (Get-BakimAyarlari).GeriBildirimIzni) { return }
        if (-not $PSBoundParameters.ContainsKey('Aygitlar')) {
            $Aygitlar = Get-PnpDevice -PresentOnly -ErrorAction Stop
        }
        $adaylar = @(Get-DonanimGeriBildirimAdaylari $Aygitlar |
            Sort-Object Neden,Kimlik -Unique | Select-Object -First 20)
        if (-not $adaylar.Count) { return }

        $kimlik = [Security.Principal.WindowsIdentity]::GetCurrent().User
        $kilit = Open-TekKopyaKilidi "Global\Uptoday.DonanimGeriBildirim.$($kimlik.Value)" -Kullanici $kimlik
        try { $sahip = $kilit.WaitOne(0) } catch [Threading.AbandonedMutexException] { $sahip = $true }
        if (-not $sahip) { return }

        $anahtar = Open-DonanimGeriBildirimKaydi
        $simdi = [datetime]::UtcNow
        $gecmis = $anahtar.GetValue('Gonderimler')
        $kayitlar = @(if ($gecmis -is [string] -and $gecmis.Length -le 16KB) {
            try { ($gecmis | ConvertFrom-Json -ErrorAction Stop).Kayitlar } catch {}
        })
        $gecerli = @(foreach ($kayit in $kayitlar) {
            $zaman = ($kayit.Tarih -as [datetimeoffset]).UtcDateTime
            if ($kayit.Surum -ceq $script:Surum -and $kayit.Ozet -cmatch '\A[A-F0-9]{64}\z' -and
                $zaman -and $zaman -ge $simdi.AddDays(-7) -and $zaman -le $simdi) { $kayit }
        })
        $imza = @($adaylar | ForEach-Object { "$($_.Neden):$($_.Kimlik)" }) -join ';'
        $akis = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($imza))
        try { $ozet = (Get-FileHash -InputStream $akis -Algorithm SHA256 -ErrorAction Stop).Hash }
        finally { $akis.Dispose() }
        if ($ozet -cin @($gecerli.Ozet) -or (Test-EskiDonanimGonderimi $imza $simdi)) { return }

        $id = [guid]::NewGuid().ToString('N')
        $timestamp = $simdi.ToString('o')
        $olay = @{
            event_id=$id; timestamp=$timestamp; platform='other'; level='info'; release="Uptoday@$script:Surum"
            message='Uptoday: Donanım eşleştirme geri bildirimi'
            tags=@{tur='donanim_eslestirme'}
            fingerprint=@('Uptoday','donanim_eslestirme')
            extra=@{aygitlar=$adaylar}
            user=@{ip_address=$null}
        }
        $payload = $olay | ConvertTo-Json -Depth 5 -Compress
        $header = @{event_id=$id;dsn=$script:HataDsn;sent_at=$timestamp} | ConvertTo-Json -Compress
        $item = @{type='event';length=[Text.Encoding]::UTF8.GetByteCount($payload)} | ConvertTo-Json -Compress
        if (Send-SentryZarfi (@($header,$item,$payload,'') -join [char]10)) {
            $kayit = @{Surum=$script:Surum; Ozet=$ozet; Tarih=[datetime]::UtcNow.ToString('o')}
            $son = @($kayit) + @($gecerli | Select-Object -First 31)
            $anahtar.SetValue('Gonderimler', (@{Kayitlar=$son} | ConvertTo-Json -Depth 4 -Compress), [Microsoft.Win32.RegistryValueKind]::String)
        }
    } catch {
        # Geri bildirim hatası taramayı veya bakımı başarısız saydırmaz.
        return
    } finally {
        if ($anahtar) { $anahtar.Dispose() }
        if ($sahip) { $kilit.ReleaseMutex() }
        if ($kilit) { $kilit.Dispose() }
    }
}

function Send-HataRaporu {
    param([ValidateSet('Arayuz','ArkaPlan','Baslangic','Otomatik','GeriYukleme','WindowsUpdate','Surucu','Uygulama','Saglik','Temizlik','Rapor','Test')][string]$Bolum,[int]$Kod=0,
          [System.Management.Automation.ErrorRecord]$Hata,[switch]$Bekle)
    try {
        if (-not (Get-BakimAyarlari).GeriBildirimIzni) { return $false }
        if ($Hata -and -not $Kod) { $Kod = $Hata.Exception.HResult }
        # Aynı hatayı 15 dakikada bir kez gönder; farklı hatalar (tür/yer) aynı genel kodu taşısa da ayrı sayılır
        $anahtar = "$Bolum/$Kod/$(if ($Hata) { "$($Hata.Exception.GetType().Name)/$($Hata.InvocationInfo.ScriptName):$($Hata.InvocationInfo.ScriptLineNumber)" })"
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
        $envelope = New-HataRaporu -Bolum $Bolum -Kod $Kod -Hata $Hata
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
    if (-not $SonBakim) { return (Get-UptodayText 'Henüz bakım kaydı yok.' 'No maintenance recorded yet.') }
    $parcalar = New-Object 'System.Collections.Generic.List[string]'
    if ($SonBakim.Hata -gt 0) {
        $errorLabel = if ($SonBakim.Hata -eq 1) { 'error' } else { 'errors' }
        $parcalar.Add((Get-UptodayText "$($SonBakim.Hata) hata" "$($SonBakim.Hata) $errorLabel"))
    }
    if ($SonBakim.Uyari -gt 0) {
        $warningLabel = if ($SonBakim.Uyari -eq 1) { 'warning' } else { 'warnings' }
        $parcalar.Add((Get-UptodayText "$($SonBakim.Uyari) uyarı" "$($SonBakim.Uyari) $warningLabel"))
    }
    if ($SonBakim.BekleyenSayisi -gt 0) {
        $updateLabel = if ($SonBakim.BekleyenSayisi -eq 1) { 'application update' } else { 'application updates' }
        $parcalar.Add((Get-UptodayText "$($SonBakim.BekleyenSayisi) uygulama güncellemesi bulundu" "$($SonBakim.BekleyenSayisi) $updateLabel found"))
    }
    if ($parcalar.Count) { return ($parcalar.ToArray() -join ' · ') }
    if ($null -ne $SonBakim.Hata -and $null -ne $SonBakim.Uyari -and $null -ne $SonBakim.BekleyenSayisi) {
        return (Get-UptodayText 'Bakımda bildirilen sorun yok.' 'Maintenance reported no issues.')
    }
    return (Get-UptodayText 'Sonuç ayrıntıları bulunamadı.' 'Result details are unavailable.')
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
