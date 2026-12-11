; PVC DIAMOND - Windows installer (Inno Setup 6).
; Built by scripts/build-release.ps1, which passes AppVersion and BuildDir:
;   ISCC.exe /DAppVersion=1.0.0+1 /DBuildDir=<release folder> /O<dist> pvc-diamond.iss
; Why Inno Setup and not MSIX: see docs/handoff.md (AGENT-014, part 1).
;
; The user's data is NOT installed here and is never removed by the
; uninstaller: the database (Documents\pvc_diamond.sqlite), the backups and
; the measurement photos (Documents\PVC DIAMOND\) are created by the app.

#ifndef AppVersion
  #error AppVersion is required (from pubspec.yaml, e.g. 1.0.0+1)
#endif
#ifndef BuildDir
  #error BuildDir is required (build\windows\x64\runner\Release)
#endif

; 1.0.0+7 -> numeric file version 1.0.0.7, shown name "1.0.0 (7)".
#define VersionName Copy(AppVersion, 1, Pos("+", AppVersion) - 1)
#define BuildNumber Copy(AppVersion, Pos("+", AppVersion) + 1, 10)

[Setup]
; Never change AppId: updates find the installed copy by it.
AppId={{6F3C8E2A-5B1D-4C7E-9A2F-D1A4B8C0E713}
AppName=PVC DIAMOND
AppVersion={#VersionName} ({#BuildNumber})
AppVerName=PVC DIAMOND {#VersionName}
VersionInfoVersion={#VersionName}.{#BuildNumber}
AppPublisher=PVC DIAMOND
; Per-user install: no administrator needed in a workshop.
PrivilegesRequired=lowest
DefaultDirName={autopf}\PVC DIAMOND
DefaultGroupName=PVC DIAMOND
DisableProgramGroupPage=yes
UninstallDisplayName=PVC DIAMOND
UninstallDisplayIcon={app}\pvc_diamond.exe
SetupIconFile=..\..\brand\app-icon.ico
OutputBaseFilename=pvc-diamond-{#VersionName}-build{#BuildNumber}-setup
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; An update closes the running app first so files can be replaced.
CloseApplications=yes

[Languages]
#if FileExists(CompilerPath + "Languages\Arabic.isl")
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
#else
Name: "english"; MessagesFile: "compiler:Default.isl"
#endif

[Messages]
WelcomeLabel2=سيتم تثبيت PVC DIAMOND {#VersionName} على هذا الكمبيوتر.%n%nبيانات الورشة (قاعدة البيانات والنسخ الاحتياطية والصور) محفوظة في مجلد «المستندات» (Documents) ولا يمسّها التثبيت ولا التحديث ولا إلغاء التثبيت.%n%nقبل التحديث: افتح البرنامج ← الإعدادات ← «نسخة احتياطية الآن».
FinishedLabel=تم تثبيت PVC DIAMOND.%n%nالبيانات في: المستندات\pvc_diamond.sqlite والمستندات\PVC DIAMOND\ — لا تحذفها إلا إن كنت تريد البدء من الصفر.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PVC DIAMOND"; Filename: "{app}\pvc_diamond.exe"
Name: "{autodesktop}\PVC DIAMOND"; Filename: "{app}\pvc_diamond.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pvc_diamond.exe"; Description: "{cm:LaunchProgram,PVC DIAMOND}"; Flags: nowait postinstall skipifsilent

; No [UninstallDelete] on purpose: only files from [Files] are removed.
