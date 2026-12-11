# Only named operations with bounded data cross the elevation boundary.
$script:YoneticiIslemleri = @(
    'TopluKur','SurucuKur','TemizlikUygula','ArkaPlanBaslangic',
    'AyarlariKaydet','ListeDuzenle','UptodayGuncelle'
)

function Get-UptodayTrustedProgramRoot([string]$Kok) {
    $kurulum = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Uptoday'
    $beklenen = Join-Path $kurulum 'Program'
    $kayit = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Uptoday' -Name InstallLocation -ErrorAction SilentlyContinue
    if (-not $Kok -or [IO.Path]::GetFullPath($Kok).TrimEnd('\') -ine $beklenen -or -not $kayit -or $kayit.TrimEnd('\') -ine $kurulum) {
        throw (Get-UptodayText 'Bu işlem için Program Files klasöründe kurulu Uptoday kopyasını açın.' 'Open the copy of Uptoday installed in Program Files to perform this operation.')
    }

    $guvenilir = @('S-1-5-18','S-1-5-32-544','S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
    $kuyruk = [Collections.Generic.Queue[object]]::new()
    $kuyruk.Enqueue((Get-Item -LiteralPath (Split-Path -Parent $kurulum) -Force -ErrorAction Stop))
    while ($kuyruk.Count) {
        $oge = $kuyruk.Dequeue()
        if ($oge.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Uptoday installation contains a filesystem link.' }
        $acl = Get-Acl -LiteralPath $oge.FullName -ErrorAction Stop
        if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin $guvenilir) { throw 'Uptoday installation ownership could not be verified.' }
        # Includes generic write/all, file writes, delete, and permission/owner changes.
        foreach ($kural in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
            if ($kural.AccessControlType -eq 'Allow' -and
                -not ($kural.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -and
                $kural.IdentityReference.Value -notin $guvenilir -and ([int]$kural.FileSystemRights -band 0x500D0156)) {
                throw 'Uptoday installation is writable by a non-administrator.'
            }
        }
        # Only the Program subtree, including all PowerShell module dependencies, is loaded.
        if ($oge.PSIsContainer -and $oge.FullName -eq (Split-Path -Parent $kurulum)) {
            $kuyruk.Enqueue((Get-Item -LiteralPath $kurulum -Force -ErrorAction Stop))
        } elseif ($oge.PSIsContainer -and $oge.FullName -eq $kurulum) {
            $kuyruk.Enqueue((Get-Item -LiteralPath $beklenen -Force -ErrorAction Stop))
        } elseif ($oge.PSIsContainer) {
            foreach ($alt in Get-ChildItem -LiteralPath $oge.FullName -Force -ErrorAction Stop) { $kuyruk.Enqueue($alt) }
        }
    }
    return $beklenen
}

function Initialize-UptodayAdminPipe {
    if ('Uptoday.AdminPipe' -as [type]) { return }
    Add-Type -Namespace Uptoday -Name AdminPipe -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)]
private static extern bool GetNamedPipeClientProcessId(Microsoft.Win32.SafeHandles.SafePipeHandle pipe, out uint pid);
[DllImport("kernel32.dll", SetLastError = true)]
private static extern bool GetNamedPipeServerProcessId(Microsoft.Win32.SafeHandles.SafePipeHandle pipe, out uint pid);
[DllImport("kernel32.dll", SetLastError = true)]
private static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
[DllImport("advapi32.dll", SetLastError = true)]
private static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
[DllImport("kernel32.dll")]
private static extern bool CloseHandle(IntPtr handle);

public static uint Peer(Microsoft.Win32.SafeHandles.SafePipeHandle pipe, bool client)
{
    uint pid;
    bool ok = client ? GetNamedPipeClientProcessId(pipe, out pid) : GetNamedPipeServerProcessId(pipe, out pid);
    if (!ok) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
    return pid;
}

public static string UserSid(uint pid)
{
    IntPtr process = OpenProcess(0x1000, false, pid);
    if (process == IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
    try
    {
        IntPtr token;
        if (!OpenProcessToken(process, 8, out token)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        try
        {
            using (var user = new System.Security.Principal.WindowsIdentity(token))
                return user.User.Value;
        }
        finally { CloseHandle(token); }
    }
    finally { CloseHandle(process); }
}
'@ -ErrorAction Stop
}

function Invoke-UptodayElevatedOperation {
    param(
        [Parameter(Mandatory)][string]$Islem,
        $Veri,
        [Parameter(Mandatory)][string]$Kok,
        [scriptblock]$Cikis
    )
    if ($Islem -cnotin $script:YoneticiIslemleri) { throw 'Unknown Uptoday administrative operation.' }
    if (Test-Yonetici) { return (Invoke-UptodayAdminAction -Islem $Islem -Veri $Veri -Kok $Kok -ArayuzDili (Get-UptodayLanguage) -Cikis $Cikis -IsteyenPID $PID) }
    $kokGuvenli = Get-UptodayTrustedProgramRoot $Kok
    $isleyici = Join-Path $kokGuvenli 'YoneticiIslemi.ps1'
    if (-not (Test-Path -LiteralPath $isleyici -PathType Leaf)) {
        throw (Get-UptodayText 'Yönetici işlem dosyası bulunamadı. Uptoday kurulumunu tekrar çalıştırın.' 'The administrator operation file is missing. Run Uptoday Setup again.')
    }
    $is = @{ Veri=$Veri; Dil=(Get-UptodayLanguage) } | ConvertTo-Json -Compress -Depth 8
    $icerik = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($is))
    if ($icerik.Length -gt 24576) {
        throw (Get-UptodayText 'Bu işlemde çok fazla öğe seçildi. Daha az öğe seçip tekrar deneyin.' 'Too many items were selected for one operation. Select fewer items and try again.')
    }

    Initialize-UptodayAdminPipe
    $ad = 'UptodayAdmin-' + [guid]::NewGuid().ToString('N')
    $kimlik = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $izin = [IO.Pipes.PipeSecurity]::new()
    $izin.SetAccessRuleProtection($true,$false)
    $izin.AddAccessRule([IO.Pipes.PipeAccessRule]::new($kimlik,[IO.Pipes.PipeAccessRights]::FullControl,'Allow'))
    $izin.AddAccessRule([IO.Pipes.PipeAccessRule]::new([Security.Principal.SecurityIdentifier]'S-1-5-32-544',([IO.Pipes.PipeAccessRights]::ReadWrite -bor [IO.Pipes.PipeAccessRights]::ReadPermissions),'Allow'))
    $boru = [IO.Pipes.NamedPipeServerStream]::new($ad,'In',1,'Byte','Asynchronous',4096,4096,$izin)
    $okuyucu = $null
    $surec = $null
    try {
        $baglanti = $boru.WaitForConnectionAsync()
        $ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
        $arg = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -Islem {1} -Boru {2} -IsteyenPID {3} -Icerik {4}' -f $isleyici,$Islem,$ad,$PID,$icerik
        try { $surec = Start-Process -FilePath $ps -Verb RunAs -WindowStyle Hidden -WorkingDirectory $kokGuvenli -ArgumentList $arg -PassThru -ErrorAction Stop }
        catch {
            for ($h = $_.Exception; $h; $h = $h.InnerException) {
                if ($h -is [ComponentModel.Win32Exception] -and $h.NativeErrorCode -eq 1223) {
                    throw [OperationCanceledException]::new((Get-UptodayText 'Yönetici onayı verilmedi. İşlem başlatılmadı.' 'Administrator approval was canceled. The operation did not start.'))
                }
            }
            throw
        }
        $sinir = [DateTime]::UtcNow.AddSeconds(30)
        while (-not $baglanti.IsCompleted -and -not $surec.HasExited -and [DateTime]::UtcNow -lt $sinir) {
            Start-Sleep -Milliseconds 100
        }
        if (-not $baglanti.IsCompleted) {
            throw (Get-UptodayText 'Yönetici süreciyle bağlantı kurulamadı.' 'Could not connect to the administrator process.')
        }
        [void]$baglanti.GetAwaiter().GetResult()
        if ([Uptoday.AdminPipe]::Peer($boru.SafePipeHandle,$true) -ne $surec.Id) { throw 'Unexpected administrator pipe client.' }
        $okuyucu = [IO.StreamReader]::new($boru,[Text.Encoding]::UTF8,$false,4096,$true)
        while ($true) {
            $okuma = $okuyucu.ReadLineAsync()
            while (-not $okuma.IsCompleted) { Start-Sleep -Milliseconds 100 }
            $satir = $okuma.GetAwaiter().GetResult()
            if ($null -eq $satir) { break }
            $mesaj = ConvertFrom-Json -InputObject $satir -ErrorAction Stop
            switch -CaseSensitive ($mesaj.Tur) {
                'Log' { if ($Cikis) { & $Cikis $mesaj.Veri | Out-Null } }
                'Sonuc' { return $mesaj.Veri }
                'Hata' { throw [InvalidOperationException]::new([string]$mesaj.Veri) }
                default { throw 'Unexpected administrator response.' }
            }
        }
        throw (Get-UptodayText 'Yönetici süreci işlem sonucu bildirmedi.' 'The administrator process did not report the operation result.')
    } finally {
        if ($okuyucu) { $okuyucu.Dispose() }
        $boru.Dispose()
        if ($surec) { $surec.Dispose() }
    }
}

function Test-UptodayAdminText($Deger, [int]$EnCok = 512) {
    ($Deger -is [string] -and $Deger.Length -gt 0 -and $Deger.Length -le $EnCok -and $Deger -notmatch '[\x00-\x1F]')
}

function Test-UptodayAdminOptionalText($Deger, [int]$EnCok) {
    $null -eq $Deger -or ($Deger -is [string] -and $Deger.Length -eq 0) -or (Test-UptodayAdminText $Deger $EnCok)
}

function Test-UptodayAdminInt($Deger, [long]$Alt, [long]$Ust) {
    (($Deger -is [int] -or $Deger -is [long]) -and $Deger -ge $Alt -and $Deger -le $Ust)
}

function Invoke-UptodayAdminAction {
    param(
        [Parameter(Mandatory)][string]$Islem,
        $Veri,
        [Parameter(Mandatory)][string]$Kok,
        [ValidateSet('tr','en')][string]$ArayuzDili,
        [scriptblock]$Cikis,
        [int]$IsteyenPID,
        [string]$IsteyenSid
    )
    if (-not (Test-Yonetici) -or $Islem -cnotin $script:YoneticiIslemleri) { throw 'Administrator operation is not permitted.' }
    if (-not $ArayuzDili) { $ArayuzDili = Get-UptodayLanguage }
    $ben = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    if ($IsteyenSid -and $IsteyenSid -ne $ben -and $Islem -notin 'SurucuKur','ArkaPlanBaslangic','AyarlariKaydet','ListeDuzenle') {
        throw (Get-UptodayText 'Bu işlem için oturum açan kullanıcının kendi yönetici hesabı gerekir.' 'This operation requires administrator approval from the signed-in account.')
    }

    $kilit = Open-TekKopyaKilidi 'Global\Uptoday'
    $sahip = $false
    try {
        try { $sahip = $kilit.WaitOne(0) } catch [Threading.AbandonedMutexException] { $sahip = $true }
        if (-not $sahip) { throw (Get-UptodayText 'Başka bir Uptoday bakım işlemi sürüyor. Bitince tekrar deneyin.' 'Another Uptoday maintenance operation is running. Try again when it finishes.') }
        Initialize-Bakim -Kok $Kok -ArayuzDili $ArayuzDili -Cikis $Cikis -ErrorAction Stop
        switch -CaseSensitive ($Islem) {
            'TopluKur' {
                if ($Veri -isnot [string] -or $Veri -cnotin 'Windows','Suruculer','Windows,Suruculer') { throw 'Invalid update sources.' }
                # Only source names cross the boundary. Re-query Windows Update with the elevated token.
                return @(foreach ($tur in $Veri.Split(',')) { Invoke-TopluKaynak -Tur $tur })
            }
            'SurucuKur' {
                $secimler = @($Veri)
                if (-not $secimler.Count -or $secimler.Count -gt 100) { throw 'Invalid driver selection.' }
                $secili = @(foreach ($s in $secimler) {
                    if ($s.Id -isnot [string] -or $s.Id -notmatch '^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$' -or
                        -not (Test-UptodayAdminInt $s.Revizyon 0 ([int]::MaxValue)) -or -not (Test-UptodayAdminOptionalText $s.AygitId 512) -or
                        -not (Test-UptodayAdminOptionalText $s.Kurulu 120) -or -not (Test-UptodayAdminOptionalText $s.Yeni 120) -or
                        -not (Test-UptodayAdminText $s.Ad 512)) { throw 'Invalid driver identity.' }
                    [pscustomobject]@{Id=$s.Id; Revizyon=$s.Revizyon; AygitId=$s.AygitId; Kurulu=$s.Kurulu; Yeni=$s.Yeni; Ad=$s.Ad}
                })
                $baslangic = [datetime]::UtcNow
                $kurulum = Install-IstegeBagliSuruculer -Secilenler $secili
                Save-UptodayGuncellemeKaydi -Kaynak Suruculer -Baslangic $baslangic -Paketler @($kurulum.Sonuclar) -YenidenBaslat:([bool]$kurulum.YenidenBaslat)
                $tarama = $null
                if ($null -ne $kurulum.YenidenBaslat -and -not $kurulum.YenidenBaslat) {
                    try { $tarama = [pscustomobject]@{ Liste=@(Get-IstegeBagliSuruculer) } } catch {}
                }
                return [pscustomobject]@{ Kurulum=$kurulum; Tarama=$tarama }
            }
            'TemizlikUygula' {
                $kodlar = @($Veri)
                $gecerli = @('KullaniciTemp','WindowsTemp')
                if (-not $kodlar.Count -or $kodlar.Count -gt $gecerli.Count -or
                    @($kodlar | Where-Object { $_ -isnot [string] -or $_ -cnotin $gecerli }).Count) { throw 'Invalid cleanup selection.' }
                $disk = [IO.DriveInfo]::new($env:SystemDrive)
                $once = try { $disk.TotalFreeSpace } catch { $null }
                $islemSonucu = Remove-TemizlikKategorileri -Kodlar $kodlar
                $sonra = try { $disk.TotalFreeSpace } catch { $null }
                $fark = if ($null -ne $once -and $null -ne $sonra) { $sonra - $once }
                $tarama = try { Find-TemizlikKategorileri -SadeceGecici } catch { $null }
                return [pscustomobject]@{ Islem=$islemSonucu; Tarama=$tarama; BosAlanFarki=$fark }
            }
            'ArkaPlanBaslangic' {
                if ($Veri -isnot [bool]) { throw 'Invalid background startup setting.' }
                Set-UptodayBackgroundStartup -Etkin $Veri
                return $true
            }
            'AyarlariKaydet' {
                if ($Veri.ArayuzDili -isnot [string] -or $Veri.ArayuzDili -cnotin 'auto','tr','en' -or
                    $Veri.RaporuOtomatikAc -isnot [bool] -or $Veri.GeriBildirimIzni -isnot [bool] -or
                    -not (Test-UptodayAdminInt $Veri.RaporSaklamaGun 0 3650)) { throw 'Invalid settings request.' }
                $ayar = Get-BakimAyarlari
                $ayar.ArayuzDili = $Veri.ArayuzDili
                $ayar.RaporuOtomatikAc = $Veri.RaporuOtomatikAc
                $ayar.RaporSaklamaGun = $Veri.RaporSaklamaGun
                $ayar.GeriBildirimIzni = $Veri.GeriBildirimIzni
                Save-BakimAyarlari $ayar
                return $true
            }
            'ListeDuzenle' {
                if ($Veri -isnot [string] -or $Veri -cnotin 'TemelGuncellemeler.txt','HaricTutulanlar.txt') { throw 'Invalid update list name.' }
                $liste = Join-Path (Get-VeriKlasoru) $Veri
                if (-not (Test-Path -LiteralPath $liste)) {
                    Set-Content -LiteralPath $liste -Value '# WinGet package IDs, one per line.' -Encoding UTF8 -ErrorAction Stop
                }
                Start-Process -FilePath (Join-Path ([Environment]::SystemDirectory) 'notepad.exe') -ArgumentList ('"{0}"' -f $liste) -ErrorAction Stop
                return $true
            }
            'UptodayGuncelle' {
                if ($Veri.Surum -isnot [string] -or $Veri.Surum -notmatch '^\d{1,6}\.\d{1,6}\.\d{1,6}$' -or $IsteyenPID -le 0) { throw 'Invalid Uptoday update request.' }
                $yeni = Get-YeniSurum -Zorla
                if (-not $yeni) { return [pscustomobject]@{Baslatildi=$false; FarkliSurum=$null} }
                if ($yeni.Surum -cne $Veri.Surum) { return [pscustomobject]@{Baslatildi=$false; FarkliSurum=$yeni} }
                $betik = Get-GuncellemePaketi $yeni
                try {
                    $ps = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
                    $arg = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Sessiz -BekleId {1}' -f $betik,$IsteyenPID
                    Start-Process -FilePath $ps -WindowStyle Hidden -WorkingDirectory ([Environment]::SystemDirectory) -ArgumentList $arg -ErrorAction Stop
                } catch {
                    Remove-GuncellemeKlasoru (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $betik)))
                    throw
                }
                return [pscustomobject]@{Baslatildi=$true; FarkliSurum=$null}
            }
        }
    } finally {
        if ($sahip) { $kilit.ReleaseMutex() }
        $kilit.Dispose()
    }
}
