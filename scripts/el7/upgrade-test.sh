#!/usr/bin/env bash
# Gate: from the version before to this one and back, as a user does it, with
# nothing lost: settings, favourites, undo, accepted lint messages, the user's
# own lines in ~/.bashrc.  Runs in the acceptance VM; the
# last line is the result.
#
#   upgrade-test.sh OLD.tar.gz NEW.tar.gz DIR
#
# The home of the test is a fresh DIR/home.XXXXXX, which stays.  "Back" is the
# old version's own install.sh, from where it was installed.
#
# Environment:
#   CV_UPGRADE_VIM  a Vim of this machine, where the bundled one does not start
#                   (not el7): it opens the project instead, cavim-doctor is
#                   not run, and the result says so
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ $# -eq 3 ] || { echo "usage: upgrade-test.sh OLD.tar.gz NEW.tar.gz DIR" >&2; exit 2; }
old_tgz="$(readlink -f "$1")" new_tgz="$(readlink -f "$2")" dir="$(cd "$3" && pwd)" || exit 1
session=${CV_UPGRADE_SESSION:-$HERE/upgrade-session.vim}
HOME="$(mktemp -d "$dir/home.XXXXXX")"; export HOME
echo "HOME=$HOME"
export SHELL=/bin/bash TMPDIR="$HOME/tmp" LANG="${LANG:-en_US.UTF-8}"
unset XDG_CACHE_HOME XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME CAVIM_LSP CAVIM_PACKPATH
mkdir "$TMPDIR" "$HOME/unpacked"
bad=0
fault() { bad=$((bad + 1)); echo "BAD $*"; }

# What the user has: a start file, settings, a small project.
printf '%s\n' '# my own line' 'alias ll="ls -l"' > "$HOME/.bashrc"
printf '%s\n' "let g:cavim = {'lint_all_confirm_files': 7}" 'set scrolloff=7' > "$HOME/.vimrc"
mkdir -p "$HOME/proj/rtl"
cat > "$HOME/proj/rtl/top.sv" <<'V'
module top(input logic clk, input logic sig_a, output logic sig_b);
  logic sig_c;
  leaf u_one(.clk(clk), .d(sig_a), .q(sig_c));
  leaf u_two(.clk(clk), .d(sig_c), .q(sig_b));
endmodule
V
cat > "$HOME/proj/rtl/leaf.sv" <<'V'
module leaf(input logic clk, input logic d, output logic q);
  always_ff @(posedge clk) q <= d;
  cell_x u_x(.a(d));
endmodule
module cell_x(input logic a);
endmodule
V
printf 'rtl/top.sv\nrtl/leaf.sv\n' > "$HOME/proj/filelist.f"
cat > "$HOME/proj/lazyverilog.toml" <<'V'
[design]
vcode = "filelist.f"
top = "top"
[format]
indent_size = 2
[lint.naming]
enable = true
module_pattern = "^[A-Z][A-Z0-9_]*$"
V
cp "$HOME/proj/rtl/top.sv" "$HOME/first.sv"
own() { cd "$HOME" && { sed '/^# >>> Cavim PATH/,/^# <<< Cavim PATH/d' .bashrc; cat .vimrc proj/lazyverilog.toml proj/filelist.f; } | sha256sum; }
before="$(own)"

name() { tar -tzf "$1" | head -1 | cut -d/ -f1; }
old="$(name "$old_tgz")" new="$(name "$new_tgz")"
[ -n "$old" ] && [ -n "$new" ] && [ "$old" != "$new" ] || { echo "upgrade: not checked, two different bundles are needed ($old, $new)"; exit 1; }
for f in "$old_tgz" "$new_tgz"; do tar -xzf "$f" -C "$HOME/unpacked" || { echo "upgrade: not checked, cannot unpack $f"; exit 1; }; done

version() { # number of the session, bundle, install.sh
  local n=$1 b=$2 log="$HOME/session$1.log" cur="$HOME/.local/cavim/current"
  echo "== $n: $b"
  if ! "$3" --no-doctor > "$HOME/install$n.log" 2>&1; then fault "$b: install.sh failed"; tail -5 "$HOME/install$n.log"; return; fi
  [ "$(readlink "$cur")" = "$b" ] || fault "current is $(readlink "$cur"), not $b"
  local first=
  if grep -q '>>> \$mark >>>' "$3"; then
    [ "$(grep -c '^# >>> Cavim PATH' "$HOME/.bashrc")" = 1 ] || fault "not one PATH block in .bashrc"
  else
    first=$HOME/bin:   # a version that asked the user to set PATH
  fi
  # As a new terminal has it.
  PATH="$first$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -c '. ~/.bashrc; echo "$PATH"')"
  export PATH
  [ "$(readlink -f "$(command -v cavim)")" = "$(readlink -f "$HOME/.local/cavim/$b/bin/cavim")" ] || fault "cavim starts $(readlink -f "$(command -v cavim)")"
  local start=(cavim -f --not-a-term)   # -f: gvim must not go to the background
  if [ -z "${CV_UPGRADE_VIM:-}" ]; then
    cavim-doctor > "$HOME/doctor$n.log" 2>&1 && echo "ok doctor" || { fault "$b: cavim-doctor"; grep FAIL "$HOME/doctor$n.log"; }
  else
    # The bundle's own files, but the runtime files that fit this Vim.
    start=(env VIMRUNTIME="$("$CV_UPGRADE_VIM" --clean -es -c 'call writefile([$VIMRUNTIME], "/dev/stdout")' -c 'qall!')" \
      VIM="$cur/vim/share/vim" PATH="$HOME/.local/cavim/$b/bin:$PATH" "$CV_UPGRADE_VIM" --not-a-term --cmd "source $cur/vim/share/vim/vimrc")
  fi
  : > "$log"
  (cd "$HOME/proj" && UP_STEP=$n UP_OUT=$log UP_FIRST=$HOME/first.sv timeout -k 5 300 "${start[@]}" -S "$session" < /dev/null > "$HOME/screen$n.log" 2>&1)
  cat "$log"
  grep -qx 'done' "$log" || fault "$b: the session did not come to its end ($HOME/screen$n.log)"
  bad=$((bad + $(grep -c '^BAD' "$log")))
  # Each version starts with the index that the one before wrote.
  [ -n "$(find "$HOME/proj/.cache/lazyverilog/index" -type f -print -quit 2>/dev/null)" ] || fault "$b: no index cache in the project"
}
version 1 "$old" "$HOME/unpacked/$old/install.sh"
version 2 "$new" "$HOME/unpacked/$new/install.sh"
version 3 "$old" "$HOME/.local/cavim/$old/install.sh"
[ "$(own)" = "$before" ] || fault "the user's own files changed"
[ -d "$HOME/.local/cavim/$new" ] || fault "$new is gone after going back"

how=; [ -z "${CV_UPGRADE_VIM:-}" ] || how=" (with the Vim of this machine, without cavim-doctor)"
if [ "$bad" -eq 0 ]; then echo "upgrade: ok, $old, $new and back$how"; exit 0; fi
echo "upgrade: FAIL, $bad findings, $old, $new and back$how"
exit 1
