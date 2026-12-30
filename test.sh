#!/bin/sh
# Runs the core tests and the app tests side by side.
cd "$(dirname "$0")"
mkdir -p build
(cd Packages/Workshop && swift test > ../../build/test-core.log 2>&1; echo $? > ../../build/test-core.exit) &
xcodebuild test -project PercussiveMaintenance.xcodeproj -scheme PercussiveMaintenance \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedTests SWIFT_OPTIMIZATION_LEVEL=-O > build/test-app.log 2>&1
APP=$?
wait
# What macOS itself logs carries a date; what matters here does not, unless the two were written at once.
cat build/test-core.log build/test-app.log | sed -E 's/^20[0-9]{2}-[0-9: .-]+(.*Test run with)/\1/' | grep -aE 'recorded an issue|↳|error:|Test run with' | grep -vE '^20[0-9]{2}-|↳ (Target Platform|Testing Library)' | cut -c1-220 | sort -u | head -${1:-40}
# A run that found no tests proves nothing.
grep -aqE 'Test run with [1-9][0-9]* tests' build/test-app.log || APP=1
[ "$APP" = 0 ] && [ "$(cat build/test-core.exit)" = 0 ] && echo "All tests passed." || { echo "Failures. Logs are in build/."; exit 1; }
