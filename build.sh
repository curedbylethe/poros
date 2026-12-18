#!/bin/zsh
set -e
cd "$(dirname "$0")"

swift Tools/generate-assets.swift
swift build -c release "$@"

APP=build/Poros.app
if [[ -L $APP || ( -e $APP && $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist") != local.poros ) ]]; then
    echo "Unexpected bundle at $APP" >&2
    exit 1
fi
if [[ ( -e build/poros || -L build/poros ) && $(readlink -n build/poros && printf .) != Poros.app/Contents/MacOS/poros-cli. ]]; then
    echo "Move the existing build/poros aside before rebuilding." >&2
    exit 1
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
cp .build/release/PorosGUI "$APP/Contents/MacOS/Poros"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp Resources/ObliqueCutTemplate.png Resources/ObliqueCutTemplate@2x.png "$APP/Contents/Resources/"

cp LICENSE "$APP/Contents/Resources/"
cp -R examples/yazi/poros.yazi "$APP/Contents/Resources/"
cp examples/yazi/keymap-snippet.toml "$APP/Contents/Resources/"
cp .build/release/poros "$APP/Contents/MacOS/poros-cli"
# Keep a stable local identity when available.
IDENTITY=${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning \
    | awk -F'"' '/Apple Development/ { print $2; exit }')}
codesign --force --sign "${IDENTITY:--}" "$APP/Contents/MacOS/poros-cli"
codesign --force --sign "${IDENTITY:--}" "$APP"
codesign --verify --strict --deep "$APP"
ln -sfn Poros.app/Contents/MacOS/poros-cli build/poros
echo "Signed: ${IDENTITY:-ad-hoc}"

echo "OK: $APP"
