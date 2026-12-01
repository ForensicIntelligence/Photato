#!/bin/zsh
set -euo pipefail

# Xcode grants writes to each declared output path. Prepare model bundles
# in its writable temporary directory, then move each complete bundle.
scratch=$(mktemp -d "$TEMP_DIR/Photato-model.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
export TMPDIR="$scratch/"
prepared="$scratch/prepared"
mkdir -p "$prepared"
"$SRCROOT/scripts/$1" "$SRCROOT" "$prepared"

for (( index = 0; index < SCRIPT_OUTPUT_FILE_COUNT; index++ )); do
  variable="SCRIPT_OUTPUT_FILE_$index"
  destination="${(P)variable}"
  source="$prepared/${destination:t}"
  previous="$scratch/previous-$index"
  if [[ -d "$destination" && ! -L "$destination" ]]; then
    mv -- "$destination" "$previous"
  fi
  if [[ -e "$source" ]]; then
    if ! mv -fh -- "$source" "$destination"; then
      if [[ -d "$previous" ]]; then
        mv -- "$previous" "$destination"
      fi
      exit 1
    fi
  else
    # An optional model may have been removed since the previous build.
    rm -f -- "$destination"
  fi
done
