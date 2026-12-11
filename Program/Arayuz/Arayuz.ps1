# Uptoday - Arayüz
# Uptoday.ps1 tarafından çağrılır ($Kok, $BetikYolu, $MotorYolu hazır ve motor yüklü olmalı).
# Uzun işlemler arka planda ayrı bir PowerShell çalışma alanında yürür; pencere donmaz.

try {
    if (-not ('Uptoday.DpiNative' -as [type])) {
        Add-Type -Namespace Uptoday -Name DpiNative -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context); [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);' -ErrorAction Stop
    }
    [AppContext]::SetSwitch('Switch.System.Windows.DoNotScaleForDpiChanges', $false)
    if (-not [Uptoday.DpiNative]::SetProcessDpiAwarenessContext([IntPtr](-4))) {
        [void][Uptoday.DpiNative]::SetThreadDpiAwarenessContext([IntPtr](-4))
    }
} catch {} # Older Windows keeps its default DPI behavior.
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ------------------------------------------------------------ Pencereyi yükle --
$Xaml = Read-UptodayXaml (Join-Path $Kok 'Arayuz')
$Pencere = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $Xaml))

# Görev çubuğunda PowerShell yerine programın kendi adı ve simgesi görünsün
try {
    Add-Type -Namespace Uptoday -Name Kabuk -MemberDefinition '[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);' -ErrorAction Stop
    [void][Uptoday.Kabuk]::SetCurrentProcessExplicitAppUserModelID('Uptoday.Uygulama')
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
        if (-not ('Uptoday.PencereDwm' -as [type])) {
            Add-Type -Namespace Uptoday -Name PencereDwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);' -ErrorAction Stop
        }
        $hwnd = ([System.Windows.Interop.WindowInteropHelper]::new($Pencere)).Handle
        if ($hwnd -ne [IntPtr]::Zero) {
            $tercih = 2 # DWMWCP_ROUND; Windows 11 applies the appropriate radius.
            [void][Uptoday.PencereDwm]::DwmSetWindowAttribute($hwnd, 33, [ref]$tercih, 4)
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

function New-UptodayDialog([string]$Metin, [string]$Ikon = 'Information', [switch]$Onay, [switch]$Tehlikeli) {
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
    $ok.Content = if ($Onay) { (Get-UptodayText 'Evet' 'Yes') } else { (Get-UptodayText 'Tamam' 'OK') }
    $ok.Style = $Pencere.FindResource('AnaDugme')
    # Enter yalnızca geri alınamaz işlemlerde "Hayır"a gider; bilgi kutusu Esc ile de kapanır
    $ok.IsDefault = -not ($Onay -and $Tehlikeli)
    $ok.IsCancel = -not $Onay
    $ok.Add_Click({ param($sender,$eventArgs) [System.Windows.Window]::GetWindow($sender).DialogResult = $true })
    [void]$buttons.Children.Add($ok)
    $no = $null
    if ($Onay) {
        $no = [System.Windows.Controls.Button]::new()
        $no.Content = (Get-UptodayText 'Hayır' 'No')
        $no.Style = $Pencere.FindResource('IkincilDugme')
        $no.Margin = [System.Windows.Thickness]::new(8,0,0,0)
        $no.IsDefault = [bool]$Tehlikeli
        $no.IsCancel = $true
        [void]$buttons.Children.Add($no)
        if ($Tehlikeli) { $d.Add_Loaded({ param($sender,$eventArgs) $cancel = $sender.Content.Children[0].Children[1]; [void]$cancel.Focus() }) }
    }
    $card = [System.Windows.Controls.Border]::new()
    $card.Style = $Pencere.FindResource('Kart')
    $body = [System.Windows.Controls.DockPanel]::new()
    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Style = $Pencere.FindResource('KartBaslik')
    $title.Text = switch ($Ikon) { 'Error' { (Get-UptodayText 'İşlem hatası' 'Operation failed') } 'Warning' { (Get-UptodayText 'Dikkat' 'Warning') } 'Question' { (Get-UptodayText 'Onay gerekiyor' 'Confirmation required') } default { (Get-UptodayText 'Bilgilendirme' 'Information') } }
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
        try { $d = New-UptodayDialog $Metin $ikon -Onay -Tehlikeli:$Tehlikeli; return ($d.Window.ShowDialog() -eq $true) }
        catch {}
    }
    $varsayilan = if ($Tehlikeli) { [System.Windows.MessageBoxResult]::No } else { [System.Windows.MessageBoxResult]::Yes }
    $c = [System.Windows.MessageBox]::Show($Pencere, $Metin, 'Uptoday', [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]$ikon, $varsayilan)
    return ($c -eq [System.Windows.MessageBoxResult]::Yes)
}

function Write-HataGunlugu([string]$Metin) {
    if ($script:SaltOkunur) { return }
    try { Add-Content -Path (Join-Path (Get-RaporKlasoru) 'Hata.log') -Value "$(Get-Date -Format 's')  $Metin" -Encoding UTF8 } catch {}
}

# Olay işleyicilerinde oluşan hataları yakalar, kullanıcıya gösterir ve kaydeder.
function Invoke-Guvenli([scriptblock]$Blok) {
    try { & $Blok }
    catch {
        [void](Send-HataRaporu -Bolum Arayuz -Hata $_)
        Write-HataGunlugu ($_ | Out-String)
        Show-Kutu (Get-UptodayText "Beklenmeyen bir hata oluştu:`n`n$($_.Exception.Message)`n`nSorun sürerse bu mesajın ekran görüntüsünü geliştiriciye gönderin." "An unexpected error occurred.`n`n$($_.Exception.Message)`n`nIf the problem persists, send a screenshot of this message to the developer.") 'Error'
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
    IzinIptal = $false
    Parametre = $null
})
$script:Is = $null

$IsOnEki = @'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$ErrorActionPreference = 'Continue'
Import-Module $MotorYolu -Force -DisableNameChecking -ErrorAction Stop
Initialize-Bakim -Kok $Kok -Veri $VeriKoku -ArayuzDili $ArayuzDili -KorumaAtla -SaltOkunur:$SaltOkunur -Cikis { param($o) $Sync.Kuyruk.Enqueue($o) }
$P = $Sync.Parametre
'@

$script:IsBasliklariEn = @{
    'Tümünü güncelle' = 'Update all'
    'Genel Bakış yükleniyor' = 'Loading overview'
    'Gelişmiş temizlik taraması' = 'Scanning for cleanup candidates'
    'Gelişmiş temizlik uygulanıyor' = 'Cleaning up'
    'Uygulamalar taranıyor' = 'Scanning applications'
    'Uygulamalar güncelleniyor' = 'Updating applications'
    'Sürücüler taranıyor' = 'Scanning drivers'
    'Sürücüler kuruluyor' = 'Installing drivers'
    'Güncellemeler denetleniyor' = 'Checking for updates'
    'Güncelleme indiriliyor' = 'Downloading update'
    'Bilgisayar taranıyor' = 'Scanning the computer'
    'Güncelleme kayıtları okunuyor' = 'Reading update history'
}

function Get-IsGorunenBaslik([string]$Baslik) {
    if ((Get-UptodayLanguage) -eq 'tr') { return $Baslik }
    if ($script:IsBasliklariEn.ContainsKey($Baslik)) { return $script:IsBasliklariEn[$Baslik] }
    if ($Baslik -match "^'(.+)' aranıyor$") { return "Searching for '$($Matches[1])'" }
    return $Baslik
}

function Start-Is {
    param([string]$Baslik, [scriptblock]$Kod, $Parametre = $null, [scriptblock]$Bitince = $null, [string]$YoneticiIslemi, [scriptblock]$IptalOlunca)
    if ($script:Is) { Show-Kutu (Get-UptodayText 'Şu anda başka bir işlem sürüyor. Lütfen bitmesini bekleyin.' 'Another operation is running. Wait for it to finish.') 'Warning'; return $false }

    $Sync.Sonuc = $null; $Sync.Hata = $null; $Sync.IzinIptal = $false; $Sync.Parametre = $Parametre; $Sync.WingetYok = $false
    $yukseltilmisIs = ($Baslik -eq 'Tümünü güncelle') -or ($YoneticiIslemi -and $script:SaltOkunur)
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sync', $Sync)
    $rs.SessionStateProxy.SetVariable('MotorYolu', $MotorYolu)
    $rs.SessionStateProxy.SetVariable('Kok', $Kok)
    $rs.SessionStateProxy.SetVariable('VeriKoku', (Get-VeriKlasoru))
    $rs.SessionStateProxy.SetVariable('ArayuzDili', (Get-UptodayLanguage))
    $rs.SessionStateProxy.SetVariable('SaltOkunur', [bool]$script:SaltOkunur)
    if ($YoneticiIslemi) { $rs.SessionStateProxy.SetVariable('YoneticiIslemi', $YoneticiIslemi) }

    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $calisacak = if ($YoneticiIslemi) {
        '$Sync.Sonuc = Invoke-UptodayElevatedOperation -Islem $YoneticiIslemi -Veri $P -Kok $Kok -Cikis { param($o) $Sync.Kuyruk.Enqueue($o) }'
    } else { $Kod.ToString() }
    $sonEk = @'
} catch [OperationCanceledException] {
    $Sync.IzinIptal = $true
} catch {
    $Sync.Hata = ($_ | Out-String)
    [void](Send-HataRaporu -Bolum ArkaPlan -Hata $_)
}
'@
    $betik = "try {`n" + $IsOnEki + "`n" + $calisacak + "`n" + $sonEk
    [void]$ps.AddScript($betik)

    $gorunenBaslik = Get-IsGorunenBaslik $Baslik
    $script:Is = @{ GorunenBaslik = $gorunenBaslik; PS = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); Bitince = $Bitince; IptalOlunca = $IptalOlunca; Yukseltilmis = $yukseltilmisIs; Baslik = $Baslik; Durduruldu = $false }
    Set-Mesgul $true $gorunenBaslik
    return $true
}

function Stop-Is {
    if (-not $script:Is -or $script:Is.Yukseltilmis) { return }
    $script:Is.Durduruldu = $true
    $UI.DurumMetni.Text = (Get-UptodayText 'Durduruluyor... (çalışan Windows aracı kendi adımını bitirince durur)' 'Stopping. The Windows tool will finish its current step first.')
    $UI.BtnDurdur.IsEnabled = $false
    [void]$script:Is.PS.BeginStop($null, $null)
}

# Durdurulan / hata veren işin sayfasında "taranıyor..." yazısı takılı kalmasın: iş başlığı -> özet metni
$script:IsOzetleri = @{
    'Uygulamalar taranıyor' = 'UygulamaOzet'; 'Uygulamalar güncelleniyor' = 'UygulamaOzet'
    'Sürücüler taranıyor' = 'SurucuOzet'; 'Sürücüler kuruluyor' = 'SurucuOzet'
    'Gelişmiş temizlik taraması' = 'TemizlikOzet'; 'Gelişmiş temizlik uygulanıyor' = 'TemizlikOzet'
    'Bilgisayar taranıyor' = 'OzetZamani'; 'Güncellemeler denetleniyor' = 'GuncellemeYenidenBaslat'
}
# Bitince Genel Bakış'taki bilgiyi eskiten işler (disk alanı, kurulu yazılım, güncellemeler)
$script:DurumDegistirenIsler = @('Sürücüler kuruluyor', 'Uygulamalar güncelleniyor', 'Gelişmiş temizlik uygulanıyor')

function Complete-Is {
    $is = $script:Is
    $script:Is = $null
    try {
        try { [void]$is.PS.EndInvoke($is.Handle) } catch { if (-not $is.Durduruldu) { $Sync.Hata = ($_ | Out-String) } }
        try { $is.PS.Dispose(); $is.Runspace.Close(); $is.Runspace.Dispose() } catch {}
        Receive-Kuyruk
    } finally { Set-Mesgul $false }   # ne olursa olsun düğmeler kilitli kalmasın
    if ($is.Baslik -in $script:DurumDegistirenIsler) { $script:SonOzetZamani = [datetime]::MinValue }

    if ($Sync.IzinIptal) { $is.Durduruldu = $true }
    if ($is.Durduruldu -or $Sync.Hata) {
        $ozet = $script:IsOzetleri[$is.Baslik]
        if ($ozet) { $UI[$ozet].Text = if ($is.Durduruldu) { (Get-UptodayText 'İşlem durduruldu. Yeniden denemek için tarayın.' 'Operation stopped. Scan again to retry.') } else { (Get-UptodayText 'İşlem tamamlanamadı. Yeniden deneyin.' 'The operation could not be completed. Try again.') } }
    }
    if ($is.Durduruldu) {
        $durdurma = if ($Sync.IzinIptal) {
            Get-UptodayText 'Yönetici onayı iptal edildi. İşlem başlatılmadı.' 'Administrator approval was canceled. The operation did not start.'
        } else { Get-UptodayText 'İşlem kullanıcı tarafından durduruldu.' 'You stopped the operation.' }
        if ($Sync.IzinIptal) {
            Show-Kutu $durdurma
            if ($is.IptalOlunca) { Invoke-Guvenli $is.IptalOlunca; return }
        }
        if ($is.Baslik -eq 'Genel Bakış yükleniyor') { $script:SonOzetZamani = [datetime]::MinValue }
        if ($is.Baslik -eq 'Gelişmiş temizlik uygulanıyor') { Start-TemizlikTarama }
        elseif ($is.Baslik -eq 'Sürücüler kuruluyor') {
            $UI.SurucuOzet.Text = (Get-UptodayText 'Bekleme durduruldu. Windows Update işlemi sürüyor olabilir. İşlem tamamlanınca yeniden tarayın.' 'Stopped waiting. Windows Update may still be running. Scan again once it finishes.')
        }
        return
    }
    if ($Sync.Hata) {
        Write-HataGunlugu $Sync.Hata
        $ilkSatir = ("$($Sync.Hata)" -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
        Show-Kutu (Get-UptodayText "İşlem sırasında beklenmeyen bir hata oluştu:`n`n$ilkSatir`n`nAyrıntılar: $(Join-Path (Get-RaporKlasoru) 'Hata.log')" "An unexpected error occurred.`n`n$ilkSatir`n`nDetails: $(Join-Path (Get-RaporKlasoru) 'Hata.log')") 'Error'
        if ($is.Baslik -eq 'Genel Bakış yükleniyor') { $UI.OzetZamani.Text = Get-UptodayText 'Sistem bilgileri okunamadı' 'Could not read system information' }
        return
    }
    if ($is.Bitince) { Invoke-Guvenli $is.Bitince }
    # Genel Bakış açıkken bilgisi eskidiyse hemen yenile
    if (-not $script:Is -and $UI.SayfaGenel.IsVisible -and $script:SonOzetZamani -eq [datetime]::MinValue) { Start-SistemOzeti }
}

$script:IslemDugmeleri = @('BtnTumunuGuncelle','BtnKaynakGuncelle','BtnTumunuTara','BtnKaynakTara','BtnSurucuTara','BtnSurucuKur','BtnUygulamaTara','BtnUygulamaGuncelle','BtnGuncellemeIndir','BtnGuncellemeDenetle','BtnGuncellemeGecmisiYenile','BtnSaglikTara','BtnTemizlikTara')
function Set-Mesgul([bool]$Mesgul, [string]$Metin = '') {
    foreach ($d in $script:IslemDugmeleri) { $UI[$d].IsEnabled = -not $Mesgul }
    Update-TemizlikSecim
    Update-UygulamaTekrar
    if ($script:FarkliHesap) { foreach ($d in $script:KisiselDugmeler) { $UI[$d].IsEnabled = $false } }
    $UI.BtnDurdur.IsEnabled = -not ($Mesgul -and $script:Is.Yukseltilmis)
    # Süren işlem kutusu başlık bandında; boştayken gizli
    $UI.IsKutusu.Visibility = if ($Mesgul) { 'Visible' } else { 'Collapsed' }
    $UI.DurumIlerleme.IsIndeterminate = $true
    $UI.DurumMetni.Text = if ($Mesgul) { "$Metin..." } else { '' }
}

function Show-MesajNesnesi($o) {
    switch ($o.Tur) {
        'ILERLEME' {
            $belirsiz = $o.Yuzde -lt 0
            $UI.DurumIlerleme.IsIndeterminate = $belirsiz
            if (-not $belirsiz) {
                $UI.DurumIlerleme.Value = [math]::Max(0,$o.Yuzde)
            }
            if (-not $script:Is.Durduruldu) { $UI.DurumMetni.Text = "Uptoday · $($o.Metin)" }
        }
        default {
            if ($o.Tur -ne 'HAM' -and $script:Is -and -not $script:Is.Durduruldu) {
                $on = $script:Is.GorunenBaslik
                $UI.DurumMetni.Text = "$on  —  $($o.Metin)"
            }
        }
    }
}

function Receive-Kuyruk {
    $o = $null; $n = 0
    while ($n -lt 80 -and $Sync.Kuyruk.TryDequeue([ref]$o)) { Show-MesajNesnesi $o; $n++ }
}

$Zamanlayici = New-Object System.Windows.Threading.DispatcherTimer
$Zamanlayici.Interval = [TimeSpan]::FromMilliseconds(150)
$Zamanlayici.Add_Tick({
    try {
        Receive-Kuyruk
        if ($script:Is -and $script:Is.Handle.IsCompleted -and $Sync.Kuyruk.IsEmpty) { Complete-Is }
        if ($script:SurumDenetimi -and $script:SurumDenetimi.Handle.IsCompleted) { Complete-SurumDenetimi }
    } catch { Write-HataGunlugu ($_ | Out-String) }
})

# ------------------------------------------------------------ Sayfalar ----------
$script:Sayfalar = [ordered]@{
    Genel    = @('SayfaGenel',    (Get-UptodayText 'Genel Bakış' 'Overview'),  (Get-UptodayText 'Bilgisayarınızın genel durumu' 'Your computer at a glance'), 0xE80F)
    Uygulama = @('SayfaUygulama', (Get-UptodayText 'Güncellemeler' 'Updates'),  (Get-UptodayText 'Windows, Store, sürücüler ve programlar' 'Windows, Store, drivers and programs'), 0xE71D)
    Arac     = @('SayfaArac', (Get-UptodayText 'Temizlik' 'Cleanup'),     (Get-UptodayText 'Geçici dosyalar' 'Temporary files'), 0xE74D)
    Rapor    = @('SayfaRapor',    (Get-UptodayText 'Geçmiş' 'History'),     (Get-UptodayText 'Güncellemeler ve bakım raporları' 'Updates and maintenance reports'), 0xE8A5)
    Ayar     = @('SayfaAyar',     (Get-UptodayText 'Ayarlar' 'Settings'),      (Get-UptodayText 'Otomatik güncellemeler ve seçenekler' 'Automatic updates and preferences'), 0xE713)
}
$script:SonOzetZamani = [datetime]::MinValue

function Show-Sayfa([string]$Ad) {
    if ($Ad -ne 'Ayar') { Confirm-AyarKaydi }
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
        'Rapor' { Update-RaporListesi; if (-not $script:Is) { Start-GuncellemeGecmisi } }
        'Ayar'  { Update-AyarSayfasi }
    }
}

# ------------------------------------------------------------ Sayfa dosyaları ---
# Yeni dosya eklerken yalnızca buraya ekleyin; kurulum bu satırlardan gerekli dosyaları bulur.
. (Join-Path $PSScriptRoot 'GenelBakis.ps1')
. (Join-Path $PSScriptRoot 'Uygulamalar.ps1')
. (Join-Path $PSScriptRoot 'Araclar.ps1')
. (Join-Path $PSScriptRoot 'ProgramGuncelleme.ps1')
. (Join-Path $PSScriptRoot 'Raporlar.ps1')
. (Join-Path $PSScriptRoot 'Ayarlar.ps1')

# ------------------------------------------------------------ Olaylar -----------
$UI.BtnGuncellemeGecmisiYenile.Add_Click({ Invoke-Guvenli { Start-GuncellemeGecmisi } })
$UI.GuncellemeGecmisSecim.Add_SelectionChanged({ Invoke-Guvenli { Show-GuncellemeGecmisAyrintisi } })
$UI.MenuGenel.Add_Checked({    Invoke-Guvenli { Show-Sayfa 'Genel' } })
$UI.MenuUygulama.Add_Checked({ Invoke-Guvenli { Show-Sayfa 'Uygulama' } })
$UI.MenuArac.Add_Checked({     Invoke-Guvenli { Show-Sayfa 'Arac' } })
$UI.MenuAyar.Add_Checked({     Invoke-Guvenli { Show-Sayfa 'Ayar' } })

$UI.MenuRapor.Add_Checked({ Invoke-Guvenli { Show-Sayfa 'Rapor' } })
$UI.BtnGecmisiAc.Add_Click({ $UI.SekmeGecmis.IsSelected = $true; $UI.MenuRapor.IsChecked = $true })
$UI.BtnTumunuGuncelle.Add_Click({ Invoke-Guvenli { Start-TumGuncellemeler } })
$UI.BtnKaynakGuncelle.Add_Click({ Invoke-Guvenli { Start-TumGuncellemeler } })
$UI.BtnTumunuTara.Add_Click({ Invoke-Guvenli { Start-TumKaynaklar } })
$UI.BtnKaynakTara.Add_Click({ Invoke-Guvenli { Start-TumKaynaklar } })
$UI.BtnWindowsAc.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-settings:windowsupdate' } })
$UI.BtnStoreAc.Add_Click({ Invoke-Guvenli { Open-Adres 'ms-windows-store://downloadsandupdates' } })
$UI.BtnDurdur.Add_Click({
    Invoke-Guvenli {
        if (Confirm-Kutu (Get-UptodayText "'$($script:Is.Baslik)' durdurulsun mu?" "Stop '$($script:Is.GorunenBaslik)'?")) { Stop-Is }
    }
})

$UI.BtnUygulamaTara.Add_Click({     Invoke-Guvenli { Start-UygulamaTarama } })
$UI.BtnUygulamaTekrar.Add_Click({ Invoke-Guvenli { Select-UygulamaTekrar } })
$UI.BtnUygulamaGuncelle.Add_Click({ Invoke-Guvenli { Start-SeciliGuncelleme } })

$UI.BtnTemizlikTara.Add_Click({ Invoke-Guvenli { Start-TemizlikTarama } })
$UI.BtnTemizlikTekrar.Add_Click({ Invoke-Guvenli { Set-TemizlikKategoriSecimi -Tekrar } })
$UI.BtnTemizlikTum.Add_Click({ Invoke-Guvenli { Set-TemizlikKategoriSecimi } })
$UI.BtnTemizlikSecimYok.Add_Click({ Invoke-Guvenli { $UI.TemizlikGrid.UnselectAll() } })
$UI.BtnTemizlikUygula.Add_Click({ Invoke-Guvenli { Start-SeciliTemizlik } })
$UI.TemizlikGrid.Add_SelectionChanged({ Invoke-Guvenli { Update-TemizlikSecim } })
$UI.BtnSaglikTara.Add_Click({  Invoke-Guvenli { Start-SaglikTaramasi } })

$UI.BtnArkaPlanBaslangicAc.Add_Click({ Invoke-Guvenli { Save-ArkaPlanBaslangicAyari $true } })
$UI.BtnArkaPlanBaslangicKapat.Add_Click({ Invoke-Guvenli { Save-ArkaPlanBaslangicAyari $false } })
$UI.BtnAyarKaydet.Add_Click({ Invoke-Guvenli { Save-Secenekler } })
$UI.BtnTemelListe.Add_Click({ Invoke-Guvenli { Open-ListeDosyasi 'TemelGuncellemeler.txt' } })
$UI.BtnHaricListe.Add_Click({ Invoke-Guvenli { Open-ListeDosyasi 'HaricTutulanlar.txt' } })
$UI.BtnKlasorAc.Add_Click({   Invoke-Guvenli { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList "`"$(Get-VeriKlasoru)`"" } })

$UI.BtnGuncellemeIndir.Add_Click({ Invoke-Guvenli { if ($script:YeniSurumBilgisi) { Start-GuncellemeKurulumu $script:YeniSurumBilgisi } } })
$UI.BtnGuncellemeKapat.Add_Click({ Invoke-Guvenli { $script:GuncellemeGizli = $true; $UI.GuncellemeBant.Visibility = 'Collapsed' } })
$script:SayfaMenusu = @('MenuGenel','MenuUygulama','MenuArac','MenuRapor','MenuAyar')
$UI.BtnGuncellemeDenetle.Add_Click({ Invoke-Guvenli { if (-not (Get-GuncellemeKaynagi)) { Show-Kutu (Get-UptodayText "Bu kopyada güncelleme denetimi ayarlanmamış.`n`nKullandığınız sürüm: $(Get-BakimSurumu)" "Update checks are unavailable in this copy.`n`nYour version: $(Get-BakimSurumu)"); return }; if ($script:Is) { Show-Kutu (Get-UptodayText 'Şu anda bir işlem sürüyor. Bitince tekrar deneyin.' 'An operation is already running. Try again once it finishes.'); return }; Start-GuncellemeDenetimi } })
$UI.BtnKilavuz.Add_Click({           Invoke-Guvenli { $y = Join-Path (Split-Path $Kok) 'OKUBENI.txt'; if (Test-Path $y) { Open-Adres $y } else { Show-Kutu (Get-UptodayText 'OKUBENI.txt bulunamadı.' 'OKUBENI.txt was not found.') 'Warning' } } })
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
    $UI.BtnPencereBuyut.ToolTip = if ($buyuk) { (Get-UptodayText 'Önceki boyutuna getir' 'Restore') } else { (Get-UptodayText 'Ekranı kapla' 'Maximize') }
    [System.Windows.Automation.AutomationProperties]::SetName($UI.BtnPencereBuyut, $UI.BtnPencereBuyut.ToolTip)
})

# F5 her zaman açık sayfayı yeniler (önceden hangi sayfada olursa olsun Genel Bakış'a atlıyordu)
function Update-GecerliSayfa {
    if ($script:Is) { return }
    if ($UI.MenuGenel.IsChecked) { Start-SistemOzeti }
    elseif ($UI.MenuUygulama.IsChecked) {
        if ($UI.UygulamaSekmeSurucu.IsSelected) { Start-SurucuTarama }
        elseif ($UI.SekmeKaynaklar.IsSelected) { Start-TumKaynaklar }
        else { Start-UygulamaTarama }
    }
    elseif ($UI.MenuArac.IsChecked) { Start-TemizlikTarama }
    elseif ($UI.SayfaRapor.Visibility -eq 'Visible') { Update-RaporListesi; Start-GuncellemeGecmisi }
    elseif ($UI.MenuAyar.IsChecked -and -not (Test-AyarDegisti)) { Update-AyarSayfasi }   # kaydedilmemiş değişikliği silme
}
# Klavye kısayolları: F5 açık sayfayı yenile, Ctrl+1..5 sayfalar
$Pencere.Add_PreviewKeyDown({
    param($kaynak, $e)
    if ($e.Key -eq 'F5') { Invoke-Guvenli { Update-GecerliSayfa }; $e.Handled = $true; return }
    if ([System.Windows.Input.Keyboard]::Modifiers -eq 'Control') {
        $sira = @('D1', 'D2', 'D3', 'D4', 'D5').IndexOf("$($e.Key)")
        if ($sira -ge 0) { $UI[$script:SayfaMenusu[$sira]].IsChecked = $true; $e.Handled = $true }
    }
})

# Standart kullanıcı yönetici iznine başka bir hesabın şifresini girdiyse program o hesapta çalışır:
# uygulama kaldırma, kalıntı silme ve zamanlama o hesaba uygulanır. Bu işlemleri kapat ve uyar.
$script:FarkliHesap = $null
$script:KisiselDugmeler = @('BtnTumunuGuncelle','BtnKaynakGuncelle','BtnTumunuTara','BtnKaynakTara','BtnTemizlikTara','BtnTemizlikTum','BtnTemizlikSecimYok','BtnTemizlikUygula')
function Test-HesapUyumu {
    $oturum = try { "$((Get-CimInstance Win32_ComputerSystem -Property UserName -ErrorAction Stop).UserName)" } catch { '' }
    $ben = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    if (-not $oturum -or $oturum -ieq $ben) { return }
    $script:FarkliHesap = $oturum
    foreach ($d in $script:KisiselDugmeler) { $UI[$d].IsEnabled = $false; $UI[$d].ToolTip = (Get-UptodayText "$oturum hesabında kullanılamaz (program $ben olarak çalışıyor)" "Unavailable for $oturum (the application is running as $ben)"); [System.Windows.Controls.ToolTipService]::SetShowOnDisabled($UI[$d], $true) }
    $tr = "Uptoday $ben hesabıyla çalışıyor, ancak oturum $oturum hesabında açık.`n`n" +
              "Bu oturumda temizlik ve toplu tarama kullanılamaz. " +
          "Bu işlemler için yönetici hesabıyla oturum açın."
    $en = "Uptoday is running as $ben, but the Windows session belongs to $oturum.`n`n" +
              "Cleanup and combined scans are unavailable in this session. " +
          "Sign in with an administrator account to use these features."
    Show-Kutu (Get-UptodayText $tr $en) 'Warning'
}

$Pencere.Add_Loaded({
    Invoke-Guvenli {
        $UI.HakkindaSurum.Text = (Get-UptodayText "Sürüm $(Get-BakimSurumu)" "Version $(Get-BakimSurumu)")
        Test-HesapUyumu
        $Zamanlayici.Start()
        Start-SistemOzeti
        Start-SurumDenetimi
    }
})

$Pencere.Add_Closing({
    param($kaynak, $e)
    if ($script:Is.Yukseltilmis) {
        $e.Cancel = $true
        Show-Kutu (Get-UptodayText 'Yönetici işlemi sürüyor. Uptoday''i kapatmadan önce bitmesini bekleyin.' 'An administrator operation is running. Wait for it to finish before closing Uptoday.') 'Warning'
        return
    }
    if ($script:Is) {
        if (Confirm-Kutu (Get-UptodayText "Bir işlem hâlâ sürüyor ($($script:Is.Baslik)).`n`nYine de kapatılsın mı? (Windows'un kendi araçları arka planda bitene kadar çalışmaya devam edebilir.)" "An operation is still running ($($script:Is.GorunenBaslik)).`n`nClose anyway? Windows tools may keep running in the background until they finish.")) {
            try { [void]$script:Is.PS.BeginStop($null, $null) } catch {}
        } else {
            $e.Cancel = $true
        }
    }
    if (-not $e.Cancel) { Confirm-AyarKaydi; Save-PencereKonumu $kaynak }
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
        # İkinci ekranda kapatılan pencere orada açılsın: tüm ekranları kapsayan alana göre sınırla.
        # shortcut: farklı boyutlu ekranlar arasındaki boşluğa denk gelen konum düzeltilmez; şikâyet gelirse ekran bazlı denetime geç
        $sanal = [System.Windows.Rect]::new([System.Windows.SystemParameters]::VirtualScreenLeft, [System.Windows.SystemParameters]::VirtualScreenTop,
                                            [System.Windows.SystemParameters]::VirtualScreenWidth, [System.Windows.SystemParameters]::VirtualScreenHeight)
        if ($sanal.Width -lt $alan.Width -or $sanal.Height -lt $alan.Height) { $sanal = $alan }
        $konum = Get-GuvenliPencereKonumu $kayit $sanal $Pencere.MinWidth $Pencere.MinHeight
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

