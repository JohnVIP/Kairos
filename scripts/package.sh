#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

xcodegen generate

checksum_files=()

for arch in arm64 x86_64; do
  derived="$root/build/$arch"
  xcodebuild -scheme Kairos -configuration Release -derivedDataPath "$derived" ARCHS="$arch" ONLY_ACTIVE_ARCH=NO

  app="$derived/Build/Products/Release/Kairos.app"
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
  zip_name="Kairos-${version}-macos-${arch}.zip"
  dmg_name="Kairos-${version}-macos-${arch}.dmg"
  zip_out="$root/build/$zip_name"
  dmg_out="$root/build/$dmg_name"
  stage="$root/build/dmg-stage-${arch}"

  rm -rf "$stage" "$zip_out" "$dmg_out"
  ditto -c -k --keepParent "$app" "$zip_out"

  mkdir -p "$stage"
  cp -R "$app" "$stage/Kairos.app"
  ln -s /Applications "$stage/Applications"
  hdiutil create -volname "Kairos ${version} (${arch})" -srcfolder "$stage" -ov -format UDZO "$dmg_out"
  rm -rf "$stage"

  checksum_files+=("$dmg_name" "$zip_name")
done

(cd "$root/build" && shasum -a 256 "${checksum_files[@]}" > SHA256SUMS.txt)

for f in "${checksum_files[@]}"; do
  echo "$root/build/$f"
done
echo "$root/build/SHA256SUMS.txt"
