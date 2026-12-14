#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:?usage: build-probe.sh <output-dir> [entitlements.plist]}"
ENTITLEMENTS="${2:-}"

mkdir -p "$OUT/Probe.app/Contents/MacOS" "$OUT/Probe.app/Contents/Resources"
swiftc -O "$ROOT/probe.swift" -o "$OUT/Probe.app/Contents/MacOS/AuthorityProbe" -framework AppKit -framework CryptoKit
cp "$ROOT/Info.plist" "$OUT/Probe.app/Contents/Info.plist"
if [[ -n "$ENTITLEMENTS" ]]; then
  codesign --force --sign - --entitlements "$ENTITLEMENTS" "$OUT/Probe.app"
else
  codesign --force --sign - "$OUT/Probe.app"
fi

swiftc -O "$ROOT/launcher.swift" -o "$OUT/launcher" -framework AppKit
swiftc -O "$ROOT/access-check.swift" -o "$OUT/access-check"
