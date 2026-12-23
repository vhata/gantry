#!/bin/bash
# The gate to run before presenting a change: unit tests, then the release app
# bundle. Stops at the first failure and names it. CI runs this same script.
set -uo pipefail
cd "$(dirname "$0")/.."

step() {
  local name=$1; shift
  echo "== $name"
  if ! "$@"; then
    echo "check.sh: $name failed" >&2
    exit 1
  fi
}

step "tests" ./scripts/test.sh
step "app bundle" ./scripts/build-app.sh
echo "check.sh: all checks passed"
