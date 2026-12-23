#!/bin/bash
# Regenerates the README screenshots in docs/images from build/Gantry.app.
#
# It runs the build against scratch settings loaded from docs/demo-config.json, so the pictures
# never show anyone's real rules. Windows appear on screen for a few seconds. The shell needs
# Screen Recording and Accessibility permission (System Settings > Privacy & Security).
# Run scripts/build-app.sh first.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

APP=build/Gantry.app
OUT=docs/images
LINK="https://github.com/apple/swift"

[ -x "$APP/Contents/MacOS/Gantry" ] || { echo "screenshots.sh: $APP is missing; run scripts/build-app.sh" >&2; exit 1; }

work=$(mktemp -d)
pid=
cleanup() {
  [ -n "$pid" ] && kill "$pid" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

fail() { echo "screenshots.sh: $*" >&2; exit 1; }
window() { swift scripts/ui-probe.swift windows "$pid" | awk -v layer="$1" '$2 == layer { print $1; exit }'; }
events() { osascript -e "tell application \"System Events\" to $1" >/dev/null; }

# An empty settings directory makes this a first run, which opens the Settings window.
GANTRY_CONFIG_DIR="$work" "$APP/Contents/MacOS/Gantry" >/dev/null 2>&1 &
pid=$!
sleep 3
cp docs/demo-config.json "$work/config.json" # picked up by the running app
sleep 2

settings=$(window 0)
[ -n "$settings" ] || fail "the Settings window did not appear"
events "tell (first process whose unix id is $pid) to set frontmost to true" || fail "Accessibility permission is missing"
events "tell (first process whose unix id is $pid) to click radio button 2 of tab group 1 of group 1 of window 1"
sleep 1
mkdir -p "$OUT"
screencapture -x -o -l "$settings" "$OUT/rules.png" || fail "Screen Recording permission is missing"

swift scripts/ui-probe.swift send "$pid" "$LINK" || fail "could not deliver a link to the app"
sleep 1
picker=$(window 101)
[ -n "$picker" ] || fail "the picker did not appear"
screencapture -x -o -l "$picker" "$OUT/picker.png" || fail "could not capture the picker"
events "key code 53" # escape closes the picker

echo "screenshots.sh: wrote $OUT/rules.png and $OUT/picker.png"
