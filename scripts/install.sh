#!/bin/sh
# Builds Blurr and copies it to ~/Applications.
set -e
cd "$(dirname "$0")/.."
./scripts/build-app.sh
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Blurr.app"
cp -R build/Blurr.app "$HOME/Applications/Blurr.app"
echo "Installed to $HOME/Applications/Blurr.app"
