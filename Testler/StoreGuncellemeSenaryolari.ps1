#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayStore-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($klasor)
        $surumler = @{
            '9WZDNCRFHVN1' = '1.0'
            '9WZDNCRFHVN2' = '1.0'
            '9WZDNCRFHVN3' = '1.0'
            '9WZDNCRFHVN4' = '1.0'
            '9WZDNCRFHVN5' = '3.0'
        }
        $durum = @{ Resmi = $true; Uygulanan = [Collections.Generic.List[string]]::new() }
        function Get-WingetYolu { 'Invoke-TestStoreWinGet' }
        function Invoke-TestStoreWinGet {
            $global:LASTEXITCODE = 0
            switch ($args[0]) {
                'source' {
                    $hostAdi = if ($durum.Resmi) { 'storeedgefd.dsx.mp.microsoft.com' } else { 'example.invalid' }
                    @{ Arg = "https://$hostAdi/v9.0"; Type = 'Microsoft.Rest'; Name = 'msstore'
                        Identifier = 'StoreEdgeFD'; TrustLevel = @('Trusted') } | ConvertTo-Json -Compress
                }
                'upgrade' {
                    if (($args -join ' ') -ne 'upgrade --disable-interactivity --source msstore --include-unknown --authentication-mode silent --output-locale en-US') {
                        throw 'Store taraması beklenmeyen seçenek kullandı.'
                    }
                    '{0,-20}{1,-16}{2,-12}{3}' -f 'Name','Id','Version','Available'
                    '-' * 57
                    foreach ($i in 1..6) {
                        $kurulu = if ($i -eq 6) { 'Unknown' } else { '1.0' }
                        '{0,-20}{1,-16}{2,-12}{3}' -f "Store $i","9WZDNCRFHVN$i",$kurulu,'2.0'
                    }
                }
                'list' {
                    if ($args -contains '--accept-source-agreements') { throw 'Sessiz doğrulama sözleşme onayladı.' }
                    "Store paket $($args[2]) $($surumler[$args[2]])"
                }
                'pin' {
                    '{0,-20}{1,-16}{2,-12}{3,-12}{4}' -f 'Name','Id','Version','Source','Pin Type'
                    '-' * 70
                    '{0,-20}{1,-16}{2,-12}{3,-12}{4}' -f 'Store 2','9WZDNCRFHVN2','1.0','msstore','Pinning'
                }
                default { throw 'Beklenmeyen WinGet çağrısı.' }
            }
        }
        function Invoke-Harici($Dosya, $Arguman, [switch]$Sessiz) {
            $id = $Arguman[2]
            $beklenen = "upgrade --id $id --exact --source msstore --installer-type msstore --scope user --version 2.0 --silent --disable-interactivity --authentication-mode silent --skip-dependencies"
            if (-not $Sessiz -or ($Arguman -join ' ') -ne $beklenen) { throw 'Kurulum Store sınırlarını aştı.' }
            $durum.Uygulanan.Add($id)
            switch ($id) {
                '9WZDNCRFHVN1' { $surumler[$id] = '2.0.0.0'; 0 }
                '9WZDNCRFHVN3' { 0 }
                '9WZDNCRFHVN4' { 0x8A150076 }
                default { throw "Atlanması gereken paket çağrıldı: $id" }
            }
        }
        function Read-TestStoreRaporu {
            $son = Get-ChildItem -LiteralPath $klasor -Filter 'Store-*.json' | Sort-Object Name -Descending | Select-Object -First 1
            [IO.File]::ReadAllText($son.FullName) | ConvertFrom-Json
        }

        Invoke-SessizStoreGuncellemeleri -RaporKlasoru $klasor
        $rapor = Read-TestStoreRaporu
        $durumlar = $rapor.Paketler.Durum -join ','
        if ($durumlar -ne 'Güncellendi,Atlandı,Doğrulanamadı,Atlandı,Atlandı,Atlandı' -or
            $rapor.Paketler[0].SonrakiSurum -ne '2.0.0.0' -or $rapor.Paketler[1].Neden -notmatch 'sabitlendi' -or
            $rapor.Paketler[3].WinGetKodu -ne '0x8A150076' -or $rapor.Paketler[3].Neden -notmatch 'etkileşim' -or
            $rapor.Paketler[4].Neden -notmatch 'değişti' -or -not $rapor.BitisUtc -or $durum.Uygulanan.Count -ne 3) {
            throw "Store sonuçları beklenen gibi değil: $durumlar"
        }

        $durum.Resmi = $false
        $hata = $false
        try { Invoke-SessizStoreGuncellemeleri -RaporKlasoru $klasor } catch { $hata = $true }
        $rapor = Read-TestStoreRaporu
        if (-not $hata -or $rapor.Durum -ne 'Tamamlanamadı' -or $rapor.Neden -notmatch 'resmi' -or
            $durum.Uygulanan.Count -ne 3 -or @(Get-ChildItem -LiteralPath $klasor -Filter 'Store-*.json').Count -ne 2) {
            throw 'Doğrulanamayan kaynak, başarısız tarama veya geçmiş yanlış işlendi.'
        }
    } $klasor
} finally {
    if ([IO.Directory]::Exists($klasor)) {
        foreach ($dosya in [IO.Directory]::GetFiles($klasor)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($klasor)
    }
}
$global:LASTEXITCODE = 0
Write-Host 'Microsoft Store: resmi kaynak, sessiz seçenekler, sürüm doğrulama ve atlama nedenleri doğrulandı.'
