; Miscord's installer for Windows: for the one person installing it, in
; their own folder, so no administrator is needed. Built by the release
; workflow with Inno Setup 6:
;
;   iscc /DAppVersion=0.33.0 /DSourceDir=..\..\build\windows\x64\runner\Release
;        /DOutputDir=..\..\build windows\installer\miscord.iss
;
; Writes Miscord-<version>-windows-x64-setup.exe. Miscord updates itself by
; running the next one quietly (/VERYSILENT ... /RELAUNCH=1), which closes it,
; puts the new files in place and opens it again.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
; Windows' own version: numbers only (a dev build's is 0.0.0).
#ifndef FileVersion
  #define FileVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build"
#endif

[Setup]
; The same for every release, so each one updates the last.
AppId={{BFDF9CC5-B575-4339-90FB-CD64FE60B897}
AppName=Miscord
AppVersion={#AppVersion}
AppVerName=Miscord {#AppVersion}
AppPublisher=Miscord
AppPublisherURL=https://github.com/SuperFes/Miscord
AppSupportURL=https://github.com/SuperFes/Miscord/issues
AppUpdatesURL=https://github.com/SuperFes/Miscord/releases
VersionInfoVersion={#FileVersion}
DefaultDirName={localappdata}\Programs\Miscord
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=Miscord-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\miscord.exe
UninstallDisplayName=Miscord
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; A running Miscord is closed to replace its files; the update reopens it.
CloseApplications=force
RestartApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; The last release's files: what's no longer in this one shouldn't linger.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Miscord"; Filename: "{app}\miscord.exe"; AppUserModelID: "Miscord.Miscord"
Name: "{autodesktop}\Miscord"; Filename: "{app}\miscord.exe"; Tasks: desktopicon

[Registry]
; matrix: links, as Miscord registers them itself when it starts; and gone
; with it. Starting at login is Miscord's own setting, also gone with it.
Root: HKCU; Subkey: "Software\Classes\matrix"; ValueType: string; ValueName: ""; ValueData: "URL:Matrix"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\matrix"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\matrix\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\miscord.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Miscord"; Flags: uninsdeletevalue dontcreatekey

[Run]
Filename: "{app}\miscord.exe"; Description: "{cm:LaunchProgram,Miscord}"; Flags: nowait postinstall skipifsilent
; After an update Miscord started itself.
Filename: "{app}\miscord.exe"; Flags: nowait runasoriginaluser; Check: Relaunch

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
function Relaunch: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:RELAUNCH|0}') = '1');
end;
