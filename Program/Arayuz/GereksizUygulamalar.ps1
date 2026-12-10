# ------------------------------------------------------------ Gereksiz uygulamalar
$script:GereksizTablosu = $null

function Update-GereksizSecim {
    $secili = if ($script:GereksizTablosu) { @($script:GereksizTablosu.Rows | Where-Object { $_['Sec'] -eq $true }).Count } else { 0 }
    $UI.BtnGereksizKaldir.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $secili -gt 0)
}

function Set-GereksizTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    [void]$t.Columns.Add('Kalici', [bool])
    [void]$t.Columns.Add('Onerilen', [bool])
    foreach ($k in 'Ad', 'KayitAdi', 'Oneri', 'Aciklama', 'Paket', 'Pfn') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        $r['Onerilen'] = $p.Oneri -eq 'Önerilir'
        $r['Sec'] = $r['Onerilen']
        $r['Kalici'] = $p.GeriYuklenebilir -eq $false
        $r['Ad'] = Get-UptodayUiStatus $p.Ad
        $r['KayitAdi'] = "$($p.Ad)"; $r['Oneri'] = Get-UptodayUiStatus $p.Oneri; $r['Paket'] = "$($p.Paket)"; $r['Pfn'] = "$($p.Pfn)"
        $aciklama = Get-UptodayUiStatus $p.Aciklama
        $r['Aciklama'] = if ($r['Kalici']) { Get-UptodayText "$aciklama Geri yüklenemez." "$aciklama Cannot be restored." } else { $aciklama }
        $t.Rows.Add($r)
    }
    $script:GereksizTablosu = $t
    $UI.GereksizGrid.ItemsSource = $t.DefaultView
    $t.add_ColumnChanged({ Update-GereksizSecim })
    Update-GereksizSecim
    $oneri = @($Liste | Where-Object { $_ -and $_.Oneri -eq 'Önerilir' }).Count
    $UI.GereksizOzet.Text = if ($t.Rows.Count -eq 0) { (Get-UptodayText 'Kaldırma listesinde uygulama bulunamadı.' 'No apps found in the removal list.') }
        elseif ($oneri) { (Get-UptodayText "$($t.Rows.Count) uygulama bulundu; $oneri tanesi öneri listesinde." "$($t.Rows.Count) apps found, including $oneri recommended for removal.") }
        else { (Get-UptodayText "$($t.Rows.Count) isteğe bağlı uygulama bulundu." "$($t.Rows.Count) optional apps found.") }
}

function Start-GereksizTarama {
    if ($script:Is) { return }
    $script:GereksizTablosu = $null; $UI.GereksizGrid.ItemsSource = $null
    $UI.GereksizOzet.Text = (Get-UptodayText 'Taranıyor...' 'Scanning...')
    [void](Start-Is -Baslik 'Gereksiz uygulamalar taranıyor' -Kod { $Sync.Sonuc = Get-GereksizUygulamalar } -Bitince { Set-GereksizTablosu $Sync.Sonuc })
}

function Start-GereksizKaldirma {
    if ($script:Is -or $script:FarkliHesap) { return }
    if (-not $script:GereksizTablosu) { Show-Kutu (Get-UptodayText 'Önce "Tara" ile listeyi oluşturun.' 'Select Scan to build the list first.'); return }
    [void]$UI.GereksizGrid.CommitEdit(); [void]$UI.GereksizGrid.CommitEdit()
    $secili = @($script:GereksizTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object { [pscustomobject]@{ Paket = $_['Paket']; Ad = $_['Ad']; KayitAdi = $_['KayitAdi']; Pfn = $_['Pfn']; Kalici = $_['Kalici']; Onerilen = $_['Onerilen'] } })
    if ($secili.Count -eq 0) { Show-Kutu (Get-UptodayText 'Kaldırılacak uygulama seçmediniz.' 'Select at least one app to remove.') 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad)" + $(if (-not $_.Onerilen) { (Get-UptodayText ' (isteğe bağlı, sizin seçiminiz)' ' (optional, selected by you)') } else { '' }) }) -join "`n"
    $kalici = @($secili | Where-Object Kalici | ForEach-Object Ad)
    $geriNot = if ($kalici.Count) { (Get-UptodayText "Şunlar Microsoft tarafından kullanımdan kaldırıldığı için geri yüklenemez: $($kalici -join ', ').`nDiğerlerini Microsoft Store'dan yeniden yükleyebilirsiniz." "Microsoft retired the following apps, so you cannot restore them: $($kalici -join ', ').`nYou can reinstall the others from the Microsoft Store.") } else { (Get-UptodayText "İstediğinizde Microsoft Store'dan yeniden yükleyebilirsiniz." 'You can reinstall them anytime from the Microsoft Store.') }
    # Yönetici şifresini başka bir hesap girdiyse uygulamalar o hesaptan kaldırılır
    $oturum = try { (Get-CimInstance Win32_ComputerSystem -Property UserName -ErrorAction Stop).UserName } catch { $null }
    $ben = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $hesapNot = if ($oturum -and $oturum -ne $ben) { (Get-UptodayText "`n`nDİKKAT: Program $ben hesabıyla çalışıyor ama oturum $oturum hesabında açık. Uygulamalar $ben hesabından kaldırılır." "`n`nCAUTION: Uptoday runs under $ben, while $oturum is signed in. Uptoday will remove the apps from $ben.") } else { '' }
    if (-not (Confirm-Kutu -Tehlikeli (Get-UptodayText "Şu uygulamalar bu kullanıcı hesabından kaldırılacak:`n`n$adlar`n`n$geriNot$hesapNot`n`nDevam edilsin mi?" "These apps will be removed from this user account:`n`n$adlar`n`n$geriNot$hesapNot`n`nContinue?"))) { return }
    [void](Start-Is -Baslik 'Uygulamalar kaldırılıyor' -Parametre $secili `
        -Kod {
            $Sync.Toplam = @($P).Count
            $Sync.Basarili = @(foreach ($p in $P) { if (Remove-GereksizUygulama -Paket $p.Paket -Ad $p.KayitAdi -Pfn $p.Pfn) { $p.KayitAdi } }).Count
            $Sync.Sonuc = Get-GereksizUygulamalar
        } `
        -Bitince {
            Set-GereksizTablosu $Sync.Sonuc
            $script:SonOzetZamani = [datetime]::MinValue
            $hatali = $Sync.Toplam - $Sync.Basarili
            if ($hatali -gt 0) { Show-Kutu (Get-UptodayText "$($Sync.Basarili) uygulama kaldırıldı, $hatali uygulama kaldırılamadı. Ayrıntılar Bakım sayfasındaki işlem kaydında." "$($Sync.Basarili) apps removed, $hatali could not be removed. See the activity log on the Maintenance page for details.") 'Warning' }
            else { Show-Kutu (Get-UptodayText "$($Sync.Basarili) uygulama kaldırıldı." "Apps removed: $($Sync.Basarili).") }
        })
}

# Kaldırılan uygulamaları listeler; seçilenin Microsoft Store sayfasını açar
function Show-KaldirilanlarMenusu {
    $profil = try { Get-UptodayUserHistoryFolder } catch { $null }
    $kokler = @((Get-VeriKlasoru), $profil) | Select-Object -Unique
    $satirlar = @(foreach ($kok in $kokler) {
        if (-not $kok) { continue }
        $dosya = Get-Item -LiteralPath (Join-Path $kok 'Kaldirilanlar.txt') -Force -ErrorAction SilentlyContinue
        if (-not $dosya -or $dosya.PSIsContainer -or $dosya.Length -gt 1MB -or ($dosya.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        Get-Content -LiteralPath $dosya.FullName -Encoding UTF8 | Where-Object { $_ -match '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}\t[^\t]+\t[A-Za-z0-9][A-Za-z0-9_.-]*_[a-z0-9]+$' }
    })
    $menu = New-Object System.Windows.Controls.ContextMenu
    if (-not $satirlar.Count) {
        $m = New-Object System.Windows.Controls.MenuItem; $m.Header = (Get-UptodayText 'Bu programla henüz uygulama kaldırılmadı' 'Uptoday has not removed any apps yet'); $m.IsEnabled = $false; [void]$menu.Items.Add($m)
    }
    foreach ($s in ($satirlar | Sort-Object -Unique | Select-Object -Last 25)) {
        $tarih, $ad, $pfn = $s -split '\t', 3
        $ad = Get-UptodayUiStatus $ad
        $m = New-Object System.Windows.Controls.MenuItem
        $m.Header = (Get-UptodayText "$ad  (kaldırıldı: $tarih)" "$ad (removed: $tarih)"); $m.Tag = $pfn
        $m.Add_Click({ param($k) Invoke-Guvenli { Open-Adres "ms-windows-store://pdp/?PFN=$($k.Tag)" } })
        [void]$menu.Items.Add($m)
    }
    [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
    $m = New-Object System.Windows.Controls.MenuItem; $m.Header = (Get-UptodayText 'Microsoft Store''u aç' 'Open Microsoft Store')
    $m.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-windows-store://home' } }); [void]$menu.Items.Add($m)
    $menu.PlacementTarget = $UI.BtnGereksizStore; $menu.Placement = 'Bottom'; $menu.IsOpen = $true
}
