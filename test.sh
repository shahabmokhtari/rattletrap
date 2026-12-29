#!/bin/sh
# Runs the core tests and the app tests side by side.
cd "$(dirname "$0")"
mkdir -p build
(cd Packages/Workshop && swift test > ../../build/test-core.log 2>&1; echo $? > ../../build/test-core.exit) &
xcodebuild test -project PercussiveMaintenance.xcodeproj -scheme PercussiveMaintenance \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedTests SWIFT_OPTIMIZATION_LEVEL=-O > build/test-app.log 2>&1
APP=$?
wait
grep -hE 'recorded an issue|↳|error:|Test run with' build/test-core.log build/test-app.log | grep -v remoteObjectProxy | cut -c1-220 | sort -u | head -${1:-40}
[ "$APP" = 0 ] && [ "$(cat build/test-core.exit)" = 0 ] && echo "All tests passed." || { echo "Failures. Logs are in build/."; exit 1; }
