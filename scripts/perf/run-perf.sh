#!/usr/bin/env bash
# Measure the blocking features on a real project.
#   run-perf.sh TOP_FILE BIG_FILE [VIM]
# Run from the project root (cwd matters for implicit projects); env vars the
# project's .f needs must be exported by the caller.
# PERF_TREE_ONLY=1 measures the projected request, opening, refresh and one
# expansion. Set PERF_LEGACY=1 when probing the old complete tree protocol.
# PERF_ACTIONS=1 times everyday actions (open, save, jump, edit, quit); PERF_AT
# is a pattern for the name of an instantiated module in TOP_FILE.
set -uo pipefail
script=perf
if [[ ${PERF_TREE_ONLY:-0} == 1 ]]; then script=tree; fi
if [[ ${PERF_ACTIONS:-0} == 1 ]]; then script=actions; fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out=$(mktemp)
PERF_TOP=$(readlink -f "$1") PERF_BIG=$(readlink -f "$2") PERF_OUT=$out \
  timeout 900 "${3:-vim}" -Nu "$ROOT/tests/minimal.vim" -c "source $ROOT/scripts/perf/$script.vim" \
  </dev/null >/dev/null 2>&1
rc=$?
echo "rc=$rc"
cat "$out"
exit "$rc"
