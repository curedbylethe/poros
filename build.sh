#!/bin/zsh
set -e
cd "$(dirname "$0")"

swift build -c release

APP=build/ClipScylf.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp .build/release/PorosGUI "$APP/Contents/MacOS/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

cp .build/release/poros build/poros
# Keep a stable local identity when available.
IDENTITY=${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning \
    | awk -F'"' '/Apple Development/ { print $2; exit }')}
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Signed: ${IDENTITY:-ad-hoc}"

echo "OK: $APP"
