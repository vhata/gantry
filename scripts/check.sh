#!/bin/bash
# The gate to run before presenting a change. Stops at the first failure and
# names it. CI runs this same script.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

step() {
  local name=$1; shift
  echo "== $name"
  if ! "$@"; then
    echo "check.sh: $name failed" >&2
    exit 1
  fi
}

step "shell scripts" ./scripts/lint-scripts.sh
step "formatting" ./scripts/format.sh --check
step "compiler warnings" swift build -Xswiftc -warnings-as-errors
step "tests" ./scripts/test.sh
step "app bundle" ./scripts/build-app.sh
step "bundle contents" ./scripts/check-bundle.sh
echo "check.sh: all checks passed"
