# --- Temizlik ----------------------------------------------------------------------------
function Add-AtlananKayit($Liste, [string]$Oge, [string]$Neden) {
    if ($Liste.Count -lt 50) { $Liste.Add([pscustomobject]@{ Oge=$Oge; Neden=$Neden }) }
    elseif ($Liste.Count -eq 50) { $Liste.Add([pscustomobject]@{ Oge='Diğer öğeler'; Neden='Listede ilk 50 ayrıntı gösteriliyor.' }) }
}

function Get-AtlamaNedeni([System.Management.Automation.ErrorRecord]$Hata, [string]$Varsayilan) {
    $ex = $Hata.Exception
    if ($ex -is [System.Management.Automation.MethodInvocationException] -and $ex.InnerException) { $ex = $ex.InnerException }
    $kod = $ex.HResult -band 0xFFFF
    if ($kod -in 32,33) { return 'Dosya başka bir işlem tarafından kullanılıyor.' }
    if ($ex -is [UnauthorizedAccessException]) { return 'Erişim izni yok.' }
    switch ($Hata.CategoryInfo.Category) {
        'PermissionDenied' { return 'Erişim izni yok.' }
        'ObjectNotFound' { return 'Öğe artık bulunamıyor.' }
        'ResourceBusy' { return 'Öğe kullanımda.' }
    }
    return $Varsayilan
}

function Format-Boyut([double]$Bayt) {
    if ($Bayt -lt 1KB) { return ('{0:N0} B' -f $Bayt) }
    if ($Bayt -lt 1MB) { return ('{0:N1} KB' -f ($Bayt / 1KB)) }
    if ($Bayt -ge 1GB) { '{0:N1} GB' -f ($Bayt / 1GB) } else { '{0:N1} MB' -f ($Bayt / 1MB) }
}

# Tarayıcıların yalnızca önbellek klasörleri. Şifre, geçmiş, çerez, yer imi ve oturumlara dokunulmaz.
function Get-TarayiciOnbellekleri {
    $la = $env:LOCALAPPDATA
    if (-not $la) { return }
    $kromlar = @(
        @{ Kod = 'Chrome';  Ad = 'Google Chrome';  Surec = 'chrome';  Kok = "$la\Google\Chrome\User Data" }
        @{ Kod = 'Edge';    Ad = 'Microsoft Edge'; Surec = 'msedge';  Kok = "$la\Microsoft\Edge\User Data" }
        @{ Kod = 'Brave';   Ad = 'Brave';          Surec = 'brave';   Kok = "$la\BraveSoftware\Brave-Browser\User Data" }
        @{ Kod = 'Vivaldi'; Ad = 'Vivaldi';        Surec = 'vivaldi'; Kok = "$la\Vivaldi\User Data" }
        @{ Kod = 'Yandex';  Ad = 'Yandex Browser'; Surec = 'browser'; Kok = "$la\Yandex\YandexBrowser\User Data" }
        # Opera'nın LOCALAPPDATA tarafı yalnızca önbellek tutar; profil klasörü doğrudan budur
        @{ Kod = 'Opera';   Ad = 'Opera';          Surec = 'opera';   Kok = "$la\Opera Software\Opera Stable"; TekProfil = $true }
        @{ Kod = 'OperaGX'; Ad = 'Opera GX';       Surec = 'opera';   Kok = "$la\Opera Software\Opera GX Stable"; TekProfil = $true }
    )
    foreach ($t in $kromlar) {
        if (-not [IO.Directory]::Exists($t.Kok)) { continue }
        $profiller = if ($t.TekProfil) { @($t.Kok) } else {
            @(Get-ChildItem -LiteralPath $t.Kok -Directory -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -eq 'Guest Profile' } | ForEach-Object FullName)
        }
        $kokler = @(foreach ($p in $profiller) { foreach ($a in 'Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache') { Join-Path $p $a } }) +
                  @(foreach ($a in 'ShaderCache', 'GrShaderCache', 'GraphiteDawnCache') { Join-Path $t.Kok $a })
        @{ Kod = "Tarayici$($t.Kod)"; Ad = "$($t.Ad) önbelleği"; Aciklama = 'Sitelerden indirilmiş geçici dosyalar. Şifreler, geçmiş ve oturumlar silinmez.'; Kokler = $kokler; Gun = 0; Surec = $t.Surec; Otomatik = $false }
    }
    $ff = "$la\Mozilla\Firefox\Profiles"
    if ([IO.Directory]::Exists($ff)) {
        $kokler = @(Get-ChildItem -LiteralPath $ff -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'cache2'; Join-Path $_.FullName 'startupCache' })
        @{ Kod = 'TarayiciFirefox'; Ad = 'Mozilla Firefox önbelleği'; Aciklama = 'Sitelerden indirilmiş geçici dosyalar. Şifreler, geçmiş ve oturumlar silinmez.'; Kokler = $kokler; Gun = 0; Surec = 'firefox'; Otomatik = $false }
    }
}

# Otomatik = haftalık/tam bakımda sormadan temizlenir. Diğerleri yalnızca kullanıcı seçerse.
function Get-TemizlikKategorileri {
    $la = $env:LOCALAPPDATA; $win = $env:SystemRoot; $pd = $env:ProgramData; $sd = $env:SystemDrive
    $sid = try { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { $null }
    $cop = @(if ($sid) { [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { Join-Path $_.RootDirectory.FullName "`$Recycle.Bin\$sid" } })
    @(
        @{ Kod = 'KullaniciTemp'; Ad = 'Kullanıcı geçici dosyaları'; Aciklama = 'Programların bıraktığı geçici dosyalar (2 günden eski).'; Kokler = @("$la\Temp"); Gun = 2; Otomatik = $true }
        @{ Kod = 'WindowsTemp'; Ad = 'Windows geçici dosyaları'; Aciklama = 'Windows ve kurulumların geçici dosyaları (2 günden eski).'; Kokler = @("$win\Temp"); Gun = 2; Otomatik = $true }
    ) + @(Get-TarayiciOnbellekleri) + @(
        @{ Kod = 'HataRaporlari'; Ad = 'Windows hata raporları'; Aciklama = 'Çöken programlar için oluşturulmuş hata raporları.'; Gun = 0; Otomatik = $true
           Kokler = @("$pd\Microsoft\Windows\WER\ReportArchive", "$pd\Microsoft\Windows\WER\ReportQueue", "$la\Microsoft\Windows\WER\ReportArchive", "$la\Microsoft\Windows\WER\ReportQueue") }
        @{ Kod = 'Dokumler'; Ad = 'Çökme dökümleri'; Aciklama = 'Mavi ekran ve program çökmesi dökümleri. Yalnızca çökmenin nedeni araştırılacaksa gerekir.'; Gun = 0; Otomatik = $false
           Kokler = @("$win\Minidump", "$win\MEMORY.DMP", "$la\CrashDumps") }
        @{ Kod = 'Golgelendirici'; Ad = 'Ekran kartı gölgelendirici önbelleği'; Aciklama = 'Oyunların derlenmiş grafik önbelleği; yeniden oluşturulur (oyunlar ilk açılışta kısa süre takılabilir).'; Gun = 0; Otomatik = $false
           Kokler = @("$la\D3DSCache", "$la\NVIDIA\DXCache", "$la\NVIDIA\GLCache", "$la\AMD\DxCache", "$la\AMD\DxcCache", "$la\AMD\GLCache", "$la\Intel\ShaderCache") }
        @{ Kod = 'Gunlukler'; Ad = 'Eski Windows günlükleri'; Aciklama = 'Windows kurulum ve bakım günlükleri (30 günden eski).'; Kokler = @("$win\Logs"); Desen = @('*.log', '*.etl', '*.cab'); Gun = 30; Otomatik = $true }
        @{ Kod = 'TeslimIyilestirme'; Ad = 'Teslim İyileştirme önbelleği'; Aciklama = 'Windows güncellemelerinin paylaşım önbelleği; gerekirse yeniden indirilir.'; Gun = 0; Tur = 'TeslimIyilestirme'; Otomatik = $true
           Kokler = @("$win\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache") }
        @{ Kod = 'GeriDonusum'; Ad = 'Geri Dönüşüm Kutusu'; Aciklama = 'Silinmiş dosyalar. Boşaltılınca geri getirilemez.'; Kokler = $cop; Gun = 0; Tur = 'GeriDonusum'; Otomatik = $false }
        @{ Kod = 'EskiWindows'; Ad = 'Önceki Windows kurulumu'; Aciklama = 'Windows.old ve yükseltme artıkları. Silinince önceki Windows sürümüne geri dönülemez.'; Gun = 0; Tur = 'EskiWindows'; Otomatik = $false
           Kokler = @("$sd\Windows.old", "$sd\`$Windows.~BT", "$sd\`$Windows.~WS") }
    )
}

function Test-TemizlikYolu([IO.FileSystemInfo]$Oge) {
    $yasak = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline
    $d = if ($Oge -is [IO.DirectoryInfo]) { $Oge } else { $Oge.Directory }
    while ($d) {
        if ([IO.File]::GetAttributes($d.FullName) -band $yasak) { return $false }
        $d = $d.Parent
    }
    return $true
}

# Kategorinin klasörlerini gezer; -Sil verilirse uygun dosyaları kilitli tutamaçla siler.
# Bağlantılara (junction/symlink) girilmez; kullanımda, salt okunur ya da sistem dosyaları atlanır.
function Invoke-TemizlikTaramasi {
    param([Parameter(Mandatory)]$Kategori, [switch]$Sil, [int]$EnCokDosya = 300000)
    $bayt = [int64]0; $sayi = 0; $atlanan = 0; $kismi = $false; $gorulen = 0; $tekrar = $false
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    $klasorler = New-Object 'System.Collections.Generic.List[System.IO.DirectoryInfo]'
    $yigin = New-Object 'System.Collections.Generic.Stack[System.IO.FileSystemInfo]'
    $esik = [datetime]::UtcNow.AddDays(-[int]$Kategori.Gun)
    $desen = @($Kategori.Desen | Where-Object { $_ }); if (-not $desen.Count) { $desen = @('*') }
    $yasak = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline
    if ($Sil) { Initialize-GuvenliSilme }
    # -cmatch: tr-TR'de büyük/küçük harf duyarsız [A-Z] aralığı güvenilmez
    $kokler = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in @($Kategori.Kokler | Where-Object { "$_" -cmatch '^[A-Za-z]:\\.' })) {
        try {
            $oge = Get-Item -LiteralPath $k -Force -ErrorAction Stop
            if (-not $kokler.Add($oge.FullName.TrimEnd('\'))) { continue }
            if (($oge.Attributes -band $yasak) -or -not (Test-TemizlikYolu $oge)) {
                $kismi = $true
                Add-AtlananKayit $atlananlar $k 'Bağlantılı veya çevrimdışı konum atlandı.'
                continue
            }
            $yigin.Push($oge)
        } catch {
            if ($_.CategoryInfo.Category -ne 'ObjectNotFound') {
                $kismi = $true
                Add-AtlananKayit $atlananlar $k (Get-AtlamaNedeni $_ 'Konum okunamadı.')
            }
        }
    }
    while ($yigin.Count) {
        $oge = $yigin.Pop()
        $dosyalar = if ($oge -is [IO.DirectoryInfo]) {
            try { @($oge.EnumerateFileSystemInfos()) }
            catch {
                $kismi = $true
                Add-AtlananKayit $atlananlar $oge.FullName (Get-AtlamaNedeni $_ 'Klasör okunamadı.')
                @()
            }
        } else { @($oge) }
        foreach ($f in $dosyalar) {
            if ($f.Attributes -band $yasak) {
                if ($Kategori.Tur) { $kismi = $true }
                Add-AtlananKayit $atlananlar $f.FullName 'Bağlantılı veya çevrimdışı öğe atlandı.'
                continue
            }
            if ($Kategori.Kod -eq 'GeriDonusum' -and $f.Name -eq 'desktop.ini') { continue }   # Windows'un kutu klasörü ayarı, çöp değil
            if ($f -is [IO.DirectoryInfo]) { $yigin.Push($f); $klasorler.Add($f); continue }
            if ($f.LastWriteTimeUtc -gt $esik -or -not ($desen | Where-Object { $f.Name -like $_ })) { continue }
            if (++$gorulen -gt $EnCokDosya) {
                $kismi = $true
                Add-AtlananKayit $atlananlar $Kategori.Ad 'Dosya tarama sınırına ulaşıldı.'
                $yigin.Clear()
                break
            }
            if (-not $Kategori.Tur -and ($f.Attributes -band ([IO.FileAttributes]::ReadOnly -bor [IO.FileAttributes]::System))) {
                $atlanan++
                Add-AtlananKayit $atlananlar $f.FullName 'Dosya salt okunur veya koruma altında.'
                continue
            }
            if (-not $Sil) { $bayt += $f.Length; $sayi++; continue }
            try {
                $kod = [Uptoday.SafeTempFile]::Remove($f.FullName, $f.Length, $f.LastWriteTimeUtc.Ticks, $f.CreationTimeUtc.Ticks)
                if ($kod -eq 0) { $bayt += $f.Length; $sayi++; continue }
                $atlanan++
                $neden = switch ($kod) {
                    -1 { 'Dosyanın güvenli yolu doğrulanamadı.' }
                    -2 { 'Dosya salt okunur veya koruma altında.' }
                    -3 { $tekrar = $true; 'Dosya taramadan sonra değişti.' }
                    { $_ -in 2,3 } { 'Dosya artık bulunamıyor.' }
                    5 {
                        if ($f.Attributes -band ([IO.FileAttributes]::ReadOnly -bor [IO.FileAttributes]::System)) { 'Dosya salt okunur veya koruma altında.' }
                        else { $tekrar = $true; 'Erişim izni yok.' }
                    }
                    { $_ -in 32,33 } { $tekrar = $true; 'Dosya kullanımda. İlgili programı kapatıp yeniden deneyin.' }
                    default { $tekrar = $true; "Windows dosyayı silemedi (kod $kod)." }
                }
                Add-AtlananKayit $atlananlar $f.FullName $neden
            } catch {
                $atlanan++
                $tekrar = $true
                Add-AtlananKayit $atlananlar $f.FullName (Get-AtlamaNedeni $_ 'Dosya silinemedi.')
            }
        }
    }
    if ($Sil) {
        # İçi boşalan alt klasörler (kök klasörler kalır). Yeni oluşturulmuş boş klasöre dokunulmaz; bir program onu kullanıyor olabilir.
        $klasorEsik = [datetime]::UtcNow.AddDays(-[math]::Max(1, [int]$Kategori.Gun))
        for ($i = $klasorler.Count - 1; $i -ge 0; $i--) {
            $d = $klasorler[$i]
            # Tarama anındaki tarih kullanılır; dosya silmek klasörün tarihini yeniler. Delete($false) yalnızca boş klasörü siler.
            if ($d.LastWriteTimeUtc -ge $klasorEsik) { continue }
            try { if (Test-TemizlikYolu $d) { [IO.Directory]::Delete($d.FullName, $false) } } catch {}
        }
    }
    [pscustomobject]@{ Bayt = $bayt; Sayi = $sayi; Atlanan = $atlanan; Kismi = $kismi; Atlananlar = $atlananlar.ToArray(); YenidenDenenebilir = $tekrar }
}

function Test-SurecCalisiyor([string]$Ad) { [bool]($Ad -and (Get-Process -Name $Ad -ErrorAction SilentlyContinue)) }

# Tek kategoriyi ölçer ya da (-Sil) temizler. Özel türler Windows'un kendi yöntemiyle silinir.
function Invoke-TemizlikKategorisi {
    param([Parameter(Mandatory)]$Kategori, [switch]$Sil)
    $durum = $null
    $kullanilabilir = $true
    if (Test-SurecCalisiyor $Kategori.Surec) { $durum = 'Tarayıcı açık (arka planda çalışıyor olabilir); temizlemek için kapatın.' }
    $olcum = Invoke-TemizlikTaramasi $Kategori
    $sonuc = $olcum
    if ($Sil -and $Kategori.Tur -and $olcum.Kismi) {
        $durum = 'Tarama eksik olduğu için toplu temizlik ertelendi. Yeniden tarayın.'
    }
    if ($Sil -and -not $durum -and $Kategori.Surec -and (Test-SurecCalisiyor $Kategori.Surec)) {
        $durum = 'Tarayıcı tarama sırasında açıldı. Kapatıp yeniden deneyin.'
    }
    if ($Sil -and -not $durum -and $olcum.Sayi -gt 0) {
        switch ("$($Kategori.Tur)") {
            'GeriDonusum' {
                try { Clear-RecycleBin -Force -ErrorAction Stop }
                catch { $durum = "Geri Dönüşüm Kutusu boşaltılamadı: $($_.Exception.Message)" }
            }
            'TeslimIyilestirme' {
                if (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue) {
                    try { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop } catch { $durum = "Windows önbelleği silmeyi reddetti: $($_.Exception.Message)" }
                    # Windows işlemlerinin sonucu aşağıda yeniden taranır.
                } else { $sonuc = Invoke-TemizlikTaramasi $Kategori -Sil }
            }
            'EskiWindows' {
                # Windows.old izinleri elle silmeye izin vermez; Disk Temizleme'nin kendi işleyicileri kullanılır
                $vc = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
                $isleyiciler = @('Previous Installations', 'Temporary Setup Files' | Where-Object { Test-Path -LiteralPath "$vc\$_" })
                $cm = Join-Path $env:SystemRoot 'System32\cleanmgr.exe'
                if (-not $isleyiciler.Count -or -not (Test-Path -LiteralPath $cm)) { $durum = 'Disk Temizleme bu Windows''ta bulunamadı.'; $kullanilabilir = $false; $sonuc = $null; break }
                $eklenen = New-Object 'System.Collections.Generic.List[string]'
                try {
                    # /sagerun aynı numarayı tüm işleyicilerde okur; kayıtlı profillere dokunma.
                    $kullanilan = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                    foreach ($anahtar in Get-ChildItem -LiteralPath $vc -ErrorAction Stop) {
                        foreach ($ad in $anahtar.Property) { [void]$kullanilan.Add($ad) }
                    }
                    $profil = 1
                    while ($profil -le 9999 -and $kullanilan.Contains(('StateFlags{0:D4}' -f $profil))) { $profil++ }
                    if ($profil -gt 9999) { throw 'Boş Disk Temizleme profili bulunamadı.' }
                    $bayrak = 'StateFlags{0:D4}' -f $profil
                    foreach ($a in $isleyiciler) {
                        $yol = "$vc\$a"
                        New-ItemProperty -LiteralPath $yol -Name $bayrak -Value 2 -PropertyType DWord -ErrorAction Stop | Out-Null
                        $eklenen.Add($yol)
                    }
                    $p = Start-Process -FilePath $cm -ArgumentList "/sagerun:$profil" -Wait -PassThru -WindowStyle Hidden -ErrorAction Stop
                    if ($p.ExitCode) { $durum = "Disk Temizleme kod $($p.ExitCode) ile bitti." }
                } catch { $durum = "Disk Temizleme çalıştırılamadı: $($_.Exception.Message)" }
                finally {
                    foreach ($yol in $eklenen) {
                        try { Remove-ItemProperty -LiteralPath $yol -Name $bayrak -ErrorAction Stop }
                        catch { $durum = ("$durum Geçici Disk Temizleme profili kaldırılamadı: $($_.Exception.Message)").Trim() }
                    }
                }
                # Windows işlemlerinin sonucu aşağıda yeniden taranır.
            }
            default { $sonuc = Invoke-TemizlikTaramasi $Kategori -Sil }
        }
        if ($sonuc -eq $olcum) {
            $kalan = Invoke-TemizlikTaramasi $Kategori
            $kismi = $olcum.Kismi -or $kalan.Kismi
            $sonuc = [pscustomobject]@{
                Bayt = if ($kismi) { 0 } else { [math]::Max([long]0, $olcum.Bayt - $kalan.Bayt) }
                Sayi = if ($kismi) { 0 } else { [math]::Max([long]0, $olcum.Sayi - $kalan.Sayi) }
                Atlanan = $kalan.Sayi
                YenidenDenenebilir = [bool]$kalan.Sayi
                Kismi = $kismi
                Atlananlar = @($olcum.Atlananlar) + @($kalan.Atlananlar)
            }
            if ($kismi) { $durum = ("$durum Temizlenen miktar doğrulanamadı.").Trim() }
        }
    }
    if (-not $sonuc -or ($Sil -and $sonuc -eq $olcum)) {
        $sonuc = [pscustomobject]@{ Bayt = 0; Sayi = 0; Atlanan = $olcum.Sayi + $olcum.Atlanan; YenidenDenenebilir = [bool]$olcum.Sayi; Kismi = $olcum.Kismi; Atlananlar = $olcum.Atlananlar }
    }
    if (-not $durum -and $sonuc.Kismi) { $durum = 'Bazı konumlara erişilemedi ya da tarama sınırına ulaşıldı.' }
    if ($Sil -and -not $durum -and $sonuc.Atlanan -and -not @($sonuc.Atlananlar | Where-Object { $_ }).Count) {
        $durum = 'Windows bazı öğeleri bırakmış; Windows bu öğeler için ayrı bir neden bildirmedi.'
    }
    [pscustomobject]@{
        Kod = $Kategori.Kod; Ad = $Kategori.Ad; Aciklama = $Kategori.Aciklama; Otomatik = [bool]$Kategori.Otomatik
        Bayt = [int64]$sonuc.Bayt; Boyut = Format-Boyut $sonuc.Bayt; Sayi = [int]$sonuc.Sayi; Atlanan = [int]$sonuc.Atlanan
        Kismi = [bool]$sonuc.Kismi; Durum = $durum; Atlananlar = @($sonuc.Atlananlar | Where-Object { $_ })
        YenidenDenenebilir = [bool]($Sil -and $kullanilabilir -and ($sonuc.YenidenDenenebilir -or $sonuc.Kismi))
    }
}

# Önizleme: yalnızca okuma yapar. Boş kategoriler listelenmez.
function Find-TemizlikKategorileri {
    param([switch]$SadeceGecici)
    $liste = @(foreach ($k in Get-TemizlikKategorileri) {
        if ($SadeceGecici -and $k.Kod -notin 'KullaniciTemp','WindowsTemp') { continue }
        Invoke-TemizlikKategorisi $k
    })
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($s in $liste) {
        foreach ($a in $s.Atlananlar) { Add-AtlananKayit $atlananlar $a.Oge $a.Neden }
    }
    [pscustomobject]@{
        Kategoriler = @($liste | Where-Object Sayi | Sort-Object Bayt -Descending)
        Kismi = [bool]@($liste | Where-Object Kismi).Count
        Atlananlar = $atlananlar.ToArray()
    }
}

function Remove-TemizlikKategorileri {
    param([Parameter(Mandatory)][string[]]$Kodlar)
    $sonuclar = @(foreach ($k in Get-TemizlikKategorileri | Where-Object { $_.Kod -in $Kodlar }) {
        try { Invoke-TemizlikKategorisi $k -Sil }
        catch {
            [pscustomobject]@{
                Kod=$k.Kod; Ad=$k.Ad; Bayt=0; Sayi=0; Atlanan=0; Kismi=$true; Atlananlar=@()
                Durum="İşlem tamamlanamadı: $($_.Exception.Message)"
                YenidenDenenebilir=$true
            }
        }
    })
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($s in $sonuclar) {
        if ($s.Durum) { Add-AtlananKayit $atlananlar $s.Ad $s.Durum }
        foreach ($a in $s.Atlananlar) { Add-AtlananKayit $atlananlar $a.Oge $a.Neden }
    }
    [pscustomobject]@{
        Sonuclar = $sonuclar
        Silinen = [int](($sonuclar | Measure-Object Sayi -Sum).Sum); Atlanan = [int](($sonuclar | Measure-Object Atlanan -Sum).Sum)
        Bayt = [int64](($sonuclar | Measure-Object Bayt -Sum).Sum); Atlananlar = $atlananlar.ToArray()
    }
}

function Invoke-Temizlik {
    param([int]$RaporSaklamaGun = 60, [switch]$GeriDonusumBosalt)
    Yaz 'ADIM' (Get-UptodayText 'Geçici dosya temizliği' 'Temporary file cleanup')
    $surucu = $env:SystemDrive.TrimEnd(':')
    $once = (Get-PSDrive $surucu).Free

    # Kurulum yarıdayken indirilen güncelleme dosyalarına dokunma
    if (Test-YenidenBaslatmaBekliyor) { Bilgi 'Windows güncellemesi yeniden başlatma beklediği için güncelleme indirmeleri temizlenmedi.' }
    else { Bilgi 'Windows Update indirme önbelleği Windows tarafından yönetilir; elle silinmedi.' }
    # Otomatik kategoriler; Geri Dönüşüm Kutusu yalnızca kullanıcı işaretlediyse. Tarayıcı önbelleği ve Windows.old Temizlik > Hızlı temizlik'ten seçilir.
    $kodlar = @(Get-TemizlikKategorileri | Where-Object { $_.Otomatik } | ForEach-Object { $_.Kod })
    if ($GeriDonusumBosalt) { $kodlar += 'GeriDonusum' }
    $r = Remove-TemizlikKategorileri -Kodlar $kodlar
    foreach ($s in $r.Sonuclar) {
        if ($s.Bayt -gt 0) { Bilgi "$($s.Ad): $($s.Sayi) dosya, $($s.Boyut) temizlendi." }
        if ($s.Kismi -or $s.Durum -match 'boşaltılamadı|reddetti|bulunamadı|kod -?\d+ ile bitti|çalıştırılamadı|kaldırılamadı|tamamlanamadı') { Uyari "$($s.Ad): $($s.Durum)" }
        elseif ($s.Durum) { Bilgi "$($s.Ad): $($s.Durum)" }
    }
    $atlanan = $r.Atlanan
    $atlananlar = $r.Atlananlar

    $engel = Get-BakimAdimiEngeli 'BilesenTemizligi' (Get-BakimDurumu)
    if ($engel) { Uyari "Bileşen deposu temizliği ertelendi: $engel" } else {
    Bilgi 'Windows bileşen deposu temizleniyor (eski güncelleme kalıntıları)...'
    Bilgi 'Bileşen deposu temizlik öncesi analiz ediliyor...'
    $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
    if ($analiz -ne 0) { Uyari "Bileşen deposu analizi tamamlanamadı (kod $analiz)." }
    $kod = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/StartComponentCleanup') -Sessiz
    if ($kod -eq 3010) { $script:YenidenBaslatGerekli = $true }
    elseif ($kod -ne 0) { Uyari "Bileşen deposu temizliği tamamlanamadı (kod $kod)." }
    if ($kod -eq 0) {
        Bilgi 'Bileşen deposu temizlik sonrası analiz ediliyor...'
        $analiz = Invoke-Harici "$env:SystemRoot\System32\dism.exe" @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore')
        if ($analiz -ne 0) { Uyari "Temizlik sonrası analiz tamamlanamadı (kod $analiz)." }
    }
    }
    if ($atlanan -gt 0) { Uyari "$atlanan dosya atlandı. Nedenleri bakım raporunda inceleyin." }

    $raporKlasoru = Get-Item -LiteralPath (Get-RaporKlasoru) -Force -ErrorAction SilentlyContinue
    # Rapor klasörü bir bağlantıya (junction) çevrilmişse başka bir yerdeki dosyaları silmeyelim
    if ($RaporSaklamaGun -gt 0 -and $raporKlasoru -and -not ($raporKlasoru.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Initialize-GuvenliSilme
        Get-ChildItem -LiteralPath $raporKlasoru.FullName -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^(Rapor|Pil)_.+[.]html$' -and $_.LastWriteTime -lt (Get-Date).AddDays(-$RaporSaklamaGun) } |
            ForEach-Object {
                if ([Uptoday.SafeTempFile]::Remove($_.FullName, $_.Length, $_.LastWriteTimeUtc.Ticks, $_.CreationTimeUtc.Ticks) -ne 0) {
                    Uyari "Eski rapor silinemedi: $($_.Name)"
                }
            }
    }

    $kazanc = [math]::Max(0, [math]::Round(((Get-PSDrive $surucu).Free - $once) / 1MB))
    $script:BakimAcilanMB = $kazanc
    $script:BakimAtlananlar = $atlananlar
    Tamam (Get-UptodayText "Temizlik tamamlandı, yaklaşık $kazanc MB yer açıldı." "Cleanup freed about $kazanc MB.")
}
