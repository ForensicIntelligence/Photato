#!/bin/zsh
set -euo pipefail
project_root="$1"
destination="$2"
sources="$project_root/Sources/PhotoCraftImaging/Resources"

mkdir -p "$destination"
xcrun coremlcompiler compile "$sources/LandscapeSmall.mlpackage" "$destination"
cp "$sources/LandscapeSmall.provenance.json" "$sources/LICENSE-EoMT" "$sources/LICENSE-DINOv2" "$destination/"
