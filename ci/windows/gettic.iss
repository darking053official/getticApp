; Gettic Windows kurulum betiği (Inno Setup, ücretsiz)
; Derleme çıktısını (Release klasörü) tek bir gettic-setup.exe dosyasına paketler.

[Setup]
AppId={{B7E2C1A4-6F3D-4C8E-9A21-3F0D5E7A9C01}
AppName=Gettic
AppVersion=1.0.4
AppPublisher=Gettic
DefaultDirName={autopf}\Gettic
DefaultGroupName=Gettic
DisableProgramGroupPage=yes
OutputDir=..\..\build\installer
OutputBaseFilename=gettic-setup
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\gettic.exe
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Tasks]
Name: "desktopicon"; Description: "Masaüstü simgesi oluştur"; GroupDescription: "Ek simgeler:"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\Gettic"; Filename: "{app}\gettic.exe"
Name: "{group}\Gettic'i kaldır"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Gettic"; Filename: "{app}\gettic.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\gettic.exe"; Description: "Gettic'i başlat"; Flags: nowait postinstall skipifsilent
