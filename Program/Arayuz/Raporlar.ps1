# ------------------------------------------------------------ Raporlar ----------
function Update-RaporListesi {
    $secili = if ($UI.RaporGrid.SelectedItem) { "$($UI.RaporGrid.SelectedItem.Row['Yol'])" } else { '' }
    $t = New-Object System.Data.DataTable
    foreach ($k in 'Tarih', 'Dosya', 'Yol') { [void]$t.Columns.Add($k, [string]) }
    [void]$t.Columns.Add('Zaman', [datetime]); [void]$t.Columns.Add('BoyutKB', [long])   # metin sıralaması 08.12'yi 15.11'den önce koyar
    foreach ($r in Get-RaporListesi) {
        $s = $t.NewRow(); $s['Tarih'] = $r.Tarih; $s['Zaman'] = $r.Zaman; $s['Dosya'] = $r.Dosya; $s['BoyutKB'] = [long]$r.BoyutKB; $s['Yol'] = $r.Yol
        $t.Rows.Add($s)
    }
    $UI.RaporGrid.ItemsSource = $t.DefaultView
    if ($t.Rows.Count) {
        $eski = @($UI.RaporGrid.Items | Where-Object { $_.Row['Yol'] -eq $secili } | Select-Object -First 1)
        if ($eski.Count) { $UI.RaporGrid.SelectedItem = $eski[0] } else { $UI.RaporGrid.SelectedIndex = 0 }
    } else { Show-RaporOnizleme $null }
}

# Raporu programın içinde gösterir (Windows'un yerleşik tarayıcı bileşeniyle)
$script:GosterilenRapor = $null
function Show-RaporOnizleme([string]$Yol) {
    $Yol = Resolve-RaporYolu $Yol
    $var = [bool]$Yol
    $UI.RaporCerceve.Visibility = if ($var) { 'Visible' } else { 'Collapsed' }
    $UI.RaporBos.Visibility     = if ($var) { 'Collapsed' } else { 'Visible' }
    $UI.BtnRaporAc.IsEnabled    = [bool]$var
    if (-not $var) { $UI.RaporBaslik.Text = (Get-UptodayText 'Rapor' 'Report'); $script:GosterilenRapor = $null; return }
    if ($script:GosterilenRapor -eq $Yol) { return }
    $script:GosterilenRapor = $Yol
    $UI.RaporBaslik.Text = (Get-UptodayText 'Rapor: ' 'Report: ') + (Get-Item -LiteralPath $Yol).LastWriteTime.ToString('dd.MM.yyyy HH:mm')
    $html = [IO.File]::ReadAllText($Yol, [Text.Encoding]::UTF8)
    # Eski raporlarda yoksa modern görüntüleme modunu iste (yoksa bileşen IE7 gibi çizer)
    if ($html -notmatch 'X-UA-Compatible') { $html = $html -replace '(?i)<head>', '<head><meta http-equiv="X-UA-Compatible" content="IE=edge">' }
    $UI.RaporGorunum.NavigateToString($html)
}
function Show-RaporIcinde([string]$Yol) {
    Show-AltSayfa 'Rapor'
    foreach ($satir in @($UI.RaporGrid.Items)) {
        if ($satir.Row['Yol'] -eq $Yol) { $UI.RaporGrid.SelectedItem = $satir; $UI.RaporGrid.ScrollIntoView($satir); break }
    }
    Show-RaporOnizleme $Yol
}

function Open-SeciliRapor {
    $s = $UI.RaporGrid.SelectedItem
    if (-not $s) { Show-Kutu (Get-UptodayText 'Henüz rapor yok. Bir bakım yaptığınızda burada listelenir.' 'No reports yet. Reports appear here after a maintenance run.'); return }
    $yol = Resolve-RaporYolu $s.Row['Yol']
    if (-not $yol) { Show-Kutu (Get-UptodayText 'Bu rapor bulunamadı. Rapor listesini yenileyebilirsiniz.' 'This report could not be found. Try refreshing the report list.') 'Warning'; return }
    Open-Adres $yol
}
$UI.RaporGrid.Add_SelectionChanged({ Invoke-Guvenli { $s = $UI.RaporGrid.SelectedItem; if ($s) { Show-RaporOnizleme $s.Row['Yol'] } } })

function Open-SonRapor {
    $yol = Resolve-RaporYolu $script:SonRapor
    if ($yol) { Show-RaporIcinde $yol; return }
    if (Confirm-Kutu (Get-UptodayText 'Son rapor bulunamadı. Rapor listesini açmak ister misiniz?' 'The latest report could not be found. Open the report list?')) {
        Show-AltSayfa 'Rapor'
    }
}

$UI.BtnSonRaporGenel.Add_Click({ Invoke-Guvenli { Open-SonRapor } })
$UI.BtnRaporAc.Add_Click({      Invoke-Guvenli { Open-SeciliRapor } })
$UI.RaporGrid.Add_MouseDoubleClick({ Invoke-Guvenli { Open-SeciliRapor } })
$UI.BtnRaporKlasoru.Add_Click({ Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Get-RaporKlasoru)`"" } })
$UI.BtnRaporYenile.Add_Click({  Invoke-Guvenli { Update-RaporListesi } })
