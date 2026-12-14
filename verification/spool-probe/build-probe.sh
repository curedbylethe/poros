#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:?usage: build-probe.sh <output-dir>}"

mkdir -p "$OUT/SpoolProbe.app/Contents/MacOS" "$OUT/SpoolProbe.app/Contents/Resources"
cp "$ROOT/Info.plist" "$OUT/SpoolProbe.app/Contents/Info.plist"

swiftc -O "$ROOT/SpoolCommon.swift" "$ROOT/SpoolGUI.swift" \
  -o "$OUT/SpoolProbe.app/Contents/MacOS/SpoolProbeGUI" \
  -framework AppKit -framework CryptoKit -framework QuartzCore

codesign --force --sign - "$OUT/SpoolProbe.app"

swiftc -O "$ROOT/SpoolCommon.swift" "$ROOT/SpoolCLI.swift" \
  -o "$OUT/spool-cli" \
  -framework AppKit -framework CryptoKit

codesign --force --sign - "$OUT/spool-cli"

echo "OK: $OUT/SpoolProbe.app and $OUT/spool-cli"
