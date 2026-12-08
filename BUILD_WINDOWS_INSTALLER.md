# Building the FrameFlow Studio Windows Installer (Setup .exe)

This guide walks a developer from a clean Windows PC to a finished
`FrameFlow_Studio_Setup_v1.0.0.exe` that anyone can download, double-click,
and install (Next → Next → Install → Finish, with Start Menu and optional
Desktop shortcuts).

**How it works:**

1. **Flutter** compiles the app into a folder: `build\windows\x64\runner\Release\`
   (`frameflow.exe` plus DLLs and a `data` folder).
2. **FFmpeg** (`ffmpeg.exe` and `ffprobe.exe`) is added. The app needs it to export videos.
   It is not in Git because the files are too big.
3. **Inno Setup** packs all of it into one setup wizard `.exe`, using the
   script at `installer\frameflow_setup.iss`.

---

## 1. One-time setup (install these tools)

| Tool | Why | Where to get it |
|---|---|---|
| **Git** | Download the code | https://git-scm.com/download/win |
| **Flutter SDK 3.38 or newer** | Builds the app (`pubspec.yaml` needs Dart `^3.10.8`) | https://docs.flutter.dev/get-started/install/windows/desktop |
| **Visual Studio 2022** (Community is fine), with the **"Desktop development with C++"** workload | Flutter needs it to compile Windows apps. This is *Visual Studio*, not VS Code. | https://visualstudio.microsoft.com/downloads/ |
| **Inno Setup 6** | Creates the setup wizard `.exe` | https://jrsoftware.org/isdl.php |
| **FFmpeg (essentials build)** | Video export engine bundled with the app | https://www.gyan.dev/ffmpeg/builds/ → `ffmpeg-release-essentials.zip` |

When you install Flutter, add its `bin` folder to your **PATH**, for example
`C:\src\flutter\bin`. Then open a **new** Command Prompt and check everything:

```cmd
flutter doctor
```

The lines for **Flutter** and **Visual Studio - develop Windows apps** must show a ✓.
You can ignore Android and Chrome warnings.

Turn on Windows desktop support (you only need to do this once):

```cmd
flutter config --enable-windows-desktop
```

---

## 2. Get the code

```cmd
cd %USERPROFILE%\Desktop
git clone https://github.com/Nifemie/FrameFlow.git frameflow
cd frameflow
git switch Smile-Branch
```

> Build from **`Smile-Branch`**. It has the latest work, including the FFmpeg-path fix
> and `.frameflow` file association.

> The installer script expects the project folder to be named `frameflow`.
> Keep that name, or see the note in step 6.

---

## 3. Add the FFmpeg binaries

1. Download `ffmpeg-release-essentials.zip` from gyan.dev and extract it.
2. In the extracted `bin\` folder, copy **`ffmpeg.exe`** and **`ffprobe.exe`** into
   the project folder at:

```
frameflow\assets\bin\ffmpeg.exe
frameflow\assets\bin\ffprobe.exe
```

Check that both files are there:

```cmd
dir assets\bin\*.exe
```

---

## 4. Set the version number (do this for every release)

Change the version in **two** places so they match:

- `pubspec.yaml`: `version: 1.0.0+1` (for example `1.0.1+2`)
- `installer\frameflow_setup.iss`: `#define MyAppVersion "1.0.0"`, plus
  `OutputBaseFilename`, `VersionInfoVersion` and `VersionInfoProductVersion`

> **Never change `AppId`** in the `.iss` file. Windows uses it to know that a new
> version is an upgrade of the same app, so the new version installs over the old one.

---

## 5. Build the app (release mode)

Run these from the `frameflow` folder in Command Prompt:

```cmd
flutter clean
flutter pub get
flutter build windows --release
```

The first build takes several minutes. It also downloads `libmpv` for the video player.
When it finishes, you should have:

```
build\windows\x64\runner\Release\frameflow.exe
```

**Quick test:** run it directly to make sure the app opens.

```cmd
build\windows\x64\runner\Release\frameflow.exe
```

---

## 6. Build the Setup .exe

### Option A: from the command line

```cmd
"C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\frameflow_setup.iss
```

### Option B: from the Inno Setup app

Open `installer\frameflow_setup.iss` in Inno Setup, then click **Build → Compile**
(or press `Ctrl+F9`).

**Output:** `FrameFlow_Studio_Setup_v1.0.0.exe`. You will find it in the folder set
by `OutputDir` in the `.iss` file.

> ⚠️ **Machine-specific output path.** The `.iss` file still contains this line,
> which only works on the original developer's PC:
>
> ```
> OutputDir=C:\Users\USER\Desktop
> ```
>
> If your Windows username is not `USER`, change it to a relative path
> (relative to the `installer\` folder):
>
> ```
> OutputDir=Output
> ```
>
> The setup `.exe` then appears in `installer\Output\`. Git already ignores that folder.

---

## 7. Test the installer before you upload it

Test on a **different PC** or a clean Windows VM if you can, without Flutter or FFmpeg
installed:

1. Double-click the setup `.exe` → go through the wizard → Finish.
2. Open **FrameFlow Studio** from the **Start Menu** shortcut, not from the
   last page of the installer.
3. Import images and audio, then **export an MP4**. This confirms the app can find
   the bundled FFmpeg.
4. Save a project. Then double-click the `.frameflow` file in Explorer and check that it
   opens in FrameFlow. The installer registers that file type.
5. Check that the app appears in **Settings → Apps** and that uninstalling works.

---

## 8. Upload it

Upload `FrameFlow_Studio_Setup_vX.Y.Z.exe` to the website. Users download it,
double-click it, and follow the wizard.

**Expect a "Windows protected your PC" (SmartScreen) warning.** The installer is not
code-signed, so users have to click **More info → Run anyway**. To remove the warning,
buy a code-signing certificate (for example from Sectigo, DigiCert or SSL.com, or use
Microsoft's Azure Trusted Signing). Then sign the setup file:

```cmd
signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a FrameFlow_Studio_Setup_v1.0.0.exe
```

---

## Quick reference: full build in one go

After the one-time setup (steps 1–3), this is all a release needs:

```cmd
cd %USERPROFILE%\Desktop\frameflow
git pull
flutter clean
flutter pub get
flutter build windows --release
"C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\frameflow_setup.iss
```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `flutter` is not recognized | Flutter's `bin` folder is not on PATH. Add it, then open a **new** Command Prompt. |
| `Unable to find suitable Visual Studio toolchain` | Install VS 2022 with the **Desktop development with C++** workload, then run `flutter doctor` again. |
| `Because frameflow requires SDK version ^3.10.8…` | Your Flutter is too old. Run `flutter upgrade`. |
| ISCC: `Source file "…ffmpeg.exe" does not exist` | Step 3 was skipped. Put both FFmpeg files in `assets\bin\`. |
| ISCC: the output folder fails | Fix the hard-coded `OutputDir` shown in step 6. |
| Build fails with errors about locked files | Close any running `frameflow.exe`, then run `flutter clean` and try again. |
| Installed app opens, but export says FFmpeg not found | Make sure you built from `Smile-Branch`. That branch finds FFmpeg next to `frameflow.exe`. |

### Note: the Explorer thumbnail provider isn't built yet

`windows/thumb_provider/` contains a C++ Explorer thumbnail handler
(`frameflow_thumb.cpp`). Nothing builds it yet: the CMake files don't include it,
and the installer doesn't register it. So installed copies show the regular
`.frameflow` icon, not per-project thumbnails. Building it needs a separate DLL
build step and a `regsvr32` entry in the installer.
