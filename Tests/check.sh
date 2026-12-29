#!/bin/bash
set -euo pipefail
tests="$(cd "$(dirname "$0")" && pwd -P)"
cd "$tests/.."
if [ ! -d "By Hand.xcodeproj" ]; then cd ..; fi
out="$(mktemp -d)"
kit="By Hand/ByHandKit"
xcrun swiftc "$kit/Scrapbook.swift" "$kit/DeskLayout.swift" "$kit/Seam.swift" "$kit/FirstBook.swift" "$kit/BookExport.swift" "$tests/main.swift" -o "$out/check"
"$out/check" "$out" "$kit/Resources.xcassets"
unzip -t "$out/Sample.epub"
xcodebuild -project "By Hand.xcodeproj" -scheme "By Hand" -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath "$out/Build" CODE_SIGNING_ALLOWED=NO build
