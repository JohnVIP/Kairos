#!/bin/zsh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [[ -n "${KAIROS_SPARKLE_TOOLS:-}" || -n "${KAIROS_RELEASE_NOTES:-}" ]]; then
  : "${KAIROS_SPARKLE_TOOLS:?Set the absolute path to the Sparkle bin directory}"
  : "${KAIROS_RELEASE_NOTES:?Set the absolute path to the bilingual release notes}"
fi

xcodegen generate

iconset="$root/build/Kairos.iconset"
vol_icns="$root/build/VolumeIcon.icns"
rm -rf "$iconset" "$vol_icns"
mkdir -p "$iconset"
cp "$root/Kairos/Assets.xcassets/AppIcon.appiconset"/icon_*.png "$iconset/"
iconutil -c icns "$iconset" -o "$vol_icns"
rm -rf "$iconset"

checksum_files=()
signing_identity="${KAIROS_CODE_SIGN_IDENTITY:--}"
notary_profile="${KAIROS_NOTARY_PROFILE:-}"
signing_settings=("CODE_SIGN_IDENTITY=$signing_identity")
if [[ "$signing_identity" == "-" ]]; then
  # Ad-hoc signatures carry no Team ID for hardened library validation.
  signing_settings+=("ENABLE_HARDENED_RUNTIME=NO" "DEVELOPMENT_TEAM=")
else
  team_id="${KAIROS_DEVELOPMENT_TEAM:-}"
  if [[ -z "$team_id" && "$signing_identity" =~ '\(([A-Z0-9]{10})\)' ]]; then
    team_id="${match[1]}"
  fi
  signing_settings+=("ENABLE_HARDENED_RUNTIME=YES" "OTHER_CODE_SIGN_FLAGS=--timestamp")
  if [[ -n "$team_id" ]]; then
    signing_settings+=("DEVELOPMENT_TEAM=$team_id")
  fi
fi

sign_release_app() {
  local app="$1"
  local sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
  if [[ -d "$sparkle" ]]; then
    for nested in \
      "$sparkle/XPCServices/Installer.xpc" \
      "$sparkle/XPCServices/Downloader.xpc" \
      "$sparkle/Updater.app" \
      "$sparkle/Autoupdate"; do
      if [[ -e "$nested" ]]; then
        codesign --force --options runtime --timestamp --preserve-metadata=entitlements \
          --sign "$signing_identity" "$nested"
      fi
    done
    codesign --force --options runtime --timestamp \
      --sign "$signing_identity" "$app/Contents/Frameworks/Sparkle.framework"
  fi
  codesign --force --options runtime --timestamp \
    --entitlements "$root/Kairos/Kairos.entitlements" \
    --sign "$signing_identity" "$app"
}

for arch in arm64 x86_64; do
  derived="$root/build/$arch"
  xcodebuild -scheme Kairos -configuration Release -derivedDataPath "$derived" ARCHS="$arch" ONLY_ACTIVE_ARCH=NO "${signing_settings[@]}"

  app="$derived/Build/Products/Release/Kairos.app"
  if [[ "$signing_identity" != "-" ]]; then
    sign_release_app "$app"
  fi
  codesign --verify --deep --strict "$app"
  version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
  zip_name="Kairos-${version}-macos-${arch}.zip"
  dmg_name="Kairos-${version}-macos-${arch}.dmg"
  zip_out="$root/build/$zip_name"
  dmg_rw="$root/build/Kairos-${version}-macos-${arch}-rw.dmg"
  dmg_out="$root/build/$dmg_name"
  stage="$root/build/dmg-stage-${arch}"
  mnt="$root/build/dmg-mnt-${arch}"

  rm -rf "$stage" "$mnt" "$zip_out" "$dmg_rw" "$dmg_out"
  ditto -c -k --keepParent "$app" "$zip_out"

  if [[ -n "$notary_profile" && "$signing_identity" != "-" ]]; then
    echo "Submitting $zip_name for Apple notarization..."
    xcrun notarytool submit "$zip_out" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    rm -f "$zip_out"
    ditto -c -k --keepParent "$app" "$zip_out"
    spctl -a -vvv -t exec "$app"
  fi

  mkdir -p "$stage" "$mnt"
  ditto -x -k "$zip_out" "$stage"
  packaged_app="$stage/Kairos.app"
  codesign --verify --deep --strict "$packaged_app"
  if /usr/bin/arch "-$arch" /usr/bin/true 2>/dev/null; then
    launch_check="$(/usr/bin/arch "-$arch" "$packaged_app/Contents/MacOS/Kairos" --verify-packaged-launch)"
    [[ "$launch_check" == "Kairos loader check passed" ]]
    echo "Packaged $arch launch check passed"
  else
    echo "Packaged $arch signature verified. This Mac cannot execute that architecture."
  fi
  ln -s /Applications "$stage/Applications"
  cp "$vol_icns" "$stage/.VolumeIcon.icns"

  hdiutil create -volname "Kairos ${version} (${arch})" -srcfolder "$stage" -fs HFS+ -ov -format UDRW "$dmg_rw"
  hdiutil attach "$dmg_rw" -mountpoint "$mnt" -nobrowse -readwrite
  SetFile -a C "$mnt"
  SetFile -a V "$mnt/.VolumeIcon.icns"
  hdiutil detach "$mnt"
  hdiutil convert "$dmg_rw" -format UDZO -imagekey zlib-level=9 -o "$dmg_out"
  rm -rf "$stage" "$mnt" "$dmg_rw"

  if [[ "$signing_identity" != "-" ]]; then
    codesign --force --timestamp --sign "$signing_identity" "$dmg_out"
  fi
  if [[ -n "$notary_profile" && "$signing_identity" != "-" ]]; then
    echo "Submitting $dmg_name for Apple notarization..."
    xcrun notarytool submit "$dmg_out" --keychain-profile "$notary_profile" --wait
    xcrun stapler staple "$dmg_out"
    xcrun stapler validate "$dmg_out"
    spctl -a -vvv -t open --context context:primary-signature "$dmg_out"
  fi

  checksum_files+=("$dmg_name" "$zip_name")
done

rm -f "$vol_icns"
if [[ -n "${KAIROS_SPARKLE_TOOLS:-}" ]]; then
  python3 scripts/sign-update-feeds.py --build "$root/build" \
    --sparkle-tools "$KAIROS_SPARKLE_TOOLS" --release-notes "$KAIROS_RELEASE_NOTES"
  checksum_files+=("appcast-arm64.xml" "appcast-x86_64.xml")
fi
(cd "$root/build" && shasum -a 256 "${checksum_files[@]}" > SHA256SUMS.txt)

for f in "${checksum_files[@]}"; do
  echo "$root/build/$f"
done
echo "$root/build/SHA256SUMS.txt"
