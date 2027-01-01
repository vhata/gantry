#!/bin/bash
# Run without arguments on macOS before committing. Linux CI uses --portable.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != --portable ]; }; then
  echo "usage: $0 [--portable]" >&2
  exit 2
fi

step() {
  local name=$1; shift
  echo "== $name"
  if ! "$@"; then
    echo "check.sh: $name failed" >&2
    exit 1
  fi
}

step "shell scripts" ./scripts/lint-scripts.sh
step "logging calls" ./scripts/check-logging.sh
step "formatting" ./scripts/format.sh --check
if [ "${1:-}" = --portable ]; then
  step "core compiler warnings" swift build --target GantryCore -Xswiftc -warnings-as-errors
  echo "check.sh: portable checks passed"
  exit 0
fi

# Building the whole package also compiles GantryCore.
step "compiler warnings" swift build -Xswiftc -warnings-as-errors
step "tests" ./scripts/test.sh
step "install script" ./scripts/test-install.sh
step "app bundle" env GANTRY_WARNINGS_AS_ERRORS=1 ./scripts/build-app.sh
step "bundle contents" ./scripts/check-bundle.sh
echo "check.sh: all checks passed"
