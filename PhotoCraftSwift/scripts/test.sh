#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/module-cache .build/pm-cache artifacts
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache"
swift_test=(swift test --build-system native --scratch-path /private/tmp/photocraft-swift-build
  --disable-sandbox --cache-path .build/pm-cache)
case ${1:-} in
  list|last) exec "${swift_test[@]}" "$@" ;;
esac
build_tests=true
for argument in "$@"; do
  case $argument in
    -h|-help|--help|--version|-l|--list-tests|--show-codecov-path|--show-code-coverage-path|--show-coverage-path|--disable-xctest)
      exec "${swift_test[@]}" "$@"
      ;;
    --skip-build) build_tests=false ;;
  esac
done

# Build with the same SwiftPM options and an empty selection. Install the
# principal class before the second invocation runs the caller's selection.
if $build_tests; then
  "${swift_test[@]}" "$@" --skip '.*'
fi
coverage_path=$("${swift_test[@]}" "$@" --show-codecov-path)
/bin/zsh scripts/configure-xctest.sh "${coverage_path:h:h}/PhotatoPackageTests.xctest"
exec "${swift_test[@]}" "$@" --skip-build
