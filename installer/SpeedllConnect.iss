#define AppName "Speedll Connect"
#define AppVersion "1.13.1"
#define AppPublisher "Speedll"
#define AppExeName "SpeedllConnect.exe"
#define AppId "{{6C3F2B6E-5B7A-4B8E-9B0E-7D2F6C1A4E91}"
#ifndef BuildRoot
  #define BuildRoot "..\Speedll-Connect-Windows-v1.13.1"
#endif

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\Speedll Connect
DefaultGroupName=Speedll Connect
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename=Speedll-Connect-Setup-v{#AppVersion}
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
CloseApplications=yes
RestartApplications=no
AllowNoIcons=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"

[Files]
Source: "{#BuildRoot}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Speedll Connect"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"
Name: "{group}\Speedll Connect (Run as Administrator)"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -WindowStyle Hidden -Command ""Start-Process -FilePath '{app}\{#AppExeName}' -WorkingDirectory '{app}' -Verb RunAs"""; WorkingDir: "{app}"; IconFilename: "{app}\{#AppExeName}"; Comment: "Starts Speedll Connect with administrator rights for TUN mode"
Name: "{autodesktop}\Speedll Connect"; Filename: "{app}\{#AppExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "Launch Speedll Connect"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}\bin"
Type: files; Name: "{app}\SpeedllConnectHost.exe"
