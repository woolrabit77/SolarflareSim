; Windows installer of Solar Wind Lab (Inno Setup 6). tools/Build.ps1 compiles it after the package:
;   ISCC.exe /DAppVersion=1.1.0 /DSourceDir=<build\SolarWindLab-1.1.0-win64> /DOutputDir=<build> installer\SolarWindLab.iss
; Safety choices:
; - per-user install only (%LOCALAPPDATA%\Programs): no administrator rights, no UAC prompt, nothing outside the user's profile;
; - a normal uninstaller (Settings > Apps); it removes only the files it installed: exports and preferences stay;
; - a running copy is closed (with the user's OK) before files are replaced;
; - Windows 10 or later, x64 only; the same AppId for every version, so a new setup updates in place.

#ifndef AppVersion
  #error Pass /DAppVersion=MAJOR.MINOR.PATCH
#endif
#ifndef SourceDir
  #error Pass /DSourceDir=<package folder>
#endif
#ifndef OutputDir
  #define OutputDir "..\build"
#endif

#define AppName "Solar Wind Lab"
#define AppNameKo "자기 방패 위성 실험실"
#define AppExe "SolarWindLab.exe"
#define AppUrl "https://github.com/woolrabit77/SolarflareSim"

[Setup]
AppId={{508F8D21-82A6-40DC-945F-D3B3C805AECD}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}/issues
AppUpdatesURL={#AppUrl}/releases
VersionInfoVersion={#AppVersion}.0
VersionInfoProductName={#AppName}
VersionInfoDescription={#AppName} 설치 프로그램
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
SetupIconFile=..\assets\icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName} {#AppVersion}
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
OutputDir={#OutputDir}
OutputBaseFilename=SolarWindLab-{#AppVersion}-win64-setup
ShowLanguageDialog=auto

[Languages]
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
korean.DesktopIcon=바탕 화면에 바로 가기 만들기
english.DesktopIcon=Create a desktop shortcut
korean.Manual=사용 설명서
english.Manual=User manual
korean.Launch={#AppNameKo} 실행
english.Launch=Launch {#AppName}
korean.DataKept=내보낸 기록(설치 폴더의 exports)과 환경설정은 지우지 않았습니다.
english.DataKept=Exported recordings (the exports folder) and preferences were kept.

[Tasks]
Name: "desktopicon"; Description: "{cm:DesktopIcon}"; Flags: unchecked

[Files]
; The whole package, SHA256SUMS.txt included: the installed files can be checked against it.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"
Name: "{autoprograms}\{#AppName} - {cm:Manual}"; Filename: "{app}\manual.html"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:Launch}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if (CurUninstallStep = usPostUninstall) and DirExists(ExpandConstant('{app}\exports')) and not UninstallSilent() then
    MsgBox(CustomMessage('DataKept') + #13#10 + ExpandConstant('{app}\exports'), mbInformation, MB_OK);
end;
