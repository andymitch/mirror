# Mirror

A tiny macOS menu-bar app that turns your camera into a mirror. Click the
rear-view-mirror icon in the menu bar and a live, mirrored camera preview pops
open. Nothing is recorded, stored, or sent anywhere — the feed stays on device.

## Features

- **Menu-bar only** — no Dock icon (`LSUIElement`).
- **Live mirrored preview** in a popover; camera stops the moment it closes
  (the green camera light goes off when you're not looking).
- **Flip** button (bottom-right) — toggle horizontal mirroring.
- **Camera selector** (bottom-left) — switch between built-in, external,
  Continuity, and Desk View cameras.
- Controls are Liquid Glass (`NSGlassEffectView` on macOS 26, blurred fallback
  below) and fade in on hover.
- Right-click the menu-bar icon for Flip / Quit.

## Build

Requires the Swift toolchain (Command Line Tools or Xcode), macOS 13+.

```sh
./build.sh            # builds ./build/Mirror.app
./build.sh --install  # also copies it to /Applications and launches it
```

The ad-hoc codesign step is required so macOS gives the bundle a stable identity
for the camera (TCC) permission. On first launch you'll be asked for camera
access.

## Layout

```
Package.swift              SwiftPM executable manifest
Sources/MirrorApp/main.swift   the whole app (AppKit + AVFoundation)
Info.plist                 bundle metadata (LSUIElement, NSCameraUsageDescription)
entitlements.plist         com.apple.security.device.camera
build.sh                   build + bundle + sign
```
