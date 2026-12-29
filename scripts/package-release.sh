#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ASTERNOD_SIGN_IDENTITY:?Developer ID Application identity required}"
: "${ASTERNOD_NOTARY_PROFILE:?notarytool keychain profile required}"
export ASTERNOD_ARCH=universal
./scripts/test.sh
./build.sh
APP="$PWD/build/Asternod.app"
VERSION=$(cat VERSION)
mkdir -p dist
ZIP="$PWD/dist/Asternod-$VERSION-macos-universal.zip"
/usr/bin/codesign -dv --verbose=4 "$APP" 2>&1 | grep -q '^Authority=Developer ID Application:'
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$ASTERNOD_NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
/usr/sbin/spctl --assess --type execute --verbose=2 "$APP"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
(cd dist && /usr/bin/shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
echo "$ZIP"
