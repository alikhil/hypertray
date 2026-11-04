#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-$(cat VERSION)}"
NOTES_SOURCE="${2:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version must use major.minor.patch." >&2; exit 1; }
[[ "$VERSION" == "$(cat VERSION)" ]] || { echo "VERSION file must match the release version ($VERSION)." >&2; exit 1; }
[[ -n "$NOTES_SOURCE" && -f "$NOTES_SOURCE" ]] || { echo "Pass a release-notes Markdown file as the second argument." >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit or discard all working-tree changes before preparing a release." >&2; exit 1; }
[[ -n "${HYPERTRAY_SIGN_IDENTITY:-}" ]] || { echo "Set HYPERTRAY_SIGN_IDENTITY to a Developer ID Application identity." >&2; exit 1; }
[[ -n "${HYPERTRAY_NOTARY_PROFILE:-}" ]] || { echo "Set HYPERTRAY_NOTARY_PROFILE to a notarytool Keychain profile." >&2; exit 1; }

RELEASE_TAG="v$VERSION"
if gh release view "$RELEASE_TAG" >/dev/null 2>&1; then
  echo "A GitHub release already exists for $RELEASE_TAG." >&2
  exit 1
fi

BUILD_VERSION="$(git rev-list --count HEAD)"
HYPERTRAY_VERSION="$VERSION" \
HYPERTRAY_BUILD_VERSION="$BUILD_VERSION" \
HYPERTRAY_DISTRIBUTION=1 \
./scripts/build-app.sh

APP="$PWD/.build-app/HyperTray.app"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/hypertray-release.XXXXXX")"
trap 'rm -rf "$TEMP_ROOT"' EXIT
NOTARY_ARCHIVE="$TEMP_ROOT/HyperTray-notarization.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$NOTARY_ARCHIVE"
xcrun notarytool submit "$NOTARY_ARCHIVE" --wait --keychain-profile "$HYPERTRAY_NOTARY_PROFILE"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
codesign --verify --deep --strict "$APP"

RELEASE_DIR="$TEMP_ROOT/release"
mkdir -p "$RELEASE_DIR"
ARCHIVE_NAME="HyperTray-$VERSION.zip"
NOTES_NAME="HyperTray-$VERSION.md"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$RELEASE_DIR/$ARCHIVE_NAME"
cp "$NOTES_SOURCE" "$RELEASE_DIR/$NOTES_NAME"
DOWNLOAD_PREFIX="https://github.com/alikhil/hypertray/releases/download/$RELEASE_TAG/"
SPARKLE_TOOLS="$PWD/.build/artifacts/sparkle/Sparkle/bin"
"$SPARKLE_TOOLS/generate_appcast" \
  --download-url-prefix "$DOWNLOAD_PREFIX" \
  --release-notes-url-prefix "$DOWNLOAD_PREFIX" \
  --link "https://hypertray.app/" \
  --maximum-versions 3 \
  "$RELEASE_DIR"

gh release create "$RELEASE_TAG" \
  --target "$(git rev-parse HEAD)" \
  --title "HyperTray $VERSION" \
  --notes-file "$NOTES_SOURCE" \
  --draft \
  "$RELEASE_DIR/$ARCHIVE_NAME" \
  "$RELEASE_DIR/$NOTES_NAME" \
  "$RELEASE_DIR/appcast.xml"

echo "Prepared draft release $RELEASE_TAG. Review it on GitHub and publish it when the repository is public."
