#!/bin/sh
set -e
cd "$(dirname "$0")/.."
. scripts/toolchain.sh
if [ "${DEVELOPER_DIR:-$(xcode-select -p)}" != "$CLT" ]; then
  exec swift test "$@"
fi
# The Command Line Tools need to be told where Swift Testing is.
F=$CLT/Library/Developer/Frameworks
L=$CLT/Library/Developer/usr/lib
exec swift test --disable-xctest --enable-swift-testing \
  -Xswiftc -F -Xswiftc "$F" -Xlinker -F -Xlinker "$F" \
  -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
