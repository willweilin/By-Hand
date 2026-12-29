#!/bin/bash
# Optional iOS-only test. Start an iOS 17+ simulator first.
set -euo pipefail
tests="$(cd "$(dirname "$0")" && pwd -P)"
cd "$tests/.."
if [ ! -d "By Hand.xcodeproj" ]; then cd ..; fi
out="$(mktemp -d)"
trap 'rm -f "$out/ink"; rmdir "$out" 2>/dev/null || true' EXIT
xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 5 \
    -target "$(uname -m)-apple-ios17.0-simulator" \
    "By Hand/ByHandKit/"*.swift "$tests/InkChecks.swift" -o "$out/ink"
xcrun simctl spawn booted "$out/ink"
