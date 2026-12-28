#!/usr/bin/env bash
# Install the dependencies for cavim on this machine.
# Safe to re-run: existing files are kept, nothing is deleted.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "[1/4] Vim / gvim"
if ! command -v gvim >/dev/null 2>&1; then
  echo "  gvim missing; installing vim-gtk3 (needs sudo)..."
  sudo apt-get install -y vim-gtk3
else
  echo "  gvim: $(gvim --version | head -1)"
fi

echo "[2/4] yegappan/lsp client"
# the commit and our patches the bundle ships (scripts/extras/pins.sh,
# scripts/extras/patches/lsp/)
LSP_DIR="$HOME/.vim/pack/plugins/opt/lsp"
if [ ! -d "$LSP_DIR" ]; then
  # shellcheck source=extras/pins.sh
  . "$ROOT/scripts/extras/pins.sh"
  mkdir -p "$(dirname "$LSP_DIR")"
  git clone -q "${X_REPO[lsp]}" "$LSP_DIR"
  git -C "$LSP_DIR" checkout -q "${X_COMMIT[lsp]}"
  for p in "$ROOT/scripts/extras/patches/lsp"/*.patch; do
    [ -f "$p" ] || continue
    patch -s -p1 -d "$LSP_DIR" < "$p"
    echo "  applied $(basename "$p")"
  done
else
  echo "  already present: $LSP_DIR (the tests use the patched copy in build/extras)"
fi

echo "[3/4] lazyverilog-lsp server binary"
BIN="$HOME/.local/bin/lazyverilog-lsp"
if [ ! -x "$BIN" ]; then
  mkdir -p "$HOME/.local/bin"
  curl -L -sS -o "$BIN" \
    https://github.com/lazyverilog/LazyVerilog/releases/download/v2.3.2/lazyverilog-lsp-v2.3.2-linux-x64-static
  chmod +x "$BIN"
else
  echo "  already present: $BIN"
fi

echo "[4/4] link this plugin into Vim's package directory"
mkdir -p "$HOME/.vim/pack/plugins/start"
old="$HOME/.vim/pack/plugins/start/lazyverilog-gvim"   # the link's name before the rename
if [ -L "$old" ] && [ ! -e "$HOME/.vim/pack/plugins/start/cavim" ]; then
  mv "$old" "$HOME/.vim/pack/plugins/start/cavim"
fi
ln -sfn "$ROOT" "$HOME/.vim/pack/plugins/start/cavim"
echo "  $HOME/.vim/pack/plugins/start/cavim -> $ROOT"

if ! grep -q 'packadd lsp' "$HOME/.vimrc" 2>/dev/null; then
  echo
  echo "Add this line to ~/.vimrc:  packadd lsp"
fi

echo "done. Run '$ROOT/scripts/run-tests.sh' to verify."
