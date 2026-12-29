#!/usr/bin/env bash
# Assemble the offline Cavim Vim bundle for CentOS/RHEL 7 workstations.
#
# Runs on an internet-connected host.  The Vim build comes from build-vim.sh,
# which must run inside CentOS 7 (see docs/BUILD.md).
#
# usage: scripts/el7/make-bundle.sh VIM_DIR [OUT_DIR]
#   VIM_DIR  output dir of build-vim.sh (contains bin/vim, share/vim/vim92)
#   OUT_DIR  where the tarball is written (default: $ROOT/dist), with the source
#            package of its glibc beside it: a release has both (LGPL)
# env:
#   BUILD_DIR      download cache + staging (default: $ROOT/build)
#   CV_SERVER_DIR  server tools built by build-server.sh: bin/ and
#                  build-info.txt (default: $BUILD_DIR/server-el7)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HERE="$ROOT/scripts/el7"
VIM_DIR=$(cd "$1" && pwd)
OUT_DIR=${2:-$ROOT/dist}
BUILD_DIR=${BUILD_DIR:-$ROOT/build}
CACHE="$BUILD_DIR/cache"
mkdir -p "$CACHE" "$OUT_DIR"
OUT_DIR=$(cd "$OUT_DIR" && pwd)

# ---- pinned inputs ---------------------------------------------------------
# The server tools are our own build of upstream LazyVerilog plus our patches
# (scripts/el7/build-server.sh).
CV_SERVER_DIR=${CV_SERVER_DIR:-$BUILD_DIR/server-el7}
CV_TOOLS="lazyverilog-lsp lazyverilog-fmt lazyverilog-lint lazyverilog-rtltree"
GLIBC_LIBS="ld-linux-x86-64.so.2 libc.so.6 libm.so.6 libpthread.so.0 libdl.so.2 librt.so.1
  libnss_files.so.2 libnss_dns.so.2 libresolv.so.2"

# shellcheck source=pins.sh
. "$HERE/pins.sh"
# shellcheck source=../extras/fetch.sh
. "$ROOT/scripts/extras/fetch.sh"

echo "== inputs"
# Without the list only general words would be looked for (sanitize.sh).
[ -s "${CV_PRIVATE_WORDS:-$ROOT/build/private-words.txt}" ] \
  || { echo "no private words: ${CV_PRIVATE_WORDS:-$ROOT/build/private-words.txt} is missing or empty" >&2; exit 1; }
[ -x "$VIM_DIR/bin/vim" ] && [ -d "$VIM_DIR/share/vim/vim92" ] \
  || { echo "VIM_DIR lacks bin/vim or share/vim/vim92" >&2; exit 1; }
# The Vim is the one that build-vim.sh made from the pinned source and rpms.
vi="$VIM_DIR/build-info.txt"
[ -f "$vi" ] || { echo "missing $vi (rerun build-vim.sh)" >&2; exit 1; }
(cd "$VIM_DIR" && sed -n 's/^sha256: //p' build-info.txt | sha256sum -c --status) \
  || { echo "$VIM_DIR/bin/vim does not match its build-info.txt" >&2; exit 1; }
grep -qxF "vim: $VIM_TAG, $VIM_SHA256" "$vi" || { echo "$VIM_DIR is not $VIM_TAG of pins.sh (rerun build-vim.sh)" >&2; exit 1; }
grep -qxF "patches: $(vim_patches_id "$HERE/vim-patches")" "$vi" || { echo "$VIM_DIR was not built with vim-patches (rerun build-vim.sh)" >&2; exit 1; }
grep -qxF "rpms: $(awk '!/^#/ && NF {print $3}' "$HERE/devel-rpms.txt" | rpms_id)" "$vi" \
  || { echo "$VIM_DIR was not built with the rpms of devel-rpms.txt" >&2; exit 1; }
for t in $CV_TOOLS; do
  [ -x "$CV_SERVER_DIR/bin/$t" ] || { echo "missing $CV_SERVER_DIR/bin/$t (run build-server.sh)" >&2; exit 1; }
done
[ -f "$CV_SERVER_DIR/build-info.txt" ] || { echo "missing $CV_SERVER_DIR/build-info.txt" >&2; exit 1; }
(cd "$CV_SERVER_DIR/bin" && grep '^sha256: ' ../build-info.txt | sed 's/^sha256: //' | sha256sum -c --status) \
  || { echo "$CV_SERVER_DIR/bin does not match its build-info.txt" >&2; exit 1; }
sed 's/^/  server /' "$CV_SERVER_DIR/build-info.txt" | head -2
cv_fetch "$GLIBC_URL" "$CACHE/$GLIBC_RPM" "$GLIBC_SHA" || exit 1
cv_fetch "$GLIBC_SRC_URL" "$CACHE/$GLIBC_SRC_RPM" "$GLIBC_SRC_SHA" || exit 1

PLUG_SHA=$(git -C "$ROOT" rev-parse --short HEAD)
{ git -C "$ROOT" diff --quiet HEAD -- . ':!reference' \
  && [ -z "$(git -C "$ROOT" ls-files -o --exclude-standard -- . ':!reference' ':!.vscode')" ]; } \
  || PLUG_SHA="$PLUG_SHA-dirty"
[ -f "$VIM_DIR/VIM_VERSION" ] || { echo "VIM_DIR/VIM_VERSION missing (rerun build-vim.sh)" >&2; exit 1; }
VIM_VER=$(tr '\n' ' ' < "$VIM_DIR/VIM_VERSION")
NAME="cavim-el7-$(date +%Y%m%d)-$PLUG_SHA"

echo "== stage $NAME"
# Fresh one-shot staging dirs (nothing is deleted by this script).  On the
# disk, not in /tmp: 4,000 files a time once used up the inodes of the tmpfs.
mkdir -p "$BUILD_DIR/stage"
STAGE=$(mktemp -d "$BUILD_DIR/stage/bundle.XXXXXX")
B="$STAGE/$NAME"
mkdir -p "$B"/{bin,libexec,server/glibc,vim}

# Vim
# Without what nobody needs here (18 MB): vim-leave-out.py says what.
RT=share/vim/vim92
python3 -I "$HERE/vim-leave-out.py" "$VIM_DIR/$RT" "$HERE/vim-languages.txt" > "$STAGE/left-out.txt"
mapfile -t LEFT < "$STAGE/left-out.txt"
[ "${#LEFT[@]}" -gt 500 ] || { echo "vim-leave-out.py: only ${#LEFT[@]} files" >&2; exit 1; }
tar -C "$VIM_DIR" --anchored --no-wildcards "${LEFT[@]/#/--exclude=$RT/}" -c bin share VIM_VERSION | tar -x -C "$B/vim"
awk -F'\t' 'NR == FNR { gone[$1] = 1; next } !($2 in gone)' <(sed -n 's|^doc/||p' "$STAGE/left-out.txt") \
  "$VIM_DIR/$RT/doc/tags" > "$B/vim/$RT/doc/tags"
cp "$vi" "$B/vim/BUILD-INFO.txt"
cp "$HERE/bundle/system-vimrc" "$B/vim/share/vim/vimrc"
cp "$HERE/bundle/system-gvimrc" "$B/vim/share/vim/gvimrc"
VF="$B/vim/share/vim/vimfiles/pack/cavim"
mkdir -p "$VF/start" "$VF/opt"

# extra plugins (pack/cavim/opt/*: the yegappan/lsp client, and the
# plugins loaded by autoload/cavim/extras.vim)
# and their static tools (fzf, rg), pinned in scripts/extras/pins.sh
EX="$STAGE/extras"
BUILD_DIR="$BUILD_DIR" "$ROOT/scripts/fetch-extras.sh" "$EX"
cp -a "$EX"/pack/cavim/opt/. "$VF/opt/"
mkdir -p "$B/tools" "$B/licenses"
cp -a "$EX"/bin/. "$B/tools/"
cp -a "$EX"/licenses/. "$B/licenses/"
mkdir -p "$B/fonts"
cp -a "$EX"/fonts/. "$B/fonts/"

# this plugin: the working tree as git sees it (tracked + untracked, minus
# ignored files), without the upstream snapshot and the bundle tooling, so a
# -dirty build contains exactly what was tested.  The notes for developing,
# building and releasing it stay here too: a user of the bundle has no use for
# them.
INTERNAL=(README.md docs/assets docs/BUILD.md scripts/el7 scripts/perf/compare.py tests/test_sanitize.vim .vscode)
# (What only our development repository has.)
if [ -f "$ROOT/scripts/internal.txt" ]; then mapfile -t -O "${#INTERNAL[@]}" INTERNAL < "$ROOT/scripts/internal.txt"; fi
mkdir -p "$VF/start/cavim"
git -C "$ROOT" ls-files -z -c -o --exclude-standard -- . "${INTERNAL[@]/#/:!}" \
  | (cd "$ROOT" && xargs -0 tar -c) | tar -x -C "$VF/start/cavim"
# The manuals, where a user looks for them (README.txt and install.sh name it).
ln -s vim/share/vim/vimfiles/pack/cavim/start/cavim/docs "$B/docs"

# server tools + glibc 2.28
# The other tools are links to lazyverilog-lsp, one program (build-server.sh).
for t in $CV_TOOLS; do
  if [ -L "$CV_SERVER_DIR/bin/$t" ]; then ln -s "$(readlink "$CV_SERVER_DIR/bin/$t")" "$B/server/$t"
  else install -m 0755 "$CV_SERVER_DIR/bin/$t" "$B/server/$t"; fi
done
install -m 0644 "$CV_SERVER_DIR/build-info.txt" "$B/server/BUILD-INFO.txt"
G=$(mktemp -d "$BUILD_DIR/stage/glibc.XXXXXX")
python3 -I "$HERE/rpm2cpio.py" "$CACHE/$GLIBC_RPM" | (cd "$G" && cpio -idm --quiet)
for l in $GLIBC_LIBS; do
  cp -L "$G/usr/lib64/$l" "$B/server/glibc/$l"
done

# licence texts: ours, and of what is in the server directory.  A server that was
# built before build-server.sh took all of them gets the rest from bundle/licenses.
L="$B/licenses"
mkdir -p "$L/glibc" "$L/lazyverilog"
cp "$G"/usr/share/licenses/glibc/* "$L/glibc/"
cp "$HERE"/bundle/licenses/*.txt "$L/lazyverilog/"
cp "$CV_SERVER_DIR"/licenses/* "$L/lazyverilog/"
cp "$ROOT/LICENSE" "$L/Cavim.txt"
cp "$ROOT/licenses/VIM-LICENSE.txt" "$L/"
mkdir "$L/vim-patches"
cp "$HERE"/vim-patches/*.patch "$L/vim-patches/"
cp "$HERE/bundle/licenses-README.txt" "$L/README.txt"

# launchers
cp "$HERE"/bundle/libexec/* "$B/libexec/"
cp "$HERE"/bundle/install.sh "$HERE"/bundle/uninstall.sh "$HERE"/bundle/README.txt "$B/"
chmod +x "$B"/libexec/* "$B"/*.sh
ln -s ../libexec/vim-run "$B/bin/cavim"
mkdir "$B/libexec/inside"
for n in vim gvim vimdiff gvimdiff view; do ln -s ../vim-run "$B/libexec/inside/$n"; done
for t in $CV_TOOLS; do
  ln -s ../libexec/glibc-run "$B/bin/$t"
  ln -s ../libexec/glibc-run "$B/bin/cavim-${t#lazyverilog-}"
done
for t in "$B"/tools/*; do ln -s "../tools/$(basename "$t")" "$B/bin/$(basename "$t")"; done
ln -s ../libexec/cavim-doctor "$B/bin/cavim-doctor"
ln -s ../libexec/cavim-selftest "$B/bin/cavim-selftest"
ln -s ../libexec/cavim-format-check "$B/bin/cavim-format-check"

cat > "$B/VERSION" <<EOF
bundle: $NAME
cavim: $PLUG_SHA
cavim tools: $(sed -n 's/^source: //p' "$CV_SERVER_DIR/build-info.txt") (built in $(sed -n 's/^image: //p' "$CV_SERVER_DIR/build-info.txt"), run with bundled $GLIBC_RPM)
vim: $VIM_VER
$(sed 's/^/extra /' "$EX/EXTRAS_VERSION")
built: $(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

# What patch leaves behind when a patch does not fit exactly.
left=$(find "$B" -name '*.orig' -o -name '*.rej')
[ -z "$left" ] || { printf 'left by patch:\n%s\n' "$left" >&2; exit 1; }

echo "== private data"
# The fixtures of the tests as one file (scripts/run-tests.sh unpacks it), 1000 small
# ones take 5 MB on a disk.  Cleaned first: in an archive it only looks.
mv "$VF/start/cavim/testdata" "$STAGE/testdata"
"$HERE/sanitize.sh" "$STAGE/testdata"
tar -C "$STAGE" --owner=0 --group=0 --numeric-owner --sort=name -czf "$VF/start/cavim/testdata.tar.gz" testdata
"$HERE/sanitize.sh" "$B"

echo "== tar"
# (A promise to the users, docs/BUNDLE.md: what makes it larger is decided, not overlooked.)
size=$(du -sk "$B" | cut -f1)
echo "unpacked: $((size / 1024)) MB"
[ "$size" -le $((60 * 1024)) ] || { echo "the unpacked bundle is larger than 60 MB" >&2; exit 1; }
# Without the login name of who built it.
tar -C "$STAGE" --owner=0 --group=0 --numeric-owner --sort=name -czf "$OUT_DIR/$NAME.tar.gz" "$NAME"
"$HERE/sanitize.sh" --check "$OUT_DIR/$NAME.tar.gz"
(cd "$OUT_DIR" && sha256sum "$NAME.tar.gz" > "$NAME.tar.gz.sha256")
cp "$CACHE/$GLIBC_SRC_RPM" "$OUT_DIR/$GLIBC_SRC_RPM"
ls -l "$OUT_DIR/$NAME.tar.gz" "$OUT_DIR/$GLIBC_SRC_RPM"
cat "$B/VERSION"
