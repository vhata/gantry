#!/bin/bash
# Verifies the things macOS needs before it will treat build/Switchyard.app as
# a browser. None of this is covered by the unit tests, and getting it wrong
# fails silently: the app just stops being offered as a default browser.
# Run scripts/build-app.sh first.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

EXPECTED_ID=net.vhata.switchyard
APP=build/Switchyard.app
PLIST=$APP/Contents/Info.plist
failed=0

fail() { echo "check-bundle.sh: $*" >&2; failed=1; }
read_plist() { /usr/libexec/PlistBuddy -c "Print $1" "$PLIST" 2>/dev/null; }

plutil -lint Resources/Info.plist >/dev/null || fail "Resources/Info.plist does not parse"
[ -d "$APP" ] || { fail "$APP is missing; run scripts/build-app.sh"; exit 1; }

id=$(read_plist :CFBundleIdentifier)
[ "$id" = "$EXPECTED_ID" ] || fail "bundle identifier is '$id', expected '$EXPECTED_ID'"

# The app falls back to a hard-coded identifier when it cannot read its own.
grep -q "\"$EXPECTED_ID\"" Sources/Switchyard/Browsers.swift ||
  fail "Sources/Switchyard/Browsers.swift does not mention $EXPECTED_ID"

schemes=$(read_plist :CFBundleURLTypes)
for scheme in http https; do
  grep -qx "[[:space:]]*$scheme" <<<"$schemes" || fail "URL scheme '$scheme' is not declared"
done

doctypes=$(read_plist :CFBundleDocumentTypes)
grep -q 'public.html' <<<"$doctypes" || fail "public.html document type is not declared"

exe=$(read_plist :CFBundleExecutable)
[ -x "$APP/Contents/MacOS/$exe" ] || fail "executable '$exe' is missing from the bundle"

icon=$(read_plist :CFBundleIconFile)
[ -f "$APP/Contents/Resources/$icon.icns" ] || fail "icon '$icon.icns' is missing from the bundle"

codesign --verify --strict "$APP" 2>/dev/null || fail "code signature does not verify"

[ "$failed" -eq 0 ] && echo "check-bundle.sh: bundle is valid"
exit "$failed"
