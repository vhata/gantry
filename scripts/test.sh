#!/bin/bash
# Runs the unit tests. With only the Command Line Tools installed (no Xcode),
# Swift Testing isn't on the default search path, so point at it explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
if [ -d "$F/Testing.framework" ] && ! xcodebuild -version >/dev/null 2>&1; then
  exec swift test -Xswiftc -F"$F" -Xlinker -F"$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$F/../usr/lib" "$@"
fi
exec swift test "$@"
