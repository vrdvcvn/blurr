#!/bin/sh
# Builds the downloadable disk image: build/release/Blurr-<version>.dmg
set -e
cd "$(dirname "$0")/.."
. scripts/toolchain.sh
OUT=build/release
rm -rf "$OUT"
mkdir -p "$OUT/dmg"
APP="$OUT/dmg/Blurr.app"
UNIVERSAL=1 APP="$APP" ./scripts/build-app.sh
for arch in arm64 x86_64; do
  lipo "$APP/Contents/MacOS/Blurr" -verify_arch "$arch" || { echo "missing $arch" >&2; exit 1; }
done
codesign --verify --strict "$APP"
ln -s /Applications "$OUT/dmg/Applications"
cp Resources/How-to-open.txt "$OUT/dmg/How to open.txt"
VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
hdiutil create -quiet -volname Blurr -srcfolder "$OUT/dmg" -fs HFS+ -format UDZO "$OUT/Blurr-$VERSION.dmg"
echo "Made $OUT/Blurr-$VERSION.dmg"
