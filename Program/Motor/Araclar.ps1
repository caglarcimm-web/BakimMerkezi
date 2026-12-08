# =====================================================================================
#  Araçlar
# =====================================================================================
# Windows'un ve yaygın programların ortak klasörleri: ad eşleşse bile asla "kalıntı" sayılmaz.
$script:KorunanKlasorler = @('Microsoft*', 'Windows*', 'Packages', 'Programs', 'Common Files', 'Internet Explorer',
    'Reference Assemblies', 'dotnet', 'Package Cache', 'SoftwareDistribution', 'USOShared', 'USOPrivate', 'regid.*',
    'ModifiableWindowsApps', 'Google', 'Mozilla', 'Temp', 'Comms', 'ConnectedDevicesPlatform', 'Intel', 'NVIDIA*', 'AMD',
    'Realtek', 'Package*', 'ssh', 'Ssh', 'chocolatey', 'Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos')
# Adı programa benzemeyen veri klasörleri: klasör -> onu kullanan programın adında geçen metin.
$script:ProgramVeriKlasorleri = @{ 'npm' = 'Node.js'; 'npm-cache' = 'Node.js'; 'pip' = 'Python' }

function Get-KurulumKlasorleri {
    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    # Kurulum klasörleri + program ve yayıncı adları (adı eşleşen veri klasörleri de korunur: AppData\JetBrains gibi).
    # MSI kayıtlarında InstallLocation çoğu zaman boştur; simge ve kaldırıcı yolunun klasörü de alınır.
    @(Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue | ForEach-Object {
        "$($_.InstallLocation)".Trim('"', ' ').TrimEnd('\'); "$($_.DisplayName)".Trim(); "$($_.Publisher)".Trim()
        foreach ($yol in "$($_.DisplayIcon)", "$($_.UninstallString)") {
            if ($yol -match '^\s*"?([A-Za-z]:\\[^"]*?\.exe)') { Split-Path $Matches[1] -Parent }
        }
    } | Where-Object { $_ -and $_ -notmatch '^[A-Za-z]:\\Windows(\\|$)' } | Sort-Object -Unique)
}

function ConvertTo-SadeAd([string]$Metin) { ($Metin -replace '[^\p{L}\p{Nd}]', '') }

# Neden silinemeyeceğini döndürür; silinebilirse $null.
function Get-KlasorKorumaNedeni {
    param([Parameter(Mandatory)][string]$Yol, $KurulumKlasorleri = $null)
    $ad = Split-Path $Yol -Leaf
    foreach ($d in $script:KorunanKlasorler) { if (Test-Desen $ad $d) { return 'Windows veya yaygın programların ortak klasörü' } }
    $oge = Get-Item -LiteralPath $Yol -Force -ErrorAction SilentlyContinue
    if ($oge -and ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return 'Bağlantı (junction) klasörü' }
    if ($null -eq $KurulumKlasorleri) { $KurulumKlasorleri = Get-KurulumKlasorleri }
    $tam = $Yol.TrimEnd('\')
    if ($script:Veri -and $tam -ieq $script:Veri.TrimEnd('\')) { return 'Uptoday''in kendi ayar klasörü' }
    $sade = ConvertTo-SadeAd $ad
    $veriSahibi = $script:ProgramVeriKlasorleri[$ad]
    foreach ($k in $KurulumKlasorleri) {
        if ($k -ieq $tam -or $k.StartsWith("$tam\", [StringComparison]::OrdinalIgnoreCase) -or ($k -match '^[A-Za-z]:\\' -and $tam.StartsWith($k.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))) { return 'Kurulu bir program bu klasörü kullanıyor' }
        if ($k.Contains('\')) { continue }
        if ($veriSahibi -and $k.IndexOf($veriSahibi, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return "Program hâlâ kurulu ($k); önce programı kaldırın" }
        # Klasör adı program adının bir sözcüğüyse veri klasörüdür: "Code" -> "Microsoft Visual Studio Code"
        if ($sade.Length -ge 3 -and ($k -split '[^\p{L}\p{Nd}]+') -contains $sade) { return "Program hâlâ kurulu ($k); önce programı kaldırın" }
        # "nodejs" klasörü ile "Node.js" programı gibi noktalama/boşluk farklarını yok say, iki yönde karşılaştır
        $kSade = ConvertTo-SadeAd $k
        if (($sade.Length -ge 4 -and $kSade.StartsWith($sade, [StringComparison]::OrdinalIgnoreCase)) -or
            ($kSade.Length -ge 4 -and $sade.StartsWith($kSade, [StringComparison]::OrdinalIgnoreCase))) { return "Program hâlâ kurulu ($k); önce programı kaldırın" }
    }
    # Program Files altında çalıştırılabilir dosya varsa büyük olasılıkla kurulu bir programdır
    foreach ($pf in $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs") {
        if ($pf -and $tam.StartsWith("$($pf.TrimEnd('\'))\", [StringComparison]::OrdinalIgnoreCase)) {
            $ozet = Get-KalintiKlasorOzeti -Yol $tam -AzamiOge 200000
            if ($ozet.Eksik) { return 'Program klasörü tam doğrulanamadı' }
            if ($ozet.ExeVar) { return 'Çalışan program dosyaları (.exe) içeriyor; programı Ayarlar > Uygulamalar''dan kaldırın' }
        }
    }
    return $null
}

function Find-ProgramKalinti {
    param([Parameter(Mandatory)][string]$Aranan)
    $aranan = $Aranan.Trim()
    # Joker karakterler (* ? [ ]) -Filter'da her klasörü eşleştirip silinebilir gösterirdi; en az 3 harf/rakam şart
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { return @() }
    $desen = "*$aranan*"
    $sonuc = New-Object System.Collections.Generic.List[object]

    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.DisplayName $aranan } |
        Sort-Object DisplayName -Unique | ForEach-Object {
            $sonuc.Add([pscustomobject]@{ Tur = 'Program'; Ad = $_.DisplayName; Bilgi = "$($_.DisplayVersion) $($_.Publisher)".Trim(); Konum = "$($_.InstallLocation)" })
        }
    Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.Name $aranan } | ForEach-Object {
        $sonuc.Add([pscustomobject]@{ Tur = 'Store'; Ad = $_.Name; Bilgi = "$($_.Version)"; Konum = "$($_.InstallLocation)" })
    }
    $kurulum = Get-KurulumKlasorleri
    $yerler = @($env:APPDATA, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)})
    foreach ($y in $yerler) {
        if (-not $y -or -not (Test-Path $y)) { continue }
        Get-ChildItem $y -Directory -Filter $desen -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $neden = Get-KlasorKorumaNedeni -Yol $_.FullName -KurulumKlasorleri $kurulum
            if ($neden) {
                $sonuc.Add([pscustomobject]@{ Tur = 'Korunuyor'; Ad = $_.Name; Bilgi = $neden; Konum = $_.FullName })
            } else {
                $ozet = Get-KalintiKlasorOzeti -Yol $_.FullName -AzamiOge 200000
                if ($ozet.Eksik) { $sonuc.Add([pscustomobject]@{ Tur = 'Korunuyor'; Ad = $_.Name; Bilgi = 'İçerik tam doğrulanamadı; otomatik silinemez'; Konum = $_.FullName }) }
                else { $sonuc.Add([pscustomobject]@{ Tur = 'Klasör'; Ad = $_.Name; Bilgi = ('{0:N1} MB' -f ($ozet.Bayt / 1MB)); Konum = $_.FullName }) }
            }
        }
    }
    return $sonuc.ToArray()
}

# Sinirli, salt okunur inceleme: alt klasor baglantilarini ve cevrimdisi dosyalari takip etmez.
function Get-KalintiKlasorOzeti {
    param([Parameter(Mandatory)][string]$Yol, [int]$AzamiOge = 5000)
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $kuyruk.Enqueue($Yol)
    $boyut = [int64]0; $adet = 0; $son = [datetime]::MinValue; $eksik = $false; $exeVar = $false
    while ($kuyruk.Count -gt 0) {
        $dizin = $kuyruk.Dequeue()
        try {
            $klasor = Get-Item -LiteralPath $dizin -Force -ErrorAction Stop
            if ($klasor.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { $eksik = $true; continue }
            if ($klasor.LastWriteTime -gt $son) { $son = $klasor.LastWriteTime }
            foreach ($oge in Get-ChildItem -LiteralPath $dizin -Force -ErrorAction Stop) {
                if (++$adet -gt $AzamiOge) { $eksik = $true; $kuyruk.Clear(); break }
                if ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { $eksik = $true; continue }
                if ($oge.LastWriteTime -gt $son) { $son = $oge.LastWriteTime }
                if ($oge.PSIsContainer) { $kuyruk.Enqueue($oge.FullName) }
                else { $boyut += $oge.Length; if ($oge.Extension -ieq '.exe') { $exeVar = $true } }
            }
        } catch { $eksik = $true }
    }
    [pscustomobject]@{ Bayt = $boyut; SonDegisiklik = $son; Eksik = $eksik; Oge = $adet; ExeVar = $exeVar }
}

function Find-GelismisKalinti {
    param([ValidateRange(30,3650)][int]$Gun = 90)
    $esik = (Get-Date).AddDays(-$Gun)
    $kurulum = @(Get-KurulumKlasorleri)
    $baglantilar = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Get-ProgramYolu $_.PathName })
    $baglantilar += @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object ExecutablePath)
    $baglantilar += @(Get-BaslangicProgramlari | ForEach-Object Dosya)
    $baglantilar += @(Get-AppxPackage -ErrorAction Stop | ForEach-Object { $_.InstallLocation; $_.Name; $_.PackageFamilyName })
    $korunacak = @($kurulum + $baglantilar | Where-Object { $_ } | Sort-Object -Unique)
    $kokler = @($env:APPDATA, $env:LOCALAPPDATA, $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs") | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) } | Sort-Object -Unique
    $sonuclar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($kok in $kokler) {
        $ust = Get-Item -LiteralPath $kok -Force -ErrorAction Stop
        if ($ust.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $kok -Directory -Force -ErrorAction Stop) {
            if ($d.LastWriteTime -gt $esik -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
            if (Test-Desenle $d.Name '^(Apple|OneDrive|Dropbox|Google|Mozilla|iCloud|Adobe|Steam|Epic|Riot|NVIDIA|AMD|Intel|Microsoft|Windows|BakimMerkezi|Uptoday|OpenAI|ASUS|ASUSTeK|Armoury|ROG|MSI|Micro-Star|Realtek|Dell|Lenovo|HP|Hewlett)') { continue }
            if (Get-KlasorKorumaNedeni -Yol $d.FullName -KurulumKlasorleri $korunacak) { continue }
            $tam = $d.FullName.TrimEnd('\')
            if ($korunacak | Where-Object { $_ -match '^[A-Za-z]:\\' -and ($tam.StartsWith($_.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) -or $_.StartsWith($tam + '\', [StringComparison]::OrdinalIgnoreCase)) } | Select-Object -First 1) { continue }
            $o = Get-KalintiKlasorOzeti -Yol $tam
            # Eksik taramadan veya son degisikligi okunamayan klasorden sonuc cikarma.
            if ($o.Eksik -or $o.SonDegisiklik -eq [datetime]::MinValue -or $o.SonDegisiklik -gt $esik) { continue }
            $sonuclar.Add([pscustomobject]@{
                Tur = 'İnceleme adayı'; Ad = $d.Name; Konum = $tam; Bayt = $o.Bayt
                Bilgi = ('{0:N1} MB | son değişiklik: {1:dd.MM.yyyy} | bilinen kurulum/çalışan süreç bağlantısı bulunamadı; kesin kalıntı değildir' -f ($o.Bayt / 1MB), $o.SonDegisiklik)
            })
        }
    }
    # Store data: only report folders with no matching installed package; never delete them.
    $paketKoku = Join-Path $env:LOCALAPPDATA 'Packages'
    if (Test-Path -LiteralPath $paketKoku -PathType Container) {
        $paketKlasoru = Get-Item -LiteralPath $paketKoku -Force -ErrorAction Stop
        if (-not ($paketKlasoru.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) {
            $aileler = @(Get-AppxPackage -ErrorAction Stop | ForEach-Object PackageFamilyName)
            if ($aileler.Count) {
                foreach ($d in Get-ChildItem -LiteralPath $paketKoku -Directory -Force -ErrorAction Stop) {
                    if ($d.Name -in $aileler -or $d.LastWriteTime -gt $esik -or (Test-Desenle $d.Name '^(Microsoft|Windows|Apple|ASUS|MSI|Intel|AMD|NVIDIA|Realtek)') -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
                    $o = Get-KalintiKlasorOzeti -Yol $d.FullName
                    if (-not $o.Eksik -and $o.SonDegisiklik -ne [datetime]::MinValue -and $o.SonDegisiklik -le $esik) {
                        $sonuclar.Add([pscustomobject]@{ Tur='İnceleme adayı'; Ad=$d.Name; Konum=$d.FullName; Bayt=$o.Bayt; Bilgi=('Store veri klasörü | {0:N1} MB | eşleşen kullanıcı paketi yok; silinmez' -f ($o.Bayt/1MB)) })
                    }
                }
            }
        }
    }
    return @($sonuclar.ToArray() | Sort-Object Bayt -Descending)
}

# Inspect only explicitly named cache/log roots. Report size and completeness, never infer removability.
function Get-GelismisDiskIncelemesi {
    $yerler = @(
        @{Ad='Kullanıcı geçici dosyaları'; Yol=(Join-Path $env:LOCALAPPDATA 'Temp')},
        @{Ad='Windows geçici dosyaları'; Yol=(Join-Path $env:SystemRoot 'Temp')},
        @{Ad='NVIDIA çıkarılmış kurulum dosyaları'; Yol=(Join-Path "$env:SystemDrive\" 'NVIDIA')},
        @{Ad='NVIDIA indirme önbelleği'; Yol=(Join-Path $env:ProgramData 'NVIDIA Corporation\Downloader')},
        @{Ad='iCloud günlükleri'; Yol=(Join-Path $env:LOCALAPPDATA 'Apple Inc\iCloud\Logs')},
        @{Ad='Apple günlükleri'; Yol=(Join-Path $env:APPDATA 'Apple Computer\Logs')}
    )
    foreach ($yer in $yerler) {
        if (-not (Test-Path -LiteralPath $yer.Yol -PathType Container)) { continue }
        $o = Get-KalintiKlasorOzeti -Yol $yer.Yol -AzamiOge 20000
        [pscustomobject]@{Tur='İnceleme';Ad=$yer.Ad;Konum=$yer.Yol;Bilgi=('{0:N1} MB{1} | otomatik silinmez' -f ($o.Bayt/1MB),$(if ($o.Eksik) {' (kısmi)'} else {''}))}
    }
    $temp = Join-Path $env:LOCALAPPDATA 'Temp'
    $k = Get-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    if ($k -and -not ($k.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) {
        foreach ($d in Get-ChildItem -LiteralPath $temp -Directory -Filter 'RarSFX*' -Force -ErrorAction SilentlyContinue) {
            if ($d.LastWriteTime -gt (Get-Date).AddDays(-7) -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
            $o = Get-KalintiKlasorOzeti -Yol $d.FullName
            [pscustomobject]@{Tur='İnceleme';Ad=$d.Name;Konum=$d.FullName;Bilgi=('Eski RarSFX kurulum klasörü | {0:N1} MB{1}' -f ($o.Bayt/1MB),$(if ($o.Eksik) {' (kısmi)'} else {''}))}
        }
    }
}

# Advanced cleanup: a deliberately narrow, explicit file-only allowlist.
function Get-TemizlikKokleri {
    if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Temp' }
    if ($env:SystemRoot) { Join-Path $env:SystemRoot 'Temp' }
}

function Test-TemizlikYolu([string]$Yol) {
    try {
        $tam = [IO.Path]::GetFullPath($Yol)
        if ($tam -notmatch '^[A-Za-z]:\\' -or $tam.Substring(2).Contains(':')) { return $false }
        $kok = @(Get-TemizlikKokleri | Where-Object { $tam.StartsWith(([IO.Path]::GetFullPath($_).TrimEnd('\') + '\'),[StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
        if (-not $kok) { return $false }
        $dizin = [IO.Path]::GetDirectoryName($tam)
        while ($dizin) {
            $oge = Get-Item -LiteralPath $dizin -Force -ErrorAction Stop
            if (-not $oge.PSIsContainer -or ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { return $false }
            $dizin = [IO.Path]::GetDirectoryName($dizin)
        }
        return $true
    } catch { return $false }
}

function Get-TemizlikDosya([string]$Yol, $Beklenen = $null, [ref]$AtlamaNedeni) {
    if (-not (Test-TemizlikYolu $Yol)) {
        if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Konum güvenli temizlik kapsamına uygun bulunmadı.' }
        return
    }
    try {
        $f = Get-Item -LiteralPath $Yol -Force -ErrorAction Stop
        $yasak = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReadOnly
        if ($f.PSIsContainer -or ($f.Attributes -band $yasak) -or $f.Extension -notin '.tmp','.temp') {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya türü veya öznitelikleri temizliğe uygun değil.' }
            return
        }
        if ($Beklenen -and ($f.Length -ne $Beklenen.Bayt -or $f.LastWriteTimeUtc.Ticks -ne $Beklenen.SonYazma -or $f.CreationTimeUtc.Ticks -ne $Beklenen.Olusturma)) {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya taramadan sonra değişti.' }
            return
        }
        if ($f.LastWriteTimeUtc -gt [datetime]::UtcNow.AddDays(-7)) {
            if ($AtlamaNedeni) { $AtlamaNedeni.Value = 'Dosya yakın zamanda değiştirildi.' }
            return
        }
        [pscustomobject]@{ Konum=$f.FullName; Ad=$f.Name; Bayt=[int64]$f.Length; SonYazma=$f.LastWriteTimeUtc.Ticks; Olusturma=$f.CreationTimeUtc.Ticks; Boyut=('{0:N2} MB' -f ($f.Length/1MB)) }
    } catch {
        if ($AtlamaNedeni) { $AtlamaNedeni.Value = Get-AtlamaNedeni $_ 'Dosya okunamadı.' }
    }
}

function Find-TemizlikDosyalari {
    $liste = New-Object 'System.Collections.Generic.List[object]'
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    $sinir = $false; $sayac = 0
    foreach ($kok in @(Get-TemizlikKokleri)) {
        try {
            $oge = Get-Item -LiteralPath $kok -Force -ErrorAction Stop
            if ($oge.PSIsContainer) { $kuyruk.Enqueue($kok) }
            else { Add-AtlananKayit $atlananlar $kok 'Bu konum klasör değil.' }
        } catch {
            if ($_.CategoryInfo.Category -ne 'ObjectNotFound') { Add-AtlananKayit $atlananlar $kok (Get-AtlamaNedeni $_ 'Klasör okunamadı.') }
        }
    }
    while ($kuyruk.Count -gt 0 -and $liste.Count -lt 1000) {
        $dizin = $kuyruk.Dequeue()
        # Validate all ancestors, including the root, before enumerating.
        if (-not (Test-TemizlikYolu (Join-Path $dizin 'Kontrol.tmp'))) {
            Add-AtlananKayit $atlananlar $dizin 'Konum güvenli tarama kapsamına uygun bulunmadı.'
            continue
        }
        try {
            foreach ($oge in Get-ChildItem -LiteralPath $dizin -Force -ErrorAction Stop) {
                if (++$sayac -gt 20000 -or $liste.Count -ge 1000) { $sinir=$true; $kuyruk.Clear(); break }
                if ($oge.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { continue }
                if ($oge.PSIsContainer) { $kuyruk.Enqueue($oge.FullName); continue }
                if ($oge.Extension -notin '.tmp','.temp' -or $oge.LastWriteTimeUtc -gt [datetime]::UtcNow.AddDays(-7)) { continue }
                $neden = 'Dosyanın temizliğe uygunluğu doğrulanamadı.'
                $aday = Get-TemizlikDosya $oge.FullName -AtlamaNedeni ([ref]$neden)
                if ($aday) { $liste.Add($aday) }
                else { Add-AtlananKayit $atlananlar $oge.FullName $neden }
            }
        } catch { Add-AtlananKayit $atlananlar $dizin (Get-AtlamaNedeni $_ 'Klasör listelenemedi.') }
    }
    if ($sinir -or $kuyruk.Count -gt 0) { Add-AtlananKayit $atlananlar 'Tarama sınırı' 'İncelenecek başka öğeler var. Tarama sınırına ulaşıldı.' }
    [pscustomobject]@{ Dosyalar=$liste.ToArray(); Kismi=($atlananlar.Count -gt 0); Atlananlar=$atlananlar.ToArray() }
}

# Delete by a locked handle, not by a path that can change after validation.
function Initialize-GuvenliSilme {
    if (-not ('Uptoday.SafeTempFile' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.IO;
using System.Text;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace Uptoday {
    public static class SafeTempFile {
        [StructLayout(LayoutKind.Sequential)]
        struct Info {
            public uint Attributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME Creation, Access, Write;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }
        [StructLayout(LayoutKind.Sequential)]
        struct Disposition { public byte DeleteFile; }
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern uint GetFinalPathNameByHandle(SafeFileHandle handle, StringBuilder path, uint length, uint flags);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool GetFileInformationByHandle(SafeFileHandle handle, out Info info);
        [DllImport("kernel32.dll", SetLastError=true)]
        static extern bool SetFileInformationByHandle(SafeFileHandle handle, int infoClass, ref Disposition disposition, uint size);
        static long Ticks(System.Runtime.InteropServices.ComTypes.FILETIME t) {
            return DateTime.FromFileTimeUtc(((long)t.dwHighDateTime << 32) | (uint)t.dwLowDateTime).Ticks;
        }
        public static bool Remove(string path, long bytes, long write, long creation) {
            using (SafeFileHandle h = CreateFile(path, 0x10080, 0, IntPtr.Zero, 3, 0x00200000, IntPtr.Zero)) {
                if (h.IsInvalid) return false;
                StringBuilder resolved = new StringBuilder(32768);
                uint n = GetFinalPathNameByHandle(h, resolved, (uint)resolved.Capacity, 0);
                if (n == 0 || n >= resolved.Capacity) return false;
                string real = resolved.ToString();
                if (!real.StartsWith(@"\\?\", StringComparison.Ordinal)) return false;
                if (!String.Equals(real.Substring(4), Path.GetFullPath(path), StringComparison.OrdinalIgnoreCase)) return false;
                Info i;
                if (!GetFileInformationByHandle(h, out i)) return false;
                const uint forbidden = 0x1 | 0x4 | 0x10 | 0x400 | 0x1000;
                if ((i.Attributes & forbidden) != 0 || i.Links != 1 || (((long)i.SizeHigh << 32) | i.SizeLow) != bytes || Ticks(i.Write) != write || Ticks(i.Creation) != creation) return false;
                Disposition d = new Disposition { DeleteFile=1 };
                return SetFileInformationByHandle(h, 4, ref d, (uint)Marshal.SizeOf(typeof(Disposition)));
            }
        }
    }
}
'@
    }
}

function Remove-TemizlikDosyalari {
    param([Parameter(Mandatory)]$Secilen)
    Initialize-GuvenliSilme
    $silinen=0; $atlanan=0; $bayt=[int64]0
    $atlananlar = New-Object 'System.Collections.Generic.List[object]'
    foreach ($kayit in @($Secilen | Select-Object -First 1000)) {
        $neden = 'Dosyanın uygunluğu doğrulanamadı.'
        $f = Get-TemizlikDosya $kayit.Konum -Beklenen $kayit -AtlamaNedeni ([ref]$neden)
        if (-not $f) { $atlanan++; Add-AtlananKayit $atlananlar $kayit.Konum $neden; continue }
        try {
            if (-not [Uptoday.SafeTempFile]::Remove($f.Konum,$f.Bayt,$f.SonYazma,$f.Olusturma)) {
                $atlanan++; Add-AtlananKayit $atlananlar $f.Konum 'Dosya güvenli biçimde silinemedi.'; continue
            }
            $silinen++; $bayt += $f.Bayt
        } catch { $atlanan++; Add-AtlananKayit $atlananlar $kayit.Konum (Get-AtlamaNedeni $_ 'Dosya silinemedi.') }
    }
    [pscustomobject]@{ Silinen=$silinen; Atlanan=$atlanan; Bayt=$bayt; Atlananlar=$atlananlar.ToArray() }
}

# Kalıntı klasörü Geri Dönüşüm Kutusu'na taşır. Yalnızca izinli kök klasörlerin hemen ALTINDAKİ,
# korunmayan klasörlere izin verilir (arayüzden gelen yol burada yeniden denetlenir).
# Sürücünün geri dönüşüm kutusu kapasitesi (bayt). Ayar yoksa Windows varsayılanı: sürücünün ~%5'i.
function Get-GeriDonusumKapasitesi([string]$Yol) {
    $harf = [System.IO.Path]::GetPathRoot($Yol).TrimEnd('\')
    $hacim = Get-CimInstance Win32_Volume -Filter "DriveLetter='$harf'" -ErrorAction SilentlyContinue
    if (-not $hacim) { return 0 }
    $guid = [regex]::Match("$($hacim.DeviceID)", '\{[0-9A-Fa-f-]+\}').Value
    $ayar = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$guid" -ErrorAction SilentlyContinue
    if ($ayar -and $ayar.NukeOnDelete -eq 1) { return 0 }   # "dosyaları geri dönüşüm kutusuna taşıma" açık
    if ($ayar -and $ayar.MaxCapacity) { return [int64]$ayar.MaxCapacity * 1MB }
    return [int64]($hacim.Capacity * 0.05)
}

function Get-SonSilmeMesaji { $script:SonSilmeMesaji }   # arayüz sonucu kullanıcıya göstersin
# Dönüş: 'Tamam', 'Hata' ya da 'Buyuk' (geri dönüşüm kutusuna sığmaz; -Kalici ile ve kullanıcı onayıyla silinebilir)
function Remove-KalintiKlasoru {
    param([Parameter(Mandatory)][string]$Yol, [switch]$Kalici)
    $script:SonSilmeMesaji = ''
    $izinli = @($env:APPDATA, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
    $tam = [System.IO.Path]::GetFullPath($Yol).TrimEnd('\')
    $ust = [System.IO.Path]::GetDirectoryName($tam)
    if (-not ($izinli | Where-Object { $_.TrimEnd('\') -ieq $ust })) { $script:SonSilmeMesaji = "Bu klasör güvenlik nedeniyle silinemez: $tam"; Hata $script:SonSilmeMesaji; return 'Hata' }
    $neden = Get-KlasorKorumaNedeni -Yol $tam
    if ($neden) { $script:SonSilmeMesaji = "Bu klasör silinemez ($neden): $tam"; Hata $script:SonSilmeMesaji; return 'Hata' }
    try {
        $kok = Get-Item -LiteralPath $ust -Force -ErrorAction Stop
        if ($kok.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Üst klasör bağlantı içeriyor.' }
        $baglantilar = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Get-ProgramYolu $_.PathName })
        $baglantilar += @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object ExecutablePath)
        $baglantilar += @(Get-BaslangicProgramlari | ForEach-Object Dosya)
        $baglantilar += @(Get-AppxPackage -ErrorAction Stop | ForEach-Object InstallLocation)
        if ($baglantilar | Where-Object { $_ -and ($_.StartsWith($tam + '\', [StringComparison]::OrdinalIgnoreCase) -or $_ -ieq $tam) } | Select-Object -First 1) { throw 'Klasör çalışan yazılım, hizmet veya başlangıç kaydı tarafından kullanılıyor.' }
        $ozet = Get-KalintiKlasorOzeti -Yol $tam -AzamiOge 200000
        if ($ozet.Eksik -or $ozet.SonDegisiklik -eq [datetime]::MinValue) { throw 'Klasör içeriği tam doğrulanamadı.' }
    } catch { $script:SonSilmeMesaji = "Silme güvenlik kontrolü başarısız: $($_.Exception.Message)"; Hata $script:SonSilmeMesaji; return 'Hata' }
    # Geri dönüşüm kutusuna sığmayan klasörü Windows sormadan kalıcı siler; bunu önceden yakala
    if (-not $Kalici) {
        $boyut = $ozet.Bayt
        if ($boyut -ge (Get-GeriDonusumKapasitesi $tam) * 0.9) { return 'Buyuk' }
    }
    try {
        Add-Type -AssemblyName Microsoft.VisualBasic
        $nereye = if ($Kalici) { 'DeletePermanently' } else { 'SendToRecycleBin' }
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($tam, 'OnlyErrorDialogs', $nereye)
        $script:SonSilmeMesaji = if ($Kalici) { "Kalıcı olarak silindi: $tam" } else { "Geri Dönüşüm Kutusu'na taşındı: $tam" }; Tamam $script:SonSilmeMesaji
        return 'Tamam'
    } catch { $script:SonSilmeMesaji = "Silinemedi: $tam ($($_.Exception.Message))"; Hata $script:SonSilmeMesaji; return 'Hata' }
}
