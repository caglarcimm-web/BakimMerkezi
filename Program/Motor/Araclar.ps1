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
    param([switch]$Dogrula)
    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    # Kurulum klasörleri + program ve yayıncı adları (adı eşleşen veri klasörleri de korunur: AppData\JetBrains gibi).
    # MSI kayıtlarında InstallLocation çoğu zaman boştur; simge ve kaldırıcı yolunun klasörü de alınır.
    $kayitlar = if ($Dogrula) {
        foreach ($desen in $anahtarlar) {
            $kok = Split-Path $desen -Parent
            if (Test-Path -LiteralPath $kok -ErrorAction Stop) {
                foreach ($anahtar in Get-ChildItem -LiteralPath $kok -ErrorAction Stop) {
                    Get-ItemProperty -LiteralPath $anahtar.PSPath -ErrorAction Stop
                }
            }
        }
    } else { Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue }
    @($kayitlar | ForEach-Object {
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

function Get-KalintiKutuEngeli([string]$Yol, [string]$Program, $Ozet) {
    $ust = [IO.Path]::GetDirectoryName($Yol)
    if (-not ($ust -and $ust -in @($env:APPDATA, $env:LOCALAPPDATA))) { return 'Yalnızca kullanıcı uygulama verisi altındaki adaylar taşınabilir.' }
    if ($Ozet.Eksik -or $Ozet.SonDegisiklik -eq [datetime]::MinValue) { return 'İçerik tam doğrulanamadı.' }
    if ($Ozet.ExeVar -or $Ozet.KorumaliOge) { return 'Çalıştırılabilir dosya veya korumalı öğe içeriyor.' }
    if ($Ozet.SonDegisiklik -gt (Get-Date).AddDays(-90)) { return 'Son 90 gün içinde değişmiş.' }
    $ad = [IO.Path]::GetFileName($Yol)
    $bilinenProgram = $script:ProgramVeriKlasorleri[$ad]
    $sadeAd = ConvertTo-SadeAd $ad
    $sadeProgram = ConvertTo-SadeAd $Program
    if (-not $Program -or ($Program -ne $bilinenProgram -and ($sadeAd.Length -lt 3 -or $sadeAd -ne $sadeProgram))) {
        return 'Program ilişkisi taşıma için yeterince belirgin değil.'
    }
    return $null
}

function Find-ProgramKalinti {
    param([Parameter(Mandatory)][string]$Aranan)
    $aranan = $Aranan.Trim()
    # Joker karakterler (* ? [ ]) -Filter'da her klasörü eşleştirip silinebilir gösterirdi; en az 3 harf/rakam şart
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { return @() }
    $sonuc = New-Object System.Collections.Generic.List[object]

    $anahtarlar = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $anahtarlar -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.DisplayName $aranan } |
        Sort-Object DisplayName -Unique | ForEach-Object {
            $bayt = if ("$($_.EstimatedSize)" -match '^\d{1,12}$' -and [long]$_.EstimatedSize -gt 0) { [long]$_.EstimatedSize * 1KB }
            $sonuc.Add([pscustomobject]@{
                Tur='Program'; Ad=$_.DisplayName; Program=$_.DisplayName; Bayt=$bayt; Konum="$($_.InstallLocation)"
                Bilgi='Kurulu program kaydının adı aramayla eşleşiyor.'
            })
        }
    Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { Test-Icerir $_.Name $aranan } | ForEach-Object {
        $sonuc.Add([pscustomobject]@{ Tur='Store'; Ad=$_.Name; Program=$_.Name; Bilgi='Kurulu Store paketinin adı aramayla eşleşiyor.'; Konum="$($_.InstallLocation)" })
    }
    foreach ($klasor in (Find-ProgramKalintiKlasorleri $aranan).Liste) { $sonuc.Add($klasor) }
    return $sonuc.ToArray()
}

function Find-ProgramKalintiKlasorleri([string]$Aranan) {
    $aranan = $Aranan.Trim()
    $liste = [System.Collections.Generic.List[object]]::new()
    if ($aranan -match '[\*\?\[\]]' -or (ConvertTo-SadeAd $aranan).Length -lt 3) {
        return [pscustomobject]@{ Liste=@(); Kismi=$true }
    }
    $kurulum = Get-KurulumKlasorleri
    $yerler = @($env:APPDATA, $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)})
    $kismi = $false
    foreach ($y in $yerler | Where-Object { $_ -match '^[A-Za-z]:\\' } | Sort-Object -Unique) {
        try {
            if (-not (Test-Path -LiteralPath $y -PathType Container -ErrorAction Stop)) { continue }
            $hatalar = @()
            $klasorler = @(Get-ChildItem -LiteralPath $y -Directory -Filter "*$aranan*" -Force -ErrorAction SilentlyContinue -ErrorVariable hatalar)
            if ($hatalar.Count) { $kismi = $true }
            foreach ($klasor in $klasorler) {
                $koruma = Get-KlasorKorumaNedeni -Yol $klasor.FullName -KurulumKlasorleri $kurulum
                $ozet = if (-not $koruma) { Get-KalintiKlasorOzeti -Yol $klasor.FullName }
                if ($ozet.Eksik) { $kismi = $true }
                $bilinenProgram = $script:ProgramVeriKlasorleri[$klasor.Name]
                $program = if ($bilinenProgram) { $bilinenProgram } else { $aranan }
                $iliski = if ($bilinenProgram) { "$program (bilinen klasör adı)" } else { "$program (ad benzerliği)" }
                $engel = if ($koruma) { $koruma } else { Get-KalintiKutuEngeli $klasor.FullName $program $ozet }
                $liste.Add([pscustomobject]@{
                    Tur=if($koruma){'Korunuyor'}else{'Klasör'}; Ad=$klasor.Name; Program=$iliski; ProgramAdayi=$program
                    Konum=$klasor.FullName; Bayt=$ozet.Bayt; Kismi=[bool]$ozet.Eksik; SonDegisiklik=$ozet.SonDegisiklik; Olusturma=$klasor.CreationTimeUtc
                    Bilgi=if($engel){"Klasör adı aramayla eşleşiyor. $engel"}else{'Klasör adı aramayla eşleşiyor. İçerik en az 90 gündür değişmemiş.'}
                    KutuyaUygun=-not $engel
                })
            }
        } catch { $kismi = $true }
    }
    [pscustomobject]@{ Liste=$liste.ToArray(); Kismi=$kismi }
}

# "Hotspot Shield 12.18.0", ".NET Runtime - 8.0.34 (x64)" gibi adlardan klasör adında geçmeyen ekleri atar
function ConvertTo-AramaAdi([string]$Ad) {
    $ham = ($Ad -replace '[\*\?\[\]]', ' ' -replace '\s+', ' ').Trim()
    $sade = ($ham -replace '\s*\([^)]*\)', '' -replace '\s+-?\s*v?\d+(\.\d+)+.*$', '').Trim()
    if ((ConvertTo-SadeAd $sade).Length -ge 3) { $sade } else { $ham }
}

function Find-KaldirmaKalintilari($Uygulama) {
    $aranan = ConvertTo-AramaAdi "$($Uygulama.Ad)"
    $tarama = Find-ProgramKalintiKlasorleri $aranan
    $liste = [System.Collections.Generic.List[object]]::new()
    $kismi = $tarama.Kismi
    $gorulen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $bilinenYol = if ($Uygulama.Yontem -eq 'Store' -and $Uygulama.Pfn -match '^[\w.\-]+_[A-Za-z0-9]+$') {
        Join-Path $env:LOCALAPPDATA "Packages\$($Uygulama.Pfn)"
    } else { "$($Uygulama.KurulumYolu)".Trim(' ', '"').TrimEnd('\') }
    if ($bilinenYol -match '^[A-Za-z]:\\[^\\]') {
        try {
            $oge = Get-Item -LiteralPath $bilinenYol -Force -ErrorAction Stop
            $neden = if ($Uygulama.Yontem -eq 'Store') { 'Kullanıcı profilindeki Store paket verisi' } else { 'Kaldırma öncesi kayıtlı kurulum yolu' }
            if ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint) { $neden += ' · bağlantı, içerik taranmadı' }
            $liste.Add([pscustomobject]@{ Ad=$oge.Name; Konum=$oge.FullName; Neden=$neden })
            [void]$gorulen.Add($oge.FullName.TrimEnd('\'))
        } catch {
            if ($_.CategoryInfo.Category -ne 'ObjectNotFound') { $kismi = $true }
        }
    }
    foreach ($klasor in $tarama.Liste) {
        if ($gorulen.Add($klasor.Konum.TrimEnd('\'))) {
            $liste.Add([pscustomobject]@{ Ad=$klasor.Ad; Konum=$klasor.Konum; Neden="Uygulama adıyla eşleşen klasör · $($klasor.Bilgi)" })
        }
    }
    [pscustomobject]@{ Liste=$liste.ToArray(); Kismi=$kismi }
}

# Sinirli, salt okunur inceleme: alt klasor baglantilarini ve cevrimdisi dosyalari takip etmez.
function Get-KalintiKlasorOzeti {
    param([Parameter(Mandatory)][string]$Yol, [int]$AzamiOge = 5000)
    $kuyruk = New-Object 'System.Collections.Generic.Queue[string]'
    $kuyruk.Enqueue($Yol)
    $boyut = [int64]0; $adet = 0; $son = [datetime]::MinValue; $eksik = $false; $exeVar = $false; $korumaliOge = $false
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
                if ($oge.Attributes -band ([IO.FileAttributes]::System -bor [IO.FileAttributes]::ReadOnly)) { $korumaliOge = $true }
                if ($oge.PSIsContainer) { $kuyruk.Enqueue($oge.FullName) }
                else { $boyut += $oge.Length; if ($oge.Extension -ieq '.exe') { $exeVar = $true } }
            }
        } catch { $eksik = $true }
    }
    [pscustomobject]@{ Bayt = $boyut; SonDegisiklik = $son; Eksik = $eksik; Oge = $adet; ExeVar = $exeVar; KorumaliOge = $korumaliOge }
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
                Tur='İnceleme adayı'; Ad=$d.Name; Konum=$tam; Bayt=$o.Bayt; SonDegisiklik=$o.SonDegisiklik; Olusturma=$d.CreationTimeUtc
                Program=if($script:ProgramVeriKlasorleri[$d.Name]){"$($script:ProgramVeriKlasorleri[$d.Name]) (bilinen klasör adı)"}else{'İlişki saptanamadı'}
                ProgramAdayi=$script:ProgramVeriKlasorleri[$d.Name]
                KutuyaUygun=-not (Get-KalintiKutuEngeli $tam $script:ProgramVeriKlasorleri[$d.Name] $o)
                Bilgi="En az $Gun gündür değişmemiş. Kurulu program veya çalışan süreç bağlantısı saptanmadı."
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
                        $sonuclar.Add([pscustomobject]@{
                            Tur='İnceleme adayı'; Ad=$d.Name; Konum=$d.FullName; Bayt=$o.Bayt
                            Program="$($d.Name) (Store paket ailesi)"; KutuyaUygun=$false
                            Bilgi="En az $Gun gündür değişmemiş Store veri klasörü. Eşleşen kurulu kullanıcı paketi bulunamadı."
                        })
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
        @{Ad='Kullanıcı geçici dosyaları'; Program='Birden fazla uygulama'; Yol=(Join-Path $env:LOCALAPPDATA 'Temp')},
        @{Ad='Windows geçici dosyaları'; Program='Windows'; Yol=(Join-Path $env:SystemRoot 'Temp')},
        @{Ad='NVIDIA çıkarılmış kurulum dosyaları'; Program='NVIDIA'; Yol=(Join-Path "$env:SystemDrive\" 'NVIDIA')},
        @{Ad='NVIDIA indirme önbelleği'; Program='NVIDIA'; Yol=(Join-Path $env:ProgramData 'NVIDIA Corporation\Downloader')},
        @{Ad='iCloud günlükleri'; Program='iCloud'; Yol=(Join-Path $env:LOCALAPPDATA 'Apple Inc\iCloud\Logs')},
        @{Ad='Apple günlükleri'; Program='Apple yazılımları'; Yol=(Join-Path $env:APPDATA 'Apple Computer\Logs')}
    )
    foreach ($yer in $yerler) {
        if (-not (Test-Path -LiteralPath $yer.Yol -PathType Container)) { continue }
        $o = Get-KalintiKlasorOzeti -Yol $yer.Yol -AzamiOge 20000
        [pscustomobject]@{Tur='İnceleme';Ad=$yer.Ad;Konum=$yer.Yol;Program=$yer.Program;Bayt=$o.Bayt;Kismi=$o.Eksik;Bilgi='Bilinen geçici dosya, önbellek veya günlük konumu.'}
    }
    $temp = Join-Path $env:LOCALAPPDATA 'Temp'
    $k = Get-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    if ($k -and -not ($k.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) {
        foreach ($d in Get-ChildItem -LiteralPath $temp -Directory -Filter 'RarSFX*' -Force -ErrorAction SilentlyContinue) {
            if ($d.LastWriteTime -gt (Get-Date).AddDays(-7) -or ($d.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline))) { continue }
            $o = Get-KalintiKlasorOzeti -Yol $d.FullName
            [pscustomobject]@{Tur='İnceleme';Ad=$d.Name;Konum=$d.FullName;Program='RarSFX kurulum aracı';Bayt=$o.Bayt;Kismi=$o.Eksik;Bilgi='En az 7 günlük geçici kurulum klasörü.'}
        }
    }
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
        public static int Remove(string path, long bytes, long write, long creation) {
            using (SafeFileHandle h = CreateFile(path, 0x10080, 0, IntPtr.Zero, 3, 0x00200000, IntPtr.Zero)) {
                if (h.IsInvalid) return Marshal.GetLastWin32Error();
                StringBuilder resolved = new StringBuilder(32768);
                uint n = GetFinalPathNameByHandle(h, resolved, (uint)resolved.Capacity, 0);
                if (n == 0 || n >= resolved.Capacity) return -1;
                string real = resolved.ToString();
                if (!real.StartsWith(@"\\?\", StringComparison.Ordinal)) return -1;
                if (!String.Equals(real.Substring(4), Path.GetFullPath(path), StringComparison.OrdinalIgnoreCase)) return -1;
                Info i;
                if (!GetFileInformationByHandle(h, out i)) return -1;
                const uint forbidden = 0x1 | 0x4 | 0x10 | 0x400 | 0x1000;
                if ((i.Attributes & forbidden) != 0 || i.Links != 1) return -2;
                if ((((long)i.SizeHigh << 32) | i.SizeLow) != bytes || Ticks(i.Write) != write || Ticks(i.Creation) != creation) return -3;
                Disposition d = new Disposition { DeleteFile=1 };
                if (SetFileInformationByHandle(h, 4, ref d, (uint)Marshal.SizeOf(typeof(Disposition)))) return 0;
                return Marshal.GetLastWin32Error();
            }
        }
    }
}
'@
    }
}

function Get-GeriDonusumKapasitesi([string]$Yol) {
    $harf = [IO.Path]::GetPathRoot($Yol).TrimEnd('\')
    if ([IO.DriveInfo]::new($harf).DriveType -ne [IO.DriveType]::Fixed) { return 0 }
    $hacim = Get-CimInstance Win32_Volume -Filter "DriveLetter='$harf'" -ErrorAction Stop
    if (-not $hacim) { return 0 }
    $guid = [regex]::Match("$($hacim.DeviceID)", '\{[0-9A-Fa-f-]+\}').Value
    if (-not $guid) { return 0 }
    $ayarYolu = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$guid"
    $ayar = if (Test-Path -LiteralPath $ayarYolu -ErrorAction Stop) { Get-ItemProperty -LiteralPath $ayarYolu -ErrorAction Stop }
    if ($ayar.NukeOnDelete -eq 1) { return 0 }
    if ($null -ne $ayar.MaxCapacity) { return [int64]$ayar.MaxCapacity * 1MB }
    return [int64]($hacim.Capacity * 0.05)
}

function Initialize-KalintiGeriDonusumu {
    if ('Uptoday.RecycleFolder' -as [type]) { return }
    Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace Uptoday {
    [ComImport, Guid("947AAB5F-0A5C-4C13-B4D6-4BF7836FC9F8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFileOperation {
        // These declarations preserve the Windows interface's vtable order.
        void Advise(IntPtr sink, out uint cookie);
        void Unadvise(uint cookie);
        void SetOperationFlags(uint flags);
        void SetProgressMessage([MarshalAs(UnmanagedType.LPWStr)] string message);
        void SetProgressDialog(IntPtr dialog);
        void SetProperties(IntPtr properties);
        void SetOwnerWindow(IntPtr hwnd);
        void ApplyPropertiesToItem(IntPtr item);
        void ApplyPropertiesToItems(IntPtr items);
        void RenameItem(IntPtr item, IntPtr name, IntPtr sink);
        void RenameItems(IntPtr items, IntPtr name);
        void MoveItem(IntPtr item, IntPtr destination, IntPtr name, IntPtr sink);
        void MoveItems(IntPtr items, IntPtr destination);
        void CopyItem(IntPtr item, IntPtr destination, IntPtr name, IntPtr sink);
        void CopyItems(IntPtr items, IntPtr destination);
        void DeleteItem(IntPtr shellItem, IntPtr sink);
        void DeleteItems(IntPtr items);
        void NewItem(IntPtr destination, uint attributes, IntPtr name, IntPtr templateName, IntPtr sink);
        void PerformOperations();
        void GetAnyOperationsAborted([MarshalAs(UnmanagedType.Bool)] out bool aborted);
    }

    [ComImport, Guid("3AD05575-8857-4850-9277-11B85BDB8E09")]
    class FileOperation {}

    public static class RecycleFolder {
        [DllImport("shell32.dll", CharSet=CharSet.Unicode, PreserveSig=false)]
        static extern void SHCreateItemFromParsingName(string path, IntPtr context, ref Guid iid,
            out IntPtr item);

        public static bool Move(string path) {
            const uint RecycleOnDelete = 0x00080000;
            const uint AddUndoRecord = 0x20000000;
            const uint NoConfirmation = 0x0010;
            const uint WantNukeWarning = 0x4000;   // kutuya sığmazsa kalıcı silmeden önce kullanıcıya sor
            const uint EarlyFailure = 0x00100000;
            IntPtr item = IntPtr.Zero;
            IFileOperation operation = null;
            try {
                Guid shellItem = new Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE");
                SHCreateItemFromParsingName(path, IntPtr.Zero, ref shellItem, out item);
                operation = (IFileOperation)new FileOperation();
                operation.SetOperationFlags(RecycleOnDelete | AddUndoRecord | NoConfirmation | WantNukeWarning | EarlyFailure);
                operation.DeleteItem(item, IntPtr.Zero);
                operation.PerformOperations();
                bool aborted;
                operation.GetAnyOperationsAborted(out aborted);
                return !aborted;
            } finally {
                if (operation != null) Marshal.ReleaseComObject(operation);
                if (item != IntPtr.Zero) Marshal.Release(item);
            }
        }
    }
}
"@
}

function Move-KalintiGeriDonusume([string]$Yol) {
    Initialize-KalintiGeriDonusumu
    if (-not [Uptoday.RecycleFolder]::Move($Yol)) { throw 'Windows işlemi tamamlamadı.' }
}

function Get-SonSilmeMesaji { $script:SonSilmeMesaji }

function Remove-KalintiKlasoru {
    param([Parameter(Mandatory)]$Aday)
    $script:SonSilmeMesaji = ''
    try {
        $yol = [string]$Aday.Konum
        if ($yol -notmatch '^[A-Za-z]:\\[^\\]' -or $yol.Contains('"')) { throw 'Geçerli bir yerel klasör seçin.' }
        $tam = [IO.Path]::GetFullPath($yol).TrimEnd('\')
        if ($tam -ine $yol.TrimEnd('\') -or [IO.Path]::GetDirectoryName($tam) -notin @($env:APPDATA,$env:LOCALAPPDATA)) {
            throw 'Yalnızca kullanıcı uygulama verisinin doğrudan altındaki klasörler taşınabilir.'
        }
        $klasor = Get-Item -LiteralPath $tam -Force -ErrorAction Stop
        if (-not $klasor.PSIsContainer -or $klasor.CreationTimeUtc -ne $Aday.Olusturma) { throw 'Klasör taramadan sonra değişti. Yeniden tarayın.' }
        for ($ust = $klasor; $null -ne $ust; $ust = $ust.Parent) {
            if ($ust.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) {
                throw 'Klasör yolu bağlantı veya çevrimdışı konum içeriyor.'
            }
        }

        $kurulum = @(Get-KurulumKlasorleri -Dogrula)
        $baglantilar = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { Get-ProgramYolu $_.PathName })
        $baglantilar += @(Get-CimInstance Win32_Process -ErrorAction Stop | ForEach-Object ExecutablePath)
        $baglantilar += @(Get-BaslangicProgramlari | ForEach-Object Dosya)
        $baglantilar += @(Get-AppxPackage -ErrorAction Stop | ForEach-Object { $_.InstallLocation; $_.Name; $_.PackageFamilyName })
        $neden = Get-KlasorKorumaNedeni -Yol $tam -KurulumKlasorleri @($kurulum + ($baglantilar | Where-Object { $_ }))
        if ($neden) { throw $neden }
        $ozet = Get-KalintiKlasorOzeti -Yol $tam
        $engel = Get-KalintiKutuEngeli $tam $Aday.ProgramAdayi $ozet
        if ($engel) { throw $engel }
        if ($ozet.Bayt -ne $Aday.Bayt -or $ozet.SonDegisiklik -ne $Aday.SonDegisiklik) { throw 'Klasör içeriği taramadan sonra değişti. Yeniden tarayın.' }
        $kapasite = Get-GeriDonusumKapasitesi $tam
        if ($kapasite -le 0 -or $ozet.Bayt -ge $kapasite * 0.9) { throw 'Bu sürücüde Geri Dönüşüm Kutusu kullanılamıyor veya aday kapasiteye sığmıyor.' }

        Move-KalintiGeriDonusume $tam
        if (Test-Path -LiteralPath $tam -ErrorAction Stop) { throw 'Klasör kaynak konumda duruyor.' }
        $script:SonSilmeMesaji = "Geri Dönüşüm Kutusu'na taşındı: $tam"
        Tamam $script:SonSilmeMesaji
        return 'Tamam'
    } catch {
        $script:SonSilmeMesaji = "Geri Dönüşüm Kutusu işlemi doğrulanamadı: $($_.Exception.Message)"
        Uyari $script:SonSilmeMesaji
        return 'Hata'
    }
}
