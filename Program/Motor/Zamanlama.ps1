# --- Haftalık zamanlanmış bakım ---------------------------------------------------------
function Get-HaftalikBakim {
    param([string]$GorevAdi = $script:GorevAdi)
    # Görev Zamanlayıcı COM nesnesi Get-ScheduledTask'tan ~20 kat hızlı (Ayarlar sayfası donmasın); hata olursa eski yola düş
    try {
        $servis = New-Object -ComObject Schedule.Service
        $servis.Connect()
        $gorev = try { $servis.GetFolder('\').GetTask($GorevAdi) } catch { $null }
        if (-not $gorev) { return [pscustomobject]@{ Kurulu = $false; Etkin = $false; Sonraki = $null; Gun = $null; Saat = $null } }
        $tetik = $null
        foreach ($x in $gorev.Definition.Triggers) { $tetik = $x; break }
        $saat = $null
        try { $saat = ([datetime]$tetik.StartBoundary).ToString('HH:mm') } catch {}
        $gun = $null
        try {
            $maske = [int]$tetik.DaysOfWeek
            for ($i = 0; $i -lt 7; $i++) { if ($maske -band (1 -shl $i)) { $gun = [System.DayOfWeek]$i; break } }
        } catch {}
        $sonraki = $gorev.NextRunTime
        if ($sonraki -isnot [datetime] -or $sonraki.Year -lt 2000) { $sonraki = $null }
        return [pscustomobject]@{ Kurulu = $true; Etkin = [bool]$gorev.Enabled; Sonraki = $sonraki; Gun = $gun; Saat = $saat }
    } catch {}
    $g = Get-ScheduledTask -TaskName $GorevAdi -ErrorAction SilentlyContinue
    if (-not $g) { return [pscustomobject]@{ Kurulu = $false; Etkin = $false; Sonraki = $null; Gun = $null; Saat = $null } }
    $bilgi = $g | Get-ScheduledTaskInfo -ErrorAction SilentlyContinue
    $tetik = @($g.Triggers)[0]
    $saat = $null
    try { $saat = ([datetime]$tetik.StartBoundary).ToString('HH:mm') } catch {}
    $gun = $null   # DaysOfWeek bit maskesidir: Pazar=1, Pazartesi=2, Salı=4 ...
    try {
        $maske = [int]$tetik.DaysOfWeek
        for ($i = 0; $i -lt 7; $i++) { if ($maske -band (1 -shl $i)) { $gun = [System.DayOfWeek]$i; break } }
    } catch {}
    [pscustomobject]@{ Kurulu = $true; Etkin = ("$($g.State)" -ne 'Disabled'); Sonraki = $bilgi.NextRunTime; Gun = $gun; Saat = $saat }
}

function Set-HaftalikBakim {
    param([Parameter(Mandatory)][System.DayOfWeek]$Gun, [Parameter(Mandatory)][string]$Saat, [Parameter(Mandatory)][string]$BetikYolu, [switch]$DevreDisi)
    $zaman = [datetime]::ParseExact($Saat.Trim().PadLeft(5, '0'), 'HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    # Program kuruluysa görev her zaman korumalı kurulum klasöründeki kopyayı çalıştırsın
    $kurulu = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' -ErrorAction SilentlyContinue).InstallLocation
    $beklenen = Join-Path $env:ProgramFiles 'Uptoday'
    if (-not $kurulu -or $kurulu.TrimEnd('\') -ine $beklenen -or -not (Test-Path -LiteralPath (Join-Path $beklenen 'Program\Uptoday.ps1') -PathType Leaf)) {
        throw 'Haftalık bakım için Uptoday önce Program Files klasörüne kurulmalıdır.'
    }
    $BetikYolu = Join-Path $beklenen 'Program\Uptoday.ps1'
    $eylem = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$BetikYolu`" -Otomatik"
    $tetik = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Gun -At $zaman
    $ayar  = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 8) -Disable:$DevreDisi   # yükseltmede kullanıcının kapattığı görev yeniden açılmasın
    $kim   = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-544' -RunLevel Highest   # oturum açmış herhangi bir yönetici
    Register-ScheduledTask -TaskName $script:GorevAdi -Action $eylem -Trigger $tetik -Settings $ayar -Principal $kim `
        -Description 'Uptoday - haftalık tam bakım' -Force -ErrorAction Stop | Out-Null
}

function Remove-HaftalikBakim {
    foreach ($g in $script:GorevAdi, 'Bilgisayar Bakim Araci') { Unregister-ScheduledTask -TaskName $g -Confirm:$false -ErrorAction SilentlyContinue }
}

$script:ArkaPlanBaslangicGorevleri = @(
    'Uptoday Guncelleme Taramasi',
    'Uptoday Microsoft Store',
    'Uptoday Program Guncellemeleri',
    'Uptoday Windows Yamalari',
    'Uptoday Surucu Guncellemeleri'
)

function Get-UptodayBackgroundStartup {
    $gorevler = @(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop |
        Where-Object { $_.TaskName -in $script:ArkaPlanBaslangicGorevleri })
    [pscustomobject]@{
        Toplam = $script:ArkaPlanBaslangicGorevleri.Count
        Etkin = @($gorevler | Where-Object { $_.State -ne 'Disabled' }).Count
        Gorevler = $gorevler
    }
}

function Set-UptodayBackgroundStartup {
    param([Parameter(Mandatory)][bool]$Etkin)

    $durum = Get-UptodayBackgroundStartup
    if ($Etkin -and $durum.Gorevler.Count -ne $durum.Toplam) {
        throw (Get-UptodayText 'Bazı Uptoday görevleri eksik. Görevleri yeniden oluşturmak için Uptoday kurulumunu tekrar çalıştırın.' 'Some Uptoday tasks are missing. Run Uptoday Setup again to restore them.')
    }

    $komut = if ($Etkin) { 'Enable-ScheduledTask' } else { 'Disable-ScheduledTask' }
    $geriAl = if ($Etkin) { 'Disable-ScheduledTask' } else { 'Enable-ScheduledTask' }
    $degisen = [Collections.Generic.List[string]]::new()
    try {
        foreach ($gorev in $durum.Gorevler) {
            if (($gorev.State -ne 'Disabled') -eq $Etkin) { continue }
            & $komut -TaskPath '\' -TaskName $gorev.TaskName -ErrorAction Stop | Out-Null
            $degisen.Add($gorev.TaskName)
        }
        $sonuc = Get-UptodayBackgroundStartup
        if (($Etkin -and $sonuc.Etkin -ne $sonuc.Toplam) -or (-not $Etkin -and $sonuc.Etkin)) {
            throw (Get-UptodayText 'Başlangıç görevlerinin yeni durumu doğrulanamadı.' 'Could not verify the new startup task status.')
        }
    } catch {
        foreach ($ad in $degisen) {
            try { & $geriAl -TaskPath '\' -TaskName $ad -ErrorAction Stop | Out-Null } catch {}
        }
        throw
    }
}

function Set-SessizGuncellemeGorevi {
    param([string]$GorevAdi = 'Uptoday Guncelleme Taramasi', [switch]$DevreDisi, [ValidateSet('Tarama','Store','Programlar')][string]$Tur = 'Tarama')
    $kurulum = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Uptoday'
    $exe = Join-Path $kurulum 'Uptoday.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Uptoday başlatıcısı bulunamadı.' }

    $tanim = @{
        Tarama = @{ Arguman = '-SessizGuncelleme'; Gecikme = 'PT1M'; Aciklama = 'Uptoday - güncelleme taraması' }
        Store = @{ Arguman = '-SessizStore'; Gecikme = 'PT2M'; Aciklama = 'Uptoday - sessiz Microsoft Store güncellemeleri' }
        Programlar = @{ Arguman = '-SessizProgramlar'; Gecikme = 'PT3M'; Aciklama = 'Uptoday - sessiz program güncellemeleri' }
    }[$Tur]
    $eylem = New-ScheduledTaskAction -Execute $exe -Argument $tanim.Arguman -WorkingDirectory $kurulum
    $tetik = New-ScheduledTaskTrigger -AtLogOn
    $tetik.Delay = $tanim.Gecikme
    $tetik.Repetition = New-CimInstance -Namespace 'Root/Microsoft/Windows/TaskScheduler' -ClassName 'MSFT_TaskRepetitionPattern' -ClientOnly -Property @{ Interval='PT15M'; StopAtDurationEnd=$false }
    $ayarlar = @{
        StartWhenAvailable = $true
        AllowStartIfOnBatteries = $true
        DontStopIfGoingOnBatteries = $true
        MultipleInstances = 'IgnoreNew'
        ExecutionTimeLimit = New-TimeSpan -Minutes 20
        Disable = $DevreDisi
    }
    $ayar = New-ScheduledTaskSettingsSet @ayarlar
    # WinGet ve Store oturum açan kullanıcının paketlerini görür.
    $kim = New-ScheduledTaskPrincipal -GroupId 'S-1-5-32-545' -RunLevel Limited
    $gorev = @{
        TaskPath = '\'
        TaskName = $GorevAdi
        Action = $eylem
        Trigger = $tetik
        Settings = $ayar
        Principal = $kim
        Description = $tanim.Aciklama
    }
    Register-ScheduledTask @gorev -Force -ErrorAction Stop | Out-Null
}

function Set-SessizWindowsYamaGorevi {
    param([string]$GorevAdi = 'Uptoday Windows Yamalari', [switch]$DevreDisi, [switch]$Suruculer)
    $kurulum = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Uptoday'
    $betik = Join-Path $kurulum 'Program\SessizWindowsYamalari.ps1'
    if (-not (Test-Path -LiteralPath $betik -PathType Leaf)) { throw 'Windows yama betiği bulunamadı.' }

    $servis = New-Object -ComObject Schedule.Service
    $servis.Connect()
    $gorev = $servis.NewTask(0)
    $gorev.RegistrationInfo.Description = if ($Suruculer) { 'Uptoday - önerilen Windows Update sürücüleri' }
        else { 'Uptoday - kararlı Windows güvenlik ve toplu güncellemeleri' }
    $gorev.Principal.UserId = 'S-1-5-18'
    $gorev.Principal.LogonType = 5 # TASK_LOGON_SERVICE_ACCOUNT
    $gorev.Principal.RunLevel = 1
    $tetik = $gorev.Triggers.Create(8) # TASK_TRIGGER_BOOT
    $tetik.Delay = if ($Suruculer) { 'PT8M' } else { 'PT5M' }
    $tetik.Repetition.Interval = 'PT15M'
    $gorev.Settings.Enabled = -not $DevreDisi
    $gorev.Settings.StartWhenAvailable = $true
    $gorev.Settings.DisallowStartIfOnBatteries = $false
    $gorev.Settings.StopIfGoingOnBatteries = $false
    $gorev.Settings.MultipleInstances = 2 # TASK_INSTANCES_IGNORE_NEW
    $gorev.Settings.ExecutionTimeLimit = 'PT0S'
    $eylem = $gorev.Actions.Create(0) # TASK_ACTION_EXEC
    $eylem.Path = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $eylem.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $betik
    if ($Suruculer) { $eylem.Arguments += ' -Suruculer' }
    $eylem.WorkingDirectory = $kurulum

    # Sistem hesabıyla çalışan görevin tanımını yalnızca SYSTEM ve yöneticiler değiştirebilir.
    $izin = 'O:BAD:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;GR;;;BU)'
    [void]$servis.GetFolder('\').RegisterTaskDefinition($GorevAdi, $gorev, 6, 'S-1-5-18', $null, 5, $izin)
}

# --- Windows bildirimi (otomatik bakım bitince) ------------------------------------------
function Show-WindowsBildirimi {
    param([string]$Baslik, [string]$Metin, [switch]$Sonuc)
    try {
        $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$([Security.SecurityElement]::Escape($Baslik))</text><text>$([Security.SecurityElement]::Escape($Metin))</text></binding></visual></toast>")
        $appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
        if ($Sonuc) { return $true }
    } catch { if ($Sonuc) { return $false } }
}
