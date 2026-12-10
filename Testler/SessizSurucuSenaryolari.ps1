#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$gecici = Join-Path ([IO.Path]::GetTempPath()) ('UptodaySurucu-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($gecici)
        $acilis = [datetime]::UtcNow.AddHours(-1)
        $test = @{ Acilis=$acilis; Kurulan=[Collections.Generic.List[string]]::new(); Surumler=@{}; Durum=$null }
        function Get-WindowsAcilisZamani { $test.Acilis }
        function Test-ArkaPlanAgBaglantisi { $true }
        function Test-WindowsYamaYenidenBaslatma { $false }

        function New-SurucuTestPaketi([string]$Id,[string]$Ad,[string]$Yeni = '2.0') {
            [pscustomobject]@{
                Type=2; BrowseOnly=$false; IsHidden=$false; IsInstalled=$false
                Title="$Ad - $Yeni"; DriverHardwareID="PCI\$Id"; DriverClass='Net'; DriverModel=$Ad
                Identity=[pscustomobject]@{ UpdateID=$Id; RevisionNumber=1 }
                InstallationBehavior=[pscustomobject]@{ CanRequestUserInput=$false }
            }
        }
        $firmware = New-SurucuTestPaketi A "Firmware"; $firmware.DriverClass = 'Firmware'
        $istegeBagli = New-SurucuTestPaketi B 'İsteğe bağlı'; $istegeBagli.BrowseOnly = $true
        $yaklasik = New-SurucuTestPaketi C 'Yalnızca uyumlu kimlik'
        $eski = New-SurucuTestPaketi D 'Eski sürücü' '0.9'
        $etkilesim = New-SurucuTestPaketi E 'Etkileşimli sürücü'; $etkilesim.InstallationBehavior.CanRequestUserInput = $true
        $hemen = New-SurucuTestPaketi F 'Hemen etkinleşen'
        $bekleyen = New-SurucuTestPaketi G 'Yeniden başlatma isteyen'
        $sonraki = New-SurucuTestPaketi H 'Ertelenen'
        $etkinlesmeyen = New-SurucuTestPaketi I 'Etkinleşmeyen'
        $test.Onerilen = @($firmware,$istegeBagli,$yaklasik,$eski,$etkilesim,$hemen,$etkinlesmeyen,$bekleyen,$sonraki)
        $test.IstegeBagli = @($istegeBagli)
        foreach ($id in 'A','B','C','D','E','F','G','H','I') { $test.Surumler[$id] = '1.0' }

        function New-WuOturumu {
            $arayici = [pscustomobject]@{ Onerilen=$test.Onerilen; IstegeBagli=$test.IstegeBagli; CanAutomaticallyUpgradeService=$true }
            $arayici | Add-Member ScriptMethod Search {
                param($sorgu)
                if ($this.CanAutomaticallyUpgradeService) { throw 'Arama, WUA yükseltmesine izin verdi.' }
                $paketler = switch ($sorgu) {
                    "IsInstalled=0 and IsHidden=0 and Type='Driver' and IsAssigned=1 and BrowseOnly=0" { $this.Onerilen }
                    "IsInstalled=0 and IsHidden=0 and Type='Driver' and BrowseOnly=1" { $this.IstegeBagli }
                    default { throw "Beklenmeyen sürücü sorgusu: $sorgu" }
                }
                [pscustomobject]@{ ResultCode=2; Updates=@($paketler) }
            }
            $oturum = [pscustomobject]@{ Arayici=$arayici }
            $oturum | Add-Member ScriptMethod CreateUpdateSearcher { $this.Arayici }
            $oturum
        }
        function Get-SurucuEnvanteri {
            [pscustomobject]@{
                Aygitlar = @(foreach ($id in $test.Surumler.Keys) {
                    $tam = if ($id -eq 'C') { 'PCI\BaskaDonanim' } else { "PCI\$id" }
                    [pscustomobject]@{ Name="Test $id"; DeviceID="PCI\AYGIT_$id"; HardwareID=@($tam); CompatibleID=@("PCI\$id"); ConfigManagerErrorCode=0 }
                })
                Suruculer = @(foreach ($id in $test.Surumler.Keys) {
                    [pscustomobject]@{ DeviceID="PCI\AYGIT_$id"; DriverVersion=$test.Surumler[$id] }
                })
            }
        }
        function Invoke-TekWindowsYamasi($Oturum,$Guncelleme,$Kayit) {
            $id = $Guncelleme.Identity.UpdateID
            if ($id -notin 'F','G','I') { throw "Otomatik kurulmaması gereken sürücü: $id" }
            $test.Kurulan.Add($id)
            $Kayit.KurulumKodu = 2
            $Kayit.KurulumHResult = '0x00000000'
            if ($id -eq 'G') { $Kayit.YenidenBaslatGerekli = $true }
            elseif ($id -eq 'F') { $test.Surumler[$id] = '2.0.0.0' }
        }

        $plan = @{ Neden=$null; TekrarUtc=[DateTime]::UtcNow.AddMinutes(15) }
        Invoke-SessizSurucuGuncellemeleri -RaporKlasoru $gecici -Deneme $plan
        $dosya = Get-ChildItem -LiteralPath $gecici -Filter '*.json'
        $rapor = [IO.File]::ReadAllText($dosya.FullName) | ConvertFrom-Json
        if (($test.Kurulan -join ',') -ne 'F,I,G' -or -not $plan.YenidenBaslat -or -not $rapor.SurucuYenidenBaslat -or
            $rapor.Durum -ne 'Yeniden başlatma bekliyor' -or ($rapor.Paketler | Where-Object Id -eq 'F').Durum -ne 'Kuruldu' -or
            ($rapor.Paketler | Where-Object Id -eq 'G').Durum -ne 'Sürüm doğrulaması bekliyor' -or
            ($rapor.Paketler | Where-Object Id -eq 'H').Durum -ne 'Ertelendi' -or
            ($rapor.Paketler | Where-Object Id -eq 'I').Durum -ne 'Doğrulanamadı' -or
            @($rapor.Paketler | Where-Object Durum -eq 'Onay bekliyor').Count -ne 1 -or
            ($rapor.Paketler | Where-Object Id -eq 'C').Neden -notmatch 'tam donanım') {
            throw 'Önerilen, isteğe bağlı ve yeniden başlatma bekleyen sürücü sonuçları yanlış.'
        }
        if (Complete-BekleyenSurucuDogrulamasi $gecici $acilis) { throw 'Yeniden başlatılmadan sürüm doğrulaması kapatıldı.' }

        $test.Acilis = [DateTime]::UtcNow.AddSeconds(1)
        $test.Surumler['G'] = '2.0.0.0'
        if (-not (Complete-BekleyenSurucuDogrulamasi $gecici $test.Acilis)) { throw 'Yeniden başlatma sonrası doğrulama yapılmadı.' }
        $son = [IO.File]::ReadAllText($dosya.FullName) | ConvertFrom-Json
        if (($son.Paketler | Where-Object Id -eq 'G').Durum -ne 'Kuruldu' -or ($son.Paketler | Where-Object Id -eq 'G').SonrakiSurum -ne '2.0.0.0') {
            throw 'Yeniden başlatma sonrası etkin sürüm kaydedilmedi.'
        }

        function Get-ArkaPlanDurumu($Tur) { $test.Durum }
        function Save-ArkaPlanDurumu($Tur,$Durum) { $test.Durum = [pscustomobject]$Durum }
        $simdi = $acilis.AddMinutes(10)
        $test.Acilis = $acilis
        Invoke-ZamanliGuncelleme -Tur Suruculer -Simdi $simdi -Calistir { param($deneme) $deneme.YenidenBaslat = $true }
        Invoke-ZamanliGuncelleme -Tur Suruculer -Simdi $simdi.AddMinutes(15) -Calistir { throw 'Aynı açılışta erken deneme yapıldı.' }
        $test.Acilis = $simdi.AddMinutes(20)
        Invoke-ZamanliGuncelleme -Tur Suruculer -Simdi $simdi.AddMinutes(28) -Calistir { $test.Kurulan.Add('Yeni açılış') }
        if ($test.Kurulan[-1] -ne 'Yeni açılış') { throw 'Yeni açılışta sürüm doğrulaması normal aralığa kadar bekletildi.' }
    } $gecici
} finally {
    $kok = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $yol = [IO.Path]::GetFullPath($gecici)
    if ($yol.StartsWith($kok,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $yol -Leaf) -match '^UptodaySurucu-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $yol)) {
        Remove-Item -LiteralPath $yol -Recurse -Force
    }
}
Write-Host 'Sessiz sürücüler: önerilen ve isteğe bağlı ayrımı, donanım eşleşmesi ve yeniden başlatma sonrası sürüm doğrulandı.'
