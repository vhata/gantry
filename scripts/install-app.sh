#!/bin/bash
# Installs a built Gantry.app and launches it. `scripts/build-app.sh install`
# runs this; scripts/test-install.sh exercises it against scratch directories.
#   scripts/install-app.sh [path/to/Gantry.app]    default: build/Gantry.app
#
# The installed copy is usually somebody's default browser, so the order is
# chosen to leave a working app behind whatever fails:
#   1. copy the new app beside the installed one; a failed copy changes nothing
#   2. stop the instance running from the installed path, and only that one:
#      builds started from build/ or elsewhere are left alone
#   3. wait for it to exit, so the new copy is not launched into the old one
#   4. swap the copies with renames, putting the old one back if that fails
#
# GANTRY_INSTALL_DIR        directory to install into (default /Applications)
# GANTRY_INSTALL_EXIT_WAIT  seconds to wait for the old instance to exit after
#                           asking it to quit (default 10)
set -uo pipefail

SRC=${1:-"$(dirname "$0")/../build/Gantry.app"}
DEST_DIR=${GANTRY_INSTALL_DIR:-/Applications}
DEST=$DEST_DIR/Gantry.app
EXE=$DEST/Contents/MacOS/Gantry
STAGED=$DEST_DIR/.Gantry.app.new.$$
OLD=$DEST_DIR/.Gantry.app.old.$$
EXIT_WAIT=${GANTRY_INSTALL_EXIT_WAIT:-10}

fail() { echo "install-app.sh: $*" >&2; exit 1; }
# `ps` prints the full path of each executable, which is what tells the
# installed instance from any other process that is also called Gantry.
running() { ps -axo pid=,comm= | awk -v exe="$EXE" '{ pid = $1; sub(/^ *[0-9]+ /, "") } $0 == exe { print pid }'; }

[ -x "$SRC/Contents/MacOS/Gantry" ] || fail "$SRC is not a built app; run scripts/build-app.sh"

trap 'rm -rf "$STAGED"' EXIT
rm -rf "$STAGED"
cp -R "$SRC" "$STAGED" || fail "could not copy the new app into $DEST_DIR; the installed copy is untouched"

pids=$(running)
if [ -n "$pids" ]; then
  # shellcheck disable=SC2086 # one argument per process id
  kill $pids 2>/dev/null
  waited=0
  while [ -n "$(running)" ]; do
    [ "$waited" -lt $((EXIT_WAIT * 10)) ] ||
      fail "the running copy did not exit within ${EXIT_WAIT}s; the installed copy is untouched"
    sleep 0.1
    waited=$((waited + 1))
  done
fi

if [ -e "$DEST" ]; then
  mv "$DEST" "$OLD" || fail "could not move the installed copy aside; it is untouched"
fi
if ! mv "$STAGED" "$DEST"; then
  [ -e "$OLD" ] && mv "$OLD" "$DEST"
  fail "could not move the new app into place; the previous copy was put back"
fi
rm -rf "$OLD"

open "$DEST" || fail "installed $DEST but could not launch it"
echo "Installed and launched $DEST"
