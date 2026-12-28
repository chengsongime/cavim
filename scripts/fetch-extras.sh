#!/usr/bin/env bash
# Fetch the pinned extra Vim plugins and tools (scripts/extras/pins.sh), apply
# our patches (scripts/extras/patches/<name>/*.patch) and lay them out as:
#
#   DEST/pack/cavim/opt/<plugin>/   Vim packages, loaded by autoload/cavim/extras.vim
#   DEST/bin/{fzf,rg}                     static executables
#   DEST/licenses/<tool>/                 their licence texts
#   DEST/fonts/*.ttf                      JetBrains Mono (installed to ~/.fonts)
#   DEST/EXTRAS_VERSION                   what was fetched
#
# usage: scripts/fetch-extras.sh [DEST]     (default: $ROOT/build/extras)
# DEST must not exist yet (nothing is deleted; trash an old DEST to refetch).
# env: BUILD_DIR  download cache (default: $ROOT/build)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST=${1:-$ROOT/build/extras}
CACHE="${BUILD_DIR:-$ROOT/build}/cache"
# shellcheck source=extras/pins.sh
. "$ROOT/scripts/extras/pins.sh"
# shellcheck source=extras/fetch.sh
. "$ROOT/scripts/extras/fetch.sh"

if [ -e "$DEST" ]; then
  echo "$DEST already exists; trash it first to refetch" >&2
  exit 1
fi
mkdir -p "$CACHE/plugins" "$CACHE/tools" "$(dirname "$DEST")"
STAGE=$(mktemp -d "$(dirname "$DEST")/.extras-stage.XXXXXX")
PACK="$STAGE/pack/cavim/opt"
mkdir -p "$PACK" "$STAGE/bin"

for n in "${EXTRAS[@]}"; do
  repo="$CACHE/plugins/$n" sha=${X_COMMIT[$n]}
  # Some upstream histories contain old commits with malformed timezones;
  # skip fsck for these read-only mirrors (content is pinned by commit id).
  git_() { git -c fetch.fsckObjects=false -c transfer.fsckObjects=false "$@"; }
  [ -d "$repo/.git" ] || git_ clone -q "${X_REPO[$n]}" "$repo"
  git -C "$repo" cat-file -e "$sha^{commit}" 2>/dev/null || git_ -C "$repo" fetch -q origin
  git -C "$repo" cat-file -e "$sha^{commit}" || { echo "$n: commit $sha not found" >&2; exit 1; }
  mkdir -p "$PACK/$n"
  # shellcheck disable=SC2086
  git -C "$repo" archive "$sha" -- ${X_PATHS[$n]} | tar -x -C "$PACK/$n"
  for p in "$ROOT/scripts/extras/patches/$n"/*.patch; do
    [ -f "$p" ] || continue
    # A patch that fits a few lines further leaves a *.orig otherwise.
    patch -s -p1 --no-backup-if-mismatch -d "$PACK/$n" < "$p" || { echo "$n: patch failed: $p" >&2; exit 1; }
    echo "  $n: applied $(basename "$p")"
  done
  if [ -d "$PACK/$n/doc" ]; then
    vim -Nu NONE -i NONE -es -c "helptags $PACK/$n/doc" -c 'qall!' </dev/null || true
  fi
  echo "$n: ${X_REPO[$n]} $sha" >> "$STAGE/EXTRAS_VERSION"
done

for t in "${TOOLS[@]}"; do
  tgz="$CACHE/tools/$(basename "${T_URL[$t]}")"
  cv_fetch "${T_URL[$t]}" "$tgz" "${T_SHA[$t]}" || exit 1
  tar -xzf "$tgz" -O "${T_MEMBER[$t]}" > "$STAGE/bin/$t"
  chmod 0755 "$STAGE/bin/$t"
  for l in ${T_LICENSES[$t]}; do
    mkdir -p "$STAGE/licenses/$t"
    tar -xzf "$tgz" -O "$l" > "$STAGE/licenses/$t/$(basename "$l")"
  done
  echo "$t: ${T_URL[$t]}" >> "$STAGE/EXTRAS_VERSION"
done

zip="$CACHE/tools/$(basename "$FONT_URL")"
cv_fetch "$FONT_URL" "$zip" "$FONT_SHA" || exit 1
mkdir -p "$STAGE/fonts" "$STAGE/licenses/JetBrainsMono"
unzip -q -j -o "$zip" $FONT_FILES -d "$STAGE/fonts"
unzip -q -j -o "$zip" $FONT_LICENSES -d "$STAGE/licenses/JetBrainsMono"
echo "font: $FONT_URL" >> "$STAGE/EXTRAS_VERSION"

mv "$STAGE" "$DEST"
echo "extras ready: $DEST"
