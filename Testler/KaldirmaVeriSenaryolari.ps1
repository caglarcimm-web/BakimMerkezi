#Requires -Version 5.1
$ErrorActionPreference='Stop'
$yol = Join-Path (Split-Path -Parent $PSScriptRoot) 'Program\Kurulum.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($yol,[ref]$null,[ref]$null)
$kaldirma = $ast.Find({
    param($n)
    $n -is [Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '$Kaldir' -and $n.Clauses[0].Item2.Statements.Count -gt 5
}, $true)
if (-not $kaldirma) { throw 'Kaldırma akışı bulunamadı.' }
$parcalar = @($kaldirma.Clauses[0].Item2.Statements)
if ($parcalar[-1].Extent.Text -ne 'exit') { throw 'Kaldırma sınırı bulunamadı.' }
$akisi = [scriptblock]::Create(($parcalar[0..($parcalar.Count-2)].Extent.Text -join [Environment]::NewLine))
foreach ($ad in 'Get-KurulumDili', 'Get-KurulumMetni', 'Remove-UptodayKullaniciKlasoru') {
    $yardimci = $ast.Find({
        param($n)
        $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $ad
    }, $true)
    . ([scriptblock]::Create($yardimci.Extent.Text))
}
$kok = Join-Path ([IO.Path]::GetTempPath()) ('UptodayKaldirma-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($kok)
try {
    $tr = [Globalization.CultureInfo]::GetCultureInfo('tr-TR')
    $de = [Globalization.CultureInfo]::GetCultureInfo('de-DE')
    $ayarDosyasi = Join-Path $kok 'Ayarlar.json'
    [IO.File]::WriteAllText($ayarDosyasi, '{"ArayuzDili":"en"}')
    if ((Get-KurulumDili 'auto' '' $tr) -ne 'tr' -or (Get-KurulumDili 'auto' '' $de) -ne 'en' -or
        (Get-KurulumDili 'auto' $ayarDosyasi $tr) -ne 'en' -or (Get-KurulumDili 'tr' $ayarDosyasi $de) -ne 'tr') {
        throw 'Kurulum dili önceliği veya varsayılanı hatalı.'
    }
    foreach ($senaryo in 'tr-No', 'tr-Yes', 'en-No', 'en-Yes') {
        $script:KurulumDili, $secim = $senaryo -split '-'
        $durum = @{ Anahtar=$true; Donanim=$true; Sorular=0; VeriSil=$secim; Kalanlar=$null }
        $durumKoku = Join-Path $kok $senaryo
        $KullaniciVeriKoku = Join-Path $durumKoku 'Profil'
        $KullaniciVeri = Join-Path $KullaniciVeriKoku 'Uptoday'
        $KullaniciDurumAnahtari = 'HKCU:\Software\Uptoday\ArkaPlanGuncelleme'
        $DonanimBildirimAnahtari = 'HKCU:\Software\Uptoday\DonanimGeriBildirim'
        $Veri = Join-Path $durumKoku 'Makine'
        $EskiVeri = Join-Path $durumKoku 'EskiVeri'
        $Hedef = Join-Path $durumKoku 'Kurulum'
        $EskiHedef = Join-Path $durumKoku 'EskiKurulum'
        $Anahtar = Join-Path $durumKoku 'ProgramlarKaydi'
        $Kisayollar = @(Join-Path $durumKoku 'Uptoday.lnk')
        $EskiKisayollar = @(Join-Path $durumKoku 'Eski.lnk')
        $EskiAnahtar = Join-Path $durumKoku 'EskiProgramlarKaydi'
        $UrunAdi = $KisaAd = 'Uptoday'
        $gecmis = Join-Path $KullaniciVeri 'GuncellemeTaramasi'
        foreach ($dizin in $gecmis,$Veri) { [void][IO.Directory]::CreateDirectory($dizin) }
        [IO.File]::WriteAllText((Join-Path $gecmis 'SonTarama.json'),'test')
        function Show-Mesaj($Metin,$Ikon,$Dugme,$Varsayilan) {
            $durum.Sorular++
            if ($durum.Sorular -eq 1) {
                $beklenen = if ($script:KurulumDili -eq 'tr') { 'Uptoday bu bilgisayardan kaldırılsın mı?' } else { 'Uninstall Uptoday from this computer?' }
                if ($Metin -ne $beklenen) { throw 'Kaldırma onayı etkin dilde gösterilmedi.' }
                return 'Yes'
            }
            $baslangic = if ($script:KurulumDili -eq 'tr') { 'Ayarlar, bakım raporları ve güncelleme geçmişi de silinsin mi?' } else { 'Also remove settings, maintenance reports, and update history?' }
            if (-not $Metin.StartsWith($baslangic)) { throw 'Veri silme onayı etkin dilde gösterilmedi.' }
            if ($Varsayilan -ne 'No') { throw 'Veri silme onayının varsayılanı Hayır olmalı.' }
            return $durum.VeriSil
        }
        function Close-AcikProgram { $true }
        function Get-ScheduledTask {}
        function Set-Location {}
        function Start-Process {
            $durum.Kalanlar = @($kalanlar)
            $beklenen = if ($script:KurulumDili -eq 'tr') { 'Uptoday kaldırıldı.' } else { 'Uptoday was uninstalled.' }
            if (-not $sonBetik.Contains($beklenen)) { throw 'Kaldırma sonucu etkin dilde gösterilmedi.' }
        }
        function Test-Path {
            param($LiteralPath)
            if ($LiteralPath -eq $KullaniciDurumAnahtari) { return $durum.Anahtar }
            if ($LiteralPath -eq $DonanimBildirimAnahtari) { return $durum.Donanim }
            Microsoft.PowerShell.Management\Test-Path -LiteralPath $LiteralPath
        }
        function Remove-Item {
            param($LiteralPath,[switch]$Recurse,[switch]$Force,$ErrorAction)
            if ($LiteralPath -eq $KullaniciDurumAnahtari) { $durum.Anahtar=$false; return }
            if ($LiteralPath -eq $DonanimBildirimAnahtari) { $durum.Donanim=$false; return }
            if ($LiteralPath -ne $Veri) { throw "Beklenmeyen silme hedefi ($LiteralPath)." }
            [IO.Directory]::Delete($Veri,$true)
        }
        $testAkisi = [scriptblock]::Create($akisi.ToString().Replace(
            "[Environment]::GetFolderPath('LocalApplicationData')", '$KullaniciVeriKoku'))
        & $testAkisi
        $kalacak = $secim -eq 'No'
        if ([IO.Directory]::Exists($Veri) -ne $kalacak -or [IO.Directory]::Exists($gecmis) -ne $kalacak -or
            $durum.Anahtar -ne $kalacak -or $durum.Donanim -ne $kalacak -or @($durum.Kalanlar).Count) {
            throw "Makine verisi, yerel geçmiş veya kullanıcı görev durumu seçime uymadı ($senaryo)."
        }
    }

    $profilKoku = Join-Path $kok 'BaglantiliProfil'
    $disarisi = Join-Path $kok 'UptodayDisi'
    foreach ($dizin in $profilKoku,$disarisi) { [void][IO.Directory]::CreateDirectory($dizin) }
    $belge = Join-Path $disarisi 'korunacak.txt'
    [IO.File]::WriteAllText($belge,'koru')
    $baglanti = Join-Path $profilKoku 'Uptoday'
    New-Item -ItemType Junction -Path $baglanti -Target $disarisi | Out-Null
    $reddedildi = $false
    try { Remove-UptodayKullaniciKlasoru $profilKoku } catch { $reddedildi = $true }
    [IO.Directory]::Delete($baglanti,$false)
    if (-not $reddedildi -or -not [IO.File]::Exists($belge)) { throw 'Bağlantılı kullanıcı kökünün hedefi korunmadı.' }
} finally {
    $gecici = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $tam = [IO.Path]::GetFullPath($kok)
    if ($tam.StartsWith($gecici,[StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $tam -Leaf) -match '^UptodayKaldirma-[a-f0-9]{32}$' -and [IO.Directory]::Exists($tam)) {
        [IO.Directory]::Delete($tam,$true)
    }
}
Write-Host 'Kaldırmada makine verisi, kullanıcı güncelleme geçmişi ve görev durumu seçime göre korundu veya silindi.'
