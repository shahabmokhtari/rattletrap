#!/bin/sh
# Usage: ./build.sh [Release|Debug|Harness]. Puts the app in build/<configuration>/.
set -e
cd "$(dirname "$0")"
CONFIG="${1:-Release}"
[ -d Rattletrap.xcodeproj ] || xcodegen generate
[ "$CONFIG" = Release ] && DEST="generic/platform=macOS" || DEST="platform=macOS,arch=$(uname -m)"
xcodebuild -project Rattletrap.xcodeproj -scheme Rattletrap -configuration "$CONFIG" \
  -destination "$DEST" -derivedDataPath build/DerivedData SYMROOT="$PWD/build" build
echo "build/$CONFIG/Rattletrap.app"
