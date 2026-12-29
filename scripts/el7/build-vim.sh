#!/usr/bin/env bash
# Build a relocatable Vim/gvim (GTK2) on CentOS 7 without root.
#
# Run INSIDE a CentOS 7 machine that has gcc, make and the stock runtime libs
# (gtk2, X11, ncurses).  The -devel RPMs are not installed; we unpack them into
# a private sysroot (fetched on a networked host by fetch-devel-rpms.py).
#
# usage: build-vim.sh RPM_DIR VIM_TARBALL OUT_DIR
#   RPM_DIR  has the rpms and the SHA256SUMS that fetch-devel-rpms.py wrote.
#   OUT_DIR  receives bin/vim and share/vim/vim92 (relocatable: the launcher
#   sets $VIM / $VIMRUNTIME, so the prefix compiled in does not matter), and
#   build-info.txt with the hashes of what went in and came out; make-bundle.sh
#   checks it.
# pins.sh and vim-patches/ must be beside this script.
set -euo pipefail

# shellcheck source=pins.sh
. "$(dirname "${BASH_SOURCE[0]}")/pins.sh"
PATCHES=$(cd "$(dirname "${BASH_SOURCE[0]}")/vim-patches" && pwd)
RPM_DIR=$(cd "$1" && pwd)
TARBALL=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
OUT_DIR=$(mkdir -p "$3" && cd "$3" && pwd)
WORK=${WORK:-$(pwd)/vim-build}

echo "$VIM_SHA256  $TARBALL" | sha256sum -c --status || { echo "$TARBALL is not $VIM_TAG of pins.sh" >&2; exit 1; }
( cd "$RPM_DIR" && sha256sum -c --quiet SHA256SUMS ) || { echo "$RPM_DIR does not match its SHA256SUMS" >&2; exit 1; }
[ "$(ls "$RPM_DIR"/*.rpm | wc -l)" -eq "$(wc -l < "$RPM_DIR/SHA256SUMS")" ] \
  || { echo "$RPM_DIR has rpms that are not in its SHA256SUMS" >&2; exit 1; }

SYS=$WORK/sysroot
mkdir -p "$SYS" "$WORK/src"

echo "== unpack devel RPMs into $SYS"
( cd "$SYS" && for r in "$RPM_DIR"/*.rpm; do rpm2cpio "$r" | cpio -idmu --quiet; done )

# devel RPMs ship lib*.so -> lib*.so.N.M relative symlinks whose targets live
# in the system /usr/lib64.  Point the dangling ones there.
for l in "$SYS"/usr/lib64/*.so; do
  [ -L "$l" ] || continue
  [ -e "$l" ] && continue
  t=$(readlink "$l")
  ln -sfn "/usr/lib64/$(basename "$t")" "$l"
done

export PKG_CONFIG_SYSROOT_DIR=$SYS
STUBS=$WORK/pc-stubs
mkdir -p "$STUBS"
export PKG_CONFIG_LIBDIR=$SYS/usr/lib64/pkgconfig:$SYS/usr/share/pkgconfig:$STUBS
# Some .pc files pull in indirect deps Vim never links directly (cairo -> egl,
# gl, libdrm ...).  Satisfy those with empty stubs; the real libs are found at
# run time through the DT_NEEDED entries of libcairo etc.
for _ in $(seq 40); do
  miss=$(pkg-config --print-errors --cflags --libs gtk+-2.0 2>&1 >/dev/null \
         | sed -n "s/^Package '\([^']*\)', required by .*/\1/p" | head -1 || true)
  [ -z "$miss" ] && break
  echo "  stub .pc for $miss"
  printf 'Name: %s\nDescription: stub\nVersion: 99\nLibs:\nCflags:\n' "$miss" > "$STUBS/$miss.pc"
done
pkg-config --exists gtk+-2.0 || { pkg-config --print-errors gtk+-2.0; exit 1; }

echo "== configure"
rm -rf "$WORK/src/vim"
mkdir -p "$WORK/src/vim"
tar -xzf "$TARBALL" -C "$WORK/src/vim" --strip-components=1
cd "$WORK/src/vim"
for p in "$PATCHES"/*.patch; do
  patch -p1 --fuzz=0 < "$p" || { echo "$p does not fit $VIM_TAG" >&2; exit 1; }
done
CFLAGS="-O2 -std=gnu99 -I$SYS/usr/include" \
LDFLAGS="-L$SYS/usr/lib64 -Wl,-rpath-link,$SYS/usr/lib64" \
./configure \
  --prefix=/opt/cavim/vim \
  --with-features=huge \
  --enable-gui=gtk2 \
  --with-x \
  --x-includes="$SYS/usr/include" \
  --x-libraries=/usr/lib64 \
  --enable-multibyte \
  --enable-terminal \
  --disable-netbeans \
  --disable-canberra \
  --disable-libsodium \
  --disable-nls \
  --with-tlib=ncurses \
  --with-compiledby='cavim el7 bundle' \
  --with-modified-by='Cavim (licenses/vim-patches)' \
  > "$WORK/configure.log" 2>&1 || { tail -40 "$WORK/configure.log"; exit 1; }
grep -E 'GTK|checking --enable-gui' "$WORK/configure.log" | tail -5

echo "== make"
jobs=$(nproc); [ "$jobs" -le 8 ] || jobs=8   # the VM has little memory
make -j"$jobs" > "$WORK/make.log" 2>&1 || { tail -40 "$WORK/make.log"; exit 1; }

echo "== install to $OUT_DIR"
make install DESTDIR="$WORK/dest" > "$WORK/install.log" 2>&1
rm -rf "$OUT_DIR/bin" "$OUT_DIR/share"
mkdir -p "$OUT_DIR/bin" "$OUT_DIR/share"
cp -a "$WORK/dest/opt/cavim/vim/bin/vim" "$OUT_DIR/bin/vim"
cp -a "$WORK/dest/opt/cavim/vim/share/vim" "$OUT_DIR/share/vim"
strip "$OUT_DIR/bin/vim"
# :version shows the compile lines, with the directory of this build in them:
# /build instead, filled up with slashes (or cut) to the same length.
FROM=$WORK perl -pi -e 'BEGIN { $f = $ENV{FROM}; $t = substr("/build" . "/" x length($f), 0, length($f)) } s/\Q$f\E/$t/g' "$OUT_DIR/bin/vim"

"$OUT_DIR/bin/vim" --version | sed -n '1,2p' > "$OUT_DIR/VIM_VERSION"
{
  echo "vim: $VIM_TAG, $VIM_SHA256"
  echo "patches: $(vim_patches_id "$PATCHES")"
  echo "rpms: $(cut -d' ' -f1 "$RPM_DIR/SHA256SUMS" | rpms_id)"
  echo "built on: $(cat /etc/redhat-release 2>/dev/null || uname -sr), $(gcc --version | head -1)"
  echo "sha256: $(cd "$OUT_DIR" && sha256sum bin/vim)"
} > "$OUT_DIR/build-info.txt"

echo "== check"
"$OUT_DIR/bin/vim" --version | sed -n '1,3p'
"$OUT_DIR/bin/vim" --version | grep -oE '[+-](GUI_GTK2|gui|channel|job|vim9script|terminal|timers)\b' | tr '\n' ' '; echo
ldd "$OUT_DIR/bin/vim" | grep 'not found' && { echo "unresolved libs" >&2; exit 1; }
echo "ok"
