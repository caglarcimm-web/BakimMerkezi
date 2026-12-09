# ------------------------------------------------------------ Başlangıç ---------
$script:BaslangicTablosu = $null
function Set-BaslangicTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    [void]$t.Columns.Add('GecikmeMs', [int])
    foreach ($k in 'Durum', 'Ad', 'Yayinci', 'Oneri', 'Aciklama', 'Etki', 'EtkiDetayi', 'Kayit', 'Onay', 'Dosya') { [void]$t.Columns.Add($k, [string]) }
    # Önce açık olanlar, onların içinde önce kapatılabilecekler
    $sira = @{ 'İnceleyin' = 0; 'Kapatılabilir' = 1; 'İsteğe bağlı' = 2; 'Kapatmayın' = 3 }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{ e = { -not $_.Acik } }, @{ e = { $sira[$_.Oneri] } }, @{ e = { $_.GecikmeMs }; Descending=$true }, Ad)) {
        $r = $t.NewRow(); $r['Sec'] = $false
        if ($p.GecikmeMs) { $r['GecikmeMs'] = $p.GecikmeMs }
        $r['Durum'] = if ($p.Acik) { 'Açık' } else { 'Kapalı' }
        foreach ($k in 'Ad', 'Yayinci', 'Oneri', 'Aciklama', 'Etki', 'EtkiDetayi', 'Kayit', 'Onay', 'Dosya') { $r[$k] = "$($p.$k)" }
        $t.Rows.Add($r)
    }
    $script:BaslangicTablosu = $t
    $UI.BaslangicGrid.ItemsSource = $t.DefaultView
    $acik = @($Liste | Where-Object { $_ -and $_.Acik })
    $kapatilabilir = @($acik | Where-Object Oneri -eq 'Kapatılabilir').Count
    $UI.BaslangicOzet.Text = if (-not $acik.Count) { 'Açılışta başlayan program yok.' }
        elseif ($kapatilabilir) { "$($acik.Count) program açılışta başlıyor; $kapatilabilir tanesi kapatılabilir." }
        else { "$($acik.Count) program açılışta başlıyor; kapatılması önerilen yok." }
}
function Start-BaslangicTarama {
    if ($script:FarkliHesap) { $UI.BaslangicOzet.Text = 'Bu liste başka bir hesaba ait olacağı için gösterilmiyor. Yönetici hesabıyla oturum açın.'; return }
    if ($script:Is) { $UI.BaslangicOzet.Text = 'Şu anda başka bir işlem sürüyor; bittiğinde "Tara"ya basın.'; return }
    $script:BaslangicTablosu = $null; $UI.BaslangicGrid.ItemsSource = $null
    $UI.BaslangicOzet.Text = 'Taranıyor...'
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
    $UI.BaslangicKalintiBolum.Header = if ($sayi) { "Boşa çıkmış başlangıç kayıtları ($sayi)" } else { 'Boşa çıkmış başlangıç kaydı yok' }
    Update-KalintiSilDugmesi
}
function Set-SeciliBaslangic([bool]$Acik) {
    if (-not $script:BaslangicTablosu) { return }
    [void]$UI.BaslangicGrid.CommitEdit(); [void]$UI.BaslangicGrid.CommitEdit()
    $secili = @($script:BaslangicTablosu.Rows | Where-Object { $_['Sec'] -eq $true })
    if (-not $secili.Count) { Show-Kutu 'Önce listeden program seçin (soldaki kutuyu işaretleyin).' 'Warning'; return }
    $secili = @($secili | Where-Object { ($_['Durum'] -eq 'Açık') -ne $Acik })
    if (-not $secili.Count) { Show-Kutu 'Seçilen kayıtlar zaten bu durumda.'; return }
    if (-not $Acik) {
        $etkiler = foreach ($satir in $secili) {
            "• $($satir['Ad']) — $($satir['Oneri'])`n$($satir['Aciklama'])"
        }
        $onay = "Bu kayıtlar bir sonraki oturumda otomatik başlamayacak.`n`n$($etkiler -join "`n`n")`n`nAçılışta başlamaları kapatılsın mı?"
        if (-not (Confirm-Kutu $onay)) { return }
    }
    $hata = 0
    foreach ($s in $secili) {
        try { Set-BaslangicDurumu -Onay $s['Onay'] -Kayit $s['Kayit'] -Acik $Acik } catch { $hata++; Write-HataGunlugu ($_ | Out-String) }
    }
    Start-BaslangicTarama
    $ne = if ($Acik) { 'açılışta başlayacak' } else { 'artık açılışta başlamayacak' }
    if ($hata) { Show-Kutu "$($secili.Count - $hata) program $ne; $hata program değiştirilemedi." 'Warning' }
    else { Show-Kutu "$($secili.Count) program $ne. Değişiklik bir sonraki açılışta geçerli olur." }
}

function Update-KalintiSilDugmesi {
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    $UI.BtnBaslangicKalintiSil.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $secili -and $secili.Silinebilir)
    $UI.BtnBaslangicKalintiTumu.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and @($UI.KalintiBaslangicGrid.ItemsSource | Where-Object { $_.Silinebilir }).Count)
}

function Start-BaslangicKalintiTumu {
    if ($script:Is -or $script:FarkliHesap) { return }
    $sayi = @($UI.KalintiBaslangicGrid.ItemsSource | Where-Object { $_.Silinebilir }).Count
    if (-not $sayi) { Show-Kutu 'Kaldırılabilir başlangıç kalıntısı yok.' 'Warning'; return }
    if (-not (Confirm-Kutu "$sayi başlangıç kalıntısı kalıcı olarak silinecek. Programların kendisine dokunulmaz. Devam edilsin mi?")) { return }
    [void](Start-Is -Baslik 'Başlangıç kalıntıları kaldırılıyor' -Kod { $Sync.Sonuc = Remove-BaslangicKalintilari } -Bitince {
        $r = $Sync.Sonuc
        if ($r) {
            $metin = "$($r.Kaldirilan) başlangıç kalıntısı silindi."
            if (@($r.Hatalar).Count) { Show-Kutu ($metin + "`n`nKaldırılamayanlar:`n" + (@($r.Hatalar) -join "`n")) 'Warning' } else { Show-Kutu $metin }
        }
        Start-BaslangicTarama
    })
}

function Start-BaslangicKalintiSilme {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    if (-not $secili -or -not $secili.Silinebilir) { Show-Kutu 'Kaldırılabilir bir başlangıç kalıntısı seçin.' 'Warning'; return }
    if (-not (Confirm-Kutu "'$($secili.Ad)' başlangıç kalıntısı kalıcı olarak silinecek. Programın kendisine dokunulmaz. Devam edilsin mi?")) { return }
    [void](Start-Is -Baslik 'Başlangıç kalıntısı kaldırılıyor' -Parametre $secili -Kod {
        $Sync.Sonuc = Remove-BaslangicKalintisi $P
    } -Bitince {
        if ($Sync.Sonuc) { Show-Kutu "Başlangıç kalıntısı silindi." }
        Start-BaslangicTarama
    })
}
