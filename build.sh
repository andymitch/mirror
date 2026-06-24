#!/bin/bash
# Build Mirror.app — a menu-bar camera preview.
#   ./build.sh            build into ./build/Mirror.app
#   ./build.sh --install  also copy it to /Applications and launch it
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Mirror.app"
BIN="MirrorApp"

echo "▶ Compiling (release)…"
swift build -c release

echo "▶ Assembling $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/$BIN" "$APP/Contents/MacOS/$BIN"
cp "Info.plist" "$APP/Contents/Info.plist"
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "▶ Ad-hoc codesigning (needed for camera TCC)…"
codesign --force --sign - \
    --entitlements "entitlements.plist" \
    --options runtime \
    "$APP"

echo "✓ Built $(pwd)/$APP"

if [[ "${1:-}" == "--install" ]]; then
    echo "▶ Installing to /Applications …"
    pkill -f "$BIN" 2>/dev/null || true
    sleep 0.5
    rm -rf "/Applications/Mirror.app"
    cp -R "$APP" "/Applications/Mirror.app"
    touch "/Applications/Mirror.app"
    open "/Applications/Mirror.app"
    echo "✓ Installed and launched /Applications/Mirror.app"
else
    echo "  Install: ./build.sh --install"
fi
