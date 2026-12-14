#!/bin/bash
# Build and package a snapshot without touching the native app's working files.
set -euo pipefail
cd "$(dirname "$0")"
temp=$(mktemp -d)
temp=$(cd "$temp" && pwd -P)
trap 'if [[ -d "$temp/mount" ]] && mount | grep -Fq " on $temp/mount "; then hdiutil detach "$temp/mount" || exit 1; fi; rm -rf "$temp"' EXIT
cp -R Sources Resources Tests build.sh test.sh "$temp/"
(cd "$temp" && ./test.sh && ./build.sh)
mkdir "$temp/image"
app="$temp/image/MacTrack.app"
ditto "$temp/build/MacTrack.app" "$app"
codesign --verify --deep --strict "$app"
lipo -verify_arch arm64 "$app/Contents/MacOS/MacTrack"
ln -s /Applications "$temp/image/Applications"
hdiutil create -volname MacTrack -srcfolder "$temp/image" -format UDZO -fs HFS+ "$temp/MacTrack.dmg"
hdiutil verify "$temp/MacTrack.dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$temp/mount" "$temp/MacTrack.dmg"
codesign --verify --strict --deep "$temp/mount/MacTrack.app"
test "$(readlink "$temp/mount/Applications")" = /Applications
hdiutil detach "$temp/mount"
mv "$temp/MacTrack.dmg" website/
cd website
shasum -a 256 MacTrack.dmg > MacTrack.dmg.sha256
