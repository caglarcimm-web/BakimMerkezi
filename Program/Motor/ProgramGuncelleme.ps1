# --- Güncelleme denetimi -----------------------------------------------------------------
# GitHub deposu ("kullanıcı/depo"). Boşsa denetim yapılmaz. Sürümler GitHub Releases'ta
# "v4.3" gibi etiketlerle yayımlanır; program yeni sürümü kendisi indirip doğrular ve kurar.
$script:GuncellemeKaynagi = 'caglarcimm-web/Uptoday'
# Eski sürüm ve önbelleklerdeki paket adresleri GitHub yönlendirmesiyle çalışmaya devam eder.
$script:GuncellemeDepolari = @($script:GuncellemeKaynagi, 'caglarcimm-web/BakimMerkezi')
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
    $magaza = Test-UptodayMagazaKurulumu
    $dosyaAdi = if ($magaza) { 'MagazaGuncellemeDenetimi.json' } else { 'GuncellemeDenetimi.json' }
    $kayit = Join-Path $script:Veri $dosyaAdi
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
        if ($magaza) {
            $magazaUrl = "https://github.com/$script:GuncellemeKaynagi/releases/download/v$etiketSurumu/Uptoday-Store-$etiketSurumu.exe"
            if ($etiketSurumu -match '\A\d+\.\d+\.\d+\z' -and ($r.assets | Where-Object { $_.browser_download_url -ceq $magazaUrl -and $_.name -ceq "Uptoday-Store-$etiketSurumu.exe" })) {
                $sonuc = [pscustomobject]@{ Surum = "$yeni"; Adres = "https://github.com/$script:GuncellemeKaynagi/releases/tag/v$etiketSurumu"; Magaza = $true }
            }
        } else {
            $zipler = @($r.assets | Where-Object { $_.name -eq "Uptoday-$etiketSurumu.zip" })
            if ($zipler.Count -ne 1 -or "$($zipler[0].digest)" -notmatch '^sha256:[0-9a-fA-F]{64}$') { throw (Get-UptodayText 'Yeni sürümün doğrulanabilir güncelleme paketi henüz hazır değil.' 'A verifiable update package for the new version is not available yet.') }
            $zip = $zipler[0]
            $sonuc = [pscustomobject]@{ Surum = "$yeni"; Adres = "$($r.html_url)"; Notlar = "$($r.body)"
                                    ZipAdres = "$($zip.browser_download_url)"; ZipOzet = "$($zip.digest)" -replace '^sha256:', '' }
        }
    }
    if (-not $script:SaltOkunur) {
        try { @{ Tarih = (Get-Date).ToString('s'); Sonuc = $sonuc } | ConvertTo-Json -Depth 3 | Set-Content $kayit -Encoding UTF8 } catch {}
    }
    return $sonuc
}
# Yeni sürümü indirir, doğrular ve geçici klasöre açar; kurulum betiğinin yolunu döndürür.
# Kurulumu ayrı bir işlem yapar (Kurulum.ps1 -Sessiz): bu program kapanınca dosyaları değiştirir ve yeniden açar.
function Get-GuncellemePaketi {
    param([Parameter(Mandatory)]$Yeni)
    if (Test-UptodayMagazaKurulumu) { throw (Get-UptodayText 'Bu kurulum için imzalı Microsoft Store kurucusunu kullanın.' 'Use the signed Microsoft Store installer for this installation.') }
    $adres = [uri]"$($Yeni.ZipAdres)"
    # Yalnızca GitHub'dan, bu programın kendi deposundan indir
    if ($adres.Scheme -ne 'https' -or $adres.Host -ne 'github.com' -or
        -not ($script:GuncellemeDepolari | Where-Object { $adres.AbsolutePath.StartsWith("/$_/releases/download/", [StringComparison]::OrdinalIgnoreCase) })) {
        throw (Get-UptodayText "Güncelleme dosyası beklenmeyen bir adreste: $adres" "Unexpected update file address: $adres")
    }
    if ($Yeni.ZipOzet -notmatch '^[0-9a-fA-F]{64}$') { throw (Get-UptodayText 'Güncelleme dosyasının doğrulama özeti (SHA-256) yok; güvenlik için otomatik kurulmadı.' 'The update has no SHA-256 checksum, so Uptoday skipped automatic installation.') }

    $klasor = Join-Path $script:Veri ('Guncelleme-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $klasor -ErrorAction Stop | Out-Null
    try {
        $zip = Join-Path $klasor 'paket.zip'
        Bilgi (Get-UptodayText "İndiriliyor: Uptoday $($Yeni.Surum)" "Downloading Uptoday $($Yeni.Surum)")
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $eskiIlerleme = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'   # PS 5.1'de ilerleme çubuğu indirmeyi çok yavaşlatır
        try { Invoke-WebRequest -Uri $adres -OutFile $zip -UserAgent 'Uptoday' -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop }
        finally { $ProgressPreference = $eskiIlerleme }

        $ozet = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
        if ($ozet -ne $Yeni.ZipOzet.ToUpperInvariant()) { throw (Get-UptodayText 'İndirilen dosya doğrulanamadı (SHA-256 eşleşmedi). Güncelleme kurulmadı.' 'The downloaded file did not match the SHA-256 checksum. The update was skipped.') }
        Tamam (Get-UptodayText 'İndirilen dosya doğrulandı.' 'Download verified.')

        $acik = Join-Path $klasor 'dosyalar'
        Expand-Archive -LiteralPath $zip -DestinationPath $acik -Force -ErrorAction Stop
        foreach ($gerekli in 'Uptoday.exe', 'OKUBENI.txt', 'Program\Kurulum.ps1', 'Program\Uptoday.ps1', 'Program\Motor\UptodayMotoru.psm1', 'Program\Arayuz\Arayuz.ps1', 'Program\Arayuz\AnaPencere.xaml', 'Program\Arayuz\Xaml.en.json', 'Program\Motor\Dil.ps1') {
            if (-not (Test-Path -LiteralPath (Join-Path $acik $gerekli) -PathType Leaf)) { throw (Get-UptodayText "Güncelleme paketi eksik: $gerekli" "Update package is missing: $gerekli") }
        }
        $surum = ConvertTo-UcParcaliSurum $Yeni.Surum
        $motorMetni = Get-Content -LiteralPath (Join-Path $acik 'Program\Motor\UptodayMotoru.psm1') -Raw -Encoding UTF8 -ErrorAction Stop
        if (-not $surum -or $motorMetni -notmatch '\$script:Surum\s*=\s*''([^'']+)''' -or (ConvertTo-UcParcaliSurum $Matches[1]) -ne $surum) { throw (Get-UptodayText 'Güncelleme paketinin sürümü uyuşmuyor.' 'The update package version does not match.') }
        $beklenen = '{0}.{1}.{2}.0' -f $surum.Major,$surum.Minor,$surum.Build
        if ((Get-Item -LiteralPath (Join-Path $acik 'Uptoday.exe') -ErrorAction Stop).VersionInfo.FileVersion -ne $beklenen) { throw (Get-UptodayText 'Güncelleme EXE sürümü uyuşmuyor.' 'The update executable version does not match.') }
        Get-ChildItem -LiteralPath $acik -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
        return (Join-Path $acik 'Program\Kurulum.ps1')
    } catch {
        Remove-GuncellemeKlasoru $klasor
        throw
    }
}

function Remove-GuncellemeKlasoru([string]$Klasor) {
    $oge = Get-Item -LiteralPath $Klasor -Force -ErrorAction SilentlyContinue
    if ($oge -and $oge.PSIsContainer -and $oge.Parent.FullName -ieq $script:Veri -and
        $oge.Name -match '^Guncelleme-[0-9a-f]{32}$' -and -not ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $oge.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}
