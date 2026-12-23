#!/bin/bash
# Formats the Swift sources in place with swift-format (bundled with the Swift
# toolchain; configuration in .swift-format).
#   scripts/format.sh          rewrite files
#   scripts/format.sh --check  change nothing; fail if anything is misformatted
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

PATHS=(Package.swift Sources Tests scripts/make-icon.swift scripts/ui-probe.swift)

if [ "${1:-}" = "--check" ]; then
  if ! swift format lint --strict --recursive "${PATHS[@]}"; then
    echo "format.sh: run scripts/format.sh to fix formatting" >&2
    exit 1
  fi
else
  swift format format --in-place --recursive "${PATHS[@]}"
fi
