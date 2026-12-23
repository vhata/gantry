#!/bin/bash
# Runs the unit tests. Extra arguments are passed to `swift test`.
# Fails if no tests ran: an empty suite has verified nothing.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

# With only the Command Line Tools installed (no Xcode), Swift Testing isn't on
# the default search path, so point at it explicitly.
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
run_tests() {
  if [ -d "$F/Testing.framework" ] && ! xcodebuild -version >/dev/null 2>&1; then
    swift test -Xswiftc -F"$F" -Xlinker -F"$F" \
      -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$F/../usr/lib" "$@"
  else
    swift test "$@"
  fi
}

out=$(mktemp)
trap 'rm -f "$out"' EXIT
run_tests "$@" 2>&1 | tee "$out"
status=${PIPESTATUS[0]}
if [ "$status" -eq 0 ] && ! grep -Eq 'Test run with [1-9][0-9]* tests? ' "$out"; then
  echo "test.sh: no tests ran" >&2
  exit 1
fi
exit "$status"
