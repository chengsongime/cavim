#!/usr/bin/env bash
# No trace of the machines and people that built it leaves with a bundle.
#
# usage: scripts/el7/sanitize.sh [--check] DIR
#        scripts/el7/sanitize.sh --check FILE.tar.gz
#   DIR: replaces the private directories that programs were built in, in every
#   file below DIR (text and binary, by names of the same length, so that nothing
#   moves), then looks for private words and fails when one is left.
#   --check: only looks.
#   FILE.tar.gz: only looks, and every entry must belong to 0/0 without a name.
#   Looked at are the contents of files, the names of files and directories, and
#   the targets of links; those of a .tar.gz inside of it too.
# env:
#   CV_PRIVATE_WORDS  file with one word per line that must not be in a bundle
#                     (default: build/private-words.txt; never committed).  A line
#                     "/private/dir => /neutral/dir" is a directory to replace;
#                     the lines are applied in their order.
# Always looked for: the home directory of this host, the e-mail addresses of
# the git user here and of the authors of this repository, and the notices, the
# banner and the version (letter-year.month) that EDA tools print into their logs.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
check=0
if [ "${1:-}" = --check ]; then check=1; shift; fi
[ -d "${1:-}" ] || { [ "$check" = 1 ] && [ -f "${1:-}" ]; } \
  || { echo "usage: sanitize.sh [--check] DIR, or --check FILE.tar.gz" >&2; exit 2; }
WHAT=$1
WORDS=${CV_PRIVATE_WORDS:-$ROOT/build/private-words.txt}
# (Quotes inside the words: this file must not be a finding itself.)
GENERAL=("proprietary to ""Synopsys" "solvnetplus.""synopsys.com" "All other use, ""reproduction" "Chronologic ""VCS")
FROM=() TO=()
if [ -f "$WORDS" ]; then
  while IFS= read -r line; do
    from=${line%% => *} to=${line#* => }
    [[ "$from" == /* && "$from" != */ && ${#from} -eq ${#to} ]] \
      || { echo "sanitize: a line with => needs two directories of the same length" >&2; exit 2; }
    FROM+=("$from") TO+=("$to")
  done < <(grep -F ' => ' "$WORDS" | sed 's/[[:space:]]*$//')
fi

if [ "$check" = 0 ]; then
  for i in "${!FROM[@]}"; do
    # grep: 0 found, 1 nothing, 2 an unreadable file (must not pass for "nothing").
    { rc=0; LC_ALL=C grep -rlaZF -e "${FROM[$i]}" -- "$WHAT" || rc=$?; [ "$rc" -lt 2 ]; } \
      | FROM="${FROM[$i]}" TO="${TO[$i]}" xargs -0 -r \
        perl -pi -e 's/\Q$ENV{FROM}\E(?![A-Za-z0-9_-])/$ENV{TO}/g'
  done
fi

# (In a variable, not in a file that stays behind: the words are private.)
list=$({
  [ "${#FROM[@]}" -eq 0 ] || printf '%s/\n' "${FROM[@]}"
  [ "${#HOME}" -gt 5 ] && [ "$HOME" != /home/user ] && echo "$HOME/"
  printf '%s\n' "${GENERAL[@]}"
  git -C "$ROOT" config user.email || true
  git -C "$ROOT" log --format=%ae 2>/dev/null || true
  if [ -f "$WORDS" ]; then grep -vF ' => ' "$WORDS" || true; else echo "sanitize: no $WORDS, only the general words are looked for" >&2; fi
} | sed 's/[[:space:]]*$//' | grep -v '^$' | sort -u)

python3 -I - <(printf '%s\n' "$list") "$WHAT" <<'EOP' || exit 1
import io, os, re, sys, tarfile

words = [w.lower() for w in open(sys.argv[1], "rb").read().split(b"\n") if w]
what = os.fsencode(sys.argv[2])
bad = 0


# A home directory is also one at the end of a line or before a quote, but not the
# start of a longer name.
homes = [re.compile(re.escape(w[:-1]) + rb"(?![a-z0-9_-])") for w in words if w.endswith(b"/")]
plain = [w for w in words if not w.endswith(b"/")]
# The version of an EDA tool: a letter, year and month.
version = re.compile(rb"(?<![a-z0-9_.-])[a-z]-20[0-3][0-9]\.(?:0[1-9]|1[0-2])(?![0-9])")


def found(data):
    data = data.lower()
    return any(w in data for w in plain) or any(h.search(data) for h in homes) or bool(version.search(data))


def report(why, path):
    # The word itself is private: say where it is, not what it is.
    global bad
    bad += 1
    for w in words:
        path = re.sub(re.escape(w), b"***", path, flags=re.I)
    print("sanitize: %s %s" % (why, os.fsdecode(path)), file=sys.stderr)


def entry(path, data, target):
    if found(b"/" + path):
        report("private data in the name", path)
    if target is not None and found(target):
        report("private data in the target of the link", path)
    if data is not None and found(data):
        report("private data in", path)
    if data is not None and path.lower().endswith((b".tar.gz", b".tgz")):
        archive(io.BytesIO(data), path + b"/")


def archive(file, above):
    with tarfile.open(fileobj=file, encoding="utf-8", errors="surrogateescape") as t:
        for m in t:
            path = above + os.fsencode(m.name)
            if (m.uid, m.gid) != (0, 0) or m.uname not in ("", "root") or m.gname not in ("", "root"):
                report("the owner is not 0/0:", path)
            entry(path, t.extractfile(m).read() if m.isreg() else None,
                  os.fsencode(m.linkname) if m.issym() or m.islnk() else None)


if os.path.isdir(what):
    def stop(e):
        raise e
    for top, dirs, files in os.walk(what, onerror=stop):
        for n in sorted(dirs + files):
            p = os.path.join(top, n)
            link = os.readlink(p) if os.path.islink(p) else None
            data = None
            if link is None and os.path.isfile(p):
                with open(p, "rb") as f:
                    data = f.read()
            entry(os.path.relpath(p, what), data, link)
else:
    with open(what, "rb") as f:
        archive(f, b"")
sys.exit(1 if bad else 0)
EOP
echo "sanitize: ok ($(wc -l <<< "$list") words)"
