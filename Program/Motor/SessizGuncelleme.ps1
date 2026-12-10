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
        [pscustomobject]@{
            Id = [string]$g.Identity.UpdateID
            Revizyon = [int]$g.Identity.RevisionNumber
            Ad = [string]$g.Title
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

# Haftalık bakımın ayarlarına, güncelleme kurucularına ve raporlarına dokunmaz.
function Invoke-SessizGuncellemeTaramasi {
    param([Parameter(Mandatory)][string]$RaporKlasoru, $Deneme)
    $taramalar = [ordered]@{
        Windows = @{ Kapsam = 'Windows Update Agent yazılım kataloğu'; Tara = { Get-SessizWindowsAdaylari Software } }
        Store = @{ Kapsam = 'Microsoft Store: WinGet msstore kaynağında eşleşen paketler'; Tara = { Get-WingetTablosu -Kaynak msstore } }
        Suruculer = @{ Kapsam = 'Windows Update Agent sürücü kataloğu'; Tara = { Get-SessizWindowsAdaylari Driver } }
        Programlar = @{ Kapsam = 'WinGet kaynağında eşleşen kurulu programlar'; Tara = { Get-WingetTablosu -Kaynak winget } }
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
        }
        $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
        Save-SessizGuncellemeRaporu $rapor $dosya
    } finally {
        $kilit.Dispose()
    }
}
