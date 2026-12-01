#!/bin/zsh
set -euo pipefail

# Generate intermediate files under Xcode's writable temporary directory.
scratch=$(mktemp -d "$TEMP_DIR/Photato-icon.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
export TMPDIR="$scratch/"
iconset="$scratch/Photato.iconset"
mkdir -p "$iconset"
source="$SRCROOT/Assets/PhotatoIcon.png"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$source" --out "$iconset/icon_${size}x${size}.png" > /dev/null
  retina_size=$((size * 2))
  if (( retina_size == 1024 )); then
    cp "$source" "$iconset/icon_${size}x${size}@2x.png"
  else
    sips -z "$retina_size" "$retina_size" "$source" \
      --out "$iconset/icon_${size}x${size}@2x.png" > /dev/null
  fi
done
iconutil --convert icns --output "$scratch/Photato.icns" "$iconset"
cp "$scratch/Photato.icns" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Photato.icns"
