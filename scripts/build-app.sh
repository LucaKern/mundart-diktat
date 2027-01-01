#!/bin/bash
# Builds "Mundart Diktat.app" into build/. Works without a paid Apple developer account.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f Vendor/whisper/lib/libwhisper.a ] || scripts/build-whisper.sh
swift build -c release --product MundartDiktat

APP="build/Mundart Diktat.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/MundartDiktat" "$APP/Contents/MacOS/MundartDiktat"
cp Info.plist "$APP/Contents/Info.plist"
cp LICENSE THIRD-PARTY.md "$APP/Contents/Resources/"
cp -R Resources/ "$APP/Contents/Resources/"

# "-" signs for this Mac only. Set SIGN_IDENTITY to use a certificate.
# The hardened runtime keeps other programs from loading code into the app and using its microphone access.
codesign --force --options runtime --entitlements Entitlements.plist --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
# Anything outside macOS itself would be missing on other people's Macs.
if otool -L "$APP/Contents/MacOS/MundartDiktat" | tail -n +2 | grep -vE '^[[:space:]]+(/usr/lib/|/System/Library/|@rpath/libswift)'; then
    echo "The app depends on the libraries above, which other Macs do not have" >&2
    exit 1
fi

# ditto keeps the signature intact.
ditto -c -k --keepParent "$APP" build/Mundart-Diktat.zip
echo "Built $APP and build/Mundart-Diktat.zip"
