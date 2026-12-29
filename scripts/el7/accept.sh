#!/usr/bin/env bash
# The acceptance of a bundle in the CentOS 7 VM (run there): a fresh home, install.sh, cavim-doctor, the whole suite with
# cavim-selftest, and no crash of ours meanwhile.
#
#   accept.sh DIR BUNDLE      (DIR/BUNDLE.tar.gz; the home is DIR/home.XXXXXX)
#
# Crashes are core files: a process that is killed on purpose shows first that
# they arrive where this script looks (whatever core_pattern says); when none
# does, crashes were not checked, and that fails.  A core of SIGXFSZ or SIGQUIT
# is a test's doing (ulimit -f) and not counted.
set -uo pipefail
[ $# -eq 2 ] || { echo "usage: accept.sh DIR BUNDLE" >&2; exit 2; }
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
cd "$1" || exit 1
HOME="$(mktemp -d "$PWD/home.XXXXXX")"; export HOME
echo "HOME=$HOME"
x="xvfb-run -a"
command -v xvfb-run > /dev/null || { echo "accept: no xvfb-run"; exit 1; }
mkdir "$HOME/probe" && touch "$HOME/started"
ulimit -c unlimited

cores() { # directories; "FILE SIGNAL PROGRAM" of each core file since the start
  find "$@" -user "$(id -u)" -newer "$HOME/started" -type f \( -name 'core' -o -name 'core.*' -o -name '*.core' \) -size +0 2>/dev/null | while read -r f; do
    [ "$(head -c 4 "$f" | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] || continue
    # The first note of a core is prstatus: 12 bytes of head, "CORE", then prstatus.
    "$(command -v python3 || command -v python)" - "$f" <<'P'
import struct, sys
d = open(sys.argv[1], "rb").read(1 << 20)
off, n = struct.unpack("<Q", d[32:40])[0], struct.unpack("<H", d[56:58])[0]
sig, name = "?", "?"
if struct.unpack("<H", d[16:18])[0] != 4:
    sys.exit()          # an ELF file, but no core
for i in range(n):
    p = off + 56 * i
    if struct.unpack("<I", d[p:p + 4])[0] != 4:
        continue
    at, end = struct.unpack("<Q", d[p + 8:p + 16])[0], struct.unpack("<Q", d[p + 32:p + 40])[0]
    end += at
    while at + 12 < end and at + 12 < len(d):
        ns, ds, kind = struct.unpack("<III", d[at:at + 12])
        body = at + 12 + (ns + 3) // 4 * 4
        if kind == 1 and sig == "?":
            sig = struct.unpack("<h", d[body + 12:body + 14])[0]   # pr_cursig
        if kind == 3:
            name = d[body + 40:body + 56].split(b"\0")[0].decode("ascii", "replace")
        at = body + (ds + 3) // 4 * 4
print("%s %s %s" % (sys.argv[1], sig, name))
P
  done
}

cd "$HOME" && tar xzf "../$2.tar.gz" && cd "$2" && ./install.sh || { echo "accept: install.sh failed"; exit 1; }
export PATH="$HOME/bin:$PATH"
$x cavim-doctor || { echo "accept: cavim-doctor failed"; exit 1; }
# The suite as at a user's desk: their own plugins (this one gives errors, and has
# a command that we have too), and csh as the login shell.
for d in .vim/plugin .vim/pack/own/start/own/plugin; do
  mkdir -p "$HOME/$d"
  printf '%s\n' 'command RtlTree echo "own"' 'command RtlTree echo "twice"' 'NoSuchCommand' > "$HOME/$d/own.vim"
done
csh="$(command -v tcsh)" || { echo "accept: no tcsh here"; exit 1; }
# More at once than at a desk (half of the processors): the VM does nothing else.
SHELL="$csh" CV_TEST_JOBS=12 CV_TEST_RAM=1 $x cavim-selftest --eda; rc=$?
# As a user in a Chinese non-UTF-8 locale, and in none, without a display.  Its
# lines say so: "tests passed: N" alone is the whole suite, which counts.sh reads.
for l in zh_CN.GB18030 C; do
  locale -a | grep -ix "$l" > /dev/null || { echo "accept: no locale $l here"; rc=1; }
  env -u DISPLAY LANG=$l LC_ALL=$l cavim-selftest lsp 2>&1 | sed "s/^/$l: /" || { echo "accept: cavim-selftest failed with LANG=$l"; rc=1; }
done

(cd "$HOME/probe" && sh -c 'kill -SEGV $$') > /dev/null 2>&1
for _ in 1 2 3 4 5 6 7 8 9 10; do seen="$(cores "$HOME/probe")"; [ -z "$seen" ] || break; sleep 1; done
if [ -z "$seen" ]; then
  echo "crash dumps: not checked, no core file arrives here (core_pattern: $(cat /proc/sys/kernel/core_pattern))"
  exit 1
fi
# The tests start Vim in directories below the temporary one.
found="$(cores "$HOME" "${TMPDIR:-/tmp}" | grep -v "^$HOME/probe/" | awk '{print} $2 == 25 || $2 == 3 {provoked++} END {if (NR - provoked) print "BAD " NR - provoked}')"
[ -z "$found" ] || echo "$found"
case "$found" in *"BAD "*) echo "crash dumps: FAIL, ${found##*BAD }, see above"; exit 1 ;; esac
echo "crash dumps: none in the VM"
exit "$rc"
