# Bakım önizlemesi ve taramada bulunan öğelerin isteğe bağlı uygulanması.
$script:BakimOnizleme = $null

function Update-BakimOnizlemeSecim {
    $hazir = -not $script:Is -and -not $script:FarkliHesap
    $UI.BtnOnizlemeUygula.IsEnabled = [bool]($hazir -and $script:BakimOnizleme -and (
        ($UI.OnizlemeUygulamaSec.IsChecked -and @($script:BakimOnizleme.Uygulamalar).Count) -or
        ($UI.OnizlemeTemizlikSec.IsChecked -and @(Get-OnizlemeTemizligi).Count)
    ))
    $UI.BtnOnizlemeUygulamaDetay.IsEnabled = -not $script:Is
    $UI.BtnOnizlemeTemizlikDetay.IsEnabled = $hazir
}

# Önizlemeden tek tıkla temizlenenler: Geri Dönüşüm Kutusu ve önceki Windows kurulumu yalnızca Temizlik sekmesinden, ayrıca seçilerek silinir
function Get-OnizlemeTemizligi { @($script:BakimOnizleme.Temizlik.Kategoriler | Where-Object { $_ -and $_.Kod -notin 'GeriDonusum', 'EskiWindows' -and -not $_.Durum }) }

function Reset-BakimOnizleme {
    $script:BakimOnizleme = $null
    $UI.OnizlemeUygulamaSec.IsChecked = $false
    $UI.OnizlemeTemizlikSec.IsChecked = $false
    foreach ($ad in 'OnizlemeUygulamaSec','OnizlemeTemizlikSec','BtnOnizlemeUygula','BtnOnizlemeUygulamaDetay','BtnOnizlemeTemizlikDetay') {
        $UI[$ad].Visibility = 'Collapsed'
    }
    $UI.BakimOnizlemeBant.Visibility = 'Collapsed'
    Set-AtlananAyrintilari $UI.OnizlemeAtlananBolum $UI.OnizlemeAtlananMetni @()
    Update-BakimOnizlemeSecim
}

function Show-BakimOnizleme($Sonuc) {
    $script:BakimOnizleme = $Sonuc
    $script:BakimOnizlemeZamani = Get-Date
    $uygulamalar = @($Sonuc.Uygulamalar | Where-Object { $_ })
    $dosyalar = @(Get-OnizlemeTemizligi)
    $bayt = ($dosyalar | Measure-Object -Property Bayt -Sum).Sum
    $satirlar = @(
        if ($Sonuc.UygulamaNotu) { $Sonuc.UygulamaNotu }
        elseif (-not $uygulamalar.Count) { 'Uygulama güncellemesi bulunamadı.' }
        if ($Sonuc.TemizlikNotu) { $Sonuc.TemizlikNotu }
        elseif ($Sonuc.Temizlik.Kismi) { 'Temizlik taraması tamamlanamadı; bazı konumlara erişilemedi veya tarama sınırına ulaşıldı.' }
        elseif (-not $dosyalar.Count) { 'Temizlenecek geçici dosya veya önbellek bulunamadı.' }
        if ($uygulamalar.Count -or $dosyalar.Count) { 'Uygulamak istediğiniz işlemi işaretleyin veya ayrıntılarından tek tek seçin.' }
    )
    $UI.BakimOnizlemeMetni.Text = $satirlar -join "`n"
    Set-AtlananAyrintilari $UI.OnizlemeAtlananBolum $UI.OnizlemeAtlananMetni $Sonuc.Temizlik.Atlananlar
    $UI.OnizlemeUygulamaMetni.Text = "$($uygulamalar.Count) uygulama güncellemesini kur"
    $UI.OnizlemeTemizlikMetni.Text = "Geçici dosyaları ve önbellekleri temizle · yaklaşık $(Format-Boyut $bayt) ($(($dosyalar | ForEach-Object Ad) -join ', '))"
    $UI.OnizlemeUygulamaSec.Visibility = if ($uygulamalar.Count) { 'Visible' } else { 'Collapsed' }
    $UI.OnizlemeTemizlikSec.Visibility = if ($dosyalar.Count) { 'Visible' } else { 'Collapsed' }
    $UI.BtnOnizlemeUygulamaDetay.Visibility = $UI.OnizlemeUygulamaSec.Visibility
    $UI.BtnOnizlemeTemizlikDetay.Visibility = $UI.OnizlemeTemizlikSec.Visibility
    $UI.BtnOnizlemeUygula.Visibility = if ($uygulamalar.Count -or $dosyalar.Count) { 'Visible' } else { 'Collapsed' }
    Update-BakimOnizlemeSecim
}

function Start-BakimOnizleme {
    if ($script:Is -or $script:FarkliHesap) { return }
    Reset-BakimOnizleme
    $UI.SonucBant.Visibility = 'Collapsed'
    $UI.BakimIlerlemeAlani.Visibility = 'Collapsed'
    $UI.BakimOnizlemeBant.Visibility = 'Visible'
    $UI.BakimOnizlemeMetni.Text = 'Uygulama güncellemeleri ve geçici dosyalar taranıyor…'
    [void](Start-Is -Baslik 'Bakım önizlemesi' -Kod {
        $sonuc = [pscustomobject]@{Uygulamalar=@(); UygulamaNotu=$null; Temizlik=$null; TemizlikNotu=$null}
        if (Test-Winget) {
            try { $sonuc.Uygulamalar = @(Get-UygulamaGuncellemeleri) }
            catch { $sonuc.UygulamaNotu = 'Uygulama güncellemeleri denetlenemedi.' }
        } else { $sonuc.UygulamaNotu = 'Uygulama Yükleyicisi (winget) bulunamadı.' }
        try { $sonuc.Temizlik = Find-TemizlikKategorileri }
        catch { $sonuc.TemizlikNotu = 'Geçici dosyalar denetlenemedi.' }
        $Sync.Sonuc = $sonuc
    } -Bitince { Show-BakimOnizleme $Sync.Sonuc })
}

function Start-BakimOnizlemeUygula {
    if ($script:Is -or $script:FarkliHesap -or -not $script:BakimOnizleme) { return }
    $secim = @{
        Uygulamalar = @(if ($UI.OnizlemeUygulamaSec.IsChecked) { $script:BakimOnizleme.Uygulamalar })
        Temizlik = @(if ($UI.OnizlemeTemizlikSec.IsChecked) { Get-OnizlemeTemizligi })
    }
    if (-not ($secim.Uygulamalar.Count -or $secim.Temizlik.Count)) { return }
    $onay = @(
        if ($secim.Uygulamalar.Count) { "Tarama listesindeki $($secim.Uygulamalar.Count) uygulama güncellenecek." }
        if ($secim.Temizlik.Count) { "Geçici dosyalar ve önbellekler kalıcı olarak silinecek: $(($secim.Temizlik | ForEach-Object Ad) -join ', ')." }
        'Değişen öğeler atlanacak. Devam edilsin mi?'
    ) -join "`n"
    if (-not (Confirm-Kutu -Tehlikeli:($secim.Temizlik.Count -gt 0) $onay)) { return }
    Reset-BakimOnizleme
    if ($secim.Uygulamalar.Count) {
        $script:UygulamaTablosu = $null
        $UI.UygulamaGrid.ItemsSource = $null
        $UI.UygulamaOzet.Text = 'Güncel liste için Tara düğmesine basın.'
    }
    if ($secim.Temizlik.Count) {
        $UI.TemizlikGrid.ItemsSource = $null
        $UI.TemizlikOzet.Text = 'Güncel durum için yeniden tarayın.'
        Update-TemizlikSecim
    }
    $UI.BakimOnizlemeBant.Visibility = 'Visible'
    $UI.BakimOnizlemeMetni.Text = 'Seçilen işlemler uygulanıyor…'
    [void](Start-Is -Baslik 'Bakım önizlemesi uygulanıyor' -Parametre $secim -Kod {
        $rapor = @()
        $atlananlar = New-Object 'System.Collections.Generic.List[object]'
        if ($P.Uygulamalar.Count) {
            $guncellenen = 0
            $guncelListe = @()
            $taramaNedeni = $null
            if (-not (Test-Winget)) { $taramaNedeni = 'Uygulama Yükleyicisi (winget) bulunamadı.' }
            else {
                try { $guncelListe = @(Get-UygulamaGuncellemeleri) }
                catch { $taramaNedeni = 'Güncelleme yeniden doğrulanamadı.' }
            }
            foreach ($aday in $P.Uygulamalar) {
                if ($taramaNedeni) { Add-AtlananKayit $atlananlar $aday.Ad $taramaNedeni; continue }
                $eslesen = $guncelListe | Where-Object {
                    $_.Id -eq $aday.Id -and $_.Kurulu -eq $aday.Kurulu -and $_.Yeni -eq $aday.Yeni -and $_.Kaynak -eq $aday.Kaynak
                } | Select-Object -First 1
                if (-not $eslesen) { Add-AtlananKayit $atlananlar $aday.Ad 'Taramadaki güncelleme artık geçerli değil.'; continue }
                try {
                    if (Update-Uygulama -Id $eslesen.Id -Ad $eslesen.Ad) { $guncellenen++ }
                    else { Add-AtlananKayit $atlananlar $aday.Ad 'Güncelleme tamamlanamadı. Ayrıntılar işlem kaydında.' }
                } catch {
                    Add-AtlananKayit $atlananlar $aday.Ad (Get-AtlamaNedeni $_ 'Güncelleme tamamlanamadı.')
                }
            }
            $rapor += "$guncellenen / $($P.Uygulamalar.Count) uygulama güncellemesi tamamlandı."
        }
        if ($P.Temizlik.Count) {
            try {
                $r = Remove-TemizlikKategorileri -Kodlar @($P.Temizlik | ForEach-Object Kod)
                $rapor += "$(Format-Boyut $r.Bayt) yer açıldı ($($r.Silinen) dosya silindi, $($r.Atlanan) dosya kullanımda olduğu için atlandı)."
                foreach ($oge in $r.Atlananlar) { Add-AtlananKayit $atlananlar $oge.Oge $oge.Neden }
            } catch { $rapor += 'Temizlik tamamlanamadı. Kalan dosyalar için yeniden tarayın.' }
        }
        $Sync.Sonuc = [pscustomobject]@{ Metin=($rapor -join "`n"); Atlananlar=$atlananlar.ToArray() }
    } -Bitince {
        $UI.BakimOnizlemeMetni.Text = $Sync.Sonuc.Metin
        Set-AtlananAyrintilari $UI.OnizlemeAtlananBolum $UI.OnizlemeAtlananMetni $Sync.Sonuc.Atlananlar
    })
}

$UI.BtnBakimTara.Add_Click({ Invoke-Guvenli { Start-BakimOnizleme } })
$UI.BtnOnizlemeUygula.Add_Click({ Invoke-Guvenli { Start-BakimOnizlemeUygula } })
$UI.OnizlemeUygulamaSec.Add_Checked({ Update-BakimOnizlemeSecim })
$UI.OnizlemeUygulamaSec.Add_Unchecked({ Update-BakimOnizlemeSecim })
$UI.OnizlemeTemizlikSec.Add_Checked({ Update-BakimOnizlemeSecim })
$UI.OnizlemeTemizlikSec.Add_Unchecked({ Update-BakimOnizlemeSecim })
$UI.BtnOnizlemeUygulamaDetay.Add_Click({ Invoke-Guvenli {
    if ($script:Is -or -not $script:BakimOnizleme) { return }
    $Sync.Denetlenemedi = $false; $Sync.WingetYok = $false
    Set-UygulamaTablosu $script:BakimOnizleme.Uygulamalar $script:BakimOnizlemeZamani
    $UI.SayfaUygulama.SelectedIndex = 0
    $UI.MenuUygulama.IsChecked = $true
} })
$UI.BtnOnizlemeTemizlikDetay.Add_Click({ Invoke-Guvenli {
    if ($script:Is -or $script:FarkliHesap -or -not $script:BakimOnizleme) { return }
    Set-TemizlikTablosu $script:BakimOnizleme.Temizlik
    $UI.MenuArac.IsChecked = $true
    $UI.AracSekmeTemizlik.IsSelected = $true
} })
