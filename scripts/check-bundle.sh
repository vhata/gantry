#!/bin/bash
# Verifies the things macOS needs before it will treat build/Gantry.app as
# a browser. None of this is covered by the unit tests, and getting it wrong
# fails silently: the app just stops being offered as a default browser.
# Run scripts/build-app.sh first.
#   scripts/check-bundle.sh [path/to/Gantry.app]    default: build/Gantry.app
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

EXPECTED_ID=net.vhata.gantry
APP=${1:-build/Gantry.app}
PLIST=$APP/Contents/Info.plist
failed=0

fail() { echo "check-bundle.sh: $*" >&2; failed=1; }
read_plist() { /usr/libexec/PlistBuddy -c "Print $1" "$PLIST" 2>/dev/null; }

plutil -lint Resources/Info.plist >/dev/null || fail "Resources/Info.plist does not parse"
[ -d "$APP" ] || { fail "$APP is missing; run scripts/build-app.sh"; exit 1; }

id=$(read_plist :CFBundleIdentifier)
[ "$id" = "$EXPECTED_ID" ] || fail "bundle identifier is '$id', expected '$EXPECTED_ID'"

# The app falls back to a hard-coded identifier when it cannot read its own.
grep -q "\"$EXPECTED_ID\"" Sources/Gantry/Browsers.swift ||
  fail "Sources/Gantry/Browsers.swift does not mention $EXPECTED_ID"

schemes=$(read_plist :CFBundleURLTypes)
for scheme in http https; do
  grep -qx "[[:space:]]*$scheme" <<<"$schemes" || fail "URL scheme '$scheme' is not declared"
done

doctypes=$(read_plist :CFBundleDocumentTypes)
grep -q 'public.html' <<<"$doctypes" || fail "public.html document type is not declared"

# The entry that declares public.html must do so as a viewer, which is the
# role macOS expects of a browser.
html_role=
i=0
while types=$(read_plist ":CFBundleDocumentTypes:$i:LSItemContentTypes"); do
  if grep -qx '[[:space:]]*public.html' <<<"$types"; then
    html_role=$(read_plist ":CFBundleDocumentTypes:$i:CFBundleTypeRole")
    break
  fi
  i=$((i + 1))
done
[ "$html_role" = Viewer ] || fail "public.html document role is '$html_role', expected 'Viewer'"

# Without this the app gets a Dock icon and a menu bar of its own, and takes
# focus from the app the link was clicked in.
agent=$(read_plist :LSUIElement)
[ "$agent" = true ] || fail "LSUIElement is '$agent', expected 'true'"

exe=$(read_plist :CFBundleExecutable)
[ -x "$APP/Contents/MacOS/$exe" ] || fail "executable '$exe' is missing from the bundle"

# The app is published as one download for every Mac, so the executable has to
# hold a slice for Apple silicon and one for Intel, and each slice has to start
# on the oldest macOS the Info.plist promises.
min_os=$(read_plist :LSMinimumSystemVersion)
for arch in arm64 x86_64; do
  if ! lipo "$APP/Contents/MacOS/$exe" -verify_arch "$arch" 2>/dev/null; then
    fail "executable '$exe' has no $arch slice (it holds: $(lipo -archs "$APP/Contents/MacOS/$exe" 2>/dev/null))"
    continue
  fi
  slice_os=$(otool -arch "$arch" -l "$APP/Contents/MacOS/$exe" |
    awk '/LC_BUILD_VERSION/ { found = 1 } found && $1 == "minos" { print $2; exit }')
  [ "$slice_os" = "$min_os" ] ||
    fail "the $arch slice needs macOS '$slice_os', but LSMinimumSystemVersion is '$min_os'"
done

icon=$(read_plist :CFBundleIconFile)
[ -f "$APP/Contents/Resources/$icon.icns" ] || fail "icon '$icon.icns' is missing from the bundle"

codesign --verify --strict "$APP" 2>/dev/null || fail "code signature does not verify"

[ "$failed" -eq 0 ] && echo "check-bundle.sh: bundle is valid"
exit "$failed"
