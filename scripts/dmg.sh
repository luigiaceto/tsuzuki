#!/bin/sh
# Builds build/Tsuzuki.dmg: the app plus an Applications link to drag it onto.
set -eu
cd "$(dirname "$0")/.."
./scripts/bundle.sh
STAGE=build/dmg
rm -rf "$STAGE" build/Tsuzuki.dmg
mkdir -p "$STAGE"
cp -R build/Tsuzuki.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Tsuzuki -srcfolder "$STAGE" -ov -format UDZO build/Tsuzuki.dmg > /dev/null
rm -rf "$STAGE"
echo "Built build/Tsuzuki.dmg"
