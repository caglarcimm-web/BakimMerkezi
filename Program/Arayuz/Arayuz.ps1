# Uptoday - Arayüz
# BakimAraci.ps1 tarafından çağrılır ($Kok, $BetikYolu, $MotorYolu hazır ve motor yüklü olmalı).
# Uzun işlemler arka planda ayrı bir PowerShell çalışma alanında yürür; pencere donmaz.

try {
    if (-not ('BakimMerkezi.DpiNative' -as [type])) {
        Add-Type -Namespace BakimMerkezi -Name DpiNative -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context); [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);' -ErrorAction Stop
    }
    [AppContext]::SetSwitch('Switch.System.Windows.DoNotScaleForDpiChanges', $false)
    if (-not [BakimMerkezi.DpiNative]::SetProcessDpiAwarenessContext([IntPtr](-4))) {
        [void][BakimMerkezi.DpiNative]::SetThreadDpiAwarenessContext([IntPtr](-4))
    }
} catch {} # Older Windows keeps its default DPI behavior.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ------------------------------------------------------------ Pencereyi yükle --
$XamlMetni = [System.IO.File]::ReadAllText((Join-Path $Kok 'Arayuz\AnaPencere.xaml'), [System.Text.Encoding]::UTF8)
[xml]$Xaml = $XamlMetni
$Pencere = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $Xaml))

# Görev çubuğunda PowerShell yerine programın kendi adı ve simgesi görünsün
try {
    Add-Type -Namespace BakimMerkezi -Name Kabuk -MemberDefinition '[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);' -ErrorAction Stop
    [void][BakimMerkezi.Kabuk]::SetCurrentProcessExplicitAppUserModelID('Uptoday.Uygulama')
} catch {}
$SimgeYolu = Join-Path $Kok 'Uptoday.ico'
if (Test-Path $SimgeYolu) { try { $Pencere.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]$SimgeYolu) } catch {} }

$UI = @{}
foreach ($dugum in $Xaml.SelectNodes('//*')) {
    $ad = $dugum.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    if ($ad) { $nesne = $Pencere.FindName($ad); if ($nesne) { $UI[$ad] = $nesne } }
}

# ------------------------------------------------------------ Yardımcılar -------
$script:Fircalar = @{}
function Get-Firca([string]$Renk) {
    if (-not $script:Fircalar.ContainsKey($Renk)) {
        $f = (New-Object System.Windows.Media.BrushConverter).ConvertFromString($Renk)
        $f.Freeze()
        $script:Fircalar[$Renk] = $f
    }
    return $script:Fircalar[$Renk]
}

function Set-YuvarlakPencere([System.Windows.Window]$Pencere) {
    try {
        if (-not ('BakimMerkezi.PencereDwm' -as [type])) {
            Add-Type -Namespace BakimMerkezi -Name PencereDwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);' -ErrorAction Stop
        }
        $hwnd = ([System.Windows.Interop.WindowInteropHelper]::new($Pencere)).Handle
        if ($hwnd -ne [IntPtr]::Zero) {
            $tercih = 2 # DWMWCP_ROUND; Windows 11 applies the appropriate radius.
            [void][BakimMerkezi.PencereDwm]::DwmSetWindowAttribute($hwnd, 33, [ref]$tercih, 4)
        }
    } catch {} # Native frame remains usable on older Windows.
}

function Get-GuvenliPencereKonumu($Kayit, [System.Windows.Rect]$Alan, [double]$MinGenislik, [double]$MinYukseklik) {
    if (-not $Kayit) { return $null }
    try {
        foreach ($ad in 'Left','Top','Width','Height') {
            if ($null -eq $Kayit.$ad) { return $null }
            $v = [double]$Kayit.$ad
            if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) { return $null }
        }
        if ($Kayit.Width -le 0 -or $Kayit.Height -le 0) { return $null }
        $w = [math]::Min($Alan.Width,[math]::Max($MinGenislik,[double]$Kayit.Width))
        $h = [math]::Min($Alan.Height,[math]::Max($MinYukseklik,[double]$Kayit.Height))
        $x = [math]::Max($Alan.Left,[math]::Min([double]$Kayit.Left,$Alan.Right-$w))
        $y = [math]::Max($Alan.Top,[math]::Min([double]$Kayit.Top,$Alan.Bottom-$h))
        [pscustomobject]@{Left=$x;Top=$y;Width=$w;Height=$h;Maximized=($Kayit.Maximized -is [bool] -and $Kayit.Maximized)}
    } catch { return $null }
}

function Get-PencereKayitYolu {
    Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Uptoday\Pencere.json'
}

function Save-PencereKonumu([System.Windows.Window]$Pencere) {
    try {
        $r = $Pencere.RestoreBounds
        if ($r.IsEmpty -or $r.Width -le 0 -or $r.Height -le 0) { return }
        $yol = Get-PencereKayitYolu
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $yol))
        $temp = "$yol.$([guid]::NewGuid().ToString('N')).tmp"
        $json = @{Left=$r.Left;Top=$r.Top;Width=$r.Width;Height=$r.Height;Maximized=($Pencere.WindowState -eq 'Maximized')} | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($temp,$json,[Text.Encoding]::UTF8)
        if ([IO.File]::Exists($yol)) { [IO.File]::Replace($temp,$yol,[NullString]::Value) } else { [IO.File]::Move($temp,$yol) }
    } catch {} # Window placement is optional, not a maintenance setting.
}

$Pencere.Add_SourceInitialized({ param($sender,$eventArgs) Set-YuvarlakPencere $sender })

function Invoke-GecisAnimasyonu([System.Windows.UIElement]$Eleman, [double]$Baslangic = 0.9, [int]$Sure = 125) {
    if (-not $Eleman.IsVisible -or -not [System.Windows.SystemParameters]::ClientAreaAnimation -or [System.Windows.SystemParameters]::HighContrast) { return }
    $anim = [System.Windows.Media.Animation.DoubleAnimation]::new($Baslangic, 1.0, [System.Windows.Duration]::new([timespan]::FromMilliseconds($Sure)))
    $anim.FillBehavior = [System.Windows.Media.Animation.FillBehavior]::Stop
    $Eleman.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $anim)
}

foreach ($nesne in ([System.Collections.IDictionary]$UI).Values) {
    if ($nesne -is [System.Windows.Controls.Button] -or $nesne -is [System.Windows.Controls.RadioButton]) {
        $nesne.Add_MouseEnter({ param($sender,$eventArgs) if ($sender.IsEnabled) { Invoke-GecisAnimasyonu $sender 0.91 110 } })
    }
}

function New-UptodayDialog([string]$Metin, [string]$Ikon = 'Information', [switch]$Onay) {
    $d = [System.Windows.Window]::new()
    $d.Title = 'Uptoday'
    if ($Pencere.IsVisible) { $d.Owner = $Pencere }
    $d.WindowStartupLocation = 'CenterOwner'
    $d.ShowInTaskbar = $false
    $d.ResizeMode = 'NoResize'
    $d.SizeToContent = 'Height'
    $alan = [System.Windows.SystemParameters]::WorkArea
    $d.Width = [math]::Min(520, $alan.Width)
    $d.MaxHeight = [math]::Min(650, $alan.Height)
    $d.Background = Get-Firca '#F3F6FA'
    $d.FontFamily = $Pencere.FontFamily
    $d.FontSize = 15
    $d.UseLayoutRounding = $true
    $d.SnapsToDevicePixels = $true
    [System.Windows.Media.TextOptions]::SetTextFormattingMode($d,'Display')
    [System.Windows.Media.TextOptions]::SetTextHintingMode($d,'Fixed')
    $d.Foreground = Get-Firca '#1E293B'
    $d.Add_SourceInitialized({ param($sender,$eventArgs) Set-YuvarlakPencere $sender })
    $panel = [System.Windows.Controls.DockPanel]::new()
    $panel.Margin = [System.Windows.Thickness]::new(18)
    $buttons = [System.Windows.Controls.StackPanel]::new()
    $buttons.Orientation = 'Horizontal'
    $buttons.HorizontalAlignment = 'Right'
    $buttons.Margin = [System.Windows.Thickness]::new(0,14,0,0)
    [System.Windows.Controls.DockPanel]::SetDock($buttons,'Bottom')
    [void]$panel.Children.Add($buttons)
    $ok = [System.Windows.Controls.Button]::new()
    $ok.Content = if ($Onay) { 'Evet' } else { 'Tamam' }
    $ok.Style = $Pencere.FindResource('AnaDugme')
    $ok.IsDefault = -not $Onay
    $ok.Add_Click({ param($sender,$eventArgs) [System.Windows.Window]::GetWindow($sender).DialogResult = $true })
    [void]$buttons.Children.Add($ok)
    $no = $null
    if ($Onay) {
        $no = [System.Windows.Controls.Button]::new()
        $no.Content = 'Hayır'
        $no.Style = $Pencere.FindResource('IkincilDugme')
        $no.Margin = [System.Windows.Thickness]::new(8,0,0,0)
        $no.IsDefault = $true
        $no.IsCancel = $true
        [void]$buttons.Children.Add($no)
        $d.Add_Loaded({ param($sender,$eventArgs) $cancel = $sender.Content.Children[0].Children[1]; [void]$cancel.Focus() })
    }
    $card = [System.Windows.Controls.Border]::new()
    $card.Style = $Pencere.FindResource('Kart')
    $body = [System.Windows.Controls.DockPanel]::new()
    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Style = $Pencere.FindResource('KartBaslik')
    $title.Text = switch ($Ikon) { 'Error' { 'İşlem hatası' } 'Warning' { 'Dikkat' } 'Question' { 'Onay gerekiyor' } default { 'Bilgilendirme' } }
    [System.Windows.Controls.DockPanel]::SetDock($title,'Top')
    [void]$body.Children.Add($title)
    $scroll = [System.Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = 'Auto'
    $scroll.MaxHeight = [math]::Max(80, $d.MaxHeight - 200)
    $message = [System.Windows.Controls.TextBlock]::new()
    $message.Text = $Metin
    $message.TextWrapping = 'Wrap'
    $message.LineHeight = 23
    $scroll.Content = $message
    [void]$body.Children.Add($scroll)
    $card.Child = $body
    [void]$panel.Children.Add($card)
    $d.Content = $panel
    [pscustomobject]@{ Window=$d; Yes=$ok; No=$no; Message=$message }
}

function Show-Kutu([string]$Metin, [string]$Ikon = 'Information') {
    if ([System.Windows.SystemParameters]::HighContrast) {
        [void][System.Windows.MessageBox]::Show($Pencere, $Metin, 'Uptoday', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]$Ikon)
        return
    }
    try { $d = New-UptodayDialog $Metin $Ikon; [void]$d.Window.ShowDialog() }
    catch { [void][System.Windows.MessageBox]::Show($Pencere, $Metin, 'Uptoday', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]$Ikon) }
}

function Confirm-Kutu([string]$Metin, [switch]$Tehlikeli) {
    $ikon = if ($Tehlikeli) { 'Warning' } else { 'Question' }
    if (-not [System.Windows.SystemParameters]::HighContrast) {
        try { $d = New-UptodayDialog $Metin $ikon -Onay; return ($d.Window.ShowDialog() -eq $true) }
        catch {}
    }
    $c = [System.Windows.MessageBox]::Show($Pencere, $Metin, 'Uptoday', [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]$ikon, [System.Windows.MessageBoxResult]::No)
    return ($c -eq [System.Windows.MessageBoxResult]::Yes)
}

function Write-HataGunlugu([string]$Metin) {
    try { Add-Content -Path (Join-Path (Get-RaporKlasoru) 'Hata.log') -Value "$(Get-Date -Format 's')  $Metin" -Encoding UTF8 } catch {}
}

# Olay işleyicilerinde oluşan hataları yakalar, kullanıcıya gösterir ve kaydeder.
function Invoke-Guvenli([scriptblock]$Blok) {
    try { & $Blok }
    catch {
        [void](Send-HataRaporu -Bolum Arayuz -Kod $_.Exception.HResult)
        Write-HataGunlugu ($_ | Out-String)
        Show-Kutu "Beklenmeyen bir hata oluştu:`n`n$($_.Exception.Message)`n`nSorun sürerse bu mesajın ekran görüntüsünü geliştiriciye gönderin." 'Error'
    }
}

# Yönetici olarak çalışan programdan adres/dosya açmak bazen "ilişkilendirilmiş uygulama yok" hatası verir;
# explorer.exe üzerinden açınca normal kullanıcı yetkisiyle açılır.
function Open-Adres([string]$Adres) {
    Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$Adres`""
}

function New-Metin([string]$Metin, [string]$Renk = '#1A1A1A', [double]$Boyut = 12, [string]$Kalinlik = 'Normal') {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $Metin
    $t.Foreground = Get-Firca $Renk
    $t.FontSize = $Boyut + 2
    $t.FontWeight = $Kalinlik
    $t.TextWrapping = 'Wrap'
    return $t
}
function New-Ikon([int]$Kod, [string]$Renk, [double]$Boyut = 14) {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.FontFamily = 'Segoe MDL2 Assets'
    $t.Text = [string][char]$Kod
    $t.Foreground = Get-Firca $Renk
    $t.FontSize = [math]::Max(14,$Boyut)
    return $t
}

# ------------------------------------------------------------ Arka plan işleri --
$Sync = [hashtable]::Synchronized(@{
    Kuyruk    = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    Sonuc     = $null
    Hata      = $null
    Parametre = $null
})
$script:Is = $null

$IsOnEki = @'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$ErrorActionPreference = 'Continue'
Import-Module $MotorYolu -Force -DisableNameChecking -ErrorAction Stop
Initialize-Bakim -Kok $Kok -Veri $VeriKoku -KorumaAtla -Cikis { param($o) $Sync.Kuyruk.Enqueue($o) }
$P = $Sync.Parametre
'@

function Start-Is {
    param([string]$Baslik, [scriptblock]$Kod, $Parametre = $null, [scriptblock]$Bitince = $null)
    if ($script:Is) { Show-Kutu 'Şu anda başka bir işlem sürüyor. Lütfen bitmesini bekleyin.' 'Warning'; return $false }

    $Sync.Sonuc = $null; $Sync.Hata = $null; $Sync.Parametre = $Parametre; $Sync.WingetYok = $false
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $Sync)
    $rs.SessionStateProxy.SetVariable('MotorYolu', $MotorYolu)
    $rs.SessionStateProxy.SetVariable('Kok', $Kok)
    $rs.SessionStateProxy.SetVariable('VeriKoku', (Get-VeriKlasoru))

    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $betik = "try {`n" + $IsOnEki + "`n" + $Kod.ToString() + "`n} catch { `$Sync.Hata = (`$_ | Out-String); [void](Send-HataRaporu -Bolum ArkaPlan -Kod `$_.Exception.HResult) }"
    [void]$ps.AddScript($betik)

    $script:Is = @{ PS = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); Bitince = $Bitince; Baslik = $Baslik; Durduruldu = $false }
    Set-Mesgul $true $Baslik
    return $true
}

function Stop-Is {
    if (-not $script:Is) { return }
    $script:Is.Durduruldu = $true
    $UI.DurumMetni.Text = 'Durduruluyor... (çalışan Windows aracı kendi adımını bitirince durur)'
    $UI.BtnDurdur.IsEnabled = $false
    [void]$script:Is.PS.BeginStop($null, $null)
}

# Durdurulan / hata veren işin sayfasında "taranıyor..." yazısı takılı kalmasın: iş başlığı -> özet metni
$script:IsOzetleri = @{
    'Uygulamalar taranıyor' = 'UygulamaOzet'; 'Uygulamalar güncelleniyor' = 'UygulamaOzet'
    'Kurulu uygulamalar taranıyor' = 'KuruluOzet'; 'Uygulama kaldırılıyor' = 'KuruluOzet'
    'Gelişmiş temizlik taraması' = 'TemizlikOzet'; 'Gelişmiş temizlik uygulanıyor' = 'TemizlikOzet'
    'Gereksiz uygulamalar taranıyor' = 'GereksizOzet'; 'Uygulamalar kaldırılıyor' = 'GereksizOzet'
    'Başlangıç programları okunuyor' = 'BaslangicOzet'; 'Sistem denetimi' = 'SistemDenetimOzet'
}
# Bitince Genel Bakış'taki bilgiyi eskiten işler (disk alanı, kurulu yazılım, güncellemeler)
$script:DurumDegistirenIsler = @('Bakım', 'Uygulamalar güncelleniyor', 'Uygulama kaldırılıyor', 'Uygulamalar kaldırılıyor', 'Gelişmiş temizlik uygulanıyor', 'Klasör siliniyor', 'Başlangıç kalıntısı kaldırılıyor')

function Complete-Is {
    $is = $script:Is
    $script:Is = $null
    try {
        try { [void]$is.PS.EndInvoke($is.Handle) } catch { if (-not $is.Durduruldu) { $Sync.Hata = ($_ | Out-String) } }
        try { $is.PS.Dispose(); $is.Runspace.Close(); $is.Runspace.Dispose() } catch {}
        Receive-Kuyruk
    } finally { Set-Mesgul $false }   # ne olursa olsun düğmeler kilitli kalmasın
    if ($is.Baslik -in $script:DurumDegistirenIsler) { $script:SonOzetZamani = [datetime]::MinValue }

    if ($is.Durduruldu -or $Sync.Hata) {
        $ozet = $script:IsOzetleri[$is.Baslik]
        if ($ozet) { $UI[$ozet].Text = if ($is.Durduruldu) { 'İşlem durduruldu. Yeniden denemek için tarayın.' } else { 'İşlem tamamlanamadı. Yeniden deneyin.' } }
    }
    if ($is.Durduruldu) {
        Add-LogSatiri ([pscustomobject]@{ Tur = 'UYARI'; Metin = 'İşlem kullanıcı tarafından durduruldu.'; Zaman = Get-Date })
        if ($is.Baslik -eq 'Bakım') { Show-BakimSonucKarti $null Durduruldu }
        if ($is.Baslik -eq 'Donanım ayrıntıları') { $UI.DonanimOzet.Text = 'Tarama durduruldu.'; Restore-DonanimTablosu }
        if ($is.Baslik -eq 'Sistem bilgileri okunuyor') { $script:SonOzetZamani = [datetime]::MinValue; $UI.PuanBaslik.Text = 'Okuma durduruldu'; $UI.PuanAciklama.Text = '"Yenile"ye basarak yeniden okuyabilirsiniz.' }
        if ($is.Baslik -eq 'Uygulamalar kaldırılıyor') { Start-GereksizTarama }
        elseif ($is.Baslik -eq 'Uygulama kaldırılıyor') { Show-Kutu 'Bekleme durduruldu. Harici yükleyici hâlâ çalışıyor olabilir; tamamlanınca listeyi yeniden tarayın.' 'Warning'; Start-KuruluTarama }
        elseif ($is.Baslik -eq 'Gelişmiş temizlik uygulanıyor') { Start-TemizlikTarama }
        return
    }
    if ($Sync.Hata) {
        Write-HataGunlugu $Sync.Hata
        $ilkSatir = ("$($Sync.Hata)" -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
        Add-LogSatiri ([pscustomobject]@{ Tur = 'HATA'; Metin = "Beklenmeyen hata: $ilkSatir"; Zaman = Get-Date })
        Show-Kutu "İşlem sırasında beklenmeyen bir hata oluştu:`n`n$ilkSatir`n`nAyrıntılar: $(Join-Path (Get-RaporKlasoru) 'Hata.log')" 'Error'
        if ($is.Baslik -eq 'Bakım') { Show-BakimSonucKarti $null Hata }
        if ($is.Baslik -eq 'Sistem denetimi') { $UI.SistemDenetimOzet.Text = 'Denetim tamamlanamadı.' }
        if ($is.Baslik -eq 'Donanım ayrıntıları') { $UI.DonanimOzet.Text = 'Tarama tamamlanamadı. Önceki kayıt korundu.' }
        if ($is.Baslik -eq 'Sistem bilgileri okunuyor') { $UI.PuanBaslik.Text = 'Sistem bilgileri okunamadı'; $UI.PuanAciklama.Text = '"Yenile"ye basarak yeniden deneyin.'; $UI.PuanMetin.Text = '--'; $UI.PuanHalka.Stroke = Get-Firca '#9CA3AF' }
        return
    }
    if ($is.Bitince) { Invoke-Guvenli $is.Bitince }
    # Genel Bakış açıkken bilgisi eskidiyse hemen yenile
    if (-not $script:Is -and $UI.SayfaGenel.IsVisible -and $script:SonOzetZamani -eq [datetime]::MinValue) { Start-SistemOzeti }
}

$script:IslemDugmeleri = @('BtnTamBakim', 'BtnBakimBaslat', 'BtnUygulamaTara', 'BtnUygulamaGuncelle', 'BtnAra', 'BtnKlasorSil', 'BtnSistemDenetimi', 'BtnGelismisKalinti', 'BtnBaslangicAc', 'BtnBaslangicKapat', 'BtnGuncellemeIndir', 'BtnDonanimTara',
                           'BtnGereksizTara', 'BtnGereksizKaldir', 'BtnBaslangicTara', 'BtnGuncellemeDenetle', 'BtnOzetYenile', 'BtnHataTest', 'BtnDiskIncele', 'BtnTemizlikTara', 'BtnKuruluTara', 'BtnYenidenBaslat')
function Set-Mesgul([bool]$Mesgul, [string]$Metin = '') {
    foreach ($d in $script:IslemDugmeleri) { $UI[$d].IsEnabled = -not $Mesgul }
    $UI.BakimAdimSecim.IsEnabled = -not ($Mesgul -and $script:Is -and $script:Is.Baslik -eq 'Bakım')
    Update-KalintiSilDugmesi
    Update-TemizlikSecim
    Update-KuruluSecim
    Update-GereksizSecim
    # Windows araçları işlemlerle çakışmaz; yalnızca geri yükleme noktası (işlem başlatır) kapatılır
    foreach ($d in $UI.AracPanel.Children) { if ("$($d.Tag)" -eq 'geriyukleme') { $d.IsEnabled = -not $Mesgul } }
    if ($script:FarkliHesap) { foreach ($d in $script:KisiselDugmeler) { $UI[$d].IsEnabled = $false } }
    $UI.BtnDurdur.IsEnabled = $true
    # Süren işlem kutusu başlık bandında; boştayken gizli
    $UI.IsKutusu.Visibility = if ($Mesgul) { 'Visible' } else { 'Collapsed' }
    $UI.DurumIlerleme.IsIndeterminate = $true
    $UI.DurumMetni.Text = if ($Mesgul) { "$Metin..." } else { '' }
}

# ------------------------------------------------------------ İşlem kaydı -------
$script:TurStili = @{
    OK    = @(0xE73E, '#16A34A')
    UYARI = @(0xE7BA, '#D97706')
    HATA  = @(0xEA39, '#DC2626')
    NOT   = @(0xE946, '#7C3AED')
    BILGI = @(0xE76C, '#9CA3AF')
    HAM   = @(0xE756, '#9CA3AF')
    ADIM  = @(0xE768, '#0D9488')
    ADIMSONUC = @(0xE73E, '#64748B')
}

function Add-LogSatiri($o) {
    $stil = $script:TurStili[$o.Tur]
    if (-not $stil) { $stil = $script:TurStili['BILGI'] }
    if ($o.Tur -eq 'ADIMSONUC') {
        $stil = if ($o.Metin -like '*Hata bildirildi') { @(0xEA39,'#DC2626') } elseif ($o.Metin -like '*Uyarıyla tamamlandı') { @(0xE7BA,'#D97706') } else { @(0xE73E,'#16A34A') }
    }

    $izgara = New-Object System.Windows.Controls.Grid
    foreach ($g in 22, 62) { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new($g); $izgara.ColumnDefinitions.Add($c) }
    $izgara.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition))

    $ikon = New-Ikon $stil[0] $stil[1] 12
    $ikon.Margin = '0,3,0,0'
    $zaman = New-Metin ((Get-Date $o.Zaman).ToString('HH:mm:ss')) '#9CA3AF' 11
    $zaman.Margin = '0,2,0,0'
    [System.Windows.Controls.Grid]::SetColumn($zaman, 1)

    $renk = '#111827'
    if ($o.Tur -eq 'HAM') { $renk = '#6B7280' } elseif ($o.Tur -eq 'BILGI') { $renk = '#374151' }
    $metin = New-Metin $o.Metin $renk 12
    if ($o.Tur -eq 'HAM') { $metin.FontFamily = 'Consolas'; $metin.FontSize = 14 }
    if ($o.Tur -eq 'ADIM') { $metin.FontWeight = 'SemiBold'; $metin.FontSize = 15; $metin.Foreground = Get-Firca '#0F1E3D' }
    if ($o.Tur -eq 'HATA') { $metin.Foreground = Get-Firca '#B91C1C' }
    [System.Windows.Controls.Grid]::SetColumn($metin, 2)

    [void]$izgara.Children.Add($ikon); [void]$izgara.Children.Add($zaman); [void]$izgara.Children.Add($metin)

    $oge = New-Object System.Windows.Controls.ListBoxItem
    $oge.Content = $izgara
    $oge.Tag = $o.Tur
    $oge.HorizontalContentAlignment = 'Stretch'
    $oge.Padding = if ($o.Tur -eq 'ADIM') { '2,8,2,3' } else { '2,1,2,1' }
    if ($o.Tur -eq 'HAM' -and -not $UI.AyrintiGoster.IsChecked) { $oge.Visibility = 'Collapsed' }

    [void]$UI.LogListe.Items.Add($oge)
    while ($UI.LogListe.Items.Count -gt 4000) { $UI.LogListe.Items.RemoveAt(0) }
}

function Show-MesajNesnesi($o) {
    switch ($o.Tur) {
        'ILERLEME' {
            $UI.BakimAdimMetni.Text = $o.Metin
            $belirsiz = $o.Yuzde -lt 0
            $UI.BakimIlerleme.IsIndeterminate = $belirsiz
            $UI.DurumIlerleme.IsIndeterminate = $belirsiz
            if ($belirsiz) { $UI.BakimYuzdeMetni.Text = '' }
            else {
                $UI.BakimIlerleme.Value = [math]::Max(0,$o.Yuzde)
                $UI.DurumIlerleme.Value = [math]::Max(0,$o.Yuzde)
                $UI.BakimYuzdeMetni.Text = "%$([math]::Round([math]::Max(0,$o.Yuzde)))"
            }
            if (-not $script:Is.Durduruldu) { $UI.DurumMetni.Text = "Bakım · $($o.Metin)" }
        }
        default {
            Add-LogSatiri $o
            if ($o.Tur -ne 'HAM' -and $script:Is -and -not $script:Is.Durduruldu) {
                $on = if ($script:Is.Baslik -eq 'Bakım') { "Bakım · $($UI.BakimAdimMetni.Text)" } else { $script:Is.Baslik }
                $UI.DurumMetni.Text = "$on  —  $($o.Metin)"
            }
        }
    }
}

function Receive-Kuyruk {
    $o = $null; $n = 0
    while ($n -lt 80 -and $Sync.Kuyruk.TryDequeue([ref]$o)) { Show-MesajNesnesi $o; $n++ }
    if ($n -gt 0 -and $UI.SayfaBakim.IsVisible -and $UI.LogListe.Items.Count -gt 0) {
        for ($i = $UI.LogListe.Items.Count - 1; $i -ge 0; $i--) {
            if ($UI.LogListe.Items[$i].Visibility -eq 'Visible') { $UI.LogListe.ScrollIntoView($UI.LogListe.Items[$i]); break }
        }
    }
}

$Zamanlayici = New-Object System.Windows.Threading.DispatcherTimer
$Zamanlayici.Interval = [TimeSpan]::FromMilliseconds(150)
$Zamanlayici.Add_Tick({
    try {
        Receive-Kuyruk
        if ($script:Is -and $script:Is.Baslik -eq 'Bakım' -and $script:BakimBaslangic) {
            $sure = (Get-Date) - $script:BakimBaslangic
            $UI.BakimSureMetni.Text = "Geçen süre: $([int][math]::Floor($sure.TotalMinutes)) dk $($sure.Seconds) sn"
        }
        if ($script:Is -and $script:Is.Handle.IsCompleted -and $Sync.Kuyruk.IsEmpty) { Complete-Is }
        if ($script:SurumDenetimi -and $script:SurumDenetimi.Handle.IsCompleted) { Complete-SurumDenetimi }
    } catch { Write-HataGunlugu ($_ | Out-String) }
})

# ------------------------------------------------------------ Sayfalar ----------
$script:Sayfalar = [ordered]@{
    Genel    = @('SayfaGenel',    'Genel Bakış',  'Bilgisayarınızın genel durumu', 0xE80F)
    Bakim    = @('SayfaBakim',    'Bakım',        'Güncelleme, sağlık kontrolü ve temizlik', 0xE90F)
    Uygulama = @('SayfaUygulama', 'Uygulamalar',  'Kurulu uygulamalar, güncellemeler ve kaldırma', 0xE71D)
    Baslangic = @('SayfaBaslangic', 'Başlangıç',  'Bilgisayarla birlikte açılan programlar', 0xE7E8)
    Arac     = @('SayfaArac',     'Araçlar',      'Gereksiz uygulamalar, temizlik ve Windows araçları', 0xE721)
    Donanim  = @('SayfaDonanim',  'Donanım',      'Bilgisayarınızın temel donanım bileşenleri', 0xE950)
    Rapor    = @('SayfaRapor',    'Raporlar',     'Önceki bakımların raporları', 0xE8A5)
    Ayar     = @('SayfaAyar',     'Ayarlar',      'Otomatik bakım ve seçenekler', 0xE713)
}
$script:SonOzetZamani = [datetime]::MinValue

function Show-Sayfa([string]$Ad) {
    $yeniSayfa = $UI[$script:Sayfalar[$Ad][0]]
    $degisti = $yeniSayfa.Visibility -ne 'Visible'
    foreach ($k in $script:Sayfalar.Keys) {
        $UI[$script:Sayfalar[$k][0]].Visibility = if ($k -eq $Ad) { 'Visible' } else { 'Collapsed' }
    }
    if ($degisti) { Invoke-GecisAnimasyonu $yeniSayfa 0.88 150 }
    $UI.SayfaBaslik.Text   = $script:Sayfalar[$Ad][1]
    $UI.SayfaAciklama.Text = $script:Sayfalar[$Ad][2]
    $UI.SayfaIkon.Text     = [string][char]$script:Sayfalar[$Ad][3]
    switch ($Ad) {
        'Genel' { if (-not $script:Is -and $script:SonOzetZamani -eq [datetime]::MinValue) { Start-SistemOzeti } }   # yalnızca bir işlem durumu değiştirdiyse yeniden oku
        'Rapor' { Update-RaporListesi }
        'Donanim' { if (-not $script:Is -or $script:Is.Baslik -ne 'Donanım ayrıntıları') { Restore-DonanimTablosu } }
        'Baslangic' { if (-not $script:BaslangicTablosu) { Start-BaslangicTarama } }
        'Ayar'  { Update-AyarSayfasi }
    }
}

# ------------------------------------------------------------ Genel Bakış -------
function Start-SistemOzeti {
    [void](Start-Is -Baslik 'Sistem bilgileri okunuyor' -Kod { $Sync.Sonuc = Get-SistemOzeti } -Bitince { Update-GenelBakis $Sync.Sonuc })
}

# Günlük sürüm denetimi ayrı bir arka plan işinde: özet internet yanıtını beklemez, işlem yuvasını da tutmaz
$script:SurumDenetimi = $null
function Start-SurumDenetimi {
    $ss = [hashtable]::Synchronized(@{ Kuyruk = (New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'); Parametre = $null; YeniSurum = $null })
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $ss)
    $rs.SessionStateProxy.SetVariable('MotorYolu', $MotorYolu)
    $rs.SessionStateProxy.SetVariable('Kok', $Kok)
    $rs.SessionStateProxy.SetVariable('VeriKoku', (Get-VeriKlasoru))
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($IsOnEki + "`ntry { `$Sync.YeniSurum = Get-YeniSurum } catch { `$Sync.YeniSurum = `$null }")   # günde bir kez, internet yoksa sessizce geçer
    $script:SurumDenetimi = @{ PS = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); Sync = $ss }
}
function Complete-SurumDenetimi {
    $d = $script:SurumDenetimi; $script:SurumDenetimi = $null
    try { [void]$d.PS.EndInvoke($d.Handle) } catch {}
    try { $d.PS.Dispose(); $d.Runspace.Close(); $d.Runspace.Dispose() } catch {}
    Show-GuncellemeBandi $d.Sync.YeniSurum
}

function New-DurumSatiri([int]$Ikon, [string]$Renk, [string]$Baslik, [string]$Deger) {
    $g = New-Object System.Windows.Controls.Grid
    $g.Margin = '0,0,0,6'
    foreach ($w in 'Auto', '*', '*') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new(1, $(if ($w -eq '*') { 'Star' } else { 'Auto' })); $g.ColumnDefinitions.Add($c) }
    $i = New-Ikon $Ikon $Renk 13; $i.Margin = '0,1,8,0'
    $b = New-Metin $Baslik '#1A1A1A'
    $d = New-Metin $Deger $Renk 12 'SemiBold'; $d.TextAlignment = 'Right'; $d.Margin = '12,0,0,0'
    [System.Windows.Controls.Grid]::SetColumn($b, 1); [System.Windows.Controls.Grid]::SetColumn($d, 2)
    [void]$g.Children.Add($i); [void]$g.Children.Add($b); [void]$g.Children.Add($d)
    return $g
}

function Set-DonanimTablosu($Liste) {
    $UI.DonanimPanel.Children.Clear()
    $UI.DonanimPanel.RowDefinitions.Clear()
    $UI.DonanimEkPanel.Children.Clear()
    $sira = @('İşlemci','Ekran kartları','RAM modülleri','Fiziksel depolama','Anakart','BIOS / UEFI','Monitörler','Pil')
    $ekler = @('Ağ bağdaştırıcıları','Ses aygıtları')
    $gruplar = @($Liste | Where-Object { $_ -and $_.Baslik -ne 'Bağlı donanımlar ve denetleyiciler' -and -not ($_.Baslik -eq 'Pil' -and $_.Durum -eq 'Bulunamadı') })
    $ana = @($gruplar | Where-Object { $_.Baslik -notin $ekler } | Sort-Object { $n = $sira.IndexOf($_.Baslik); if ($n -lt 0) { 99 } else { $n } })
    $i = 0
    foreach ($grup in @($ana + @($gruplar | Where-Object { $_.Baslik -in $ekler }))) {
        $ek = $grup.Baslik -in $ekler
        $panel = New-Object System.Windows.Controls.StackPanel
        if (-not $ek) {
            $baslik = New-Metin $grup.Baslik '#0F766E' 13 'SemiBold'
            $baslik.Margin = '0,0,0,3'
            [void]$panel.Children.Add($baslik)
        }
        if ($grup.Durum -ne 'Tamam') {
            [void]$panel.Children.Add((New-Metin $grup.Durum '#6B7280'))
        } else {
            foreach ($d in @($grup.Kayitlar)) {
                $satir = New-Object System.Windows.Controls.StackPanel; $satir.Margin = '0,0,0,2'
                [void]$satir.Children.Add((New-Metin $d.Ad '#111827' 12 'SemiBold'))
                if ($d.Bilgi) { [void]$satir.Children.Add((New-Metin $d.Bilgi '#475569' 11)) }
                [void]$panel.Children.Add($satir)
            }
        }
        if ($ek) {
            $kart = New-Object System.Windows.Controls.Expander
            $kart.Header = $grup.Baslik
            $kart.IsExpanded = $false
            $kart.Margin = '3,0,3,4'; $kart.Padding = '8,5'
            $kart.BorderBrush = Get-Firca '#E5E7EB'; $kart.BorderThickness = '1'; $kart.Background = Get-Firca '#FFFFFF'
            $kaydir = New-Object System.Windows.Controls.ScrollViewer
            $kaydir.MaxHeight = 120; $kaydir.VerticalScrollBarVisibility = 'Auto'
            $panel.Margin = '8,4,8,4'; $kaydir.Content = $panel
            $kart.Content = $kaydir
            [void]$UI.DonanimEkPanel.Children.Add($kart)
        } else {
            $kart = New-Object System.Windows.Controls.Border
            $kart.Margin = '3,0,3,6'; $kart.Padding = '10,6'
            $kart.CornerRadius = '10'; $kart.BorderBrush = Get-Firca '#E2E8F0'; $kart.BorderThickness = '1'; $kart.Background = Get-Firca '#FFFFFF'
            $kart.Child = $panel
            $satirNo = [int][math]::Floor($i / 2)
            if (($i % 2) -eq 0) {
                $row = New-Object System.Windows.Controls.RowDefinition; $row.Height = 'Auto'
                $UI.DonanimPanel.RowDefinitions.Add($row)
            }
            [System.Windows.Controls.Grid]::SetRow($kart,$satirNo)
            [System.Windows.Controls.Grid]::SetColumn($kart,($i % 2))
            [void]$UI.DonanimPanel.Children.Add($kart)
            $i++
        }
    }
    $eksik = @($Liste | Where-Object { $_.Durum -eq 'Doğrulanamadı' }).Count
    $UI.DonanimOzet.Text = if ($eksik) { 'Tarama tamamlandı; bazı bileşenler doğrulanamadı.' } else { 'Donanım bilgileri okundu.' }
}

function Restore-DonanimTablosu {
    $kayit = Get-DonanimKaydi
    if ($kayit) {
        Set-DonanimTablosu $kayit.Liste
        $UI.DonanimOzet.Text += ' Son tarama: ' + ([datetime]::Parse($kayit.Tarih)).ToString('dd.MM.yyyy HH:mm')
        $UI.BtnDonanimTara.Content = 'Yeniden tara'
    }
}

function Start-DonanimTarama {
    if ($script:Is) { return }
    $UI.DonanimOzet.Text = 'Donanım bilgileri okunuyor...'
    [void](Start-Is -Baslik 'Donanım ayrıntıları' -Kod {
        $liste = @(Get-DonanimAyrintilari)
        if (-not ($liste | Where-Object { $_.Durum -eq 'Tamam' })) { throw 'Donanım sorguları sonuç vermedi.' }
        $Sync.Sonuc = Save-DonanimKaydi $liste
    } -Bitince {
        Set-DonanimTablosu $Sync.Sonuc.Liste
        $UI.DonanimOzet.Text += ' Son tarama: ' + ([datetime]::Parse($Sync.Sonuc.Tarih)).ToString('dd.MM.yyyy HH:mm')
        $UI.BtnDonanimTara.Content = 'Yeniden tara'
    })
}

function Update-GenelBakis($o) {
    if (-not $o) { return }
    $script:SonOzetZamani = Get-Date
    $UI.OzetZamani.Text = 'Son okuma: ' + $script:SonOzetZamani.ToString('HH:mm')

    # Sağlık puanı
    $UI.PuanMetin.Text = "$($o.Puan)"
    if ($o.Puan -ge 85)     { $renk = '#14B8A6'; $baslik = 'Sisteminiz iyi durumda' }
    elseif ($o.Puan -ge 65) { $renk = '#D97706'; $baslik = 'Birkaç konuya dikkat edin' }
    else                    { $renk = '#DC2626'; $baslik = 'Bakım gerekiyor' }
    $UI.PuanHalka.Stroke = Get-Firca $renk
    $oran = [math]::Max(0,[math]::Min(100,[double]$o.Puan)) / 100
    $UI.PuanHalka.Visibility = if ($oran -gt 0) { 'Visible' } else { 'Collapsed' }
    $dash = [System.Windows.Media.DoubleCollection]::new()
    if ($oran -lt 1) { $dash.Add([math]::Max(0.01,31.86*$oran)); $dash.Add([math]::Max(0.01,31.86*(1-$oran))) }
    $UI.PuanHalka.StrokeDashArray = $dash
    $UI.PuanMetin.Foreground = Get-Firca $renk
    $UI.PuanBaslik.Text = $baslik
    $sayi = @($o.Oneriler).Count
    $eksik = ($null -eq $o.DefenderAcik) -or (-not @($o.FizikselDisk).Count) -or (@($o.FizikselDisk | Where-Object { $_.Saglik -notin 'Healthy','Warning','Unhealthy' }).Count -gt 0)
    $UI.PuanAciklama.Text = if ($sayi) { "$sayi dikkat edilmesi gereken durum var." } else { 'Denetlenen alanlarda dikkat gerektiren durum görülmedi.' }
    if ($eksik) { $UI.PuanAciklama.Text += ' Bazı sağlık bilgileri doğrulanamadı.' }
    if ($sayi -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = 'İncelenecek durumlar var' }
    elseif ($eksik -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = 'Denetim kısmen tamamlandı' }

    # Son bakım
    if ($o.SonBakim -and ($o.SonBakim.Tarih -as [datetime])) {
        $t = [datetime]$o.SonBakim.Tarih
        $gun = [int]((Get-Date).Date - $t.Date).TotalDays
        $once = if ($gun -eq 0) { 'bugün' } elseif ($gun -eq 1) { 'dün' } else { "$gun gün önce" }
        $UI.SonBakimMetni.Text = "$($t.ToString('dd.MM.yyyy HH:mm')) ($once)"
        $UI.SonBakimDetay.Text = Get-SonBakimOzetMetni $o.SonBakim
        $script:SonRapor = if ($o.SonBakim.Rapor -and (Get-VeriKlasoru) -and "$($o.SonBakim.Rapor)".StartsWith((Get-RaporKlasoru) + '\', [StringComparison]::OrdinalIgnoreCase)) { $o.SonBakim.Rapor } else { $null }   # yalnızca Raporlar klasöründeki dosya açılır
        $UI.BtnSonRaporGenel.Visibility = if ($script:SonRapor -and (Test-Path -LiteralPath $script:SonRapor -PathType Leaf)) { 'Visible' } else { 'Collapsed' }
    } else {
        $UI.SonBakimMetni.Text = 'Henüz bakım yapılmadı'
        $UI.SonBakimDetay.Text = 'İlk bakım 20-60 dakika sürebilir.'
        $script:SonRapor = $null
        $UI.BtnSonRaporGenel.Visibility = 'Collapsed'
    }

    # Sistem
    $UI.BilgiIsletim.Text    = "$($o.Isletim) · derleme $($o.Derleme)"
    $UI.BilgiModel.Text      = $o.Model
    $UI.BilgiIslemci.Text    = $o.Islemci
    $UI.BilgiBellek.Text     = if ($null -ne $o.RamKullanim) { "$($o.RamGB) GB · %$($o.RamKullanim) kullanımda" } else { "$($o.RamGB) GB · kullanım doğrulanamadı" }
    $UI.BilgiEkranKarti.Text = (@($o.EkranKartlari) -join "`n")
    foreach ($dugme in $UI.AracPanel.Children) {
        if ($dugme.Tag -eq 'intel') {
            $dugme.Visibility = if ($o.IslemciUretici -and @($o.EkranKartlari).Count -gt 0 -and $o.IslemciUretici -notmatch 'Intel' -and -not (@($o.EkranKartlari) -match 'Intel')) { 'Collapsed' } else { 'Visible' }
        }
    }
    $UI.BilgiAcikKalma.Text  = "$($o.AcikGun) gün $($o.AcikSaat) saat önce"


    # Güvenlik ve durum
    $UI.DurumPanel.Children.Clear()
    if ($null -eq $o.DefenderAcik) { $mod = if ($o.DefenderModu -match 'Passive') { 'Pasif mod' } else { 'Doğrulanamadı' }; $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#6B7280' 'Windows Defender' $mod)) | Out-Null }
    elseif ($o.DefenderAcik)       { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#16A34A' 'Windows Defender' 'Açık')) | Out-Null }
    else                           { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#DC2626' 'Windows Defender' 'KAPALI')) | Out-Null }
    if ($null -ne $o.DefenderImzaGun) {
        $r = if ($o.DefenderImzaGun -le 3) { '#16A34A' } else { '#D97706' }
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE895 $r 'Virüs tanımları' $(if ($o.DefenderImzaGun -eq 0) { 'Bugün güncellendi' } else { "$($o.DefenderImzaGun) gün önce" }))) | Out-Null
    }
    if ($o.YenidenBaslat) { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE777 '#D97706' 'Yeniden başlatma' 'Bekleniyor')) | Out-Null }
    else                  { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE777 '#16A34A' 'Yeniden başlatma' 'Gerekmiyor')) | Out-Null }
    if ($o.Haftalik.Kurulu) {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#16A34A' 'Haftalık otomatik bakım' "Açık · $(Get-GunAdi $o.Haftalik.Gun) $($o.Haftalik.Saat)")) | Out-Null
    } else {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#6B7280' 'Haftalık otomatik bakım' 'Kapalı')) | Out-Null
    }

    # Diskler
    $UI.DiskPanel.Children.Clear()
    if (-not @($o.Diskler).Count) { [void]$UI.DiskPanel.Children.Add((New-Metin 'Sürücü kullanım bilgisi alınamadı.' '#6B7280')) }
    foreach ($d in $o.Diskler) {
        $s = New-Object System.Windows.Controls.StackPanel
        $s.Margin = '0,0,0,8'
        $ust = New-Object System.Windows.Controls.Grid
        $sol = New-Metin ("$($d.Harf)  $($d.Etiket)".Trim()) '#1A1A1A' 12 'SemiBold'
        $sag = New-Metin $(if ($null -ne $d.BosGB) { "$($d.BosGB) GB boş / $($d.ToplamGB) GB" } else { 'Boş alan doğrulanamadı' }) '#5F5F5F' 12
        $sag.HorizontalAlignment = 'Right'
        foreach ($w in 'Star','Star') { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = [System.Windows.GridLength]::new(1,$w); $ust.ColumnDefinitions.Add($c) }
        [System.Windows.Controls.Grid]::SetColumn($sag,1)
        $sag.TextAlignment = 'Right'; $sag.Margin = '8,0,0,0'
        [void]$ust.Children.Add($sol); [void]$ust.Children.Add($sag)
        $cubuk = New-Object System.Windows.Controls.ProgressBar
        $cubuk.Style = $Pencere.FindResource('DiskCubugu')
        $cubuk.Minimum = 0; $cubuk.Maximum = 100; $cubuk.Value = [double]$d.DoluYuzde; $cubuk.Margin = '0,3,0,0'
        # Gezgin'deki sürücü çubuğu renkleri
        $alan = Get-DiskAlanDurumu $d.Harf $d.ToplamGB $d.BosGB
        $cubuk.Foreground = Get-Firca $(if ($alan -eq 'Kritik') { '#DC2626' } elseif ($alan -eq 'Az') { '#D97706' } else { '#0EA5E9' })
        if ($null -eq $d.DoluYuzde) { $cubuk.Visibility = 'Collapsed' }
        [void]$s.Children.Add($ust); [void]$s.Children.Add($cubuk)
        [void]$UI.DiskPanel.Children.Add($s)
    }
    foreach ($f in $o.FizikselDisk) {
        $saglikli = $f.Saglik -eq 'Healthy'
        $ek = @()
        if ($f.Sicaklik) { $ek += "$($f.Sicaklik)°C" }
        if ($null -ne $f.Asinma) { $ek += "aşınma %$($f.Asinma)" }
        $sorunlu = $f.Saglik -in 'Warning','Unhealthy'
        $deger = $(if ($saglikli) { 'Sağlıklı' } elseif ($sorunlu) { 'İnceleyin' } else { 'Doğrulanamadı' })
        if ($ek.Count) { $deger += ' · ' + ($ek -join ' · ') }
        [void]$UI.DiskPanel.Children.Add((New-DurumSatiri 0xEDA2 $(if ($saglikli) { '#16A34A' } elseif ($sorunlu) { '#DC2626' } else { '#6B7280' }) $f.Ad $deger))
    }
    if (-not @($o.FizikselDisk).Count) { [void]$UI.DiskPanel.Children.Add((New-Metin 'Fiziksel disk sağlık bilgisi alınamadı.' '#6B7280')) }

    # Öneriler
    $UI.OneriPanel.Children.Clear()
    $UI.OneriKart.Visibility = if ($sayi) { 'Visible' } else { 'Collapsed' }
    if (@($o.Oneriler).Count -eq 0) {
        [void]$UI.OneriPanel.Children.Add((New-DurumSatiri 0xE73E '#16A34A' 'Her şey yolunda, öneri yok.' ''))
    } else {
        foreach ($m in $o.Oneriler) {
            $g = New-Object System.Windows.Controls.DockPanel
            $g.Margin = '0,0,0,6'
            $i = New-Ikon 0xE946 '#D97706' 12; $i.Margin = '0,2,8,0'
            [System.Windows.Controls.DockPanel]::SetDock($i, 'Left')
            [void]$g.Children.Add($i)
            $eylem = Get-OneriEylemi $m
            if ($eylem) {
                $b = New-Object System.Windows.Controls.Button
                $b.Content = $eylem[0]; $b.Tag = $eylem[1]; $b.Margin = '8,0,0,0'; $b.Padding = '8,1'; $b.VerticalAlignment = 'Top'
                $b.Style = $Pencere.FindResource('IkincilDugme')
                $b.Add_Click({ param($k) Invoke-Guvenli { & $k.Tag } })
                [System.Windows.Controls.DockPanel]::SetDock($b, 'Right'); [void]$g.Children.Add($b)
            }
            [void]$g.Children.Add((New-Metin $m '#1A1A1A'))
            [void]$UI.OneriPanel.Children.Add($g)
        }
    }
}

# Öneri metnine göre tıklanınca yapılacak iş: @(düğme yazısı, scriptblock)
function Get-OneriEylemi([string]$Metin) {
    switch -Wildcard ($Metin) {
        '*Gereksiz Windows uygulamaları*' { return @('Göster', { Show-GereksizBolumu }) }
        '*otomatik bakım*Ayarlar*'        { return @('Ayarlar', { $UI.MenuAyar.IsChecked = $true }) }
        '*Tam Bakım*'                     { return @('Başlat', { Start-TamBakim }) }
        '*Son bakımın üzerinden*'         { return @('Başlat', { Start-TamBakim }) }
        '*Raporu inceleyin*'              { return @('Raporu aç', { Open-SonRapor }) }
        '*yeniden başlat*'                { return @('Yeniden başlat', { if (Confirm-Kutu 'Bilgisayar yeniden başlatılsın mı?') { Restart-Bilgisayar } }) }
        '*Defender*'                      { return @('Windows Güvenliği', { Open-Adres 'windowsdefender:' }) }
        '*tanımları*'                     { return @('Windows Güvenliği', { Open-Adres 'windowsdefender:' }) }
        '*kritik boş alan*'               { return @('Temizle', { Show-TemizlikAdimi }) }
        '*yer azalıyor*'                  { return @('Temizle', { Show-TemizlikAdimi }) }
    }
    return $null
}

# Disk uyarısındaki "Temizle": tam bakım yerine yalnızca Temizlik adımını seçili hazırlar
function Show-TemizlikAdimi {
    if (-not $script:Is) {
        foreach ($k in $script:AdimKutulari.Keys) { $UI[$script:AdimKutulari[$k]].IsChecked = ($k -eq 'Temizlik') }
        $UI.BakimAdimMetni.Text = 'Yalnızca Temizlik seçildi. Başlatmak için "Seçilenleri Başlat"a basın.'
    }
    $UI.MenuBakim.IsChecked = $true
}

function Get-GunAdi($Gun) {
    $adlar = @{ Monday = 'Pazartesi'; Tuesday = 'Salı'; Wednesday = 'Çarşamba'; Thursday = 'Perşembe'; Friday = 'Cuma'; Saturday = 'Cumartesi'; Sunday = 'Pazar' }
    if ($null -eq $Gun) { return '' }
    $ad = $adlar["$Gun"]
    if ($ad) { return $ad } else { return "$Gun" }
}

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

function Show-BakimSonucKarti($Sonuc, [ValidateSet('Tamam','Durduruldu','Hata')][string]$Durum = 'Tamam') {
    $bekleyen = @($Sonuc.Bekleyen | Where-Object { $_ }).Count
    $yenidenBaslat = $Durum -eq 'Tamam' -and $Sonuc.YenidenBaslat
    $rapor = if ($Sonuc.RaporYolu -and (Test-Path -LiteralPath $Sonuc.RaporYolu -PathType Leaf)) { $Sonuc.RaporYolu }
    $satirlar = @()
    if ($Durum -eq 'Tamam') {
        if ($Sonuc.KurulanWindows -gt 0) { $satirlar += "$($Sonuc.KurulanWindows) Windows güncellemesi kuruldu." }
        if ($Sonuc.AcilanMB -gt 0) { $satirlar += "Yaklaşık $($Sonuc.AcilanMB) MB yer açıldı." }
        if ($bekleyen) { $satirlar += "$bekleyen uygulama güncellemesi bekliyor." }
        if ($Sonuc.Hata) { $satirlar += "$($Sonuc.Hata) hata bildirildi." }
        if ($Sonuc.Uyari) { $satirlar += "$($Sonuc.Uyari) uyarı bildirildi." }
        if ($yenidenBaslat) { $satirlar += 'Değişikliklerin tamamlanması için yeniden başlatma gerekiyor.' }
    }

    $baslik = 'Bakım tamamlandı'
    $zemin = '#ECFDF5'; $kenarlik = '#A7F3D0'
    if ($Durum -eq 'Durduruldu') {
        $baslik = 'Bakım durduruldu'
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
        $satirlar = @('Uygulanan adımları aşağıdaki işlem kaydında görebilirsin.')
    } elseif ($Durum -eq 'Hata') {
        $baslik = 'Bakım tamamlanamadı'
        $zemin = '#FEF2F2'; $kenarlik = '#FECACA'
        $satirlar = @('Ayrıntılar için aşağıdaki işlem kaydına bak.')
    } elseif ($Sonuc.Hata -or $Sonuc.Uyari -or $yenidenBaslat -or $bekleyen) {
        $baslik = 'Bakım tamamlandı · kontrol gerekenler var'
        $zemin = '#FFFBEB'; $kenarlik = '#FDE68A'
    }
    if ($Sonuc.Sure) { $baslik += " · $($Sonuc.Sure)" }
    if (-not $satirlar.Count) { $satirlar = @('Bakımda bildirilen sorun yok.') }

    $UI.SonucBaslik.Text = $baslik
    $UI.SonucMetin.Text = $satirlar -join "`n"
    $UI.SonucBant.Background = Get-Firca $zemin
    $UI.SonucBant.BorderBrush = Get-Firca $kenarlik
    $UI.BtnSonucUygulamalar.Visibility = if ($Durum -eq 'Tamam' -and $bekleyen) { 'Visible' } else { 'Collapsed' }
    $UI.BtnSonucRapor.Tag = $rapor
    $UI.BtnSonucRapor.Visibility = if ($rapor) { 'Visible' } else { 'Collapsed' }
    $UI.BtnYenidenBaslat.Visibility = if ($yenidenBaslat) { 'Visible' } else { 'Collapsed' }
    $UI.BtnYenidenBaslatSonra.Visibility = $UI.BtnYenidenBaslat.Visibility
    $UI.BakimIlerleme.IsIndeterminate = $false
    $UI.BakimIlerlemeAlani.Visibility = 'Collapsed'
    $UI.SonucBant.Visibility = 'Visible'
}

function Complete-Bakim {
    $s = $Sync.Sonuc
    if (-not $s) { Show-BakimSonucKarti $null Hata; return }
    $UI.BakimIlerleme.Value = 100
    $script:SonRapor = $s.RaporYolu

    if (@($s.Bekleyen | Where-Object { $_ }).Count) { $Sync.Denetlenemedi = $false; Set-UygulamaTablosu $s.Bekleyen }
    elseif ($s.Adimlar -contains 'Uygulama') {
        $script:UygulamaTablosu = $null; $UI.UygulamaGrid.ItemsSource = $null
        $UI.UygulamaOzet.Text = 'Bakım sonrası güncelleme durumunu görmek için yeniden tarayın.'
    }
    Show-BakimSonucKarti $s

    $ayar = Get-BakimAyarlari
    if ($ayar.RaporuOtomatikAc -and $UI.BtnSonucRapor.Tag) { Update-RaporListesi; Show-RaporIcinde $UI.BtnSonucRapor.Tag }
    $script:SonOzetZamani = [datetime]::MinValue
    Start-SistemOzeti
}

# ------------------------------------------------------------ Uygulamalar -------
$script:UygulamaTablosu = $null

function Set-UygulamaTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Ad', 'Kurulu', 'Yeni', 'Tur', 'Id') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{e={ $_.Tur -ne 'Temel' }},Ad)) {
        if (-not $p) { continue }
        $r = $t.NewRow()
        $r['Sec'] = ($p.Tur -eq 'Temel')
        $r['Ad'] = "$($p.Ad)"; $r['Kurulu'] = "$($p.Kurulu)"; $r['Yeni'] = "$($p.Yeni)"
        $r['Tur'] = if ($p.Tur) { "$($p.Tur)" } else { 'Diğer' }
        $r['Id'] = "$($p.Id)"
        $t.Rows.Add($r)
    }
    $script:UygulamaTablosu = $t
    $UI.UygulamaGrid.ItemsSource = $t.DefaultView

    $temel = @($Liste | Where-Object { $_ -and $_.Tur -eq 'Temel' }).Count
    $toplam = $t.Rows.Count
    $turler = @()
    if ($temel) { $turler += "$temel temel" }
    if ($toplam -gt $temel) { $turler += "$($toplam - $temel) diğer" }
    $UI.UygulamaOzet.Text = if ($Sync.WingetYok) { 'Uygulama güncelleme aracı (winget / Uygulama Yükleyicisi) bulunamadı. Microsoft Store''dan "Uygulama Yükleyicisi"ni güncelleyip tekrar deneyin.' }
                             elseif ($Sync.Denetlenemedi) { 'Uygulamalar denetlenemedi. İşlem kaydını kontrol edin ve tekrar deneyin.' }
                             elseif ($toplam -eq 0) { 'Taranan uygulamalarda yeni sürüm bulunmadı.' } else { "$toplam uygulamanın yeni sürümü var ($($turler -join ', '))." }
}

function Start-UygulamaTarama {
    if ($script:Is) { return }
    $script:UygulamaTablosu = $null; $UI.UygulamaGrid.ItemsSource = $null
    $UI.UygulamaOzet.Text = 'Uygulamalar taranıyor...'
    [void](Start-Is -Baslik 'Uygulamalar taranıyor' -Kod {
        $Sync.Denetlenemedi = $true; $Sync.WingetYok = $false
        if (-not (Test-Winget)) { $Sync.WingetYok = $true; return }
        try { $Sync.Sonuc = @(Get-UygulamaGuncellemeleri); $Sync.Denetlenemedi = $false }
        catch { $Sync.Hata = ($_ | Out-String) }
    } -Bitince { Set-UygulamaTablosu $Sync.Sonuc })
}

function Start-SeciliGuncelleme {
    if ($script:Is) { return }
    if (-not $script:UygulamaTablosu) { Show-Kutu 'Önce "Tara" ile uygulamaları listeleyin.'; return }
    [void]$UI.UygulamaGrid.CommitEdit(); [void]$UI.UygulamaGrid.CommitEdit()
    $secili = @($script:UygulamaTablosu.Rows | Where-Object { $_['Sec'] -eq $true } |
                ForEach-Object { [pscustomobject]@{ Id = $_['Id']; Ad = $_['Ad'] } })
    if ($secili.Count -eq 0) { Show-Kutu 'Güncellenecek uygulama seçmediniz.' 'Warning'; return }
    $adlar = ($secili | ForEach-Object { "• $($_.Ad)" }) -join "`n"
    if (-not (Confirm-Kutu "Şu uygulamalar güncellenecek:`n`n$adlar`n`nAçık olanları kapatmanız önerilir. Devam edilsin mi?")) { return }
    $script:UygulamaTablosu = $null; $UI.UygulamaGrid.ItemsSource = $null
    $UI.UygulamaOzet.Text = 'Seçilen uygulamalar güncelleniyor...'
    [void](Start-Is -Baslik 'Uygulamalar güncelleniyor' -Parametre $secili `
        -Kod {
            $Sync.Toplam = @($P).Count
            $Sync.Basarili = @(foreach ($p in $P) { if (Update-Uygulama -Id $p.Id -Ad $p.Ad) { $p.Ad } }).Count
            $Sync.Denetlenemedi = $true; $Sync.WingetYok = -not (Test-Winget)
            if (-not $Sync.WingetYok) {
                try { $Sync.Sonuc = @(Get-UygulamaGuncellemeleri); $Sync.Denetlenemedi = $false }
                catch { $Sync.Hata = ($_ | Out-String) }
            }
        } `
        -Bitince {
            Set-UygulamaTablosu $Sync.Sonuc
            $hatali = $Sync.Toplam - $Sync.Basarili
            if ($hatali -gt 0) { Show-Kutu "$($Sync.Basarili) / $($Sync.Toplam) uygulama güncellendi. $hatali uygulama güncellenemedi (program açık olabilir; kapatıp tekrar deneyin).`n`nAyrıntılar Bakım sayfasındaki işlem kaydında." 'Warning' }
            else { Show-Kutu "$($Sync.Toplam) uygulamanın tümü güncellendi." }
        })
}

$script:KuruluEnvanter = $null
function Update-KuruluSecim {
    $p=$UI.KuruluGrid.SelectedItem
    $hazir=-not $script:Is -and -not $script:FarkliHesap
    $UI.BtnKuruluKaldir.IsEnabled=[bool]($hazir -and $p -and $p.Yontem -in 'MSI','Store')
    $UI.BtnKuruluKalinti.IsEnabled=[bool]($hazir -and $p -and $p.Ad.Length -ge 3)
}

function Update-KuruluFiltre {
    if (-not $script:KuruluEnvanter) { return }
    $q=$UI.KuruluFiltre.Text.Trim()
    $liste=@($script:KuruluEnvanter.Liste | Where-Object { -not $q -or $_.Ad.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or $_.Yayinci.IndexOf($q,[StringComparison]::OrdinalIgnoreCase) -ge 0 })
    $UI.KuruluGrid.ItemsSource=$liste
    $UI.KuruluOzet.Text="$($liste.Count) / $(@($script:KuruluEnvanter.Liste).Count) uygulama"
    if ($script:KuruluEnvanter.Kismi) { $UI.KuruluOzet.Text += ' · Envanter kısmi; bazı kaynaklar okunamadı.' }
    Update-KuruluSecim
}

function Set-KuruluTablosu($Sonuc) {
    $script:KuruluEnvanter=$Sonuc
    Update-KuruluFiltre
}

function Start-KuruluTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.KuruluOzet.Text='Kurulu uygulamalar taranıyor...'
    [void](Start-Is -Baslik 'Kurulu uygulamalar taranıyor' -Kod { $Sync.Sonuc=Get-KuruluProgramlar } -Bitince { if ($Sync.Sonuc) { Set-KuruluTablosu $Sync.Sonuc } })
}

function Start-KuruluKalinti {
    if ($script:Is -or $script:FarkliHesap) { return }
    $p=$UI.KuruluGrid.SelectedItem
    if (-not $p -or $p.Ad.Length -lt 3) { return }
    $UI.AramaKutusu.Text=$p.Ad
    $UI.MenuArac.IsChecked=$true
    $UI.AracSekmeKalinti.IsSelected=$true
    Start-ProgramArama
    $UI.AramaGrid.BringIntoView()
}

function Start-KuruluKaldir {
    if ($script:Is -or $script:FarkliHesap) { return }
    $p=$UI.KuruluGrid.SelectedItem
    if (-not $p -or $p.Yontem -notin 'MSI','Store') { return }
    if (-not (Confirm-Kutu -Tehlikeli "'$($p.Ad)' kaldırılacak. Uygulama verileri de kaybolabilir. İşlem geri alınamayabilir. Devam edilsin mi?")) { return }
    $UI.KuruluOzet.Text="Kaldırılıyor: $($p.Ad)"
    [void](Start-Is -Baslik 'Uygulama kaldırılıyor' -Parametre $p -Kod {
        $durum=Remove-KuruluProgram $P
        $envanter=Get-KuruluProgramlar
        $kalintilar=@(); $kalintiHata=$false
        if ($durum -eq 'Tamam' -and $P.Ad.Length -ge 3) {
            try { $kalintilar=@(Find-ProgramKalinti -Aranan $P.Ad) }
            catch { $kalintiHata=$true }
        }
        $Sync.Sonuc=[pscustomobject]@{Durum=$durum;Envanter=$envanter;Kalintilar=$kalintilar;Ad=$P.Ad;KalintiHata=$kalintiHata}
    } -Bitince {
        if (-not $Sync.Sonuc) { return }
        $r=$Sync.Sonuc
        Set-KuruluTablosu $r.Envanter
        if ($r.Durum -eq 'Tamam') {
            $script:SonArama=$r.Ad; $script:SonTaramaTuru='Arama'; $UI.AramaKutusu.Text=$r.Ad
            $UI.MenuArac.IsChecked=$true
            $UI.AracSekmeKalinti.IsSelected=$true
            Set-AramaTablosu $r.Kalintilar
            $UI.AramaGrid.BringIntoView()
            if ($r.KalintiHata) { Show-Kutu "Uygulama kaldırıldı ancak kalıntı taraması tamamlanamadı. Yeniden tarayabilirsiniz." 'Warning' }
            else { Show-Kutu "Uygulama kaldırıldı. Kalıntı incelemesi tamamlandı; hiçbir kalıntı otomatik silinmedi." }
        } elseif ($r.Durum -eq 'Iptal') { Show-Kutu 'Kaldırma iptal edildi.' }
        else { Show-Kutu "Kaldırma doğrulanamadı ($($r.Durum)). Listeyi yenileyip kontrol edin." 'Warning' }
    })
}

# ------------------------------------------------------------ Araçlar -----------
$script:AramaTablosu = $null
$script:SonArama = ''
$script:SonTaramaTuru = 'Arama'   # klasör silindikten sonra aynı tarama yenilenir

function Start-ProgramArama {
    if ($script:Is) { return }
    $aranan = $UI.AramaKutusu.Text.Trim()
    if ($aranan.Length -lt 3 -or $aranan -match '[\*\?\[\]]' -or ($aranan -replace '[^\p{L}\p{Nd}]', '').Length -lt 3) { Show-Kutu 'Program adından en az 3 harf yazın; * ve ? gibi işaretler kullanılamaz (örn: Chrome, Steam, Path of).' 'Warning'; return }
    $script:SonArama = $aranan; $script:SonTaramaTuru = 'Arama'
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik "'$aranan' aranıyor" -Parametre $aranan -Kod { $Sync.Sonuc = @(Find-ProgramKalinti -Aranan $P) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

function Start-GelismisKalintiTarama {
    if ($script:Is) { return }
    $script:SonArama = 'Gelişmiş kalıntı taraması'; $script:SonTaramaTuru = 'Gelismis'
    $script:AramaTablosu = $null
    $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Gelişmiş kalıntı taraması' -Kod { $Sync.Sonuc = @(Find-GelismisKalinti) } -Bitince {
        if ($Sync.Hata) { return }
        Set-AramaTablosu $Sync.Sonuc
        if (@($Sync.Sonuc).Count -gt 0) { Show-Kutu "$(@($Sync.Sonuc).Count) inceleme adayı bulundu. Klasörlerin kullanılmadığı kesin değildir; otomatik silme yapılmaz." 'Information' }
    })
}

function Set-AramaTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    foreach ($k in 'Tur', 'Ad', 'Bilgi', 'Konum') { [void]$t.Columns.Add($k, [string]) }
    foreach ($p in @($Liste)) {
        if (-not $p) { continue }
        $r = $t.NewRow(); $r['Tur'] = $p.Tur; $r['Ad'] = $p.Ad; $r['Bilgi'] = $p.Bilgi; $r['Konum'] = $p.Konum
        $t.Rows.Add($r)
    }
    $script:AramaTablosu = $t
    $UI.AramaGrid.ItemsSource = $t.DefaultView
    if ($t.Rows.Count -eq 0) { Show-Kutu "'$($script:SonArama)' ile ilgili kurulu program veya kalıntı klasör bulunamadı." }
}

function Start-DiskInceleme {
    if ($script:Is) { return }
    $script:SonArama = 'Disk temizlik adayları'; $script:SonTaramaTuru = 'Disk'
    $script:AramaTablosu = $null; $UI.AramaGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Disk temizlik adayları' -Kod { $Sync.Sonuc = @(Get-GelismisDiskIncelemesi) } -Bitince { Set-AramaTablosu $Sync.Sonuc })
}

function Update-TemizlikSecim {
    $secili = @($UI.TemizlikGrid.SelectedItems)
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikSecim.Text = if ($secili.Count) { ('{0} dosya seçildi · yaklaşık {1:N2} MB' -f $secili.Count,($bayt/1MB)) } else { 'Seçili dosya yok.' }
    $hazir = -not $script:Is -and -not $script:FarkliHesap
    $UI.BtnTemizlikTum.IsEnabled = [bool]($hazir -and $UI.TemizlikGrid.Items.Count -gt 0)
    $UI.BtnTemizlikSecimYok.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
    $UI.BtnTemizlikUygula.IsEnabled = [bool]($hazir -and $secili.Count -gt 0)
}

function Set-TemizlikTablosu($Sonuc) {
    $UI.TemizlikGrid.ItemsSource = @($Sonuc.Dosyalar)
    $UI.TemizlikGrid.UnselectAll()
    $bayt = ($Sonuc.Dosyalar | Measure-Object -Property Bayt -Sum).Sum
    $UI.TemizlikOzet.Text = ('{0} uygun dosya · yaklaşık {1:N2} MB' -f @($Sonuc.Dosyalar).Count,($bayt/1MB))
    if ($Sonuc.Kismi) { $UI.TemizlikOzet.Text += ' · Tarama kısmi; erişilemeyen veya sınır dışında kalan konumlar olabilir.' }
    Update-TemizlikSecim
}

function Start-TemizlikTarama {
    if ($script:Is -or $script:FarkliHesap) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Adaylar taranıyor...'
    [void](Start-Is -Baslik 'Gelişmiş temizlik taraması' -Kod { $Sync.Sonuc = Find-TemizlikDosyalari } -Bitince { if ($Sync.Sonuc) { Set-TemizlikTablosu $Sync.Sonuc } })
}

function Start-SeciliTemizlik {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = @($UI.TemizlikGrid.SelectedItems)
    if (-not $secili.Count) { return }
    $bayt = ($secili | Measure-Object -Property Bayt -Sum).Sum
    if (-not (Confirm-Kutu -Tehlikeli ('{0} seçili geçici dosya (yaklaşık {1:N2} MB) KALICI olarak silinecek. Değişen veya kullanımda olan dosyalar atlanacak. Devam edilsin mi?' -f $secili.Count,($bayt/1MB)))) { return }
    $UI.TemizlikGrid.ItemsSource = $null
    $UI.TemizlikOzet.Text = 'Seçili dosyalar işleniyor...'
    [void](Start-Is -Baslik 'Gelişmiş temizlik uygulanıyor' -Parametre $secili -Kod {
        $sonuc = Remove-TemizlikDosyalari -Secilen $P
        $Sync.Sonuc = [pscustomobject]@{ Islem=$sonuc; Tarama=(Find-TemizlikDosyalari) }
    } -Bitince {
        if ($Sync.Sonuc) {
            Set-TemizlikTablosu $Sync.Sonuc.Tarama
            $r = $Sync.Sonuc.Islem
            Show-Kutu ('{0} dosya silindi, {1} atlandı. Silinen dosyaların toplam boyutu: {2:N2} MB.' -f $r.Silinen,$r.Atlanan,($r.Bayt/1MB))
        }
    })
}

function Get-SeciliArama {
    $s = $UI.AramaGrid.SelectedItem
    if (-not $s) { Show-Kutu 'Önce listeden bir satır seçin.' 'Warning'; return $null }
    return $s.Row
}

function Invoke-Arac([string]$Komut) {
    switch -Regex ($Komut) {
        '^geriyukleme$' {
            $UI.MenuBakim.IsChecked = $true
            [void](Start-Is -Baslik 'Geri yükleme noktası oluşturuluyor' -Kod { Invoke-GeriYuklemeNoktasi })
            break
        }
        '^intel$' { Open-Adres 'https://www.intel.com/content/www/us/en/support/intel-driver-support-assistant.html'; break }
        '^[\w\-]+:' { Open-Adres $Komut; break }
        default {
            $parca = $Komut -split ' ', 2
            if ($parca.Count -gt 1) { Start-Process -FilePath $parca[0] -ArgumentList $parca[1] } else { Start-Process -FilePath $parca[0] }
        }
    }
}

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

# ------------------------------------------------------------ Başlangıç ---------
$script:BaslangicTablosu = $null
function Set-BaslangicTablosu($Liste) {
    $t = New-Object System.Data.DataTable
    [void]$t.Columns.Add('Sec', [bool])
    foreach ($k in 'Durum', 'Ad', 'Yayinci', 'Oneri', 'Aciklama', 'Kayit', 'Onay', 'Dosya') { [void]$t.Columns.Add($k, [string]) }
    # Önce açık olanlar, onların içinde önce kapatılabilecekler
    $sira = @{ 'İnceleyin' = 0; 'Kapatılabilir' = 1; 'İsteğe bağlı' = 2; 'Kapatmayın' = 3 }
    foreach ($p in @($Liste | Where-Object { $_ } | Sort-Object @{ e = { -not $_.Acik } }, @{ e = { $sira[$_.Oneri] } }, Ad)) {
        $r = $t.NewRow(); $r['Sec'] = $false
        $r['Durum'] = if ($p.Acik) { 'Açık' } else { 'Kapalı' }
        foreach ($k in 'Ad', 'Yayinci', 'Oneri', 'Aciklama', 'Kayit', 'Onay', 'Dosya') { $r[$k] = "$($p.$k)" }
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
    if ($script:Is) { $UI.BaslangicOzet.Text = 'Şu anda başka bir işlem sürüyor; bittiğinde "Yenile"ye basın.'; return }
    $script:BaslangicTablosu = $null; $UI.BaslangicGrid.ItemsSource = $null
    $UI.BaslangicOzet.Text = 'Taranıyor...'
    [void](Start-Is -Baslik 'Başlangıç programları okunuyor' -Kod { $Sync.Sonuc = Get-BaslangicProgramlari } -Bitince { Set-BaslangicTablosu $Sync.Sonuc })
}
function Set-SeciliBaslangic([bool]$Acik) {
    if (-not $script:BaslangicTablosu) { return }
    [void]$UI.BaslangicGrid.CommitEdit(); [void]$UI.BaslangicGrid.CommitEdit()
    $secili = @($script:BaslangicTablosu.Rows | Where-Object { $_['Sec'] -eq $true })
    if (-not $secili.Count) { Show-Kutu 'Önce listeden program seçin (soldaki kutuyu işaretleyin).' 'Warning'; return }
    if (-not $Acik) {
        $riskli = @($secili | Where-Object { $_['Oneri'] -eq 'Kapatmayın' } | ForEach-Object { "• $($_['Ad'])" })
        if ($riskli.Count -and -not (Confirm-Kutu ("Şunların kapatılması önerilmez:`n`n$($riskli -join "`n")`n`n" +
                'Güvenlik yazılımı ya da donanım (ses, dokunmatik yüzey, ekran) yardımcısı olabilirler. Yine de kapatılsın mı?'))) { return }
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

function Start-SistemDenetimi {
    if ($script:Is) { return }
    $UI.SistemDenetimOzet.Text = 'Denetleniyor...'
    $UI.HizmetGrid.ItemsSource = $null
    $UI.KalintiBaslangicGrid.ItemsSource = $null
    [void](Start-Is -Baslik 'Sistem denetimi' -Kod {
        $Sync.Sonuc = [pscustomobject]@{
            Hizmetler = @(Get-HizmetDenetimi | Sort-Object @{e={-not $_.Incele}}, Ad)
            Kalintilar = @(Get-BaslangicKalintilari | Sort-Object Ad)
        }
    } -Bitince {
        if ($Sync.Hata -or -not $Sync.Sonuc) { $UI.SistemDenetimOzet.Text = 'Denetim tamamlanamadı.'; return }
        $UI.HizmetGrid.ItemsSource = @($Sync.Sonuc.Hizmetler)
        $UI.KalintiBaslangicGrid.ItemsSource = @($Sync.Sonuc.Kalintilar)
        $incele = @($Sync.Sonuc.Hizmetler | Where-Object Incele).Count
        $parcalar = @("$(@($Sync.Sonuc.Hizmetler).Count) hizmet incelendi")
        if ($incele) { $parcalar += "$incele inceleme adayı" }
        $kalinti = @($Sync.Sonuc.Kalintilar).Count
        if ($kalinti) { $parcalar += "$kalinti başlangıç kalıntısı adayı" }
        if (-not ($incele -or $kalinti)) { $parcalar += 'İnceleme adayı bulunmadı' }
        $UI.SistemDenetimOzet.Text = $parcalar -join ' · '
    })
}

function Update-KalintiSilDugmesi {
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    $UI.BtnBaslangicKalintiSil.IsEnabled = [bool](-not $script:Is -and -not $script:FarkliHesap -and $secili -and $secili.Silinebilir)
}

function Start-BaslangicKalintiSilme {
    if ($script:Is -or $script:FarkliHesap) { return }
    $secili = $UI.KalintiBaslangicGrid.SelectedItem
    if (-not $secili -or -not $secili.Silinebilir) { Show-Kutu 'Kaldırılabilir bir başlangıç onay kalıntısı seçin.' 'Warning'; return }
    if (-not (Confirm-Kutu "'$($secili.Ad)' başlangıç onay kaydı kaldırılacak. Dosyalar silinmeyecek ve kayıt yedeklenecek. Devam edilsin mi?")) { return }
    [void](Start-Is -Baslik 'Başlangıç kalıntısı kaldırılıyor' -Parametre @{Onay=$secili.Konum;Ad=$secili.Ad} -Kod {
        $Sync.Sonuc = Remove-BaslangicOnayKalintisi -Onay $P.Onay -Ad $P.Ad
    } -Bitince {
        if ($Sync.Sonuc) { Show-Kutu "Başlangıç onay kalıntısı kaldırıldı.`nYedek: $($Sync.Sonuc)" }
        Start-SistemDenetimi
    })
}

# ------------------------------------------------------------ Güncelleme --------
$script:GuncellemeAdresi = $null
function Show-GuncellemeBandi($Yeni) {
    if (-not $Yeni -or $script:GuncellemeGizli) { $UI.GuncellemeBant.Visibility = 'Collapsed'; return }
    $script:GuncellemeAdresi = $Yeni.Adres; $script:YeniSurumBilgisi = $Yeni
    $UI.GuncellemeMetni.Text = "Uptoday'in yeni sürümü var: $($Yeni.Surum) (kullandığınız: $(Get-BakimSurumu)). Güncelleme birkaç saniye sürer; ayarlarınız korunur."
    $UI.GuncellemeBant.Visibility = 'Visible'
}
function Start-GuncellemeDenetimi {
    [void](Start-Is -Baslik 'Güncellemeler denetleniyor' -Kod {
            try { $Sync.YeniSurum = Get-YeniSurum -Zorla; $Sync.DenetimHatasi = $null } catch { $Sync.YeniSurum = $null; $Sync.DenetimHatasi = $_.Exception.Message }
        } -Bitince {
            if ($Sync.DenetimHatasi) { Show-Kutu "Güncelleme denetlenemedi (internet bağlantısını kontrol edin).`n`n$($Sync.DenetimHatasi)" 'Warning'; return }
            if ($Sync.YeniSurum) {
                $script:GuncellemeGizli = $false; Show-GuncellemeBandi $Sync.YeniSurum
                Start-GuncellemeKurulumu $Sync.YeniSurum
            } else { $UI.GuncellemeBant.Visibility = 'Collapsed'; Show-Kutu "Uptoday güncel (sürüm $(Get-BakimSurumu))." }
        })
}

# Yeni sürümü indirir, doğrular, programı kapatıp kurulumu sessizce yapar; kurulum bitince program yeniden açılır
function Start-GuncellemeKurulumu($Yeni) {
    if (-not (Confirm-Kutu ("Uptoday $($Yeni.Surum) sürümüne güncellensin mi? (Kullandığınız: $(Get-BakimSurumu))`n`n" +
            'Yeni sürüm indirilip doğrulanacak, program kapanıp birkaç saniye içinde yeniden açılacak. Ayarlarınız ve raporlarınız korunur.'))) { return }
    [void](Start-Is -Baslik 'Güncelleme indiriliyor' -Kod {
            try {
                $y = Get-YeniSurum -Zorla   # önbellekteki eski bilgi yerine güncel indirme adresini al
                $Sync.GuncellemeBetigi = if ($y) { Get-GuncellemePaketi $y } else { $null }
                $Sync.GuncellemeHatasi = $null
            } catch { $Sync.GuncellemeBetigi = $null; $Sync.GuncellemeHatasi = $_.Exception.Message }
        } -Bitince {
            if ($Sync.GuncellemeHatasi) { Show-Kutu "Güncelleme yapılamadı:`n`n$($Sync.GuncellemeHatasi)`n`nDaha sonra tekrar deneyin." 'Warning'; return }
            if (-not $Sync.GuncellemeBetigi) { $UI.GuncellemeBant.Visibility = 'Collapsed'; Show-Kutu 'Uptoday zaten güncel.'; return }
            Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden `
                -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$($Sync.GuncellemeBetigi)`" -Sessiz -BekleId $PID"
            $Pencere.Close()
        })
}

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

# ------------------------------------------------------------ Ayarlar -----------
function Update-AyarSayfasi {
    $a = Get-BakimAyarlari
    $UI.AyarRaporAc.IsChecked = [bool]$a.RaporuOtomatikAc
    $UI.AyarHataRaporu.IsChecked = [bool]$a.HataRaporuIzni
    $UI.AyarBakimOzeti.IsChecked = [bool]$a.BakimOzetiIzni
    $UI.AyarRaporGun.Text = "$($a.RaporSaklamaGun)"

    $h = Get-HaftalikBakim
    if ($h.Kurulu) {
        $sonraki = if ($h.Sonraki) { ([datetime]$h.Sonraki).ToString('dd.MM.yyyy HH:mm') } else { '-' }
        $UI.HaftalikDurum.Text = "Açık: her $(Get-GunAdi $h.Gun) saat $($h.Saat). Sonraki bakım: $sonraki"
        $UI.HaftalikDurum.Foreground = Get-Firca '#16A34A'
        if ($null -ne $h.Gun) { $UI.HaftalikGun.SelectedIndex = ([int]$h.Gun + 6) % 7 }
        if ($h.Saat) { $UI.HaftalikSaat.Text = $h.Saat }
        $UI.BtnHaftalikKaldir.IsEnabled = -not $script:FarkliHesap
    } else {
        $UI.HaftalikDurum.Text = 'Kapalı. Gün ve saati seçip "Otomatik bakımı aç" düğmesine basın.'
        $UI.HaftalikDurum.Foreground = Get-Firca '#6B7280'
        $UI.BtnHaftalikKaldir.IsEnabled = $false
    }
}

function Save-HaftalikAyar {
    $saat = $UI.HaftalikSaat.Text.Trim()
    if ($saat -notmatch '^([01]?\d|2[0-3]):[0-5]\d$') { Show-Kutu 'Saati SS:DD biçiminde yazın (örn: 20:00).' 'Warning'; return }
    $gun = $UI.HaftalikGun.SelectedItem.Tag
    Set-HaftalikBakim -Gun $gun -Saat $saat -BetikYolu $BetikYolu
    Update-AyarSayfasi
    $script:SonOzetZamani = [datetime]::MinValue
    Show-Kutu "Haftalık otomatik bakım ayarlandı: her $(Get-GunAdi $gun) saat $saat."
}

function Save-Secenekler {
    $gun = 0
    if (-not [int]::TryParse($UI.AyarRaporGun.Text.Trim(), [ref]$gun) -or $gun -lt 0 -or $gun -gt 3650) {
        Show-Kutu 'Rapor saklama süresi 0 ile 3650 gün arasında bir sayı olmalı (0 = hiç silme).' 'Warning'; return
    }
    $a = Get-BakimAyarlari
    $a.RaporuOtomatikAc = [bool]$UI.AyarRaporAc.IsChecked
    $a.RaporSaklamaGun = $gun
    $a.HataRaporuIzni = [bool]$UI.AyarHataRaporu.IsChecked
    $a.BakimOzetiIzni = [bool]$UI.AyarBakimOzeti.IsChecked
    Save-BakimAyarlari $a
    Show-Kutu 'Ayarlar kaydedildi.'
}

function Open-ListeDosyasi([string]$Ad) {
    $yol = Join-Path (Get-VeriKlasoru) $Ad
    if (-not (Test-Path $yol)) { Set-Content -Path $yol -Value '# Her satıra bir winget Id yazın.' -Encoding UTF8 }
    # Liste klasörü yalnızca yöneticilere yazılabilir; bu yüzden düzenleyici de yönetici olarak açılır
    Start-Process -FilePath "$env:SystemRoot\System32\notepad.exe" -ArgumentList "`"$yol`""
}

# ------------------------------------------------------------ Olaylar -----------
$UI.MenuGenel.Add_Checked({    Invoke-Guvenli { Show-Sayfa 'Genel' } })
$UI.MenuDonanim.Add_Checked({ Invoke-Guvenli { Show-Sayfa 'Donanim' } })
$UI.MenuBakim.Add_Checked({    Invoke-Guvenli { Show-Sayfa 'Bakim' } })
$UI.MenuUygulama.Add_Checked({ Invoke-Guvenli { Show-Sayfa 'Uygulama' } })
$UI.MenuBaslangic.Add_Checked({ Invoke-Guvenli { Show-Sayfa 'Baslangic' } })
$UI.MenuArac.Add_Checked({     Invoke-Guvenli { Show-Sayfa 'Arac' } })
$UI.MenuRapor.Add_Checked({    Invoke-Guvenli { Show-Sayfa 'Rapor' } })
$UI.MenuAyar.Add_Checked({     Invoke-Guvenli { Show-Sayfa 'Ayar' } })

function Start-TamBakim {
    if (-not (Confirm-Kutu "Tam bakım başlatılsın mı?`n`n• 20-60 dakika sürebilir; bu sırada bilgisayarı kullanabilirsiniz.`n• Windows güncellemeleri kurulur; sonunda yeniden başlatma istenebilir.`n• Geçici dosyalar temizlenir (geri dönüşüm kutusuna dokunulmaz).")) { return }
    foreach ($k in $script:AdimKutulari.Values) { $UI[$k].IsChecked = $true }
    $UI.AdimGeriDonusum.IsChecked = $false   # onay metninde söz verildiği gibi
    Start-Bakim
}
# Uygulamaların kaydetme sorabilmesi için zorla kapatmadan, 30 sn sonra yeniden başlat
function Restart-Bilgisayar {
    Start-Process -FilePath "$env:SystemRoot\System32\shutdown.exe" -ArgumentList '/r /t 30 /c "Uptoday: bilgisayar 30 saniye içinde yeniden başlatılacak."' -WindowStyle Hidden
    $c = [System.Windows.MessageBox]::Show($Pencere, "Bilgisayar 30 saniye içinde yeniden başlatılacak. Açık dosyalarınızı kaydedin.`n`nVazgeçmek için İptal'e basın.", 'Uptoday', 'OKCancel', 'Information')
    if ($c -eq [System.Windows.MessageBoxResult]::Cancel) {        Start-Process -FilePath "$env:SystemRoot\System32\shutdown.exe" -ArgumentList '/a' -WindowStyle Hidden
    }
}
function Open-SonRapor {
    if ($script:SonRapor -and (Test-Path $script:SonRapor)) { Show-RaporIcinde $script:SonRapor } else { Show-Kutu 'Henüz rapor yok. Bir bakım yaptığınızda oluşturulur.' }
}

$UI.BtnTamBakim.Add_Click({ Invoke-Guvenli { Start-TamBakim } })
$UI.BtnDonanimTara.Add_Click({ Invoke-Guvenli { Start-DonanimTarama } })
$UI.BtnSonRaporGenel.Add_Click({ Invoke-Guvenli { Open-SonRapor } })
$UI.BtnBakimBaslat.Add_Click({ Invoke-Guvenli { Start-Bakim } })
$UI.BtnDurdur.Add_Click({
    Invoke-Guvenli {
        if (Confirm-Kutu "'$($script:Is.Baslik)' durdurulsun mu?") { Stop-Is }
    }
})
$UI.BtnSonucRapor.Add_Click({
    Invoke-Guvenli {
        $yol = $UI.BtnSonucRapor.Tag
        if ($yol -and (Test-Path -LiteralPath $yol -PathType Leaf)) { Show-RaporIcinde $yol }
        else { $UI.BtnSonucRapor.Visibility = 'Collapsed'; Show-Kutu 'Bu bakımın raporu artık bulunamıyor.' }
    }
})
$UI.BtnSonucUygulamalar.Add_Click({ Invoke-Guvenli { $UI.SayfaUygulama.SelectedIndex = 0; $UI.MenuUygulama.IsChecked = $true } })
$UI.BtnYenidenBaslatSonra.Add_Click({ Invoke-Guvenli { $UI.BtnYenidenBaslatSonra.Visibility = 'Collapsed'; $UI.SonucMetin.Text += "`nYeniden başlatma ertelendi." } })
$UI.BtnYenidenBaslat.Add_Click({
    Invoke-Guvenli { if (Confirm-Kutu 'Bilgisayar 30 saniye içinde yeniden başlatılsın mı? Açık dosyalarınızı kaydedin.') { Restart-Bilgisayar } }
})
$UI.AyrintiGoster.Add_Click({
    Invoke-Guvenli {
        $gorunum = if ($UI.AyrintiGoster.IsChecked) { 'Visible' } else { 'Collapsed' }
        foreach ($oge in $UI.LogListe.Items) { if ($oge.Tag -eq 'HAM') { $oge.Visibility = $gorunum } }
    }
})

$UI.BtnUygulamaTara.Add_Click({     Invoke-Guvenli { Start-UygulamaTarama } })
$UI.BtnUygulamaGuncelle.Add_Click({ Invoke-Guvenli { Start-SeciliGuncelleme } })
$UI.BtnKuruluTara.Add_Click({ Invoke-Guvenli { Start-KuruluTarama } })
$UI.BtnKuruluKaldir.Add_Click({ Invoke-Guvenli { Start-KuruluKaldir } })
$UI.BtnKuruluKalinti.Add_Click({ Invoke-Guvenli { Start-KuruluKalinti } })
$UI.BtnKuruluAyarlar.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-settings:appsfeatures' } })
$UI.KuruluFiltre.Add_TextChanged({ Invoke-Guvenli { Update-KuruluFiltre } })
$UI.KuruluGrid.Add_SelectionChanged({ Invoke-Guvenli { Update-KuruluSecim } })

$UI.BtnAra.Add_Click({ Invoke-Guvenli { Start-ProgramArama } })
$UI.AramaKutusu.Add_KeyDown({
    param($kaynak, $e)
    if ($e.Key -eq 'Return' -and $UI.BtnAra.IsEnabled) { Invoke-Guvenli { Start-ProgramArama } }
})
$UI.BtnKonumAc.Add_Click({
    Invoke-Guvenli {
        $r = Get-SeciliArama
        if (-not $r) { return }
        $konum = "$($r['Konum'])"
        if ($konum -and (Test-Path $konum)) { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$konum`"" }
        else { Show-Kutu 'Bu kayıt için açılabilecek bir klasör yok.' }
    }
})
$UI.BtnProgramKaldir.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-settings:appsfeatures' } })
$UI.BtnGelismisKalinti.Add_Click({ Invoke-Guvenli { Start-GelismisKalintiTarama } })
$UI.BtnDiskIncele.Add_Click({ Invoke-Guvenli { Start-DiskInceleme } })
$UI.BtnTemizlikTara.Add_Click({ Invoke-Guvenli { Start-TemizlikTarama } })
$UI.BtnTemizlikTum.Add_Click({ Invoke-Guvenli { if (-not $script:Is -and -not $script:FarkliHesap) { $UI.TemizlikGrid.SelectAll() } } })
$UI.BtnTemizlikSecimYok.Add_Click({ Invoke-Guvenli { $UI.TemizlikGrid.UnselectAll() } })
$UI.BtnTemizlikUygula.Add_Click({ Invoke-Guvenli { Start-SeciliTemizlik } })
$UI.TemizlikGrid.Add_SelectionChanged({ Invoke-Guvenli { Update-TemizlikSecim } })
$UI.BtnKlasorSil.Add_Click({
    Invoke-Guvenli {
        $r = Get-SeciliArama
        if (-not $r) { return }
        if ($r['Tur'] -eq 'Korunuyor') { Show-Kutu "Bu klasör silinemez: $($r['Bilgi'])." 'Warning'; return }
        if ($r['Tur'] -ne 'Klasör') { Show-Kutu 'Yalnızca "Klasör" türündeki kalıntılar silinebilir. Programları "Programı Kaldır" ile kaldırın.' 'Warning'; return }
        $yol = "$($r['Konum'])"
        if (-not (Confirm-Kutu "Bu klasör Geri Dönüşüm Kutusu'na taşınacak:`n`n$yol`n`nYanlışlıkla silerseniz Geri Dönüşüm Kutusu'ndan geri alabilirsiniz. Devam edilsin mi?")) { return }
        Start-KlasorSilme $yol $false
    }
})
function Start-KlasorSilme([string]$Yol, [bool]$Kalici) {
    [void](Start-Is -Baslik 'Klasör siliniyor' -Parametre @{ Yol = $Yol; Arama = $script:SonArama; Tur = $script:SonTaramaTuru; Kalici = $Kalici } `
        -Kod {
            $Sync.SilmeSonucu = Remove-KalintiKlasoru -Yol $P.Yol -Kalici:$P.Kalici
            $Sync.Sonuc = switch ($P.Tur) { 'Gelismis' { @(Find-GelismisKalinti) } 'Disk' { @(Get-GelismisDiskIncelemesi) } default { @(Find-ProgramKalinti -Aranan $P.Arama) } }
        } `
        -Bitince {
            Set-AramaTablosu $Sync.Sonuc
            if ($Sync.SilmeSonucu -eq 'Buyuk') {
                $yol = $Sync.SilmeParametresi
                if (Confirm-Kutu -Tehlikeli "Bu klasör Geri Dönüşüm Kutusu'na sığmayacak kadar büyük:`n`n$yol`n`nSilinirse GERİ ALINAMAZ. Kalıcı olarak silinsin mi?") { Start-KlasorSilme $yol $true }
            }
        })
    $Sync.SilmeParametresi = $Yol
}
foreach ($dugme in $UI.AracPanel.Children) {
    $dugme.Add_Click({ param($kaynak, $e) Invoke-Guvenli { Invoke-Arac "$($kaynak.Tag)" } })
}

$UI.BtnRaporAc.Add_Click({      Invoke-Guvenli { Open-SeciliRapor } })
$UI.RaporGrid.Add_MouseDoubleClick({ Invoke-Guvenli { Open-SeciliRapor } })
$UI.BtnRaporKlasoru.Add_Click({ Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Get-RaporKlasoru)`"" } })
$UI.BtnOzetYenile.Add_Click({  Invoke-Guvenli { Update-Ozet } })
$UI.BtnRaporYenile.Add_Click({  Invoke-Guvenli { Update-RaporListesi } })

$UI.BtnHaftalikKur.Add_Click({ Invoke-Guvenli { Save-HaftalikAyar } })
$UI.BtnHaftalikKaldir.Add_Click({
    Invoke-Guvenli {
        if (Confirm-Kutu 'Haftalık otomatik bakım kapatılsın mı?') { Remove-HaftalikBakim; Update-AyarSayfasi; $script:SonOzetZamani = [datetime]::MinValue }
    }
})
$UI.BtnAyarKaydet.Add_Click({ Invoke-Guvenli { Save-Secenekler } })
$UI.BtnHataTest.Add_Click({ Invoke-Guvenli {
    if (-not (Get-BakimAyarlari).HataRaporuIzni) { Show-Kutu 'Önce hata raporlama iznini etkinleştirip ayarları kaydedin.'; return }
    [void](Start-Is -Baslik 'Hata raporlama testi' -Kod { $Sync.Sonuc = Send-HataRaporu -Bolum Test -Bekle } -Bitince {
        if ($Sync.Sonuc) { Show-Kutu 'Test bildirimi Sentry tarafından kabul edildi.' }
        else { Show-Kutu 'Test bildirimi gönderilemedi. İnternet bağlantısını kontrol edin.' 'Warning' }
    })
} })
$UI.BtnTemelListe.Add_Click({ Invoke-Guvenli { Open-ListeDosyasi 'TemelGuncellemeler.txt' } })
$UI.BtnHaricListe.Add_Click({ Invoke-Guvenli { Open-ListeDosyasi 'HaricTutulanlar.txt' } })
$UI.BtnKlasorAc.Add_Click({   Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Get-VeriKlasoru)`"" } })

$UI.BtnBaslangicTara.Add_Click({   Invoke-Guvenli { Start-BaslangicTarama } })
$UI.BtnSistemDenetimi.Add_Click({ Invoke-Guvenli { Start-SistemDenetimi } })
$UI.KalintiBaslangicGrid.Add_SelectionChanged({ Invoke-Guvenli { Update-KalintiSilDugmesi } })
$UI.BtnBaslangicKalintiSil.Add_Click({ Invoke-Guvenli { Start-BaslangicKalintiSilme } })
$UI.BtnBaslangicKapat.Add_Click({  Invoke-Guvenli { Set-SeciliBaslangic $false } })
$UI.BtnBaslangicAc.Add_Click({     Invoke-Guvenli { Set-SeciliBaslangic $true } })
$UI.BtnBaslangicGorev.Add_Click({  Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\System32\Taskmgr.exe" -ArgumentList '/0 /startup' } })
$UI.BtnBaslangicKonum.Add_Click({
    Invoke-Guvenli {
        $s = $UI.BaslangicGrid.SelectedItem
        if (-not $s) { Show-Kutu 'Önce listeden bir program seçin.'; return }
        $d = "$($s.Row['Dosya'])"
        if ($d -and (Test-Path -LiteralPath $d)) { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "/select,`"$d`"" }
        else { Show-Kutu 'Bu programın dosyası bulunamadı.' 'Warning' }
    }
})
$UI.BtnGuncellemeIndir.Add_Click({ Invoke-Guvenli { if ($script:YeniSurumBilgisi) { Start-GuncellemeKurulumu $script:YeniSurumBilgisi } } })
$UI.BtnGuncellemeKapat.Add_Click({ Invoke-Guvenli { $script:GuncellemeGizli = $true; $UI.GuncellemeBant.Visibility = 'Collapsed' } })
$UI.BtnGereksizTara.Add_Click({   Invoke-Guvenli { Start-GereksizTarama } })
$UI.BtnGereksizKaldir.Add_Click({ Invoke-Guvenli { Start-GereksizKaldirma } })
$UI.BtnGereksizStore.Add_Click({  Invoke-Guvenli { Show-KaldirilanlarMenusu } })

# ------------------------------------------------------------ Menü çubuğu -------
function Update-Ozet {
    if ($script:Is) { return }
    if ($UI.MenuGenel.IsChecked) { Start-SistemOzeti }
    else { $script:SonOzetZamani = [datetime]::MinValue; $UI.MenuGenel.IsChecked = $true }   # sayfa açılınca kendisi yeniler
}
function Show-GereksizBolumu {
    $UI.MenuArac.IsChecked = $true
    $UI.AracSekmeWindows.IsSelected = $true
    # sayfa yerleşimi bitmeden kaydırma işe yaramaz
    [void]$Pencere.Dispatcher.BeginInvoke([action]{ $UI.GereksizKart.BringIntoView() }, [System.Windows.Threading.DispatcherPriority]::Loaded)
    if (-not $script:GereksizTablosu -and -not $script:Is) { Start-GereksizTarama }
}
$script:SayfaMenusu = @('MenuGenel', 'MenuBakim', 'MenuUygulama', 'MenuBaslangic', 'MenuArac', 'MenuDonanim', 'MenuRapor', 'MenuAyar')   # Ctrl+1..8

# Ayarlar > Uptoday hakkında (eski Yardım menüsünün yerine)
$UI.BtnGuncellemeDenetle.Add_Click({ Invoke-Guvenli { if (-not (Get-GuncellemeKaynagi)) { Show-Kutu "Bu kopyada güncelleme denetimi ayarlanmamış.`n`nKullandığınız sürüm: $(Get-BakimSurumu)"; return }; if ($script:Is) { Show-Kutu 'Şu anda bir işlem sürüyor. Bitince tekrar deneyin.'; return }; Start-GuncellemeDenetimi } })
$UI.BtnKilavuz.Add_Click({           Invoke-Guvenli { $y = Join-Path (Split-Path $Kok) 'OKUBENI.txt'; if (Test-Path $y) { Open-Adres $y } else { Show-Kutu 'OKUBENI.txt bulunamadı.' 'Warning' } } })
$UI.BtnProgramKlasoru.Add_Click({    Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Split-Path $Kok)`"" } })

# Kendi başlık bandımızdaki pencere düğmeleri
$UI.BtnPencereKucult.Add_Click({ $Pencere.WindowState = 'Minimized' })
$UI.BtnPencereBuyut.Add_Click({  $Pencere.WindowState = $(if ($Pencere.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) })
$UI.BtnPencereKapat.Add_Click({  $Pencere.Close() })
# Başlık çubuğu olmayan pencere ekranı kaplayınca kenarları ekran dışına taşar; o kadar içeri çek
$Pencere.Add_StateChanged({
    $buyuk = $Pencere.WindowState -eq 'Maximized'
    $k = [System.Windows.SystemParameters]::WindowResizeBorderThickness
    $UI.KokPanel.Margin = if ($buyuk) { New-Object System.Windows.Thickness(($k.Left + 1), ($k.Top + 1), ($k.Right + 1), ($k.Bottom + 1)) } else { New-Object System.Windows.Thickness(0) }
    $UI.BtnPencereBuyut.Content = if ($buyuk) { [string][char]0xE923 } else { [string][char]0xE922 }
    $UI.BtnPencereBuyut.ToolTip = if ($buyuk) { 'Önceki boyutuna getir' } else { 'Ekranı kapla' }
})

# Klavye kısayolları: F5 yenile, Ctrl+1..8 sayfalar
$Pencere.Add_PreviewKeyDown({
    param($kaynak, $e)
    if ($e.Key -eq 'F5') { Invoke-Guvenli { Update-Ozet }; $e.Handled = $true; return }
    if ([System.Windows.Input.Keyboard]::Modifiers -eq 'Control') {
        $sira = @('D1', 'D2', 'D3', 'D4', 'D5', 'D6', 'D7', 'D8').IndexOf("$($e.Key)")
        if ($sira -ge 0) { $UI[$script:SayfaMenusu[$sira]].IsChecked = $true; $e.Handled = $true }
    }
})

# Standart kullanıcı yönetici iznine başka bir hesabın şifresini girdiyse program o hesapta çalışır:
# uygulama kaldırma, kalıntı silme ve zamanlama o hesaba uygulanır. Bu işlemleri kapat ve uyar.
$script:FarkliHesap = $null
$script:KisiselDugmeler = @('BtnGereksizKaldir', 'BtnKlasorSil', 'BtnHaftalikKur', 'BtnHaftalikKaldir', 'BtnBaslangicAc', 'BtnBaslangicKapat', 'BtnTemizlikTara','BtnTemizlikTum','BtnTemizlikSecimYok','BtnTemizlikUygula','BtnKuruluTara','BtnKuruluKaldir','BtnKuruluKalinti')
function Test-HesapUyumu {
    $oturum = try { "$((Get-CimInstance Win32_ComputerSystem -Property UserName -ErrorAction Stop).UserName)" } catch { '' }
    $ben = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    if (-not $oturum -or $oturum -ieq $ben) { return }
    $script:FarkliHesap = $oturum
    foreach ($d in $script:KisiselDugmeler) { $UI[$d].IsEnabled = $false; $UI[$d].ToolTip = "$oturum hesabında kullanılamaz (program $ben olarak çalışıyor)"; [System.Windows.Controls.ToolTipService]::SetShowOnDisabled($UI[$d], $true) }
    Show-Kutu ("Uptoday $ben hesabıyla çalışıyor, ancak oturum $oturum hesabında açık.`n`n" +
               "Yönetici izni sorulduğunda başka bir hesabın şifresi girildiği için uygulama kaldırma, kalıntı silme, gelişmiş temizlik, başlangıç programlarını değiştirme, kurulu uygulamalar listesi ve haftalık bakım kapatıldı; " +
               "bunlar yanlış hesaba uygulanırdı. Windows güncellemeleri, sağlık kontrolü ve temizlik kullanılabilir.`n`n" +
               "Bu işlemler için yönetici hesabıyla oturum açın.") 'Warning'
}

$Pencere.Add_Loaded({
    Invoke-Guvenli {
        $UI.HakkindaSurum.Text = "Sürüm $(Get-BakimSurumu)"
        Test-HesapUyumu
        $UI.AramaKutusu.Text = ''
        $kayitli = @((Get-BakimAyarlari).SeciliAdimlar)
        foreach ($k in $script:AdimKutulari.Keys) { $UI[$script:AdimKutulari[$k]].IsChecked = ($kayitli -contains $k) }
        $Zamanlayici.Start()
        Start-SistemOzeti
        Start-SurumDenetimi
    }
})

$Pencere.Add_Closing({
    param($kaynak, $e)
    if ($script:Is) {
        if (Confirm-Kutu "Bir işlem hâlâ sürüyor ($($script:Is.Baslik)).`n`nYine de kapatılsın mı? (Windows'un kendi araçları arka planda bitene kadar çalışmaya devam edebilir.)") {
            try { [void]$script:Is.PS.BeginStop($null, $null) } catch {}
        } else {
            $e.Cancel = $true
        }
    }
    if (-not $e.Cancel) { Save-PencereKonumu $kaynak }
})

# ------------------------------------------------------------ Başlat ------------
# Küçük / yüksek ölçekli ekranlarda (1366x768, %150 dizüstü) pencere ekrandan taşmasın
$alan = [System.Windows.SystemParameters]::WorkArea
$Pencere.MinWidth  = [math]::Min($Pencere.MinWidth,  $alan.Width)
$Pencere.MinHeight = [math]::Min($Pencere.MinHeight, $alan.Height)
$Pencere.Width     = [math]::Min($Pencere.Width,     $alan.Width)
$Pencere.Height    = [math]::Min($Pencere.Height,    $alan.Height)
try {
    $yol = Get-PencereKayitYolu
    if ([IO.File]::Exists($yol)) {
        $kayit = [IO.File]::ReadAllText($yol,[Text.Encoding]::UTF8) | ConvertFrom-Json
        $konum = Get-GuvenliPencereKonumu $kayit $alan $Pencere.MinWidth $Pencere.MinHeight
        if ($konum) {
            $Pencere.WindowStartupLocation = 'Manual'
            $Pencere.Left = $konum.Left; $Pencere.Top = $konum.Top
            $Pencere.Width = $konum.Width; $Pencere.Height = $konum.Height
            if ($konum.Maximized) { $Pencere.WindowState = 'Maximized' }
        }
    }
} catch {}
[void]$Pencere.ShowDialog()
$Zamanlayici.Stop()

