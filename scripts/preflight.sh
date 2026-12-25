#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

echo "== identities =="
security find-identity -v -p codesigning || true

echo "== generate =="
xcodegen generate

echo "== test =="
xcodebuild -scheme Kairos -configuration Debug -derivedDataPath build test

echo "== release build =="
xcodebuild -scheme Kairos -configuration Release -derivedDataPath build

app="$root/build/Build/Products/Release/Kairos.app"
echo "== bundle =="
test -d "$app"
test -f "$app/Contents/Resources/PrivacyInfo.xcprivacy"
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist"

echo "== signature =="
codesign -dv --verbose=2 "$app"
codesign -d --entitlements :- "$app"

echo "== sandbox entitlements =="
entitlements="$(codesign -d --entitlements :- "$app" 2>/dev/null)"
echo "$entitlements" | grep -q 'com.apple.security.app-sandbox'
echo "$entitlements" | grep -q 'com.apple.security.network.client'

echo "== notarization =="
if security find-identity -v -p codesigning | grep -q 'Developer ID Application'; then
  echo "Developer ID present; notarization still requires stored credentials."
else
  echo "NOT RUN: no Developer ID Application identity on this machine."
fi

echo "preflight finished"
