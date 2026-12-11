#Requires -Version 5.1
# Isolated WPF integration tests. No maintenance, restart or file deletion is executed.
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$program = Join-Path $kok 'Program'
Import-Module (Join-Path $program 'Motor\UptodayMotoru.psm1') -Force -DisableNameChecking
& (Get-Module UptodayMotoru) { $script:UptodayLanguage = 'tr' }
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
[xml]$xaml = [IO.File]::ReadAllText((Join-Path $program 'Arayuz\AnaPencere.xaml'),[Text.Encoding]::UTF8)
$Pencere = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$UI = @{}
foreach ($node in $xaml.SelectNodes('//*')) {
    $name = $node.GetAttribute('Name','http://schemas.microsoft.com/winfx/2006/xaml')
    if ($name) { $control = $Pencere.FindName($name); if ($control) { $UI[$name] = $control } }
}
$uiScripts = Get-ChildItem -LiteralPath (Join-Path $program 'Arayuz') -Filter '*.ps1' -File
$asts = foreach ($file in $uiScripts) {
    $tokens=$null; $errors=$null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$errors)
    if ($errors.Count) { throw "UI parser failed: $($file.Name)" }
    $ast
}
$functions = 'Set-SurucuUreticisi','Set-SurucuTablosu','Start-SurucuKurulumu','Get-Firca','Get-GuvenliPencereKonumu','Set-YuvarlakPencere','Invoke-GecisAnimasyonu','New-UptodayDialog','New-Metin','New-Ikon','Update-GenelBakis','Set-GuncellemeGecmisPaneli','Show-GuncellemeGecmisAyrintisi','Start-GuncellemeGecmisi','Show-MesajNesnesi','Show-Sayfa','Test-AyarDegisti','Confirm-AyarKaydi','Update-GecerliSayfa','Set-UygulamaTablosu','Complete-UygulamaTarama','Start-UygulamaTarama','Start-SeciliGuncelleme','Get-UygulamaTekrarSatirlari','Update-UygulamaTekrar','Select-UygulamaTekrar','Set-Mesgul','Update-TemizlikSecim','Set-TemizlikKategoriSecimi','Set-TemizlikTablosu','Start-TemizlikTarama','Start-SeciliTemizlik','Get-TemizlikOnayMetni','Set-AtlananAyrintilari','Get-UptodayUiStatus','Start-SaglikTaramasi','Start-TumKaynaklar','Start-TumGuncellemeler','Get-TopluSonucMetni'
foreach ($name in $functions) {
    $definition = $asts | ForEach-Object { $_.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true) } | Where-Object { $_ } | Select-Object -First 1
    if (-not $definition) { throw "Function missing: $name" }
    . ([scriptblock]::Create($definition.Extent.Text))
}
foreach ($name in '$script:Fircalar','$script:Sayfalar','$script:IslemDugmeleri','$script:SayfaMenusu','$script:UptodayUiTextEnglish') {
    $assignment = $asts | ForEach-Object { $_.Find({param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq $name},$true) } | Where-Object { $_ } | Select-Object -First 1
    if (-not $assignment) { throw "Assignment missing: $name" }
    . ([scriptblock]::Create($assignment.Extent.Text))
}
# Replace only actions that would access or change the host.
function Start-SistemOzeti {}
function Send-DonanimGeriBildirimi {}
function Start-BaslangicTarama {}
function Update-AyarSayfasi {}
function Update-RaporListesi {}
function Get-GuncellemeGecmisi { param([switch]$KullaniciKayitlariniGizle) $gecmis }
function Invoke-SessizGuncellemeTaramasi {
    param($RaporKlasoru,[switch]$SonucDondur)
    if (-not $SonucDondur -or $RaporKlasoru -notlike '*\Uptoday\GuncellemeTaramasi') { throw 'Invalid history target' }
    $script:ScanCount++
    return $true
}
function Show-RaporIcinde { param($Yol) $script:TestAcilanRapor = $Yol }
function Get-BakimAyarlari { [pscustomobject]@{RaporuOtomatikAc=$false} }
function Show-Kutu { param($Metin,$Ikon) $script:TestKutular += @($Metin) }
function Confirm-Kutu { param($Metin, [switch]$Tehlikeli) $script:TestOnayMetni = $Metin; return [bool]$script:TestConfirm }
function Restart-Bilgisayar { throw 'Unexpected restart request.' }
function Invoke-Guvenli { param([scriptblock]$Blok) & $Blok }
$Sync = @{Sonuc=$null;Denetlenemedi=$false}
$script:TestConfirm=$false; $script:TestRemoval=0; $script:TestRefresh=0
function Start-Is {
    param($Baslik,[scriptblock]$Kod,$Parametre,[scriptblock]$Bitince,[string]$YoneticiIslemi,[scriptblock]$IptalOlunca)
    $script:TestYoneticiIslem=$YoneticiIslemi; $script:TestIsParametre=$Parametre
    $P=$Parametre; $Sync.Sonuc=$null; $Sync.Hata=$null
    switch ($YoneticiIslemi) {
        'SurucuKur' {
            $Sync.Sonuc = [pscustomobject]@{ Kurulum=(Install-IstegeBagliSuruculer -Secilenler $P); Tarama=$null }
        }
        'BaslangicDegistir' {
            $Sync.Sonuc = Invoke-BaslangicDegisikligi $P.Kayitlar $P.Acik
        }
        default { if ($Kod) { & $Kod } }
    }
    if ($Bitince) { & $Bitince }
    return $true
}
$script:TestScanCount = 0
$script:TestInventory = $null
function Get-DonanimAyrintilari { $script:TestScanCount++; [pscustomobject]@{Baslik='CPU';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='Test CPU';Bilgi='8 cores'})} }
function Save-DonanimKaydi($Liste) { $script:TestInventory = [pscustomobject]@{Tarih=(Get-Date).ToString('o');Liste=$Liste}; $script:TestInventory }
function Get-DonanimKaydi { $script:TestInventory }
function Find-ProgramKalinti($Aranan) { [pscustomobject]@{Tur='İnceleme adayı';Ad=$Aranan;Bilgi='Test';Konum='Test:\Leftover'} }
$script:TestCleanCount=0
function Find-TemizlikKategorileri { param([switch]$SadeceGecici) if (-not $SadeceGecici) { throw 'Unexpected cleanup scope' }; [pscustomobject]@{Kategoriler=@([pscustomobject]@{Kod='KullaniciTemp';Ad='Test temp';Otomatik=$true;Aciklama='Test';Bayt=1MB;Boyut='1,0 MB';Sayi=1;Durum=$null},[pscustomobject]@{Kod='WindowsTemp';Ad='Windows temp';Aciklama='Test';Bayt=2GB;Boyut='2,0 GB';Sayi=9;Durum=$null});Kismi=$false} }
function Remove-TemizlikKategorileri([string[]]$Kodlar) { $script:TestCleanCount++; $script:TestCleanCodes=$Kodlar; [pscustomobject]@{Silinen=1;Atlanan=1;Bayt=1MB;Sonuclar=@([pscustomobject]@{Kod='KullaniciTemp';Ad='Test temp';Bayt=1MB;Sayi=1;Atlanan=1;Durum=$null;YenidenDenenebilir=$true;Atlananlar=@([pscustomobject]@{Oge='fixture.tmp';Neden='Erişim izni yok.'})});Atlananlar=@()} }
$script:TestPreviewUpdates = 0
$script:TestPreviewVersion = '2'
function Test-Winget { $true }
function Get-UygulamaTaramaSonucu { $script:TestUygulamaTaramasi }
function Invoke-SeciliUygulamaGuncellemeleri($Secilenler) {
    $script:TestUygulamaKurulumlari++
    foreach ($aday in $Secilenler) {
        $basarili = $aday.Id -eq 'test.success'
        [pscustomobject]@{
            Id=$aday.Id; Ad=$aday.Ad; Kurulu=$aday.Kurulu; Yeni=$aday.Yeni; Kaynak=$aday.Kaynak
            Durum=if($basarili){'Güncellendi'}else{'Başarısız'}
            Neden=if($basarili){'Kurulum tamamlandı.'}else{'Bağlantı kesildi.'}
            YenidenDenenebilir=-not $basarili
        }
    }
}
function Get-UygulamaGuncellemeleri { [pscustomobject]@{Id='test.preview';Ad='Preview fixture';Kurulu='1';Yeni=$script:TestPreviewVersion;Kaynak='winget';Tur='Other'} }
function Update-Uygulama($Id,$Ad) { if ($Id -ne 'test.preview') { throw 'Unexpected update requested.' }; $script:TestPreviewUpdates++; $true }
function Remove-BaslangicKalintisi { param($Kalinti) if ($Kalinti.Ad -ne 'Orphan.lnk' -or $Kalinti.Konum -ne 'Test:\Approval') { throw 'Unexpected removal target.' }; $script:TestRemoval++; return $true }
function Remove-BaslangicKalintilari { $script:TestBulkRemoval++; [pscustomobject]@{ Kaldirilan = 1; Hatalar = @() } }
function Start-BaslangicTarama { $script:TestRefresh++ }
$script:Is = $null; $script:FarkliHesap = $null; $script:SonOzetZamani = Get-Date
# Attach production navigation event handlers, not destructive operation handlers.
$source = Get-Content -LiteralPath $uiScripts.FullName -Encoding UTF8
foreach ($line in $source | Where-Object { $_ -match '^\$UI\.Menu(Genel|Bakim|Uygulama|Baslangic|Arac|Donanim|Rapor|Ayar)\.Add_Checked\(' }) {
    . ([scriptblock]::Create($line))
}
foreach ($line in $source | Where-Object { $_ -match '^\$UI\.(BtnTumunuTara|BtnKaynakTara|BtnTumunuGuncelle|BtnKaynakGuncelle|BtnGecmisiAc|BtnSaglikTara|BtnBaslangicKalintiSil|BtnBaslangicKalintiTumu|BtnDonanimAc|BtnBakimRaporlar|BtnTemizlikTara|BtnTemizlikTum|BtnUygulamaTekrar|BtnTemizlikTekrar|BtnTemizlikSecimYok|BtnTemizlikUygula|BtnUygulamaTara|BtnUygulamaGuncelle)\.Add_Click\(' -or $_ -match '^\$UI\.(KalintiBaslangicGrid|TemizlikGrid)\.Add_SelectionChanged\(' }) { . ([scriptblock]::Create($line)) }
function Assert-Test($condition,[string]$message) { if (-not $condition) { throw $message } }
try {
    Assert-Test (-not $UI.MenuBakim -and -not $UI.MenuBaslangic -and -not $UI.PuanMetin -and -not $UI.GereksizGrid -and -not $UI.DiskKlasorGrid -and -not $UI.AramaGrid) 'Retired tools are still present.'
    $menu = @($UI.MenuGenel.Parent.Children | Where-Object { $_ -is [System.Windows.Controls.RadioButton] } | ForEach-Object Name)
    Assert-Test (($menu -join ',') -eq 'MenuGenel,MenuUygulama,MenuArac,MenuRapor,MenuAyar' -and ($menu -join ',') -eq ($script:SayfaMenusu -join ',')) 'Incorrect menu or shortcuts'
    $UI.BtnGecmisiAc.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.MenuRapor.IsChecked -and $UI.SekmeGecmis.IsSelected) 'History shortcut failed'
    $UI.MenuGenel.IsChecked = $true
    Assert-Test ($UI.SayfaGenel.Visibility -eq 'Visible' -and $UI.SayfaRapor.Visibility -eq 'Collapsed') 'Menu did not return from a sub page.'
    $ozet = @(foreach ($ad in 'Windows Update','Microsoft Store','Sürücüler','Kurulu programlar') {
        [pscustomobject]@{ Ad=$ad; Tarih='10.12.2026 11:30'; Durum='Doğrulanamadı'; SonBasarili='10.12.2026 10:00'; Kurulum='—' }
    })
    $paket = [pscustomobject]@{ Ad='Test paketi'; Durum='Atlandı'; Neden='Paket sabitlendi'; Surum='1.0 → Hedef 2.0' }
    $islem = [pscustomobject]@{
        Anahtar='store'; Etiket='10.12.2026 11:30 · Microsoft Store'; Islem='Arka plan kurulumu'
        Durum='Tamamlandı'; Kurulan=0; Atlanan=1; Paketler=@($paket); YenidenBaslat=$true; SonrakiDeneme='10.12.2026 11:45'
    }
    $oncekiIslem = [pscustomobject]@{ Anahtar='win'; Etiket='10.12.2026 10:30 · Windows Update'; Islem='Tarama'; Durum='Doğrulanamadı'; Neden='Ağ yok'; Paketler=@() }
    $gecmis = [pscustomobject]@{ Kaynaklar=$ozet; Gecmis=@($islem,$oncekiIslem); YenidenBaslat='Gerekli'; Okunamayan=1 }
    $script:ScanCount = 0
    foreach ($button in $UI.BtnTumunuTara,$UI.BtnKaynakTara) {
        $button.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    }
    Assert-Test ($script:ScanCount -eq 2 -and -not $script:TestYoneticiIslem) 'Manual checks must use the read-only scan'
    function Invoke-TumGuncellemeler {
        $script:InstallCount++
        [pscustomobject]@{Gecmis=$gecmis; Secilen=1; Olaylar=@($islem); Uyarilar=@('Son tarama tamamlanamadı.')}
    }
    $script:InstallCount = 0
    foreach ($btn in $UI.BtnTumunuGuncelle,$UI.BtnKaynakGuncelle) {
        $script:TestConfirm = $false
        $btn.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        $script:TestConfirm = $true
        $btn.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    }
    $script:TestConfirm = $false
    Assert-Test ($script:InstallCount -eq 2 -and $UI.TopluSonuc.Text -match 'Paket sabitlendi' -and $UI.TopluSonuc.Text -match 'Son tarama tamamlanamadı') 'Update All consent or result missing'
    Set-Mesgul $true
    Assert-Test (-not $UI.BtnTumunuGuncelle.IsEnabled -and -not $UI.BtnKaynakGuncelle.IsEnabled) 'Concurrent installation allowed'
    Assert-Test (-not $UI.BtnTumunuTara.IsEnabled -and -not $UI.BtnKaynakTara.IsEnabled) 'Concurrent scan allowed'
    Set-Mesgul $false
    Assert-Test ($UI.GuncellemeKaynakGrid.Items.Count -eq 4 -and $UI.GuncellemeYenidenBaslat.Text -match 'gerekiyor' -and
        $UI.GuncellemeKayitUyarisi.Visibility -eq 'Visible' -and $UI.GuncellemePaketGrid.Items.Count -eq 1 -and
        $UI.GuncellemePaketGrid.Items[0].Neden -eq 'Paket sabitlendi' -and $UI.GuncellemeGecmisNeden.Text -match '11:45') 'Update overview missed sources, restart, or the package reason.'
    $basariliTaramaSutunu = $UI.GuncellemeKaynakGrid.Columns | Where-Object Header -eq 'Son başarılı tarama'
    Assert-Test ($basariliTaramaSutunu.Binding.Path.Path -eq 'SonBasarili' -and
        $UI.GuncellemeKaynakGrid.Items[0].SonBasarili -eq '10.12.2026 10:00') 'The update overview missed the last successful scan.'
    $UI.GuncellemeGecmisSecim.SelectedIndex = 1
    Show-GuncellemeGecmisAyrintisi
    Assert-Test ($UI.GuncellemeGecmisNeden.Text -eq 'Ağ yok' -and $UI.GuncellemePaketGrid.Visibility -eq 'Collapsed') 'Empty or failed update event did not retain its reason.'
    Set-GuncellemeGecmisPaneli $gecmis
    Assert-Test ($UI.GuncellemeGecmisSecim.SelectedItem.Anahtar -eq 'win') 'Refreshing history lost the selected event.'
    Set-GuncellemeGecmisPaneli ([pscustomobject]@{ Kaynaklar=$ozet; Gecmis=@(); YenidenBaslat='Doğrulanamadı' })
    Assert-Test (-not $UI.GuncellemeGecmisSecim.IsEnabled -and $UI.GuncellemeYenidenBaslat.Text -match 'doğrulanamadı') 'Empty or unknown reboot state was not handled.'
    try {
        & (Get-Module UptodayMotoru) { $script:UptodayLanguage = 'en' }
        Set-GuncellemeGecmisPaneli $gecmis
        Assert-Test ($UI.GuncellemeKaynakGrid.Items[2].Ad -eq 'Drivers' -and $UI.GuncellemeYenidenBaslat.Text -match 'required' -and
            $UI.GuncellemePaketGrid.Items[0].Durum -eq 'Skipped' -and $UI.GuncellemePaketGrid.Items[0].Surum -eq '1.0 → Target 2.0') 'English update history projection failed.'
        Assert-Test ($paket.Durum -eq 'Atlandı' -and $islem.Islem -eq 'Arka plan kurulumu' -and $ozet[2].Ad -eq 'Sürücüler') 'Localizing the history changed the underlying data.'
        Assert-Test ((Get-UptodayUiStatus 'Ağ bağlantısı yok. (0x8A150109)') -eq 'No network connection. (0x8A150109)') 'The localized update reason lost its error code.'
    } finally {
        & (Get-Module UptodayMotoru) { $script:UptodayLanguage = 'tr' }
    }
    $workArea = [System.Windows.Rect]::new(0,0,1280,720)
    $placement = Get-GuvenliPencereKonumu @{Left=900;Top=600;Width=1100;Height=700;Maximized=$true} $workArea 960 600
    Assert-Test ($placement.Left -eq 180 -and $placement.Top -eq 20 -and $placement.Maximized) 'Saved window was not clamped to usable area.'
    Assert-Test (-not (Get-GuvenliPencereKonumu @{Left='NaN';Top=0;Width=1100;Height=700} $workArea 960 600)) 'Invalid window placement accepted.'
    Assert-Test ($UI.AyarGeriBildirim.Template -ne $null -and $UI.AyarDil.Template -ne $null) 'Modern control templates missing.'
    $UI.AyarGeriBildirim.ApplyTemplate() | Out-Null
    $UI.AyarGeriBildirim.IsChecked=$true
    Assert-Test ($UI.AyarGeriBildirim.Template.FindName('Isaret',$UI.AyarGeriBildirim).Visibility -eq 'Visible') 'Checkbox checked state is not shown.'
    $UI.AyarGeriBildirim.IsChecked=$false
    Assert-Test ($UI.AyarGeriBildirim.Template.FindName('Isaret',$UI.AyarGeriBildirim).Visibility -eq 'Collapsed') 'Checkbox unchecked state is not shown.'
    $disk = [System.Windows.Controls.ProgressBar]::new()
    $disk.Style = $Pencere.FindResource('DiskCubugu')
    $disk.Value=40
    $disk.Measure([System.Windows.Size]::new(200,10))
    $disk.Arrange([System.Windows.Rect]::new(0,0,200,10))
    $disk.UpdateLayout()
    Assert-Test ([math]::Abs($disk.Template.FindName('PART_Indicator',$disk).ActualWidth - 80) -lt 2) 'Rounded disk bar does not reflect usage.'
    Assert-Test ($Pencere.FontSize -eq 14 -and $UI.MenuGenel.FontSize -eq 15 -and $UI.SayfaBaslik.FontSize -eq 22) 'Global typography scale incorrect.'
    Assert-Test ((New-Metin 'Typography test').FontSize -eq 14 -and (New-Metin 'Typography test' '#1A1A1A' 11).FontSize -eq 13) 'Dynamic text scale incorrect.'
    Assert-Test ($UI.TemizlikGrid.FontSize -eq 14 -and $UI.TemizlikGrid.RowHeight -eq 30) 'Table typography scale incorrect.'
    $dialog = New-UptodayDialog 'Normal confirmation' 'Question' -Onay
    Assert-Test ($dialog.Yes.IsDefault -and -not $dialog.No.IsDefault -and $dialog.No.IsCancel) 'Normal confirmation default is incorrect.'
    $dialog = New-UptodayDialog 'Test confirmation' 'Warning' -Onay -Tehlikeli
    Assert-Test ($dialog.Window.FontSize -eq 15) 'Dialog typography scale incorrect.'
    Assert-Test ($dialog.No.IsDefault -and $dialog.No.IsCancel -and -not $dialog.Yes.IsDefault) 'Dangerous confirmation default is unsafe.'
    Assert-Test ($dialog.Message.Text -eq 'Test confirmation' -and $dialog.Window.Content.Children.Count -eq 2) 'Styled dialog content did not load.'
    $dialog.Window.Add_Loaded({ param($sender,$eventArgs) $sender.DialogResult = $false })
    Assert-Test ($dialog.Window.ShowDialog() -eq $false) 'Cancelled dialog returned approval.'
    $dialog = New-UptodayDialog 'Test information'
    Assert-Test ($dialog.Yes.IsDefault -and $dialog.Yes.IsCancel -and -not $dialog.No) 'Information dialog default is incorrect.'
    $dialog.Window.Add_Loaded({ param($sender,$eventArgs) $sender.Content.Children[0].Children[0].RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent)) })
    Assert-Test ($dialog.Window.ShowDialog() -eq $true) 'Dialog OK action did not close.'
    foreach ($page in $script:Sayfalar.Keys) {
        if ($UI["Menu$page"]) { $UI["Menu$page"].IsChecked = $true } else { Show-AltSayfa $page }   # Donanım ve Raporlar menüde yok
        if ($page -eq 'Genel') { Show-Sayfa $page }
        Assert-Test ($UI[$script:Sayfalar[$page][0]].Visibility -eq 'Visible') "Page navigation failed: $page"
        foreach ($other in $script:Sayfalar.Keys | Where-Object { $_ -ne $page }) {
            Assert-Test ($UI[$script:Sayfalar[$other][0]].Visibility -eq 'Collapsed') "Other page visible: $other"
        }
        $Pencere.Content.Measure([System.Windows.Size]::new(960,600))
        $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,960,600))
        $Pencere.Content.UpdateLayout()
        $UI.IsKutusu.Visibility = 'Visible'
        $UI.DurumMetni.Text = 'Long operation status: updating Windows and checking system components'
        foreach ($size in @(@{W=910;H=480;MinBar=250},@{W=960;H=540;MinBar=280},@{W=1180;H=760;MinBar=350},@{W=1280;H=720;MinBar=400},@{W=1440;H=900;MinBar=500},@{W=1536;H=864;MinBar=550},@{W=1920;H=1080;MinBar=750})) {
            $Pencere.Content.Measure([System.Windows.Size]::new($size.W,$size.H))
            $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,$size.W,$size.H))
            $Pencere.Content.UpdateLayout()
            $origin = [System.Windows.Point]::new(0,0)
            $titleRight = $UI.SayfaBaslikAlani.TranslatePoint($origin,$UI.UstBant).X + $UI.SayfaBaslikAlani.ActualWidth
            $jobLeft = $UI.IsKutusu.TranslatePoint($origin,$UI.UstBant).X
            $jobRight = $jobLeft + $UI.IsKutusu.ActualWidth
            $windowLeft = $UI.BtnPencereKucult.TranslatePoint($origin,$UI.UstBant).X
            Assert-Test ($titleRight -le $jobLeft -and $jobRight -le $windowLeft) "Header overlap: $page at $($size.W)"
            Assert-Test ($UI.DurumIlerleme.ActualWidth -ge $size.MinBar -and $UI.SayfaBaslik.ActualWidth -gt 100) "Header progress or title too narrow: $page at $($size.W), bar=$($UI.DurumIlerleme.ActualWidth)"
        }
        $UI.IsKutusu.Visibility = 'Collapsed'
        $UI.DurumMetni.Text = ''
        $Pencere.Content.UpdateLayout()
        Assert-Test ([System.Windows.Controls.Grid]::GetColumnSpan($UI.SayfaBaslikAlani) -eq 2) 'Idle header did not reclaim progress space.'
    }
    Show-Sayfa 'Ayar'
    function Save-Secenekler { $script:TestAyarKaydi++ }
    $script:TestAyarKaydi = 0; $script:TestConfirm = $true
    $UI.AyarGeriBildirim.IsChecked = $true
    Show-Sayfa 'Arac'
    Assert-Test ($script:TestAyarKaydi -eq 1 -and $UI.SayfaArac.Visibility -eq 'Visible') 'Unsaved settings were discarded without asking.'
    $script:TestConfirm = $false
    Show-Sayfa 'Arac'
    Assert-Test ($UI.SayfaUygulama.Items.Count -eq 3 -and $UI.SekmeKaynaklar.IsSelected) 'Incorrect updates layout'
    foreach ($test in @(
        @{Sayfa='Arac';Tab=$null;Grid='TemizlikGrid'}
    )) {
        Show-Sayfa $test.Sayfa
        if ($test.Tab) { $UI[$test.Tab].IsSelected=$true }
        $Pencere.Content.Measure([System.Windows.Size]::new(960,600))
        $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,960,600))
        $Pencere.Content.UpdateLayout()
        Assert-Test ($UI[$test.Grid].Visibility -eq 'Visible' -and $UI[$test.Grid].ActualHeight -gt 60) "Tools table collapsed or too small: $($test.Grid)"
        $Pencere.Content.Measure([System.Windows.Size]::new(910,480))
        $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,910,480))
        $Pencere.Content.UpdateLayout()
        Assert-Test ($UI[$test.Grid].ActualHeight -gt 60) "Compact tools table too small: $($test.Grid)"
    }
    Show-Sayfa 'Genel'
    $o=[pscustomobject]@{
        Puan=100;Oneriler=@();SonBakim=[pscustomobject]@{Tarih=(Get-Date).ToString('o');Hata=0;Uyari=0;BekleyenSayisi=0;Rapor=$null};
        Isletim='Windows';Derleme='1234';Model='Test PC';Islemci='Test CPU';IslemciYuku=37;CokmeSayisi=0;RamGB=16;RamKullanim=30;EkranKartlari=@('Test GPU');AcikGun=0;AcikSaat=1;Bilgisayar='TEST';Kullanici='TEST';
        DefenderAcik=$true;DefenderModu='Normal';DefenderImzaGun=0;YenidenBaslat=$false;Haftalik=[pscustomobject]@{Kurulu=$false};
        Diskler=@([pscustomobject]@{Harf='C:';Etiket='Test';BosGB=100;ToplamGB=200;DoluYuzde=50});FizikselDisk=@([pscustomobject]@{Ad='Test SSD';Saglik='Healthy';Sicaklik=40;Asinma=0})
    }
    Update-GenelBakis $o
    Assert-Test ($UI.BilgiIslemci.Text -match '%37' -and $UI.BilgiBellek.Text -match '%30') 'CPU and RAM readings missing.'
    $o | Add-Member -NotePropertyName OlcumZamani -NotePropertyValue ([datetime]::new(2026,1,2,9,3,0))
    Update-GenelBakis $o
    Assert-Test ($UI.OzetZamani.Text -eq 'Son ölçüm: 02.01.2026 09:03') 'The overview showed the current time instead of the measurement time.'
    $snapshotFolder = Join-Path ([IO.Path]::GetTempPath()) ('UptodayOverviewUI-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($snapshotFolder)
    $snapshotFile = Join-Path $snapshotFolder 'SistemOzeti.json'
    try {
        function Get-KayitliSistemOzeti([switch]$Yenile) {
            & (Get-Module UptodayMotoru) {
                param($dir,$fixture,$refresh)
                function Get-UptodayUserHistoryFolder([switch]$Olustur) { $dir }
                function Get-SonBakimDurumu { $fixture.SonBakim }
                function Get-HaftalikBakim { $fixture.Haftalik }
                function Get-SistemOzeti([switch]$Tarama) {
                    $reading = $fixture | Select-Object -Property * -ExcludeProperty OlcumZamani
                    $reading.Islemci = if ($Tarama) { 'Updated CPU reading' } else { 'Initial CPU reading' }
                    $reading
                }
                Get-KayitliSistemOzeti -Yenile:$refresh
            } $snapshotFolder $o ([bool]$Yenile)
        }
        Update-GenelBakis (Get-KayitliSistemOzeti)
        $first = Get-Content -LiteralPath $snapshotFile -Raw -Encoding UTF8
        Assert-Test ($UI.BilgiIslemci.Text -like 'Initial CPU reading*' -and ($first | ConvertFrom-Json).Ozet.Islemci -eq 'Initial CPU reading') 'First overview measurement was not displayed and saved.'
        Update-GenelBakis (Get-KayitliSistemOzeti)
        Assert-Test ($UI.BilgiIslemci.Text -like 'Initial CPU reading*' -and (Get-Content -LiteralPath $snapshotFile -Raw -Encoding UTF8) -ceq $first) 'Reopening the overview changed the saved measurement.'
        Assert-Test ($UI.BtnSaglikTara.Content -eq 'Yeniden tara') 'The overview did not offer to rescan.'
        $UI.BtnSaglikTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
        $saved = Get-Content -LiteralPath $snapshotFile -Raw -Encoding UTF8 | ConvertFrom-Json
        Assert-Test ($UI.BilgiIslemci.Text -like 'Updated CPU reading*' -and $saved.Ozet.Islemci -eq 'Updated CPU reading') 'The rescan button did not display and save the new measurement.'
        Write-Host 'WPF overview: first reading saved and displayed, cached reading restored, and Rescan updated the saved result.'
    } finally {
        Remove-Item Function:\Get-KayitliSistemOzeti -ErrorAction SilentlyContinue
        [IO.File]::Delete($snapshotFile)
        [IO.Directory]::Delete($snapshotFolder)
    }
    $o.Oneriler = @([pscustomobject]@{Oncelik=10;Neden='critical'},[pscustomobject]@{Oncelik=90;Neden='minor'})
    Update-GenelBakis $o
    Assert-Test ($UI.OnemliUyari.Text -eq 'critical') 'Unexpected overview alerts'
    $o.IslemciYuku=$null
    Update-GenelBakis $o
    Assert-Test ($UI.BilgiIslemci.Text -match 'doğrulanamadı') 'Missing processor reading treated as healthy.'
    $Sync.Denetlenemedi=$false; Set-UygulamaTablosu @()
    Assert-Test ($UI.UygulamaGrid.Items.Count -eq 0) 'Empty update list not empty.'
    Set-UygulamaTablosu @([pscustomobject]@{Id='test.id';Ad='Test';Kurulu='1';Yeni='2';Tur='Temel'})
    Assert-Test ($UI.UygulamaGrid.Items.Count -eq 1 -and $UI.UygulamaOzet.Text -notmatch '\b0\b') 'Update list or summary failed.'

    $script:TestUygulamaTaramasi = [pscustomobject]@{Durum='Tamam';Liste=@([pscustomobject]@{Id='test.id';Ad='Test';Kurulu='1';Yeni='2';Tur='Temel'})}
    $UI.BtnUygulamaTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    $ilkTarama = $script:SonUygulamaTaramaTarihi
    $ilkTablo = $script:UygulamaTablosu
    Assert-Test ($ilkTarama -and $UI.UygulamaOzet.Text -match 'Son başarılı tarama') 'Successful scan timestamp missing.'
    $script:TestUygulamaTaramasi = [pscustomobject]@{Durum='Baglanti';Liste=@()}
    $UI.BtnUygulamaTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.UygulamaGrid.Items.Count -eq 1 -and [object]::ReferenceEquals($ilkTablo,$script:UygulamaTablosu) -and
        $script:SonUygulamaTaramaTarihi -eq $ilkTarama -and -not $Sync.Hata -and
        $UI.UygulamaOzet.Text -match 'İnternet bağlantınızı.*Son başarılı tarama') 'Offline scan did not retain the last successful results.'
    $script:SonUygulamaTaramaTarihi = (Get-Date).AddDays(-3)
    Set-UygulamaTablosu @([pscustomobject]@{Id='bakim.id';Ad='Bakim';Kurulu='1';Yeni='2';Tur='Diğer'})
    Assert-Test ($script:SonUygulamaTaramaTarihi -gt (Get-Date).AddMinutes(-1)) 'Maintenance update list kept an older scan date.'
    $script:TestUygulamaTaramasi = [pscustomobject]@{Durum='Tamam';Liste=@()}
    $UI.BtnUygulamaTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.UygulamaGrid.Items.Count -eq 0 -and $UI.UygulamaOzet.Text -match 'yeni sürüm bulunmadı') 'Successful rescan did not replace old results.'

    # Suruculer sekmesi: liste hicbir sureyi kendiliginden secmez; secimsiz kurulum istenmez; uretici dugmesi yalnizca adres varsa gorunur
    $okApp = [pscustomobject]@{Id='test.success';Ad='Success';Kurulu='1';Yeni='2';Kaynak='winget';Tur='Temel'}
    $retryApp = [pscustomobject]@{Id='test.retry';Ad='Retry';Kurulu='3';Yeni='4';Kaynak='winget';Tur='Temel'}
    Set-UygulamaTablosu @($okApp,$retryApp)
    $script:TestUygulamaKurulumlari = 0
    $script:TestConfirm = $false
    Start-SeciliGuncelleme
    Assert-Test ($script:TestUygulamaKurulumlari -eq 0 -and $script:TestOnayMetni -match 'Retry · 3 → 4 · winget') 'Application confirmation missed the versions or installed before approval.'
    $script:TestConfirm = $true
    $script:TestUygulamaTaramasi = [pscustomobject]@{Durum='Tamam';Liste=@($retryApp)}
    Start-SeciliGuncelleme
    Assert-Test ($UI.UygulamaSonucPanel.Visibility -eq 'Visible' -and $UI.UygulamaSonucOzet.Text -match '1 güncellendi.*1 başarısız' -and
        $UI.UygulamaSonucMetni.Text -match 'Bağlantı kesildi' -and -not $script:UygulamaTablosu.Rows[0]['Sec']) 'Application result missing.'
    Assert-Test ($UI.BtnUygulamaTekrar.Visibility -eq 'Visible') 'Retry missing.'
    $UI.BtnUygulamaTekrar.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestUygulamaKurulumlari -eq 1 -and $script:UygulamaTablosu.Rows[0]['Sec']) 'Retry selection failed.'
    $retryApp.Yeni = '5'
    Set-UygulamaTablosu @($retryApp)
    Assert-Test ($UI.BtnUygulamaTekrar.Visibility -eq 'Collapsed') 'Changed version offered for retry.'
    Assert-Test ($UI.SayfaUygulama.Items[2] -eq $UI.UygulamaSekmeSurucu) 'Drivers tab missing.'
    Set-SurucuTablosu @([pscustomobject]@{Id='drv-1';Ad='Realtek Audio';Uretici='Realtek';Sinif='MEDIA';Tarih='01.01.2026';MB=12.5})
    Assert-Test ($UI.SurucuGrid.Items.Count -eq 1 -and -not $script:SurucuTablosu.Rows[0]['Sec'] -and $UI.SurucuOzet.Text -match '^1 ') 'Driver list failed or preselected.'
    $script:TestConfirm = $true; $script:Is = $null
    Start-SurucuKurulumu
    Assert-Test (-not $script:Is) 'Driver install started without a selection.'
    function Install-IstegeBagliSuruculer($Secilenler) {
        $script:DriverCalls++
        if ($Secilenler.Count -ne 2 -or $Secilenler[0].Revizyon -ne 101 -or $Secilenler[0].AygitId -ne 'PNP-1') { throw 'Incorrect driver selection sent.' }
        [pscustomobject]@{
            YenidenBaslat=$true
            Sonuclar=@(
                [pscustomobject]@{ Ad='Display A'; Durum='Kuruldu'; Neden='Kurulum tamamlandı.'; YenidenBaslat=$true }
                [pscustomobject]@{ Ad='Display B'; Durum='Atlandı'; Neden='Paket revizyonu değişti.'; YenidenBaslat=$null }
            )
        }
    }
    $script:DriverCalls=0
    $drivers=@(
        [pscustomobject]@{Id='driver-a';Revizyon=101;AygitId='PNP-1';Karsilastirma='Paket sürümü daha yeni.';Ad='Display A';Uretici='OEM';Yayinci='Publisher';Aygit='Display device';Kurulu='1.2.3';Yeni='2.3.4';Tarih='01.10.2026';MB=12.5}
        [pscustomobject]@{Id='driver-b';Revizyon=102;Ad='Display B';Uretici='OEM';Kurulu='1.0.0';Yeni='2.0.0'}
    )
    Set-SurucuTablosu $drivers
    foreach ($row in $script:SurucuTablosu.Rows) { $row['Sec']=$true }
    $script:SurucuTablosu.Rows[1]['AygitId']='PNP-1'
    $script:TestConfirm=$true
    Start-SurucuKurulumu
    Assert-Test ($script:DriverCalls -eq 0) 'Conflicting driver packages reached installation.'
    $script:SurucuTablosu.Rows[1]['AygitId']='PNP-2'
    $script:TestConfirm=$false
    Start-SurucuKurulumu
    Assert-Test ($script:DriverCalls -eq 0 -and $script:TestOnayMetni -match 'Paket sürümü daha yeni' -and $script:TestOnayMetni -match 'Display device.*Publisher' -and $script:TestOnayMetni -match '1\.2\.3.*2\.3\.4') 'Driver preview missed metadata or bypassed consent.'
    $script:TestConfirm=$true
    Start-SurucuKurulumu
    Assert-Test ($script:TestYoneticiIslem -eq 'SurucuKur') 'Driver installation did not request the system operation.'
    Assert-Test ($script:DriverCalls -eq 1 -and $UI.SurucuSonucPanel.Visibility -eq 'Visible' -and
        $UI.SurucuSonucOzet.Text -match '1 kuruldu.*1 atlandı' -and $UI.SurucuSonucMetni.Text -match 'revizyonu değişti' -and
        $UI.SurucuYenidenBaslat.Text -match 'gerekiyor') 'Driver outcome, skipped reason or reboot status missing.'
    Start-SurucuKurulumu
    Assert-Test ($script:DriverCalls -eq 1) 'Stale driver selection could be installed without a fresh scan.'
    Set-SurucuTablosu @()
    Assert-Test ($UI.SurucuGrid.Items.Count -eq 0 -and $UI.SurucuOzet.Text -match 'yok') 'Empty driver list failed.'
    Set-SurucuUreticisi ([pscustomobject]@{Ad='Dell';Model='XPS 13';Kaynak='Sistem';Sanal=$false;Arac='Dell Command | Update';Adres='https://www.dell.com/support/home'})
    Assert-Test ($UI.BtnSurucuUretici.Visibility -eq 'Visible' -and $UI.SurucuUreticiMetni.Text -match 'Dell XPS 13') 'Manufacturer tool missing.'
    function Open-Adres($Adres) { $script:TestAracHedefi = $Adres }
    $gpu = [pscustomobject]@{ PNPClass='Display'; DeviceID='PCI\VEN_10DE&DEV_1234' }
    $apps = @([pscustomobject]@{Name='NVIDIA App'; AppID='com.nvidia.nvapp'})
    $tools = @(Get-SurucuAraclari $null 'GenuineIntel' @($gpu,$gpu) $apps)
    Set-SurucuUreticisi $null $tools
    $items = $UI.BtnSurucuUretici.ContextMenu.Items
    if ($items.Count -ne 2 -or $items[0].Tag -notlike 'https://www.intel.com/*') { throw 'Wrong hybrid tools.' }
    $items[1].RaiseEvent([System.Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
    Assert-Test ($script:TestAracHedefi -eq 'shell:AppsFolder\com.nvidia.nvapp') 'Wrong installed app target.'
    foreach ($brand in 'HP','Lenovo','ASUS','Dell') {
        $oem = [pscustomobject]@{ Ad=$brand; Kaynak='Sistem' }
        $options = @(Get-SurucuAraclari $oem 'AuthenticAMD' @() $apps)
        Assert-Test ($options.Count -eq 2 -and $options[0].Hedef -like "https://*.$brand.com/*" -and $options[1].Hedef -like 'https://www.amd.com/*') 'Incorrect OEM or AMD tool.'
    }
    Set-SurucuUreticisi $null @([pscustomobject]@{Ad='Invalid cached target'; Hedef='https://example.invalid/drivers'})
    Assert-Test ($UI.BtnSurucuUretici.Visibility -eq 'Collapsed') 'The driver menu accepted an unrecognized cached address.'
    $vm = [pscustomobject]@{ Sanal=$true }
    Assert-Test (@(Get-SurucuAraclari $vm 'GenuineIntel' @($gpu) $apps).Count -eq 0) 'VM offered hardware tools.'
    Set-SurucuUreticisi $null
    Assert-Test ($UI.BtnSurucuUretici.Visibility -eq 'Collapsed') 'Unknown manufacturer showed a tool button.'
    $script:TestConfirm=$false
    $UI.BtnTemizlikTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.TemizlikGrid.Items.Count -eq 2 -and -not $UI.BtnTemizlikUygula.IsEnabled) 'Cleanup preview selected categories automatically.'
    Assert-Test ((Get-TemizlikOnayMetni @($UI.TemizlikGrid.Items)) -match 'kalıcı olarak silinecek') 'Deletion warning missing.'
    $UI.BtnTemizlikTum.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.BtnTemizlikUygula.IsEnabled -and $UI.TemizlikGrid.SelectedItems.Count -eq 1 -and $UI.TemizlikGrid.SelectedItem.Kod -eq 'KullaniciTemp') 'Recommended selection included an opt-in category.'
    $script:TestConfirm=$false
    $UI.BtnTemizlikUygula.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestCleanCount -eq 0) 'Cleanup ran without confirmation.'
    $script:TestConfirm=$true
    $UI.BtnTemizlikUygula.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test (-not $script:TestYoneticiIslem) 'User-only cleanup unnecessarily requested elevation.'
    Assert-Test ($script:TestCleanCount -eq 1 -and -not $UI.BtnTemizlikUygula.IsEnabled) 'Confirmed cleanup failed to refresh.'
    Assert-Test ($UI.TemizlikSonucPanel.Visibility -eq 'Visible' -and $UI.TemizlikSonucOzet.Text -match 'hesaplanan boyutu' -and $UI.TemizlikSonucMetni.Text -match 'fixture.tmp.*Erişim izni yok') 'Cleanup result or skip reason missing.'
    Assert-Test ($UI.BtnTemizlikTekrar.Visibility -eq 'Visible') 'Cleanup retry missing.'
    $UI.BtnTemizlikTekrar.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestCleanCount -eq 1 -and $UI.TemizlikGrid.SelectedItems.Count -eq 1 -and $UI.TemizlikGrid.SelectedItem.Kod -eq 'KullaniciTemp') 'Unexpected cleanup retry.'
    $partialCleanup = [pscustomobject]@{ Kategoriler=@(); Kismi=$true; Atlananlar=@() }
    Set-TemizlikTablosu $partialCleanup
    Assert-Test ($UI.BtnTemizlikTekrar.Visibility -eq 'Collapsed') 'Empty cleanup retry visible.'
    Assert-Test ($UI.TemizlikOzet.Text -match 'tamamlanamadı' -and $UI.TemizlikOzet.Text -notmatch 'bulunmadı') 'Incomplete cleanup was presented as an empty result.'
    $script:TestConfirm=$false
    function Start-TumKaynaklar { $script:TestF5 = 'All' }
    function Start-SurucuTarama { $script:TestF5 = 'Driver' }
    function Start-UygulamaTarama { $script:TestF5 = 'App' }
    $UI.MenuUygulama.IsChecked = $true
    foreach ($pair in @(@('SekmeKaynaklar','All'),@('UygulamaSekmeGuncelleme','App'),@('UygulamaSekmeSurucu','Driver'))) {
        $UI[$pair[0]].IsSelected = $true
        Update-GecerliSayfa
        Assert-Test ($script:TestF5 -eq $pair[1]) 'Incorrect F5 action'
    }
    Write-Host 'WPF navigation, history, updates, drivers and cleanup passed.'
} finally { $Pencere.Close() }

