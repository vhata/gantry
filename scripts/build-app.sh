#!/bin/bash
# Builds build/Gantry.app as a universal app: one executable holding an arm64
# (Apple silicon) and an x86_64 (Intel) slice, whichever Mac it is built on.
# `scripts/build-app.sh install` also installs it in /Applications and launches
# it (see scripts/install-app.sh).
# With GANTRY_WARNINGS_AS_ERRORS=1 a compiler warning fails the release build;
# scripts/check.sh sets it, a plain build or install does not.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

APP=build/Gantry.app
# Each architecture is built on its own and the two executables are joined
# with lipo. `swift build --arch arm64 --arch x86_64` would do both in one go,
# but it hands the work to xcbuild, which ships with Xcode and not with the
# Command Line Tools.
flags=()
if [ "${GANTRY_WARNINGS_AS_ERRORS:-}" = 1 ]; then
  flags=(-Xswiftc -warnings-as-errors)
fi
slices=()
for arch in arm64 x86_64; do
  # Swift Build uses the same Products/Release path for both architectures.
  # Keep the first executable intact while the second one builds.
  build=(swift build -c release --arch "$arch" --scratch-path ".build/$arch")
  "${build[@]}" ${flags[@]+"${flags[@]}"}
  slices+=("$("${build[@]}" --show-bin-path)/Gantry")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${slices[@]}" -output "$APP/Contents/MacOS/Gantry"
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
