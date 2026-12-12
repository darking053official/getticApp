; ============================================================
; Gettic Windows kurulum betiği (Inno Setup 6, ücretsiz)
; Derleme çıktısını (Release klasörü) tek gettic-setup.exe dosyasına paketler.
; Sürüm numarası CI tarafından /DAppVersion ile verilir (pubspec.yaml'dan).
; ============================================================

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

#define AppName "Gettic"
#define AppExeName "gettic.exe"

[Setup]
; Bu kimlik sabit kalmalı. Değiştirirseniz Windows yeni bir uygulama olarak görür.
AppId={{B7E2C1A4-6F3D-4C8E-9A21-3F0D5E7A9C01}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=Gettic
AppPublisherURL=https://gettic.com.tr
AppSupportURL=https://gettic.com.tr
AppUpdatesURL=https://gettic.com.tr
AppContact=support@gettic.com.tr
AppCopyright=Copyright (C) Gettic
VersionInfoVersion={#AppVersion}.0
VersionInfoCompany=Gettic
VersionInfoDescription=Gettic kurulum dosyası
VersionInfoProductName=Gettic
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}

DefaultDirName={autopf}\Gettic
DefaultGroupName=Gettic
DisableProgramGroupPage=yes
DisableReadyPage=no

OutputDir=..\..\build\installer
OutputBaseFilename=gettic-setup
SetupIconFile=app_icon.ico
WizardImageFile=wizard_image.bmp
WizardSmallImageFile=wizard_small.bmp
LicenseFile=license.txt

Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
WizardSizePercent=110
WizardResizable=no
ShowLanguageDialog=auto
SetupLogging=yes

ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

; Yönetici izni istemeden kullanıcı klasörüne de kurulabilir
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

; Uygulama açıksa kapatmayı önerir, güncellemede yeniden başlatır
CloseApplications=yes
CloseApplicationsFilter=*.exe
RestartApplications=yes

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
turkish.TaskDesktop=Masaüstü simgesi oluştur
english.TaskDesktop=Create a desktop icon
turkish.RunAfter=Gettic'i şimdi başlat
english.RunAfter=Launch Gettic now
turkish.Uninstall=Gettic'i kaldır
english.Uninstall=Uninstall Gettic

[Tasks]
Name: "desktopicon"; Description: "{cm:TaskDesktop}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion; Excludes: "*.pdb"

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{group}\{cm:Uninstall}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:RunAfter}"; Flags: nowait postinstall skipifsilent
