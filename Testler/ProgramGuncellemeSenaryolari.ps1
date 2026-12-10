#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$klasor = Join-Path ([IO.Path]::GetTempPath()) ('UptodayProgram-' + [guid]::NewGuid().ToString('N'))
try {
    & (Get-Module UptodayMotoru) {
        param($klasor)
        $kurulumlar = [Collections.Generic.List[string]]::new()
        $surumler = @{ 'Acme.Msix' = '1.0'; 'Acme.Msi' = '1.0'; 'Acme.YanlisBasari' = '1.0' }
        $kimlikler = 'Acme.Msix','Acme.Msi','Acme.YanlisBasari','Acme.Sistem','Acme.Exe','Acme.Sabit',
            'Acme.Beta','Acme.Bilinmeyen','Acme.Cift','Acme.Cift','Acme.Haric'
        function Get-WingetYolu { 'Invoke-TestProgramWinGet' }
        function Invoke-TestProgramWinGet {
            $global:LASTEXITCODE = 0
            $id = $args[2]
            switch ($args[0]) {
                'source' {
                    '{"Arg":"https://cdn.winget.microsoft.com/cache","Name":"winget","Type":"Microsoft.PreIndexed.Package","Identifier":"Microsoft.Winget.Source_8wekyb3d8bbwe","TrustLevel":["Trusted"]}'
                }
                'upgrade' {
                    if (($args -join ' ') -ne 'upgrade --disable-interactivity --source winget --include-unknown --authentication-mode silent --output-locale en-US --include-pinned') {
                        throw 'Program taraması beklenmeyen seçenek kullandı.'
                    }
                    '{0,-20}{1,-24}{2,-12}{3}' -f 'Name','Id','Version','Available'
                    '-' * 75
                    foreach ($paket in $kimlikler) {
                        $kurulu = if ($paket -eq 'Acme.Bilinmeyen') { 'Unknown' } else { '1.0' }
                        '{0,-20}{1,-24}{2,-12}{3}' -f $paket,$paket,$kurulu,'2.0'
                    }
                }
                'list' {
                    if ($args -contains '--accept-source-agreements') { throw 'Sessiz doğrulama koşulları onayladı.' }
                    if ($id -eq 'Acme.Sistem' -and $args -contains '--scope') { return }
                    $surum = if ($surumler[$id]) { $surumler[$id] } else { '1.0' }
                    "Program $id $surum"
                }
                'show' {
                    if (($args -join ' ') -ne "show --id $id --exact --source winget --version 2.0 --scope user --disable-interactivity --authentication-mode silent --output-locale en-US") {
                        throw 'Sessiz yükleyici doğrulamasının kapsamı yanlış.'
                    }
                    $tur = switch ($id) {
                        'Acme.Msi' { 'msi' }
                        'Acme.Exe' { 'exe' }
                        default { 'msix' }
                    }
                    "  Installer Type: $tur"
                    '  Installer Url: https://example.invalid/acme'
                    ('  Installer SHA256: ' + ('a' * 64))
                }
                'pin' {
                    '{0,-20}{1,-20}{2,-12}{3,-12}{4}' -f 'Name','Id','Version','Source','Pin Type'
                    '-' * 75
                    '{0,-20}{1,-20}{2,-12}{3,-12}{4}' -f 'Sabit paket','Acme.Sabit','1.0','winget','Pinning'
                }
                default { throw 'Beklenmeyen WinGet çağrısı.' }
            }
        }
        function Invoke-Harici($Dosya, $Arguman, [switch]$Sessiz) {
            $id = $Arguman[2]
            $tur = if ($id -eq 'Acme.Msi') { 'msi' } else { 'msix' }
            $beklenen = "upgrade --id $id --exact --source winget --installer-type $tur --scope user --version 2.0 --silent --disable-interactivity --authentication-mode silent --skip-dependencies"
            if ($tur -eq 'msi') { $beklenen += ' --custom REBOOT=ReallySuppress' }
            if (-not $Sessiz -or ($Arguman -join ' ') -ne $beklenen) { throw 'Program kurulumu güvenli kapsamı aştı.' }
            if ($id -notin 'Acme.Msix','Acme.Msi','Acme.YanlisBasari') { throw "Paket atlanmalıydı: $id" }
            $kurulumlar.Add($id)
            if ($id -ne 'Acme.YanlisBasari') { $surumler[$id] = '2.0.0.0' }
            return 0
        }

        Invoke-SessizWinGetGuncellemeleri -Kaynak winget -RaporKlasoru $klasor -HaricTutulanlar 'Acme.Haric'
        $dosya = Get-ChildItem -LiteralPath $klasor -Filter 'Programlar-*.json'
        $rapor = [IO.File]::ReadAllText($dosya.FullName) | ConvertFrom-Json
        $durumlar = $rapor.Paketler.Durum -join ','
        if ($durumlar -ne 'Güncellendi,Güncellendi,Doğrulanamadı,Atlandı,Atlandı,Atlandı,Atlandı,Atlandı,Atlandı,Atlandı' -or
            $rapor.Paketler[0].SonrakiSurum -ne '2.0.0.0' -or $rapor.Paketler[1].Yukleyici -ne 'msi' -or
            $rapor.Paketler[3].Neden -notmatch 'bu kullanıcıya' -or $rapor.Paketler[4].Neden -notmatch 'yükleyici' -or
            $rapor.Paketler[5].Neden -notmatch 'sabitlendi' -or $rapor.Paketler[6].Neden -notmatch 'Önizleme' -or
            $rapor.Paketler[8].Neden -notmatch 'Birden fazla' -or $rapor.HaricTutulanSayisi -ne 1 -or
            -not $rapor.BitisUtc -or $kurulumlar.Count -ne 3) {
            throw "Program güncelleme sonuçları beklenen gibi değil: $durumlar"
        }
    } $klasor
} finally {
    if ([IO.Directory]::Exists($klasor)) {
        foreach ($dosya in [IO.Directory]::GetFiles($klasor)) { [IO.File]::Delete($dosya) }
        [IO.Directory]::Delete($klasor)
    }
}
$global:LASTEXITCODE = 0
Write-Host 'Program güncellemeleri: sessiz kurulum, kapsam, sürüm doğrulama ve atlama nedenleri doğrulandı.'
