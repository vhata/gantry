#!/bin/bash
# Runs the unit tests with compiler warnings in test code treated as errors.
# Extra arguments are passed to `swift test`.
#
# Fails if no tests ran: an empty suite has verified nothing. A full run (no
# arguments) must also reach the count in scripts/minimum-test-count, so that
# losing a file of tests does not pass unnoticed. Raise that number when tests
# are added; lower it only in a change that says why tests went away.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

FLOOR_FILE=scripts/minimum-test-count

# With only the Command Line Tools installed (no Xcode), Swift Testing isn't on
# the default search path, so point at it explicitly.
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
run_tests() {
  if [ -d "$F/Testing.framework" ] && ! xcodebuild -version >/dev/null 2>&1; then
    swift test -Xswiftc -warnings-as-errors -Xswiftc -F"$F" -Xlinker -F"$F" \
      -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$F/../usr/lib" "$@"
  else
    swift test -Xswiftc -warnings-as-errors "$@"
  fi
}

out=$(mktemp)
trap 'rm -f "$out"' EXIT
run_tests "$@" 2>&1 | tee "$out"
status=${PIPESTATUS[0]}
[ "$status" -eq 0 ] || exit "$status"

count=$(sed -nE 's/.*Test run with ([0-9]+) tests? .*/\1/p' "$out" | tail -1)
if [ "${count:-0}" -eq 0 ]; then
  echo "test.sh: no tests ran" >&2
  exit 1
fi

# A filtered run is expected to be short, so the floor applies to full runs.
if [ "$#" -eq 0 ]; then
  floor=$(tr -d '[:space:]' <"$FLOOR_FILE")
  if ! [[ "$floor" =~ ^[1-9][0-9]*$ ]]; then
    echo "test.sh: $FLOOR_FILE does not hold a positive number" >&2
    exit 1
  fi
  if [ "$count" -lt "$floor" ]; then
    echo "test.sh: $count tests ran, but $FLOOR_FILE expects at least $floor" >&2
    exit 1
  fi
  if [ "$count" -gt "$floor" ]; then
    echo "test.sh: $count tests ran; raise $FLOOR_FILE from $floor to $count"
  fi
fi
exit 0
