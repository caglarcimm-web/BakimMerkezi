# ------------------------------------------------------------ Bakım -------------
$script:AdimKutulari = [ordered]@{
    GeriYukleme = 'AdimGeriYukleme'; WindowsUpdate = 'AdimWindowsUpdate'; Surucu = 'AdimSurucu'
    Uygulama = 'AdimUygulama'; Saglik = 'AdimSaglik'; Temizlik = 'AdimTemizlik'
}
$script:SonRapor = $null

function Start-Bakim {
    if ($script:Is) { return }
    $adimlar = @($script:AdimKutulari.Keys | Where-Object { $UI[$script:AdimKutulari[$_]].IsChecked })
    if ($adimlar.Count -eq 0) { Show-Kutu 'Lütfen en az bir bakım adımı seçin.' 'Warning'; return }
    # Program başka bir yönetici hesabıyla çalışıyorsa geçici dosya temizliği oturumdaki kullanıcının değil o hesabın klasörüne uygulanır
    if ($script:FarkliHesap -and $adimlar -contains 'Temizlik') {
        $adimlar = @($adimlar | Where-Object { $_ -ne 'Temizlik' })
        if ($adimlar.Count -eq 0) { Show-Kutu "Geçici dosya temizliği $($script:FarkliHesap) hesabına uygulanamaz; program başka bir hesapla çalışıyor. Yönetici hesabıyla oturum açın." 'Warning'; return }
        Show-Kutu "Geçici dosya temizliği atlanacak: program $($script:FarkliHesap) hesabının değil başka bir hesabın klasörlerini temizlerdi. Diğer adımlar çalışacak." 'Warning'
    }
    if ($UI.AdimGeriDonusum.IsChecked -and ($adimlar -contains 'Temizlik') -and
        -not (Confirm-Kutu -Tehlikeli 'Geri dönüşüm kutusu da boşaltılacak. İçindeki dosyalar geri alınamaz.

Devam edilsin mi?')) { return }

    $ayar = Get-BakimAyarlari
    $ayar.SeciliAdimlar = $adimlar
    Save-BakimAyarlari $ayar

    $UI.LogListe.Items.Clear()
    $UI.SonucBant.Visibility = 'Collapsed'
    $UI.BakimIlerlemeAlani.Visibility = 'Visible'
    $UI.BakimIlerleme.Value = 0
    $UI.BakimIlerleme.IsIndeterminate = $false
    $UI.BakimYuzdeMetni.Text = '%0'
    $UI.BakimSureMetni.Text = 'Geçen süre: 0 dk 0 sn'
    $script:BakimBaslangic = Get-Date
    $UI.BakimAdimMetni.Text = 'Başlatılıyor...'
    $UI.MenuBakim.IsChecked = $true

    $geriDonusum = [bool]$UI.AdimGeriDonusum.IsChecked -and ($adimlar -contains 'Temizlik')
    [void](Start-Is -Baslik 'Bakım' -Parametre @{ Adimlar = $adimlar; Gun = [int]$ayar.RaporSaklamaGun; GeriDonusum = $geriDonusum } `
        -Kod { $Sync.Sonuc = Invoke-BakimAdimlari -Adimlar $P.Adimlar -RaporSaklamaGun $P.Gun -GeriDonusumBosalt:$P.GeriDonusum } `
        -Bitince { Complete-Bakim })
}

. (Join-Path $PSScriptRoot 'BakimSonuclari.ps1')
. (Join-Path $PSScriptRoot 'BakimOnizleme.ps1')
