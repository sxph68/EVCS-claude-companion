#!/bin/bash
# Builds EVCS.app next to this script. Double-click EVCS.app afterwards to launch.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

rm -rf EVCS.app
mkdir -p EVCS.app/Contents/MacOS EVCS.app/Contents/Resources
cp .build/release/EVCS EVCS.app/Contents/MacOS/EVCS
cp Resources/Info.plist EVCS.app/Contents/Info.plist
codesign --force -s - EVCS.app

echo "Built EVCS.app — double-click to launch"
