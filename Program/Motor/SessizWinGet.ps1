function Assert-ResmiWinGetKaynagi([string]$Yol, [string]$Kaynak) {
    $beklenen = @{
        msstore = @{ Tur = 'Microsoft.Rest'; Kimlik = 'StoreEdgeFD'; Sunucu = 'storeedgefd.dsx.mp.microsoft.com'; Yol = '^/v\d+(?:\.\d+)?/?$' }
        winget = @{ Tur = 'Microsoft.PreIndexed.Package'; Kimlik = 'Microsoft.Winget.Source_8wekyb3d8bbwe'; Sunucu = 'cdn.winget.microsoft.com'; Yol = '^/cache/?$' }
    }[$Kaynak]
    $cikti = @(& $Yol source export --name $Kaynak 2>$null)
    if ($LASTEXITCODE -ne 0) { throw [ComponentModel.Win32Exception]::new($LASTEXITCODE, "WinGet kaynağı okunamadı: $Kaynak.") }
    $tanim = ($cikti -join [Environment]::NewLine) | ConvertFrom-Json -ErrorAction Stop
    $adres = $null
    if (@($tanim).Count -ne 1 -or $tanim.Name -ne $Kaynak -or
        $tanim.Type -ne $beklenen.Tur -or $tanim.Identifier -ne $beklenen.Kimlik -or
        'Trusted' -notin $tanim.TrustLevel -or
        -not [uri]::TryCreate([string]$tanim.Arg, [UriKind]::Absolute, [ref]$adres) -or
        $adres.Scheme -ne 'https' -or $adres.IdnHost -ne $beklenen.Sunucu -or $adres.AbsolutePath -notmatch $beklenen.Yol -or
        -not $adres.IsDefaultPort -or $adres.UserInfo -or $adres.Query -or $adres.Fragment) {
        throw "WinGet kaynağının resmi Microsoft kaynağı olduğu doğrulanamadı: $Kaynak."
    }
}

function ConvertTo-SayisalPaketSurumu([string]$Surum) {
    if ($Surum -match '^\d+(?:\.\d+){1,3}$') {
        $parcalar = $Surum.Split('.')
        $tam = ($parcalar + (@('0') * (4 - $parcalar.Count))) -join '.'
        try { [version]$tam } catch { }
    }
}

function Get-WinGetSabitlemeNedeni([string]$Yol, [string]$Id, [string]$Kaynak) {
    $satirlar = @(& $Yol pin list --source $Kaynak --disable-interactivity --authentication-mode silent --output-locale en-US 2>$null)
    if (Get-ArkaPlanGeciciNedeni $LASTEXITCODE) {
        throw [ComponentModel.Win32Exception]::new($LASTEXITCODE, 'WinGet sabitleme durumu geçici olarak okunamadı.')
    }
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

function Get-SessizProgramKurucu([string]$Yol, $Paket) {
    $satirlar = @(& $Yol show --id $Paket.Id --exact --source winget --version $Paket.HedefSurum --scope user --disable-interactivity --authentication-mode silent --output-locale en-US 2>$null)
    if (Get-ArkaPlanGeciciNedeni $LASTEXITCODE) {
        throw [ComponentModel.Win32Exception]::new($LASTEXITCODE, 'Yükleyici bilgisi geçici olarak okunamadı.')
    }
    if ($LASTEXITCODE -ne 0) { return }
    $tur = @($satirlar | ForEach-Object { if ($_ -match '^\s*Installer Type:\s*(msix|appx|msi|wix)\s*$') { $Matches[1] } })
    $ozet = @($satirlar -match '^\s*Installer SHA256:\s*[a-f0-9]{64}\s*$')
    $adres = @($satirlar -match '^\s*Installer Url:\s*https://\S+\s*$')
    if ($tur.Count -eq 1 -and $ozet.Count -eq 1 -and $adres.Count -eq 1) { return $tur[0] }
}

function Test-WinGetKurulumSonrasiYenidenBaslatma([string]$Kod) {
    $Kod -in '0x8A150109','0x8A15010B','0x00000BC2','0x00000669'
}

function Test-BekleyenWinGetPaketi($Paket) {
    if ($Paket.Durum -notin 'Sürüm doğrulaması bekliyor','Doğrulanamadı' -or
        -not (Test-WinGetKurulumSonrasiYenidenBaslatma $Paket.WinGetKodu)) { return $false }
    if (-not $Paket.DogrulamaUtc) { return $true }

    # 5.7.12, ilk eski sürüm okumasını kesin sonuç olarak yazıyordu.
    if ($Paket.EskiSurumIlkKontrolUtc -or $Paket.Durum -ne 'Doğrulanamadı') { return $false }
    $etkin = ConvertTo-SayisalPaketSurumu $Paket.SonrakiSurum
    $hedef = ConvertTo-SayisalPaketSurumu $Paket.HedefSurum
    return [bool]($etkin -and $hedef -and $etkin -lt $hedef)
}

function Get-SessizWinGetKimlikDeseni([string]$Kaynak) {
    if ($Kaynak -eq 'winget') { '^[A-Za-z0-9][A-Za-z0-9_-]*(?:\.[A-Za-z0-9][A-Za-z0-9_-]*)+$' }
    else { '^[0-9A-Za-z]{12}$' }
}

function Get-WinGetAdayEngeli([string]$Kaynak, [string]$Id, [string]$Kurulu, [string]$Yeni, [int]$Adet) {
    $kimlikDeseni = Get-SessizWinGetKimlikDeseni $Kaynak
    $program = $Kaynak -eq 'winget'
    if ($Id -cnotmatch $kimlikDeseni) { 'Paket kimliği doğrulanamadı.' }
    elseif ($program -and $Id -match '(?:[._-])(preview|beta|alpha|insiders?|canary|nightly)(?:[._-]|$)') { 'Önizleme veya test kanalı otomatik güncellenmez.' }
    elseif ($Adet -ne 1) { 'Birden fazla kurulu paket aynı kaynak kimliğiyle eşleşti.' }
    elseif (-not (ConvertTo-SayisalPaketSurumu $Kurulu)) { 'Kurulu sürüm karşılaştırılamadı.' }
    elseif (-not (ConvertTo-SayisalPaketSurumu $Yeni)) { 'Hedef sürüm karşılaştırılamadı.' }
}

function Get-WinGetTaramaAdaylari([string]$Kaynak) {
    $liste = @(Get-WingetTablosu -Kaynak $Kaynak)
    $adetler = @{}
    foreach ($p in $liste) { $adetler[[string]$p.Id]++ }
    $haric = @()
    if ($Kaynak -eq 'winget' -and $liste.Count) {
        $kok = if ($script:Veri) { $script:Veri } else { Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday' }
        $haric = @(Read-Liste 'HaricTutulanlar.txt' -Klasor $kok)
    }
    foreach ($p in $liste) {
        $engel = if (Test-Eslesme $p.Id $haric) { 'Hariç tutma listesinde.' }
            else { Get-WinGetAdayEngeli $Kaynak $p.Id $p.Kurulu $p.Yeni $adetler[[string]$p.Id] }
        $p | Add-Member -NotePropertyName Engel -NotePropertyValue $engel -Force -PassThru
    }
}

function Get-SessizWinGetYerelKimligi([string]$Yol, [string]$Kaynak, [string]$Id) {
    $argumanlar = @('list','--id',$Id,'--exact','--source',$Kaynak,'--details',
        '--disable-interactivity','--authentication-mode','silent','--output-locale','en-US')
    if ($Kaynak -eq 'winget') { $argumanlar += @('--scope','user') }
    try { $satirlar = @(& $Yol @argumanlar 2>$null | ForEach-Object { "$_".Trim() }) } catch { return }
    if ($LASTEXITCODE -ne 0 -or @($satirlar -match ('\[' + [regex]::Escape($Id) + '\]$')).Count -ne 1) { return }
    $aileler = @($satirlar -cmatch '^Package Family Name:')
    if ($aileler.Count -eq 1 -and $aileler[0] -cmatch '^Package Family Name:\s*([A-Za-z0-9.-]+_[A-Za-z0-9]+)$') {
        return 'pfn:' + $Matches[1]
    }
    $yerel = @($satirlar -cmatch '^Local Identifier:')
    if (-not $aileler.Count -and $yerel.Count -eq 1 -and
        $yerel[0] -cmatch '^Local Identifier:\s*(ARP\\(?:User|Machine)\\[A-Za-z0-9]+\\[^\\\p{C}]+)$') {
        return $Matches[1]
    }
}

function Get-DigerBekleyenWinGetKimlikleri([string]$Yol, [string]$Kaynak, [string]$Klasor) {
    $onek = if ($Kaynak -eq 'winget') { 'Programlar-' } else { 'Store-' }
    $desen = Get-SessizWinGetKimlikDeseni $Kaynak
    $paketler = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($dosya in Get-GuncellemeKayitDosyalari $Klasor $onek -Sinir 0) {
        try { $kayit = Read-GuncellemeKaydi $dosya } catch { continue }
        foreach ($paket in $kayit.Paketler) {
            if ($paket.Id -cmatch $desen -and (Test-BekleyenWinGetPaketi $paket)) { [void]$paketler.Add($paket.Id) }
        }
    }
    $yerel = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $sonuc = @{ Yerel=$yerel; Belirsiz=$false }
    if ($paketler.Count) {
        try { Assert-ResmiWinGetKaynagi $Yol $Kaynak } catch { $sonuc.Belirsiz = $true; return $sonuc }
        foreach ($id in $paketler) {
            $kimlik = Get-SessizWinGetYerelKimligi $Yol $Kaynak $id
            if (-not $kimlik) { $sonuc.Belirsiz = $true; break }
            [void]$yerel.Add($kimlik)
        }
    }
    return $sonuc
}

function Get-SessizWinGetRaporDosyalari([string]$Klasor, [string]$Onek, [switch]$SinirDisindakiler) {
    $korunanDosyalar = [Collections.Generic.List[IO.FileInfo]]::new()
    $simdi = [DateTime]::UtcNow
    $korumaBaslangici = $simdi.AddHours(-24)
    $tamamlanan = @(foreach ($dosya in Get-GuncellemeKayitDosyalari $Klasor $Onek -Sinir 0) {
        $kayit = try { Read-GuncellemeKaydi $dosya } catch { $null }
        if ($kayit.Paketler | Where-Object { Test-BekleyenWinGetPaketi $_ } | Select-Object -First 1) {
            $korunanDosyalar.Add($dosya)
            continue
        }
        $zaman = ConvertTo-GuncellemeZamani $kayit.BaslangicUtc
        if (-not $zaman) { $zaman = $dosya.LastWriteTimeUtc }
        # Geç doğrulanan bir kayıt, özgün kurulum tarihi değişmeden saklama süresi kazanır.
        $yeniDogrulandi = $false
        foreach ($paket in $kayit.Paketler) {
            $dogrulama = ConvertTo-GuncellemeZamani $paket.DogrulamaUtc
            if ($dogrulama -gt $zaman) { $zaman = $dogrulama }
            if ($paket.Durum -eq 'Güncellendi' -and $dogrulama -ge $korumaBaslangici -and $dogrulama -le $simdi) {
                $yeniDogrulandi = $true
            }
        }
        if ($yeniDogrulandi) {
            $korunanDosyalar.Add($dosya)
            continue
        }
        [pscustomobject]@{ Dosya=$dosya; Zaman=$zaman }
    })
    $sirali = $tamamlanan | Sort-Object Zaman, @{ Expression = { $_.Dosya.Name } } -Descending
    if ($SinirDisindakiler) { $sirali | Select-Object -Skip 30 | ForEach-Object Dosya }
    else {
        $korunanDosyalar
        $sirali | Select-Object -First 30 | ForEach-Object Dosya
    }
}

function Complete-BekleyenWinGetDogrulamasi([string]$Yol, [string]$Kaynak, [string]$RaporKlasoru, [string]$Onek, [string]$KimlikDeseni, $Deneme) {
    $acilis = Get-WindowsAcilisZamani
    foreach ($dosya in Get-GuncellemeKayitDosyalari $RaporKlasoru ($Onek + '-') -Sinir 0) {
        try { $r = Read-GuncellemeKaydi $dosya } catch { continue }
        $zaman = ConvertTo-GuncellemeZamani $r.BitisUtc
        if (-not $zaman) { $zaman = ConvertTo-GuncellemeZamani $r.BaslangicUtc }

        $degisti = $false
        foreach ($p in $r.Paketler) {
            if ($p.Id -cnotmatch $KimlikDeseni -or -not (Test-BekleyenWinGetPaketi $p)) { continue }

            $hedef = ConvertTo-SayisalPaketSurumu $p.HedefSurum
            $onceki = ConvertTo-SayisalPaketSurumu $p.OncekiSurum
            if (-not $hedef -or -not $onceki -or $hedef -le $onceki) { continue }

            # Doğrulama sonucu değişse bile bu görev önceden işlenmiş paketi tekrar kurmaz.
            $p.Id
            if (-not $acilis -or $acilis -le $zaman) {
                if ($Deneme) { $Deneme.YenidenBaslat = $true }
                continue
            }

            $surum = Get-KuruluPaketSurumu $Yol $p.Id $Kaynak -Etkilesimsiz -KullaniciKapsami:($Kaynak -eq 'winget')
            $etkin = ConvertTo-SayisalPaketSurumu $surum
            if (-not $etkin) { continue }
            $p.SonrakiSurum = $surum
            $degisti = $true
            $kontrolUtc = [DateTime]::UtcNow.ToString('o')
            if ($etkin -lt $hedef -and -not ($p.EskiSurumIlkKontrolUtc -or $p.DogrulamaUtc)) {
                $p | Add-Member -NotePropertyName EskiSurumIlkKontrolUtc -NotePropertyValue $kontrolUtc -Force
                $p.Durum = 'Sürüm doğrulaması bekliyor'
                $p.Neden = "Kurulu sürüm hâlâ $surum. Hedef sürüm ($($p.HedefSurum)) sonraki görevde tekrar kontrol edilecek."
                continue
            }
            if ($p.DogrulamaUtc -and -not $p.EskiSurumIlkKontrolUtc) {
                $p | Add-Member -NotePropertyName EskiSurumIlkKontrolUtc -NotePropertyValue $p.DogrulamaUtc -Force
            }
            $p | Add-Member -NotePropertyName DogrulamaUtc -NotePropertyValue $kontrolUtc -Force
            if ($etkin -eq $hedef) {
                $p.Durum = 'Güncellendi'
                $p.Neden = "Yeniden başlatma sonrasında hedef sürüm ($surum) doğrulandı."
            } else {
                $p.Durum = 'Doğrulanamadı'
                $p.Neden = "Yeniden başlatma sonrasında görünen sürüm $surum. Hedef sürüm $($p.HedefSurum) doğrulanamadı."
            }
        }
        if ($degisti) {
            if ($r.Durum -eq 'Atlanan veya tamamlanamayan paketler var' -and
                -not ($r.Paketler | Where-Object Durum -ne 'Güncellendi')) {
                $r.Durum = 'Güncellemeler tamamlandı'
            }
            Save-SessizGuncellemeRaporu $r $dosya.FullName
        }
    }
}

function Invoke-TekSessizWinGetGuncellemesi([string]$Yol, [string]$Kaynak, $Paket) {
    $program = $Kaynak -eq 'winget'
    $kurulu = Get-KuruluPaketSurumu $Yol $Paket.Id $Kaynak -Etkilesimsiz
    $Paket.OncekiSurum = $kurulu
    $onceki = ConvertTo-SayisalPaketSurumu $kurulu
    $hedef = ConvertTo-SayisalPaketSurumu $Paket.HedefSurum
    if (-not $onceki -or $onceki -ne (ConvertTo-SayisalPaketSurumu $Paket.TaramaSurumu) -or $hedef -le $onceki) {
        $Paket.Durum = 'Atlandı'
        $Paket.Neden = 'Kurulu sürüm değişti veya yeniden doğrulanamadı.'
        return
    }
    $engel = Get-WinGetSabitlemeNedeni $Yol $Paket.Id $Kaynak
    if ($engel) {
        $Paket.Durum = 'Atlandı'
        $Paket.Neden = $engel
        return
    }

    $kurucu = 'msstore'
    if ($program) {
        $kullaniciSurumu = Get-KuruluPaketSurumu $Yol $Paket.Id $Kaynak -Etkilesimsiz -KullaniciKapsami
        if ((ConvertTo-SayisalPaketSurumu $kullaniciSurumu) -ne $onceki) {
            $Paket.Durum = 'Atlandı'
            $Paket.Neden = 'Kurulumun bu kullanıcıya ait olduğu doğrulanamadı.'
            return
        }
        $kurucu = Get-SessizProgramKurucu $Yol $Paket
        if (-not $kurucu) {
            $Paket.Durum = 'Atlandı'
            $Paket.Neden = 'Kullanıcı kapsamında HTTPS ve SHA-256 bilgisi olan desteklenen sessiz yükleyici bulunamadı.'
            return
        }
        $Paket.Yukleyici = $kurucu
    }
    # Kaynağı, sürümü ve kurucu türünü yeniden seçmeye izin verme veya sözleşmeleri otomatik onaylama.
    $arguman = @('upgrade', '--id', $Paket.Id, '--exact', '--source', $Kaynak,
        '--installer-type', $kurucu, '--scope', 'user', '--version', $Paket.HedefSurum,
        '--silent', '--disable-interactivity', '--authentication-mode', 'silent', '--skip-dependencies')
    if ($kurucu -in 'msi','wix') { $arguman += @('--custom','REBOOT=ReallySuppress') }
    $kod = & {
        $ErrorActionPreference = 'Continue'
        Invoke-Harici $Yol $arguman -Sessiz
    }
    $Paket.WinGetKodu = '0x{0:X8}' -f [int]$kod
    if ($kod -eq 0) {
        for ($i = 0; $i -lt 2; $i++) {
            if ($i) { Start-Sleep -Seconds 2 }
            $Paket.SonrakiSurum = Get-KuruluPaketSurumu $Yol $Paket.Id $Kaynak -Etkilesimsiz -KullaniciKapsami:$program
            $sonraki = ConvertTo-SayisalPaketSurumu $Paket.SonrakiSurum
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
        '0x8A150010' { 'Bu paket için uyumlu yükleyici bulunamadı.' }
        '0x8A150019' { 'Paket yönetici izni gerektiriyor.' }
        { $_ -in '0x8A15001B','0x8A15001C','0x8A15003A' } { 'Kaynak veya paket Windows ilkesiyle engellendi.' }
        { $_ -in '0x8A150041','0x8A150042','0x8A150046','0x8A150076','0x8A150078' } { 'Kaynak veya paket kullanıcı onayı ya da etkileşimi istiyor.' }
        '0x8A150068' { 'Paket WinGet üzerinden sabitlendi.' }
        { $_ -in '0x8A150101','0x8A150103','0x8A150111','0x80073D02' } { 'Uygulama veya bir dosyası kullanımda.' }
        { $_ -in '0x8A150102','0x00000652','0x80070652' } { 'Başka bir uygulama kurulumu sürüyor.' }
        { (Get-ArkaPlanGeciciNedeni $_) -eq 'Baglanti' } { 'WinGet güncelleme kaynağına bağlanamadı.' }
        '0x8A15010A' {
            $Paket.Durum = 'Ertelendi'
            'Kurulum başlamadan önce Windows yeniden başlatılmalı.'
        }
        { Test-WinGetKurulumSonrasiYenidenBaslatma $_ } {
            $Paket.Durum = 'Sürüm doğrulaması bekliyor'
            'Kurulum yeniden başlatma bildirdi. Uptoday sonraki açılışta kurulu sürümü kontrol edecek.'
        }
        '0x8A15002B' { 'Kaynak artık uygulanabilir bir güncelleme sunmuyor.' }
        '0x8A150002' { 'Bu WinGet sürümü sessiz güncelleme seçeneklerini desteklemiyor.' }
        default {
            $Paket.Durum = 'Başarısız'
            'WinGet güncellemeyi tamamlayamadı.'
        }
    }
}

function Invoke-SessizStoreGuncellemeleri {
    param([Parameter(Mandatory)][string]$RaporKlasoru, [string]$KilitDosyasi, $Deneme, [string]$DigerRaporKlasoru)
    Invoke-SessizWinGetGuncellemeleri -Kaynak msstore -RaporKlasoru $RaporKlasoru -KilitDosyasi $KilitDosyasi -Deneme $Deneme -DigerRaporKlasoru $DigerRaporKlasoru
}

function Invoke-SessizWinGetGuncellemeleri {
    param(
        [Parameter(Mandatory)][ValidateSet('msstore','winget')][string]$Kaynak,
        [Parameter(Mandatory)][string]$RaporKlasoru,
        [string]$KilitDosyasi,
        [string[]]$HaricTutulanlar = @(),
        $Deneme,
        [string]$DigerRaporKlasoru
    )
    $program = $Kaynak -eq 'winget'
    $onek = if ($program) { 'Programlar' } else { 'Store' }
    $kimlikDeseni = Get-SessizWinGetKimlikDeseni $Kaynak
    [void][IO.Directory]::CreateDirectory($RaporKlasoru)
    $simdi = [DateTime]::UtcNow
    $dosya = Join-Path $RaporKlasoru ($onek + '-' + $simdi.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    if ($Deneme.Elle) { $Deneme.Dosya = [IO.Path]::GetFileName($dosya) }
    $rapor = [ordered]@{
        Toplu = [bool]$Deneme.Elle
        Bicim = 1
        BaslangicUtc = $simdi.ToString('o')
        BitisUtc = $null
        Kapsam = "WinGet tarafından $Kaynak kaynağında gösterilen güncelleme adayları. Eşleştirilemeyen veya WinGet tarafından gizlenen paketler listelenmez."
        HaricTutulanSayisi = 0
        Durum = 'Taranıyor'
        Neden = $null
        Paketler = @()
    }
    Save-SessizGuncellemeRaporu $rapor $dosya
    $kilit = $null
    try {
        if ($Deneme -and -not (Test-ArkaPlanAgBaglantisi)) {
            $rapor.Durum = 'Ertelendi'
            $rapor.Neden = 'Ağ bağlantısı yok.'
            Set-ArkaPlanErteleme $Deneme Baglanti $rapor
            return
        }
        if ($KilitDosyasi) {
            try { $kilit = [IO.File]::Open($KilitDosyasi, 'OpenOrCreate', 'ReadWrite', 'None') }
            catch [IO.IOException] {
                if (($_.Exception.HResult -band 0xffff) -notin 32,33) { throw }
                $rapor.Durum = 'Ertelendi'
                $rapor.Neden = 'Başka bir sessiz uygulama güncellemesi sürüyor.'
                Set-ArkaPlanErteleme $Deneme Kurulum $rapor
                return
            }
        }
        $yol = Get-WingetYolu
        if (-not $yol) { throw 'WinGet (Uygulama Yükleyicisi) bulunamadı.' }
        Assert-ResmiWinGetKaynagi $yol $Kaynak
        $oncekiKurulumKimlikleri = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($kimlik in Complete-BekleyenWinGetDogrulamasi $yol $Kaynak $RaporKlasoru $onek $kimlikDeseni $Deneme) {
            [void]$oncekiKurulumKimlikleri.Add($kimlik)
        }
        $yenidenKurulmayan = 0
        $belirsizAday = 0
        $adaylar = @(Get-WingetTablosu -Kaynak $Kaynak -Etkilesimsiz)
        $digerBekleyen = if ($DigerRaporKlasoru -and $adaylar.Count) {
            $digerKaynak = if ($program) { 'msstore' } else { 'winget' }
            Get-DigerBekleyenWinGetKimlikleri $yol $digerKaynak $DigerRaporKlasoru
        }
        foreach ($aday in $adaylar) {
            if ($program -and (Test-Eslesme $aday.Id $HaricTutulanlar)) {
                $rapor.HaricTutulanSayisi++
                continue
            }
            if ($oncekiKurulumKimlikleri.Contains([string]$aday.Id)) {
                $yenidenKurulmayan++
                continue
            }
            if (($digerBekleyen.Belirsiz -or $digerBekleyen.Yerel.Count) -and $aday.Id -cmatch $kimlikDeseni) {
                $yerelKimlik = if (-not $digerBekleyen.Belirsiz) { Get-SessizWinGetYerelKimligi $yol $Kaynak $aday.Id }
                if (-not $yerelKimlik) { $belirsizAday++; continue }
                if ($digerBekleyen.Yerel.Contains($yerelKimlik)) { $yenidenKurulmayan++; continue }
            }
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
        if ($yenidenKurulmayan) {
            $rapor.Neden = "$yenidenKurulmayan aday önceki kurulumun sürüm doğrulaması kapsamında. Sonuç özgün geçmiş kaydında gösterilir."
        }
        if ($belirsizAday) {
            $rapor.Neden = (@($rapor.Neden, "$belirsizAday adayın diğer kaynaktaki bekleyen kurulumlardan farklı olduğu doğrulanamadı. Kurulum sonraki göreve bırakıldı.") |
                Where-Object { $_ }) -join ' '
        }
        $rapor.Durum = if ($rapor.Paketler.Count) { 'İşleniyor' }
            elseif ($belirsizAday) { 'Ertelendi' }
            elseif ($yenidenKurulmayan) { 'Önceki kurulumlar yeniden denenmedi' }
            elseif ($rapor.HaricTutulanSayisi) { 'Bulunan paketler hariç tutuldu' }
            else { 'Bu kapsamda güncelleme bulunmadı' }
        $adetler = @{}
        foreach ($aday in $adaylar) {
            $kimlik = [string]$aday.Id
            $adetler[$kimlik] = [int]$adetler[$kimlik] + 1
        }
        foreach ($paket in $rapor.Paketler) {
            $engel = Get-WinGetAdayEngeli $Kaynak $paket.Id $paket.TaramaSurumu $paket.HedefSurum $adetler[$paket.Id]
            if ($engel) {
                $paket.Durum = 'Atlandı'
                $paket.Neden = $engel
                continue
            }

            if ($Deneme.Neden) {
                $paket.Durum = 'Ertelendi'
                $paket.Neden = 'Önceki paketin bağlantı veya kurulum engeli devam ediyor.'
                continue
            }
            $paket.Durum = 'İşleniyor'
            Save-SessizGuncellemeRaporu $rapor $dosya
            $gecici = $null
            try {
                Invoke-TekSessizWinGetGuncellemesi $yol $Kaynak $paket
                $gecici = Get-ArkaPlanGeciciNedeni $paket.WinGetKodu
                if ($Deneme -and ((Test-WinGetKurulumSonrasiYenidenBaslatma $paket.WinGetKodu) -or $paket.WinGetKodu -eq '0x8A15010A')) {
                    $Deneme.YenidenBaslat = $true
                    Save-SessizGuncellemeRaporu $rapor $dosya
                }
            } catch {
                $paket.Durum = 'Doğrulanamadı'
                $paket.Neden = $_.Exception.Message
                $gecici = Get-ArkaPlanIstisnaNedeni $_.Exception
            }
            if ($Deneme -and $gecici) {
                if ($paket.WinGetKodu -ne '0x00000000') { $paket.Durum = 'Ertelendi' }
                $rapor.Neden = $paket.Neden
                Set-ArkaPlanErteleme $Deneme $gecici $rapor
            }
        }
        if ($rapor.Paketler.Count) {
            $rapor.Durum = if ($Deneme.Neden) { 'Ertelendi' }
            elseif (@($rapor.Paketler | Where-Object { $_.Durum -ne 'Güncellendi' }).Count) {
                'Atlanan veya tamamlanamayan paketler var'
            } else { 'Güncellemeler tamamlandı' }
        }
    } catch {
        $gecici = Get-ArkaPlanIstisnaNedeni $_.Exception
        $rapor.Neden = $_.Exception.Message
        if ($Deneme -and $gecici) {
            $rapor.Durum = 'Ertelendi'
            Set-ArkaPlanErteleme $Deneme $gecici $rapor
        } else {
            $rapor.Durum = 'Tamamlanamadı'
            throw
        }
    } finally {
        try {
            $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
            Save-SessizGuncellemeRaporu $rapor $dosya
        } finally {
            if ($kilit) { $kilit.Dispose() }
        }
        Get-SessizWinGetRaporDosyalari $RaporKlasoru ($onek + '-') -SinirDisindakiler |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
    }
}
