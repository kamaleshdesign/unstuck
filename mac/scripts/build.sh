#!/bin/bash
# Builds Unstuck.app, signs it with "Unstuck Dev" and installs it to /Applications.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$MAC_DIR"

NAME="Unstuck Dev"
ID="$(security find-identity -p codesigning | awk -v n="\"$NAME\"" 'index($0, n) { print $2; exit }')"
[ -n "$ID" ] || { echo "No \"$NAME\" certificate. Run scripts/make-cert.sh first."; exit 1; }

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Unstuck"

APP="$MAC_DIR/.build/Unstuck.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Unstuck"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp resolve/bridge.py "$APP/Contents/Resources/bridge.py"
command -v node >/dev/null && node scripts/plugin.mjs 2>/dev/null
# Only after scripts/tinyasr.sh.
if [ -d vendor/tinyasr/models ]; then
  cp -R vendor/tinyasr/models "$APP/Contents/Resources/tinyasr"
  echo "TinyASR (https://github.com/dkaraush/tinyasr), Apache 2.0, see LICENSE. Its model was trained on the YODAS dataset, CC BY 3.0." > "$APP/Contents/Resources/tinyasr/NOTICE"
fi
mkdir -p "$APP/Contents/Resources/figma-plugin"
cp figma-plugin/manifest.json figma-plugin/code.js figma-plugin/ui.html "$APP/Contents/Resources/figma-plugin/"

ICON="$MAC_DIR/.build/Unstuck.iconset"
rm -rf "$ICON" && mkdir -p "$ICON"
for s in 16 32 128 256 512; do
  sips -z $s $s ../public/icon.png --out "$ICON/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) ../public/icon.png --out "$ICON/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICON" -o "$APP/Contents/Resources/Unstuck.icns"

codesign --force --sign "$ID" "$APP"
codesign --verify --strict "$APP"

# Replace the installed copy, quitting it first if it is running.
pkill -x Unstuck 2>/dev/null && sleep 1 || true
rm -rf /Applications/Unstuck.app
ditto "$APP" /Applications/Unstuck.app
echo "Installed /Applications/Unstuck.app"
