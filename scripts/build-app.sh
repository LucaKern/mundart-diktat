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

# "-" signs for this Mac only. Set SIGN_IDENTITY to use a certificate.
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
