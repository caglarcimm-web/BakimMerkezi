; Uptoday - kurulum sihirbazı (Inno Setup 6)
; Tek dosyalık Uptoday-Kurulum-<sürüm>.exe üretir. Dosyaları kendisi kopyalamaz: paketi geçici
; klasöre açıp Program\Kurulum.ps1 -Sihirbaz'ı çalıştırır, böylece zip, Kur.cmd ve uygulama içi güncelleme
; ile aynı kurulum mantığı kullanılır (kaldırma da Windows "Yüklü uygulamalar" kaydından yapılır).
; Derleme: Kaynak\KurulumDerle.ps1 (önce Kaynak\Derle.ps1 ile Uptoday.exe üretilmeli)

#ifndef Surum
  #error Surum tanımlı değil. ISCC /DSurum=<sürüm> ile derleyin.
#endif
#define Kok "..\.."
#define UrunAdi "Uptoday"
#ifndef Baslatici
  #define Baslatici Kok + "\Uptoday.exe"
#endif
#ifndef CiktiAdi
  #define CiktiAdi "Uptoday-Kurulum-" + Surum
#endif

[Setup]
AppId={{6F1C2B7E-4D3A-4E8B-9A51-BAC1E5A0B2D4}
AppName={#UrunAdi}
AppVersion={#Surum}
AppVerName={#UrunAdi} {#Surum}
AppPublisher=Uptoday
AppPublisherURL=https://github.com/caglarcimm-web/Uptoday
AppSupportURL=https://github.com/caglarcimm-web/Uptoday/issues
VersionInfoVersion={#Surum}
VersionInfoDescription={#UrunAdi}
VersionInfoProductName={#UrunAdi}
PrivilegesRequired=admin
; Dosyaları Kurulum.ps1 yerleştirir ve kaldırma kaydını o oluşturur
CreateAppDir=no
Uninstallable=no
DisableWelcomePage=no
DisableReadyPage=no
CloseApplications=no
WizardStyle=modern
WizardSizePercent=110
SetupIconFile={#Kok}\Program\Uptoday.ico
OutputDir={#Kok}\cikti
OutputBaseFilename={#CiktiAdi}
Compression=lzma2/max
SolidCompression=yes
ShowLanguageDialog=no
LanguageDetectionMethod=uilanguage
UsePreviousLanguage=no
MinVersion=10.0

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Messages]
en.WelcomeLabel2=This wizard will install [name/ver] on your computer.%n%nUptoday installs Windows updates, checks system health, removes unnecessary files, and keeps your apps up to date.%n%nIf Uptoday is already installed, Setup will upgrade it and keep your settings and reports.
tr.WelcomeLabel2=Bu sihirbaz [name/ver] sürümünü bilgisayarınıza kuracak.%n%nUptoday Windows güncellemelerini kurar, sistem sağlığını denetler, gereksiz dosyaları temizler ve uygulamalarınızı güncel tutar.%n%nDaha önce kurduysanız yeni sürüme yükseltilir; ayarlarınız ve raporlarınız korunur.

[CustomMessages]
en.LaunchUptoday=Launch Uptoday now
tr.LaunchUptoday=Uptoday'i şimdi başlat
en.InstallComplete=Uptoday was installed successfully.%n%nInstallation folder: %1%nUptoday shortcuts are ready on the Start menu and desktop.
tr.InstallComplete=Uptoday başarıyla kuruldu.%n%nKurulum klasörü: %1%nBaşlat menüsü ve masaüstünde Uptoday kısayolu hazır.
en.InstallFolder=Installation folder:
tr.InstallFolder=Kurulum klasörü:
en.Shortcuts=Shortcuts:
tr.Shortcuts=Kısayollar:
en.ShortcutLocations=Start menu and desktop
tr.ShortcutLocations=Başlat menüsü ve masaüstü
en.SettingsReports=Settings and reports:
tr.SettingsReports=Ayarlar ve raporlar:
en.Preserved=(kept)
tr.Preserved=(korunur)
en.Feedback=Feedback:
tr.Feedback=Geri bildirim:
#ifdef Magaza
en.FeedbackDetails=Feedback and background updates are off until you enable them in Settings. See Settings for the data shared with Sentry.
tr.FeedbackDetails=Geri bildirim ve arka plan güncellemeleri siz Ayarlar'dan açana kadar kapalıdır. Sentry ile paylaşılan bilgileri Ayarlar'da görebilirsiniz.
#else
en.FeedbackDetails=Uptoday sends a short report about errors and maintenance results to the developer. It includes the computer name, versions, step results, and disk usage. Your files are not sent. You can turn this off in Settings.
tr.FeedbackDetails=Uptoday hatalar ve bakım sonuçlarıyla ilgili kısa bir raporu geliştiriciye gönderir. Raporda bilgisayar adı, sürümler, adım sonuçları ve disk doluluğu yer alır. Dosyalarınız gönderilmez. Bu özelliği Ayarlar'dan kapatabilirsiniz.
#endif
en.AppRunning=Uptoday is currently open. Close it, then click "Back" and "Next" to try again.
tr.AppRunning=Uptoday şu anda açık. Programı kapatıp "Geri", ardından "İleri" düğmesine basarak yeniden deneyin.
en.UnpackFailed=Could not extract the setup files. Your antivirus may have blocked Setup.
tr.UnpackFailed=Kurulum dosyaları açılamadı. Antivirüs programınız kurulumu engellemiş olabilir.
en.PowerShellFailed=Could not start PowerShell:
tr.PowerShellFailed=PowerShell başlatılamadı:
en.InstallFailed=Setup could not finish:
tr.InstallFailed=Kurulum tamamlanamadı:
en.InstallFailedCode=Setup could not finish (code %1).
tr.InstallFailedCode=Kurulum tamamlanamadı (kod %1).

[Files]
; dontcopy: yalnızca PrepareToInstall'da geçici klasöre açılır
Source: "{#Baslatici}"; DestDir: "{tmp}\paket"; Flags: dontcopy
Source: "{#Kok}\OKUBENI.txt"; DestDir: "{tmp}\paket"; Flags: dontcopy
Source: "{#Kok}\Program\*"; DestDir: "{tmp}\paket\Program"; Flags: dontcopy recursesubdirs

[Run]
Filename: "{code:ProgramExe}"; Description: "{cm:LaunchUptoday}"; Flags: postinstall nowait skipifsilent

[Code]
procedure InitializeWizard;
begin
  Log('Uptoday setup language: ' + ActiveLanguage);
end;

function HedefKlasor: String;
begin
  { Kurulum.ps1 64 bit PowerShell'de çalışır; 64 bit Windows'ta Program Files (x86) değil Program Files }
  Result := GetEnv('ProgramW6432');
  if Result = '' then
    Result := ExpandConstant('{commonpf}');
  Result := AddBackslash(Result) + 'Uptoday';
end;

function ProgramExe(Param: String): String;
begin
  Result := HedefKlasor + '\Uptoday.exe';
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpFinished then
    WizardForm.FinishedLabel.Caption :=
      FmtMessage(CustomMessage('InstallComplete'), [HedefKlasor]);
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := CustomMessage('InstallFolder') + NewLine + Space + HedefKlasor + NewLine + NewLine +
            CustomMessage('Shortcuts') + NewLine + Space + CustomMessage('ShortcutLocations') + NewLine + NewLine +
            CustomMessage('SettingsReports') + NewLine + Space + ExpandConstant('{commonappdata}') + '\Uptoday ' +
              CustomMessage('Preserved') + NewLine + NewLine +
            CustomMessage('Feedback') + NewLine + Space + CustomMessage('FeedbackDetails');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Kod, I: Integer;
  Betik, HataDosyasi, Secenekler: String;
  Satirlar: TArrayOfString;
begin
  Result := '';
  if FindWindowByWindowName('{#UrunAdi}') <> 0 then
  begin
    Result := CustomMessage('AppRunning');
    Exit;
  end;

  ExtractTemporaryFiles('{tmp}\paket\*');
  Betik := ExpandConstant('{tmp}\paket\Program\Kurulum.ps1');
  if not FileExists(Betik) then
  begin
    Result := CustomMessage('UnpackFailed');
    Exit;
  end;

  HataDosyasi := ExpandConstant('{tmp}\hata.txt');
  Secenekler := '';
#ifdef Magaza
  Secenekler := ' -Magaza';
#endif
  if not Exec(ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe'),
              '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + Betik + '" -Sihirbaz -Dil ' + ActiveLanguage + Secenekler + ' -HataDosyasi "' + HataDosyasi + '"',
              ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Kod) then
    Result := CustomMessage('PowerShellFailed') + ' ' + SysErrorMessage(Kod)
  else if Kod <> 0 then
  begin
    Result := FmtMessage(CustomMessage('InstallFailedCode'), [IntToStr(Kod)]);
    if LoadStringsFromFile(HataDosyasi, Satirlar) and (GetArrayLength(Satirlar) > 0) then
    begin
      Result := CustomMessage('InstallFailed');
      for I := 0 to GetArrayLength(Satirlar) - 1 do
        Result := Result + #13#10 + Satirlar[I];
    end;
  end;
end;
