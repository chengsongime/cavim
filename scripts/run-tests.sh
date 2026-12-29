#!/usr/bin/env bash
# Run the headless Vim test suite.  Each test is a separate Vim process, and
# several run at once; every run has its own result and scratch directories.
# A failing test is not retried: one that fails only under load is a bug.
#
#   run-tests.sh [name-filter]
#
# Environment:
#   CV_TEST_JOBS            tests at once (default: half the CPUs, at most 12;
#                           1 = one after the other)
#   CV_TEST_TIMEOUT         seconds that one test may take (default: 120)
#   CAVIM_TEST_NO_EDA       not empty: the real VCS, SpyGlass and Verdi are not run
#   CV_VIM                  vim executable to test with (default: vim)
#   CAVIM_LSP         lazyverilog-lsp executable (default: from PATH)
#   CAVIM_PACKPATH    extra packpath holding pack/*/opt/lsp
#   CAVIM_EXTRAS      dir from scripts/fetch-extras.sh (default:
#                           build/extras if present); its pack/ joins the
#                           packpath and its bin/ the PATH
#   CAVIM_TEST_SCRATCH scratch dir for fixture copies
#   CV_TEST_RAM=1     the tests write to /dev/shm, and what they wrote is moved to
#                     TMPDIR at the end: for a release, which loads the disk with
#                     other work while tests measure how long a :write waits
#   CAVIM_SERVER_DIR  server tools from scripts/el7/build-server.sh
#                           (default: build/server-el7 if present); its bin/
#                           goes first on the PATH, as in the bundle
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# A scratch directory below a caller's directory with thousands of RTL files
# would be part of that "project", which the server then asks about.
cd "$ROOT" || exit 1
# A directory of this user's own: several may test on one machine.
BASE="${TMPDIR:-/tmp}/cavim-tests-$(id -u)"
mkdir -p "${TMPDIR:-/tmp}"
[ -d "$BASE" ] || mkdir -m 700 "$BASE" 2>/dev/null
if [ -L "$BASE" ] || [ ! -O "$BASE" ] || ! chmod 700 "$BASE"; then
  echo "run-tests: $BASE is not a directory of this user" >&2
  exit 1
fi
ram="${CV_TEST_RAM:-}"; unset CV_TEST_RAM   # not for the runs that a test starts
if [ -n "$ram" ]; then
  free="$(df -Pk /dev/shm 2>/dev/null | awk 'NR == 2 {print int($4 / 1048576)}')"
  if [ "${free:-0}" -ge 4 ] && ram="$(mktemp -d /dev/shm/cavim-tests.XXXXXX)"; then export TMPDIR="$ram"
  else ram=''; echo "run-tests: no 4 GB free in /dev/shm, the tests write to ${TMPDIR:-/tmp}"; fi
fi
# No dot: with run.SVk3Pq a test that looks for a .sv file in a path found this one.
OUT_DIR="$(mktemp -d "${ram:-$BASE}/run-XXXXXX")" || exit 1
# Old runs are scratch only: prune the ones older than 3 days so /tmp does not
# fill up with thousands of run directories (cavim-tests: the name before).
find "$BASE" "${TMPDIR:-/tmp}/cavim-tests" -mindepth 1 -maxdepth 1 -type d -user "$(id -u)" \
  \( -name 'run[.-]*' -o -name 'one.*' \) ! -path "$OUT_DIR" -mtime +3 \
  -exec /bin/rm -rf -- {} + 2>/dev/null || true
# In the offline bundle the fixtures are one file: a thousand small ones take 5 MB.
if [ ! -d "$ROOT/testdata" ] && [ -f "$ROOT/testdata.tar.gz" ]; then
  tar -xzf "$ROOT/testdata.tar.gz" -C "$OUT_DIR" || { echo "run-tests: $ROOT/testdata.tar.gz cannot be unpacked in $OUT_DIR" >&2; exit 1; }
  export CAVIM_TESTDATA="$OUT_DIR/testdata"
else unset CAVIM_TESTDATA; fi
export CAVIM_TEST_SCRATCH="${CAVIM_TEST_SCRATCH:-$OUT_DIR/scratch}"
# Before the tests start: Vim's mkdir(…, 'p') fails when another test creates the
# same directory at that moment.
mkdir -p "$CAVIM_TEST_SCRATCH"
# The tests give system() commands for sh; Vim takes 'shell' from here.
export SHELL=/bin/bash
# Settings of the caller that change what the commands of a test print or run.
unset GREP_OPTIONS CDPATH BASH_ENV ENV
export CV_TEST_TIMEOUT="${CV_TEST_TIMEOUT:-120}"
VIM_BIN="${CV_VIM:-vim}"
jobs="${CV_TEST_JOBS:-$(( $(nproc) / 2 ))}"
[ -n "${CV_TEST_JOBS:-}" ] || [ "$jobs" -le 12 ] || jobs=12
[ "$jobs" -ge 1 ] || jobs=1
EXTRAS="${CAVIM_EXTRAS:-$ROOT/build/extras}"
if [ -d "$EXTRAS/pack" ]; then
  export CAVIM_PACKPATH="${CAVIM_PACKPATH:+$CAVIM_PACKPATH,}$EXTRAS"
  export PATH="$EXTRAS/bin:$PATH"
fi

SERVER_DIR="${CAVIM_SERVER_DIR:-$ROOT/build/server-el7}"
if [ -x "$SERVER_DIR/bin/lazyverilog-lsp" ]; then
  export PATH="$SERVER_DIR/bin:$PATH"
  echo "server: $(sed -n 's/^source: //p' "$SERVER_DIR/build-info.txt" 2>/dev/null)"
fi

# When Vim itself cannot start, every test fails and none of them says why.
if ! why="$("$VIM_BIN" --version 2>&1 >/dev/null </dev/null)"; then
  echo "run-tests: Vim does not start, so no test was run:" >&2
  echo "  ${why:-$VIM_BIN --version failed}" >&2
  echo "  (installed Cavim: cavim-doctor lists what is missing)" >&2
  exit 1
fi

run_one() {
  local t="$1" name result rc start=$SECONDS
  name="$(basename "$t" .vim)"
  result="$OUT_DIR/$name.result"
  : > "$result"
  CV_TEST_FILE="$t" CAVIM_TEST_RESULT="$result" timeout "$CV_TEST_TIMEOUT" \
    "$VIM_BIN" -Nu "$ROOT/tests/minimal.vim" -c "source $ROOT/tests/run.vim" </dev/null >"$OUT_DIR/$name.out" 2>&1
  rc=$?
  # Stopped before the test could write anything: Vim's own first errors.
  [ "$rc" -eq 0 ] || [ -s "$result" ] || grep -a -m 4 -E 'E[0-9]+:|^Error|^line ' "$OUT_DIR/$name.out" > "$result"
  echo "$rc $((SECONDS - start)) $name" > "$OUT_DIR/$name.rc"
  # One write per test, so lines of concurrent tests do not mix.
  if [ "$rc" -eq 0 ]; then
    printf '%s\n' "PASS  $name  ($(head -1 "$result"))"
  else
    printf '%s\n' "FAIL  $name  ($([ "$rc" -ne 124 ] || echo "stopped after $CV_TEST_TIMEOUT s, ")rc=$rc)
$(sed -n '1,12p' "$result" | sed 's/^/      /')"
  fi
}
export -f run_one
export ROOT OUT_DIR VIM_BIN

filter="${1:-}"
tests=()
for t in "$ROOT"/tests/test_*.vim; do
  [[ "$(basename "$t" .vim)" == *"$filter"* ]] && tests+=("$t")
done
start=$SECONDS
if [ "${#tests[@]}" -gt 0 ]; then
  printf '%s\0' "${tests[@]}" | xargs -0 -n 1 -P "$jobs" bash -c 'run_one "$1"' _
fi

# A test without an .rc file never finished: that is a failure too.
pass=0
fail=0
why=""
for t in ${tests[@]+"${tests[@]}"}; do
  name="$(basename "$t" .vim)"
  rc=none
  [ -f "$OUT_DIR/$name.rc" ] && read -r rc _ < "$OUT_DIR/$name.rc"
  if [ "$rc" = 0 ]; then pass=$((pass + 1)); else
    fail=$((fail + 1)); failed="${failed:-} $name"
    # One short line for each, to be read out or copied by hand.
    line="$(grep -a -m 1 -E 'FAIL|E[0-9]+:' "$OUT_DIR/$name.result" 2>/dev/null | tr -d '\0' | sed 's/^ *//')"
    [ "$rc" != 124 ] || line="stopped after $CV_TEST_TIMEOUT s${line:+; $line}"
    why="$why  ${name#test_}: $(printf '%s' "${line:-rc=$rc}" | cut -c1-150)
"
  fi
done
took=$((SECONDS - start))
if [ -n "$ram" ]; then
  # With the crash dumps and whatever else the tests left in TMPDIR.
  kept="$BASE/${OUT_DIR##*/}"
  if mv "$ram" "$kept"; then OUT_DIR="$kept/${OUT_DIR##*/}"; else echo "run-tests: $ram was not moved to $kept" >&2; fi
fi
echo "-----"
echo "slowest: $(cat "$OUT_DIR"/*.rc 2>/dev/null | sort -k2,2nr | head -5 | awk '{printf "%s%s %ss", s, $3, $2; s=", "}')"
echo "time: $took s, $jobs at once; results: $OUT_DIR"
[ -z "${failed:-}" ] || printf 'failed:%s\n%s' "$failed" "$why"
if [ -n "${CAVIM_TEST_NO_EDA:-}" ]; then
  for t in vcs spyglass verdi; do
    command -v "$t" > /dev/null && { echo "not run: the real VCS, SpyGlass and Verdi (cavim-selftest --eda runs them too)"; break; }
  done
fi
echo "tests passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
