#Requires -Version 5.1
[CmdletBinding(DefaultParameterSetName='GitHub')]
param(
    [Parameter(Mandatory,ParameterSetName='Magaza')][switch]$Magaza,
    [Parameter(Mandatory,ParameterSetName='Magaza')][ValidatePattern('\A[0-9a-fA-F]{40}\z')][string]$SertifikaParmakIzi,
    [Parameter(Mandatory,ParameterSetName='Magaza')][uri]$ZamanDamgasiAdresi,
    [Parameter(ParameterSetName='Magaza')][string]$ImzaAraci,
    [Parameter(Mandatory,ParameterSetName='MagazaTest')][switch]$MagazaDogrulama,
    [string]$InnoDerleyici
)

$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$baslatici = Join-Path $kok 'Uptoday.exe'
if (-not (Test-Path -LiteralPath $baslatici -PathType Leaf)) { throw 'Önce Kaynak\Derle.ps1 ile Uptoday.exe derlenmeli.' }

$iscc = if ($InnoDerleyici) { (Get-Item -LiteralPath $InnoDerleyici -ErrorAction Stop).FullName } else {
    @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe") |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $iscc) { throw 'Inno Setup 6 bulunamadı (ISCC.exe).' }

$kaynak = Get-Content -LiteralPath (Join-Path $kok 'Program\Motor\UptodayMotoru.psm1') -Raw -Encoding UTF8
if ($kaynak -notmatch '\$script:Surum\s*=\s*''(\d+\.\d+\.\d+)''') { throw 'Sürüm okunamadı.' }
$surum = $Matches[1]
if ((Get-Item -LiteralPath $baslatici).VersionInfo.FileVersion -ne "$surum.0") { throw 'Önce başlatıcıyı bu sürüm için derleyin.' }

function Set-MagazaImzasi([string]$Dosya) {
    & $signtool sign /sha1 $SertifikaParmakIzi /fd SHA256 /tr $ZamanDamgasiAdresi.AbsoluteUri /td SHA256 $Dosya
    if ($LASTEXITCODE) { throw "İmzalama başarısız: $Dosya" }
    & $signtool verify /pa /v $Dosya
    if ($LASTEXITCODE) { throw "İmza doğrulanamadı: $Dosya" }
    $imza = Get-AuthenticodeSignature -LiteralPath $Dosya
    if ($imza.Status -ne 'Valid' -or $imza.SignerCertificate.Thumbprint -ne $SertifikaParmakIzi -or -not $imza.TimeStamperCertificate) {
        throw "Beklenen yayıncı imzası veya zaman damgası yok: $Dosya"
    }
}

$ad = if ($Magaza) { "Uptoday-Store-$surum" } elseif ($MagazaDogrulama) { "Uptoday-Store-Test-$surum" } else { "Uptoday-Kurulum-$surum" }
$parametreler = @('/Q', "/DSurum=$surum", "/DCiktiAdi=$ad")
if ($Magaza -or $MagazaDogrulama) { $parametreler += '/DMagaza=1' }
$cikti = Join-Path $kok "cikti\$ad.exe"
$gecici = $null
$uretilenKurucu = $cikti
try {
    if ($Magaza) {
        if (-not $ZamanDamgasiAdresi.IsAbsoluteUri -or $ZamanDamgasiAdresi.Scheme -ne 'https') { throw 'Zaman damgası için HTTPS adresi girin.' }
        $signtool = if ($ImzaAraci) { (Get-Item -LiteralPath $ImzaAraci -ErrorAction Stop).FullName } else { (Get-Command signtool.exe -ErrorAction Stop).Source }
        $ekDosyalar = @(Get-ChildItem -LiteralPath (Join-Path $kok 'Program') -Recurse -File |
            Where-Object Extension -in '.exe','.dll','.sys','.ocx','.scr')
        foreach ($dosya in $ekDosyalar) {
            $imza = Get-AuthenticodeSignature -LiteralPath $dosya.FullName
            if ($imza.Status -ne 'Valid' -or -not $imza.TimeStamperCertificate -or $imza.SignerCertificate.Thumbprint -ne $SertifikaParmakIzi) {
                throw "Store paketinde imzası doğrulanamayan dosya var: $($dosya.FullName)"
            }
        }
        $gecici = Join-Path ([IO.Path]::GetTempPath()) ('UptodayStoreImza-' + [guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($gecici)
        $imzaliBaslatici = Join-Path $gecici 'Uptoday.exe'
        Copy-Item -LiteralPath $baslatici -Destination $imzaliBaslatici
        Set-MagazaImzasi $imzaliBaslatici
        $parametreler += "/DBaslatici=$imzaliBaslatici", "/O$gecici"
        $uretilenKurucu = Join-Path $gecici "$ad.exe"
    }

    $parametreler += (Join-Path $PSScriptRoot 'Kurulum\Uptoday.iss')
    & $iscc @parametreler
    if ($LASTEXITCODE -ne 0) { throw "Kurulum derlenemedi (ISCC kodu $LASTEXITCODE)." }
    if (-not (Test-Path -LiteralPath $uretilenKurucu -PathType Leaf)) { throw "Kurulum dosyası oluşmadı: $uretilenKurucu" }
    if ($Magaza) {
        Set-MagazaImzasi $uretilenKurucu
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cikti))
        [IO.File]::Move($uretilenKurucu, $cikti)
    }
} finally {
    if ($gecici) {
        [IO.File]::Delete((Join-Path $gecici 'Uptoday.exe'))
        [IO.File]::Delete((Join-Path $gecici "$ad.exe"))
        [IO.Directory]::Delete($gecici)
    }
}
Write-Host "Kurulum: $cikti"
$cikti
