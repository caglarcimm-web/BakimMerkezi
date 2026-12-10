function Get-SurucuAcilisZamani {
    try { ConvertTo-GuncellemeZamani (Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime -ErrorAction Stop).LastBootUpTime }
    catch { $null }
}

function Set-EtkinSurucuSonucu($Paket, $Envanter, [switch]$YenidenBaslatildi) {
    $aygit = @($Envanter.Aygitlar | Where-Object {
        $_.DeviceID -eq $Paket.AygitId -and $Paket.DonanimId -in $_.HardwareID
    })
    $surum = @($Envanter.Suruculer | Where-Object DeviceID -eq $Paket.AygitId |
        Where-Object DriverVersion | Select-Object -ExpandProperty DriverVersion -Unique)
    if ($aygit.Count -eq 1 -and $surum.Count -eq 1) { $Paket.SonrakiSurum = [string]$surum[0] }
    $etkin = ConvertTo-SurucuSurumu $Paket.SonrakiSurum
    if ($aygit.Count -eq 1 -and $null -ne $aygit[0].ConfigManagerErrorCode -and $aygit[0].ConfigManagerErrorCode -eq 0 -and
        $etkin -and $etkin -eq (ConvertTo-SurucuSurumu $Paket.HedefSurum)) {
        $Paket.Durum = 'Kuruldu'
        $Paket.Neden = "$($aygit[0].Name) üzerinde etkin $etkin sürümü doğrulandı."
    } elseif ($Paket.YenidenBaslatGerekli -and -not $YenidenBaslatildi) {
        $Paket.Durum = 'Sürüm doğrulaması bekliyor'
        $Paket.Neden = 'Windows Update kurulumu tamamladı. Etkin sürüm yeniden başlatmadan sonra kontrol edilecek.'
    } else {
        $Paket.Durum = 'Doğrulanamadı'
        $Paket.Neden = 'Windows Update kurulumu bildirdi ancak beklenen etkin sürüm veya aygıt durumu doğrulanamadı.'
        if ($Paket.SonrakiSurum) { $Paket.Neden += " Görünen sürüm $($Paket.SonrakiSurum)." }
    }
}

function Complete-BekleyenSurucuDogrulamasi([string]$RaporKlasoru, $Acilis) {
    $envanter = $null
    foreach ($dosya in Get-GuncellemeKayitDosyalari $RaporKlasoru 'Suruculer-') {
        try { $r = Read-GuncellemeKaydi $dosya } catch { continue }
        $paketler = @($r.Paketler | Where-Object Durum -eq 'Sürüm doğrulaması bekliyor')
        if (-not $paketler.Count) { continue }
        $zaman = ConvertTo-GuncellemeZamani $r.BitisUtc
        if (-not $zaman) { $zaman = ConvertTo-GuncellemeZamani $r.BaslangicUtc }
        if (-not $Acilis -or $Acilis -le $zaman) { return $false }
        if (-not $envanter) { $envanter = Get-SurucuEnvanteri }
        foreach ($p in $paketler) {
            $p.SonrakiSurum = $null
            Set-EtkinSurucuSonucu $p $envanter -YenidenBaslatildi
        }
        $r.Durum = if ($paketler | Where-Object Durum -eq 'Doğrulanamadı') { 'Yeniden başlatma sonrası sürüm doğrulanamadı' }
            else { 'Yeniden başlatma sonrası sürüm doğrulandı' }
        Save-SessizGuncellemeRaporu $r $dosya.FullName
    }
    return $true
}

function Invoke-SessizSurucuGuncellemeleri {
    param([Parameter(Mandatory)][string]$RaporKlasoru, $Deneme)
    [void][IO.Directory]::CreateDirectory($RaporKlasoru)
    $baslangic = [DateTime]::UtcNow
    $dosya = Join-Path $RaporKlasoru ('Suruculer-' + $baslangic.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    $rapor = [ordered]@{
        Bicim=1; BaslangicUtc=$baslangic.ToString('o'); BitisUtc=$null; Durum='Taranıyor'
        Kapsam='Windows Update tarafından otomatik dağıtıma sunulan uyumlu sürücüler'
        Neden=$null; YenidenBaslatGerekli=$false; SurucuYenidenBaslat=$false; Paketler=@()
    }
    try {
        $dogrulandi = Complete-BekleyenSurucuDogrulamasi $RaporKlasoru (Get-SurucuAcilisZamani)
        if (-not $dogrulandi -or (Test-WindowsYamaYenidenBaslatma)) {
            $rapor.Durum = 'Ertelendi'
            $rapor.Neden = 'Önceki güncellemeler için Windows yeniden başlatılmalı.'
            $rapor.YenidenBaslatGerekli = $true
            return
        }
        Save-SessizGuncellemeRaporu $rapor $dosya
        if ($Deneme -and -not (Test-ArkaPlanAgBaglantisi)) {
            $rapor.Durum = 'Ertelendi'
            $rapor.Neden = 'Ağ bağlantısı yok.'
            Set-ArkaPlanErteleme $Deneme Baglanti $rapor
            return
        }

        $oturum = New-WuOturumu
        $onerilenler = @(Find-WuSurucuPaketleri $oturum Onerilen)
        # İsteğe bağlı paketler ayrıntıda görünür ve kurulum listesine girmez.
        try {
            foreach ($g in Find-WuSurucuPaketleri $oturum IstegeBagli) {
                $rapor.Paketler += [pscustomobject]@{ Ad=[string]$g.Title; Durum='Onay bekliyor'; Neden='İsteğe bağlı sürücü. Uygulamalar > Sürücüler bölümünde seçip onaylayabilirsiniz.' }
            }
        } catch { $rapor.Neden = 'İsteğe bağlı sürücü listesi doğrulanamadı.' }

        $aygitlar = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $rapor.Durum = if ($onerilenler.Count) { 'İşleniyor' } else { 'Kurulacak önerilen sürücü bulunmadı' }
        foreach ($g in $onerilenler) {
            $kayit = [pscustomobject]@{
                Ad=[string]$g.Title; Id=[string]$g.Identity.UpdateID; Revizyon=[int]$g.Identity.RevisionNumber
                DonanimId=[string]$g.DriverHardwareID; AygitId=$null; OncekiSurum=$null; HedefSurum=$null; SonrakiSurum=$null
                Durum='Atlandı'; Neden=$null; IndirmeKodu=$null; IndirmeHResult=$null
                KurulumKodu=$null; KurulumHResult=$null; GeciciNeden=$null; YenidenBaslatGerekli=$false
            }
            $rapor.Paketler += $kayit
            if ($rapor.YenidenBaslatGerekli -or $Deneme.Neden) {
                $kayit.Durum = 'Ertelendi'
                $kayit.Neden = if ($rapor.YenidenBaslatGerekli) { 'Önceki paket yeniden başlatma gerektiriyor.' }
                    else { 'Önceki paketin geçici bağlantı veya kurulum engeli devam ediyor.' }
                continue
            }
            if ($g.BrowseOnly -ne $false) {
                $kayit.Durum = 'Onay bekliyor'
                $kayit.Neden = 'Paketin otomatik kurulum kapsamı doğrulanamadı.'
                continue
            }
            if ($g.DriverClass -match 'firmware' -or $g.Title -match '\b(firmware|BIOS|UEFI)\b' -or $kayit.DonanimId -match '^(UEFI|FIRMWARE)\\') {
                $kayit.Neden = 'BIOS, UEFI ve firmware paketleri sessizce kurulmaz.'
                continue
            }
            if ($null -eq $g.InstallationBehavior -or $g.InstallationBehavior.CanRequestUserInput -ne $false) {
                $kayit.Neden = 'Etkileşimsiz kurulum desteği doğrulanamadı.'
                continue
            }
            try {
                $envanter = Get-SurucuEnvanteri
                $aday = ConvertTo-SurucuGuncellemesi $g $envanter.Aygitlar $envanter.Suruculer
                $kayit.AygitId = $aday.AygitId
                $kayit.OncekiSurum = $aday.Kurulu
                $kayit.HedefSurum = $aday.Yeni
                if ($aday.Engel) { $kayit.Neden = $aday.Engel; continue }
                $eslesen = @($envanter.Aygitlar | Where-Object {
                    $_.DeviceID -eq $aday.AygitId -and $kayit.DonanimId -in $_.HardwareID -and
                    $null -ne $_.ConfigManagerErrorCode -and $_.ConfigManagerErrorCode -in 0,28
                })
                if ($eslesen.Count -ne 1) { $kayit.Neden = 'Aygıtın tam donanım kimliği veya durumu doğrulanamadı.'; continue }
                if (-not $aygitlar.Add($aday.AygitId)) { $kayit.Neden = 'Bu çalışmada aynı aygıt için bir paket işlendi.'; continue }

                $kayit.Durum = 'İşleniyor'
                Save-SessizGuncellemeRaporu $rapor $dosya
                Invoke-TekWindowsYamasi $oturum $g $kayit
                if ($kayit.YenidenBaslatGerekli) {
                    $rapor.YenidenBaslatGerekli = $true
                    if ($kayit.KurulumKodu) { $rapor.SurucuYenidenBaslat = $true }
                }
                if ($kayit.KurulumKodu -eq 2) {
                    if ($kayit.YenidenBaslatGerekli) {
                        $kayit.Durum = 'Sürüm doğrulaması bekliyor'
                        $kayit.Neden = 'Sürücünün etkin sürümü henüz doğrulanmadı.'
                        Save-SessizGuncellemeRaporu $rapor $dosya
                    }
                    # Son sürüm okunamasa da başarılı WUA sonucu tek başına yeterli sayılmaz.
                    $sonEnvanter = try { Get-SurucuEnvanteri } catch { $null }
                    Set-EtkinSurucuSonucu $kayit $sonEnvanter
                }
            } catch {
                $kayit.Durum = 'Doğrulanamadı'
                $kayit.Neden = $_.Exception.Message
                $kayit.GeciciNeden = Get-ArkaPlanIstisnaNedeni $_.Exception
            }
            if ($kayit.GeciciNeden -and -not $rapor.YenidenBaslatGerekli) {
                $kayit.Durum = 'Ertelendi'
                $rapor.Neden = $kayit.Neden
                Set-ArkaPlanErteleme $Deneme $kayit.GeciciNeden $rapor
            }
        }
        if ($onerilenler.Count) {
            $rapor.Durum = if ($rapor.YenidenBaslatGerekli) { 'Yeniden başlatma bekliyor' }
                elseif ($Deneme.Neden) { 'Ertelendi' }
                elseif ($rapor.Paketler | Where-Object Durum -notin 'Kuruldu','Onay bekliyor') { 'Atlanan veya doğrulanamayan sürücüler var' }
                else { 'İşlem tamamlandı' }
        }
    } catch {
        $gecici = Get-ArkaPlanIstisnaNedeni $_.Exception
        $rapor.Neden = $_.Exception.Message
        if ($Deneme -and $gecici) {
            $rapor.Durum = 'Ertelendi'
            Set-ArkaPlanErteleme $Deneme $gecici $rapor
        } else { $rapor.Durum = 'Tamamlanamadı'; throw }
    } finally {
        if ($Deneme -and $rapor.YenidenBaslatGerekli) { $Deneme.YenidenBaslat = $true }
        $rapor.BitisUtc = [DateTime]::UtcNow.ToString('o')
        Save-SessizGuncellemeRaporu $rapor $dosya
        Get-GuncellemeKayitDosyalari $RaporKlasoru 'Suruculer-' 200 | Select-Object -Skip 30 |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
    }
}

function Send-BekleyenSurucuBildirimi {
    try {
        $klasor = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday\SurucuGuncellemeleri'
        if (-not (Test-Path -LiteralPath $klasor -PathType Container)) { return }
        $acilis = Get-SurucuAcilisZamani
        if (-not $acilis) { return }
        $dosya = Get-GuncellemeKayitDosyalari $klasor 'Suruculer-' |
            Where-Object LastWriteTimeUtc -ge $acilis |
            Where-Object {
                try {
                    $r = Read-GuncellemeKaydi $_
                    $zaman = if ($r.BitisUtc) { $r.BitisUtc } else { $r.BaslangicUtc }
                    $r.SurucuYenidenBaslat -eq $true -and (ConvertTo-GuncellemeZamani $zaman) -ge $acilis
                } catch { $false }
            } | Select-Object -First 1
        if (-not $dosya) { return }
        $anahtar = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Uptoday\ArkaPlanGuncelleme')
        try {
            if ($anahtar.GetValue('SurucuBildirimi') -eq $dosya.Name) { return }
            if (Show-WindowsBildirimi -Baslik 'Uptoday · Sürücü güncellemesi' -Metin 'Sürücü güncellemesini tamamlamak için uygun olduğunda bilgisayarı yeniden başlat. Ayrıntılar Genel Bakışta.' -Sonuc) {
                $anahtar.SetValue('SurucuBildirimi',$dosya.Name)
            }
        } finally { $anahtar.Dispose() }
    } catch {}
}
