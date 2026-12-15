#!/bin/bash
# Exercise production subtitle logic on macOS without the device-only media libraries.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/jellyold-subtitle-tests.XXXXXX")
trap 'rm -rf "$TEMP_DIR"' EXIT
export CLANG_MODULE_CACHE_PATH="$TEMP_DIR/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$TEMP_DIR/swift-cache"
swift test --package-path "$ROOT" --scratch-path "$TEMP_DIR/build"
