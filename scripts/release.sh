#!/usr/bin/env bash
#
# Builds, signs, notarizes and staples XCodeShade.app, packages it for download and writes
# appcast.xml, which tells installed copies about the new version.
#
#   ./scripts/release.sh notes.md
#
# The notes (Markdown) are shown in the update window. Raise both versions in Info.plist
# first: Sparkle compares CFBundleVersion. Publish the GitHub release before pushing
# appcast.xml, otherwise the app offers an archive that is not there yet.
#
# One-time setup — stores an app-specific password in the login keychain:
#
#   xcrun notarytool store-credentials XCodeShade \
#     --apple-id <your-apple-id> --team-id QMNXFRSMX5 --password <app-specific-password>
#
# Updates are signed with the Sparkle key in the login keychain, account XCodeShade. On a new
# Mac import its backup: Tuist/.build/artifacts/sparkle/Sparkle/bin/generate_keys \
#   --account XCodeShade -f <file>
#
# Overridable: SIGN_IDENTITY, NOTARY_PROFILE, BUILD_DIR.

set -euo pipefail

NOTES="$(realpath "${1:?usage: release.sh notes.md}")"
cd "$(dirname "$0")/.."

SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Andrei Palonski (QMNXFRSMX5)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-XCodeShade}"
BUILD_DIR="${BUILD_DIR:-$PWD/.release}"

APP="$BUILD_DIR/Build/Products/Release/XCodeShade.app"
ZIP="$BUILD_DIR/XCodeShade.zip"
INFO_PLIST="XCodeShade/Resources/Info.plist"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$INFO_PLIST")"
SPARKLE_BIN="Tuist/.build/artifacts/sparkle/Sparkle/bin"
SPARKLE_ACCOUNT="XCodeShade"

if ! security find-identity -v -p codesigning | grep -qF "$SIGN_IDENTITY"; then
    echo "error: signing identity not in keychain: $SIGN_IDENTITY" >&2
    exit 1
fi

if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    echo "error: no notarytool keychain profile '$NOTARY_PROFILE'." >&2
    echo "       Create it with 'xcrun notarytool store-credentials' (see header)." >&2
    exit 1
fi

echo "==> Generating project"
tuist install
# An update signed with another key would be rejected by every installed copy.
if [[ "$("$SPARKLE_BIN/generate_keys" --account "$SPARKLE_ACCOUNT" -p)" != "$(plutil -extract SUPublicEDKey raw "$INFO_PLIST")" ]]; then
    echo "error: the Sparkle key in the keychain does not match SUPublicEDKey (see header)." >&2
    exit 1
fi
tuist generate --no-open

echo "==> Building Release"
rm -rf "$BUILD_DIR"
xcodebuild \
    -project XCodeShade.xcodeproj \
    -scheme XCodeShade \
    -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath "$BUILD_DIR" \
    build

echo "==> Signing"
# Sparkle's helpers come without a Developer ID signature, and a signature covers what is
# inside, so sign from the inside out. Downloader.xpc has entitlements of its own.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
for helper in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
    codesign --force --options runtime --timestamp --preserve-metadata=entitlements \
        --sign "$SIGN_IDENTITY" "$SPARKLE/Versions/B/$helper"
done
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$SPARKLE"
# The app's entitlements come from the source file, not from the build: Xcode adds
# get-task-allow there, which notarization rejects.
codesign --force --options runtime --timestamp \
    --entitlements XCodeShade/Resources/XCodeShade.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo "==> Notarizing"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait

echo "==> Stapling"
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"

echo "==> Packaging"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Writing appcast.xml"
# A fresh folder, so the feed holds only this version: every older copy updates straight to it.
UPDATE_DIR="$BUILD_DIR/update"
mkdir "$UPDATE_DIR"
cp "$ZIP" "$UPDATE_DIR/XCodeShade.zip"
cp "$NOTES" "$UPDATE_DIR/XCodeShade.md"
"$SPARKLE_BIN/generate_appcast" \
    --account "$SPARKLE_ACCOUNT" \
    --download-url-prefix "https://github.com/skerjie/XCodeShade/releases/download/v$VERSION/" \
    --link "https://github.com/skerjie/XCodeShade" \
    --embed-release-notes \
    -o appcast.xml \
    "$UPDATE_DIR"

echo
echo "Ready: $ZIP"
# The Homebrew Cask pins this checksum.
echo "sha256: $(shasum -a 256 "$ZIP" | cut -d ' ' -f 1)"
