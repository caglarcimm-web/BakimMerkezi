# ------------------------------------------------------------ Genel Bakış -------
function Start-SistemOzeti {
    [void](Start-Is -Baslik 'Sistem bilgileri okunuyor' -Kod { $Sync.Sonuc = Get-SistemOzeti } -Bitince { Update-GenelBakis $Sync.Sonuc })
}
function Start-SaglikTaramasi {
    [void](Start-Is -Baslik 'Bilgisayar taranıyor' -Kod { $Sync.Sonuc = Get-SistemOzeti -Tarama } -Bitince { Update-GenelBakis $Sync.Sonuc })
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
    $eksik = ($null -eq $o.DefenderAcik -and -not $o.DigerAntivirus) -or (-not @($o.FizikselDisk).Count) -or (@($o.FizikselDisk | Where-Object { $_.Saglik -notin 'Healthy','Warning','Unhealthy' }).Count -gt 0)
    $UI.PuanAciklama.Text = if ($sayi) { "$sayi dikkat edilmesi gereken durum var." } else { 'Denetlenen alanlarda dikkat gerektiren durum görülmedi.' }
    if ($eksik) { $UI.PuanAciklama.Text += ' Bazı sağlık bilgileri doğrulanamadı.' }
    if ($sayi -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = 'İncelenecek durumlar var' }
    elseif ($eksik -and $o.Puan -ge 85) { $UI.PuanBaslik.Text = 'Denetim kısmen tamamlandı' }
    # Hiç tarama ya da bakım yapılmadıysa puan gösterilmez; ilk açılışta "iyi durumda" demek yanıltıcı olur
    $taranmadi = -not ($o.SonTarama -or ($o.SonBakim -and ($o.SonBakim.Tarih -as [datetime])))
    $UI.BtnSaglikTara.Visibility = 'Visible'
    $UI.BtnSaglikTara.Content = if ($taranmadi) { 'Taramayı başlat' } else { 'Yeniden tara' }
    $UI.BtnSaglikTara.Style = $Pencere.FindResource($(if ($taranmadi) { 'AnaDugme' } else { 'IkincilDugme' }))
    if ($taranmadi) {
        $UI.PuanMetin.Text = '?'; $UI.PuanMetin.Foreground = Get-Firca '#6B7280'; $UI.PuanHalka.Visibility = 'Collapsed'
        $UI.PuanBaslik.Text = 'Sağlık puanı için tarama yapın'
        $UI.PuanAciklama.Text = 'Bu bilgisayar henüz taranmadı. Tarama güvenlik, Windows ve uygulama güncellemeleri, çökmeler, aygıtlar ve diskleri denetler; 1-2 dakika sürer ve hiçbir şeyi değiştirmez.'
        $sayi = 0   # öneriler de taramadan sonra gösterilir
    }

    # Son bakım
    if ($o.SonBakim -and ($o.SonBakim.Tarih -as [datetime])) {
        $t = [datetime]$o.SonBakim.Tarih
        $gun = [int]((Get-Date).Date - $t.Date).TotalDays
        $once = if ($gun -eq 0) { 'bugün' } elseif ($gun -eq 1) { 'dün' } else { "$gun gün önce" }
        $UI.SonBakimMetni.Text = "$($t.ToString('dd.MM.yyyy HH:mm')) ($once)"
        $UI.SonBakimDetay.Text = Get-SonBakimOzetMetni $o.SonBakim
        $script:SonRapor = [string]$o.SonBakim.Rapor
        $UI.BtnSonRaporGenel.Visibility = if ($script:SonRapor) { 'Visible' } else { 'Collapsed' }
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
    Set-SurucuUreticisi $o.SurucuUreticisi
    foreach ($dugme in $UI.AracPanel.Children) {
        if ($dugme.Tag -eq 'intel') {
            $dugme.Visibility = if ($o.IslemciUretici -and @($o.EkranKartlari).Count -gt 0 -and $o.IslemciUretici -notmatch 'Intel' -and -not (@($o.EkranKartlari) -match 'Intel')) { 'Collapsed' } else { 'Visible' }
        }
    }
    $UI.BilgiAcikKalma.Text  = "$($o.AcikGun) gün $($o.AcikSaat) saat önce"


    # Güvenlik ve durum
    $UI.DurumPanel.Children.Clear()
    if ($o.DefenderAcik -ne $true -and $o.DigerAntivirus) { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#16A34A' 'Antivirüs' $o.DigerAntivirus)) | Out-Null }
    elseif ($null -eq $o.DefenderAcik) { $mod = if ($o.DefenderModu -match 'Passive') { 'Pasif mod' } else { 'Doğrulanamadı' }; $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#6B7280' 'Windows Defender' $mod)) | Out-Null }
    elseif ($o.DefenderAcik)       { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#16A34A' 'Windows Defender' 'Açık')) | Out-Null }
    else                           { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE83D '#DC2626' 'Windows Defender' 'KAPALI')) | Out-Null }
    if ($null -ne $o.DefenderImzaGun) {
        $r = if ($o.DefenderImzaGun -le 3) { '#16A34A' } else { '#D97706' }
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE895 $r 'Virüs tanımları' $(if ($o.DefenderImzaGun -eq 0) { 'Bugün güncellendi' } else { "$($o.DefenderImzaGun) gün önce" }))) | Out-Null
    }
    if ($o.YenidenBaslat) { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE777 '#D97706' 'Yeniden başlatma' 'Bekleniyor')) | Out-Null }
    else                  { $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE777 '#16A34A' 'Yeniden başlatma' 'Gerekmiyor')) | Out-Null }
    if ($o.Haftalik.Kurulu -and -not $o.Haftalik.Etkin) {
        $UI.DurumPanel.Children.Add((New-DurumSatiri 0xE823 '#D97706' 'Haftalık otomatik bakım' 'Devre dışı')) | Out-Null
    } elseif ($o.Haftalik.Kurulu) {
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
                $b.IsEnabled = -not $script:Is   # iş sürerken yenilenen özette de kilitli başlasın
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
        '*geçici dosya birikmiş*'         { return @('Temizle', { Show-TemizlikAdimi }) }
        '*Güvenlik Duvarı kapalı*'        { return @('Windows Güvenliği', { Open-Adres 'windowsdefender://network/' }) }
        '*uygulamanın güncellemesi var*'  { return @('Göster', { $UI.MenuUygulama.IsChecked = $true }) }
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
