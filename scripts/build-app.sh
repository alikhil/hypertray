#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --disable-sandbox -c release
APP="$PWD/.build-app/HyperTray.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN_DIR="$(swift build --disable-sandbox -c release --show-bin-path)"
cp "$BIN_DIR/HyperTray" "$APP/Contents/MacOS/HyperTray"
cp -R "$BIN_DIR/HyperTray_HyperTray.bundle" "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
echo "Built $APP"
