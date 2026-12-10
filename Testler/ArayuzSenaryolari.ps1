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
$functions = 'Set-SurucuUreticisi','Set-SurucuTablosu','Start-SurucuKurulumu','Get-Firca','Get-GuvenliPencereKonumu','Set-YuvarlakPencere','Invoke-GecisAnimasyonu','New-UptodayDialog','New-Metin','New-Ikon','New-DurumSatiri','Update-GenelBakis','Set-GuncellemeGecmisPaneli','Show-GuncellemeGecmisAyrintisi','Start-GuncellemeGecmisi','Get-OneriEylemi','Get-GunAdi','Add-LogSatiri','Show-MesajNesnesi','Show-Sayfa','Show-AltSayfa','Set-BaslangicKalintilari','Test-AyarDegisti','Confirm-AyarKaydi','Update-GecerliSayfa','Complete-Bakim','Show-BakimSonucKarti','Set-UygulamaTablosu','Complete-UygulamaTarama','Start-UygulamaTarama','Start-SeciliGuncelleme','Get-UygulamaTekrarSatirlari','Update-UygulamaTekrar','Select-UygulamaTekrar','Set-BaslangicTablosu','Set-GereksizTablosu','Update-GereksizSecim','Set-AramaTablosu','Start-ProgramArama','Update-KalintiTasimaSecimi','Get-SeciliArama','Start-KalintiTasima','Set-Mesgul','Update-KalintiSilDugmesi','Set-DonanimTablosu','Restore-DonanimTablosu','Start-DonanimTarama','Start-BaslangicKalintiSilme','Start-BaslangicKalintiTumu','Update-TemizlikSecim','Set-TemizlikKategoriSecimi','Set-TemizlikTablosu','Start-TemizlikTarama','Start-SeciliTemizlik','Get-TemizlikOnayMetni','Set-AtlananAyrintilari','Open-SonRapor','Update-DiskSurucuListesi','Start-DiskCozumleme','Set-DiskSonucu','Set-DiskDosyaTablosu','Show-DiskKlasoru','Enter-DiskKlasoru','Update-DiskSecim','Start-DiskTasima','Complete-DiskTasima','Set-SeciliBaslangic'
$functions += 'Get-UptodayUiStatus','Complete-BaslangicKalintilari','Invoke-BaslangicDegisikligi','Complete-BaslangicDegisikligi','Start-SaglikTaramasi'
foreach ($name in $functions) {
    $definition = $asts | ForEach-Object { $_.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true) } | Where-Object { $_ } | Select-Object -First 1
    if (-not $definition) { throw "Function missing: $name" }
    . ([scriptblock]::Create($definition.Extent.Text))
}
foreach ($name in '$script:Fircalar','$script:Sayfalar','$script:TurStili','$script:IslemDugmeleri','$script:SayfaMenusu','$script:DiskKlasorNotlari','$script:UptodayUiTextEnglish') {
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
function Find-TemizlikKategorileri { [pscustomobject]@{Kategoriler=@([pscustomobject]@{Kod='KullaniciTemp';Ad='Test temp';Otomatik=$true;Aciklama='Test';Bayt=1MB;Boyut='1,0 MB';Sayi=1;Durum=$null},[pscustomobject]@{Kod='EskiWindows';Ad='Eski Windows';Aciklama='Test';Bayt=2GB;Boyut='2,0 GB';Sayi=9;Durum=$null});Kismi=$false} }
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
foreach ($line in $source | Where-Object { $_ -match '^\$UI\.(BtnSonucUygulamalar|BtnYenidenBaslatSonra|BtnDonanimTara|BtnSaglikTara|BtnBaslangicKalintiSil|BtnBaslangicKalintiTumu|BtnDonanimAc|BtnBakimRaporlar|BtnTemizlikTara|BtnTemizlikTum|BtnUygulamaTekrar|BtnTemizlikTekrar|BtnTemizlikSecimYok|BtnTemizlikUygula|BtnUygulamaTara|BtnUygulamaGuncelle)\.Add_Click\(' -or $_ -match '^\$UI\.(KalintiBaslangicGrid|TemizlikGrid)\.Add_SelectionChanged\(' }) { . ([scriptblock]::Create($line)) }
function Assert-Test($condition,[string]$message) { if (-not $condition) { throw $message } }
try {
    Assert-Test (-not $UI.BtnBakimTara -and -not $UI.BakimOnizlemeBant -and -not $UI.MenuDonanim -and -not $UI.MenuRapor -and -not $UI.HizmetGrid -and -not $UI.AracPanel -and -not $UI.BtnDiskIncele) 'Removed screens are still in the window.'
    $menu = @($UI.MenuGenel.Parent.Children | Where-Object { $_ -is [System.Windows.Controls.RadioButton] } | ForEach-Object Name)
    Assert-Test (($menu -join ',') -eq ($script:SayfaMenusu -join ',')) "Menu order does not match shortcuts: $($menu -join ',')"
    $UI.BtnDonanimAc.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.SayfaDonanim.Visibility -eq 'Visible' -and -not $UI.MenuGenel.IsChecked) 'Hardware page did not open from the overview.'
    $UI.BtnBakimRaporlar.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.SayfaRapor.Visibility -eq 'Visible' -and $UI.SayfaDonanim.Visibility -eq 'Collapsed') 'Reports page did not open from maintenance.'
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
    Set-GuncellemeGecmisPaneli $gecmis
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
    Assert-Test ($UI.AyarRaporAc.Template -ne $null -and $UI.HaftalikGun.Template -ne $null) 'Modern control templates missing.'
    $UI.AyarRaporAc.ApplyTemplate() | Out-Null
    $UI.AyarRaporAc.IsChecked=$true
    Assert-Test ($UI.AyarRaporAc.Template.FindName('Isaret',$UI.AyarRaporAc).Visibility -eq 'Visible') 'Checkbox checked state is not shown.'
    $UI.AyarRaporAc.IsChecked=$false
    Assert-Test ($UI.AyarRaporAc.Template.FindName('Isaret',$UI.AyarRaporAc).Visibility -eq 'Collapsed') 'Checkbox unchecked state is not shown.'
    $UI.HaftalikGun.ApplyTemplate() | Out-Null
    $UI.HaftalikGun.SelectedIndex=2
    Assert-Test ($UI.HaftalikGun.SelectedItem.Tag -eq 'Wednesday' -and $null -ne $UI.HaftalikGun.Template.FindName('PART_Popup',$UI.HaftalikGun)) 'ComboBox selection or popup disappeared.'
    $disk = [System.Windows.Controls.ProgressBar]::new()
    $disk.Style = $Pencere.FindResource('DiskCubugu')
    $disk.Value=40
    $disk.Measure([System.Windows.Size]::new(200,10))
    $disk.Arrange([System.Windows.Rect]::new(0,0,200,10))
    $disk.UpdateLayout()
    Assert-Test ([math]::Abs($disk.Template.FindName('PART_Indicator',$disk).ActualWidth - 80) -lt 2) 'Rounded disk bar does not reflect usage.'
    Assert-Test ($Pencere.FontSize -eq 14 -and $UI.MenuGenel.FontSize -eq 15 -and $UI.SayfaBaslik.FontSize -eq 22) 'Global typography scale incorrect.'
    Assert-Test ((New-Metin 'Typography test').FontSize -eq 14 -and (New-Metin 'Typography test' '#1A1A1A' 11).FontSize -eq 13) 'Dynamic text scale incorrect.'
    Assert-Test ($UI.GereksizGrid.FontSize -eq 14 -and $UI.GereksizGrid.RowHeight -eq 30) 'Table typography scale incorrect.'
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
    function Save-Secenekler { $script:TestAyarKaydi++ }
    $script:TestAyarKaydi = 0; $script:TestConfirm = $true
    $UI.AyarRaporAc.IsChecked = $true
    Show-Sayfa 'Arac'
    Assert-Test ($script:TestAyarKaydi -eq 1 -and $UI.SayfaArac.Visibility -eq 'Visible') 'Unsaved settings were discarded without asking.'
    $script:TestConfirm = $false
    Show-Sayfa 'Arac'
    Assert-Test ($UI.SayfaArac.Items.Count -eq 3 -and $UI.SayfaArac.Items[0] -eq $UI.AracSekmeTemizlik -and $UI.SayfaArac.Items[1] -eq $UI.AracSekmeDisk -and $UI.SayfaArac.Items[2] -eq $UI.AracSekmeKalinti) 'Cleanup tabs order incorrect.'
    Assert-Test ($UI.SayfaUygulama.Items.Count -eq 3 -and $UI.SayfaUygulama.Items[2] -eq $UI.UygulamaSekmeWindows) 'Windows apps tab missing from Applications.'
    foreach ($test in @(
        @{Sayfa='Uygulama';Tab='UygulamaSekmeWindows';Grid='GereksizGrid'},
        @{Sayfa='Arac';Tab='AracSekmeTemizlik';Grid='TemizlikGrid'},
        @{Sayfa='Arac';Tab='AracSekmeKalinti';Grid='AramaGrid'},
        @{Sayfa='Baslangic';Tab=$null;Grid='BaslangicGrid'}
    )) {
        Show-Sayfa $test.Sayfa
        if ($test.Tab) { $UI[$test.Tab].IsSelected=$true }
        $Pencere.Content.Measure([System.Windows.Size]::new(960,600))
        $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,960,600))
        $Pencere.Content.UpdateLayout()
        Assert-Test ($UI[$test.Grid].Visibility -eq 'Visible' -and $UI[$test.Grid].ActualHeight -gt 60) "Tools table collapsed or too small: $($test.Grid)"
        if ($test.Grid -eq 'GereksizGrid') {
            $origin = [System.Windows.Point]::new(0,0)
            $toolbarY = $UI.GereksizIslemPaneli.TranslatePoint($origin,$UI.GereksizKart).Y
            $gridY = $UI.GereksizGrid.TranslatePoint($origin,$UI.GereksizKart).Y
            Assert-Test ($toolbarY -lt $gridY -and $UI.GereksizIslemPaneli.ActualHeight -gt 0) 'Windows apps toolbar is not above the table.'
        }
        $Pencere.Content.Measure([System.Windows.Size]::new(910,480))
        $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,910,480))
        $Pencere.Content.UpdateLayout()
        Assert-Test ($UI[$test.Grid].ActualHeight -gt 60) "Compact tools table too small: $($test.Grid)"
    }
    $script:TestRefresh = 0   # Başlangıç sayfası açılınca tarama sayacı arttı
    Show-Sayfa 'Genel'
    $o=[pscustomobject]@{
        Puan=100;Oneriler=@();SonBakim=[pscustomobject]@{Tarih=(Get-Date).ToString('o');Hata=0;Uyari=0;BekleyenSayisi=0;Rapor=$null};
        Isletim='Windows';Derleme='1234';Model='Test PC';Islemci='Test CPU';IslemciYuku=37;CokmeSayisi=0;RamGB=16;RamKullanim=30;EkranKartlari=@('Test GPU');AcikGun=0;AcikSaat=1;Bilgisayar='TEST';Kullanici='TEST';
        DefenderAcik=$true;DefenderModu='Normal';DefenderImzaGun=0;YenidenBaslat=$false;Haftalik=[pscustomobject]@{Kurulu=$false};
        Diskler=@([pscustomobject]@{Harf='C:';Etiket='Test';BosGB=100;ToplamGB=200;DoluYuzde=50});FizikselDisk=@([pscustomobject]@{Ad='Test SSD';Saglik='Healthy';Sicaklik=40;Asinma=0})
    }
    Update-GenelBakis $o
    Assert-Test ($UI.SonBakimDetay.Text -notmatch '\b0\b') 'Zero counters visible.'
    Assert-Test ($UI.OneriKart.Visibility -eq 'Collapsed') 'Empty recommendations visible.'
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
    $o.IslemciYuku=$null
    Update-GenelBakis $o
    Assert-Test ($UI.BilgiIslemci.Text -match 'doğrulanamadı' -and $UI.PuanBaslik.Text -match 'kısmen') 'Missing processor reading treated as healthy.'
    Assert-Test ($UI.BtnSonRaporGenel.Visibility -eq 'Collapsed') 'Missing report button visible.'
    $o.Puan=70; $o.SonBakim.BekleyenSayisi=2; $o.Oneriler=@([pscustomobject]@{Oncelik=45;Baslik='İnceleyin';Neden='Test warning';Eylem='WindowsUpdate'}); $o.FizikselDisk[0].Saglik='Unknown'; $o.DefenderAcik=$null; $o.DefenderModu='Unknown'
    Update-GenelBakis $o
    Assert-Test ($UI.SonBakimDetay.Text -match '\b2\b' -and $UI.SonBakimDetay.Text -notmatch '\b0\b') 'Pending updates not shown correctly.'
    Assert-Test ($UI.OneriKart.Visibility -eq 'Visible' -and $UI.PuanHalka.StrokeDashArray.Count -eq 2) 'Warning/partial score display failed.'
    # Öneri düğmeleri iş sürerken kilitli olmalı
    $o.Oneriler=@([pscustomobject]@{Oncelik=15;Baslik='Diskte yer açın';Neden='3 GB boş alan kaldı.';Eylem='Temizlik'})
    Update-GenelBakis $o
    $ilkOneri = $UI.OneriPanel.Children[0].Children[1]
    Assert-Test ($ilkOneri.Children[0].Text -match '^Önce.*yer açın' -and $ilkOneri.Children[1].Text -match '3 GB') 'Primary recommendation or reason missing.'
    $oneriDugmesi = { @($UI.OneriPanel.Children | ForEach-Object { if ($_ -is [System.Windows.Controls.DockPanel]) { $_.Children } } | Where-Object { $_ -is [System.Windows.Controls.Button] }) }
    Assert-Test ((& $oneriDugmesi).Count -eq 1 -and (& $oneriDugmesi)[0].IsEnabled) 'Recommendation action button missing.'
    $script:Is = @{Baslik='Test'}; Set-Mesgul $true 'Test'
    Assert-Test (-not (& $oneriDugmesi)[0].IsEnabled) 'Recommendation button enabled while busy.'
    Update-GenelBakis $o
    Assert-Test (-not (& $oneriDugmesi)[0].IsEnabled) 'Refreshed recommendation button enabled while busy.'
    $script:Is = $null; Set-Mesgul $false
    Assert-Test ((& $oneriDugmesi)[0].IsEnabled) 'Recommendation button stays locked after job.'
    (& $oneriDugmesi)[0].RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.MenuArac.IsChecked -and $UI.AracSekmeTemizlik.IsSelected) 'Disk recommendation missed the cleanup screen.'
    $UI.UygulamaSekmeSurucu.IsSelected = $true
    $o.Oneriler=@([pscustomobject]@{Oncelik=65;Baslik='Taramayı tamamlayın';Neden='Bağlantı yok.';Eylem='Uygulamalar'})
    Update-GenelBakis $o
    (& $oneriDugmesi)[0].RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.MenuUygulama.IsChecked -and $UI.UygulamaSekmeGuncelleme.IsSelected) 'Application recommendation missed the updates tab.'
    $o.Oneriler=@([pscustomobject]@{Oncelik=45;Baslik='İnceleyin';Neden='Test warning';Eylem='WindowsUpdate'})
    $o.Puan=0; $o.SonBakim=$null; Update-GenelBakis $o
    Assert-Test ($UI.PuanHalka.Visibility -eq 'Collapsed') 'Zero score ring visible.'
    $o.Puan=100; $o.Oneriler=@(); $o.SonBakim=$null; Update-GenelBakis $o
    Assert-Test ($UI.PuanMetin.Text -eq '?' -and $UI.PuanHalka.Visibility -eq 'Collapsed' -and $UI.PuanBaslik.Text -match 'tarama yapın') 'Score shown before any scan.'
    Assert-Test ($UI.BtnSaglikTara.Visibility -eq 'Visible' -and $UI.BtnSaglikTara.Content -eq 'Taramayı başlat') 'Scan button missing before first scan.'
    $o.Oneriler=@([pscustomobject]@{Oncelik=45;Baslik='İnceleyin';Neden='Test warning';Eylem='WindowsUpdate'}); Update-GenelBakis $o
    Assert-Test ($UI.OneriKart.Visibility -eq 'Collapsed') 'Recommendations shown before any scan.'
    $o | Add-Member -NotePropertyName SonTarama -NotePropertyValue ([pscustomobject]@{Tarih=(Get-Date).ToString('o')}) -Force; $o.Puan=72; Update-GenelBakis $o
    Assert-Test ($UI.PuanMetin.Text -eq '72' -and $UI.OneriKart.Visibility -eq 'Visible' -and $UI.BtnSaglikTara.Content -eq 'Yeniden tara') 'Score hidden after scan.'
    $o.SonTarama=$null; $o.Oneriler=@()
    Assert-Test ($UI.BtnSonRaporGenel.Visibility -eq 'Collapsed') 'Report button visible without record.'
    Show-Sayfa 'Bakim'
    $UI.LogListe.Items.Clear()
    Show-MesajNesnesi ([pscustomobject]@{Tur='ILERLEME';Metin='Step';Yuzde=25;Zaman=Get-Date})
    Assert-Test ($UI.BakimIlerleme.Value -eq 25 -and -not $UI.BakimIlerleme.IsIndeterminate) 'Determinate progress failed.'
    Show-MesajNesnesi ([pscustomobject]@{Tur='ILERLEME';Metin='Report';Yuzde=-1;Zaman=Get-Date})
    Assert-Test ($UI.BakimIlerleme.IsIndeterminate -and -not $UI.BakimYuzdeMetni.Text) 'Indeterminate report progress failed.'
    Show-MesajNesnesi ([pscustomobject]@{Tur='ADIMSONUC';Metin='Test result';Zaman=Get-Date})
    Assert-Test ($UI.LogListe.Items.Count -eq 1) 'Step result missing.'
    $Sync.Sonuc=[pscustomobject]@{Hata=0;Uyari=0;Bekleyen=@();Adimlar=@('Uygulama');Sure='1 dk 0 sn';RaporYolu=$null;YenidenBaslat=$false}
    Complete-Bakim
    Assert-Test ($UI.SonucBant.Visibility -eq 'Visible' -and $UI.SonucMetin.Text -notmatch '\b0\b' -and $UI.BakimIlerleme.Value -eq 100) 'Successful maintenance display failed.'
    $Sync.Sonuc.Hata=1; $Sync.Sonuc.Uyari=2; Complete-Bakim
    Assert-Test ($UI.SonucMetin.Text -match '\b1\b' -and $UI.SonucMetin.Text -match '\b2\b') 'Error/warning counters missing.'
    $Sync.Sonuc = [pscustomobject]@{
        Hata=0; Uyari=0; Bekleyen=@([pscustomobject]@{Id='test.id';Ad='Test';Kurulu='1';Yeni='2';Tur='Other'})
        Adimlar=@('WindowsUpdate','Uygulama','Temizlik'); Sure='7 dk 42 sn'; RaporYolu=$null; YenidenBaslat=$true
        KurulanWindows=1; AcilanMB=54
    }
    Complete-Bakim
    Assert-Test ($UI.SonucBaslik.Text -match '7 dk 42 sn' -and $UI.SonucMetin.Text -match '54 MB' -and $UI.SonucMetin.Text -match '1 Windows') 'Measured maintenance outcomes missing.'
    Assert-Test ($UI.BtnSonucUygulamalar.Visibility -eq 'Visible' -and $UI.BtnYenidenBaslat.Visibility -eq 'Visible' -and $UI.BtnYenidenBaslatSonra.Visibility -eq 'Visible' -and $UI.UygulamaGrid.Items.Count -eq 1) 'Maintenance follow-up missing.'
    Assert-Test ($UI.BakimIlerlemeAlani.Visibility -eq 'Collapsed' -and $UI.BtnSonucRapor.Visibility -eq 'Collapsed') 'Inactive progress or missing report still exposed.'
    $UI.BtnYenidenBaslatSonra.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.BtnYenidenBaslatSonra.Visibility -eq 'Collapsed' -and $UI.BtnYenidenBaslat.Visibility -eq 'Visible') 'Restart deferral lost the manual action.'
    $UI.MenuBakim.IsChecked = $true
    $UI.SayfaUygulama.SelectedIndex = 1
    $UI.BtnSonucUygulamalar.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.MenuUygulama.IsChecked -and $UI.SayfaUygulama.SelectedIndex -eq 0) 'Maintenance action did not open application updates.'
    Show-BakimSonucKarti $null Durduruldu
    Assert-Test ($UI.SonucBaslik.Text -match 'durduruldu' -and $UI.BtnSonucUygulamalar.Visibility -eq 'Collapsed' -and $UI.BtnYenidenBaslat.Visibility -eq 'Collapsed') 'Stopped maintenance exposed stale follow-up.'
    Show-BakimSonucKarti $null Hata
    Assert-Test ($UI.SonucBaslik.Text -match 'tamamlanamad' -and $UI.BtnSonucRapor.Visibility -eq 'Collapsed') 'Failed maintenance state missing.'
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
    Assert-Test ($UI.SayfaUygulama.Items[1] -eq $UI.UygulamaSekmeSurucu) 'Drivers tab missing.'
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
    Set-BaslangicTablosu @([pscustomobject]@{Ad='Test';Kayit='Test';Acik=$true;Yayinci='Test';Oneri='Test';Aciklama='Test';Onay='';Dosya=''})
    Assert-Test ($UI.BaslangicGrid.Items.Count -eq 1) 'Startup list failed.'
    $startupRows = @(foreach ($delay in 30,420) {
        [pscustomobject]@{Ad="Test $delay";Acik=$true;Oneri='Kapatılabilir';Etki="$delay ms";GecikmeMs=$delay;Aciklama='Bildirimler gecikebilir.'}
    })
    Set-BaslangicTablosu $startupRows
    Assert-Test ($script:BaslangicTablosu.Rows[0]['Etki'] -eq '420 ms') 'Startup delay sorting failed.'
    $script:BaslangicTablosu.Rows[0]['Sec']=$true
    $script:TestConfirm=$false
    function Set-BaslangicDurumu { throw 'Unexpected startup change.' }
    Set-SeciliBaslangic $false
    Assert-Test ($script:TestOnayMetni -match 'Bildirimler gecikebilir' -and $script:TestOnayMetni -notmatch 'Test 30') 'Startup preview omitted impact or included unselected rows.'
    $oncekiYenileme = $script:TestRefresh
    $degisenBaslangic = [Collections.Generic.List[string]]::new()
    function Set-BaslangicDurumu { param($Onay,$Kayit,$Acik) $degisenBaslangic.Add($Kayit) }
    Set-BaslangicTablosu @(
        [pscustomobject]@{Ad='User';Kayit='User';Oneri='Kapatılabilir';Etki='Bilinmiyor';Acik=$true;Onay='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'}
        [pscustomobject]@{Ad='Machine';Kayit='Machine';Oneri='Kapatılabilir';Etki='Bilinmiyor';Acik=$true;Onay='HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'}
    )
    foreach ($row in $script:BaslangicTablosu.Rows) { $row['Sec'] = $true }
    $script:TestConfirm=$true
    Set-SeciliBaslangic $false
    Assert-Test ($script:TestYoneticiIslem -eq 'BaslangicDegistir' -and $script:TestIsParametre.Kayitlar.Count -eq 1 -and
        $script:TestIsParametre.Kayitlar[0].Kayit -eq 'Machine' -and ($degisenBaslangic -join ',') -eq 'Machine,User') 'Mixed startup selection sent a user record to the elevated operation.'
    $script:TestRefresh = $oncekiYenileme
    $script:TestConfirm=$false
    function Set-BaslangicDurumu { throw 'Unexpected startup change.' }
    Set-GereksizTablosu @([pscustomobject]@{Ad='Test';Oneri='Test';Aciklama='Test';Paket='Test';Pfn='Test';GeriYuklenebilir=$true})
    Assert-Test ($UI.GereksizGrid.Items.Count -eq 1 -and $UI.GereksizOzet.Text -notmatch '\b0\b') 'App removal list failed.'
    Assert-Test (-not $UI.BtnGereksizKaldir.IsEnabled) 'Windows removal enabled without selection.'
    $script:GereksizTablosu.Rows[0]['Sec']=$true
    Assert-Test ($UI.BtnGereksizKaldir.IsEnabled) 'Windows removal disabled with selection.'
    $script:GereksizTablosu.Rows[0]['Sec']=$false
    Assert-Test (-not $UI.BtnGereksizKaldir.IsEnabled) 'Windows removal enabled after deselection.'
    try {
        & (Get-Module UptodayMotoru) { $script:UptodayLanguage = 'en' }
        Set-BaslangicTablosu $startupRows
        $script:BaslangicTablosu.Rows[0]['Sec']=$true
        Set-SeciliBaslangic $false
        Assert-Test ($script:BaslangicTablosu.Rows[0]['Durum'] -eq 'On' -and $script:TestOnayMetni -match 'Disable them at startup') 'English startup labels changed selection behavior.'
        Set-GereksizTablosu @([pscustomobject]@{Ad='Kişiler';Oneri='Önerilir';Aciklama='Eski kişi listesi uygulaması.';Paket='Test';Pfn='Test';GeriYuklenebilir=$false})
        $englishRemoval = $script:GereksizTablosu.Rows[0]
        Assert-Test ($englishRemoval['Ad'] -eq 'People' -and $englishRemoval['KayitAdi'] -eq 'Kişiler' -and
            $englishRemoval['Oneri'] -eq 'Recommended' -and $englishRemoval['Kalici'] -and
            $englishRemoval['Aciklama'] -match 'Cannot be restored' -and $UI.BtnGereksizKaldir.IsEnabled) 'English app removal lost display or safety metadata.'
    } finally {
        & (Get-Module UptodayMotoru) { $script:UptodayLanguage = 'tr' }
    }
    Set-AramaTablosu @([pscustomobject]@{Tur='Test';Ad='Test';Bilgi='Test';Konum='Test'})
    Assert-Test ($UI.AramaGrid.Items.Count -eq 1) 'Search result list failed.'
    $UI.AramaGrid.SelectedIndex = 0
    $UI.AramaKutusu.Text = 'Test [x64]'
    Start-ProgramArama
    Assert-Test ($UI.AramaGrid.Items.Count -eq 0 -and -not $UI.AramaGrid.SelectedItem) 'Rejected search left the previous residue selectable.'
    $script:TestMoved=0
    function Remove-KalintiKlasoru($Aday) {
        if ($Aday.Konum -ne 'Test:\Candidate' -or $Aday.Bayt -ne 2048 -or $Aday.ProgramAdayi -ne 'Fixture') { throw 'Unexpected residue move target.' }
        $script:TestMoved++
        'Tamam'
    }
    function Get-SonSilmeMesaji { 'Moved in test.' }
    Set-AramaTablosu @(
        [pscustomobject]@{Tur='Klasör';Ad='Fixture';Konum='Test:\Candidate';Bayt=2048;Program='Fixture (ad benzerliği)';ProgramAdayi='Fixture';Bilgi='Adı eşleşiyor';KutuyaUygun=$true;Olusturma=(Get-Date);SonDegisiklik=(Get-Date).AddDays(-100)}
        [pscustomobject]@{Tur='İnceleme adayı';Ad='Unknown';Konum='Test:\Unknown';Bayt=1024;Kismi=$true;Bilgi='Eski klasör'}
    )
    $script:TestKutular = @()
    $UI.AramaGrid.SelectedIndex=-1
    Set-Mesgul $true; Set-Mesgul $false; Update-KalintiTasimaSecimi
    Assert-Test (-not @($script:TestKutular).Count -and -not $UI.BtnKlasorSil.IsEnabled) 'Button state refresh showed a selection warning.'
    $UI.AramaGrid.SelectedIndex=1
    Update-KalintiTasimaSecimi
    Assert-Test (-not $UI.BtnKlasorSil.IsEnabled -and $UI.AramaGrid.SelectedItem['Boyut'] -match '^En az' -and $UI.AramaGrid.SelectedItem['Program'] -match 'saptanamadı') 'Ambiguous candidate lacked evidence or enabled recycle.'
    $UI.AramaGrid.SelectedIndex=0
    Update-KalintiTasimaSecimi
    Assert-Test ($UI.BtnKlasorSil.IsEnabled -and $UI.AramaGrid.SelectedItem['Boyut'] -match 'KB' -and $UI.AramaGrid.SelectedItem['Bilgi'] -match 'eşleşiyor') 'Eligible candidate lacked size or reason.'
    $script:TestConfirm=$false
    Start-KalintiTasima
    Assert-Test ($script:TestMoved -eq 0) 'Recycle operation started without consent.'
    $script:TestConfirm=$true
    $script:SonArama='Fixture'
    Start-KalintiTasima
    Assert-Test ($script:TestMoved -eq 1) 'Approved recycle operation did not pass the selected candidate.'
    $UI.BtnTemizlikTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.TemizlikGrid.Items.Count -eq 2 -and -not $UI.BtnTemizlikUygula.IsEnabled) 'Cleanup preview selected categories automatically.'
    Assert-Test ((Get-TemizlikOnayMetni @($UI.TemizlikGrid.Items)) -match 'geri dönülemez') 'Windows.old warning missing from confirmation.'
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
    $UI.KalintiBaslangicGrid.ItemsSource = @([pscustomobject]@{Ad='Test.lnk';Silinebilir=$false;Konum='Test:\Approval'},[pscustomobject]@{Ad='Orphan.lnk';Silinebilir=$true;Konum='Test:\Approval'})
    $UI.KalintiBaslangicGrid.SelectedIndex=0; Update-KalintiSilDugmesi
    Assert-Test (-not $UI.BtnBaslangicKalintiSil.IsEnabled) 'Non-orphan removal enabled.'
    $UI.KalintiBaslangicGrid.SelectedIndex=1; Update-KalintiSilDugmesi
    Assert-Test ($UI.BtnBaslangicKalintiSil.IsEnabled) 'Orphan removal disabled.'
    $script:Is = @{Baslik='Test'}; Update-KalintiSilDugmesi
    Assert-Test (-not $UI.BtnBaslangicKalintiSil.IsEnabled) 'Removal enabled during other work.'
    $script:Is=$null
    Update-KalintiSilDugmesi
    $UI.BtnBaslangicKalintiSil.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestRemoval -eq 0) 'Cancelled confirmation performed removal.'
    $script:TestConfirm=$true
    $UI.BtnBaslangicKalintiSil.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestRemoval -eq 1 -and $script:TestRefresh -eq 1) 'Confirmed orphan button failed to invoke mocked operation/refresh.'
    Update-KalintiSilDugmesi
    Assert-Test ($UI.BtnBaslangicKalintiTumu.IsEnabled) 'Remove-all disabled with removable candidates.'
    $script:TestConfirm=$false; $UI.BtnBaslangicKalintiTumu.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test (-not $script:TestBulkRemoval) 'Remove-all ran without confirmation.'
    $script:TestConfirm=$true; $UI.BtnBaslangicKalintiTumu.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($script:TestBulkRemoval -eq 1 -and $script:TestRefresh -eq 2) 'Remove-all failed to run/refresh.'
    $script:TestConfirm=$false
    $UI.KalintiBaslangicGrid.ItemsSource = @([pscustomobject]@{Ad='Test.lnk';Silinebilir=$false;Konum='Test:\Approval'}); Update-KalintiSilDugmesi
    Assert-Test (-not $UI.BtnBaslangicKalintiTumu.IsEnabled) 'Remove-all enabled without removable candidates.'
    Set-DonanimTablosu @([pscustomobject]@{Baslik='CPU';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='Test CPU';Bilgi='8 cores'})},[pscustomobject]@{Baslik='Unavailable';Durum='Unknown';Kayitlar=@()})
    Assert-Test ($UI.DonanimPanel.Children.Count -eq 2) 'Hardware category UI failed.'
    Assert-Test (@($UI.DonanimPanel.Children | Where-Object { $_ -is [System.Windows.Controls.Border] -and $_.Child.Children[0].Text -eq 'CPU' }).Count -eq 1) 'Hardware cards not directly visible.'
    $fixture = @(
        [pscustomobject]@{Baslik='İşlemci';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='Intel Core i9 Processor';Bilgi='24 çekirdek · 32 mantıksal işlemci · 5.80 GHz'})}
        [pscustomobject]@{Baslik='Ekran kartları';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='NVIDIA GeForce RTX';Bilgi='Sürücü: 32.0 · 2560 x 1440 · 144 Hz'})}
        [pscustomobject]@{Baslik='RAM modülleri';Durum='Tamam';Kayitlar=@(1..4 | ForEach-Object { [pscustomobject]@{Ad="DIMM$_ Kingston";Bilgi='16 GB · DDR5 · 5600'} })}
        [pscustomobject]@{Baslik='Fiziksel depolama';Durum='Tamam';Kayitlar=@(1..3 | ForEach-Object { [pscustomobject]@{Ad="Samsung SSD $_";Bilgi='1 TB · SSD · NVMe'} })}
        [pscustomobject]@{Baslik='Anakart';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='MSI motherboard';Bilgi='Revizyon: 1.0'})}
        [pscustomobject]@{Baslik='BIOS / UEFI';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='American Megatrends';Bilgi='Yayın: 01.01.2026'})}
        [pscustomobject]@{Baslik='Monitörler';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='MSI display';Bilgi='2025'})}
        [pscustomobject]@{Baslik='Pil';Durum='Bulunamadı';Kayitlar=@()}
        [pscustomobject]@{Baslik='Ağ bağdaştırıcıları';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='Ethernet';Bilgi='1 Gbps'})}
        [pscustomobject]@{Baslik='Ses aygıtları';Durum='Tamam';Kayitlar=@([pscustomobject]@{Ad='Realtek';Bilgi='Audio'})}
    )
    Show-Sayfa 'Donanim'
    Set-DonanimTablosu $fixture
    Assert-Test ($UI.DonanimPanel.Children.Count -eq 7 -and $UI.DonanimPanel.RowDefinitions.Count -eq 4) 'Hardware two-column or absent battery layout failed.'
    Assert-Test ([System.Windows.Controls.Grid]::GetColumn($UI.DonanimPanel.Children[0]) -eq 0 -and [System.Windows.Controls.Grid]::GetColumn($UI.DonanimPanel.Children[1]) -eq 1) 'Hardware cards not distributed across columns.'
    Assert-Test ($UI.DonanimEkPanel.Children.Count -eq 2 -and -not $UI.DonanimEkPanel.Children[0].IsExpanded -and -not $UI.DonanimEkPanel.Children[1].IsExpanded) 'Network/audio details are not collapsed.'
    $Pencere.Content.Measure([System.Windows.Size]::new(1180,760))
    $Pencere.Content.Arrange([System.Windows.Rect]::new(0,0,1180,760))
    $Pencere.Content.UpdateLayout()
    Assert-Test ($UI.SayfaDonanim.ScrollableHeight -le 1) 'Typical hardware inventory requires scrolling at default window size.'
    $UI.DonanimEkPanel.Children[0].IsExpanded=$true
    Assert-Test ($UI.DonanimEkPanel.Children[0].Content.MaxHeight -eq 120) 'Expanded details are not bounded.'
    $fixture[7].Durum='Tamam'; $fixture[7].Kayitlar=@([pscustomobject]@{Ad='Battery';Bilgi='80%'})
    Set-DonanimTablosu $fixture
    Assert-Test ($UI.DonanimPanel.Children.Count -eq 8) 'Present battery hidden.'
    Show-Sayfa 'Donanim'
    $UI.BtnDonanimTara.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    Assert-Test ($UI.DonanimPanel.Children.Count -eq 1 -and $UI.DonanimPanel.Children[0].Child.Children[0].Text -eq 'CPU') 'Hardware scan button failed.'
    $UI.DonanimPanel.Children.Clear()
    Show-Sayfa 'Genel'; Show-Sayfa 'Donanim'
    Assert-Test ($UI.DonanimPanel.Children.Count -eq 1 -and $script:TestScanCount -eq 1) 'Stored inventory not restored without scan.'
    $raporTest = Join-Path ([IO.Path]::GetTempPath()) ('UpTest-' + [guid]::NewGuid().ToString('N'))
    $oncekiVeri = Get-VeriKlasoru
    try {
        Initialize-Bakim -Kok $program -Veri $raporTest -ArayuzDili 'tr' -KorumaAtla
        $rapor = Join-Path (Get-RaporKlasoru) 'Rapor_test.html'
        [IO.File]::WriteAllText($rapor, '<html></html>')
        $script:SonRapor = $rapor
        Open-SonRapor
        Assert-Test ($script:TestAcilanRapor -eq $rapor) 'Valid last report was not opened.'
        $script:SonRapor = Join-Path (Get-RaporKlasoru) '..\Rapor_dis.html'
        [IO.File]::WriteAllText((Join-Path $raporTest 'Rapor_dis.html'), '<html></html>')
        $script:TestAcilanRapor = $null
        $script:TestConfirm = $true
        $UI.MenuGenel.IsChecked = $true
        Open-SonRapor
        Assert-Test (-not $script:TestAcilanRapor -and $UI.SayfaRapor.Visibility -eq 'Visible') 'Invalid last report did not lead to the report list.'
    } finally {
        & (Get-Module UptodayMotoru) { param($onceki) $script:Veri = $onceki } $oncekiVeri
        [IO.Directory]::Delete($raporTest, $true)
        $script:TestConfirm = $false
    }
    & {
        # Disk alanı: sahte ağaç; çözümleme, klasöre girme, seçim ve taşıma onayı
        function New-TestDugum($Ad, $Yol, $Bayt, $Ust, [switch]$Baglanti) {
            $d = [pscustomobject]@{ Ad=$Ad; Yol=$Yol; Ust=$Ust; Bayt=[long]$Bayt; DosyaSayisi=3; DogrudanBayt=0; DogrudanSayi=0
                                    SonDegisiklik=(Get-Date); Erisilemedi=$false; Baglanti=[bool]$Baglanti; Altlar=(New-Object System.Collections.Generic.List[object]) }
            if ($Ust) { $Ust.Altlar.Add($d) }
            $d
        }
        $kokD = New-TestDugum 'C:\' 'C:\' 300 $null
        $kokD.DogrudanBayt = 20; $kokD.DogrudanSayi = 2
        $kullanici = New-TestDugum 'Users' 'C:\Users' 200 $kokD
        [void](New-TestDugum 'Belgeler' 'C:\Users\Belgeler' 200 $kullanici)
        [void](New-TestDugum 'Bag' 'C:\Bag' 0 $kokD -Baglanti)
        [void](New-TestDugum 'Windows' 'C:\Windows' 80 $kokD)
        # Gerçek boyutlar: 2 GB üstü değerler int'e sığmaz
        function Get-DiskSuruculeri { @([pscustomobject]@{ Kok='C:\'; Toplam=1000GB; Bos=400GB; Metin='C: test' }) }
        $tarih = Get-Date
        Set-DiskSonucu ([pscustomobject]@{ Kok=$kokD; Durduruldu=$false; Erisilemeyen=1; Klasor=5; Dosya=9; Sure=[timespan]::FromSeconds(3)
            Dosyalar=@([pscustomobject]@{ Tur='Eski indirme'; Ad='kur.exe'; Yol='C:\Users\Downloads\kur.exe'; Klasor='C:\Users\Downloads'; Bayt=150MB; Boyut='150 MB'; SonDegisiklik=$tarih; Tarih=''; Not=''; KutuyaUygun=$true; Engel=$null }
                       [pscustomobject]@{ Tur='Büyük dosya'; Ad='pagefile.sys'; Yol='C:\pagefile.sys'; Klasor='C:\'; Bayt=900MB; Boyut='900 MB'; SonDegisiklik=$tarih; Tarih=''; Not=''; KutuyaUygun=$false; Engel='Kişisel klasör dışında.' }) })
        $satirlar = @($UI.DiskKlasorGrid.ItemsSource)
        Assert-Test ($satirlar.Count -eq 4 -and $satirlar[0].Ad -eq 'Users' -and [math]::Floor($satirlar[0].Oran) -eq 66) "Disk folder rows wrong: $(@($satirlar | ForEach-Object Ad) -join ',')"
        Assert-Test (($satirlar | Where-Object Ad -eq 'Bag').Not -match 'Bağlantı' -and ($satirlar | Where-Object Ad -eq 'Windows').Not) 'Disk folder notes missing.'
        Assert-Test ($UI.DiskCozumOzet.Text -match 'erişilemedi' -and $UI.DiskDoluluk.Value -eq 60 -and -not $UI.BtnDiskUst.IsEnabled) 'Disk summary or usage bar wrong.'
        Show-Sayfa 'Arac'; $UI.AracSekmeDisk.IsSelected = $true; $Pencere.Content.UpdateLayout()
        $metinler = @(); $yigin = [System.Collections.Stack]::new(); $yigin.Push($UI.DiskSurucuSecim)
        while ($yigin.Count) {
            $o = $yigin.Pop(); if ($o -is [System.Windows.Controls.TextBlock]) { $metinler += $o.Text }
            for ($i = 0; $i -lt [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($o); $i++) { $yigin.Push([System.Windows.Media.VisualTreeHelper]::GetChild($o, $i)) }
        }
        Assert-Test ($metinler -contains 'C: test') "Drive box shows the raw object: $($metinler -join ' | ')"
        $UI.DiskKlasorGrid.SelectedIndex = 0
        Enter-DiskKlasoru
        Assert-Test ($UI.DiskYol.Text -match '^C:.Users' -and @($UI.DiskKlasorGrid.ItemsSource).Count -eq 1 -and $UI.BtnDiskUst.IsEnabled) 'Entering a disk folder failed.'
        $UI.DiskKlasorGrid.SelectedItem = @($UI.DiskKlasorGrid.ItemsSource)[0]
        Show-DiskKlasoru $script:DiskGecerli.Ust
        $UI.DiskKlasorGrid.SelectedItem = @($UI.DiskKlasorGrid.ItemsSource | Where-Object Ad -eq 'Bag')[0]
        Enter-DiskKlasoru
        Assert-Test ($script:DiskGecerli -eq $kokD) 'Junction row was entered.'
        $UI.DiskSekmeDosya.IsSelected = $true
        $UI.DiskDosyaGrid.SelectAll()
        Update-DiskSecim
        Assert-Test ($UI.BtnDiskTasi.IsEnabled -and $UI.DiskSecim.Text -match 'taşınamaz' -and $UI.DiskSekmeDosya.Header -match '\(2\)') 'Disk file selection state wrong.'
        $script:TestTasinan = @()
        function Move-DiskDosyasiGeriDonusume($Aday) { $script:TestTasinan += $Aday.Yol; [pscustomobject]@{ Yol=$Aday.Yol; Tamam=$true; Mesaj='Taşındı.' } }
        $script:TestConfirm = $false
        Start-DiskTasima
        Assert-Test (-not $script:TestTasinan.Count) 'Disk files moved without consent.'
        $script:TestConfirm = $true
        Start-DiskTasima
        $script:TestConfirm = $false
        Assert-Test ((@($script:TestTasinan) -join ',') -eq'C:\Users\Downloads\kur.exe' -and @($UI.DiskDosyaGrid.ItemsSource).Count -eq 1 -and $script:TestOnayMetni -match 'kur\.exe') 'Disk move sent ineligible files or did not refresh.'
        $UI.DiskSekmeKlasor.IsSelected = $true
    }
    & {
        function Start-SurucuTarama { $script:TestF5 = 'Surucu' }
        function Start-UygulamaTarama { $script:TestF5 = 'Uygulama' }
        function Start-GereksizTarama { $script:TestF5 = 'Gereksiz' }
        $script:Is = $null
        $UI.MenuUygulama.IsChecked = $true
        $f5 = foreach ($i in 0, 1, 2) { $UI.SayfaUygulama.SelectedIndex = $i; $script:TestF5 = ''; Update-GecerliSayfa; $script:TestF5 }
        Assert-Test (($f5 -join ',') -eq 'Uygulama,Surucu,Gereksiz') "F5 refreshed the wrong application tab: $($f5 -join ',')"
        $UI.SayfaUygulama.SelectedIndex = 0; $UI.MenuGenel.IsChecked = $true
    }
    Write-Host 'WPF user scenarios passed: navigation, overview, progress, results and tables.'
} finally { $Pencere.Close() }

