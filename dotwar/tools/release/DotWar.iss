#define MyAppName "DotWar"
#define MyAppVersion "1.0.2"
#ifndef BuildDirectory
  #error Set BuildDirectory to the Flutter release folder.
#endif
#ifndef OutputDirectory
  #error Set OutputDirectory to the desired path.
#endif
[Setup]
AppId=ru.dotwar.desktop
AppName={#MyAppName}
AppVersion={#MyAppVersion}
DefaultDirName={localappdata}\Programs\DotWar
DefaultGroupName={#MyAppName}
UninstallDisplayIcon={app}\dotwar.exe
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDirectory}
OutputBaseFilename=DotWar-Windows-x64-Setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
[Files]
Source: "{#BuildDirectory}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{group}\DotWar"; Filename: "{app}\dotwar.exe"
[Run]
Filename: "{app}\dotwar.exe"; Description: "Запустить DotWar"; Flags: nowait postinstall skipifsilent
