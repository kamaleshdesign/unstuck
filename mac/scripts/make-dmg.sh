#!/bin/bash
# Packs the app that build.sh made into dist/Unstuck.dmg, for GitHub Releases.
# Run scripts/build.sh first.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=".build/Unstuck.app"
[ -d "$APP" ] || { echo "No $APP. Run scripts/build.sh first."; exit 1; }
codesign --verify --strict "$APP"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Unstuck.app"
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
hdiutil create -volname Unstuck -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov -quiet dist/Unstuck.dmg
hdiutil verify -quiet dist/Unstuck.dmg
echo "Made $PWD/dist/Unstuck.dmg"
