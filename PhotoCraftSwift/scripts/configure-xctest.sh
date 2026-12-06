#!/bin/zsh
set -euo pipefail

if [[ $# != 1 ]]; then
  print -u2 "Usage: $0 <PhotatoPackageTests.xctest>"
  exit 64
fi

bundle=${1:A}
contents="$bundle/Contents"
plist="$contents/Info.plist"
if [[ ! -f "$contents/MacOS/PhotatoPackageTests" ]]; then
  print -u2 "Photato XCTest executable not found in $bundle"
  exit 66
fi

if [[ -f "$plist" ]] &&
  [[ "$(plutil -extract NSPrincipalClass raw "$plist" 2>/dev/null || true)" == PhotatoTestBootstrap ]]; then
  exit 0
fi

temporary=$(mktemp "$contents/.Info.plist.XXXXXX")
trap 'rm -f "$temporary"' EXIT
if [[ -f "$plist" ]]; then
  cp "$plist" "$temporary"
else
  plutil -create xml1 "$temporary"
  plutil -insert CFBundlePackageType -string BNDL "$temporary"
  plutil -insert CFBundleExecutable -string PhotatoPackageTests "$temporary"
  plutil -insert CFBundleIdentifier -string ca.forensicintelligence.photato.tests "$temporary"
fi
plutil -replace NSPrincipalClass -string PhotatoTestBootstrap "$temporary"
mv -f "$temporary" "$plist"
