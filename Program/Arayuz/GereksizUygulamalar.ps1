# ------------------------------------------------------------ Gereksiz uygulamalar
$script:GereksizTablosu = $null

function Update-GereksizSecim {
    $secili = if ($script:GereksizTablosu) { @($script:GereksizTablosu.Rows | Where-Object { $_['Sec'] -eq $true }).Count } else { 0 }
    $UI.BtnGereksizKaldir.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $secili -gt 0)
}

function Set-GereksizTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Oneri', 'Aciklama', 'Paket', 'Pfn') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        $r['Sec'] = ($p.Oneri -eq 'Önerilir')
        $r['Ad'] = "$($p.Ad)"; $r['Oneri'] = "$($p.Oneri)"; $r['Paket'] = "$($p.Paket)"; $r['Pfn'] = "$($p.Pfn)"
        $r['Aciklama'] = if ($p.GeriYuklenebilir -eq $false) { "$($p.Aciklama) Geri yüklenemez." } else { "$($p.Aciklama)" }
        $t.Rows.Add($r)
    }
    $script:GereksizTablosu = $t
    $UI.GereksizGrid.ItemsSource = $t.DefaultView
    $t.add_ColumnChanged({ Update-GereksizSecim })
    Update-GereksizSecim
    $oneri = @($Liste | Where-Object { $_ -and $_.Oneri -eq 'Önerilir' }).Count
    $UI.GereksizOzet.Text = if ($t.Rows.Count -eq 0) { 'Kaldırma listesinde uygulama bulunamadı.' }
        elseif ($oneri) { "$($t.Rows.Count) uygulama bulundu; $oneri tanesi öneri listesinde." }
        else { "$($t.Rows.Count) isteğe bağlı uygulama bulundu." }
}

function Start-GereksizTarama {
    if ($script:Is) { return }
    $script:GereksizTablosu = $null; $UI.GereksizGrid.ItemsSource = $null
    $UI.GereksizOzet.Text = 'Taranıyor...'
    [void](Start-Is -Baslik 'Gereksiz uygulamalar taranıyor' -Kod { $Sync.Sonuc = Get-GereksizUygulamalar } -Bitince { Set-GereksizTablosu $Sync.Sonuc })
}

function Start-GereksizKaldirma {
    if ($script:Is -or $script:FarkliHesap) { return }
    if (-not $script:GereksizTablosu) { Show-Kutu 'Önce "Tara" ile listeyi oluşturun.'; return }
    [void]$UI.GereksizGrid.CommitEdit(); [void]$UI.GereksizGrid.CommitEdit()
    $secili = @($script:GereksizTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object { [pscustomobject]@{ Paket = $_['Paket']; Ad = $_['Ad']; Pfn = $_['Pfn']; Kalici = "$($_['Aciklama'])".EndsWith('Geri yüklenemez.'); Oneri = $_['Oneri'] } })
    if ($secili.Count -eq 0) { Show-Kutu 'Kaldırılacak uygulama seçmediniz.' 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad)" + $(if ($_.Oneri -ne 'Önerilir') { ' (isteğe bağlı, sizin seçiminiz)' } else { '' }) }) -join "`n"
    $kalici = @($secili | Where-Object Kalici | ForEach-Object Ad)
    $geriNot = if ($kalici.Count) { "Şunlar Microsoft tarafından kullanımdan kaldırıldığı için geri yüklenemez: $($kalici -join ', ').`nDiğerlerini Microsoft Store'dan yeniden yükleyebilirsiniz." } else { "İstediğinizde Microsoft Store'dan yeniden yükleyebilirsiniz." }
    # Yönetici şifresini başka bir hesap girdiyse uygulamalar o hesaptan kaldırılır
    $oturum = try { (Get-CimInstance Win32_ComputerSystem -Property UserName -ErrorAction Stop).UserName } catch { $null }
    $ben = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $hesapNot = if ($oturum -and $oturum -ne $ben) { "`n`nDİKKAT: Program $ben hesabıyla çalışıyor ama oturum $oturum hesabında açık. Uygulamalar $ben hesabından kaldırılır." } else { '' }
    if (-not (Confirm-Kutu -Tehlikeli "Şu uygulamalar bu kullanıcı hesabından kaldırılacak:`n`n$adlar`n`n$geriNot$hesapNot`n`nDevam edilsin mi?")) { return }
    [void](Start-Is -Baslik 'Uygulamalar kaldırılıyor' -Parametre $secili `
        -Kod {
            $Sync.Toplam = @($P).Count
            $Sync.Basarili = @(foreach ($p in $P) { if (Remove-GereksizUygulama -Paket $p.Paket -Ad $p.Ad -Pfn $p.Pfn) { $p.Ad } }).Count
            $Sync.Sonuc = Get-GereksizUygulamalar
        } `
        -Bitince {
            Set-GereksizTablosu $Sync.Sonuc
            $script:SonOzetZamani = [datetime]::MinValue
            $hatali = $Sync.Toplam - $Sync.Basarili
            if ($hatali -gt 0) { Show-Kutu "$($Sync.Basarili) uygulama kaldırıldı, $hatali uygulama kaldırılamadı. Ayrıntılar Bakım sayfasındaki işlem kaydında." 'Warning' }
            else { Show-Kutu "$($Sync.Basarili) uygulama kaldırıldı." }
        })
}

# Kaldırılan uygulamaları listeler; seçilenin Microsoft Store sayfasını açar
function Show-KaldirilanlarMenusu {
    $dosya = Join-Path (Get-VeriKlasoru) 'Kaldirilanlar.txt'
    $satirlar = @(if (Test-Path -LiteralPath $dosya) { Get-Content -LiteralPath $dosya -Encoding UTF8 | Where-Object { $_ -match '\t' } })
    $menu = New-Object System.Windows.Controls.ContextMenu
    if (-not $satirlar.Count) {
        $m = New-Object System.Windows.Controls.MenuItem; $m.Header = 'Bu programla henüz uygulama kaldırılmadı'; $m.IsEnabled = $false; [void]$menu.Items.Add($m)
    }
    foreach ($s in ($satirlar | Select-Object -Last 25)) {
        $tarih, $ad, $pfn = $s -split '\t', 3
        $m = New-Object System.Windows.Controls.MenuItem
        $m.Header = "$ad  (kaldırıldı: $tarih)"; $m.Tag = $pfn
        $m.Add_Click({ param($k) Invoke-Guvenli { Open-Adres "ms-windows-store://pdp/?PFN=$($k.Tag)" } })
        [void]$menu.Items.Add($m)
    }
    [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
    $m = New-Object System.Windows.Controls.MenuItem; $m.Header = 'Microsoft Store''u aç'
    $m.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-windows-store://home' } }); [void]$menu.Items.Add($m)
    $menu.PlacementTarget = $UI.BtnGereksizStore; $menu.Placement = 'Bottom'; $menu.IsOpen = $true
}
