#!/bin/bash
# Builds the release app and packs it as build/Gantry-<version>-universal.zip,
# the file to attach to a GitHub release. The version is
# CFBundleShortVersionString in Resources/Info.plist and nowhere else.
#
# The archive is unpacked again and checked before its path is printed, so a
# zip that does not hold a working, signed copy of the app is never reported
# as ready. This script publishes nothing: no tag, no release, no upload.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

APP=build/Gantry.app
die() { echo "package.sh: $*" >&2; exit 1; }

./scripts/build-app.sh
./scripts/check-bundle.sh

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
[[ $version =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] ||
  die "CFBundleShortVersionString is '$version'; expected a version such as 1.0 or 1.2.3"

exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")
archs=$(lipo -archs "$APP/Contents/MacOS/$exe")
case $archs in
  *" "*) arch=universal ;;
  *) arch=$archs ;;
esac

ZIP=build/Gantry-$version-$arch.zip
rm -f "$ZIP"
# ditto keeps the bundle layout and the signature intact. Extended attributes
# are left out: the signature does not depend on any, and they would add
# AppleDouble "._" entries to the archive.
ditto -c -k --keepParent --norsrc --noextattr "$APP" "$ZIP"

# Verify what was packed, not what was built.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ditto -x -k "$ZIP" "$work"

entries=$(find "$work" -mindepth 1 -maxdepth 1)
[ "$entries" = "$work/Gantry.app" ] ||
  die "$ZIP should hold Gantry.app and nothing else at its top level"

# check-bundle.sh has just passed for build/Gantry.app. An unpacked copy with
# the same contents passes the same checks.
diff -r "$APP" "$work/Gantry.app" >/dev/null ||
  die "the app unpacked from $ZIP differs from $APP"
[ -x "$work/Gantry.app/Contents/MacOS/$exe" ] ||
  die "the executable unpacked from $ZIP is not executable"
codesign --verify --deep --strict "$work/Gantry.app" ||
  die "the app unpacked from $ZIP does not pass signature verification"

if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "package.sh: warning: the working tree has uncommitted changes" >&2
fi

sha=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
echo "Packaged $ZIP"
echo "Version  $version ($archs)"
echo "SHA-256  $sha"
