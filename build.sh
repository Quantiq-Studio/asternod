#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(cat VERSION)
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
BUNDLE_ID=${ASTERNOD_BUNDLE_ID:-com.quantiqstudio.asternod}
[[ "$BUNDLE_ID" =~ ^[A-Za-z0-9.-]+$ ]]
BUILD_NUMBER=${ASTERNOD_BUILD_NUMBER:-16}
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]]
ARCH=${ASTERNOD_ARCH:-$(uname -m)}
APP="$PWD/build/Asternod.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Asternod</string>
<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
<key>CFBundleName</key><string>Asternod</string>
<key>CFBundleDisplayName</key><string>Asternod</string>
<key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><false/>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleIconFile</key><string>Asternod</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 Quantiq Studio</string>
<key>CFBundleDevelopmentRegion</key><string>fr</string>
</dict></plist>
PLIST
compile(){ xcrun swiftc -swift-version 5 -parse-as-library -O -target "$1-apple-macos14.0" Sources/*.swift -o "$2"; }
case "$ARCH" in
 arm64|x86_64) compile "$ARCH" "$APP/Contents/MacOS/Asternod";;
 universal) compile arm64 "$PWD/build/Asternod-arm64"; compile x86_64 "$PWD/build/Asternod-x86_64"; /usr/bin/lipo -create "$PWD/build/Asternod-arm64" "$PWD/build/Asternod-x86_64" -output "$APP/Contents/MacOS/Asternod";;
 *) echo "Unsupported architecture: $ARCH" >&2; exit 1;;
esac
cp Assets/Asternod.icns "$APP/Contents/Resources/"
if [[ -n "${ASTERNOD_SIGN_IDENTITY:-}" ]]; then
  /usr/bin/codesign --force --options runtime --timestamp --sign "$ASTERNOD_SIGN_IDENTITY" "$APP"
else
  /usr/bin/codesign --force --sign - "$APP"
fi
/usr/bin/codesign --verify --strict "$APP"
/usr/bin/plutil -lint "$APP/Contents/Info.plist"
/usr/bin/lipo -archs "$APP/Contents/MacOS/Asternod"
echo "$APP"
