#!/bin/bash
# Tests scripts/install-app.sh without touching /Applications or any real copy
# of the app. It installs stand-in bundles into scratch directories, with a
# small compiled program standing in for the running app and a stub in place
# of `open`, and checks what is left behind when the install works and when it
# does not.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

INSTALL=$PWD/scripts/install-app.sh
work=$(cd "$(mktemp -d)" && pwd -P)
pids=()
# shellcheck disable=SC2317,SC2329 # run by the EXIT trap
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill -9 "${pids[@]}" 2>/dev/null
  chmod -R u+rwx "$work" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

failed=0
fail() { echo "test-install.sh: $case_name: $*" >&2; failed=1; }
alive() { kill -0 "$1" 2>/dev/null; }

# The stand-in for the app: sleeps, and ignores the quit request when it is
# given an argument.
cat >"$work/standin.c" <<'C'
#include <signal.h>
#include <unistd.h>
int main(int argc, char **argv) {
  (void)argv;
  if (argc > 1) signal(SIGTERM, SIG_IGN);
  sleep(300);
  return 0;
}
C
cc -o "$work/standin" "$work/standin.c" || { echo "test-install.sh: could not compile the stand-in" >&2; exit 1; }

# `open` is replaced by a stub that records what it was asked to open and
# whether the old instance was still running at that moment.
mkdir "$work/bin"
cat >"$work/bin/open" <<'STUB'
#!/bin/bash
echo "$1" >>"$OPEN_LOG"
if [ -n "${OLD_PID:-}" ] && kill -0 "$OLD_PID" 2>/dev/null; then echo "old instance still running" >>"$OPEN_LOG"; fi
STUB
chmod +x "$work/bin/open"

# make_app <directory> <label>: a bundle whose Contents/label says which copy it is.
make_app() {
  mkdir -p "$1/Gantry.app/Contents/MacOS"
  cp "$work/standin" "$1/Gantry.app/Contents/MacOS/Gantry"
  echo "$2" >"$1/Gantry.app/Contents/label"
}
# start <directory> [argument]: runs the bundle in the background; the process id is in $!.
start() {
  "$1/Gantry.app/Contents/MacOS/Gantry" ${2+"$2"} >/dev/null 2>&1 &
  pids+=("$!")
  disown
}
# begin <name>: a fresh destination ($dest), source ($src) and bystander ($other) directory.
begin() {
  case_name=$1
  dir=$work/$1
  dest=$dir/Applications src=$dir/build other=$dir/elsewhere
  mkdir -p "$dest" "$src" "$other"
  export OPEN_LOG=$dir/open.log
  : >"$OPEN_LOG"
  unset OLD_PID
  make_app "$src" new
}
run_install() { PATH=$work/bin:$PATH GANTRY_INSTALL_DIR=$dest GANTRY_INSTALL_EXIT_WAIT=1 "$INSTALL" "$src/Gantry.app" >"$dir/out.log" 2>&1; }
label() { cat "$dest/Gantry.app/Contents/label" 2>/dev/null; }
no_leftovers() { [ "$(find "$dest" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ] || fail "left something beside Gantry.app: $(ls -A "$dest")"; }
opened() { [ "$(cat "$OPEN_LOG")" = "$1" ] || fail "launch log is '$(cat "$OPEN_LOG")', expected '$1'"; }

begin "first install"
run_install || fail "exited non-zero: $(cat "$dir/out.log")"
[ "$(label)" = new ] || fail "the app was not installed"
no_leftovers
opened "$dest/Gantry.app"

begin "replacing a running copy"
make_app "$dest" old
make_app "$other" bystander
start "$dest"; installed=$!
start "$other"; bystander=$!
export OLD_PID=$installed
sleep 0.2
run_install || fail "exited non-zero: $(cat "$dir/out.log")"
[ "$(label)" = new ] || fail "the installed app was not replaced"
alive "$installed" && fail "the copy running from the install directory was not stopped"
alive "$bystander" || fail "a copy running from another directory was stopped"
no_leftovers
opened "$dest/Gantry.app" # also proves the old instance had exited before the launch

begin "copy fails part-way"
make_app "$dest" old
start "$dest"; installed=$!
echo secret >"$src/Gantry.app/Contents/unreadable"
chmod 000 "$src/Gantry.app/Contents/unreadable"
sleep 0.2
if [ -r "$src/Gantry.app/Contents/unreadable" ]; then
  echo "test-install.sh: $case_name: skipped, this user can read anything"
else
  run_install && fail "exited zero although the copy failed"
  [ "$(label)" = old ] || fail "the installed app was not left in place"
  alive "$installed" || fail "the running copy was stopped although nothing was installed"
  no_leftovers
  opened ""
fi

begin "running copy will not quit"
make_app "$dest" old
start "$dest" stubborn; installed=$!
sleep 0.2
run_install && fail "exited zero although the old instance kept running"
[ "$(label)" = old ] || fail "the installed app was not left in place"
alive "$installed" || fail "the stubborn instance is gone; the test proved nothing"
no_leftovers
opened ""

[ "$failed" -eq 0 ] && echo "test-install.sh: install behaves in all four cases"
exit "$failed"
