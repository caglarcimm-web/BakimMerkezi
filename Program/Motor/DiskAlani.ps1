# --- Disk alanı çözümleyici ------------------------------------------------------------
# Tarama yalnızca okur. Dosya taşıma yalnızca kullanıcı profilindeki tek tek dosyalar için,
# yeniden doğrulanarak ve Geri Dönüşüm Kutusu'na yapılır.

function Initialize-DiskTarayici {
    if ('Uptoday.DiskTarayici' -as [type]) { return }
    Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;

namespace Uptoday {
    public class DiskDugumu {
        public string Ad; public string Yol; public DiskDugumu Ust;
        public long Bayt, DosyaSayisi, DogrudanBayt, DogrudanSayi;
        public DateTime SonDegisiklik = DateTime.MinValue;
        public bool Erisilemedi, Baglanti, Kismi;
        public List<DiskDugumu> Altlar = new List<DiskDugumu>();
    }
    public class DiskDosyasi {
        public string Ad, Yol, Klasor; public long Bayt; public DateTime SonDegisiklik;
    }
    public class DiskTaramasi {
        public DiskDugumu Kok; public bool Durduruldu; public int Erisilemeyen, Klasor; public long Dosya;
        public List<DiskDosyasi> Indirmeler = new List<DiskDosyasi>();
        public List<DiskDosyasi> BuyukDosyalar = new List<DiskDosyasi>();
        public List<DiskDosyasi> KopyaAdaylari = new List<DiskDosyasi>();
    }
    public static class DiskTarayici {
        public static volatile bool Iptal;
        // Bulut yer tutucuları (OneDrive) diskte yer kaplamaz; mantıksal boyutları sayılmaz
        const FileAttributes Bulut = FileAttributes.Offline | (FileAttributes)0x40000 | (FileAttributes)0x400000;

        static DiskDosyasi Dosya(FileInfo f) {
            return new DiskDosyasi { Ad = f.Name, Yol = f.FullName, Klasor = f.DirectoryName, Bayt = f.Length, SonDegisiklik = f.LastWriteTime };
        }

        public static DiskTaramasi Tara(string kok, long buyukEsik, int buyukSayi, long kopyaEsik, string indirilen) {
            Iptal = false;
            var t = new DiskTaramasi();
            var kokBilgi = new DirectoryInfo(kok);
            t.Kok = new DiskDugumu { Ad = kokBilgi.FullName, Yol = kokBilgi.FullName };
            for (var parent = kokBilgi; parent != null; parent = parent.Parent) {
                if ((parent.Attributes & (Bulut | FileAttributes.ReparsePoint)) != 0)
                    throw new IOException("Bağlantı veya çevrimdışı konum taranamaz.");
            }
            var eski = DateTime.UtcNow.AddDays(-30);
            var uzantilar = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
                ".exe", ".msi", ".msix", ".msixbundle", ".appx", ".iso", ".zip", ".rar", ".7z", ".crdownload", ".part", ".download"
            };
            var sira = new List<DiskDugumu>();
            var yigin = new Stack<DiskDugumu>();
            yigin.Push(t.Kok);
            var buyuk = new List<DiskDosyasi>();
            while (yigin.Count > 0) {
                if (Iptal) { t.Durduruldu = true; break; }
                var d = yigin.Pop();
                sira.Add(d);
                t.Klasor++;
                bool indirme = !String.IsNullOrEmpty(indirilen) && d.Yol.TrimEnd('\\').StartsWith(indirilen, StringComparison.OrdinalIgnoreCase)
                    && (d.Yol.Length == indirilen.Length || d.Yol[indirilen.Length] == '\\');
                IEnumerable<FileSystemInfo> ogeler;
                try { ogeler = new DirectoryInfo(d.Yol).EnumerateFileSystemInfos(); }
                catch { d.Erisilemedi = true; t.Erisilemeyen++; continue; }
                try {
                    foreach (var o in ogeler) {
                        if (Iptal) { t.Durduruldu = true; break; }
                        var a = o.Attributes;
                        var k = o as DirectoryInfo;
                        if (k != null) {
                            var alt = new DiskDugumu { Ad = k.Name, Yol = k.FullName, Ust = d, SonDegisiklik = k.LastWriteTime };
                            d.Altlar.Add(alt);
                            // Bağlantılar (junction, symlink) izlenmez: aynı veri iki kez sayılmasın
                            if ((a & (FileAttributes.ReparsePoint | Bulut)) != 0) alt.Baglanti = true; else yigin.Push(alt);
                            continue;
                        }
                        var f = (FileInfo)o;
                        if ((a & (Bulut | FileAttributes.ReparsePoint)) != 0) continue;
                        d.DogrudanBayt += f.Length; d.DogrudanSayi++; t.Dosya++;
                        if (f.LastWriteTime > d.SonDegisiklik) d.SonDegisiklik = f.LastWriteTime;
                        bool normal = (a & (FileAttributes.System | FileAttributes.Hidden)) == 0;
                        bool eskiIndirme = indirme && normal && uzantilar.Contains(f.Extension)
                            && f.LastWriteTimeUtc < eski && f.CreationTimeUtc < eski;
                        if (!eskiIndirme && f.Length < buyukEsik && f.Length < kopyaEsik) continue;
                        var dosya = Dosya(f);
                        if (eskiIndirme) t.Indirmeler.Add(dosya);
                        if (f.Length >= buyukEsik) buyuk.Add(dosya);
                        if (normal && f.Length >= kopyaEsik) t.KopyaAdaylari.Add(dosya);
                    }
                } catch { d.Erisilemedi = true; t.Erisilemeyen++; }
            }
            // Alttan üste topla: keşif sırasının tersi, her düğümü üstünden önce işler
            for (int i = sira.Count - 1; i >= 0; i--) {
                var d = sira[i];
                d.Kismi |= d.Erisilemedi || t.Durduruldu;
                d.Bayt += d.DogrudanBayt; d.DosyaSayisi += d.DogrudanSayi;
                d.Altlar.Sort((x, y) => y.Bayt.CompareTo(x.Bayt));
                if (d.Ust != null) {
                    d.Ust.Kismi |= d.Kismi;
                    d.Ust.Bayt += d.Bayt; d.Ust.DosyaSayisi += d.DosyaSayisi;
                    if (d.SonDegisiklik > d.Ust.SonDegisiklik) d.Ust.SonDegisiklik = d.SonDegisiklik;
                }
            }
            buyuk.Sort((x, y) => y.Bayt.CompareTo(x.Bayt));
            t.BuyukDosyalar = buyuk.Count > buyukSayi ? buyuk.GetRange(0, buyukSayi) : buyuk;
            return t;
        }

        public static string TamOzet(string yol, long boy, DateTime tarih) {
            using (var s = new FileStream(yol, FileMode.Open, FileAccess.Read, FileShare.Read, 65536, FileOptions.SequentialScan))
            using (var h = SHA256.Create()) {
                if (s.Length != boy || File.GetLastWriteTime(yol) != tarih) return null;
                var buffer = new byte[65536];
                int n;
                while ((n = s.Read(buffer, 0, buffer.Length)) > 0) {
                    if (Iptal) return null;
                    h.TransformBlock(buffer, 0, n, null, 0);
                }
                h.TransformFinalBlock(new byte[0], 0, 0);
                return BitConverter.ToString(h.Hash);
            }
        }

        // Baş, orta ve sondan 1 MB'lık örneklerin özeti; aynı boyutlu dosyaları hızlıca ayırır
        public static string OrnekOzeti(string yol) {
            using (var s = new FileStream(yol, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete))
            using (var h = SHA256.Create()) {
                var tampon = new byte[1048576];
                long boy = s.Length;
                foreach (long konum in new long[] { 0, Math.Max(0, boy / 2 - tampon.Length / 2), Math.Max(0, boy - tampon.Length) }) {
                    s.Position = konum;
                    int okunan = s.Read(tampon, 0, tampon.Length);
                    h.TransformBlock(tampon, 0, okunan, null, 0);
                }
                h.TransformFinalBlock(new byte[0], 0, 0);
                return BitConverter.ToString(h.Hash);
            }
        }
    }
}
'@
}

function Get-DiskSuruculeri {
    @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object {
        $etiket = if ($_.VolumeLabel) { " ($($_.VolumeLabel))" } else { '' }
        [pscustomobject]@{
            Kok = $_.RootDirectory.FullName; Toplam = $_.TotalSize; Bos = $_.AvailableFreeSpace
            Metin = "$($_.Name.TrimEnd('\'))$etiket · $(Format-Boyut $_.AvailableFreeSpace) boş / $(Format-Boyut $_.TotalSize)"
        }
    })
}

function Get-IndirilenlerKlasoru {
    $yol = try {
        (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction Stop).'{374DE290-123F-4565-9164-39C4925E467B}'
    } catch { $null }
    if ($yol) { $yol = [Environment]::ExpandEnvironmentVariables($yol) } else { $yol = Join-Path $env:USERPROFILE 'Downloads' }
    if (Test-Path -LiteralPath $yol -PathType Container) { $yol }
}

function Get-KisiselKlasorler($Indirilen = (Get-IndirilenlerKlasoru)) {
    @(@('Desktop', 'MyDocuments', 'MyPictures', 'MyVideos', 'MyMusic' | ForEach-Object { [Environment]::GetFolderPath($_) }) + $Indirilen |
      Where-Object { $_ } | ForEach-Object { "$($_.TrimEnd('\'))\" } | Sort-Object -Unique)
}

# Taşıma yalnızca kişisel klasörlerdeki sıradan dosyalar için. Uygulama verisi, yedekler (ör. iPhone yedeği)
# ve programlar dışarıda kalır; içlerindeki tek bir dosyayı taşımak onları bozabilir.
function Get-DiskDosyaEngeli([string]$Yol, [string[]]$Klasorler = (Get-KisiselKlasorler), $Indirilen = (Get-IndirilenlerKlasoru)) {
    if ($Yol -notmatch '^[A-Za-z]:\\[^\\]' -or $Yol.Contains('"')) { return 'Yerel bir dosya değil.' }
    $ust = @($Klasorler | Where-Object { $Yol.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
    if (-not $ust) { return 'Yalnızca Masaüstü, Belgeler, İndirilenler, Resimler, Videolar ve Müzik klasörlerindeki dosyalar taşınabilir.' }
    if ($Yol.Substring($ust.Length) -match '(^|\\)\.') { return 'Gizli klasördeki dosyalar taşınmaz.' }
    $indirmede = $indirilen -and $Yol.StartsWith("$($indirilen.TrimEnd('\'))\", [StringComparison]::OrdinalIgnoreCase)
    if ($Yol -match '\.(exe|dll|sys|lnk|ini)$' -and -not $indirmede) { return 'Program dosyası taşınmaz.' }
    return $null
}

# Aynı boyuttaki büyük dosyaları örnek özetiyle eşleştirir; en çok $EnCokDosya dosya okunur
function Find-MuhtemelKopyalar($Adaylar, [int]$EnCokDosya = 300) {
    $kalanBayt = [long]1GB
    $okunan = 0
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($g in @($Adaylar | Group-Object Bayt | Where-Object Count -gt 1 | Sort-Object { [long]$_.Name } -Descending)) {
        if ([Uptoday.DiskTarayici]::Iptal -or $okunan -ge $EnCokDosya) { break }
        if ($okunan + $g.Count -gt $EnCokDosya) { continue }
        $okunan += $g.Count
        $ozetler = foreach ($d in $g.Group) {
            if ([Uptoday.DiskTarayici]::Iptal) { break }
            try { [pscustomobject]@{ Dosya = $d; Ozet = [Uptoday.DiskTarayici]::OrnekOzeti($d.Yol) } } catch {}
        }
        foreach ($e in @($ozetler | Group-Object Ozet | Where-Object Count -gt 1)) {
            $boy = [long]$e.Group[0].Dosya.Bayt * $e.Count
            $tam = $boy -le $kalanBayt
            if ($tam) {
                $kalanBayt -= $boy
                foreach ($x in $e.Group) {
                    $d = $x.Dosya
                    try { $x.Ozet = [Uptoday.DiskTarayici]::TamOzet($d.Yol, $d.Bayt, $d.SonDegisiklik) }
                    catch { $x.Ozet = $null }
                }
            }
            foreach ($grup in $e.Group | Where-Object Ozet | Group-Object Ozet | Where-Object Count -gt 1) {
                foreach ($x in $grup.Group) {
                    $x.Dosya | Add-Member -NotePropertyMembers @{ Grup=$grup.Count; TamEslesme=$tam } -Force
                    $sonuc.Add($x.Dosya)
                }
            }
        }
    }
    $sonuc.ToArray()
}

function Invoke-DiskCozumlemesi {
    param([Parameter(Mandatory)][string]$Yol, [long]$BuyukEsik = 100MB, [int]$BuyukSayi = 100, [long]$KopyaEsik = 50MB)
    if ($Yol -notmatch '^[A-Za-z]:\\') { throw 'Geçerli bir yerel sürücü veya klasör seçin.' }
    Initialize-DiskTarayici
    $saat = [Diagnostics.Stopwatch]::StartNew()
    $indirilen = "$(Get-IndirilenlerKlasoru)".TrimEnd('\')
    $t = [Uptoday.DiskTarayici]::Tara($Yol, $BuyukEsik, $BuyukSayi, $KopyaEsik, $indirilen)
    $kisisel = Get-KisiselKlasorler $indirilen
    # Kopya yalnızca kişisel klasörlerde aranır; uygulama ve yedek klasörlerindeki aynı içerikli dosyalar bilinçlidir
    $kopyalar = if ($t.Durduruldu) { @() } else { @(Find-MuhtemelKopyalar @($t.KopyaAdaylari | Where-Object { -not (Get-DiskDosyaEngeli $_.Yol $kisisel $indirilen) })) }

    # Aynı dosya birden fazla nedenle listelenebilir; tek satırda birleştir
    $dosyalar = [ordered]@{}
    $ekle = {
        param($d, [string]$Neden, [string]$Not)
        if (-not $dosyalar.Contains($d.Yol)) {
            $engel = Get-DiskDosyaEngeli $d.Yol $kisisel $indirilen
            $dosyalar[$d.Yol] = [pscustomobject]@{
                Tur = $Neden; Ad = $d.Ad; Yol = $d.Yol; Klasor = $d.Klasor; Bayt = [long]$d.Bayt; Boyut = Format-Boyut $d.Bayt
                SonDegisiklik = $d.SonDegisiklik; Tarih = $d.SonDegisiklik.ToString('dd.MM.yyyy'); Not = $Not
                KutuyaUygun = -not $engel; Engel = $engel
            }
        } else {
            $s = $dosyalar[$d.Yol]; $s.Tur = "$($s.Tur) · $Neden"
            if ($Not) { $s.Not = (("$($s.Not) $Not")).Trim() }
        }
    }
    foreach ($d in $kopyalar) {
        if ($d.TamEslesme) { & $ekle $d 'Aynı içerik' "$($d.Grup) dosyanın tam SHA-256 özeti eşleşti. Bir kopyayı saklayın." }
        else { & $ekle $d 'Muhtemel kopya' "$($d.Grup) dosyanın yalnızca boyutu ve içerik örnekleri eşleşti." }
    }
    foreach ($d in $t.Indirmeler) {
        if ($d.Ad -match '\.(crdownload|part|download)$') { & $ekle $d 'Yarım indirme adayı' '30 gündür değişmeyen indirme parçası. Devam eden indirmeleri kontrol edin.' }
        else { & $ekle $d 'Eski indirme' 'İndirilenler klasöründe 30 günden eski kurulum dosyası veya arşiv.' }
    }
    $sistemNotu = @{
        'pagefile.sys' = 'Windows sanal belleği; Windows yönetir, silmeyin.'; 'swapfile.sys' = 'Windows sanal belleği; Windows yönetir, silmeyin.'
        'hiberfil.sys' = 'Hazırda bekletme dosyası; Windows yönetir. Hazırda bekletmeyi kapatmak bu yeri boşaltır.'
    }
    foreach ($d in $t.BuyukDosyalar) { & $ekle $d 'Büyük dosya' $sistemNotu[$d.Ad] }

    [pscustomobject]@{
        Kok = $t.Kok; Durduruldu = $t.Durduruldu -or [Uptoday.DiskTarayici]::Iptal; Erisilemeyen = $t.Erisilemeyen; Klasor = $t.Klasor; Dosya = $t.Dosya
        Dosyalar = @($dosyalar.Values | Sort-Object Bayt -Descending); Sure = $saat.Elapsed
    }
}

function Move-DiskDosyasiGeriDonusume {
    param([Parameter(Mandatory)]$Aday)
    try {
        $yol = [string]$Aday.Yol
        $engel = Get-DiskDosyaEngeli $yol
        if ($engel) { throw $engel }
        $tam = [IO.Path]::GetFullPath($yol)
        if ($tam -ine $yol) { throw 'Dosya yolu doğrulanamadı.' }
        $f = Get-Item -LiteralPath $tam -Force -ErrorAction Stop
        if ($f.PSIsContainer) { throw 'Yalnızca dosyalar taşınabilir.' }
        if ($f.Attributes -band [IO.FileAttributes]::System) { throw 'Sistem dosyası taşınmaz.' }
        if ($f.Length -ne $Aday.Bayt -or $f.LastWriteTime -ne $Aday.SonDegisiklik) { throw 'Dosya taramadan sonra değişti. Yeniden çözümleyin.' }
        for ($ust = $f.Directory; $null -ne $ust; $ust = $ust.Parent) {
            if ($ust.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { throw 'Dosya yolu bağlantı veya çevrimdışı konum içeriyor.' }
        }
        if ($f.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) { throw 'Dosya bağlantı veya bulut yer tutucusu.' }
        $kapasite = Get-GeriDonusumKapasitesi $tam
        if ($kapasite -le 0 -or $f.Length -ge $kapasite * 0.9) { throw 'Bu sürücüde Geri Dönüşüm Kutusu kullanılamıyor veya dosya kapasiteye sığmıyor.' }
        Move-KalintiGeriDonusume $tam
        if (Test-Path -LiteralPath $tam -ErrorAction Stop) { throw 'Dosya kaynak konumda duruyor.' }
        Tamam "Geri Dönüşüm Kutusu'na taşındı: $tam"
        [pscustomobject]@{ Yol = $tam; Tamam = $true; Mesaj = 'Taşındı.' }
    } catch {
        Uyari "Taşınamadı: $($Aday.Yol) — $($_.Exception.Message)"
        [pscustomobject]@{ Yol = $Aday.Yol; Tamam = $false; Mesaj = $_.Exception.Message }
    }
}
