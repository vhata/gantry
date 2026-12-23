#!/bin/bash
# Lints the shell scripts in scripts/. Extra arguments are passed to shellcheck.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "lint-scripts.sh: shellcheck is not installed (brew install shellcheck)" >&2
  exit 1
fi
shellcheck "$@" scripts/*.sh
