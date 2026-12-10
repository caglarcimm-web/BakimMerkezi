$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
$program = Join-Path $kok 'Program'
$motor = Get-Module UptodayMotoru
if (-not $motor) { $motor = Import-Module (Join-Path $program 'Motor\UptodayMotoru.psm1') -DisableNameChecking -PassThru }
foreach ($deneme in @(
    @{Preference='auto'; Culture='tr-TR'; Expected='tr'},
    @{Preference='auto'; Culture='en-US'; Expected='en'},
    @{Preference='auto'; Culture='de-DE'; Expected='en'},
    @{Preference='auto'; Culture='ar-SA'; Expected='en'},
    @{Preference='auto'; Culture=''; Expected='en'},
    @{Preference='invalid'; Culture='tr-TR'; Expected='tr'},
    @{Preference='tr'; Culture='en-US'; Expected='tr'},
    @{Preference='en'; Culture='tr-TR'; Expected='en'}
)) {
    $resolved = Resolve-UptodayLanguage -Preference $deneme.Preference -WindowsCulture $deneme.Culture
    if ($resolved -cne $deneme.Expected) { throw "Language resolution failed: $($deneme.Preference), $($deneme.Culture), $resolved" }
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ('UptodayDil-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
$ayarYolu = Join-Path $dir 'Ayarlar.json'
$yenidenAcma = Join-Path $dir 'YenidenAcma.ps1'
try {
    $cocukBetik = @'
param([string]$Program, [string]$Data, [string]$Expected)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $Program 'Motor\UptodayMotoru.psm1') -DisableNameChecking
Initialize-Bakim -Kok $Program -Veri $Data -KorumaAtla
$language = Get-UptodayLanguage
if ($language -cne $Expected -or (Get-BakimAyarlari).ArayuzDili -cne $Expected) {
    throw "A new instance chose $language instead of the saved language $Expected."
}
Add-Type -AssemblyName PresentationFramework
$xaml = Read-UptodayXaml (Join-Path $Program 'Arayuz')
$window = [Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($xaml))
$caption = [Windows.Automation.AutomationProperties]::GetName($window.FindName('MenuAyar'))
$expectedCaption = if ($Expected -eq 'tr') { 'Ayarlar' } else { 'Settings' }
if ($caption -cne $expectedCaption) { throw "A new instance opened with the wrong language: $caption." }
Write-Host "New Windows PowerShell instance opened with saved language $language ($caption)."
'@
    [IO.File]::WriteAllText($yenidenAcma, $cocukBetik, [Text.UTF8Encoding]::new($true))
    & $motor {
        param($dir, $program, $ayarYolu, $yenidenAcma)
        $oncekiDil = $script:UptodayLanguage
        $oncekiVeri = $script:Veri
        try {
            $script:Veri = $dir
            [IO.File]::WriteAllText($ayarYolu, '{"RaporSaklamaGun":45,"GeriBildirimIzni":false}')
            $ayar = Get-BakimAyarlari
            if ($ayar.ArayuzDili -cne 'auto' -or $ayar.RaporSaklamaGun -ne 45) { throw 'Legacy settings did not default to Windows language.' }
            $ayar.ArayuzDili = 'en'
            Save-BakimAyarlari $ayar
            $ayar = Get-BakimAyarlari
            if ($ayar.ArayuzDili -cne 'en' -or $ayar.RaporSaklamaGun -ne 45 -or $ayar.GeriBildirimIzni) { throw 'Language and existing settings were not preserved.' }

            Add-Type -AssemblyName PresentationFramework
            foreach ($choice in 'tr','en') {
                $script:UptodayLanguage = $choice
                $xaml = Read-UptodayXaml (Join-Path $program 'Arayuz')
                $window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
                $window.FindName('SayfaGenel').Visibility = 'Collapsed'
                $settings = $window.FindName('SayfaAyar')
                $settings.Visibility = 'Visible'
                $size = [Windows.Size]::new(960,600)
                $window.Content.Measure($size)
                $window.Content.Arrange([Windows.Rect]::new(0,0,$size.Width,$size.Height))
                $window.Content.UpdateLayout()
                $selector = $window.FindName('AyarDil')
                $selectorBottom = $selector.TranslatePoint([Windows.Point]::new(0,0),$settings).Y + $selector.ActualHeight
                if ($settings.VerticalOffset -ne 0 -or $selector.ActualHeight -le 0 -or $selectorBottom -gt $settings.ViewportHeight) {
                    throw "The language selector is not visible without scrolling in $choice."
                }
                $menu = $window.FindName('MenuAyar')
                $caption = [System.Windows.Automation.AutomationProperties]::GetName($menu)
                $tags = ($window.FindName('AyarDil').Items | ForEach-Object Tag) -join ','
                $expectedCaption = if ($choice -eq 'tr') { 'Ayarlar' } else { 'Settings' }
                $expectedCulture = if ($choice -eq 'tr') { 'tr-TR' } else { 'en-US' }
                if ($caption -cne $expectedCaption -or $window.Language.IetfLanguageTag -ine $expectedCulture -or
                    $tags -cne 'auto,tr,en' -or $window.Title -cne 'Uptoday') { throw "Incorrect localized interface: $choice/$caption/$tags" }
            }

            $UI = @{
                AyarDil = $window.FindName('AyarDil')
                AyarRaporAc = $window.FindName('AyarRaporAc')
                AyarRaporGun = $window.FindName('AyarRaporGun')
                AyarGeriBildirim = $window.FindName('AyarGeriBildirim')
                ArkaPlanBaslangicDurum = $window.FindName('ArkaPlanBaslangicDurum')
                BtnArkaPlanBaslangicAc = $window.FindName('BtnArkaPlanBaslangicAc')
                BtnArkaPlanBaslangicKapat = $window.FindName('BtnArkaPlanBaslangicKapat')
                HaftalikDurum = $window.FindName('HaftalikDurum')
                BtnHaftalikKaldir = $window.FindName('BtnHaftalikKaldir')
            }
            $script:TercihMesaji = $null
            function Get-UptodayBackgroundStartup { [pscustomobject]@{Toplam=5; Etkin=5; Gorevler=@(1,2,3,4,5)} }
            function Show-Kutu($metin) { $script:TercihMesaji = $metin }
            function Get-HaftalikBakim { [pscustomobject]@{Kurulu=$false} }
            function Get-Firca($renk) { [Windows.Media.Brushes]::Gray }
            . (Join-Path $program 'Arayuz\Ayarlar.ps1')
            Update-AyarSayfasi
            if ($UI.ArkaPlanBaslangicDurum.Text -notmatch '^On\.' -or $UI.BtnArkaPlanBaslangicAc.IsEnabled -or -not $UI.BtnArkaPlanBaslangicKapat.IsEnabled) {
                throw 'The startup setting does not reflect the active update tasks.'
            }
            if ($UI.AyarDil.SelectedItem.Tag -cne 'en' -or (Test-AyarDegisti)) { throw 'Settings did not load the saved language.' }
            $UI.AyarDil.SelectedIndex = 1
            if (-not (Test-AyarDegisti)) { throw 'Changing the language did not mark settings as edited.' }
            Save-Secenekler
            if ((Get-BakimAyarlari).ArayuzDili -cne 'tr' -or $script:TercihMesaji -notmatch 'Close and reopen') {
                throw 'The settings page did not save the new language or explain when it takes effect.'
            }
            $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            & $powershell -NoProfile -STA -ExecutionPolicy Bypass -File $yenidenAcma -Program $program -Data $dir -Expected tr
            if ($LASTEXITCODE -ne 0) { throw 'Reopening in Turkish failed.' }

            $UI.AyarDil.SelectedIndex = 2
            Save-Secenekler
            & $powershell -NoProfile -STA -ExecutionPolicy Bypass -File $yenidenAcma -Program $program -Data $dir -Expected en
            if ($LASTEXITCODE -ne 0) { throw 'Reopening in English failed.' }
            Remove-Variable -Name TercihMesaji -Scope Script
        } finally {
            $script:UptodayLanguage = $oncekiDil
            $script:Veri = $oncekiVeri
        }
    } $dir $program $ayarYolu $yenidenAcma
} finally {
    foreach ($file in $ayarYolu, $yenidenAcma, (Join-Path $dir 'TemelGuncellemeler.txt'), (Join-Path $dir 'HaricTutulanlar.txt')) {
        [IO.File]::Delete($file)
    }
    $raporlar = Join-Path $dir 'Raporlar'
    if ([IO.Directory]::Exists($raporlar)) { [IO.Directory]::Delete($raporlar, $false) }
    [IO.Directory]::Delete($dir, $false)
}
Write-Host 'Turkish, English and fallback locale selection, language persistence, and both WPF layouts passed.'
