#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayArkaPlan-' + [guid]::NewGuid().ToString('N'))
try {
    # Restrict the settings control to the five Uptoday update tasks.
    & (Get-Module UptodayMotoru) {
        $gorevler = [ordered]@{}
        foreach ($ad in $script:ArkaPlanBaslangicGorevleri + @('Uptoday', 'Other app')) { $gorevler.Add($ad, 'Ready') }
        $aksayan = $null
        function Get-ScheduledTask {
            [CmdletBinding()]param($TaskPath)
            if ($TaskPath -cne '\') { throw 'Unexpected task scope.' }
            foreach ($ad in $gorevler.Keys) { [pscustomobject]@{TaskName=$ad; State=$gorevler[$ad]} }
        }
        function Enable-ScheduledTask {
            [CmdletBinding()]param($TaskPath,$TaskName)
            if ($TaskPath -cne '\' -or $TaskName -notin $script:ArkaPlanBaslangicGorevleri) { throw 'Unexpected task was targeted.' }
            $gorevler[$TaskName] = 'Ready'
        }
        function Disable-ScheduledTask {
            [CmdletBinding()]param($TaskPath,$TaskName)
            if ($TaskPath -cne '\' -or $TaskName -notin $script:ArkaPlanBaslangicGorevleri) { throw 'Unexpected task was targeted.' }
            if ($TaskName -eq $aksayan) { throw 'Simulated Task Scheduler failure.' }
            $gorevler[$TaskName] = 'Disabled'
        }
        if ((Get-UptodayBackgroundStartup).Etkin -ne 5) { throw 'Active background updates were not recognized.' }
        Set-UptodayBackgroundStartup -Etkin $false
        if ((Get-UptodayBackgroundStartup).Etkin -ne 0 -or $gorevler['Uptoday'] -ne 'Ready' -or $gorevler['Other app'] -ne 'Ready') {
            throw 'Disabling background updates left tasks running or changed unrelated tasks.'
        }
        Set-UptodayBackgroundStartup -Etkin $true
        $aksayan = 'Uptoday Windows Yamalari'
        $hataAlindi = $false
        try { Set-UptodayBackgroundStartup -Etkin $false } catch { $hataAlindi = $true }
        if (-not $hataAlindi -or (Get-UptodayBackgroundStartup).Etkin -ne 5) { throw 'Partial scheduling failure changed startup settings.' }
        $aksayan = $null
        $gorevler.Remove('Uptoday Microsoft Store')
        $hataAlindi = $false
        try { Set-UptodayBackgroundStartup -Etkin $true } catch { $hataAlindi = $true }
        $sonuc = Get-UptodayBackgroundStartup
        if (-not $hataAlindi -or $sonuc.Gorevler.Count -ne 4 -or $sonuc.Etkin -ne 4) { throw 'Missing task was reported as enabled.' }
    }
    & (Get-Module UptodayMotoru) {
        param($klasor)
        $saat = [datetime]::UtcNow
        $test = @{ Durumlar=@{}; Cagri=0; Baglanti=$false; Kurulum=0 }
        function Get-ArkaPlanDurumu($Tur) {
            if ($test.Durumlar[$Tur]) { ConvertFrom-Json -InputObject $test.Durumlar[$Tur] }
        }
        function Save-ArkaPlanDurumu($Tur, $Durum) { $test.Durumlar[$Tur] = $Durum | ConvertTo-Json -Compress }
        function Test-ArkaPlanAgBaglantisi { $test.Baglanti }
        function Test-WindowsYamaYenidenBaslatma { $false }

        foreach ($bekleme in 15,30,60,120,360) {
            Invoke-ZamanliGuncelleme -Tur Tarama -Simdi $saat -Calistir {
                param($deneme)
                $test.Cagri++
                $deneme.Neden = 'Baglanti'
            }
            $kayit = Get-ArkaPlanDurumu Tarama
            $sonraki = ConvertTo-GuncellemeZamani $kayit.SonrakiUtc
            if ($sonraki -ne $saat.AddMinutes($bekleme)) { throw 'Kademeli bekleme süresi yanlış.' }
            Invoke-ZamanliGuncelleme -Tur Tarama -Simdi $sonraki.AddMinutes(-1) -Calistir { throw 'Zamanı gelmeden yeniden denendi.' }
            $saat = $sonraki
        }
        $kayit = Get-ArkaPlanDurumu Tarama
        if ($test.Cagri -ne 5 -or $kayit.Erteleme -ne 0) { throw 'Hızlı yeniden deneme döngüsü sınırlandırılmadı.' }
        Invoke-ZamanliGuncelleme -Tur Tarama -Simdi $saat -Calistir { $test.Cagri++ }
        $normal = Get-ArkaPlanDurumu Tarama
        if ((ConvertTo-GuncellemeZamani $normal.SonrakiUtc) -ne $saat.AddHours(6) -or $normal.Neden -or $normal.Erteleme) {
            throw 'Başarılı kontrolden sonra normal zamanlamaya dönülmedi.'
        }
        Invoke-ZamanliGuncelleme -Tur Tarama -Simdi $saat.AddHours(6) -Calistir { $test.Cagri++ }
        if ($test.Cagri -ne 7) { throw 'Bilgisayar açık kalınca düzenli kontrol yeniden çalışmadı.' }
        if ((Get-ArkaPlanGeciciNedeni 1618) -ne 'Kurulum' -or (Get-ArkaPlanGeciciNedeni '0x80240016') -ne 'Kurulum' -or
            (Get-ArkaPlanGeciciNedeni 0x80072EE7) -ne 'Baglanti' -or (Get-ArkaPlanGeciciNedeni 0x8A15003A)) {
            throw 'Hata kodları yanlış sınıflandırıldı.'
        }
        if ((Get-ArkaPlanIstisnaNedeni ([Exception]::new('Genel hata', [ComponentModel.Win32Exception]::new(1618)))) -ne 'Kurulum') {
            throw 'İç kurulum hata kodu bulunamadı.'
        }

        $test.Acilis = $saat.AddHours(-1)
        function Get-WindowsAcilisZamani { $test.Acilis }
        foreach ($tur in 'Store','Programlar') {
            Invoke-ZamanliGuncelleme -Tur $tur -Simdi $saat -Calistir { param($deneme) $deneme.YenidenBaslat = $true }
            Invoke-ZamanliGuncelleme -Tur $tur -Simdi $saat.AddMinutes(30) -Calistir { throw 'Aynı oturumda bekleme atlandı.' }
        }
        $test.Acilis = $saat.AddHours(1)
        foreach ($tur in 'Store','Programlar') {
            Invoke-ZamanliGuncelleme -Tur $tur -Simdi $saat.AddHours(2) -Calistir { $test.Cagri++ }
        }
        if ($test.Cagri -ne 9) { throw 'WinGet görevleri yeniden başlatma sonrası normal beklemeyi atlamadı.' }

        $taramaKlasoru = Join-Path $klasor 'Tarama'
        $windowsKlasoru = Join-Path $klasor 'Windows'
        $storeKlasoru = Join-Path $klasor 'Store'
        $programKlasoru = Join-Path $klasor 'Programlar'
        $plan = @{ Neden=$null; TekrarUtc=$saat.AddMinutes(15) }
        Invoke-SessizGuncellemeTaramasi -RaporKlasoru $taramaKlasoru -Deneme $plan
        $rapor = [IO.File]::ReadAllText((Join-Path $taramaKlasoru 'SonTarama.json')) | ConvertFrom-Json
        if ($plan.Neden -ne 'Baglanti' -or @($rapor.Kaynaklar.PSObject.Properties.Value | Where-Object {
            $_.Durum -eq 'Ertelendi' -and $_.SonrakiDenemeUtc
        }).Count -ne 4) { throw 'Çevrimdışı tarama dört kaynağı gerekçesiyle ertelemedi.' }

        function Read-TestSonRapor($Dizin) {
            $dosya = Get-ChildItem -LiteralPath $Dizin -Filter '*.json' | Sort-Object Name -Descending | Select-Object -First 1
            [IO.File]::ReadAllText($dosya.FullName) | ConvertFrom-Json
        }
        function Get-WingetYolu { if (-not $test.Baglanti) { throw 'Çevrimdışı WinGet çalıştırıldı.' }; 'Test-WinGet' }
        function New-WuOturumu { if (-not $test.Baglanti) { throw 'Çevrimdışı Windows Update çalıştırıldı.' }; [pscustomobject]@{} }
        foreach ($tur in 'Store','Programlar','Windows') {
            $plan.Neden = $null
            switch ($tur) {
                'Store' { Invoke-SessizStoreGuncellemeleri -RaporKlasoru $storeKlasoru -Deneme $plan; $dizin = $storeKlasoru }
                'Programlar' { Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $programKlasoru -Deneme $plan; $dizin = $programKlasoru }
                'Windows' { Invoke-SessizWindowsYamalari -RaporKlasoru $windowsKlasoru -Deneme $plan; $dizin = $windowsKlasoru }
            }
            $rapor = Read-TestSonRapor $dizin
            if ($plan.Neden -ne 'Baglanti' -or $rapor.Durum -ne 'Ertelendi' -or -not $rapor.SonrakiDenemeUtc) {
                throw "Çevrimdışı $tur görevi ertelemeyi kaydetmedi."
            }
        }

        $test.Baglanti = $true
        function Assert-ResmiWinGetKaynagi {}
        function Get-WingetTablosu {
            foreach ($id in '9WZDNCRFHVN1','9WZDNCRFHVN2') {
                [pscustomobject]@{ Id=$id; Ad=$id; Kurulu='1.0'; Yeni='2.0' }
            }
        }
        function Get-KuruluPaketSurumu { '1.0' }
        function Get-WinGetSabitlemeNedeni {}
        function Invoke-Harici { $test.Kurulum++; 1618 }
        $plan.Neden = $null
        Invoke-SessizStoreGuncellemeleri -RaporKlasoru $storeKlasoru -Deneme $plan
        $rapor = Read-TestSonRapor $storeKlasoru
        if ($plan.Neden -ne 'Kurulum' -or $test.Kurulum -ne 1 -or $rapor.Paketler.Count -ne 2 -or
            ($rapor.Paketler.Durum -join ',') -ne 'Ertelendi,Ertelendi' -or $rapor.Paketler[0].WinGetKodu -ne '0x00000652') {
            throw 'Meşgul WinGet kurulumu kalan paketleri durdurup yeniden denemeyi planlamadı.'
        }

        function Find-WindowsYamalari {
            foreach ($ad in 'Test Windows A','Test Windows B') {
                [pscustomobject]@{ Title=$ad; Identity=[pscustomobject]@{ UpdateID=$ad; RevisionNumber=1 }; KBArticleIDs=@('12345') }
            }
        }
        function Get-WindowsYamaEngeli {}
        function Invoke-TekWindowsYamasi($Oturum,$Guncelleme,$Kayit) {
            $test.Kurulum++
            $Kayit.Durum = 'Ertelendi'
            $Kayit.GeciciNeden = 'Kurulum'
            $Kayit.Neden = 'Windows Update meşgul.'
        }
        $plan.Neden = $null
        Invoke-SessizWindowsYamalari -RaporKlasoru $windowsKlasoru -Deneme $plan
        $rapor = Read-TestSonRapor $windowsKlasoru
        if ($plan.Neden -ne 'Kurulum' -or $test.Kurulum -ne 2 -or
            ($rapor.Paketler.Durum -join ',') -ne 'Ertelendi,Ertelendi' -or -not $rapor.SonrakiDenemeUtc) {
            throw 'Windows yama görevi meşgul kurucuyu doğru ertelemedi.'
        }
    } $klasor
} finally {
    $kok = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $yol = [IO.Path]::GetFullPath($klasor)
    if ($yol.StartsWith($kok,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $yol -Leaf) -match '^UptodayArkaPlan-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $yol)) {
        Remove-Item -LiteralPath $yol -Recurse -Force
    }
}
Write-Host 'Arka plan görevleri: sürekli zamanlama, kademeli yeniden deneme, çevrimdışı ve meşgul kurulum doğrulandı.'
