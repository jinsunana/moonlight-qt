; 진담컴 원격 - 손님용 설치 프로그램 (Inno Setup)
; 빌드: iscc /O"out" /DSrc="<포터블 폴더 절대경로>" jindam\JindamRemote.iss
; 버전은 CI_VERSION 환경변수에서 가져옴 (없으면 0.0)

#ifndef Src
  #define Src "build\deploy-x64-release"
#endif
#define Ver GetEnv("CI_VERSION")
#if Ver == ""
  #define Ver "0.0"
#endif

[Setup]
AppId={{A6F3C2E1-9B4D-4E77-8C21-9D3A1E2F7B50}
AppName=진담컴 원격
AppVerName=진담컴 원격 {#Ver}
AppVersion={#Ver}
AppPublisher=진담컴
DefaultDirName={autopf}\JindamRemote
DefaultGroupName=진담컴 원격
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=out
OutputBaseFilename=JindamRemoteSetup
PrivilegesRequired=lowest
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
SetupIconFile={#Src}\jindam.ico
UninstallDisplayIcon={app}\JindamRemote.exe
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\진담컴 원격"; Filename: "{app}\JindamRemote.exe"
Name: "{group}\진담컴 원격 제거"; Filename: "{uninstallexe}"
Name: "{autodesktop}\진담컴 원격"; Filename: "{app}\JindamRemote.exe"

[Run]
Filename: "{app}\JindamRemote.exe"; Description: "진담컴 원격 실행"; Flags: nowait postinstall skipifsilent
