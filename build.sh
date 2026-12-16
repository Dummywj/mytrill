#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild -project mytrill.xcodeproj -scheme mytrill -configuration Release \
  -derivedDataPath "$PWD/build" -destination 'platform=macOS' build
codesign --verify --strict build/Build/Products/Release/mytrill.app
echo "$PWD/build/Build/Products/Release/mytrill.app"
