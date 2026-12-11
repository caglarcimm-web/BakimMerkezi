function Get-WindowsAcilisZamani {
    try { ConvertTo-GuncellemeZamani (Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime -ErrorAction Stop).LastBootUpTime }
    catch { $null }
}

function Get-ArkaPlanGeciciNedeni($Kod) {
    if ($null -eq $Kod) { return }
    $hex = if ($Kod -is [string]) { $Kod -replace '^0x','' } else { '{0:X8}' -f [int]$Kod }
    if ($hex -in '00000652','80070652','8A150102','80240009','80240016','8024001B') { return 'Kurulum' }
    if ($hex -in '00002EE2','00002EE7','00002EFD','00002EFE','80072EE2','80072EE7','80072EFD','80072EFE','800704CF','8A150045','8A15006D','8A150107','8024001F','8024401C','80244022','8024402C') { return 'Baglanti' }
}

function Get-ArkaPlanIstisnaNedeni([Exception]$Hata) {
    while ($Hata) {
        if ($Hata -is [ComponentModel.Win32Exception]) {
            $neden = Get-ArkaPlanGeciciNedeni $Hata.NativeErrorCode
            if ($neden) { return $neden }
        }
        $neden = Get-ArkaPlanGeciciNedeni $Hata.HResult
        if ($neden) { return $neden }
        $Hata = $Hata.InnerException
    }
}

function Test-ArkaPlanAgBaglantisi {
    [Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()
}

function Set-ArkaPlanErteleme($Deneme, [string]$Neden, $Rapor) {
    if (-not $Deneme -or -not $Neden) { return }
    if (-not $Deneme.Neden) { $Deneme.Neden = $Neden }
    if ($Deneme.Elle) { return } # Manual runs do not schedule a retry.
    $Rapor.SonrakiDenemeUtc = $Deneme.TekrarUtc.ToString('o')
}

function Get-ArkaPlanDurumu([string]$Tur) {
    $yol = if ($Tur -in 'Windows','Suruculer') { 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' }
        else { 'HKCU:\Software\Uptoday\ArkaPlanGuncelleme' }
    try {
        $metin = Get-ItemPropertyValue -LiteralPath $yol -Name "ArkaPlan-$Tur" -ErrorAction Stop
        if ($metin -is [string] -and $metin.Length -le 1024) { ConvertFrom-Json -InputObject $metin -ErrorAction Stop }
    } catch {}
}

function Save-ArkaPlanDurumu([string]$Tur, $Durum) {
    $kok = if ($Tur -in 'Windows','Suruculer') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
    $yol = if ($Tur -in 'Windows','Suruculer') { 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' }
        else { 'Software\Uptoday\ArkaPlanGuncelleme' }
    $anahtar = if ($Tur -in 'Windows','Suruculer') { $kok.OpenSubKey($yol, $true) } else { $kok.CreateSubKey($yol) }
    if (-not $anahtar) { throw 'Arka plan görevinin durum kaydı açılamadı.' }
    try { $anahtar.SetValue("ArkaPlan-$Tur", ($Durum | ConvertTo-Json -Compress), [Microsoft.Win32.RegistryValueKind]::String) }
    finally { $anahtar.Dispose() }
}

function Invoke-ZamanliGuncelleme {
    param(
        [Parameter(Mandatory)][ValidateSet('Tarama','Store','Programlar','Windows','Suruculer')][string]$Tur,
        [Parameter(Mandatory)][scriptblock]$Calistir,
        [datetime]$Simdi = [DateTime]::UtcNow
    )
    $onceki = Get-ArkaPlanDurumu $Tur
    $son = ConvertTo-GuncellemeZamani $onceki.SonDenemeUtc
    $sonraki = ConvertTo-GuncellemeZamani $onceki.SonrakiUtc
    $gecerli = $onceki.Bicim -eq 1 -and $son -and $sonraki -and $son -le $Simdi.AddMinutes(1) -and
        $sonraki -gt $son -and $sonraki -le $son.AddHours(6)
    # Görev tetiklerinin küçük başlama farkları bir tam 15 dakikalık aralığa dönüşmesin.
    if ($gecerli -and $sonraki -gt $Simdi.AddSeconds(30)) {
        if ($Tur -notin 'Suruculer','Store','Programlar' -or $onceki.YenidenBaslat -ne $true) { return }
        $acilis = Get-WindowsAcilisZamani
        if (-not $acilis -or $acilis -le $son) { return }
    }

    $adim = 0
    if ($gecerli -and "$($onceki.Erteleme)" -match '^[1-4]$') { $adim = [int]$onceki.Erteleme }
    $beklemeler = @(15,30,60,120)
    $normalUtc = $Simdi.AddHours(6)
    $tekrarUtc = if ($adim -lt $beklemeler.Count) { $Simdi.AddMinutes($beklemeler[$adim]) } else { $normalUtc }
    $deneme = @{ Neden=$null; TekrarUtc=$tekrarUtc }
    $kayit = [ordered]@{
        Bicim = 1
        SonDenemeUtc = $Simdi.ToString('o')
        SonrakiUtc = $tekrarUtc.ToString('o')
        Erteleme = if ($adim -lt $beklemeler.Count) { $adim + 1 } else { 0 }
        Neden = 'IslemKesildi'
    }
    # Kesilen bir süreç de bir sonraki tetikte aralıksız yeniden çalışmasın.
    Save-ArkaPlanDurumu $Tur $kayit
    try {
        & $Calistir $deneme
    } catch {
        if (-not $deneme.Neden) { $deneme.Neden = Get-ArkaPlanIstisnaNedeni $_.Exception }
        if (-not $deneme.Neden) { $deneme.Neden = 'Hata' }
        throw
    } finally {
        $kayit.Neden = $deneme.Neden
        $kayit.YenidenBaslat = [bool]$deneme.YenidenBaslat
        if ($deneme.Neden -notin 'Baglanti','Kurulum') {
            $kayit.SonrakiUtc = $normalUtc.ToString('o')
            $kayit.Erteleme = 0
        }
        Save-ArkaPlanDurumu $Tur $kayit
    }
}

function Open-YenidenBaslatmaBildirimDurumu {
    [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Software\Uptoday\ArkaPlanGuncelleme')
}

function Send-BekleyenYenidenBaslatmaBildirimi {
    param(
        [string]$MakineKlasoru = (Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) 'Uptoday'),
        [string]$KullaniciKlasoru = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday')
    )
    try {
        $acilis = Get-WindowsAcilisZamani
        if (-not $acilis) { return }
        $acilisKimligi = $acilis.ToString('o')
        $kaynaklar = @(
            @{ Ad='Windows Update'; Kok=$MakineKlasoru; Dizin='WindowsGuncellemeleri'; Onek='Windows-'; Anahtar='WindowsBildirimi' }
            @{ Ad='Microsoft Store'; Kok=$KullaniciKlasoru; Dizin='StoreGuncellemeleri'; Onek='Store-'; Anahtar='StoreBildirimi' }
            @{ Ad='WinGet'; Kok=$KullaniciKlasoru; Dizin='ProgramGuncellemeleri'; Onek='Programlar-'; Anahtar='WinGetBildirimi' }
            @{ Ad='Sürücüler'; Kok=$MakineKlasoru; Dizin='SurucuGuncellemeleri'; Onek='Suruculer-'; Anahtar='SurucuBildirimi' }
        )
        $bekleyen = @(foreach ($kaynak in $kaynaklar) {
            try {
                $dizin = Join-Path $kaynak.Kok $kaynak.Dizin
                foreach ($dosya in Get-GuncellemeKayitDosyalari $dizin $kaynak.Onek -Sinir 0) {
                    if ($dosya.LastWriteTimeUtc -lt $acilis) { continue }
                    try { $rapor = Read-GuncellemeKaydi $dosya } catch { continue }
                    $zaman = ConvertTo-GuncellemeZamani $rapor.BitisUtc
                    if (-not $zaman) { $zaman = ConvertTo-GuncellemeZamani $rapor.BaslangicUtc }
                    if ($zaman -lt $acilis) { continue }

                    $gerekli = switch ($kaynak.Onek) {
                        'Windows-' { $rapor.YenidenBaslatGerekli -eq $true }
                        'Suruculer-' { $rapor.SurucuYenidenBaslat -eq $true }
                        default {
                            [bool]($rapor.Paketler | Where-Object {
                                $_.WinGetKodu -eq '0x8A15010A' -or (Test-WinGetKurulumSonrasiYenidenBaslatma $_.WinGetKodu)
                            } | Select-Object -First 1)
                        }
                    }
                    if ($gerekli) {
                        [pscustomobject]@{ Ad=$kaynak.Ad; Anahtar=$kaynak.Anahtar; Dosya=$dosya.Name }
                        break
                    }
                }
            } catch { continue }
        })
        if (-not $bekleyen.Count) { return }

        $anahtar = Open-YenidenBaslatmaBildirimDurumu
        try {
            $yeni = @(foreach ($kaynak in $bekleyen) {
                $onceki = $anahtar.GetValue($kaynak.Anahtar)
                if ($onceki -eq $acilisKimligi) { continue }
                # Eski sürümde sürücü bildirimi oturum yerine dosya adıyla saklanıyordu.
                if ($kaynak.Anahtar -eq 'SurucuBildirimi' -and $onceki -eq $kaynak.Dosya) {
                    $anahtar.SetValue($kaynak.Anahtar,$acilisKimligi)
                    continue
                }
                $kaynak
            })
            if (-not $yeni.Count) { return }
            # Kullanıcı görevi motoru Initialize-Bakim olmadan yükler. Dil bu görevde ayar dosyasından salt okunur.
            $tercih = $null
            try {
                $ayarYolu = Join-Path $MakineKlasoru 'Ayarlar.json'
                if (Test-Path -LiteralPath $ayarYolu -PathType Leaf) {
                    $tercih = ([IO.File]::ReadAllText($ayarYolu) | ConvertFrom-Json -ErrorAction Stop).ArayuzDili
                }
            } catch {}
            if ((Resolve-UptodayLanguage -Preference $tercih) -eq 'en') {
                $adlar = $(foreach ($kaynak in $yeni) {
                    if ($kaynak.Anahtar -eq 'SurucuBildirimi') { 'Drivers' } else { $kaynak.Ad }
                }) -join ', '
                $baslik = 'Uptoday · Restart required'
                $metin = "Restart required ($adlar). Save your work and restart when convenient. See Overview for details."
            } else {
                $baslik = 'Uptoday · Yeniden başlatma gerekiyor'
                $metin = "Yeniden başlatma gerekiyor ($($yeni.Ad -join ', ')). Açık çalışmalarınızı kaydedin ve uygun olduğunda bilgisayarı yeniden başlatın. Ayrıntılar Genel Bakışta."
            }
            if (Show-WindowsBildirimi -Baslik $baslik -Metin $metin -Sonuc) {
                foreach ($kaynak in $yeni) { $anahtar.SetValue($kaynak.Anahtar,$acilisKimligi) }
            }
        } finally { $anahtar.Dispose() }
    } catch {
        # Bir bildirim hatası güncelleme taramasını durdurmamalı.
    }
}
