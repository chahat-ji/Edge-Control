# Edge Control

A tiny (~500 KB), zero-dependency native macOS 13.0+ menu bar utility in Swift and SwiftUI that turns your MacBook trackpad's edges and corners into tactile controls.

## Features
- **Edge Controls:** Vertical slide on left/right edges for **Display Brightness** (Sky Blue) and **System Volume** (Mint Emerald), top edge for **Keyboard Backlight** (Lavender), bottom edge **Media Strip** (swipe skip, slide-to-seek, L/M/R tap & double-tap play/pause).
- **Corner Double-Taps:** Assign any of 4 corners to 11 actions (Mute, Mission Control, App Exposé, Show Desktop, Launchpad, Lock Screen, Screen Saver, Dark Mode, Screenshot, Play/Pause, Do Nothing).
- **Direct Force Touch Haptics:** Uses `MTActuator` for reliable tactile clicks even while running in the background (with `NSHapticFeedbackManager` fallback).
- **Palm & Touch Area Control:** Multi-finger rejection plus customizable single-touch palm size threshold, edge width (5%–15%), and active area (whole / ¾ / ½ / ¼).
- **Precise Sliding:** Quarter-step micro-adjustments enabled by default (plus optional `⇧⌥` hold toggle).
- **Live Trackpad Preview:** Settings view displays a glowing trackpad map reflecting edge width, active area, swapped sides, corner actions, and a live finger pointer.
- **Vertical Liquid-Glass HUD:** Matches the app UI with vertical Brightness/Volume HUD bars and horizontal Key Light/Media bars (or switch to Native macOS HUD).
- **Lightweight Auto-Updater:** Zero-dependency GitHub Releases checker pointing to `chahat-ji/Edge-Control`.

## Build & Run

```bash
./scripts/build_app.sh release
open "build/Edge Control.app"
```

Grant Accessibility permission in **System Settings → Privacy & Security → Accessibility** so Edge Control can hold/hide the cursor while sliding and post media/shortcut keys.
