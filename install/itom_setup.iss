; Setup for itom (x64), Qt 6.12, Python 3.13, with PCL support.
; Packs the folders prepared by build_stage.ps1 (all paths relative to this file). Compile with:
;   ISCC.exe itom_setup.iss

#define ExeName "qitom.exe"
#define Name "itom (x64)"
#define Version "5.0.0dev"
#define Publisher "ITO Uni Stuttgart"
#define URL "https://itom-project.github.io/"
#define Stage "stage"
#define SdkStage "stage_sdk"
#define PythonPackages "PythonRequirements"
; VC++ redistributable copied by build_stage.ps1; its version is the minimum runtime version
#define VcRedist "stage_redist\vc_redist.x64.exe"
#define VcMajor
#define VcMinMinor
#define VcMinBld
#define VcRevision
#expr GetVersionComponents(VcRedist, VcMajor, VcMinMinor, VcMinBld, VcRevision)

[Setup]
AppId={{1AD9A522-E06D-462F-83F9-2CCB00D7B3E2}-{#Version}
AppName={#Name}
AppVersion={#Version}
AppVerName={#Name} {#Version}
AppPublisher={#Publisher}
AppPublisherURL={#URL}
AppSupportURL={#URL}
AppUpdatesURL={#URL}
DefaultDirName={autopf}\{#Name} {#Version}
DefaultGroupName={#Name}
UninstallDisplayIcon={app}\{#ExeName}
OutputDir=output
OutputBaseFilename=itom_setup_v{#Version}_Qt6.12_Py3.13_PCL_x64
Compression=lzma2/max
SolidCompression=yes
LZMANumBlockThreads=4
DiskSpanning=no
LicenseFile={#Stage}\COPYING.txt
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog commandline
MinVersion=10.0
WizardStyle=modern

[Languages]
Name: "English"; MessagesFile: "compiler:Default.isl"
Name: "Deutsch"; MessagesFile: "compiler:Languages\German.isl"

[Types]
Name: "full"; Description: "Full installation"
Name: "custom"; Description: "Custom installation"; Flags: iscustom

[Components]
Name: "Main"; Description: "{#Name} with plugins, designer plugins and Python 3.13"; Types: full custom; Flags: fixed
Name: "SDK"; Description: "itom SDK (headers and libraries for own plugins)"; Types: full

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Dirs]
Name: "{app}"; Permissions: users-modify; Check: IsAdminInstallMode
Name: "{app}\itomSettings"; Permissions: users-modify; Check: IsAdminInstallMode

[Files]
Source: "{#Stage}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: Main
Source: "{#SdkStage}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Components: SDK
Source: "{#PythonPackages}\*"; DestDir: "{tmp}\pythonPackages"; Flags: deleteafterinstall
Source: "{#VcRedist}"; DestDir: "{tmp}"; DestName: "vc_redist.x64.exe"; Flags: deleteafterinstall; Check: NeedsVcRedist

[Icons]
Name: "{group}\{#Name}"; Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"
Name: "{group}\{cm:UninstallProgram,{#Name}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing the Microsoft Visual C++ runtime..."; Flags: waituntilterminated; Check: NeedsVcRedist
Filename: "{app}\python3\python.exe"; Parameters: "-m pip install --disable-pip-version-check --no-warn-script-location --no-index --find-links ""{tmp}\pythonPackages"" -r ""{tmp}\pythonPackages\requirementsMandatory.txt"""; WorkingDir: "{tmp}\pythonPackages"; StatusMsg: "Installing Python packages..."; Flags: runhidden waituntilterminated
Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,{#StringChange(Name, "&", "&&")}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; packages installed by pip and files written at runtime are not tracked by the setup
Type: filesandordirs; Name: "{app}\python3"
Type: filesandordirs; Name: "{app}\help"
Type: filesandordirs; Name: "{app}\__pycache__"
Type: filesandordirs; Name: "{app}\itom-packages\__pycache__"
Type: files; Name: "{app}\itomSettings\itom.ini"

[Code]
// The VC++ runtime is installed system wide, so this is only done for an admin installation;
// a per-user installation relies on the runtime DLLs that are shipped next to qitom.exe.
function NeedsVcRedist: Boolean;
var
  Major, Minor, Bld: Cardinal;
  Key: String;
begin
  Result := False;
  if not IsAdminInstallMode then
    Exit;
  Key := 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64';
  if RegQueryDWordValue(HKLM64, Key, 'Major', Major) and
     RegQueryDWordValue(HKLM64, Key, 'Minor', Minor) and
     RegQueryDWordValue(HKLM64, Key, 'Bld', Bld) then
    Result := (Major < {#VcMajor}) or ((Major = {#VcMajor}) and ((Minor < {#VcMinMinor}) or ((Minor = {#VcMinMinor}) and (Bld < {#VcMinBld}))))
  else
    Result := True;
end;

function InitializeSetup: Boolean;
begin
  Result := True;
  if GetEnv('PYTHONHOME') <> '' then
    MsgBox('The environment variable PYTHONHOME is set. itom uses the Python in its subfolder ' +
      '"python3" only if PYTHONHOME is removed.', mbInformation, MB_OK);
end;
