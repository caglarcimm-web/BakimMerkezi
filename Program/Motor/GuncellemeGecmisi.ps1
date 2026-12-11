function ConvertTo-GuncellemeZamani($Deger) {
    if ($Deger -is [datetime]) { return $Deger.ToUniversalTime() }
    $tarih = [datetimeoffset]::MinValue
    if ([datetimeoffset]::TryParse([string]$Deger, [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$tarih)) { return $tarih.UtcDateTime }
}

function Read-GuncellemeKaydi([IO.FileInfo]$Dosya) {
    if ($Dosya.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Kayıt bağlantı içeriyor.' }
    # Okuyucu açıkken arka plan görevi yeni raporu atomik olarak yerleştirebilsin.
    $paylasim = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
    $akis = [IO.File]::Open($Dosya.FullName, 'Open', 'Read', $paylasim)
    try {
        if ($akis.Length -gt 2MB) { throw 'Güncelleme kaydı boyut sınırını aşıyor.' }
        $okuyucu = [IO.BinaryReader]::new($akis)
        try { $metin = [Text.Encoding]::UTF8.GetString($okuyucu.ReadBytes(2MB + 1)).TrimStart([char]0xfeff) }
        finally { $okuyucu.Dispose() }
        if ($metin.Length -gt 2MB) { throw 'Güncelleme kaydı boyut sınırını aşıyor.' }
        $kayit = ConvertFrom-Json -InputObject $metin -ErrorAction Stop
        if ($kayit.Bicim -ne 1 -or -not (ConvertTo-GuncellemeZamani $kayit.BaslangicUtc)) { throw 'Kayıt biçimi tanınmadı.' }
        $kayit
    } finally { $akis.Dispose() }
}

function Get-GuncellemeKayitDosyalari([string]$Klasor, [string]$Onek, [int]$Sinir = 30) {
    $kl = Get-Item -LiteralPath $Klasor -ErrorAction SilentlyContinue
    if (-not $kl) { return }
    if (-not $kl.PSIsContainer -or ($kl.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Güncelleme kayıt klasörü doğrulanamadı.'
    }
    $dosyalar = Get-ChildItem -LiteralPath $Klasor -File -Filter "$Onek*.json" -ErrorAction Stop |
        Where-Object { $_.Name -match ('^' + [regex]::Escape($Onek) + '\d{8}T\d{13}Z-[a-f0-9]{32}\.json$') } |
        Sort-Object Name -Descending
    if ($Sinir -gt 0) { $dosyalar | Select-Object -First $Sinir } else { $dosyalar }
}

function ConvertTo-GuncellemeOlayi([string]$Anahtar, [string]$Kaynak, [string]$Islem, $Kayit) {
    $baslangic = ConvertTo-GuncellemeZamani $Kayit.BaslangicUtc
    $bitis = ConvertTo-GuncellemeZamani $Kayit.BitisUtc
    if (-not $baslangic -or ($bitis -and $bitis -lt $baslangic) -or -not $Kayit.Durum) { throw 'Eksik güncelleme kaydı.' }
    $paketler = @(foreach ($p in $Kayit.Paketler) {
        if (-not $p -or -not $p.Ad -or -not $p.Durum) { continue }
        $once = if ($p.OncekiSurum) { $p.OncekiSurum } elseif ($p.TaramaSurumu) { $p.TaramaSurumu } else { $p.Kurulu }
        $sonra = if ($p.SonrakiSurum) { "$($p.SonrakiSurum)" }
            elseif ($p.HedefSurum) { "Hedef $($p.HedefSurum)" }
            elseif ($p.Yeni) { "Hedef $($p.Yeni)" }
            elseif (@($p.KB | Where-Object { $_ }).Count) { (@($p.KB | ForEach-Object { "KB$_" }) -join ', ') }
        $kod = if ($p.WinGetKodu -and $p.WinGetKodu -ne '0x00000000') { $p.WinGetKodu }
            elseif ($p.KurulumHResult -and $p.KurulumHResult -ne '0x00000000') { $p.KurulumHResult }
            elseif ($p.IndirmeHResult -and $p.IndirmeHResult -ne '0x00000000') { $p.IndirmeHResult }
        $neden = [string]$p.Neden
        if ($kod) { $neden = "$neden ($kod)".Trim() }
        [pscustomobject]@{
            Id = [string]$p.Id
            Revizyon = $p.Revizyon
            Ad = [string]$p.Ad
            Durum = [string]$p.Durum
            Surum = (@($once, $sonra | Where-Object { $_ }) -join ' → ')
            Neden = $neden
            Kuruldu = $p.Durum -in 'Güncellendi','Kuruldu' -or ($p.Durum -eq 'Yeniden başlatma bekliyor' -and $p.KurulumKodu -eq 2)
            YenidenBaslat = $p.YenidenBaslatGerekli -eq $true -or $p.YenidenBaslat -eq $true -or
                $p.WinGetKodu -in '0x8A150109','0x8A15010A','0x8A15010B','0x00000BC2','0x00000669'
        }
    })
    $kurulan = @($paketler | Where-Object Kuruldu).Count
    $atlanan = @($paketler | Where-Object Durum -in 'Atlandı','Ertelendi','Güncelleme yok').Count + [int]$Kayit.HaricTutulanSayisi
    $durum = if ($bitis) { [string]$Kayit.Durum } else { 'Tamamlanma kaydı yok' }
    $zaman = if ($bitis) { $bitis } else { $baslangic }
    $tekrar = ConvertTo-GuncellemeZamani $Kayit.SonrakiDenemeUtc
    [pscustomobject]@{
        Anahtar = $Anahtar
        Kaynak = $Kaynak
        Islem = $Islem
        ZamanUtc = $zaman
        Tarih = $zaman.ToLocalTime().ToString('dd.MM.yyyy HH:mm')
        Durum = $durum
        Neden = [string]$Kayit.Neden
        SonrakiDeneme = if ($tekrar) { $tekrar.ToLocalTime().ToString('dd.MM.yyyy HH:mm') } else { $null }
        Kapsam = [string]$Kayit.Kapsam
        HaricTutulanSayisi = [int]$Kayit.HaricTutulanSayisi
        Kurulan = $kurulan
        Atlanan = $atlanan
        OnayBekleyen = @($paketler | Where-Object Durum -eq 'Onay bekliyor').Count
        YenidenBaslat = $Kayit.YenidenBaslatGerekli -eq $true -or @($paketler | Where-Object YenidenBaslat).Count -gt 0
        Paketler = $paketler
    }
}

function Get-UptodayUserHistoryFolder {
    param([switch]$Olustur)
    $temel = [Environment]::GetFolderPath('LocalApplicationData')
    if (-not $temel) { throw 'Yerel kullanıcı veri klasörü bulunamadı.' }
    $yol = Join-Path $temel 'Uptoday'
    $kok = Get-Item -LiteralPath $temel -Force -ErrorAction Stop
    for ($ust = $kok; $ust; $ust = $ust.Parent) {
        if (-not $ust.PSIsContainer -or ($ust.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Kullanıcı geçmişi klasörünün üst yolu doğrulanamadı.'
        }
    }
    if ($Olustur) { [void][IO.Directory]::CreateDirectory($yol) }
    $oge = Get-Item -LiteralPath $yol -Force -ErrorAction SilentlyContinue
    if ($oge -and (-not $oge.PSIsContainer -or ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw 'Kullanıcı geçmişi klasörü doğrulanamadı.'
    }
    $yol
}

function Save-UptodayGuncellemeKaydi {
    param(
        [Parameter(Mandatory)][ValidateSet('Windows','Store','Suruculer','Programlar')][string]$Kaynak,
        [Parameter(Mandatory)][datetime]$Baslangic,
        [object[]]$Paketler = @(),
        [string]$Durum = 'İşlem tamamlandı',
        [string]$Neden,
        [string]$Kapsam,
        [switch]$Tarama,
        [switch]$Kullanici,
        [switch]$KullaniciKlasorune,
        [switch]$Bakim,
        [switch]$YenidenBaslat
    )
    # Yönetici çalışmaları korumalı ProgramData kaydını kullanır. Yalnızca normal kullanıcı işi kendi profiline yazabilir.
    try {
        $veri = if ($KullaniciKlasorune -and $Kullanici -and -not (Test-Yonetici)) { Get-UptodayUserHistoryFolder -Olustur } else { Get-VeriKlasoru }
        if (-not $veri) { return }
        $klasor = Join-Path $veri 'GuncellemeGecmisi'
        [void][IO.Directory]::CreateDirectory($klasor)
        if ((Get-Item -LiteralPath $klasor -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Kayıt klasörü bağlantı içeriyor.' }
        $sid = if ($Kullanici) { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
        $onek = $Kaynak + '-' + $(if ($sid) { $sid + '-' })
        $bitis = [DateTime]::UtcNow
        $ad = $onek + $bitis.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + [guid]::NewGuid().ToString('N') + '.json'
        Save-SessizGuncellemeRaporu @{
            Bicim=1; BaslangicUtc=$Baslangic.ToUniversalTime().ToString('o'); BitisUtc=$bitis.ToString('o')
            Durum=$Durum; Neden=$Neden; Kapsam=$Kapsam; Paketler=@($Paketler)
            Tarama=[bool]$Tarama; Bakim=[bool]$Bakim; KullaniciSid=$sid; YenidenBaslatGerekli=[bool]$YenidenBaslat
        } (Join-Path $klasor $ad)
        Get-GuncellemeKayitDosyalari $klasor $onek 200 | Select-Object -Skip 30 |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue }
    } catch { Uyari 'İşlem sonucu güncelleme geçmişine yazılamadı.' }
}

function Save-UptodayUygulamaSonuclari {
    param([datetime]$Baslangic, [object[]]$Sonuclar, [switch]$Bakim)
    $store = @($Sonuclar | Where-Object Kaynak -eq 'msstore')
    $programlar = @($Sonuclar | Where-Object Kaynak -ne 'msstore')
    $kullaniciKlasorune = -not $Bakim -and -not (Test-Yonetici)
    if ($store.Count) { Save-UptodayGuncellemeKaydi -Kaynak Store -Baslangic $Baslangic -Paketler $store -Kullanici -KullaniciKlasorune:$kullaniciKlasorune -Bakim:$Bakim }
    if ($programlar.Count) { Save-UptodayGuncellemeKaydi -Kaynak Programlar -Baslangic $Baslangic -Paketler $programlar -Kullanici -KullaniciKlasorune:$kullaniciKlasorune -Bakim:$Bakim }
}

function Get-GuncellemeGecmisi {
    param(
        [string]$MakineKlasoru = (Get-VeriKlasoru),
        [string]$KullaniciKlasoru = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday'),
        [switch]$KullaniciKayitlariniGizle
    )
    $adlar = [ordered]@{ Windows='Windows Update'; Store='Microsoft Store'; Suruculer='Sürücüler'; Programlar='Kurulu programlar' }
    $kayitlar = [Collections.Generic.List[object]]::new()
    $okunamayan = 0
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $kaynaklar = @(
        @{ Id='Windows'; Kok=$MakineKlasoru; Klasor='WindowsGuncellemeleri'; Onek='Windows-'; Islem='Arka plan kurulumu' }
        @{ Id='Windows'; Kok=$MakineKlasoru; Klasor='GuncellemeGecmisi'; Onek='Windows-'; Islem='Bakım' }
        @{ Id='Suruculer'; Kok=$MakineKlasoru; Klasor='GuncellemeGecmisi'; Onek='Suruculer-'; Islem='Sürücü işlemi' }
        @{ Id='Suruculer'; Kok=$MakineKlasoru; Klasor='SurucuGuncellemeleri'; Onek='Suruculer-'; Islem='Arka plan kurulumu' }
    )
    if (-not $KullaniciKayitlariniGizle) {
        $kaynaklar += @(
            @{ Id='Store'; Kok=$KullaniciKlasoru; Klasor='StoreGuncellemeleri'; Onek='Store-'; WinGet=$true; Islem='Arka plan kurulumu' }
            @{ Id='Programlar'; Kok=$KullaniciKlasoru; Klasor='ProgramGuncellemeleri'; Onek='Programlar-'; WinGet=$true; Islem='Arka plan kurulumu' }
            @{ Id='Store'; Kok=$KullaniciKlasoru; Klasor='GuncellemeGecmisi'; Onek="Store-$sid-"; Islem='Elle güncelleme'; Sid=$sid }
            @{ Id='Programlar'; Kok=$KullaniciKlasoru; Klasor='GuncellemeGecmisi'; Onek="Programlar-$sid-"; Islem='Elle güncelleme'; Sid=$sid }
            @{ Id='Suruculer'; Kok=$KullaniciKlasoru; Klasor='GuncellemeGecmisi'; Onek="Suruculer-$sid-"; Islem='Sürücü işlemi'; Sid=$sid }
            @{ Id='Store'; Kok=$MakineKlasoru; Klasor='GuncellemeGecmisi'; Onek="Store-$sid-"; Islem='Elle güncelleme'; Sid=$sid }
            @{ Id='Programlar'; Kok=$MakineKlasoru; Klasor='GuncellemeGecmisi'; Onek="Programlar-$sid-"; Islem='Elle güncelleme'; Sid=$sid }
        )
    }
    foreach ($k in $kaynaklar) {
        if (-not $k.Kok) { continue }
        try {
            $kok = Get-Item -LiteralPath $k.Kok -ErrorAction SilentlyContinue
            if ($kok -and ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Kayıt kökü bağlantı içeriyor.' }
            $klasor = Join-Path $k.Kok $k.Klasor
            $dosyalar = if ($k.WinGet) { Get-SessizWinGetRaporDosyalari $klasor $k.Onek }
                else { Get-GuncellemeKayitDosyalari $klasor $k.Onek }
            foreach ($dosya in $dosyalar) {
                try {
                    $r = Read-GuncellemeKaydi $dosya
                    if ($k.Sid -and $r.KullaniciSid -ne $k.Sid) { throw 'Kullanıcı kaydı doğrulanamadı.' }
                    if (-not $r.PSObject.Properties['Paketler']) { throw 'Paket bilgisi eksik.' }
                    $islem = if ($r.Toplu) { 'Tümünü güncelle' } elseif ($r.Tarama) { 'Tarama' } elseif ($r.Bakim) { 'Bakım' } else { $k.Islem }
                    $kayitlar.Add((ConvertTo-GuncellemeOlayi $dosya.Name $k.Id $islem $r))
                } catch { $okunamayan++ }
            }
        } catch { $okunamayan++ }
    }
    if (-not $KullaniciKayitlariniGizle -and $KullaniciKlasoru) {
        try {
            foreach ($klasor in $KullaniciKlasoru, (Join-Path $KullaniciKlasoru 'GuncellemeTaramasi')) {
                $kl = Get-Item -LiteralPath $klasor -ErrorAction SilentlyContinue
                if ($kl -and ($kl.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Tarama klasörü bağlantı içeriyor.' }
            }
            $taramaDizini = Join-Path $KullaniciKlasoru 'GuncellemeTaramasi'
            $gorulen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($dosyaAdi in 'SonTarama.json','SonBasariliTarama.json') {
                $dosya = Get-Item -LiteralPath (Join-Path $taramaDizini $dosyaAdi) -ErrorAction SilentlyContinue
                if (-not $dosya) { continue }
                try { $tarama = Read-GuncellemeKaydi $dosya } catch { $okunamayan++; continue }
                foreach ($id in $adlar.Keys) {
                    $r = $tarama.Kaynaklar.$id
                    if (-not $r) {
                        if ($dosyaAdi -eq 'SonTarama.json') { $okunamayan++ }
                        continue
                    }
                    if ($r.Durum -eq 'Bekliyor') { continue }
                    $baslangic = if ($r.BaslangicUtc) { $r.BaslangicUtc } else { $tarama.BaslangicUtc }
                    $basarili = Get-BasariliTaramaZamani $r $baslangic
                    if ($dosyaAdi -eq 'SonBasariliTarama.json' -and -not $basarili) { $okunamayan++; continue }
                    try {
                        $paketler = @(foreach ($p in $r.Adaylar) {
                            if ($p.Ad) {
                                [pscustomobject]@{
                                    Ad=$p.Ad; Kurulu=$p.Kurulu; Yeni=$p.Yeni
                                    Neden=$p.Engel
                                    Durum=if ($p.IstekUzerine) { 'İsteğe bağlı' } elseif ($p.Engel) { 'Atlandı' } else { 'Güncelleme adayı' }
                                }
                            }
                        })
                        $kayit = [pscustomobject]@{ BaslangicUtc=$baslangic; BitisUtc=$r.BitisUtc; Durum=$r.Durum; Neden=$r.Neden; Kapsam=$r.Kapsam; SonrakiDenemeUtc=$r.SonrakiDenemeUtc; Paketler=$paketler }
                        if ($r.Durum -eq 'Güncelleme bulundu' -and $paketler.Count -and -not @($paketler | Where-Object Durum -eq 'Güncelleme adayı').Count) {
                            $kayit.Durum = 'Otomatik kuruluma uygun paket yok'
                        }
                        $anahtar = "Tarama-$id-" + (ConvertTo-GuncellemeZamani $baslangic).Ticks
                        $olay = ConvertTo-GuncellemeOlayi $anahtar $id 'Otomatik tarama' $kayit
                        $olay.Anahtar += "-$($olay.ZamanUtc.Ticks)"
                        if ($gorulen.Add($olay.Anahtar)) {
                            $olay | Add-Member -NotePropertyName BasariliTarama -NotePropertyValue ([bool]$basarili)
                            $kayitlar.Add($olay)
                        }
                    } catch { $okunamayan++ }
                }
            }
        } catch { $okunamayan++ }
    }

    $gecmis = @(foreach ($r in ($kayitlar | Sort-Object ZamanUtc -Descending)) {
        $r | Add-Member -NotePropertyName Etiket -NotePropertyValue "$($r.Tarih) · $($adlar[$r.Kaynak]) · $($r.Islem)" -PassThru
    })
    $ozet = @(foreach ($id in $adlar.Keys) {
        $onceki = @($gecmis | Where-Object Kaynak -eq $id)
        $son = $onceki | Select-Object -First 1
        $sonBasarili = $onceki | Where-Object BasariliTarama | Select-Object -First 1
        $sonKurulum = $onceki | Where-Object Kurulan -gt 0 | Select-Object -First 1
        $durum = if ($son) { $son.Durum }
            elseif ($KullaniciKayitlariniGizle -and $id -in 'Store','Programlar') { 'Bu oturumun kayıtları gösterilemiyor' }
            else { 'Henüz kayıt yok' }
        [pscustomobject]@{
            Ad=$adlar[$id]; Tarih=if ($son) { $son.Tarih } else { '—' }; Durum=$durum
            SonBasarili=if ($sonBasarili) { $sonBasarili.Tarih } else { '—' }
            Kurulum=if ($sonKurulum) { "$($sonKurulum.Kurulan) paket · $($sonKurulum.Tarih)" } else { '—' }
        }
    })

    # Geçmişteki bir gereksinim yeni bir Windows oturumunda hâlâ bekliyormuş gibi gösterilmez.
    $sonIstek = $gecmis | Where-Object YenidenBaslat | Select-Object -First 1
    $acilis = Get-WindowsAcilisZamani
    $windows = try {
        if (Test-YenidenBaslatmaBekliyor) { $true } else { [bool](Test-WindowsYamaYenidenBaslatma) }
    } catch { $null }
    $yeniden = if ($windows -or ($sonIstek -and $acilis -and $sonIstek.ZamanUtc -ge $acilis)) { 'Gerekli' }
        elseif ($null -eq $windows -or ($sonIstek -and -not $acilis)) { 'Doğrulanamadı' }
        else { 'Bekleyen yeniden başlatma yok' }
    [pscustomobject]@{ Kaynaklar=$ozet; Gecmis=$gecmis; YenidenBaslat=$yeniden; Okunamayan=$okunamayan; FarkliHesap=[bool]$KullaniciKayitlariniGizle }
}
