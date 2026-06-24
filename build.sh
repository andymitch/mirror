#!/bin/bash
# Build Mirror.app — a menu-bar camera preview.
set -euo pipefail
cd "$(dirname "$0")"

APP="Mirror.app"
BIN="MirrorApp"

echo "▶ Compiling (release)…"
swift build -c release

echo "▶ Assembling $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp ".build/release/$BIN" "$APP/Contents/MacOS/$BIN"
cp "Info.plist" "$APP/Contents/Info.plist"

echo "▶ Ad-hoc codesigning (needed for camera TCC)…"
codesign --force --sign - \
    --entitlements "entitlements.plist" \
    --options runtime \
    "$APP"

echo "✓ Built $(pwd)/$APP"
echo "  Run:  open $APP   (or double-click in Finder)"
