#!/usr/bin/env bash
# Safety check of the formatter on a real code base (yours, or an open-source
# one).  Works on a copy; the source tree is never written.
#
#   check-format-corpus.sh SRC_DIR WORK_DIR [CONFIG_TOML]
#
#   SRC_DIR      tree with .sv/.svh/.v/.vh files
#   WORK_DIR     new directory for the copy (must not exist, and must be
#                neither inside SRC_DIR nor contain it)
#   CONFIG_TOML  lazyverilog.toml to format with (copied to the root of the
#                copies, replacing one found there); default: the tree's own
#
# The copies hold regular files only: symbolic links in SRC_DIR are copied as
# the files they point to, so formatting a copy can never write through a
# link into the source (or anywhere else).  A link that points nowhere (real
# trees have them, e.g. CVA6's openpiton bootrom) has nothing to copy: it is
# skipped and listed in the report and the summary.  A checksum of SRC_DIR taken
# before and after the run must match.
#
# Per file it checks:
#   content  the text with all whitespace removed is identical before/after
#            (the formatter may only move whitespace)
#   tokens   the token sequence is identical: identifiers and keywords are not
#            joined or split, string literals and escaped identifiers are
#            unchanged, each // comment keeps its text and still ends its
#            line, block comments and `define lines keep their words
#   idem     formatting the formatted file again changes nothing (an error in
#            this second run counts as an error)
#   error    lazyverilog-fmt exit status / empty output
# and counts files that gained long lines: the original had no line longer
# than [format] column_limit (default 100) and the formatted file has one.
#
# Environment:
#   CAVIM_FMT   formatter (default: lazyverilog-fmt in PATH)
#   CV_CORPUS_PARSE   optional command run as "$CV_CORPUS_PARSE file" on the
#                     original and the formatted copy of every changed file;
#                     a file the command accepts before and rejects after is
#                     reported as PARSE (e.g. "verilator --lint-only -Wno-fatal"
#                     or "iverilog -g2012 -tnull" for self-contained files)
#
# Exit status: 0 all checks passed, 1 a check failed, 2 usage or setup error
# (nothing formatted).
set -uo pipefail

die() { echo "check-format-corpus: $*" >&2; exit 2; }

[ $# -ge 2 ] || die "usage: $0 SRC_DIR WORK_DIR [CONFIG_TOML]"
[ -d "$1" ] || die "SRC_DIR $1 is not a directory"
SRC=$(cd "$1" && pwd -P) || die "cannot enter SRC_DIR $1"
WORK=$2
CFG=${3:-}
FMT=${CAVIM_FMT:-lazyverilog-fmt}
[ -e "$WORK" ] || [ -L "$WORK" ] && die "WORK_DIR $WORK exists; give a new directory"
command -v "$FMT" >/dev/null || [ -x "$FMT" ] || die "$FMT not found"
[ -z "$CFG" ] || [ -f "$CFG" ] || die "CONFIG_TOML $CFG not found"
command -v perl >/dev/null || die "perl not found"

# WORK must not be inside SRC (the copy would copy itself and be scanned as
# corpus) nor contain it.
parent=$(dirname -- "$WORK")
[ -d "$parent" ] || die "parent of WORK_DIR ($parent) does not exist"
WORK=$(cd "$parent" && pwd -P)/$(basename -- "$WORK")
case "$WORK/" in "$SRC"/*) die "WORK_DIR $WORK is inside SRC_DIR $SRC" ;; esac
case "$SRC/" in "$WORK"/*) die "SRC_DIR $SRC is inside WORK_DIR $WORK" ;; esac

list_sources() {  # NUL-separated relative paths, following links like cp -L
  (cd "$1" && find -L . -type f \( -name '*.sv' -o -name '*.svh' -o -name '*.v' -o -name '*.vh' \) -printf '%P\0' | sort -z)
}
tree_sum() {  # checksum of every file under $1 (names and contents)
  (cd "$1" && find -L . -type f -print0 | sort -z | xargs -0 -r sha256sum) | sha256sum
}

SRC_SUM=$(tree_sum "$SRC")
n_src=$(list_sources "$SRC" | tr -cd '\0' | wc -c)
[ "$n_src" -gt 0 ] || die "no .sv/.svh/.v/.vh files under $SRC"

# Links that resolve to nothing (find -L reports only those as type l).  One
# named like a source file is a missing source: the check would be
# incomplete, so stop.  Others (CVA6's openpiton bootrom .dts and .h) do not
# matter to the formatter: skipped, and listed in the report.
DANGLING=$(cd "$SRC" && find -L . -type l -printf '%P\n' | sort)
n_dangling=$(printf '%s' "$DANGLING" | grep -c '^' || true)
hdl=$(printf '%s\n' "$DANGLING" | grep -E '\.(sv|svh|v|vh)$' | head -3 | tr '\n' ' ')
[ -z "$hdl" ] || die "source file(s) linking to nothing: ${hdl}(copy would be incomplete)"

mkdir "$WORK" || die "cannot create WORK_DIR $WORK"
ORIG="$WORK/orig"
OUT="$WORK/formatted"
TMP="$WORK/tmp"
mkdir "$TMP" || die "cannot create $TMP"
for d in "$ORIG" "$OUT"; do
  mkdir "$d" || die "cannot create $d"
  (cd "$SRC" && find -L . -type f -print0 | xargs -0 -r cp --parents -L -t "$d" --) \
    || die "copying $SRC to $d failed"
  [ -z "$(find "$d" -type l -print -quit)" ] || die "symbolic link left in $d"
  if [ -n "$CFG" ]; then
    # A plain file now (no links in the copy): cp overwrites it in place.
    cp -- "$CFG" "$d/lazyverilog.toml" || die "installing $CFG in $d failed"
  fi
done
[ "$(list_sources "$OUT" | tr -cd '\0' | wc -c)" -eq "$n_src" ] || die "copy of $SRC is incomplete"

LIMIT=$(sed -n 's/^[[:space:]]*column_limit[[:space:]]*=[[:space:]]*\([0-9]*\).*/\1/p' "$OUT/lazyverilog.toml" 2>/dev/null | head -1)
LIMIT=${LIMIT:-100}
[ "$LIMIT" = 0 ] && LIMIT=100

strip() { tr -d ' \t\r\n\f\v' < "$1"; }

# One token per line: what the formatter must not change.
tokens() {
  perl -0777 -ne '
    my @ops = qw(<<<= >>>= === !== ==? !=? <-> |-> |=> <<< >>> <<= >>= <= >= == != && || ** ++ -- :: += -= *= /= %= &= |= ^= -> => ## +: -: ~& ~| ~^ ^~ .*);
    my $op = join "|", map { quotemeta } sort { length($b) <=> length($a) } @ops;
    my $s = $_; my @t;
    while (length $s) {
      if    ($s =~ s/^\s+//)                          { }
      elsif ($s =~ s/^(\/\/[^\n]*)//)                  { my $c = $1; $c =~ s/\s+$//; push @t, "C $c"; }
      elsif ($s =~ s/^(\/\*.*?\*\/)//s)               { my $c = $1; $c =~ s/\s+/ /g; push @t, "B $c"; }
      elsif ($s =~ s/^(`define\b(?:[^\n\\]|\\.)*)//s) { my $c = $1; $c =~ s/\\\n/ /g; $c =~ s/\s+/ /g; $c =~ s/ $//; push @t, "D $c"; }
      elsif ($s =~ s/^("(?:[^"\\\n]|\\.)*")//)         { push @t, "S $1"; }
      elsif ($s =~ s/^(\\\S+)//)                       { push @t, "E $1"; }
      # A based literal may have a blank before its digits: 6\x27h 0 is 6\x27h0.
      elsif ($s =~ s/^(\x27[sS]?[bodhBODH])\s*([0-9A-Fa-fxXzZ_?]+)//) { push @t, "$1$2"; }
      elsif ($s =~ s/^([`\$]?[A-Za-z0-9_\$]+)//)        { push @t, $1; }
      elsif ($s =~ s/^($op)//)                         { push @t, $1; }
      else  { $s =~ s/^(.)//s; push @t, $1; }
    }
    print "$_\n" for @t;' "$1"
}

report="$WORK/report.txt"
: > "$report"
n=0; changed=0; bad_content=0; bad_tokens=0; bad_idem=0; bad_err=0; bad_parse=0; long_new=0
start=$(date +%s)
while IFS= read -r -d '' rel; do
  n=$((n + 1))
  o="$ORIG/$rel"; f="$OUT/$rel"
  if ! "$FMT" -i "$f" >/dev/null 2>"$TMP/err.txt" || { [ ! -s "$f" ] && [ -s "$o" ]; }; then
    bad_err=$((bad_err + 1)); echo "ERROR    $rel: $(head -c 200 "$TMP/err.txt" | tr '\n' ' ')" >> "$report"
    cp -- "$o" "$f"; continue
  fi
  cmp -s "$o" "$f" || changed=$((changed + 1))
  if [ "$(strip "$o")" != "$(strip "$f")" ]; then
    bad_content=$((bad_content + 1)); echo "CONTENT  $rel" >> "$report"
  fi
  tokens "$o" > "$TMP/t1"; tokens "$f" > "$TMP/t2"
  if ! cmp -s "$TMP/t1" "$TMP/t2"; then
    bad_tokens=$((bad_tokens + 1))
    echo "TOKENS   $rel: $(diff "$TMP/t1" "$TMP/t2" | grep '^[<>]' | head -2 | tr '\n' ' ')" >> "$report"
  fi
  # Second run on a copy next to the file (same directory: same config).
  second="$f.cv2.${rel##*.}"
  cp -- "$f" "$second"
  if ! "$FMT" -i "$second" >/dev/null 2>"$TMP/err.txt" || { [ ! -s "$second" ] && [ -s "$f" ]; }; then
    bad_err=$((bad_err + 1)); echo "ERROR    $rel (second run): $(head -c 200 "$TMP/err.txt" | tr '\n' ' ')" >> "$report"
  elif ! cmp -s "$f" "$second"; then
    bad_idem=$((bad_idem + 1)); echo "IDEM     $rel" >> "$report"
  fi
  mv -f -- "$second" "$TMP/second"
  if [ -n "${CV_CORPUS_PARSE:-}" ] && ! cmp -s "$o" "$f"; then
    if $CV_CORPUS_PARSE "$o" >/dev/null 2>&1 && ! $CV_CORPUS_PARSE "$f" >"$TMP/parse.txt" 2>&1; then
      bad_parse=$((bad_parse + 1)); echo "PARSE    $rel: $(head -c 200 "$TMP/parse.txt" | tr '\n' ' ')" >> "$report"
    fi
  fi
  omax=$(awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }' "$o")
  if [ "$omax" -le "$LIMIT" ]; then
    k=$(awk -v L="$LIMIT" 'length($0) > L' "$f" | wc -l)
    if [ "$k" -gt 0 ]; then
      long_new=$((long_new + 1)); echo "LONG     $rel: $k line(s) > $LIMIT" >> "$report"
    fi
  fi
done < <(list_sources "$ORIG")
secs=$(( $(date +%s) - start ))

src_ok=1
[ "$(tree_sum "$SRC")" = "$SRC_SUM" ] || src_ok=0
[ "$src_ok" = 1 ] || echo "SOURCE   $SRC changed during the run" >> "$report"
[ -z "$DANGLING" ] || printf '%s\n' "$DANGLING" | sed 's/^/DANGLING /; s/$/ (link to nothing; not copied)/' >> "$report"

{
  echo "files: $n   changed by format: $changed   time: ${secs}s"
  echo "content changed (non-whitespace): $bad_content"
  echo "tokens changed:                   $bad_tokens"
  echo "not idempotent:                   $bad_idem"
  echo "formatter errors:                 $bad_err"
  [ -n "${CV_CORPUS_PARSE:-}" ] && echo "parse failures after format:      $bad_parse"
  echo "files that gained lines > $LIMIT:  $long_new (original had none; informational)"
  [ "$n_dangling" -eq 0 ] || echo "dangling links skipped:           $n_dangling (listed in the details)"
  echo "source tree unchanged:            $([ "$src_ok" = 1 ] && echo yes || echo NO)"
  echo "original copy:  $ORIG"
  echo "formatted copy: $OUT"
  echo "details:        $report"
} | tee "$WORK/summary.txt"
[ "$n" -eq "$n_src" ] && [ "$src_ok" = 1 ] \
  && [ $((bad_content + bad_tokens + bad_idem + bad_err + bad_parse)) -eq 0 ]
