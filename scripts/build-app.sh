#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP_VERSION="${HYPERTRAY_VERSION:-$(cat VERSION)}"
APP_BUILD_VERSION="${HYPERTRAY_BUILD_VERSION:-$(git rev-list --count HEAD)}"
[[ "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "HYPERTRAY_VERSION must use major.minor.patch (got: $APP_VERSION)" >&2; exit 1; }
[[ "$APP_BUILD_VERSION" =~ ^[0-9]+$ ]] || { echo "HYPERTRAY_BUILD_VERSION must be an integer (got: $APP_BUILD_VERSION)" >&2; exit 1; }
swift build --disable-sandbox -c release
APP="$PWD/.build-app/HyperTray.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN_DIR="$(swift build --disable-sandbox -c release --show-bin-path)"
cp "$BIN_DIR/HyperTray" "$APP/Contents/MacOS/HyperTray"
cp -R "$BIN_DIR/HyperTray_HyperTray.bundle" "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/Credits.html "$APP/Contents/Resources/Credits.html"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_BUILD_VERSION" "$APP/Contents/Info.plist"
SPARKLE_ROOT="$PWD/.build/artifacts/sparkle/Sparkle"
SPARKLE_FRAMEWORK="$SPARKLE_ROOT/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
test -d "$SPARKLE_FRAMEWORK" || { echo "Sparkle framework not found; run swift package resolve first." >&2; exit 1; }
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE_FRAMEWORK" "$APP/Contents/Frameworks/Sparkle.framework"
SPARKLE_LICENSE="$SPARKLE_ROOT/LICENSE"
if [[ -f "$SPARKLE_LICENSE" ]]; then cp "$SPARKLE_LICENSE" "$APP/Contents/Resources/SPARKLE-LICENSE.txt"; fi
if ! otool -l "$APP/Contents/MacOS/HyperTray" | rg -q '@executable_path/../Frameworks'; then
  install_name_tool -add_rpath '@executable_path/../Frameworks' "$APP/Contents/MacOS/HyperTray"
fi

SIGN_IDENTITY="${HYPERTRAY_SIGN_IDENTITY:--}"
if [[ "${HYPERTRAY_DISTRIBUTION:-0}" == "1" ]]; then
  [[ "$SIGN_IDENTITY" == Developer\ ID\ Application:* ]] || { echo "Distribution builds require a Developer ID Application identity in HYPERTRAY_SIGN_IDENTITY." >&2; exit 1; }
  sign=(codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY")
  SPARKLE_EMBEDDED="$APP/Contents/Frameworks/Sparkle.framework"
  SPARKLE_VERSION="$SPARKLE_EMBEDDED/Versions/Current"
  # Sign Sparkle's executables before sealing the framework and the app.
  "${sign[@]}" --preserve-metadata=identifier,entitlements "$SPARKLE_VERSION/Autoupdate"
  "${sign[@]}" "$SPARKLE_VERSION/Updater.app"
  for service in "$SPARKLE_VERSION"/XPCServices/*.xpc; do
    "${sign[@]}" "$service"
  done
  "${sign[@]}" "$SPARKLE_EMBEDDED"
  "${sign[@]}" --entitlements Resources/HyperTray.entitlements "$APP"
else
  # Ad-hoc signing is for local development. It is not suitable for distribution.
  codesign --force --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --deep --strict "$APP"
echo "Built $APP"
