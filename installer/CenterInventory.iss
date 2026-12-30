#define AppName "Center Inventory"
#define AppVersion "1.1.0"
[Setup]
AppId={{4DD22EC4-8637-419E-9FB0-AFBC184931B9}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Chinese Center
DefaultDirName={localappdata}\Programs\CenterInventory
DefaultGroupName={#AppName}
OutputDir=output
OutputBaseFilename=CenterInventory-Setup-Test
Compression=lzma2
SolidCompression=yes
PrivilegesRequired=lowest
WizardStyle=modern
UninstallDisplayIcon={app}\center_inventory.exe
[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked
[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\center_inventory.exe"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\center_inventory.exe"; Tasks: desktopicon
[Run]
Filename: "{app}\center_inventory.exe"; Description: "Launch Center Inventory"; Flags: nowait postinstall skipifsilent
