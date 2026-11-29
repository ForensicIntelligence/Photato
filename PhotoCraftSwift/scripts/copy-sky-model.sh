#!/bin/zsh
set -euo pipefail
project_root="$1"
destination="$2"
sources="$project_root/Sources/PhotoCraftImaging/Resources"

mkdir -p "$destination"
xcrun coremlcompiler compile "$sources/SkySegSmall.mlpackage" "$destination"
cp "$sources/SkySegSmall.provenance.json" "$sources/LICENSE-SkySeg" "$destination/"
