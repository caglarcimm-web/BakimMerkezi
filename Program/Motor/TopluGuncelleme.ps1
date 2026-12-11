# A manual run uses the same locks, eligibility rules and reports as scheduled installs.
function Invoke-MakineGuncellemesi([ValidateSet('Windows','Suruculer')]$Tur, $Deneme) {
    $veri = Get-VeriKlasoru
    try { $kilit = [IO.File]::Open((Join-Path $veri 'WindowsUpdate.lock'), 'OpenOrCreate', 'ReadWrite', 'None') }
    catch [IO.IOException] {
        if (($_.Exception.GetBaseException().HResult -band 0xffff) -in 32,33) { $Deneme.Neden = 'Kurulum' }
        throw
    }
    try {
        if ($Tur -eq 'Windows') {
            Invoke-SessizWindowsYamalari -RaporKlasoru (Join-Path $veri 'WindowsGuncellemeleri') -Deneme $Deneme
        } else {
            Invoke-SessizSurucuGuncellemeleri -RaporKlasoru (Join-Path $veri 'SurucuGuncellemeleri') -Deneme $Deneme
        }
    } finally { $kilit.Dispose() }
}

function Invoke-TopluKaynak {
    param([ValidateSet('Windows','Suruculer','Store','Programlar')][string]$Tur)
    $ErrorActionPreference = 'Stop'
    $deneme = @{ Elle=$true; Neden=$null }
    $hata = $null
    try {
        if ($Tur -in 'Windows','Suruculer') {
            Invoke-MakineGuncellemesi $Tur $deneme | Out-Null
        } else {
            $kok = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday'
            $store = Join-Path $kok 'StoreGuncellemeleri'
            $program = Join-Path $kok 'ProgramGuncellemeleri'
            $kilit = Join-Path $kok 'UygulamaGuncelleme.lock'
            if ($Tur -eq 'Store') {
                Invoke-SessizStoreGuncellemeleri -RaporKlasoru $store -DigerRaporKlasoru $program -KilitDosyasi $kilit -Deneme $deneme | Out-Null
            } else {
                $haric = @(Read-Liste 'HaricTutulanlar.txt' -Klasor (Get-VeriKlasoru))
                Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $program -DigerRaporKlasoru $store -KilitDosyasi $kilit -Deneme $deneme -HaricTutulanlar $haric | Out-Null
            }
        }
    } catch {
        $hata = if (($_.Exception.GetBaseException().HResult -band 0xffff) -in 32,33) {
            Get-UptodayText 'Başka bir kurulum sürüyor.' 'Another installation is running.'
        } else { $_.Exception.Message }
    }
    [pscustomobject]@{ Kaynak=$Tur; Dosya=$deneme.Dosya; Hata=$hata }
}

function Invoke-TumGuncellemeler([string]$Kok) {
    $ErrorActionPreference = 'Stop'
    $profil = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday'
    $dizin = Join-Path $profil 'GuncellemeTaramasi'
    $son = $null
    $sonuclar = @()
    $uyarilar = @()
    Yaz BILGI (Get-UptodayText 'Dört kaynak denetleniyor' 'Checking all four sources')
    $ilk = Invoke-SessizGuncellemeTaramasi -RaporKlasoru $dizin -RaporDondur
    if (-not $ilk) { throw (Get-UptodayText 'Başka bir tarama sürüyor. Bitince tekrar deneyin.' 'Another scan is running. Try again when it finishes.') }

    $kaynaklar = [ordered]@{ Windows='Windows Update'; Suruculer=(Get-UptodayText 'Sürücüler' 'Drivers'); Store='Microsoft Store'; Programlar='WinGet' }
    $secim = @(foreach ($tur in $kaynaklar.Keys) {
        $r = $ilk.Kaynaklar.$tur
        if ($r.Durum -notin 'Güncelleme bulundu','Bu kapsamda güncelleme bulunmadı') {
            $uyarilar += "$($kaynaklar[$tur]) — " + (Get-UptodayText 'İlk tarama tamamlanamadı.' 'Initial scan incomplete.') + " $($r.Neden)"
        } elseif (@($r.Adaylar | Where-Object { $_ -and -not $_.Engel -and -not $_.IstekUzerine }).Count) { $tur }
    })
    $makine = @($secim | Where-Object { $_ -in 'Windows','Suruculer' })
    if ($makine.Count) {
        Yaz BILGI (Get-UptodayText 'Windows Update paketleri doğrulanıyor ve kuruluyor' 'Checking and installing Windows Update packages')
        try {
            $sonuclar += @(Invoke-UptodayElevatedOperation -Islem TopluKur -Veri ($makine -join ',') -Kok $Kok)
        } catch [OperationCanceledException] { throw }
        catch { $uyarilar += "Windows Update — $($_.Exception.Message)" }
    }
    foreach ($tur in 'Store','Programlar') {
        if ($tur -notin $secim) { continue }
        Yaz BILGI "$($kaynaklar[$tur]) — $(Get-UptodayText 'Paketler doğrulanıyor ve kuruluyor' 'Checking and installing packages')"
        $sonuclar += Invoke-TopluKaynak -Tur $tur
    }
    if ($secim.Count) {
        Yaz BILGI (Get-UptodayText 'Kurulum sonrası dört kaynak yeniden taranıyor' 'Rechecking all four sources after installation')
        try {
            $son = Invoke-SessizGuncellemeTaramasi -RaporKlasoru $dizin -RaporDondur
            if (-not $son) { throw (Get-UptodayText 'Başka bir tarama sürüyor.' 'Another scan is running.') }
            foreach ($tur in $kaynaklar.Keys) {
                if ($son.Kaynaklar.$tur.Durum -notin 'Güncelleme bulundu','Bu kapsamda güncelleme bulunmadı') {
                    $uyarilar += "$($kaynaklar[$tur]) — " + (Get-UptodayText 'Son tarama tamamlanamadı.' 'Final scan incomplete.')
                }
            }
        } catch { $uyarilar += (Get-UptodayText 'Son tarama tamamlanamadı.' 'Final scan incomplete.') + " $($_.Exception.Message)" }
        try { Send-BekleyenYenidenBaslatmaBildirimi -KullaniciKlasoru $profil | Out-Null } catch {}
    }
    $gecmis = Get-GuncellemeGecmisi
    $olaylar = @(foreach ($s in $sonuclar) {
        $olay = $gecmis.Gecmis | Where-Object { $_.Anahtar -eq $s.Dosya -and $_.Kaynak -eq $s.Kaynak } | Select-Object -First 1
        if ($olay) {
            if ($son -and $s.Kaynak -in 'Windows','Suruculer') {
                $sonKaynak = $son.Kaynaklar.($s.Kaynak)
                # Keep the original installer report intact in History. Only the combined
                # result discounts an installation contradicted by a fresh catalog scan.
                $olay = $olay.PSObject.Copy()
                $olay.Paketler = @(foreach ($p in $olay.Paketler) { $p.PSObject.Copy() })
                foreach ($paket in $olay.Paketler) {
                    if (-not $paket.Kuruldu -or $paket.YenidenBaslat -or -not $paket.Id) { continue }
                    if ($sonKaynak.Adaylar | Where-Object { $_.Id -eq $paket.Id -and $_.Revizyon -eq $paket.Revizyon }) {
                        $olay.Kurulan = [math]::Max(0, $olay.Kurulan - 1)
                        $paket.Kuruldu = $false
                        $paket.Durum = 'Doğrulanamadı'
                        $paket.Neden = (Get-UptodayText 'Paket son taramada hâlâ görünüyor. Kurulum doğrulanamadı.' 'Still offered after rescanning. Installation could not be verified.')
                    }
                }
            }
            $olay
        }
        elseif ($s.Hata) { $uyarilar += "$($kaynaklar[$s.Kaynak]) — $($s.Hata)" }
        else { $uyarilar += "$($kaynaklar[$s.Kaynak]) — " + (Get-UptodayText 'Kurulum kaydı okunamadı.' 'Installation report unavailable.') }
    })
    [pscustomobject]@{ Gecmis=$gecmis; Olaylar=$olaylar; Uyarilar=$uyarilar; Secilen=$secim.Count }
}
