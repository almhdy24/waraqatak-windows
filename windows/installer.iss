[Setup]
AppId=ElmahdiDev.Waraqatak.Windows
AppName=Waraqatak
AppPublisher=Elmahdi Dev
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\Waraqatak
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..
OutputBaseFilename=waraqatak-windows-{#Version}-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\waraqatak.exe
Compression=lzma2
SolidCompression=yes

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\Waraqatak"; Filename: "{app}\waraqatak.exe"
