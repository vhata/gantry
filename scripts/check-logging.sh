#!/bin/bash
# Fails if anything under Sources/ calls NSLog. The unified log records NSLog
# lines as <private>, so nobody can read them later. Use `log` in the app
# (Sources/Gantry/Log.swift) or `CoreLog.write` in GantryCore instead.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

found=$(grep -rnE --include='*.swift' 'NSLogv?[[:space:]]*\(' Sources/)
if [ -n "$found" ]; then
  echo "$found" >&2
  echo "check-logging.sh: NSLog is unreadable in the system log; use log() or CoreLog.write()" >&2
  exit 1
fi
exit 0
