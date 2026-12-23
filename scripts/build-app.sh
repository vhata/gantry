#!/bin/bash
# Builds build/Switchyard.app.  `scripts/build-app.sh install` also copies it to
# /Applications (replacing any previous copy) and launches it.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

APP=build/Switchyard.app
swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Switchyard "$APP/Contents/MacOS/Switchyard"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# The icon is drawn by a script; regenerate only when the script changes.
if [ ! -f build/AppIcon.icns ] || [ scripts/make-icon.swift -nt build/AppIcon.icns ]; then
  swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "install" ]; then
  DEST=/Applications/Switchyard.app
  pkill -x Switchyard 2>/dev/null || true
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "Installed and launched $DEST"
fi
