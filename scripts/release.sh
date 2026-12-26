#!/usr/bin/env bash
#
# Builds, signs, notarizes and staples XCodeShade.app, then packages it for download.
#
#   ./scripts/release.sh
#
# One-time setup — stores an app-specific password in the login keychain:
#
#   xcrun notarytool store-credentials XCodeShade \
#     --apple-id <your-apple-id> --team-id QMNXFRSMX5 --password <app-specific-password>
#
# Overridable: SIGN_IDENTITY, NOTARY_PROFILE, BUILD_DIR.

set -euo pipefail

cd "$(dirname "$0")/.."

SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Andrei Palonski (QMNXFRSMX5)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-XCodeShade}"
BUILD_DIR="${BUILD_DIR:-$PWD/.release}"

APP="$BUILD_DIR/Build/Products/Release/XCodeShade.app"
ZIP="$BUILD_DIR/XCodeShade.zip"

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
# No embedded frameworks, so signing the bundle itself is enough. The entitlements come from
# the source file, not from the build: Xcode adds get-task-allow there, which notarization rejects.
codesign --force --options runtime --timestamp \
    --entitlements XCodeShade/Resources/XCodeShade.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "==> Notarizing"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait

echo "==> Stapling"
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"

echo "==> Packaging"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo
echo "Ready: $ZIP"
# The Homebrew Cask pins this checksum.
echo "sha256: $(shasum -a 256 "$ZIP" | cut -d ' ' -f 1)"
