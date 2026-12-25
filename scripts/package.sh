#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

xcodegen generate
xcodebuild -scheme Kairos -configuration Release -derivedDataPath build

app="$root/build/Build/Products/Release/Kairos.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
out="$root/build/Kairos-${version}.zip"
rm -f "$out"
ditto -c -k --keepParent "$app" "$out"
echo "$out"
