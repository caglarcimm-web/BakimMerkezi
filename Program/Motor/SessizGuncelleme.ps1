function Get-SessizWindowsAdaylari {
    param([ValidateSet('Software','Driver')][string]$Tur)
    $oturum = New-WuOturumu
    $arayici = $oturum.CreateUpdateSearcher()
    $arayici.CanAutomaticallyUpgradeService = $false
    $sonuc = $arayici.Search("IsInstalled=0 and IsHidden=0 and Type='$Tur'")
    if ($sonuc.ResultCode -ne 2) {
        foreach ($uyari in $sonuc.Warnings) {
            if (Get-ArkaPlanGeciciNedeni $uyari.HResult) {
                throw [Runtime.InteropServices.COMException]::new('Windows Update geçici olarak yanıt vermedi.', [int]$uyari.HResult)
            }
        }
        throw "Windows Update taraması tamamlanamadı (kod $($sonuc.ResultCode))."
    }
    foreach ($g in $sonuc.Updates) {
        $engel = if ($g.BrowseOnly) { 'İsteğe bağlı güncelleme. Kullanıcı onayı gerekiyor.' }
            elseif ($Tur -eq 'Software') { Get-WindowsYamaEngeli $g }
            elseif ($g.DriverClass -match 'firmware' -or $g.Title -match '\b(firmware|BIOS|UEFI)\b' -or $g.DriverHardwareID -match '^(UEFI|FIRMWARE)\\') { 'BIOS, UEFI ve firmware paketleri sessizce kurulmaz.' }
            elseif ($g.InstallationBehavior.CanRequestUserInput -ne $false) { 'Etkileşimsiz kurulum desteği doğrulanamadı.' }
        [pscustomobject]@{
            Id = [string]$g.Identity.UpdateID
            Revizyon = [int]$g.Identity.RevisionNumber
            Ad = [string]$g.Title
            Engel = $engel
            IstekUzerine = [bool]$g.BrowseOnly
        }
    }
}

function Save-SessizGuncellemeRaporu($Rapor, [string]$Dosya) {
    $gecici = Join-Path ([IO.Path]::GetDirectoryName($Dosya)) ([guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($gecici, ($Rapor | ConvertTo-Json -Depth 7), [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Dosya)) { [IO.File]::Replace($gecici, $Dosya, [NullString]::Value) }
        else { [IO.File]::Move($gecici, $Dosya) }
    } finally {
        if ([IO.File]::Exists($gecici)) { [IO.File]::Delete($gecici) }
    }
}

function Get-BasariliTaramaZamani($Kaynak, $Baslangic) {
    if ($Kaynak.Durum -notin 'Güncelleme bulundu','Bu kapsamda güncelleme bulunmadı' -or
        -not $Kaynak.PSObject.Properties['Adaylar']) { return }
    $ilk = ConvertTo-GuncellemeZamani $Baslangic
    $son = ConvertTo-GuncellemeZamani $Kaynak.BitisUtc
    if ($ilk -and $son -and $son -ge $ilk) { $son }
}

function Read-SonBasariliTaramalar([string]$Klasor, $Kaynaklar) {
    $arsiv = [ordered]@{}
    foreach ($ad in 'SonBasariliTarama.json','SonTarama.json') {
        try {
            $dosya = Get-Item -LiteralPath (Join-Path $Klasor $ad) -ErrorAction Stop
            $rapor = Read-GuncellemeKaydi $dosya
        } catch { continue }
        foreach ($id in $Kaynaklar) {
            $kaynak = $rapor.Kaynaklar.$id
            $baslangic = if ($kaynak.BaslangicUtc) { $kaynak.BaslangicUtc } else { $rapor.BaslangicUtc }
            $zaman = Get-BasariliTaramaZamani $kaynak $baslangic
            if (-not $zaman) { continue }
            if (-not $arsiv[$id] -or $zaman -gt (ConvertTo-GuncellemeZamani $arsiv[$id].BitisUtc)) {
                $arsiv[$id] = [ordered]@{
                    BaslangicUtc = $baslangic; BitisUtc = $kaynak.BitisUtc; Durum = $kaynak.Durum
                    Kapsam = $kaynak.Kapsam; Adaylar = @($kaynak.Adaylar)
                }
            }
        }
    }
    return $arsiv
}

# Haftalık bakımın ayarlarına, güncelleme kurucularına ve raporlarına dokunmaz.
function Invoke-SessizGuncellemeTaramasi {
    param([Parameter(Mandatory)][string]$RaporKlasoru, $Deneme, [switch]$SonucDondur, [switch]$RaporDondur)
    $taramalar = [ordered]@{
        Windows = @{ Kapsam = 'Windows Update Agent yazılım kataloğu'; Tara = { Get-SessizWindowsAdaylari Software } }
        Store = @{ Kapsam = 'Microsoft Store: WinGet msstore kaynağında eşleşen paketler'; Tara = { Get-WinGetTaramaAdaylari -Kaynak msstore } }
        Suruculer = @{ Kapsam = 'Windows Update Agent sürücü kataloğu'; Tara = { Get-SessizWindowsAdaylari Driver } }
        Programlar = @{ Kapsam = 'WinGet kaynağında eşleşen kurulu programlar'; Tara = { Get-WinGetTaramaAdaylari -Kaynak winget } }
    }
    [void][IO.Directory]::CreateDirectory($RaporKlasoru)
    $dosya = Join-Path $RaporKlasoru 'SonTarama.json'
    try {
        $kilit = [IO.File]::Open((Join-Path $RaporKlasoru 'Tarama.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
        if (($_.Exception.HResult -band 0xffff) -in 32,33) { return }
        throw
    }
    try {
        $arsivDosyasi = Join-Path $RaporKlasoru 'SonBasariliTarama.json'
        # Eski sürümden kalan son taramayı yeni ilerleme kaydıyla değiştirmeden önce koru.
        $arsiv = [ordered]@{ Bicim=1; BaslangicUtc=[DateTime]::UtcNow.ToString('o'); Kaynaklar=(Read-SonBasariliTaramalar $RaporKlasoru $taramalar.Keys) }
        if ($arsiv.Kaynaklar.Count) { Save-SessizGuncellemeRaporu $arsiv $arsivDosyasi }
        $rapor = [ordered]@{
            Bicim = 1
            BaslangicUtc = [DateTime]::UtcNow.ToString('o')
            BitisUtc = $null
            Kaynaklar = [ordered]@{}
        }
        foreach ($ad in $taramalar.Keys) {
            $rapor.Kaynaklar[$ad] = [ordered]@{
                Kapsam = $taramalar[$ad].Kapsam
                Durum = 'Bekliyor'
                Neden = $null
                BitisUtc = $null
                Adaylar = @()
            }
        }
        $agYok = $Deneme -and -not (Test-ArkaPlanAgBaglantisi)
        foreach ($ad in $taramalar.Keys) {
            $kaynak = $rapor.Kaynaklar[$ad]
            if ($agYok) {
                $kaynak.Durum = 'Ertelendi'
                $kaynak.Neden = 'Ağ bağlantısı yok.'
                $kaynak.BitisUtc = [DateTime]::UtcNow.ToString('o')
                Set-ArkaPlanErteleme $Deneme Baglanti $kaynak
                continue
            }
            $kaynak.Durum = 'Taranıyor'
            Save-SessizGuncellemeRaporu $rapor $dosya
            try {
                $tara = $taramalar[$ad].Tara
                $kaynak.Adaylar = @(& $tara)
                $kaynak.Durum = if ($kaynak.Adaylar.Count) { 'Güncelleme bulundu' } else { 'Bu kapsamda güncelleme bulunmadı' }
            } catch {
                $gecici = Get-ArkaPlanIstisnaNedeni $_.Exception
                $kaynak.Durum = if ($Deneme -and $gecici) { 'Ertelendi' } else { 'Doğrulanamadı' }
                $kaynak.Neden = $_.Exception.Message
                Set-ArkaPlanErteleme $Deneme $gecici $kaynak
            }
            $kaynak.BitisUtc = [DateTime]::UtcNow.ToString('o')
            if ($kaynak.Durum -in 'Güncelleme bulundu','Bu kapsamda güncelleme bulunmadı') {
                $arsiv.Kaynaklar[$ad] = [ordered]@{
                    BaslangicUtc=$rapor.BaslangicUtc; BitisUtc=$kaynak.BitisUtc; Durum=$kaynak.Durum
                    Kapsam=$kaynak.Kapsam; Adaylar=$kaynak.Adaylar
                }
                Save-SessizGuncellemeRaporu $arsiv $arsivDosyasi
            }
        }
        $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
        Save-SessizGuncellemeRaporu $rapor $dosya
        if ($RaporDondur) { return $rapor }
        if ($SonucDondur) { return $true }
    } finally {
        $kilit.Dispose()
    }
}
