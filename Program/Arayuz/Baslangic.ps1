# ------------------------------------------------------------ Başlangıç ---------
$script:BaslangicTablosu = $null
function Set-BaslangicTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    [void]$t.Columns.Add('Acik', [bool])
    [void]$t.Columns.Add('GecikmeMs', [int])
    foreach ($k in 'Durum', 'Ad', 'Yayinci', 'Oneri', 'Aciklama', 'Etki', 'EtkiDetayi', 'Kayit', 'Onay', 'Dosya') { [void]$t.Columns.Add($k, [string]) }
    # Önce açık olanlar, onların içinde önce kapatılabilecekler
    $sira = @{ 'İnceleyin' = 0; 'Kapatılabilir' = 1; 'İsteğe bağlı' = 2; 'Kapatmayın' = 3 }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{ e = { -not $_.Acik } }, @{ e = { $sira[$_.Oneri] } }, @{ e = { $_.GecikmeMs }; Descending=$true }, Ad)) {
        $r = $t.NewRow(); $r['Sec'] = $false
        if ($p.GecikmeMs) { $r['GecikmeMs'] = $p.GecikmeMs }
        $r['Acik'] = [bool]$p.Acik
        $r['Durum'] = if ($p.Acik) { (Get-UptodayText 'Açık' 'On') } else { (Get-UptodayText 'Kapalı' 'Off') }
        foreach ($k in 'Ad', 'Yayinci', 'Aciklama', 'EtkiDetayi', 'Kayit', 'Onay', 'Dosya') { $r[$k] = "$($p.$k)" }
        $r['Oneri'] = Get-UptodayUiStatus $p.Oneri
        $r['Etki'] = Get-UptodayUiStatus $p.Etki
        $t.Rows.Add($r)
    }
    $script:BaslangicTablosu = $t
    $UI.BaslangicGrid.ItemsSource = $t.DefaultView
    $acik = @($Liste | Where-Object { $_ -and $_.Acik })
    $kapatilabilir = @($acik | Where-Object Oneri -eq 'Kapatılabilir').Count
    $UI.BaslangicOzet.Text = if (-not $acik.Count) { (Get-UptodayText 'Açılışta başlayan program yok.' 'No apps start automatically.') }
        elseif ($kapatilabilir) { (Get-UptodayText "$($acik.Count) program açılışta başlıyor; $kapatilabilir tanesi kapatılabilir." "$($acik.Count) apps start automatically. You can disable $kapatilabilir.") }
        else { (Get-UptodayText "$($acik.Count) program açılışta başlıyor; kapatılması önerilen yok." "$($acik.Count) apps start automatically. None are recommended for disabling.") }
}
function Start-BaslangicTarama {
    if ($script:FarkliHesap) { $UI.BaslangicOzet.Text = (Get-UptodayText 'Bu liste başka bir hesaba ait olacağı için gösterilmiyor. Yönetici hesabıyla oturum açın.' 'This list belongs to another account and is hidden. Sign in as an administrator.'); return }
    if ($script:Is) { $UI.BaslangicOzet.Text = (Get-UptodayText 'Şu anda başka bir işlem sürüyor; bittiğinde "Tara"ya basın.' 'Another operation is running. Select Scan when it finishes.'); return }
    $script:BaslangicTablosu = $null; $UI.BaslangicGrid.ItemsSource = $null
    $UI.BaslangicOzet.Text = (Get-UptodayText 'Taranıyor...' 'Scanning...')
    $UI.KalintiBaslangicGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Başlangıç programları okunuyor' -Kod {
        $Sync.Sonuc = [pscustomobject]@{
            Programlar = Get-BaslangicProgramlari -EtkiyiOku
            # kalıntılar okunamazsa program listesi yine gösterilsin
            Kalintilar = @(try { Get-BaslangicKalintilari | Sort-Object Ad } catch { })
        }
    } -Bitince {
        Set-BaslangicTablosu $Sync.Sonuc.Programlar
        Set-BaslangicKalintilari $Sync.Sonuc.Kalintilar
    })
}
function Set-BaslangicKalintilari($Liste) {
    $UI.KalintiBaslangicGrid.ItemsSource = @($Liste)
    $sayi = @($Liste).Count
    $UI.BaslangicKalintiBolum.Header = if ($sayi) { (Get-UptodayText "Boşa çıkmış başlangıç kayıtları ($sayi)" "Orphaned startup entries ($sayi)") } else { (Get-UptodayText 'Boşa çıkmış başlangıç kaydı yok' 'No orphaned startup entries') }
    Update-KalintiSilDugmesi
}
function Set-SeciliBaslangic([bool]$Acik) {
    if (-not $script:BaslangicTablosu) { return }
    [void]$UI.BaslangicGrid.CommitEdit(); [void]$UI.BaslangicGrid.CommitEdit()
    $secili = @($script:BaslangicTablosu.Rows | Where-Object { $_['Sec'] -eq $true })
    if (-not $secili.Count) { Show-Kutu (Get-UptodayText 'Önce listeden program seçin (soldaki kutuyu işaretleyin).' 'Select an app by checking the box on the left.') 'Warning'; return }
    $secili = @($secili | Where-Object { [bool]$_['Acik'] -ne $Acik })
    if (-not $secili.Count) { Show-Kutu (Get-UptodayText 'Seçilen kayıtlar zaten bu durumda.' 'The selected entries are already in this state.'); return }
    if (-not $Acik) {
        $etkiler = foreach ($satir in $secili) {
            "• $($satir['Ad']) — $($satir['Oneri'])`n$($satir['Aciklama'])"
        }
        $onay = (Get-UptodayText "Bu kayıtlar bir sonraki oturumda otomatik başlamayacak.`n`n$($etkiler -join "`n`n")`n`nAçılışta başlamaları kapatılsın mı?" "These entries will no longer start automatically at the next sign-in.`n`n$($etkiler -join "`n`n")`n`nDisable them at startup?")
        if (-not (Confirm-Kutu $onay)) { return }
    }
    $hata = 0
    foreach ($s in $secili) {
        try { Set-BaslangicDurumu -Onay $s['Onay'] -Kayit $s['Kayit'] -Acik $Acik } catch { $hata++; Write-HataGunlugu ($_ | Out-String) }
    }
    Start-BaslangicTarama
    $ne = if ($Acik) { (Get-UptodayText 'açılışta başlayacak' 'will start automatically') } else { (Get-UptodayText 'artık açılışta başlamayacak' 'will no longer start automatically') }
    if ($hata) { Show-Kutu (Get-UptodayText "$($secili.Count - $hata) program $ne; $hata program değiştirilemedi." "$($secili.Count - $hata) apps $ne. Uptoday could not change $hata apps.") 'Warning' }
    else { Show-Kutu (Get-UptodayText "$($secili.Count) program $ne. Değişiklik bir sonraki açılışta geçerli olur." "$($secili.Count) apps $ne. The change takes effect at the next sign-in.") }
}

function Update-KalintiSilDugmesi {
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    $UI.BtnBaslangicKalintiSil.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $secili -and $secili.Silinebilir)
    $UI.BtnBaslangicKalintiTumu.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and @($UI.KalintiBaslangicGrid.ItemsSource | Where-Object { $_.Silinebilir }).Count)
}

function Start-BaslangicKalintiTumu {
    if ($script:Is -or $script:FarkliHesap) { return }
    $sayi = @($UI.KalintiBaslangicGrid.ItemsSource | Where-Object { $_.Silinebilir }).Count
    if (-not $sayi) { Show-Kutu (Get-UptodayText 'Kaldırılabilir başlangıç kalıntısı yok.' 'No removable startup entries were found.') 'Warning'; return }
    if (-not (Confirm-Kutu (Get-UptodayText "$sayi başlangıç kalıntısı kalıcı olarak silinecek. Programların kendisine dokunulmaz. Devam edilsin mi?" "$sayi orphaned startup entries will be permanently removed. The apps will be kept. Continue?"))) { return }
    [void](Start-Is -Baslik 'Başlangıç kalıntıları kaldırılıyor' -Kod { $Sync.Sonuc = Remove-BaslangicKalintilari } -Bitince {
        $r = $Sync.Sonuc
        if ($r) {
            $metin = (Get-UptodayText "$($r.Kaldirilan) başlangıç kalıntısı silindi." "Orphaned startup entries removed: $($r.Kaldirilan).")
            if (@($r.Hatalar).Count) { Show-Kutu ($metin + (Get-UptodayText "`n`nKaldırılamayanlar:`n" "`n`nCould not remove:`n") + (@($r.Hatalar) -join "`n")) 'Warning' } else { Show-Kutu $metin }
        }
        Start-BaslangicTarama
    })
}

function Start-BaslangicKalintiSilme {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    if (-not $secili -or -not $secili.Silinebilir) { Show-Kutu (Get-UptodayText 'Kaldırılabilir bir başlangıç kalıntısı seçin.' 'Select a removable startup entry.') 'Warning'; return }
    if (-not (Confirm-Kutu (Get-UptodayText "'$($secili.Ad)' başlangıç kalıntısı kalıcı olarak silinecek. Programın kendisine dokunulmaz. Devam edilsin mi?" "The orphaned startup entry '$($secili.Ad)' will be permanently removed. The app will be kept. Continue?"))) { return }
    [void](Start-Is -Baslik 'Başlangıç kalıntısı kaldırılıyor' -Parametre $secili -Kod {
        $Sync.Sonuc = Remove-BaslangicKalintisi $P
    } -Bitince {
        if ($Sync.Sonuc) { Show-Kutu (Get-UptodayText "Başlangıç kalıntısı silindi." 'Orphaned startup entry removed.') }
        Start-BaslangicTarama
    })
}
