#ifndef Arch
  #define Arch "x64"
#endif
#define Product "ورقتك (Waraqatak)"
#define HelpURL "https://almhdy24.com/products/waraqatak/help/"
#define PolicyURL "https://almhdy24.com/products/waraqatak/privacy.html"
#define Art "..\build\installer-art\"
#define UninstallKey "Software\Microsoft\Windows\CurrentVersion\Uninstall\ElmahdiDev.Waraqatak.Windows_is1"

[Setup]
AppId=ElmahdiDev.Waraqatak.Windows
AppName={#Product}
AppVerName={#Product} {#Marketing}
AppVersion={#Marketing}
AppPublisher=Elmahdi Dev
AppPublisherURL=https://almhdy24.com
AppSupportURL={#HelpURL}
AppUpdatesURL=https://almhdy24.com/products/waraqatak/
AppCopyright=(c) 2026 Elmahdi Dev
VersionInfoCompany=Elmahdi Dev
VersionInfoDescription={#Product}
VersionInfoProductName={#Product}
VersionInfoVersion={#ResourceVersion}
VersionInfoTextVersion={#ResourceVersion}
VersionInfoProductVersion={#Marketing}
VersionInfoProductTextVersion={#Marketing}
VersionInfoCopyright=(c) 2026 Elmahdi Dev
DefaultDirName={localappdata}\Programs\Waraqatak
DisableDirPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
; Windows 10 1809 (build 17763) or later, 64-bit only.
MinVersion=10.0.17763
#if Arch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#else
; x64 also installs on Windows on ARM (runs under emulation).
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif
AppMutex=Local\ElmahdiDev.Waraqatak
CloseApplications=yes
RestartApplications=no
UsePreviousAppDir=yes
UsePreviousTasks=yes
UsePreviousLanguage=yes
ShowLanguageDialog=yes
LanguageDetectionMethod=none
WizardStyle=modern dynamic
DisableWelcomePage=no
DisableFinishedPage=no
DisableReadyPage=no
WizardImageFile={#Art}side-100.png,{#Art}side-125.png,{#Art}side-150.png,{#Art}side-175.png,{#Art}side-200.png,{#Art}side-225.png,{#Art}side-250.png
WizardSmallImageFile={#Art}header-100.png,{#Art}header-125.png,{#Art}header-150.png,{#Art}header-175.png,{#Art}header-200.png,{#Art}header-225.png,{#Art}header-250.png
OutputDir=..
OutputBaseFilename=waraqatak-windows-{#Version}-{#Arch}-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\waraqatak.exe
UninstallDisplayName={#Product}
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "ar"; MessagesFile: "..\installer\languages\Arabic.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Messages]
ar.SetupWindowTitle=تثبيت %1
en.SetupWindowTitle=Install %1
ar.WelcomeLabel1=أهلاً بك في ورقتك
en.WelcomeLabel1=Welcome to Waraqatak
ar.WelcomeLabel2=ورقتك {#Marketing}  ·  Elmahdi Dev%n%nرتّب فواتيرك وحساباتك بسهولة على الكمبيوتر.%n%nأغلق ورقتك والبرامج الأخرى قبل المتابعة.
en.WelcomeLabel2=Waraqatak {#Marketing}  ·  Elmahdi Dev%n%nKeep your invoices and accounts together on this computer.%n%nPlease close Waraqatak and other programs before continuing.
ar.FinishedHeadingLabel=ورقتك جاهزة
en.FinishedHeadingLabel=Waraqatak is ready
#if Arch == "arm64"
ar.OnlyOnTheseArchitectures=هذا الإصدار لأجهزة ويندوز بمعالج ARM64. على الأجهزة الأخرى ثبّت إصدار x64.%n%1
en.OnlyOnTheseArchitectures=This edition is for Windows on ARM64 devices. On other PCs install the x64 edition.%n%1
#else
ar.OnlyOnTheseArchitectures=يعمل ورقتك على ويندوز 10 أو أحدث بنظام 64 بت فقط.%n%1
en.OnlyOnTheseArchitectures=Waraqatak requires 64-bit Windows 10 or later.%n%1
#endif
ar.WindowsVersionNotSupported=يحتاج ورقتك إلى ويندوز 10 (الإصدار 1809) أو أحدث، بنظام 64 بت.
en.WindowsVersionNotSupported=Waraqatak needs 64-bit Windows 10 (version 1809) or later.
ar.WinVersionTooLowError=يتطلب ورقتك ويندوز 10 أو أحدث بنظام 64 بت.
en.WinVersionTooLowError=Waraqatak requires 64-bit Windows 10 or later.

[CustomMessages]
ar.Before=قبل التثبيت
en.Before=Before you install
ar.PrivacyTitle=خصوصيتك وبياناتك
en.PrivacyTitle=Your privacy and data
ar.Privacy=التثبيت لحساب ويندوز الحالي فقط. تُحفظ بيانات عملك على هذا الكمبيوتر.%n%nللتحقق من التفعيل والتجربة نرسل إلى سحابة المهدي معرّف التثبيت وبصمة مشفّرة لهذا الكمبيوتر، ولا نرسل رقم الجهاز الأصلي.%n%nإحصائيات الاستخدام متوقفة في البداية. إذا وافقت نرسل بيانات استخدام وتقارير أعطال مجهولة، بدون مبالغ أو أسماء أو فواتير. يمكنك تغيير اختيارك من الإعدادات.%n%nعند إرسال ملاحظة نرسل نصها ونوعها وإصدار التطبيق والنظام واللغة ومعرّفاً لتوصيل الرد إليك.
en.Privacy=Only your Windows account will use this installation. Business data stays on this computer.%n%nFor activation and trials, Elmahdi Cloud receives an installation identifier and hashed fingerprint, never the raw machine ID.%n%nAnalytics start off. With consent we send anonymous usage and crash reports without amounts, names or invoices. Change consent in Settings.%n%nFeedback includes your message, category, app version, platform, language and an identifier for replies.
ar.Policy=سياسة الخصوصية
en.Policy=Privacy policy
ar.Help=الدعم والمساعدة
en.Help=Help and support
ar.Desktop=إضافة اختصار إلى سطح المكتب
en.Desktop=Create a desktop shortcut
ar.Menu=إضافة اختصار إلى قائمة ابدأ
en.Menu=Create a Start menu shortcut
ar.Auto=تشغيل ورقتك عند الدخول إلى ويندوز
en.Auto=Start Waraqatak when I sign in to Windows
ar.Launch=تشغيل ورقتك
en.Launch=Launch Waraqatak
ar.Update=تحديث ورقتك
en.Update=Update Waraqatak
ar.UpdateInfo=سيتم تحديث ورقتك إلى الإصدار {#Marketing} مع الاحتفاظ ببياناتك. أغلق البرامج الأخرى أولاً.
en.UpdateInfo=Update Waraqatak to {#Marketing} and keep your data. Please close other programs first.
ar.Keep=هل تريد الاحتفاظ ببيانات ورقتك على هذا الكمبيوتر؟ اختر نعم لتتمكّن من استخدامها عند إعادة التثبيت.
en.Keep=Keep your Waraqatak data on this computer? Choose Yes to use it again after reinstalling.
ar.Erase=هل تريد حذف بيانات ورقتك لهذا الحساب نهائياً، بما فيها الفواتير والمرفقات؟ لا يمكن التراجع عن الحذف.
en.Erase=Permanently delete this account's Waraqatak data, including invoices and attachments? This cannot be undone.
ar.Unsafe=اختر مجلداً آخر بعيداً عن مجلد بيانات ورقتك.
en.Unsafe=Choose a folder outside the Waraqatak data folder.
ar.Kept=تعذّر حذف مجلد البيانات بأمان. تحقق من المجلد قبل حذفه يدوياً.
en.Kept=Data could not be safely removed. Check the folder before deleting it manually.

[Tasks]
Name: "desktop"; Description: "{cm:Desktop}"
Name: "startmenu"; Description: "{cm:Menu}"
Name: "autostart"; Description: "{cm:Auto}"; Flags: unchecked

[Files]
Source: "..\build\windows\{#Arch}\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
Type: files; Name: "{userdesktop}\Waraqatak.lnk"; Check: not WizardIsTaskSelected('desktop')
Type: files; Name: "{userprograms}\Waraqatak.lnk"; Check: not WizardIsTaskSelected('startmenu')

[Icons]
Name: "{userdesktop}\Waraqatak"; Filename: "{app}\waraqatak.exe"; WorkingDir: "{app}"; Tasks: desktop
Name: "{userprograms}\Waraqatak"; Filename: "{app}\waraqatak.exe"; WorkingDir: "{app}"; Tasks: startmenu

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Waraqatak"; ValueType: string; ValueData: """{app}\waraqatak.exe"""; Tasks: autostart; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Waraqatak"; Flags: deletevalue; Check: not WizardIsTaskSelected('autostart')

[Run]
Filename: "{app}\waraqatak.exe"; Description: "{cm:Launch}"; Flags: postinstall nowait skipifsilent

[Code]
var
  Updating, RemoveData: Boolean;

function DataFolder: String;
begin
  Result := ExpandConstant('{userappdata}\Elmahdi Dev\Waraqatak - ورقتك');
end;

procedure OpenLink(Sender: TObject);
var
  Url: String;
  Code: Integer;
begin
  if TNewButton(Sender).Tag = 1 then Url := '{#PolicyURL}'
  else Url := '{#HelpURL}';
  ShellExec('open', Url, '', '', SW_SHOWNORMAL, ewNoWait, Code);
end;

procedure AddLink(Host: TWinControl; CaptionText: String; Kind: Integer);
var
  Link: TNewButton;
begin
  Link := TNewButton.Create(WizardForm);
  Link.Parent := Host;
  Link.Caption := CaptionText;
  Link.Tag := Kind;
  Link.Left := 0;
  Link.Width := ScaleX(160);
  Link.Height := ScaleY(26);
  Link.Top := Host.ClientHeight - Link.Height - ScaleY(3);
  Link.Anchors := [akLeft, akBottom];
  Link.OnClick := @OpenLink;
end;

procedure InitializeWizard;
var
  Info: TOutputMsgWizardPage;
begin
  Updating := RegKeyExists(HKCU, '{#UninstallKey}');
  if Updating then begin
    WizardForm.WelcomeLabel1.Caption := CustomMessage('Update');
    WizardForm.WelcomeLabel2.Caption := CustomMessage('UpdateInfo');
  end;
  Info := CreateOutputMsgPage(wpWelcome, CustomMessage('Before'),
    CustomMessage('PrivacyTitle'), CustomMessage('Privacy'));
  AddLink(Info.Surface, CustomMessage('Policy'), 1);
  AddLink(WizardForm.FinishedPage, CustomMessage('Help'), 2);
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if Updating and (CurPageID = wpReady) then begin
    WizardForm.NextButton.Caption := CustomMessage('Update');
    WizardForm.PageNameLabel.Caption := CustomMessage('Update');
    WizardForm.PageDescriptionLabel.Caption := CustomMessage('UpdateInfo');
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Target, Data: String;
begin
  Result := '';
  Target := Lowercase(AddBackslash(ExpandFileName(WizardDirValue)));
  Data := Lowercase(AddBackslash(DataFolder));
  if (Pos(Target, Data) = 1) or (Pos(Data, Target) = 1) then
    Result := CustomMessage('Unsafe');
end;

function Attributes(Path: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall uninstallonly';

function SafeTree(Path: String): Boolean;
var
  Item: TFindRec;
  Child: String;
begin
  Result := False;
  if (Attributes(Path) and $400) <> 0 then Exit;
  if not FindFirst(Path + '\*', Item) then Exit;
  try
    repeat
      if (Item.Name <> '.') and (Item.Name <> '..') then begin
        if (Item.Attributes and $400) <> 0 then Exit;
        Child := Path + '\' + Item.Name;
        if (Item.Attributes and $10) <> 0 then
          if not SafeTree(Child) then Exit;
      end;
    until not FindNext(Item);
    Result := True;
  finally
    FindClose(Item);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Path: String;
  Safe: Boolean;
begin
  if CurUninstallStep = usUninstall then begin
    RemoveData := False;
    if UninstallSilent then begin
      RemoveData := (ExpandConstant('{param:REMOVEUSERDATA|0}') = '1') and
                    (ExpandConstant('{param:CONFIRMREMOVEUSERDATA|0}') = '1');
    end else if DirExists(DataFolder) then begin
      if MsgBox(CustomMessage('Keep'), mbConfirmation, MB_YESNO or MB_DEFBUTTON1) = IDNO then
        RemoveData := MsgBox(CustomMessage('Erase'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
    end;
  end;
  if (CurUninstallStep = usPostUninstall) and RemoveData then begin
    Path := DataFolder;
    if DirExists(Path) then begin
      Safe := (Attributes(ExtractFileDir(Path)) and $400) = 0;
      if Safe then Safe := SafeTree(Path);
      if Safe then Safe := DelTree(Path, True, True, True);
      if not Safe then SuppressibleMsgBox(CustomMessage('Kept'), mbError, MB_OK, IDOK);
    end;
  end;
end;
