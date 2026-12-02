; Instalator ZoraUP (Inno Setup 6)
#ifndef MyAppVersion
  #define MyAppVersion "4.0.0"
#endif

[Setup]
AppId={{6F1C7E2A-4B7D-4E8B-9C3A-2D5E8F1A0B7C}
AppName=ZoraUP
AppVersion={#MyAppVersion}
AppVerName=ZoraUP {#MyAppVersion}
AppPublisher=ZoraUP
AppPublisherURL=https://github.com/Lizqk054319/FortnitePing
AppSupportURL=https://github.com/Lizqk054319/FortnitePing/issues
DefaultDirName={autopf}\ZoraUP
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\dist
OutputBaseFilename=ZoraUP-Setup
SetupIconFile=..\assets\ZoraUP.ico
UninstallDisplayIcon={app}\ZoraUP.exe
UninstallDisplayName=ZoraUP
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
MinVersion=10.0

[Languages]
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\dist\ZoraUP.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\ZoraUP"; Filename: "{app}\ZoraUP.exe"
Name: "{autoprograms}\ZoraUP (tryb diagnostyczny)"; Filename: "{app}\ZoraUP.exe"; Parameters: "--debug"
Name: "{autodesktop}\ZoraUP"; Filename: "{app}\ZoraUP.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\ZoraUP.exe"; Description: "{cm:LaunchProgram,ZoraUP}"; Flags: nowait postinstall skipifsilent
