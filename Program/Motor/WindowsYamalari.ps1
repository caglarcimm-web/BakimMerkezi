function Get-WindowsYamaEngeli($Guncelleme) {
    if ($Guncelleme.Type -ne 1 -or $Guncelleme.IsHidden -or $Guncelleme.IsInstalled -or $Guncelleme.BrowseOnly) {
        return 'Paket uygulanabilir bir zorunlu yazılım güncellemesi değil.'
    }

    $siniflar = @($Guncelleme.Categories | Where-Object Type -eq 'UpdateClassification' | ForEach-Object CategoryID)
    if ('3689bdc8-b205-4af4-8d4a-a63924c5e9d5' -in $siniflar -or
        $Guncelleme.Title -match '\b(preview|insider|beta|firmware|UEFI|BIOS|önizleme|ön izleme)\b' -or
        '890830' -in @($Guncelleme.KBArticleIDs)) {
        return 'Önizleme, sürüm yükseltmesi veya kapsam dışı paket.'
    }

    # WUA/WSUS güvenlik ve toplu güncelleme sınıfları dil bağımsız kimlikler kullanır.
    if ('0fa1201d-4330-4fa8-8ae9-b877473b6441' -notin $siniflar -and
        '28bc880e-0592-4cbf-8f95-c79b17911d5f' -notin $siniflar) {
        return 'Güvenlik yaması veya toplu güncelleme sınıfında değil.'
    }
    # Setup Dynamic Update services Windows Setup, not an ordinary OS patch.
    if ($Guncelleme.Title -match '(?i)\b(setup dynamic update|dynamic update for windows setup|dinamik güncelleştirme kurulumu)\b') {
        return 'Windows Kurulumu için dinamik paket. Windows Update üzerinden değerlendirin.'
    }
    $windows = $false
    foreach ($kategori in $Guncelleme.Categories) {
        if ($kategori.Type -notin 'Product','ProductFamily') { continue }
        $ust = $kategori
        for ($derinlik = 0; $ust -and $derinlik -lt 16; $derinlik++) {
            if ($ust.CategoryID -eq '6964aab4-c5b5-43bd-a17d-ffb4346a8e1d') { $windows = $true; break }
            $ust = $ust.Parent
        }
        if ($windows) { break }
    }
    if (-not $windows) { return 'Windows ürün ailesi doğrulanamadı.' }
    if ($null -eq $Guncelleme.InstallationBehavior -or $Guncelleme.InstallationBehavior.CanRequestUserInput -ne $false) {
        return 'Etkileşimsiz kurulum desteği doğrulanamadı.'
    }
}

function Find-WindowsYamalari($Oturum) {
    $arayici = $Oturum.CreateUpdateSearcher()
    $arayici.CanAutomaticallyUpgradeService = $false
    $sonuc = $arayici.Search("IsInstalled=0 and IsHidden=0 and Type='Software' and IsAssigned=1 and BrowseOnly=0")
    if ($sonuc.ResultCode -ne 2) {
        foreach ($uyari in $sonuc.Warnings) {
            if (Get-ArkaPlanGeciciNedeni $uyari.HResult) {
                throw [Runtime.InteropServices.COMException]::new('Windows Update araması geçici olarak tamamlanamadı.', [int]$uyari.HResult)
            }
        }
        throw "Windows Update araması tamamlanamadı (kod $($sonuc.ResultCode))."
    }
    foreach ($g in $sonuc.Updates) { $g }
}

function Test-WindowsYamaYenidenBaslatma {
    (New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired
}

function Invoke-TekWindowsYamasi($Oturum, $Guncelleme, $Kayit) {
    $liste = New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$liste.Add($Guncelleme)
    $kurucu = $Oturum.CreateUpdateInstaller()
    $kurucu.Updates = $liste
    $kurucu.AllowSourcePrompts = $false
    $kurucu.ForceQuiet = $true
    if ($kurucu.RebootRequiredBeforeInstallation) {
        $Kayit.Durum = 'Ertelendi'
        $Kayit.Neden = 'Windows önce yeniden başlatılmalı.'
        $Kayit.YenidenBaslatGerekli = $true
        return
    }
    if ($kurucu.IsBusy) {
        $Kayit.Durum = 'Ertelendi'
        $Kayit.Neden = 'Başka bir Windows güncellemesi kuruluyor.'
        $Kayit.GeciciNeden = 'Kurulum'
        return
    }

    if (-not $Guncelleme.EulaAccepted) { $Guncelleme.AcceptEula() }
    if (-not $Guncelleme.IsDownloaded) {
        $indirici = $Oturum.CreateUpdateDownloader()
        $indirici.Updates = $liste
        $indirme = $indirici.Download().GetUpdateResult(0)
        $Kayit.IndirmeKodu = [int]$indirme.ResultCode
        $Kayit.IndirmeHResult = '0x{0:X8}' -f [int]$indirme.HResult
        if ($indirme.ResultCode -ne 2 -or -not $Guncelleme.IsDownloaded) {
            $Kayit.GeciciNeden = Get-ArkaPlanGeciciNedeni $indirme.HResult
            $Kayit.Durum = 'İndirilemedi'
            $Kayit.Neden = 'Windows Update indirmeyi tamamlamadı.'
            return
        }
    }

    # Install, WUA sonucunu döndürür. Uptoday yeniden başlatma komutu çalıştırmaz.
    $kurulum = $kurucu.Install()
    $sonuc = $kurulum.GetUpdateResult(0)
    $Kayit.KurulumKodu = [int]$sonuc.ResultCode
    $Kayit.KurulumHResult = '0x{0:X8}' -f [int]$sonuc.HResult
    if ($kurulum.RebootRequired -or $sonuc.RebootRequired) { $Kayit.YenidenBaslatGerekli = $true }
    if ($sonuc.ResultCode -eq 2) {
        $Kayit.Durum = if ($Kayit.YenidenBaslatGerekli) { 'Yeniden başlatma bekliyor' } else { 'Kuruldu' }
    } elseif ($sonuc.ResultCode -eq 3) {
        $Kayit.Durum = 'Kurulum uyarılı'
        $Kayit.Neden = 'Windows Update kurulumu uyarılarla tamamladı.'
    } else {
        $Kayit.GeciciNeden = Get-ArkaPlanGeciciNedeni $sonuc.HResult
        $Kayit.Durum = 'Kurulamadı'
        $Kayit.Neden = 'Windows Update kurulumu tamamlamadı.'
    }
}

function Invoke-SessizWindowsYamalari {
    param([Parameter(Mandatory)][string]$RaporKlasoru, $Deneme)
    [void][IO.Directory]::CreateDirectory($RaporKlasoru)
    $simdi = [DateTime]::UtcNow
    $dosya = Join-Path $RaporKlasoru ('Windows-' + $simdi.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    if ($Deneme.Elle) { $Deneme.Dosya = [IO.Path]::GetFileName($dosya) }
    $rapor = [ordered]@{
        Toplu = [bool]$Deneme.Elle
        Bicim = 1
        BaslangicUtc = $simdi.ToString('o')
        BitisUtc = $null
        Durum = 'Taranıyor'
        Neden = $null
        YenidenBaslatGerekli = $false
        Paketler = @()
    }
    Save-SessizGuncellemeRaporu $rapor $dosya
    try {
        if (Test-WindowsYamaYenidenBaslatma) {
            $rapor.Durum = 'Ertelendi'
            $rapor.Neden = 'Önceki güncellemeler için Windows yeniden başlatılmalı.'
            $rapor.YenidenBaslatGerekli = $true
            return
        }

        if ($Deneme -and -not (Test-ArkaPlanAgBaglantisi)) {
            $rapor.Durum = 'Ertelendi'
            $rapor.Neden = 'Ağ bağlantısı yok.'
            Set-ArkaPlanErteleme $Deneme Baglanti $rapor
            return
        }
        $oturum = New-WuOturumu
        $uygun = @()
        foreach ($g in Find-WindowsYamalari $oturum) {
            $engel = Get-WindowsYamaEngeli $g
            $kayit = [ordered]@{
                Id = [string]$g.Identity.UpdateID
                Revizyon = [int]$g.Identity.RevisionNumber
                Ad = [string]$g.Title
                KB = @($g.KBArticleIDs | ForEach-Object { [string]$_ })
                Durum = if ($engel) { 'Atlandı' } else { 'Bekliyor' }
                Neden = $engel
                IndirmeKodu = $null
                IndirmeHResult = $null
                KurulumKodu = $null
                KurulumHResult = $null
                YenidenBaslatGerekli = $false
                GeciciNeden = $null
            }
            $rapor.Paketler += $kayit
            if (-not $engel) { $uygun += @{ Guncelleme = $g; Kayit = $kayit } }
        }
        $rapor.Durum = if ($uygun.Count) { 'İşleniyor' } else { 'Kurulacak uygun yama bulunmadı' }

        foreach ($aday in $uygun) {
            $kayit = $aday.Kayit
            if ($rapor.YenidenBaslatGerekli) {
                $kayit.Durum = 'Ertelendi'
                $kayit.Neden = 'Kalan yamalar yeniden başlatmadan sonra değerlendirilecek.'
                continue
            }
            if ($Deneme.Neden) {
                $kayit.Durum = 'Ertelendi'
                $kayit.Neden = 'Önceki paketin bağlantı veya kurulum engeli devam ediyor.'
                continue
            }
            $kayit.Durum = 'İşleniyor'
            Save-SessizGuncellemeRaporu $rapor $dosya
            try { Invoke-TekWindowsYamasi $oturum $aday.Guncelleme $kayit }
            catch {
                $kayit.Durum = 'Doğrulanamadı'
                $kayit.Neden = $_.Exception.Message
                $kayit.GeciciNeden = Get-ArkaPlanIstisnaNedeni $_.Exception
                if (Test-WindowsYamaYenidenBaslatma) { $kayit.YenidenBaslatGerekli = $true }
            }
            if ($kayit.YenidenBaslatGerekli) { $rapor.YenidenBaslatGerekli = $true }
            elseif ($Deneme -and $kayit.GeciciNeden) {
                $kayit.Durum = 'Ertelendi'
                $rapor.Neden = $kayit.Neden
                Set-ArkaPlanErteleme $Deneme $kayit.GeciciNeden $rapor
            }
        }
        if ($uygun.Count) {
            $rapor.Durum = if ($rapor.YenidenBaslatGerekli) { 'Yeniden başlatma bekliyor' }
                elseif ($Deneme.Neden) { 'Ertelendi' }
                elseif (@($uygun | Where-Object { $_.Kayit.Durum -ne 'Kuruldu' }).Count) { 'Bazı yamalar tamamlanmadı' }
                else { 'Kurulum tamamlandı' }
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
        $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
        Save-SessizGuncellemeRaporu $rapor $dosya
        Get-ChildItem -LiteralPath $RaporKlasoru -Filter 'Windows-*.json' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^Windows-\d{8}T\d{13}Z-[0-9a-f]{32}\.json$' } |
            Sort-Object Name -Descending | Select-Object -Skip 30 |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
    }
}
