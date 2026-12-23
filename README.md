# Edge Control

Turn the **edges and corners of your laptop trackpad** into controls — slide the right edge for volume, the left for brightness, swipe the media strip to seek or skip, and double-tap a corner to fire an action.

One repository, two native apps:

| | macOS | Windows |
|---|---|---|
| Folder | [`mac/`](mac) | [`windows/`](windows) |
| Stack | Swift 5.9 · SwiftUI · AppKit | C# 5 · WPF · .NET Framework 4.8 (built with the compiler that ships in Windows) |
| Requires | macOS 13+ | Windows 10/11 with a **Precision Touchpad** |
| Download | `Edge-Control-vX.Y.Z.dmg` | `Edge-Control-Windows-vX.Y.Z.exe` |
| Details | [mac/README.md](mac/README.md) | [windows/README.md](windows/README.md) |

Get the latest build of either app from the [**Releases**](https://github.com/chahat-ji/Edge-Control/releases/latest) page.

## What both apps do

- **Left / right edge** — slide for brightness / volume (swappable).
- **Media strip** (bottom edge, or top with *Swap top & bottom*) — slide to seek, swipe to skip, tap to play/pause.
- **Corner double-taps** — mute, lock, play/pause, desktop/window switching, screenshots, dark mode and more.
- **Edge-start + palm rejection** — only a fresh touch that begins inside an edge zone counts.
- **Top-middle HUD, rolling tick sound, built-in updater** that pulls new builds from this repo's Releases.

Platform differences are real (no keyboard backlight or haptic motor on most Windows laptops, different corner actions, etc.) — see each app's README.

## Repository layout

```
.
├── mac/                 macOS app (Swift Package) — unchanged sources, scripts, DMG
├── windows/             Windows app (C#), tests, build script, VERSION
├── .github/             Issue templates + the single release workflow for both apps
├── LICENSE              MIT — shared
└── README.md
```

Shared things live at the root: the license, issue templates, and release workflow. Everything app-specific stays inside its own folder.

## Building

```bash
# macOS (on a Mac)
cd mac && ./scripts/build_app.sh release && ./scripts/build_dmg.sh
```
```powershell
# Windows (no SDK needed)
cd windows
powershell -ExecutionPolicy Bypass -File build.ps1
```

## Releasing (both apps, one tag)

The in-app updaters of **both** apps read `releases/latest` of this repo, so a release always carries both builds and both apps share one version number.

1. Bump the version in **`mac/Config/Info.plist`** (`CFBundleShortVersionString`, and `CFBundleVersion`) and in **`windows/VERSION`** to the same `X.Y.Z`.
2. Commit, then tag and push:
   ```bash
   git tag vX.Y.Z
   git push origin main vX.Y.Z
   ```
3. The **Release** workflow checks the tag matches both versions, builds the DMG/ZIP on macOS and the EXE on Windows, and publishes one GitHub release containing:
   - `Edge-Control-vX.Y.Z.dmg`, `Edge-Control-vX.Y.Z.zip`
   - `Edge-Control-Windows-vX.Y.Z.exe`

   (Running the workflow manually from the Actions tab builds both without publishing.)

> The Mac updater picks the first `.dmg`/`.zip` asset and the Windows updater picks the `Edge-Control-Windows-*.exe` asset, so don't rename these or add other `.zip`/`.dmg`/`-Windows-*.exe` files to a release.

## Contributing & feedback

- [Report a bug](https://github.com/chahat-ji/Edge-Control/issues/new?template=bug_report.md) · [Request a feature](https://github.com/chahat-ji/Edge-Control/issues/new?template=feature_request.md) — please say which platform.

## Credits & license

Made in India · Developer: [Chahat](https://github.com/chahat-ji)
Released under the [MIT License](LICENSE).
