#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

xcodegen generate
xcodebuild -scheme Kairos -configuration Release -derivedDataPath build

app="$root/build/Build/Products/Release/Kairos.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
zip_out="$root/build/Kairos-${version}-macOS.zip"
dmg_out="$root/build/Kairos-${version}-macOS.dmg"
stage="$root/build/dmg-stage"

rm -rf "$stage" "$zip_out" "$dmg_out"
ditto -c -k --keepParent "$app" "$zip_out"

mkdir -p "$stage"
cp -R "$app" "$stage/Kairos.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "Kairos ${version}" -srcfolder "$stage" -ov -format UDZO "$dmg_out"
rm -rf "$stage"

(cd "$root/build" && shasum -a 256 "Kairos-${version}-macOS.dmg" "Kairos-${version}-macOS.zip" > SHA256SUMS.txt)

echo "$dmg_out"
echo "$zip_out"
echo "$root/build/SHA256SUMS.txt"
