# ------------------------------------------------------------ Bakım -------------
$script:AdimKutulari = [ordered]@{
    GeriYukleme = 'AdimGeriYukleme'; WindowsUpdate = 'AdimWindowsUpdate'; Surucu = 'AdimSurucu'
    Uygulama = 'AdimUygulama'; Saglik = 'AdimSaglik'; Temizlik = 'AdimTemizlik'
}
$script:SonRapor = $null

function Start-Bakim {
    if ($script:Is) { return }
    $adimlar = @($script:AdimKutulari.Keys | Where-Object { $UI[$script:AdimKutulari[$_]].IsChecked })
    if ($adimlar.Count -eq 0) { Show-Kutu (Get-UptodayText 'Lütfen en az bir bakım adımı seçin.' 'Select at least one maintenance step.') 'Warning'; return }
    # Program başka bir yönetici hesabıyla çalışıyorsa geçici dosya temizliği oturumdaki kullanıcının değil o hesabın klasörüne uygulanır
    if ($script:FarkliHesap -and $adimlar -contains 'Temizlik') {
        $adimlar = @($adimlar | Where-Object { $_ -ne 'Temizlik' })
        if ($adimlar.Count -eq 0) { Show-Kutu (Get-UptodayText "Geçici dosya temizliği $($script:FarkliHesap) hesabına uygulanamaz; program başka bir hesapla çalışıyor. Yönetici hesabıyla oturum açın." "Uptoday is running under a different account and cannot clean temporary files for $($script:FarkliHesap). Sign in with an administrator account.") 'Warning'; return }
        Show-Kutu (Get-UptodayText "Geçici dosya temizliği atlanacak: program $($script:FarkliHesap) hesabının değil başka bir hesabın klasörlerini temizlerdi. Diğer adımlar çalışacak." 'Uptoday will skip temporary file cleanup because it is running under a different account. It will run the other steps.') 'Warning'
    }
    if ($UI.AdimGeriDonusum.IsChecked -and ($adimlar -contains 'Temizlik') -and
        -not (Confirm-Kutu -Tehlikeli (Get-UptodayText "Geri dönüşüm kutusu da boşaltılacak. İçindeki dosyalar geri alınamaz.`n`nDevam edilsin mi?" "The Recycle Bin will also be emptied. You cannot recover files after it is emptied.`n`nContinue?"))) { return }

    $ayar = Get-BakimAyarlari
    $ayar.SeciliAdimlar = $adimlar
    Save-BakimAyarlari $ayar

    $UI.LogListe.Items.Clear()
    $UI.SonucBant.Visibility = 'Collapsed'
    $UI.BakimIlerlemeAlani.Visibility = 'Visible'
    $UI.BakimIlerleme.Value = 0
    $UI.BakimIlerleme.IsIndeterminate = $false
    $UI.BakimYuzdeMetni.Text = (Get-UptodayText '%0' '0%')
    $UI.BakimSureMetni.Text = (Get-UptodayText 'Geçen süre: 0 dk 0 sn' 'Elapsed: 0 min 0 sec')
    $script:BakimBaslangic = Get-Date
    $UI.BakimAdimMetni.Text = (Get-UptodayText 'Başlatılıyor...' 'Starting...')
    $UI.MenuBakim.IsChecked = $true

    $geriDonusum = [bool]$UI.AdimGeriDonusum.IsChecked -and ($adimlar -contains 'Temizlik')
    [void](Start-Is -Baslik 'Bakım' -Parametre @{ Adimlar = $adimlar; Gun = [int]$ayar.RaporSaklamaGun; GeriDonusum = $geriDonusum } `
        -Kod { $Sync.Sonuc = Invoke-BakimAdimlari -Adimlar $P.Adimlar -RaporSaklamaGun $P.Gun -GeriDonusumBosalt:$P.GeriDonusum } `
        -Bitince { Complete-Bakim })
}

. (Join-Path $PSScriptRoot 'BakimSonuclari.ps1')
