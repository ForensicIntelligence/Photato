#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/module-cache .build/pm-cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache"
swift build --build-system native --scratch-path /private/tmp/photocraft-swift-build --disable-sandbox --cache-path .build/pm-cache -c release
swift build --build-system native --scratch-path /private/tmp/photocraft-swift-intel --disable-sandbox --cache-path .build/pm-cache --triple x86_64-apple-macosx14.0 -c release
stage_root=$(mktemp -d /private/tmp/photato-package.XXXXXX)
trap 'rm -rf "$stage_root"' EXIT
app="$stage_root/Photato.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$PWD/build"
lipo -create /private/tmp/photocraft-swift-build/release/Photato /private/tmp/photocraft-swift-intel/x86_64-apple-macosx/release/Photato -output "$app/Contents/MacOS/Photato"
strip "$app/Contents/MacOS/Photato"
cp scripts/Info.plist "$app/Contents/Info.plist"
cp LICENSE-MIT LICENSE-APACHE LICENSE-psd-tools NOTICE ATTRIBUTION.md Vendor/LocalDiffusion-Licenses.txt "$app/Contents/Resources/"
cp scripts/ProjectLinks.json "$app/Contents/Resources/ProjectLinks.json"
cp scripts/PrivacyInfo.xcprivacy "$app/Contents/Resources/PrivacyInfo.xcprivacy"
cp Assets/PhotatoSplashArtwork.jpg "$app/Contents/Resources/PhotatoSplashArtwork.jpg"
cp Assets/PhotatoTourArtwork.jpg "$app/Contents/Resources/PhotatoTourArtwork.jpg"
./scripts/copy-people-model.sh "$PWD" "$app/Contents/Resources"
./scripts/copy-sky-model.sh "$PWD" "$app/Contents/Resources"
./scripts/copy-landscape-model.sh "$PWD" "$app/Contents/Resources"
./scripts/copy-imaging-resources.sh /private/tmp/photocraft-swift-build/release "$app/Contents/Resources"
# Package the maintainer's original artwork at each macOS icon resolution.
iconset="$stage_root/Photato.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Assets/PhotatoIcon.png --out "$iconset/icon_${size}x${size}.png" > /dev/null
  retina_size=$((size * 2))
  if (( retina_size == 1024 )); then
    cp Assets/PhotatoIcon.png "$iconset/icon_${size}x${size}@2x.png"
  else
    sips -z "$retina_size" "$retina_size" Assets/PhotatoIcon.png --out "$iconset/icon_${size}x${size}@2x.png" > /dev/null
  fi
done
iconutil --convert icns --output "$app/Contents/Resources/Photato.icns" "$iconset"
find "$app" -exec /usr/bin/xattr -c {} + 2>/dev/null || true
# Auto-detect installed Apple Developer ID certificate (or SIGN_IDENTITY override); fall back to ad-hoc on CI.
SIGN_ID="${SIGN_IDENTITY:-}"
if [[ -z "$SIGN_ID" ]]; then
  SIGN_ID=$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application:/ {print $2; exit}' || true)
fi
if [[ -n "$SIGN_ID" ]]; then
  echo "Signing Photato.app with Developer ID: $SIGN_ID"
  codesign --force --deep --options runtime --entitlements scripts/Photato-Direct.entitlements --timestamp --sign "$SIGN_ID" "$app"
else
  echo "Signing Photato.app ad-hoc (no Developer ID identity configured)"
  codesign --force --deep --entitlements scripts/Photato-Direct.entitlements --sign - "$app"
fi
codesign --verify --deep --strict "$app"
ditto -c -k --noextattr --norsrc --keepParent "$app" "$PWD/build/Photato.zip"
dmg_stage="$stage_root/dmg"
mkdir -p "$dmg_stage"
cp -R "$app" "$dmg_stage/Photato.app"
ln -s /Applications "$dmg_stage/Applications"
hdiutil create -volname "Photato" -srcfolder "$dmg_stage" -ov -format UDZO "$PWD/build/Photato.dmg" >/dev/null
if [[ -n "$SIGN_ID" ]]; then
  codesign --force --timestamp --sign "$SIGN_ID" "$PWD/build/Photato.dmg"
  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "Notarizing Photato.dmg via notarytool profile $NOTARY_PROFILE..."
    xcrun notarytool submit "$PWD/build/Photato.dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$PWD/build/Photato.dmg"
    xcrun notarytool submit "$PWD/build/Photato.zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    ditto -c -k --noextattr --norsrc --keepParent "$app" "$PWD/build/Photato.zip"
  fi
fi
ditto --noextattr --norsrc "$app" "$PWD/build/Photato.app"
# Desktop's file provider can add FinderInfo immediately after the copy or clear.
# Keep the clean staged ZIP and bound retries; never report an unverified local app.
verified=false
for attempt in 1 2 3; do
  find "$PWD/build/Photato.app" -exec xattr -c {} + 2>/dev/null || true
  if codesign --verify --deep --strict "$PWD/build/Photato.app"; then
    verified=true
    break
  fi
  sleep 1
done
"$verified"
echo "$PWD/build/Photato.app"
