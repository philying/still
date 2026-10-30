#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFT_MODULECACHE_PATH="$PWD/.build/swift-cache"
if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
fi
swift_bin="$(xcrun --find swift)"
"$swift_bin" test --build-system native --disable-sandbox \
    --cache-path .swift-cache --config-path .swift-config --security-path .swift-security \
    --enable-code-coverage "$@"
python3 scripts/check_coverage.py
