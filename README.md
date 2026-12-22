# Edge Control

A tiny (~560 KB), zero-dependency native macOS 13.0+ menu bar utility in Swift and SwiftUI that turns your MacBook trackpad edges and corners into tactile controls for volume, brightness, keyboard backlight, media playback, and custom shortcuts.

[![Latest Release](https://img.shields.io/github/v/release/chahat-ji/Edge-Control?label=Download%20DMG&color=6E63FF)](https://github.com/chahat-ji/Edge-Control/releases/latest)
[![Platform](https://img.shields.io/badge/macOS-13.0%2B-black)](https://github.com/chahat-ji/Edge-Control/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Download & Install

1. **[Download the latest `Edge-Control.dmg` →](https://github.com/chahat-ji/Edge-Control/releases/latest)**
2. Open the `.dmg` and drag **Edge Control.app** into **Applications**.
3. Launch **Edge Control** from Applications or Spotlight.
   > *First launch note (ad-hoc signed builds):* If macOS blocks opening, right-click **Edge Control.app → Open**, or run:
   > ```bash
   > xattr -cr "/Applications/Edge Control.app"
   > ```
4. Grant **Accessibility** access when prompted in **System Settings → Privacy & Security → Accessibility** so Edge Control can hold/hide the cursor while sliding and send media/shortcut keys.

## Features

- **Edge Controls**
  - **Left Edge** — Display Brightness (vertical slide; swap with Volume anytime)
  - **Right Edge** — System Volume (vertical slide)
  - **Top Edge** — Keyboard Backlight (horizontal slide)
  - **Bottom Edge** — Media Strip (swipe skip, slide-to-seek, left/middle/right tap & optional double-tap play/pause)
- **Corner Double-Taps** — Assign any of the 4 corners to 11 actions: Mute, Mission Control, App Exposé, Show Desktop, Launchpad, Lock Screen, Screen Saver, Dark Mode, Screenshot Selection, Play/Pause, or Do Nothing.
- **Crisp Haptics & Rolling Sound** — Rate-limited direct Force Touch ticks (`MTActuator`, ~52 ms cooldown so fast slides never overlap) plus an optional subtle iOS-style synthesized tick sound.
- **Strict Edge-Start & Palm Rejection** — Only triggers when a **fresh** touch starts inside the selected edge and moves **along** the edge (dragging from center never triggers). Filters resting palms with an adjustable max touch size slider.
- **Precise Sliding** — Quarter-step micro-adjustments enabled by default (plus optional `⇧⌥` fine control toggle).
- **Live 5:3 Trackpad Preview** — Settings displays an exact **5:3** trackpad map with thin outer edge bars, inner-glowing brand-color width shadow (`2%–15%`), active area clipping, bright white corner icons, and a centered touch-size threshold circle.
- **Native macOS HUD by Default** — Uses the built-in macOS Volume/Brightness/Key Light overlay out of the box (optional Liquid-Glass HUD available in Settings).
- **Show or Hide Menu Bar Icon** — Keep Edge Control in your top bar or hide it and reopen anytime via Finder/Spotlight.
- **Built-in Update Checker** — Lightweight zero-dependency GitHub Releases checker (no Sparkle bloat).

## Build from Source

Requires macOS 13+ and Swift 5.9+ (Command Line Tools or Xcode):

```bash
git clone https://github.com/chahat-ji/Edge-Control.git
cd Edge-Control

# Build size-optimized Edge Control.app (~560 KB)
./scripts/build_app.sh release
open "build/Edge Control.app"

# Package a distributable .dmg installer
./scripts/build_dmg.sh
```

## Troubleshooting

- **Accessibility pill stays "Needs Access" after rebuilding:** Ad-hoc rebuilds change the local signature. Toggle **Edge Control** off and back on in **System Settings → Privacy & Security → Accessibility** (or remove & re-add it).
- **Can't see the menu bar icon:** Open `Edge Control.app` from Spotlight or Finder — it opens the Control Center–rounded settings window directly.
- **No haptic feedback:** Ensure **Haptics** is set to Light/Medium/Strong and your Mac has a Force Touch trackpad.

## Contributing & Feedback

- **Report a bug:** [Open a bug report](https://github.com/chahat-ji/Edge-Control/issues/new?template=bug_report.md)
- **Request a feature:** [Open a feature request](https://github.com/chahat-ji/Edge-Control/issues/new?template=feature_request.md)
- Pull requests are welcome!

## License

Released under the [MIT License](LICENSE).
