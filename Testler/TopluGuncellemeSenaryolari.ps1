#Requires -Version 5.1
# Offline orchestration fixtures. Do not access host installers, tasks, history or notifications.
$ErrorActionPreference = 'Stop'
$motor = Import-Module (Join-Path (Split-Path $PSScriptRoot) 'Program\Motor\UptodayMotoru.psm1') -PassThru -Force -DisableNameChecking
& $motor {
    $script:UptodayLanguage = 'tr'
    foreach ($id in 'Invalid','Test.Preview','Test.Beta') {
        if (-not (Get-WinGetAdayEngeli winget $id '1.0' '2.0' 1)) { throw "Unverified candidate $id" }
    }
    if ((Get-WinGetAdayEngeli winget 'INTEL.Package' '1.0' '2.0' 1) -or -not (Get-WinGetAdayEngeli winget 'Intel.Package' '1.0' '2.0' 2)) { throw 'Wrong WinGet match' }
    function Initialize-Bakim {}
    function Test-Yonetici { $true }
    function Open-TekKopyaKilidi { [Threading.Mutex]::new($false) }
    $state = @{ scans=0; jobs=@(); admin=0; notice=0; mode='all' }
    function Invoke-SessizGuncellemeTaramasi {
        param($RaporKlasoru,[switch]$RaporDondur)
        if (-not $RaporDondur) { throw 'Result required' }
        $state.scans++
        if ($state.mode -eq 'busy') { return }
        $liste = @{}
        foreach ($tur in 'Windows','Suruculer','Store','Programlar') {
            $adaylar = @()
            if ($state.scans -eq 1 -and $state.mode -ne 'blocked') { $adaylar += @{ Ad=$tur } }
            if ($tur -eq 'Windows' -and $state.mode -eq 'stillOffered') { $adaylar += @{Id='same';Revizyon=2} }
            if ($tur -eq 'Windows') { $adaylar += @{Ad='KB5143579'; Engel='Dynamic'} }
            if ($tur -eq 'Suruculer') { $adaylar += @{Ad='Optional'; IstekUzerine=$true} }
            $liste[$tur] = @{Durum=if ($adaylar.Count) {'Güncelleme bulundu'} else {'Bu kapsamda güncelleme bulunmadı'}; Adaylar=$adaylar}
        }
        if ($state.mode -eq 'partial' -and $state.scans -eq 2) { $liste.Store.Durum='Doğrulanamadı' }
        @{Kaynaklar=$liste}
    }
    function Invoke-UptodayElevatedOperation {
        param($Islem,$Veri,$Kok)
        if ($Islem -ne 'TopluKur' -or $Veri -cne 'Windows,Suruculer') { throw 'Invalid elevation' }
        $state.admin++
        if ($state.mode -eq 'cancel') { throw [OperationCanceledException]::new() }
        Invoke-UptodayAdminAction -Islem $Islem -Veri $Veri -Kok $Kok -ArayuzDili tr
    }
    function Invoke-MakineGuncellemesi($Tur,$Deneme) { $state.jobs += $Tur; $Deneme.Dosya=$Tur }
    function Invoke-SessizStoreGuncellemeleri {
        param($RaporKlasoru,$DigerRaporKlasoru,$KilitDosyasi,$Deneme)
        $state.jobs += 'Store'
        if ($state.mode -eq 'partial') { throw 'Store unavailable' }
        $Deneme.Dosya='Store'
    }
    function Get-VeriKlasoru { 'Test' }
    function Read-Liste { 'Excluded.Id' }
    function Invoke-SessizWinGetGuncellemeleri {
        param($Kaynak,$Deneme,$RaporKlasoru,$DigerRaporKlasoru,$KilitDosyasi,$HaricTutulanlar)
        if ($HaricTutulanlar -notcontains 'Excluded.Id' -or $Kaynak -ne 'winget') { throw 'Missing exclusion' }
        $state.jobs += 'Programlar'; $Deneme.Dosya='Programlar'
    }
    function Send-BekleyenYenidenBaslatmaBildirimi { $state.notice++ }
    function Get-GuncellemeGecmisi {
        @{Gecmis=@(@{Anahtar='older';Kaynak='Windows';Kurulan=99}) + @(foreach ($ad in $state.jobs) { [pscustomobject]@{Anahtar=$ad;Kaynak=$ad;Kurulan=1;Paketler=@([pscustomobject]@{Ad='Patch';Id='same';Revizyon=2;Kuruldu=$true;Durum='Kuruldu';Neden=''})} })}
    }
    try {
        Invoke-UptodayAdminAction -Islem TopluKur -Veri 'Windows,Store' -Kok 'fixture' -ArayuzDili tr
        throw 'Unexpected privileged WinGet source'
    } catch { if ($_.Exception.Message -ne 'Invalid update sources.') { throw } }
    $r = Invoke-TumGuncellemeler 'fixture'
    if ($state.scans -ne 2 -or $state.admin -ne 1 -or $state.notice -ne 1 -or ($state.jobs -join ',') -ne 'Windows,Suruculer,Store,Programlar' -or $r.Olaylar.Count -ne 4 -or $r.Uyarilar.Count) { throw "Combined install or rescan failed: $($r.Uyarilar)" }
    $state.mode='blocked'; $state.scans=0; $state.jobs=@()
    $r = Invoke-TumGuncellemeler 'fixture'
    if ($r.Secilen -or $state.jobs.Count -or $state.scans -ne 1 -or $state.admin -ne 1) { throw 'Ineligible update triggered elevation or installation' }
    $state.mode='partial'; $state.scans=0
    $r = Invoke-TumGuncellemeler 'fixture'
    if ($r.Olaylar.Count -ne 3 -or ($r.Uyarilar -join ' ') -notmatch 'Store unavailable' -or ($r.Uyarilar -join ' ') -notmatch 'Son tarama' -or $state.jobs[-1] -ne 'Programlar') { throw "Partial failure hidden: $($r.Uyarilar)" }
    $state.mode='stillOffered'; $state.scans=0; $state.jobs=@()
    $r = Invoke-TumGuncellemeler 'fixture'
    if ($r.Olaylar[0].Kurulan -ne 0 -or $r.Olaylar[0].Paketler[0].Durum -ne 'Doğrulanamadı' -or $r.Gecmis.Gecmis[1].Kurulan -ne 1) { throw 'Contradictory rescan counted as successful or original report mutated' }
    $state.mode='cancel'; $state.scans=0; $state.jobs=@()
    try { Invoke-TumGuncellemeler 'fixture'; throw 'Expected cancellation' } catch [OperationCanceledException] {}
    if ($state.jobs.Count) { throw 'Install after cancellation' }
    $state.mode='busy'
    try { Invoke-TumGuncellemeler 'fixture'; throw 'Expected scan lock' } catch { if ($_.Exception.Message -notlike 'Başka bir tarama*') { throw } }
    if ($state.jobs.Count) { throw 'Busy scan started installs' }
}
Write-Host 'Update All passed: four sources, isolated reports, exclusions, cancellation, skipped-only, busy and partial rescan.'
