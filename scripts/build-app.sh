#!/bin/bash
# Builds build/Gantry.app.  `scripts/build-app.sh install` also installs it in
# /Applications and launches it (see scripts/install-app.sh).
# With GANTRY_WARNINGS_AS_ERRORS=1 a compiler warning fails the release build;
# scripts/check.sh sets it, a plain build or install does not.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

APP=build/Gantry.app
flags=()
if [ "${GANTRY_WARNINGS_AS_ERRORS:-}" = 1 ]; then
  flags=(-Xswiftc -warnings-as-errors)
fi
swift build -c release ${flags[@]+"${flags[@]}"}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Gantry "$APP/Contents/MacOS/Gantry"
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
  exec ./scripts/install-app.sh "$APP"
fi
