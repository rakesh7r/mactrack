#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/MacTrack.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/MacTrack.iconset
export MACOSX_DEPLOYMENT_TARGET=14.0
swiftc -O -swift-version 5 Sources/*.swift -o "$app/Contents/MacOS/MacTrack"
swift Resources/Icon.swift build/MacTrack.iconset
iconutil -c icns build/MacTrack.iconset -o "$app/Contents/Resources/MacTrack.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
