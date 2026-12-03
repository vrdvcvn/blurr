#!/bin/sh
set -e
cd "$(dirname "$0")/.."
swift build -c release
APP=build/Blurr.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/Blurr" "$APP/Contents/MacOS/Blurr"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
