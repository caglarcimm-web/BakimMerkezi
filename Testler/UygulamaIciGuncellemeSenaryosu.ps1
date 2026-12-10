#Requires -Version 5.1
# İndirme hatası yerelde de denenebilir. Kurulum senaryosu yalnızca yönetici Windows CI ortamında çalışır.
param([switch]$YalnizIndirme)
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$gecici = Join-Path ([IO.Path]::GetTempPath()) ('UptodayGuncellemeTesti-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($gecici)
$tls = [Net.ServicePointManager]::SecurityProtocol
try {
    $script:Veri = Join-Path $gecici 'Indirme'
    [void][IO.Directory]::CreateDirectory($script:Veri)
    . (Join-Path $kok 'Program\Motor\Dil.ps1')
    . (Join-Path $kok 'Program\Motor\ProgramGuncelleme.ps1')
    function Test-UptodayMagazaKurulumu { $false }
    function Bilgi($Metin) {}
    function Invoke-WebRequest {
        param($Uri, $OutFile, $UserAgent, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction)
        [IO.File]::WriteAllText($OutFile, 'test paketi')
        if ($script:IndirmeKesilsin) { throw 'Test indirme hatası' }
    }
    $yeni = @{
        Surum = '5.6.11'
        ZipAdres = 'https://github.com/caglarcimm-web/BakimMerkezi/releases/download/v5.6.11/Uptoday-5.6.11.zip'
        ZipOzet = '0' * 64
    }
    foreach ($script:IndirmeKesilsin in @($true, $false)) {
        $hata = $null
        try { Get-GuncellemePaketi $yeni | Out-Null } catch { $hata = $_.Exception.Message }
        $beklenen = if ($script:IndirmeKesilsin) { 'Test indirme hatası' } else { Get-UptodayText 'SHA-256 eşleşmedi' 'did not match the SHA-256 checksum' }
        if ($hata -notlike "*$beklenen*") { throw "Beklenen indirme/doğrulama hatası alınmadı: $hata" }
        if (Get-ChildItem -LiteralPath $script:Veri -Force) { throw 'Başarısız indirme geçici dosya bıraktı.' }
    }
    Write-Host 'Kesilen indirme ve SHA-256 uyuşmazlığında güncelleme klasörü temizlendi.'
    if ($YalnizIndirme) { return }
    if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Kurulum senaryosu yalnızca Windows CI ortamında çalıştırılır.' }

    # Çocuk işlemin ProgramFiles/ProgramData dizinleri yalnızca bu teste ait geçici klasörlerdir.
    $programFiles = Join-Path $gecici 'ProgramFiles'
    $programData = Join-Path $gecici 'ProgramData'
    $kurulu = Join-Path $programFiles 'Uptoday'
    $veri = Join-Path $programData 'Uptoday'
    $paket = Join-Path $veri ('Guncelleme-' + [guid]::NewGuid().ToString('N'))
    $paketProgram = Join-Path $paket 'dosyalar\Program'
    [void][IO.Directory]::CreateDirectory($paketProgram)
    [void][IO.Directory]::CreateDirectory((Join-Path $kurulu 'Program'))
    Set-Content -LiteralPath (Join-Path $kurulu 'Program\Uptoday.ps1') -Value '# Önceki sürüm'
    Set-Content -LiteralPath (Join-Path $paket 'paket.zip') -Value 'eksik paket'
    $kur = Join-Path $paketProgram 'Kurulum.ps1'
    Copy-Item -LiteralPath (Join-Path $kok 'Program\Kurulum.ps1') -Destination $kur

    # Eski sürümün başlatıldığını gösteren bir işaret bırakır, gerçek bakım veya WPF açmaz.
    $exe = Join-Path $kurulu 'Uptoday.exe'
    Add-Type -OutputAssembly $exe -OutputType WindowsApplication -TypeDefinition @'
public static class UptodayRestartProbe {
    public static void Main() {
        System.IO.File.WriteAllText(
            System.IO.Path.Combine(System.AppDomain.CurrentDomain.BaseDirectory, "yeniden-acildi.txt"), "ok");
    }
}
'@
    $eskiHash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    $hataDosyasi = Join-Path $gecici 'kurulum-hatasi.txt'
    # Windows çocuk işlem açılırken ProgramFiles değişkenini yeniden oluşturabilir.
    # Geçici yolları PowerShell açıldıktan sonra ayarla ve kurulumdan önce doğrula.
    $cagir = Join-Path $gecici 'KurulumuCagir.ps1'
    [IO.File]::WriteAllText($cagir, @'
$ErrorActionPreference = 'Stop'
$testKoku = Split-Path -Parent $PSCommandPath
$env:ProgramFiles = Join-Path $testKoku 'ProgramFiles'
$env:ProgramData = Join-Path $testKoku 'ProgramData'
$kuruluExe = Join-Path $env:ProgramFiles 'Uptoday\Uptoday.exe'
if (-not (Test-Path -LiteralPath $kuruluExe -PathType Leaf)) { throw 'Test executable missing.' }
& $env:UPTODAY_TEST_INSTALLER -Sessiz -Dil en -HataDosyasi (Join-Path $testKoku 'kurulum-hatasi.txt')
exit $LASTEXITCODE
'@)
    $baslangic = New-Object Diagnostics.ProcessStartInfo
    $baslangic.FileName = Join-Path $PSHOME 'powershell.exe'
    $baslangic.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $cagir
    $baslangic.UseShellExecute = $false
    $baslangic.EnvironmentVariables['UPTODAY_TEST_INSTALLER'] = $kur
    $islem = [Diagnostics.Process]::Start($baslangic)
    try {
        if (-not $islem.WaitForExit(30000)) { $islem.Kill(); throw 'Sessiz kurulum zaman aşımına uğradı.' }
        if ($islem.ExitCode -ne 1) { throw "Beklenen kurulum çıkış kodu 1, gelen: $($islem.ExitCode)" }
    } finally { $islem.Dispose() }
    if (Test-Path -LiteralPath $paket) { throw 'Başarısız sessiz kurulum paket klasörünü bırakmış.' }
    $kurulumHatasi = Get-Content -LiteralPath $hataDosyasi -Raw
    if ($kurulumHatasi -notlike '*Setup file is missing*') { throw "Eksik paket hatası İngilizce kaydedilmedi: $kurulumHatasi" }
    if ((Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash -ne $eskiHash) { throw 'Önceki EXE değişti.' }
    $isaret = Join-Path $kurulu 'yeniden-acildi.txt'
    for ($i = 0; $i -lt 40 -and -not (Test-Path -LiteralPath $isaret); $i++) { Start-Sleep -Milliseconds 250 }
    if (-not (Test-Path -LiteralPath $isaret)) { throw "Önceki sürüm başlatılmadı: $kurulumHatasi" }
    Write-Host 'Başarısız uygulama içi kurulumda önceki sürüm açıldı ve paket temizlendi.'
} finally {
    [Net.ServicePointManager]::SecurityProtocol = $tls
    Remove-Item -LiteralPath $gecici -Recurse -Force -ErrorAction SilentlyContinue
}
