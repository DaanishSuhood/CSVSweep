; CSVSweep installer (Inno Setup 6). Build it with .\publish.ps1, which compiles the app first and passes the
; version from CSVSweep.ahk:  ISCC /DAppVersion=1.2.3 installer\CSVSweep.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define AppName "CSVSweep"
#define AppExe "CSVSweep.exe"
#define AppDescription "Search many CSV files at once and keep the matching rows in a list"

[Setup]
; Never change AppId: it is how later versions find and upgrade this install, and CSVSweep.ahk reads
; it to tell an installed copy from a portable one.
AppId={{6DA82C8A-BFBF-4084-9262-EF2EC69CB04D}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
AppPublisherURL=https://github.com/DaanishSuhood/CSVSweep
AppSupportURL=https://github.com/DaanishSuhood/CSVSweep/issues
AppUpdatesURL=https://github.com/DaanishSuhood/CSVSweep/releases/latest
VersionInfoVersion={#AppVersion}
VersionInfoDescription={#AppName} Setup
DefaultDirName={autopf}\{#AppName}
DisableProgramGroupPage=yes
; CSVSweep saves its list to CSVSweep_list.dat beside its own exe, so it lives where it can write.
; It is installed per user, so {autopf} is %LOCALAPPDATA%\Programs and Setup needs no UAC prompt; the
; in-app updater runs this same installer silently.
PrivilegesRequired=lowest
; The exe is built on the 64-bit AutoHotkey interpreter.
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\CSVSweep.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/ultra64
SolidCompression=yes
; Close a running copy when upgrading; don't relaunch it afterwards (the finish page offers that).
CloseApplications=yes
RestartApplications=no
OutputDir=..\artifacts\installer
OutputBaseFilename={#AppName}-Setup-{#AppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
; Both ticked by default. Start menu first: it is the one most people want.
Name: "startmenuicon"; Description: "Create a &Start menu shortcut"; GroupDescription: "{cm:AdditionalIcons}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\artifacts\publish\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "..\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; Comment: "{#AppDescription}"; Tasks: startmenuicon
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Comment: "{#AppDescription}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: dirifempty; Name: "{app}"

[Code]
// The saved list is the user's own work, unlike a settings file, so uninstalling asks before deleting it
// (No is the default, and a silent uninstall keeps it). Upgrades never touch it.
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ListFile: String;
begin
  if CurUninstallStep <> usPostUninstall then
    Exit;
  ListFile := ExpandConstant('{app}\CSVSweep_list.dat');
  if not FileExists(ListFile) or UninstallSilent then
    Exit;
  if MsgBox('Also delete your saved CSVSweep list?' + #13#10#13#10 +
            'Choose No to keep it at ' + ListFile + '.',
            mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
  begin
    DeleteFile(ListFile);
    RemoveDir(ExpandConstant('{app}'));
  end;
end;
