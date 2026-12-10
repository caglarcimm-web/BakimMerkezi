# =====================================================================================
#  Temel altyapı
# =====================================================================================
function Initialize-Bakim {
    param(
        [Parameter(Mandatory)] [string]$Kok,
        [scriptblock]$Cikis,
        [ValidateSet('auto','tr','en')] [string]$ArayuzDili,
        [string]$Veri = (Join-Path $env:ProgramData 'Uptoday'),
        [switch]$SaltOkunur,
        [switch]$KorumaAtla   # arayüzün arka plan işleri: izinler ana süreç açılırken zaten kuruldu (~1 sn/iş)
    )
    # 5.4'ten önceki ("Bakım Merkezi") ayar klasörünü bir kez yeni adına taşı; taşınamazsa eskisiyle devam et.
    # Yeni klasör zaten varsa hiçbir şey birleştirilmez.
    $eskiVeri = Join-Path $env:ProgramData 'BakimMerkezi'
    $tasindi = $false
    if (-not $PSBoundParameters.ContainsKey('Veri') -and -not (Test-Path -LiteralPath $Veri) -and (Test-Path -LiteralPath $eskiVeri)) {
        if ($SaltOkunur) { $Veri = $eskiVeri }
        else {
            try {
                Move-Item -LiteralPath $eskiVeri -Destination $Veri -ErrorAction Stop
                $tasindi = $true
            } catch { $Veri = $eskiVeri }
        }
    }
    $script:Kok   = $Kok
    $script:Veri  = $Veri
    $script:Cikis = $Cikis
    $script:SaltOkunur = [bool]$SaltOkunur
    $script:Ozet.Clear()
    $script:BekleyenUygulamalar.Clear()
    $script:BaslangicProgramlari.Clear()
    $script:YenidenBaslatGerekli = $false
    if ($SaltOkunur) {
        $dilTercihi = if ($ArayuzDili) { $ArayuzDili } else { (Get-BakimAyarlari).ArayuzDili }
        $script:UptodayLanguage = Resolve-UptodayLanguage -Preference $dilTercihi
        return
    }
    # Önce koruma: klasör yoksa yönetici izinleriyle oluşturulur (araya kullanıcı dosyası giremesin)
    if (-not $KorumaAtla) { Protect-VeriKlasoru }
    New-Item -ItemType Directory -Path $script:Veri -Force -ErrorAction Stop | Out-Null
    New-Item -ItemType Directory -Path (Get-RaporKlasoru) -Force -ErrorAction Stop | Out-Null
    # Eski durum dosyasını da ancak taşınan veri klasörü güvenlik denetiminden geçtikten sonra güncelle.
    if ($tasindi -and -not $KorumaAtla) {
        try {
            $durum = Join-Path $script:Veri 'Durum.json'
            if (Test-Path -LiteralPath $durum -PathType Leaf) {
                $metin = [IO.File]::ReadAllText($durum)
                [IO.File]::WriteAllText($durum, $metin.Replace('ProgramData\\BakimMerkezi\\', 'ProgramData\\Uptoday\\'), (New-Object Text.UTF8Encoding $true))
            }
        } catch {}
    }
    $dilTercihi = if ($ArayuzDili) { $ArayuzDili } else { (Get-BakimAyarlari).ArayuzDili }
    $script:UptodayLanguage = Resolve-UptodayLanguage -Preference $dilTercihi
    # İlk çalıştırmada varsayılan listeleri veri klasörüne kopyala (kullanıcı orada düzenler)
    foreach ($ad in 'TemelGuncellemeler.txt', 'HaricTutulanlar.txt') {
        $hedef = Join-Path $script:Veri $ad
        $kaynak = Join-Path $script:Kok "Varsayilanlar\$ad"
        if (-not (Test-Path $hedef) -and (Test-Path $kaynak)) { Copy-Item $kaynak $hedef -ErrorAction SilentlyContinue }
    }
}

function Test-Yonetici {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Haftalık bakım ve yönetici işlemleri aynı korumalı kilidi paylaşır. Pencere kendi oturum kilidini kullanır.
function Open-TekKopyaKilidi([string]$Ad, [Security.Principal.SecurityIdentifier]$Kullanici) {
    $izin = New-Object System.Security.AccessControl.MutexSecurity
    foreach ($sid in 'S-1-5-32-544', 'S-1-5-18') {
        $izin.AddAccessRule((New-Object System.Security.AccessControl.MutexAccessRule ([System.Security.Principal.SecurityIdentifier]$sid), 'FullControl', 'Allow'))
    }
    if ($Kullanici) { $izin.AddAccessRule([Security.AccessControl.MutexAccessRule]::new($Kullanici,'FullControl','Allow')) }
    $yeni = $false
    $m = [System.Threading.Mutex]::new($false, $Ad, [ref]$yeni, $izin)
    try {
        $kimin = $m.GetAccessControl().GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        if ($kimin -notin @('S-1-5-32-544', 'S-1-5-18', [Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
            throw 'Kilit başka bir hesaba ait.'
        }
        return $m
    } catch {
        $m.Dispose()
        throw
    }
}

# Veri klasörünü (ayarlar, güncelleme listeleri) yalnızca yöneticiler ve SYSTEM yazabilsin; kullanıcılar okuyabilsin.
# Yoksa standart bir kullanıcı listelere winget Id yazıp yönetici olarak çalışan bakıma istediğini kurdurabilir.
function New-VeriKlasoruAcl {
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner([System.Security.Principal.SecurityIdentifier]'S-1-5-32-544')
    foreach ($sid in 'S-1-5-18','S-1-5-32-544','S-1-5-32-545') {
        $hak = if ($sid -eq 'S-1-5-32-545') { 'ReadAndExecute' } else { 'FullControl' }
        $kural = New-Object System.Security.AccessControl.FileSystemAccessRule ([System.Security.Principal.SecurityIdentifier]$sid),$hak,'ContainerInherit,ObjectInherit','None','Allow'
        $acl.AddAccessRule($kural)
    }
    return $acl
}

# Standart kullanıcının oluşturduğu öğenin sahibi kendisidir ve sahipliği yöneticilere veremez.
# Yükseltilmiş süreçlerin oluşturdukları Yöneticiler, SYSTEM, TrustedInstaller veya (UAC kapalıyken) bu yönetici hesabına aittir.
function Test-GuvenilirSahip([string]$Yol) {
    # Okunamayan (yöneticiye kapalı) öğe de güvenilmez sayılır
    $sahip = try { (Get-Acl -LiteralPath $Yol -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value } catch { return $false }
    return $sahip -in @('S-1-5-32-544', 'S-1-5-18', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464',
                        [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
}

function Protect-VeriKlasoru {
    if (-not (Test-Yonetici)) { return }
    $v = $script:Veri
    $kok = Get-Item -LiteralPath $v -Force -ErrorAction SilentlyContinue
    # Klasör veya içindeki herhangi bir öğe bağlantıysa ya da yönetici dışında birine aitse içeriğine güvenilmez:
    # olduğu gibi kenara alınır (silinmez), yerine boş ve korumalı yeni klasör açılır.
    $ogeler = New-Object 'System.Collections.Generic.List[string]'
    $sorun = $null
    if ($kok) {
        $kuyruk = New-Object 'System.Collections.Generic.Queue[object]'
        $kuyruk.Enqueue($kok)
        while ($kuyruk.Count -gt 0 -and -not $sorun) {
            $oge = $kuyruk.Dequeue()
            if ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint) { $sorun = "bağlantı içeriyor: $($oge.FullName)"; break }
            if (-not (Test-GuvenilirSahip $oge.FullName)) { $sorun = "sahibi yönetici değil veya okunamıyor: $($oge.FullName)"; break }
            if ($oge -ne $kok) { $ogeler.Add($oge.FullName) } elseif (-not $oge.PSIsContainer) { $sorun = 'klasör değil'; break }
            if ($oge.PSIsContainer) { foreach ($alt in Get-ChildItem -LiteralPath $oge.FullName -Force -ErrorAction Stop) { $kuyruk.Enqueue($alt) } }
        }
    }
    if ($sorun) {
        $kenar = "$v.guvenilmez-$([guid]::NewGuid().ToString('N'))"
        try { Move-Item -LiteralPath $v -Destination $kenar -Force -ErrorAction Stop }
        catch { throw "Uptoday veri klasörü güvenilir değil ($sorun) ve kenara alınamadı: $($_.Exception.Message)" }
        Uyari "Uptoday veri klasörü güvenilir değildi ($sorun). Eski içerik $kenar klasörüne taşındı; ayarlar varsayılana döndü."
        $kok = $null
    }
    if (-not $kok) {
        [void][IO.Directory]::CreateDirectory($v, (New-VeriKlasoruAcl))
        $yeni = Get-Item -LiteralPath $v -Force -ErrorAction Stop
        # Taşıma ile oluşturma arasında başkası aynı adla klasör açtıysa CreateDirectory onu sessizce döndürür
        if (($yeni.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not (Test-GuvenilirSahip $v) -or (Get-ChildItem -LiteralPath $v -Force | Select-Object -First 1)) {
            throw 'Uptoday veri klasörü güvenli biçimde oluşturulamadı.'
        }
        return
    }
    # takeown /R ve icacls /T bağlantıların içine girer: yalnızca yukarıda denetlenen öğeler, üstten alta, tek tek işlenir.
    # Sahipliği Yöneticiler'e alınır (başka yerden taşınan öğe yöneticinin izin değiştirmesine kapalı olabilir).
    foreach ($yol in @($v) + $ogeler) {
        if ((Get-Acl -LiteralPath $yol -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value -ne 'S-1-5-32-544') {
            & "$env:SystemRoot\System32\takeown.exe" /F $yol /A 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Veri klasörü sahipliği doğrulanamadı: $yol" }
        }
        # Yalnızca kök klasöre izin ver; içindekiler izinleri buradan devralsın (eski açık izinler sıfırlanır)
        if ($yol -eq $v) { Set-Acl -LiteralPath $v -AclObject (New-VeriKlasoruAcl) -ErrorAction Stop; continue }
        $a = Get-Acl -LiteralPath $yol -ErrorAction Stop
        $acik = @($a.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier]))
        if (-not $a.AreAccessRulesProtected -and -not $acik.Count) { continue }
        $a.SetAccessRuleProtection($false, $false)
        foreach ($k in $acik) { [void]$a.RemoveAccessRuleSpecific($k) }
        Set-Acl -LiteralPath $yol -AclObject $a -ErrorAction Stop
    }
}

function Get-BakimSurumu { $script:Surum }
function Get-VeriKlasoru { $script:Veri }
function Get-RaporKlasoru { Join-Path $script:Veri 'Raporlar' }

function Yaz {
    param([string]$Tur, [string]$Metin, [double]$Yuzde = -1)
    $o = [pscustomobject]@{ Tur = $Tur; Metin = $Metin; Yuzde = $Yuzde; Zaman = Get-Date }
    if ($Tur -in 'OK', 'UYARI', 'HATA', 'NOT') { $script:Ozet.Add($o) }
    if ($script:Cikis) { try { & $script:Cikis $o | Out-Null } catch {} }
}
function Bilgi($m)  { Yaz 'BILGI' $m }
function Tamam($m)  { Yaz 'OK' $m }
function Uyari($m)  { Yaz 'UYARI' $m }
function Hata($m)   { Yaz 'HATA' $m }
function Bildir($m) { Yaz 'NOT' $m }

# winget PATH'ten değil, yalnızca yöneticinin yazabildiği WindowsApps klasöründeki Uygulama Yükleyicisi
# paketinden çağrılır: kullanıcının yazabildiği bir PATH klasörüne konan sahte winget.exe yönetici olarak çalışmasın.
function Get-WingetYolu {
    if ($script:WingetYolu) { return $script:WingetYolu }
    $kok = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsApps') + '\'
    $paketler = @(Get-AppxPackage -Name Microsoft.DesktopAppInstaller -ErrorAction SilentlyContinue)
    if (-not $paketler) { $paketler = @(try { Get-AppxPackage -AllUsers -Name Microsoft.DesktopAppInstaller -ErrorAction Stop } catch { }) }
    foreach ($p in @($paketler | Where-Object { $_.InstallLocation } | Sort-Object { [version]$_.Version } -Descending)) {
        $yol = [IO.Path]::GetFullPath([IO.Path]::Combine($p.InstallLocation, 'winget.exe'))
        if ($yol.StartsWith($kok, [StringComparison]::OrdinalIgnoreCase) -and [IO.File]::Exists($yol)) { return ($script:WingetYolu = $yol) }
    }
    return $null
}
function Test-Winget { [bool](Get-WingetYolu) }

# Harici bir programı çalıştırır, çıktısını satır satır HAM mesaj olarak iletir, çıkış kodunu döndürür.
# İlerleme çubukları, dönen çizgiler ve SFC'nin UTF-16 boşlukları temizlenir.
function Invoke-Harici {
    param([Parameter(Mandatory)][string]$Dosya, [string[]]$Arguman = @(), [switch]$Sessiz, [switch]$Utf16)
    # SFC çıktısı UTF-16 yazar; UTF-8 diye okunursa Türkçe harfler bozulur
    $oncekiKodlama = $null
    if ($Utf16) { try { $oncekiKodlama = [Console]::OutputEncoding; [Console]::OutputEncoding = [Text.Encoding]::Unicode } catch { $oncekiKodlama = $null } }
    $bloklar = '[\u2588\u2589\u258A\u258B\u258C\u258D\u258E\u258F\u2592\u2591\u2593]'
    try {
        & $Dosya @Arguman 2>&1 | ForEach-Object {
            $satir = ("$_" -replace "`0", '' -replace "`r", '').Trim()
            if (-not $satir) { return }
            if ($satir -match '^[\-\\\|/\s]+$') { return }          # winget dönen çizgi
            if ($satir -match $bloklar) { return }                  # winget ilerleme çubuğu
            if ($satir -match '^\[[=\s\d\.%]*\]?$') { return }      # DISM ilerleme çubuğu
            # SFC/DISM ilerleme satırı ("Verification 45% complete", "Doğrulama %45 tamamlandı"; Türkçe karakterler bozuk gelebilir)
            if ($satir.Length -lt 60 -and $satir -match '(%\s?\d{1,3}\b|\b\d{1,3}(\.\d)?\s?%)') { return }
            if (-not $Sessiz) { Yaz 'HAM' $satir }
        }
        return $LASTEXITCODE
    } catch {
        Yaz 'HAM' "Çalıştırılamadı: $Dosya ($($_.Exception.Message))"
        return -1
    } finally {
        if ($oncekiKodlama) { try { [Console]::OutputEncoding = $oncekiKodlama } catch {} }
    }
}

function Read-Liste([string]$DosyaAdi, [string]$Klasor = $script:Veri) {
    $yol = Join-Path $Klasor $DosyaAdi
    if (-not (Test-Path $yol)) { return @() }
    @(Get-Content $yol -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

function Test-Eslesme([string]$Id, $Desenler) {
    foreach ($d in $Desenler) { if (Test-Desen $Id $d) { return $true } }
    return $false
}

# -like tr-TR kültüründe 'I' ile 'i'yi eşleştirmez ('INTEL' -like '*intel*' = False); kültürden bağımsız karşılaştır.
$script:DesenOnbellegi = @{}   # her çağrıda yeni WildcardPattern kurmak uygulama taramalarında saniyeler harcıyordu
function Test-Desen([string]$Metin, [string]$Desen) {
    $d = $script:DesenOnbellegi[$Desen]
    if (-not $d) { $d = [System.Management.Automation.WildcardPattern]::new($Desen, [System.Management.Automation.WildcardOptions]'IgnoreCase,CultureInvariant'); $script:DesenOnbellegi[$Desen] = $d }
    $d.IsMatch($Metin)
}
function Test-Desenle([string]$Metin, [string]$Desen) {   # kültürden bağımsız, büyük/küçük harf duyarsız regex
    [regex]::IsMatch($Metin, $Desen, [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant')
}
function Test-Icerir([string]$Metin, [string]$Aranan) {
    $Metin -and $Metin.IndexOf($Aranan, [StringComparison]::OrdinalIgnoreCase) -ge 0
}
