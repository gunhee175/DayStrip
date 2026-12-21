#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != "Darwin" ]]; then echo "This builder requires macOS."; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required. Complete the installer, then run this file again."
  xcode-select --install
  exit 1
fi
APP="$PWD/DayStrip.app"
if [[ -e "$APP" ]]; then
  echo "Existing DayStrip.app found; rename or move it before rebuilding."
  exit 1
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/DayStrip.app/Contents/MacOS" "$TMP/DayStrip.app/Contents/Resources"
cp Info.plist "$TMP/DayStrip.app/Contents/Info.plist"
cp assets/AppIcon.icns "$TMP/DayStrip.app/Contents/Resources/AppIcon.icns"
echo "Building DayStrip..."
# -target must be explicit: without it the minimum macOS may follow the SDK/toolchain
# instead of 12.0, and the app then fails to launch (error -10825).
xcrun swiftc -swift-version 5 -O -target arm64-apple-macosx12.0 DayStrip.swift \
  -o "$TMP/DayStrip.app/Contents/MacOS/DayStrip" -framework AppKit -framework EventKit
codesign --force --sign - "$TMP/DayStrip.app"
codesign --verify "$TMP/DayStrip.app"
mv "$TMP/DayStrip.app" "$APP"
echo "Built: $APP"
if [[ "${1:-}" != "--no-open" ]]; then open "$APP"; fi
