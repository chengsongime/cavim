#!/bin/sh
# Remove the command links made by install.sh and the installed bundle.
#   ./uninstall.sh [--prefix DIR]
# Without --prefix: the installation this script is part of, or the one in
# ~/.local/cavim when it is run from an unpacked bundle.
own="$HOME/.local/cavim"
prefix=$own
here=$(cd "$(dirname "$0")/.." && pwd)
[ -f "$here/installed-links" ] && prefix=$here
[ "$1" = "--prefix" ] && prefix=$2
[ -d "$prefix" ] || { echo "nothing installed in $prefix"; exit 0; }
prefix=$(cd "$prefix" && pwd)
if [ -f "$prefix/installed-links" ]; then
  while read -r l; do
    if [ -L "$l" ]; then
      # -ef: the same directory, also through a symbolic link on the way.
      t=$(readlink "$l")
      [ "${t%/current/bin/*}" -ef "$prefix" ] && rm -f "$l" && echo "removed $l"
    fi
  done < "$prefix/installed-links"
fi
# The file without our block; status 3 when the marks are not in pairs: then what
# is between them may be the user's, and the file is to be left alone.
without_block() { # file, start mark, end mark
  awk -v b="$2" -v e="$3" '
    $0 == b {if (skip) bad = 1; skip = 1}
    !skip {print}
    $0 == e {if (!skip) bad = 1; skip = 0}
    END {exit (skip || bad) ? 3 : 0}' "$1"
}
# The PATH block install.sh wrote for this prefix (-ef: see above).
for f in "$HOME/.bashrc" "$HOME/.cshrc" "$HOME/.tcshrc"; do
  [ -f "$f" ] && [ -r "$f" ] || continue
  sed -n 's/^# >>> Cavim PATH (\(.*\)) >>>$/\1/p' "$f" | sort -u | while read -r p; do
    [ "$p" = "$prefix" ] || [ "$p" -ef "$prefix" ] || continue
    [ -w "$f" ] || { echo "skip $f (cannot be written): remove the lines 'Cavim PATH' yourself"; continue; }
    tmp=$(mktemp "${TMPDIR:-/tmp}/cavim-rc.XXXXXX") || continue
    if without_block "$f" "# >>> Cavim PATH ($p) >>>" "# <<< Cavim PATH ($p) <<<" > "$tmp"; then
      cp -p "$f" "$f.cavim-old" && cat "$tmp" > "$f" && rm -f "$f.cavim-old" \
        && echo "removed the PATH lines from $f"
    elif [ $? -eq 3 ]; then
      echo "skip $f: the lines 'Cavim PATH ($p)' in it are not one start and one end;"
      echo "  remove them and the PATH lines between them by hand"
    fi
    rm -f "$tmp"
  done
done
# Only remove what install.sh created: version dirs holding our VERSION file.
for d in "$prefix"/*/; do
  d=${d%/}
  [ -L "$d" ] && continue
  [ -f "$d/VERSION" ] && grep -q '^bundle: ' "$d/VERSION" && rm -rf "$d" && echo "removed $d"
done
rm -f "$prefix/current" "$prefix/installed-links"
# The fonts belong to the user: keep them while a personal installation is left.
if [ -d "$HOME/.fonts/cavim" ] && [ ! -f "$own/installed-links" ]; then
  rm -rf "$HOME/.fonts/cavim" && echo "removed $HOME/.fonts/cavim"
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$HOME/.fonts" >/dev/null 2>&1
fi
rmdir "$prefix" 2>/dev/null
echo "uninstalled."
