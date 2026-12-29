#!/bin/sh
# Install the Cavim Vim bundle for the current user (no root needed).
#
#   ./install.sh [--prefix DIR] [--bindir DIR] [--no-path] [--no-doctor]
#
#   --prefix DIR   where the bundle is copied     (default ~/.local/cavim)
#   --bindir DIR   where command links are made   (default ~/bin)
#   --no-path      leave ~/.bashrc, ~/.cshrc and ~/.tcshrc alone.  Without it
#                  they get a marked block that puts bindir into PATH
#
# Re-running is safe; several versions can live side by side under the prefix
# and `current` points at the last one installed.  Undo with ./uninstall.sh.
set -e
src=$(cd "$(dirname "$0")" && pwd)
ver=$(sed -n 's/^bundle: *//p' "$src/VERSION")
[ -n "$ver" ] || { echo "install.sh: VERSION file missing or broken" >&2; exit 1; }
prefix="$HOME/.local/cavim"
bindir="$HOME/bin"
rc_path=1
doctor=1
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) prefix=$2; shift 2 ;;
    --bindir) bindir=$2; shift 2 ;;
    --as-default)
      echo "NOTE: --as-default is gone: the command is cavim, vim and gvim are the system's"
      shift ;;
    --no-path) rc_path=0; shift ;;
    --no-doctor) doctor=0; shift ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "install.sh: unknown option $1" >&2; exit 2 ;;
  esac
done
mkdir -p "$prefix" "$bindir"
prefix=$(cd "$prefix" && pwd)
bindir=$(cd "$bindir" && pwd)
dest="$prefix/$ver"

echo "== copy bundle to $dest"
if [ "$src" != "$dest" ]; then
  rm -rf "$dest.tmp"
  cp -a "$src" "$dest.tmp"
  rm -rf "$dest"
  mv "$dest.tmp" "$dest"
fi
ln -sfn "$ver" "$prefix/current"

echo "== command links in $bindir"
names="cavim cavim-lsp cavim-fmt cavim-lint cavim-rtltree lazyverilog-lsp lazyverilog-fmt lazyverilog-lint lazyverilog-rtltree cavim-doctor cavim-selftest cavim-format-check"
links="$prefix/installed-links"
touch "$links"
for n in $names; do
  l="$bindir/$n"
  if [ -e "$l" ] && [ ! -L "$l" ]; then
    echo "  skip $l (a real file exists; not touching it)"
    continue
  fi
  if [ -L "$l" ]; then
    case "$(readlink "$l")" in
      "$prefix"/*) ;;
      *)
        # A bundle from before the rename to Cavim is ours: take its links over.
        old=$(dirname "$(dirname "$(readlink "$l")")")
        if ! grep -q '^bundle: lazyverilog-el7-' "$old/VERSION" 2>/dev/null; then
          echo "  skip $l (links to $(readlink "$l"); not ours)"
          continue
        fi ;;
    esac
  fi
  ln -sfn "$prefix/current/bin/$n" "$l"
  grep -qxF "$l" "$links" || echo "$l" >> "$links"
  echo "  $n"
done
# Versions before had more names for the editor, maybe in another bindir.  Only
# links of ours go; the install.sh of such a version makes them again.
gone=
drop() { # link
  [ -L "$1" ] || return 0
  t=$(readlink "$1")
  case "$t" in */current/bin/"${1##*/}") ;; *) return 0 ;; esac
  # -ef: the same directory, also through a symbolic link on the way.
  [ "${t%/current/bin/*}" -ef "$prefix" ] || return 0
  if rm -f "$1"; then gone="$gone ${1##*/}"; fi
}
for n in gcavim cavimdiff gcavimdiff caview vim gvim vimdiff gvimdiff view; do drop "$bindir/$n"; done
while read -r l; do
  case "${l##*/}" in gcavim|cavimdiff|gcavimdiff|caview|vim|gvim|vimdiff|gvimdiff|view) drop "$l" ;; esac
done < "$links"
if [ -n "$gone" ]; then
  echo "  removed, use cavim instead:$gone"
fi

# JetBrains Mono for gvim, in a directory of its own so
# uninstall.sh removes only these files.
if [ -d "$dest/fonts" ]; then
  echo "== fonts in $HOME/.fonts/cavim"
  mkdir -p "$HOME/.fonts/cavim"
  cp "$dest"/fonts/*.ttf "$HOME/.fonts/cavim/"
  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f "$HOME/.fonts" >/dev/null 2>&1 || echo "  fc-cache failed; gvim falls back to DejaVu Sans Mono"
  else
    echo "  fc-cache not found; gvim falls back to DejaVu Sans Mono until the font cache is updated"
  fi
fi

old=
for n in lvim lgvim lvimdiff lgvimdiff lview lv-doctor lv-selftest lv-format-check; do
  [ -L "$bindir/$n" ] && old="$old $n"
done
if [ -n "$old" ]; then
  echo
  echo "NOTE: commands of the version before the rename to Cavim are still in $bindir:"
  echo "  $old"
  echo "  They start the old version.  Its own uninstall.sh removes them"
  echo "  (usually ~/.local/lazyverilog/current/uninstall.sh)."
fi

# PATH: a block of our own in the start files of bash and csh/tcsh, replaced by
# the next install and removed by uninstall.sh.  The rest of a file stays as it
# is; it is written in place, so a link to it and its mode stay too, with a copy
# beside it meanwhile (a full disk must not cost the user this file).
rewrite() { # file, new contents
  cp -p "$1" "$1.cavim-old" || { rm -f "$1.cavim-old"; return 1; }
  if cat "$2" > "$1"; then rm -f "$1.cavim-old"
  else echo "  $1 could not be written: its old contents are in $1.cavim-old"; return 1; fi
}
mark="Cavim PATH ($prefix)"
# The file without our block; status 3 when the marks are not in pairs: then what
# is between them may be the user's, and the file is to be left alone.
without_block() { # file, start mark, end mark
  awk -v b="$2" -v e="$3" '
    $0 == b {if (skip) bad = 1; skip = 1}
    !skip {print}
    $0 == e {if (!skip) bad = 1; skip = 0}
    END {exit (skip || bad) ? 3 : 0}' "$1"
}
path_block() { # sh|csh
  # Command names of our own only need bindir somewhere in PATH.
  echo "# >>> $mark >>>"
  echo "# Written by install.sh and replaced by the next one: no lines of your own here."
  if [ "$1" = csh ]; then
    echo "switch (\":\${PATH}:\")"
    echo "case *:$bindir:*:"
    echo "  breaksw"
    echo "default:"
    echo "  setenv PATH \"$bindir:\${PATH}\""
    echo "  breaksw"
    echo "endsw"
  else
    echo "case \":\$PATH:\" in"
    echo "  *:\"$bindir\":*) ;;"
    echo "  *) export PATH=\"$bindir:\$PATH\" ;;"
    echo "esac"
  fi
  echo "# <<< $mark <<<"
}
in_rc=
add_path() { # file, sh|csh
  f="$HOME/$1"
  if [ -e "$f" ] && { [ ! -f "$f" ] || [ ! -r "$f" ] || [ ! -w "$f" ]; }; then
    echo "  skip $f (cannot be written)"
    return
  fi
  tmp=$(mktemp "${TMPDIR:-/tmp}/cavim-rc.XXXXXX") || return
  new=$(path_block "$2")
  done=0
  if [ ! -f "$f" ] || ! grep -qxF -e "# >>> $mark >>>" -e "# <<< $mark <<<" "$f"; then
    # Only added to; a last line without a newline gets one first.
    [ ! -s "$f" ] || [ -z "$(tail -c 1 "$f")" ] || new="
$new"
    echo "$new" >> "$f" && done=1
  elif without_block "$f" "# >>> $mark >>>" "# <<< $mark <<<" > "$tmp"; then
    echo "$new" >> "$tmp" && { cmp -s "$tmp" "$f" || rewrite "$f" "$tmp"; } && done=1
  elif [ $? -eq 3 ]; then
    rm -f "$tmp"
    echo "  skip $f: the lines '$mark' in it are not one start and one end;"
    echo "    remove them and the PATH lines between them by hand, then install again"
    return
  fi
  rm -f "$tmp"
  if [ "$done" -eq 0 ]; then
    echo "  skip $f (cannot be written)"
    return
  fi
  echo "  $f"
  in_rc="$in_rc $1"
}
if [ "$rc_path" -eq 1 ]; then
  case "$bindir$prefix" in
    *[!A-Za-z0-9_./@%+,=-]*) echo "== PATH: $bindir has characters the shells read differently; not written" ;;
    *)
      echo "== PATH: $bindir in the start files"
      login=$(basename "${SHELL:-sh}")
      if [ -e "$HOME/.bashrc" ] || [ "$login" = bash ]; then add_path .bashrc sh; fi
      # tcsh reads ~/.tcshrc and, only without one, ~/.cshrc.
      if [ -e "$HOME/.tcshrc" ]; then add_path .tcshrc csh; fi
      if [ -e "$HOME/.cshrc" ]; then add_path .cshrc csh
      elif [ ! -e "$HOME/.tcshrc" ]; then
        case "$login" in csh|tcsh) add_path .cshrc csh ;; esac
      fi ;;
  esac
fi

case ":$PATH:" in
  *":$bindir:"*) in_path=1 ;;
  *) in_path=0 ;;
esac
if [ -n "$in_rc" ]; then
  echo
  echo "New terminals find the commands.  In this one, once:"
  case "$in_rc" in *bashrc*) echo "  bash    : source ~/.bashrc" ;; esac
  case "$in_rc" in
    *tcshrc*) echo "  csh/tcsh: source ~/.tcshrc; rehash" ;;
    *cshrc*)  echo "  csh/tcsh: source ~/.cshrc; rehash" ;;
  esac
elif [ "$in_path" -eq 0 ]; then
  echo
  echo "NOTE: $bindir is not in PATH.  Add it:"
  echo "  bash/sh : echo 'export PATH=\"$bindir:\$PATH\"' >> ~/.bashrc"
  echo "  csh/tcsh: echo 'setenv PATH \"$bindir:\$PATH\"' >> ~/.cshrc   (then: rehash)"
fi

if [ "$doctor" -eq 1 ]; then
  echo
  "$dest/bin/cavim-doctor" || true
fi
echo
[ "$src" = "$dest" ] || echo "Not needed any more: $src"
older=$(cd "$prefix" && for d in cavim-el7-* lazyverilog-el7-*; do
  if [ -f "$d/VERSION" ] && [ "$d" != "$ver" ]; then du -sm "$d" 2>/dev/null | awk '{printf "  %s MB  ", $1}'; echo "$prefix/$d"; fi
done)
if [ -n "$older" ]; then
  echo "Earlier versions, to go back to; delete those that you do not need:"
  echo "$older"
fi
echo "Installed $ver.  Start with: cavim your_file.sv"
echo "Optional full self-test (about 2 minutes; not run by install): cavim-selftest"
echo "First steps: $prefix/current/docs/QUICKSTART.md"
