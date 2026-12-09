function Assert-ResmiStoreKaynagi([string]$Yol) {
    $cikti = @(& $Yol source export --name msstore 2>$null)
    if ($LASTEXITCODE -ne 0) { throw 'Microsoft Store kaynağı okunamadı.' }
    $kaynak = ($cikti -join [Environment]::NewLine) | ConvertFrom-Json -ErrorAction Stop
    $adres = $null
    if (@($kaynak).Count -ne 1 -or $kaynak.Name -ne 'msstore' -or
        $kaynak.Type -ne 'Microsoft.Rest' -or $kaynak.Identifier -ne 'StoreEdgeFD' -or
        'Trusted' -notin $kaynak.TrustLevel -or
        -not [uri]::TryCreate([string]$kaynak.Arg, [UriKind]::Absolute, [ref]$adres) -or
        $adres.Scheme -ne 'https' -or $adres.IdnHost -ne 'storeedgefd.dsx.mp.microsoft.com' -or
        -not $adres.IsDefaultPort -or $adres.UserInfo) {
        throw 'WinGet msstore kaynağının resmi Microsoft Store kaynağı olduğu doğrulanamadı.'
    }
}

function ConvertTo-StoreSurumu([string]$Surum) {
    if ($Surum -match '^\d+(?:\.\d+){1,3}$') {
        $parcalar = $Surum.Split('.')
        $tam = ($parcalar + (@('0') * (4 - $parcalar.Count))) -join '.'
        try { [version]$tam } catch { }
    }
}

function Get-StoreSabitlemeNedeni([string]$Yol, [string]$Id) {
    $satirlar = @(& $Yol pin list --disable-interactivity --authentication-mode silent --output-locale en-US 2>$null)
    if ($LASTEXITCODE -ne 0) { return 'WinGet sabitleme durumu doğrulanamadı.' }
    $kimlik = '(?:^|\s)' + [regex]::Escape($Id) + '(?:\s|$)'
    if ($satirlar -match $kimlik) { return 'Paket WinGet üzerinden sabitlendi. Otomatik güncelleme atlandı.' }
    if ($satirlar -match '^There are no pins configured\.\s*$') { return }

    # Paket ailesine göre sabitlenen kayıtlar Store ürün kimliğinden ayrı gösterilebilir.
    $baslik = @($satirlar | Where-Object { $_ -match '^Name\s+Id\s+Version\s+Source\s+Pin Type' } | Select-Object -First 1)
    if (-not $baslik.Count) { return 'WinGet sabitleme durumu doğrulanamadı.' }
    $kaynakBas = $baslik[0].IndexOf('Source')
    $turBas = $baslik[0].IndexOf('Pin Type')
    $tablo = @($satirlar | Select-Object -Skip ([array]::IndexOf($satirlar, $baslik[0]) + 2) |
        Where-Object { $_.Trim() })
    if (-not $tablo.Count) { return 'WinGet sabitleme durumu doğrulanamadı.' }
    foreach ($satir in $tablo) {
        if ($satir.Length -lt $turBas -or $satir.Substring($kaynakBas, $turBas - $kaynakBas).Trim() -notin 'winget','msstore') {
            return 'Kurulu paket kimliğine bağlı WinGet sabitlemeleri ayrıştırılamadı.'
        }
    }
}

function Invoke-TekStoreGuncellemesi([string]$Yol, $Paket) {
    $kurulu = Get-KuruluPaketSurumu $Yol $Paket.Id 'msstore' -Etkilesimsiz
    $Paket.OncekiSurum = $kurulu
    $onceki = ConvertTo-StoreSurumu $kurulu
    $hedef = ConvertTo-StoreSurumu $Paket.HedefSurum
    if (-not $onceki -or $onceki -ne (ConvertTo-StoreSurumu $Paket.TaramaSurumu) -or $hedef -le $onceki) {
        $Paket.Durum = 'Atlandı'
        $Paket.Neden = 'Kurulu sürüm değişti veya yeniden doğrulanamadı.'
        return
    }
    $engel = Get-StoreSabitlemeNedeni $Yol $Paket.Id
    if ($engel) {
        $Paket.Durum = 'Atlandı'
        $Paket.Neden = $engel
        return
    }

    # Store kataloğundaki Win32 yükleyicilere geçme ve otomatik sözleşme onayı verme.
    $arguman = @('upgrade', '--id', $Paket.Id, '--exact', '--source', 'msstore',
        '--installer-type', 'msstore', '--scope', 'user', '--version', $Paket.HedefSurum,
        '--silent', '--disable-interactivity', '--authentication-mode', 'silent', '--skip-dependencies')
    $kod = & {
        $ErrorActionPreference = 'Continue'
        Invoke-Harici $Yol $arguman -Sessiz
    }
    $Paket.WinGetKodu = '0x{0:X8}' -f [int]$kod
    if ($kod -eq 0) {
        for ($i = 0; $i -lt 2; $i++) {
            if ($i) { Start-Sleep -Seconds 2 }
            $Paket.SonrakiSurum = Get-KuruluPaketSurumu $Yol $Paket.Id 'msstore' -Etkilesimsiz
            $sonraki = ConvertTo-StoreSurumu $Paket.SonrakiSurum
            if ($sonraki -and $sonraki -ge $hedef -and $sonraki -gt $onceki) {
                $Paket.Durum = 'Güncellendi'
                $Paket.Neden = 'Kurulu sürüm güncellemeden sonra doğrulandı.'
                return
            }
        }
        $Paket.Durum = 'Doğrulanamadı'
        $Paket.Neden = 'WinGet başarılı döndü ancak yeni kurulu sürüm doğrulanamadı.'
        return
    }
    $Paket.Durum = 'Atlandı'
    $Paket.Neden = switch ($Paket.WinGetKodu) {
        '0x8A150010' { 'Bu paket için uyumlu Microsoft Store yükleyicisi bulunamadı.' }
        '0x8A150019' { 'Paket yönetici izni gerektiriyor.' }
        { $_ -in '0x8A15001B','0x8A15001C','0x8A15003A' } { 'Microsoft Store veya paket Windows ilkesiyle engellendi.' }
        { $_ -in '0x8A150041','0x8A150042','0x8A150046','0x8A150076','0x8A150078' } { 'Microsoft Store kullanıcı onayı veya etkileşimi istiyor.' }
        '0x8A150068' { 'Paket WinGet üzerinden sabitlendi.' }
        { $_ -in '0x8A150101','0x8A150103','0x8A150111','0x80073D02' } { 'Uygulama veya bir dosyası kullanımda.' }
        '0x8A150102' { 'Başka bir uygulama kurulumu sürüyor.' }
        '0x8A15002B' { 'Store artık uygulanabilir bir güncelleme sunmuyor.' }
        '0x8A150002' { 'Bu WinGet sürümü sessiz Store güncelleme seçeneklerini desteklemiyor.' }
        default {
            $Paket.Durum = 'Başarısız'
            'WinGet veya Store güncellemeyi tamamlayamadı.'
        }
    }
}

function Invoke-SessizStoreGuncellemeleri {
    param([Parameter(Mandatory)][string]$RaporKlasoru)
    [void][IO.Directory]::CreateDirectory($RaporKlasoru)
    $simdi = [DateTime]::UtcNow
    $dosya = Join-Path $RaporKlasoru ('Store-' + $simdi.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    $rapor = [ordered]@{
        Bicim = 1
        BaslangicUtc = $simdi.ToString('o')
        BitisUtc = $null
        Kapsam = 'WinGet tarafından msstore kaynağında gösterilen güncelleme adayları. Eşleştirilemeyen veya WinGet tarafından gizlenen paketler listelenmez.'
        Durum = 'Taranıyor'
        Neden = $null
        Paketler = @()
    }
    Save-SessizGuncellemeRaporu $rapor $dosya
    try {
        $yol = Get-WingetYolu
        if (-not $yol) { throw 'WinGet (Uygulama Yükleyicisi) bulunamadı.' }
        Assert-ResmiStoreKaynagi $yol
        $adaylar = @(Get-WingetTablosu -Kaynak msstore -StoreGuncelleme)
        foreach ($aday in $adaylar) {
            $rapor.Paketler += [ordered]@{
                Id = $aday.Id
                Ad = $aday.Ad
                TaramaSurumu = $aday.Kurulu
                HedefSurum = $aday.Yeni
                OncekiSurum = $null
                SonrakiSurum = $null
                Durum = 'Bekliyor'
                Neden = $null
                WinGetKodu = $null
            }
        }
        $rapor.Durum = if ($adaylar.Count) { 'İşleniyor' } else { 'Bu kapsamda güncelleme bulunmadı' }
        $adetler = @{}
        foreach ($aday in $adaylar) {
            $kimlik = [string]$aday.Id
            $adetler[$kimlik] = [int]$adetler[$kimlik] + 1
        }
        foreach ($paket in $rapor.Paketler) {
            $engel = if ($paket.Id -notmatch '^[0-9A-Z]{12}$') { 'Store paket kimliği doğrulanamadı.' }
                elseif ($adetler[$paket.Id] -ne 1) { 'Birden fazla kurulu paket aynı Store kimliğiyle eşleşti.' }
                elseif (-not (ConvertTo-StoreSurumu $paket.TaramaSurumu)) { 'Kurulu sürüm karşılaştırılamadı.' }
                elseif (-not (ConvertTo-StoreSurumu $paket.HedefSurum)) { 'Store hedef sürümü doğrulanamadı.' }
            if ($engel) {
                $paket.Durum = 'Atlandı'
                $paket.Neden = $engel
                continue
            }

            $paket.Durum = 'İşleniyor'
            Save-SessizGuncellemeRaporu $rapor $dosya
            try { Invoke-TekStoreGuncellemesi $yol $paket }
            catch { $paket.Durum = 'Doğrulanamadı'; $paket.Neden = $_.Exception.Message }
        }
        if ($adaylar.Count) {
            $rapor.Durum = if (@($rapor.Paketler | Where-Object { $_.Durum -ne 'Güncellendi' }).Count) {
                'Atlanan veya tamamlanamayan paketler var'
            } else { 'Güncellemeler tamamlandı' }
        }
    } catch {
        $rapor.Durum = 'Tamamlanamadı'
        $rapor.Neden = $_.Exception.Message
        throw
    } finally {
        $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
        Save-SessizGuncellemeRaporu $rapor $dosya
        Get-ChildItem -LiteralPath $RaporKlasoru -Filter 'Store-*.json' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^Store-\d{8}T\d{13}Z-[0-9a-f]{32}\.json$' } |
            Sort-Object Name -Descending | Select-Object -Skip 30 |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
    }
}
