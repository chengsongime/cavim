#!/usr/bin/env bash
# Gate: a binary built on CentOS 7.9 needs no library and no symbol that the
# libraries of RHEL 7.0 do not have.
#
#   check-abi.sh BINARY [SYMBOLS]      (default: rhel70-symbols.txt beside this)
#
# A needed library that is not in SYMBOLS is an error, unless abi-allowed.txt
# names it with a reason.  The last line is the result.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bin=${1:?usage: check-abi.sh BINARY [SYMBOLS]}
list=${2:-$HERE/rhel70-symbols.txt}
allowed=${CV_ABI_ALLOWED:-$HERE/abi-allowed.txt}
export LC_ALL=C
die() { echo "abi: not checked: $*"; exit 1; }
[ -r "$bin" ] && [ -r "$list" ] || die "$bin or $list cannot be read"
libs="$(readelf -d "$bin" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')"
# A weak symbol may be missing, but not the version that it names.
need="$(nm -D --undefined-only --with-symbol-versions "$bin" | awk '$1 == "U" || ($1 ~ /^[wv]$/ && $2 ~ /@/) {print $2}')"
[ -n "$libs" ] && [ -n "$need" ] || die "$bin has no list of libraries or symbols"

echo "binary: $bin, sha256 $(sha256sum < "$bin" | cut -d' ' -f1)"
awk -v libs="$libs" -v need="$need" -v allowed="$allowed" '
  BEGIN {
    while ((getline line < allowed) > 0) {
      split(line, f, " "); if (f[1] != "" && f[1] !~ /^#/ && f[2] != "") ok[f[1]] = line
    }
    n = split(libs, l, "\n"); for (i = 1; i <= n; i++) wanted[l[i]] = 1
  }
  /^#/ {next}
  $1 == "lib" {lib = $2; on = lib in wanted; seen[lib] = 1; next}
  $1 == "ver" && NF == 2 {ver = $2 == "-" ? "" : "@" $2; next}
  on {for (i = 1; i <= NF; i++) {have[$i ver] = 1; plain[$i] = 1}}
  END {
    for (i = 1; i <= n; i++) if (!(l[i] in seen)) {
      if (l[i] in ok) print "allowed: " ok[l[i]]
      else {print "LIBRARY not in RHEL 7.0 list: " l[i]; bad++}
    }
    m = split(need, s, "\n")
    for (i = 1; i <= m; i++) {
      # A symbol without a version may come from a library that has versions.
      if (!(s[i] in have) && !(index(s[i], "@") == 0 && s[i] in plain)) {print "SYMBOL not in RHEL 7.0: " s[i]; bad++}
    }
    if (bad) {print "abi: FAIL, " bad " missing in RHEL 7.0"; exit 1}
    print "abi: ok, " n " libraries and " m " symbols are in RHEL 7.0"
  }' "$list"
