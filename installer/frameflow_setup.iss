; Inno Setup Script for FrameFlow Studio
#define MyAppName "FrameFlow Studio"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "FrameFlow Team"
#define MyAppExeName "frameflow.exe"

[Setup]
AppId={{E68F83A2-4BC2-4B2E-99F7-70C9A098F391}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DisableProgramGroupPage=yes
OutputDir=Output
OutputBaseFilename=FrameFlow_Studio_Setup_v1.0.0
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ChangesAssociations=yes
VersionInfoVersion=1.0.0.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Setup
VersionInfoTextVersion={#MyAppVersion}
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\assets\bin\ffmpeg.exe"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ffprobe.exe"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ffmpeg.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\assets\bin\ffprobe.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\assets\bin\whisper-cli.exe"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\*.dll"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ggml-tiny.en.bin"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ggml-base.en.bin"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ggml-small.en-q5_1.bin"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "..\assets\bin\ggml-medium.en-q5_0.bin"; DestDir: "{app}\assets\bin"; Flags: ignoreversion
Source: "vc_redist.x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Registry]
Root: HKCR; Subkey: ".frameflow"; ValueType: string; ValueName: ""; ValueData: "FrameFlow.Project"; Flags: uninsdeletevalue
Root: HKCR; Subkey: "FrameFlow.Project"; ValueType: string; ValueName: ""; ValueData: "FrameFlow Project File"; Flags: uninsdeletekey
Root: HKCR; Subkey: "FrameFlow.Project\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#MyAppExeName},0"
Root: HKCR; Subkey: "FrameFlow.Project\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ Runtime..."
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
