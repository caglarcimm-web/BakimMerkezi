# ------------------------------------------------------------ Raporlar ----------
function Update-RaporListesi {
    $secili = if ($UI.RaporGrid.SelectedItem) { "$($UI.RaporGrid.SelectedItem.Row['Yol'])" } else { '' }
    $t = New-Object System.Data.DataTable
    foreach ($k in 'Tarih', 'Dosya', 'BoyutKB', 'Yol') { [void]$t.Columns.Add($k, [string]) }
    foreach ($r in Get-RaporListesi) {
        $s = $t.NewRow(); $s['Tarih'] = $r.Tarih; $s['Dosya'] = $r.Dosya; $s['BoyutKB'] = "$($r.BoyutKB)"; $s['Yol'] = $r.Yol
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
    $var = $Yol -and (Test-Path -LiteralPath $Yol -PathType Leaf)
    $UI.RaporCerceve.Visibility = if ($var) { 'Visible' } else { 'Collapsed' }
    $UI.RaporBos.Visibility     = if ($var) { 'Collapsed' } else { 'Visible' }
    $UI.BtnRaporAc.IsEnabled    = [bool]$var
    if (-not $var) { $UI.RaporBaslik.Text = 'Rapor'; $script:GosterilenRapor = $null; return }
    if ($script:GosterilenRapor -eq $Yol) { return }
    $script:GosterilenRapor = $Yol
    $UI.RaporBaslik.Text = 'Rapor: ' + (Get-Item -LiteralPath $Yol).LastWriteTime.ToString('dd.MM.yyyy HH:mm')
    $html = [IO.File]::ReadAllText($Yol, [Text.Encoding]::UTF8)
    # Eski raporlarda yoksa modern görüntüleme modunu iste (yoksa bileşen IE7 gibi çizer)
    if ($html -notmatch 'X-UA-Compatible') { $html = $html -replace '(?i)<head>', '<head><meta http-equiv="X-UA-Compatible" content="IE=edge">' }
    $UI.RaporGorunum.NavigateToString($html)
}
function Show-RaporIcinde([string]$Yol) {
    $UI.MenuRapor.IsChecked = $true
    foreach ($satir in @($UI.RaporGrid.Items)) {
        if ($satir.Row['Yol'] -eq $Yol) { $UI.RaporGrid.SelectedItem = $satir; $UI.RaporGrid.ScrollIntoView($satir); break }
    }
    Show-RaporOnizleme $Yol
}

function Open-SeciliRapor {
    $s = $UI.RaporGrid.SelectedItem
    if (-not $s) { Show-Kutu 'Henüz rapor yok. Bir bakım yaptığınızda burada listelenir.'; return }
    Open-Adres $s.Row['Yol']
}
$UI.RaporGrid.Add_SelectionChanged({ Invoke-Guvenli { $s = $UI.RaporGrid.SelectedItem; if ($s) { Show-RaporOnizleme $s.Row['Yol'] } } })

function Open-SonRapor {
    if ($script:SonRapor -and (Test-Path $script:SonRapor)) { Show-RaporIcinde $script:SonRapor } else { Show-Kutu 'Henüz rapor yok. Bir bakım yaptığınızda oluşturulur.' }
}

$UI.BtnSonRaporGenel.Add_Click({ Invoke-Guvenli { Open-SonRapor } })
$UI.BtnRaporAc.Add_Click({      Invoke-Guvenli { Open-SeciliRapor } })
$UI.RaporGrid.Add_MouseDoubleClick({ Invoke-Guvenli { Open-SeciliRapor } })
$UI.BtnRaporKlasoru.Add_Click({ Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Get-RaporKlasoru)`"" } })
$UI.BtnRaporYenile.Add_Click({  Invoke-Guvenli { Update-RaporListesi } })
