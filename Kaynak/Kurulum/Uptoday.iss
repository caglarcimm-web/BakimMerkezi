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

[Setup]
AppId={{6F1C2B7E-4D3A-4E8B-9A51-BAC1E5A0B2D4}
AppName={#UrunAdi}
AppVersion={#Surum}
AppVerName={#UrunAdi} {#Surum}
AppPublisher=Uptoday
AppPublisherURL=https://github.com/caglarcimm-web/Uptoday
AppSupportURL=https://github.com/caglarcimm-web/Uptoday/issues
VersionInfoVersion={#Surum}
VersionInfoDescription={#UrunAdi} Kurulumu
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
OutputBaseFilename=Uptoday-Kurulum-{#Surum}
Compression=lzma2/max
SolidCompression=yes
ShowLanguageDialog=no
MinVersion=10.0

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Messages]
WelcomeLabel2=Bu sihirbaz [name/ver] sürümünü bilgisayarınıza kuracak.%n%nUptoday Windows güncellemelerini kurar, sistem sağlığını denetler, gereksiz dosyaları temizler ve uygulamalarınızı güncel tutar.%n%nDaha önce kurduysanız yeni sürüme yükseltilir; ayarlarınız ve raporlarınız korunur.

[Files]
; dontcopy: yalnızca PrepareToInstall'da geçici klasöre açılır
Source: "{#Kok}\Uptoday.exe"; DestDir: "{tmp}\paket"; Flags: dontcopy
Source: "{#Kok}\OKUBENI.txt"; DestDir: "{tmp}\paket"; Flags: dontcopy
Source: "{#Kok}\Program\*"; DestDir: "{tmp}\paket\Program"; Flags: dontcopy recursesubdirs

[Run]
Filename: "{code:ProgramExe}"; Description: "Uptoday'i şimdi başlat"; Flags: postinstall nowait skipifsilent

[Code]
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
      'Uptoday başarıyla kuruldu.' + #13#10 + #13#10 +
      'Kurulum klasörü: ' + HedefKlasor + #13#10 +
      'Başlat menüsü ve masaüstünde Uptoday kısayolu hazır.';
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := 'Kurulum klasörü:' + NewLine + Space + HedefKlasor + NewLine + NewLine +
            'Kısayollar:' + NewLine + Space + 'Başlat menüsü ve masaüstü' + NewLine + NewLine +
            'Ayarlar ve raporlar:' + NewLine + Space + ExpandConstant('{commonappdata}') + '\Uptoday (korunur)' + NewLine + NewLine +
            'Bakım özeti:' + NewLine +
            Space + 'Her bakımdan sonra kısa bir özet (bilgisayar adı, Windows ve program sürümü,' + NewLine +
            Space + 'adım sonuçları, disk doluluğu) geliştiriciye gönderilir. Dosyalarınız gönderilmez.' + NewLine +
            Space + 'Programda Ayarlar > Bakım özeti bölümünden kapatabilirsiniz.' + NewLine + NewLine +
            'Hata raporları:' + NewLine +
            Space + 'Bir sorun çıkarsa kısa bir hata raporu gönderilir (hata kodu ve sürümler).' + NewLine +
            Space + 'Kişisel bilgileriniz gönderilmez. Ayarlar > Hata raporları''ndan kapatabilirsiniz.';
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Kod, I: Integer;
  Betik, HataDosyasi: String;
  Satirlar: TArrayOfString;
begin
  Result := '';
  if FindWindowByWindowName('{#UrunAdi}') <> 0 then
  begin
    Result := 'Uptoday şu anda açık. Programı kapatıp "Geri", ardından "İleri" düğmesine basarak yeniden deneyin.';
    Exit;
  end;

  ExtractTemporaryFiles('{tmp}\paket\*');
  Betik := ExpandConstant('{tmp}\paket\Program\Kurulum.ps1');
  if not FileExists(Betik) then
  begin
    Result := 'Kurulum dosyaları açılamadı. Antivirüs programınız kurulumu engellemiş olabilir.';
    Exit;
  end;

  HataDosyasi := ExpandConstant('{tmp}\hata.txt');
  if not Exec(ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe'),
              '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + Betik + '" -Sihirbaz -HataDosyasi "' + HataDosyasi + '"',
              ExpandConstant('{tmp}'), SW_HIDE, ewWaitUntilTerminated, Kod) then
    Result := 'PowerShell başlatılamadı: ' + SysErrorMessage(Kod)
  else if Kod <> 0 then
  begin
    Result := 'Kurulum tamamlanamadı (kod ' + IntToStr(Kod) + ').';
    if LoadStringsFromFile(HataDosyasi, Satirlar) and (GetArrayLength(Satirlar) > 0) then
    begin
      Result := 'Kurulum tamamlanamadı:';
      for I := 0 to GetArrayLength(Satirlar) - 1 do
        Result := Result + #13#10 + Satirlar[I];
    end;
  end;
end;
