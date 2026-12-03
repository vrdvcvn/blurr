#!/bin/sh
# Builds Blurr.app. By default for this Mac, into build/.
#   UNIVERSAL=1   build for both Apple silicon and Intel
#   APP=path      where to put the app
set -e
cd "$(dirname "$0")/.."
. scripts/toolchain.sh
APP=${APP:-build/Blurr.app}
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN="$APP/Contents/MacOS/Blurr"
if [ -n "$UNIVERSAL" ]; then
  slices=""
  for arch in arm64 x86_64; do
    # A build folder of its own for each, or the two builds trip over each other.
    set -- -c release --triple "$arch-apple-macosx14.0" --scratch-path ".build/universal-$arch"
    swift build "$@"
    slices="$slices $(swift build "$@" --show-bin-path)/Blurr"
  done
  lipo -create $slices -output "$BIN"
else
  swift build -c release
  cp "$(swift build -c release --show-bin-path)/Blurr" "$BIN"
fi
# Drop local symbols, which record where on this computer the app was built.
strip -x "$BIN"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/MenuIcon.png Resources/MenuIcon@2x.png "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
