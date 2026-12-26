<div align="center">

<img src="mac/Config/AppIcon.png" alt="Motion Pad Icon" width="96" height="96">

# Motion Pad

**Turn the edges and corners of your laptop trackpad into tactile controls.**  
Slide the right edge for volume, the left for brightness, swipe the media strip to seek or skip, and double-tap any corner for shortcuts.

Tiny, zero-dependency, native apps for **macOS** and **Windows**.

<br>

[![Website](https://img.shields.io/badge/Website-motionpad--pro.vercel.app-1996FF?style=for-the-badge&logo=vercel&logoColor=white)](https://motionpad-pro.vercel.app)
&nbsp;&nbsp;
[![Download for macOS](https://img.shields.io/badge/Download_for_macOS-.dmg_(v2.0.1)-000000?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/chahat-ji/Edge-Control/releases/latest)
&nbsp;&nbsp;
[![Download for Windows](https://img.shields.io/badge/Download_for_Windows-.exe_(v2.0.1)-0078D4?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/chahat-ji/Edge-Control/releases/latest)

[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-333333?style=flat-square)](mac/README.md)
[![Windows 10/11](https://img.shields.io/badge/Windows-10%2F11_(Precision_Touchpad)-0078D4?style=flat-square)](windows/README.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

</div>

---

## Features

| Zone | Gesture | Action |
|---|---|---|
| **Left edge** | Slide up / down | **Display Brightness** *(swappable with Volume)* |
| **Right edge** | Slide up / down | **System Volume** *(swappable with Brightness)* |
| **Top edge** *(macOS)* | Slide left / right | **Keyboard Backlight** |
| **Bottom edge** *(Media Strip)* | Slide / swipe / tap | **Slide to seek**, swipe left/right to **skip track**, tap middle to **play/pause** *(can swap with top edge)* |
| **4 Corners** | Double-tap | **Configurable shortcuts** — Mute, Play/Pause, Next/Previous, Lock Screen, Screenshot, Dark Mode, Mission Control / Task View, Show Desktop, **custom keyboard shortcuts**, **open URL / app** *(Windows)*, and more |

### Highlights
- **Strict Edge-Start & Palm Rejection** — Only triggers when a fresh touch lands inside the edge strip (`6%` default, adjustable `2%–15%`). Normal touchpad scrolling, tapping, and resting palms are ignored.
- **Cursor Freeze While Sliding** — Keeps your pointer still while adjusting volume, brightness, or seeking.
- **Crisp Feedback** — Clean **top-middle HUD** with album art & seek bar, a subtle synthesized iOS-style **rolling tick sound** (toggleable), and **Force Touch haptics** on macOS (`MTActuator`, strong by default with a boundary thud at `0%` / `100%`).
- **Menu Bar / System Tray App** — Lives quietly in the background. Close the settings window anytime and Motion Pad keeps running.
- **Built-in Auto-Updater** — Downloads verified updates straight from GitHub Releases and swaps the app in place without losing your settings.

---

## Download & Install

Pick your platform below and grab the latest build from [**GitHub Releases**](https://github.com/chahat-ji/Edge-Control/releases/latest) or visit [**motionpad-pro.vercel.app**](https://motionpad-pro.vercel.app).

### 🍎 macOS (13.0+)

1. Download **`Motion-Pad-vX.Y.Z.dmg`** from the [latest release](https://github.com/chahat-ji/Edge-Control/releases/latest) *(or grab the [direct DMG](https://github.com/chahat-ji/Edge-Control/raw/main/mac/releases/Motion-Pad.dmg))*.
2. Open the `.dmg` and drag **Motion Pad.app** into your **Applications** folder.
3. **First launch (required once):** Because the app is ad-hoc signed (not notarized with a paid Apple Developer account), macOS will warn *"Apple could not verify 'Motion Pad' is free of malware…"*.
   - Click **Done** *(do **not** click Move to Trash)*.
   - Open **Terminal** (`⌘ + Space` → type `Terminal` → Enter) and run:
     ```bash
     xattr -cr "/Applications/Motion Pad.app"
     open "/Applications/Motion Pad.app"
     ```
   - *No-Terminal alternative:* Open **System Settings → Privacy & Security → Security** and click **Open Anyway** next to **Motion Pad**.
4. *(Optional)* Grant **Accessibility** access in **System Settings → Privacy & Security → Accessibility** to enable cursor freeze, media keys, corner keyboard shortcuts, and the native macOS HUD. Volume, brightness, keyboard backlight, and haptics work without it.

---

### 🪟 Windows (10 / 11)

> **Requirement:** A **Windows Precision Touchpad** *(check **Settings → Bluetooth & devices → Touchpad** — it should say "Your PC has a precision touchpad")*. Older non-precision Synaptics/Elan drivers are not supported.

1. Download **`Motion-Pad-Windows-vX.Y.Z.exe`** from the [latest release](https://github.com/chahat-ji/Edge-Control/releases/latest).
2. Move it to a **folder you own** (for example, `Documents\Motion Pad` or your Desktop — **avoid `Program Files`** so the built-in updater can update it in place).
3. Double-click **`Motion-Pad-Windows-vX.Y.Z.exe`** — no installer required.
4. **First launch (SmartScreen):** Because the exe is not code-signed, Windows SmartScreen may show a warning. Click **More info → Run anyway**.
5. The settings window opens and an icon appears in the **system tray** (notification area):
   - **Left-click** the tray icon to open settings.
   - **Right-click** for **Open Motion Pad**, **Enabled** (pause/resume), and **Quit**.
   - *(Optional)* Turn on **Start with Windows** in Settings to launch quietly in the background on login.

---

## Platform Comparison

| | macOS | Windows |
|---|---|---|
| Folder | [`mac/`](mac) | [`windows/`](windows) |
| Stack | Swift 5.9 · SwiftUI · AppKit | C# 5 · WPF · .NET Framework 4.8 |
| Asset | `Motion-Pad-vX.Y.Z.dmg` | `Motion-Pad-Windows-vX.Y.Z.exe` |
| Keyboard backlight | Yes (top edge) | No *(no general Windows API)* |
| Haptic feedback | Yes (`MTActuator` Force Touch) | No *(no general Windows API)* |
| Rolling tick sound | Yes | Yes |
| Top-middle HUD | Native HUD + Liquid-Glass fallback | Windows-themed HUD (light/dark + accent) |
| Auto-updater | Checks on launch + manual in Settings | Checks 15 s after launch + every 6 h + manual |
| More details | [mac/README.md](mac/README.md) | [windows/README.md](windows/README.md) |

---

## Build from Source

### macOS
Requires macOS 13+ and Swift 5.9+ (Command Line Tools or Xcode):
```bash
git clone https://github.com/chahat-ji/Edge-Control.git
cd Edge-Control/mac

# Build size-optimized Motion Pad.app
./scripts/build_app.sh release

# Build distributable .dmg & updater .zip
./scripts/build_dmg.sh
```

### Windows
No SDK needed — uses the C# compiler built into Windows:
```powershell
git clone https://github.com/chahat-ji/Edge-Control.git
cd Edge-Control\windows
powershell -ExecutionPolicy Bypass -File build.ps1
```
Output is written to `windows\dist\MotionPad.exe` and `windows\dist\Motion-Pad-Windows-vX.Y.Z.exe`.

---

## Repository Layout

```
.
├── mac/          macOS app (Swift Package), scripts, DMG
├── windows/      Windows app (C# / WPF), unit tests, build script, VERSION
├── .github/      Issue templates & dual-platform release workflow
├── LICENSE       MIT License
└── README.md
```

## Releasing (Both Apps, One Tag)

Both in-app updaters read `releases/latest`, so releases always ship both apps under one version tag:

1. Bump **`mac/Config/Info.plist`** (`CFBundleShortVersionString` & `CFBundleVersion`) and **`windows/VERSION`** to the same `X.Y.Z`.
2. Commit, tag, and push:
   ```bash
   git tag vX.Y.Z
   git push origin main vX.Y.Z
   ```
3. The **Release** workflow verifies version parity, builds both apps in parallel, and publishes `Motion-Pad-vX.Y.Z.dmg`, `Motion-Pad-vX.Y.Z.zip`, and `Motion-Pad-Windows-vX.Y.Z.exe` to a single GitHub Release. *(Running the workflow manually from Actions builds both without publishing.)*

> Don't rename release assets — macOS picks the first `.zip`/`.dmg` and Windows matches `Motion-Pad-Windows-*.exe`.

---

## Contributing & Support

- [Report a bug](https://github.com/chahat-ji/Edge-Control/issues/new?template=bug_report.md) · [Request a feature](https://github.com/chahat-ji/Edge-Control/issues/new?template=feature_request.md) — please mention whether you're on **macOS** or **Windows**.

## Credits & License

**Made in India · Developer: [Chahat](https://github.com/chahat-ji)**  
Released under the [MIT License](LICENSE).
