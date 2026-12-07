#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$motor = Join-Path $kok 'Program\Motor\BakimMotoru.psm1'
Import-Module $motor -Force -DisableNameChecking
$surum = Get-BakimSurumu
if ($surum -notmatch '^\d+\.\d+(\.\d+)?$') { throw 'Gecersiz surum.' }
$tamam = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=0;Uyari=0;BekleyenSayisi=0})
if ($tamam -match '\b0\b' -or -not $tamam) { throw 'Sifir bakim sayaci gosteriliyor.' }
$bekleyen = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=0;Uyari=0;BekleyenSayisi=2})
if ($bekleyen -notmatch '\b2\b' -or $bekleyen -match '\b0\b') { throw 'Bekleyen guncelleme ozeti hatali.' }
$uyari = Get-SonBakimOzetMetni ([pscustomobject]@{Hata=1;Uyari=2;BekleyenSayisi=0})
if ($uyari -notmatch '1 hata' -or $uyari -notmatch '\b2\b' -or $uyari -match '\b0\b') { throw 'Bakim hata/uyari ozeti hatali.' }
$ornek = [pscustomobject]@{FizikselDisk=@();Diskler=@();DefenderAcik=$true;DefenderImzaGun=0;YenidenBaslat=$false;AcikGun=10;SonBakim=$null;Puan=0;Oneriler=@()}
Set-SaglikPuani $ornek
if ($ornek.Puan -ne 100 -or $ornek.Oneriler.Count -ne 0) { throw 'Bakim gecmisi veya calisma suresi saglik puanini hatali etkiliyor.' }
Get-ChildItem (Join-Path $kok 'Program') -Recurse -File -Include *.ps1,*.psm1 | ForEach-Object {
    $t = $null; $e = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e)
    if ($e.Count) { throw "Sozdizimi hatasi: $($_.FullName)" }
}
$modul = Get-Module BakimMotoru
& $modul {
    function winget.exe { $global:LASTEXITCODE = 1; 'Unavailable' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Basarisiz winget taramasi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = 0; 'Unexpected output' }
    $hata = $false
    try { Get-WingetTablosu | Out-Null } catch { $hata = $true }
    if (-not $hata) { throw 'Taninmayan winget cikisi reddedilmedi.' }
    function winget.exe { $global:LASTEXITCODE = $script:WingetGuncelYok }
    if (@(Get-WingetTablosu).Count -ne 0) { throw 'Bos guncelleme sonucu hatali.' }
    if ((Get-YolDenetimi 'cmd.exe /c echo test') -ne 'Belirsiz') { throw 'Bagil komut yanlis siniflandirildi.' }
    if ((Get-YolDenetimi '\\server\share\test.exe') -ne 'Belirsiz') { throw 'Ag yolu yanlis siniflandirildi.' }
    function Get-CimInstance { param($ClassName) @([pscustomobject]@{DisplayName='Test';Name='Test';PathName='cmd.exe';StartMode='Auto';State='Stopped'}) }
    $hizmet = @(Get-HizmetDenetimi)
    if ($hizmet.Count -ne 1 -or -not $hizmet[0].Incele) { throw 'Hizmet denetimi hatali.' }
    # Bakim motorunu yalnizca taklit edilen adimlarla calistir; sistem degisikligi yok.
    function Invoke-GeriYuklemeNoktasi { Tamam 'Test adimi' }
    function Invoke-SaglikKontrolu { Uyari 'Test uyarisi' }
    function Write-BakimRaporu { throw 'Test rapor hatasi' }
    function Save-SonBakimDurumu { param($Sonuc) }
    $script:TestMesajlari = New-Object 'System.Collections.Generic.List[object]'
    $oncekiCikis = $script:Cikis
    try {
        $script:Cikis = { param($o) $script:TestMesajlari.Add($o) }
        $sonuc = Invoke-BakimAdimlari -Adimlar @('GeriYukleme','Saglik')
        if ($sonuc.Uyari -ne 2 -or $sonuc.RaporYolu) { throw 'Rapor hatasi sonuc ozetine yansimadi.' }
        if (@($script:TestMesajlari.ToArray() | Where-Object Tur -eq 'ADIMSONUC').Count -ne 2) { throw 'Adim durumlari eksik.' }
        $sonMesaj = $script:TestMesajlari[$script:TestMesajlari.Count-1]
        if ($sonMesaj.Tur -ne 'ILERLEME' -or $sonMesaj.Yuzde -ne 100) { throw 'Bakim ilerlemesi tamamlanmadi.' }
        if (-not ($script:TestMesajlari.ToArray() | Where-Object { $_.Tur -eq 'ILERLEME' -and $_.Yuzde -eq -1 })) { throw 'Rapor hazirligi belirsiz ilerleme ile gosterilmedi.' }
    } finally { $script:Cikis = $oncekiCikis }
    # Use a nonexistent test provider/key and mocks: no real registry operation.
    $gercekKaynaklar = $script:BaslangicKaynaklari
    $script:TestOnay = 'Test:\FakeApproval'
    $script:BaslangicKaynaklari = @(@{Onay=$script:TestOnay})
    $script:TestOrphan=$false; $script:TestBackup=$false; $script:TestDeleted=$false
    function Get-BaslangicKalintilari { if ($script:TestOrphan -and -not $script:TestDeleted) { [pscustomobject]@{Silinebilir=$true;Ad='Test.lnk';Konum=$script:TestOnay} } }
    function Get-VeriKlasoru { Join-Path $env:TEMP ('NeverWrite-' + [guid]::NewGuid().ToString('N')) }
    function New-Item { [CmdletBinding()]param($ItemType,$Path,[switch]$Force) }
    function Get-Item {
        [CmdletBinding()]param($LiteralPath,[switch]$Force)
        if ($LiteralPath -ne $script:TestOnay) { return [pscustomobject]@{Attributes=[IO.FileAttributes]::Directory} }
        $fake=[pscustomobject]@{}
        $fake | Add-Member ScriptMethod GetValueKind { param($n) [Microsoft.Win32.RegistryValueKind]::Binary }
        $fake | Add-Member ScriptMethod GetValue { param($n) ,([byte[]]@(2,0,0,0,0,0,0,0,0,0,0,0)) }
        $fake | Add-Member ScriptMethod GetValueNames { if (-not $script:TestDeleted) { 'Test.lnk' } }
        return $fake
    }
    function Set-Content { [CmdletBinding()]param($LiteralPath,$Encoding,[Parameter(ValueFromPipeline)]$Value) process { $script:TestBackup=$true } }
    function Remove-ItemProperty { [CmdletBinding()]param($LiteralPath,$Name) if (-not $script:TestBackup -or $LiteralPath -ne $script:TestOnay -or $Name -ne 'Test.lnk') { throw 'Unsafe removal attempt.' }; $script:TestDeleted=$true }
    try {
        $reddedildi=$false
        try { Remove-BaslangicOnayKalintisi -Onay $script:TestOnay -Ad 'Test.lnk' | Out-Null } catch { $reddedildi=$true }
        if (-not $reddedildi -or $script:TestDeleted) { throw 'Valid startup record not protected.' }
        $script:TestOrphan=$true
        $backup=Remove-BaslangicOnayKalintisi -Onay $script:TestOnay -Ad 'Test.lnk'
        if (-not $backup -or -not $script:TestBackup -or -not $script:TestDeleted) { throw 'Orphan removal/backup test failed.' }
    } finally { $script:BaslangicKaynaklari = $gercekKaynaklar }
}
[xml]$xaml = Get-Content (Join-Path $kok 'Program\Arayuz\AnaPencere.xaml') -Raw -Encoding UTF8
$adlar = @($xaml.SelectNodes('//*') | ForEach-Object { $_.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml') } | Where-Object { $_ })
if (@($adlar | Group-Object | Where-Object Count -gt 1).Count) { throw 'Tekrarlanan XAML kontrol adi.' }
$arayuz = Get-Content (Join-Path $kok 'Program\Arayuz\Arayuz.ps1') -Raw -Encoding UTF8
foreach ($ref in [regex]::Matches($arayuz,'\$UI\.([A-Za-z0-9_]+)')) {
    if ($ref.Groups[1].Value -notin $adlar) { throw "Baglantisi olmayan arayuz kontrolu: $($ref.Groups[1].Value)" }
}
if ($env:GITHUB_ACTIONS -eq 'true' -and $PSVersionTable.PSEdition -eq 'Desktop') {
    & (Join-Path $PSScriptRoot 'ArayuzSenaryolari.ps1')
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
    $pencere = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    if (-not $pencere.FindName('BtnGelismisKalinti')) { throw 'XAML kontrolu yuklenemedi.' }
    $pencere.Close()
    if ((Test-Yonetici) -and $env:RUNNER_TEMP) {
        $testVeri = Join-Path $env:RUNNER_TEMP ('BakimTest-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $testVeri -ErrorAction Stop | Out-Null
        New-Item -ItemType File -Path (Join-Path $testVeri 'test.txt') -ErrorAction Stop | Out-Null
        & $modul { param($yol) $script:Veri = $yol; Protect-VeriKlasoru } $testVeri
        $izin = Get-Acl -LiteralPath $testVeri
        if (-not $izin.AreAccessRulesProtected) { throw 'Veri klasoru erisim kurallari korunmuyor.' }
    }
}
foreach ($ad in 'BtnSistemDenetimi','HizmetGrid','KalintiBaslangicGrid','SistemDenetimOzet','BtnGelismisKalinti') {
    if (-not ($xaml.SelectNodes('//*') | Where-Object { $_.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml') -eq $ad })) { throw "Arayuz eksik: $ad" }
}
$ozet = Get-KalintiKlasorOzeti -Yol (Join-Path $kok 'Program')
if ($ozet.Eksik -or $ozet.Bayt -le 0) { throw 'Klasor ozeti hatali.' }
$sinirli = Get-KalintiKlasorOzeti -Yol (Join-Path $kok 'Program') -AzamiOge 1
if (-not $sinirli.Eksik) { throw 'Tarama siniri uygulanmadi.' }
Write-Host 'Dogrulamalar basarili. Sistem bakimi veya dosya temizligi yapilmadi.'
$global:LASTEXITCODE = 0
