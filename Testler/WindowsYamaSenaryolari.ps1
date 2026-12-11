#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$modul = Get-Module UptodayMotoru
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayYama-' + [guid]::NewGuid().ToString('N'))
try {
    & $modul {
        param($klasor)
        function New-TestYama([string]$Ad, [string]$Sinif = '0fa1201d-4330-4fa8-8ae9-b877473b6441') {
            [pscustomobject]@{
                Type = 1
                IsDownloaded = $false
                EulaAccepted = $true
                BrowseOnly = $false
                Identity = [pscustomobject]@{ UpdateID = [guid]::NewGuid(); RevisionNumber = 1 }
                Title = $Ad
                KBArticleIDs = @('12345')
                InstallationBehavior = [pscustomobject]@{ CanRequestUserInput = $false }
                Categories = @(
                    [pscustomobject]@{ Type = 'UpdateClassification'; CategoryID = $Sinif }
                    [pscustomobject]@{
                        Type = 'Product'
                        CategoryID = 'Test-Windows'
                        Parent = [pscustomobject]@{ CategoryID = '6964aab4-c5b5-43bd-a17d-ffb4346a8e1d' }
                    }
                )
            }
        }
        $guvenlik = New-TestYama 'Güvenlik yaması'
        $toplu = New-TestYama 'Toplu güncelleme' '28bc880e-0592-4cbf-8f95-c79b17911d5f'
        if ((Get-WindowsYamaEngeli $guvenlik) -or (Get-WindowsYamaEngeli $toplu)) { throw 'Uygun yama elendi.' }
        $onizleme = New-TestYama 'Toplu Güncelleme Önizleme' '28bc880e-0592-4cbf-8f95-c79b17911d5f'
        $buyukSurum = New-TestYama 'Windows sürüm yükseltmesi' '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'
        $surucu = New-TestYama 'Ekran kartı sürücüsü'; $surucu.Type = 2
        $istegeBagli = New-TestYama 'İsteğe bağlı güncelleme'; $istegeBagli.BrowseOnly = $true
        $ofis = New-TestYama 'Office Security Update'; $ofis.Categories[1].Parent = $null
        $etkilesim = New-TestYama 'Etkileşimli yama'; $etkilesim.InstallationBehavior.CanRequestUserInput = $true
        foreach ($yama in $onizleme, $buyukSurum, $surucu, $istegeBagli, $ofis, $etkilesim) {
            if (-not (Get-WindowsYamaEngeli $yama)) { throw "Kapsam dışı paket kabul edildi: $($yama.Title)" }
        }
        foreach ($baslik in '2026-12 Dinamik Güncelleştirme Kurulumu (KB5143579)', 'Setup Dynamic Update for Windows 11') {
            $dinamik = New-TestYama $baslik
            if ((Get-WindowsYamaEngeli $dinamik) -notlike '*dinamik paket*') { throw 'Setup servicing package accepted' }
        }
        $eksik = New-TestYama 'Security update for Windows'
        $eksik.Categories = @($eksik.Categories[0])
        if ((Get-WindowsYamaEngeli $eksik) -notlike '*ürün ailesi*') { throw 'Title alone cannot verify Windows product' }
        $hataliIndirme = New-TestYama 'İndirme hatası'
        $bekleyen = New-TestYama 'Sonraki yama'
        $yamalar = @($onizleme, $hataliIndirme, $guvenlik, $toplu, $bekleyen)

        function New-Object {
            param([string]$ComObject)
            if ($ComObject -ne 'Microsoft.Update.UpdateColl') { throw "Beklenmeyen COM çağrısı: $ComObject" }
            $liste = [pscustomobject]@{ Paket = $null }
            $liste | Add-Member ScriptMethod Add { param($g) $this.Paket = $g }
            $liste
        }
        function New-WuOturumu {
            $oturum = [pscustomobject]@{}
            $oturum | Add-Member ScriptMethod CreateUpdateDownloader {
                $indirici = [pscustomobject]@{ Updates = $null }
                $indirici | Add-Member ScriptMethod Download {
                    $paket = $this.Updates.Paket
                    $paket.IsDownloaded = $paket.Title -ne 'İndirme hatası'
                    $indirme = [pscustomobject]@{ Tamam = $paket.IsDownloaded }
                    $indirme | Add-Member ScriptMethod GetUpdateResult {
                        param($i)
                        if ($this.Tamam) { [pscustomobject]@{ ResultCode = 2; HResult = 0 } }
                        else { [pscustomobject]@{ ResultCode = 4; HResult = -2145124329 } }
                    }
                    $indirme
                }
                $indirici
            }
            $oturum | Add-Member ScriptMethod CreateUpdateInstaller {
                $kurucu = [pscustomobject]@{
                    Updates = $null
                    AllowSourcePrompts = $true
                    ForceQuiet = $false
                    RebootRequiredBeforeInstallation = $false
                    IsBusy = $false
                }
                $kurucu | Add-Member ScriptMethod Install {
                    $paket = $this.Updates.Paket
                    if ($this.AllowSourcePrompts -or -not $this.ForceQuiet -or -not $paket.IsDownloaded) {
                        throw 'Sessiz kurulum ön koşulları sağlanmadı.'
                    }
                    if ($paket.Title -notin @('Güvenlik yaması','Toplu güncelleme')) { throw 'Yanlış paket kurulmaya çalışıldı.' }
                    $sonuc = [pscustomobject]@{ RebootRequired = $paket.Title -eq 'Toplu güncelleme' }
                    $sonuc | Add-Member ScriptMethod GetUpdateResult {
                        param($i)
                        [pscustomobject]@{ ResultCode = 2; HResult = 0; RebootRequired = $this.RebootRequired }
                    }
                    $sonuc
                }
                $kurucu
            }
            $oturum
        }
        function Find-WindowsYamalari { param($Oturum) $yamalar }
        $oncekiYenidenBaslatma = $false
        function Test-WindowsYamaYenidenBaslatma { $oncekiYenidenBaslatma }
        function Read-SonTestRaporu {
            $son = Get-ChildItem -LiteralPath $klasor -Filter '*.json' | Sort-Object Name -Descending | Select-Object -First 1
            [IO.File]::ReadAllText($son.FullName) | ConvertFrom-Json
        }

        Invoke-SessizWindowsYamalari -RaporKlasoru $klasor
        $rapor = Read-SonTestRaporu
        $durumlar = $rapor.Paketler.Durum -join ','
        if ($durumlar -ne 'Atlandı,İndirilemedi,Kuruldu,Yeniden başlatma bekliyor,Ertelendi' -or
            -not $rapor.YenidenBaslatGerekli -or -not $rapor.BitisUtc -or
            $rapor.Paketler[1].IndirmeKodu -ne 4 -or $rapor.Paketler[1].KurulumKodu -ne $null -or
            $rapor.Paketler[2].KurulumHResult -ne '0x00000000' -or $bekleyen.IsDownloaded) {
            throw "Windows yama raporu beklenmeyen sonuç verdi: $durumlar"
        }
        $oncekiYenidenBaslatma = $true
        Invoke-SessizWindowsYamalari -RaporKlasoru $klasor
        $rapor = Read-SonTestRaporu
        if ($rapor.Durum -ne 'Ertelendi' -or -not $rapor.YenidenBaslatGerekli -or $rapor.Paketler.Count) {
            throw 'Önceki yeniden başlatma beklemesi doğru raporlanmadı.'
        }
        if (@(Get-ChildItem -LiteralPath $klasor -Filter '*.json').Count -ne 2) { throw 'Önceki kurulum raporu silindi.' }
    } $klasor
} finally {
    if ([IO.Directory]::Exists($klasor)) {
        foreach ($dosya in [IO.Directory]::GetFiles($klasor)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($klasor)
    }
}
Write-Host 'Windows yamaları: sınıflandırma, sessiz kurulum, indirme hatası, yeniden başlatma ve rapor geçmişi doğrulandı.'
