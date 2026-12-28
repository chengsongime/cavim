#!/usr/bin/env bash
# Record the README's animations: a real gvim under Xvfb, real key events.
#   scripts/el7/demo/readme/record.sh OUT_DIR DISPLAY_NUMBER SCENE...
# Scenes are in scenes.sh; copy OUT_DIR/*.gif to docs/assets/.  Several can run
# at once on different displays.  Needs Xvfb, xdotool, ffmpeg, JetBrains Mono.
set -u
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out=$1; export DISPLAY=:$2; name=CVREC$2; shift 2
CV_ROOT=${CV_ROOT:-$(cd "$H/../../../.." && pwd)}
CV_SERVER=${CV_SERVER:-$CV_ROOT/build/server-el7}
export CV_ROOT CV_SERVER
COLS=${COLS:-104} ROWS=${ROWS:-30}
export XDG_DATA_HOME; XDG_DATA_HOME=$(mktemp -d)
mkdir -p "$out"
Xvfb "$DISPLAY" -screen 0 1280x860x24 >/dev/null 2>&1 & XP=$!
trap 'kill $XP 2>/dev/null' EXIT
sleep 1
ex() { vim --servername "$name" --remote-expr "$1" 2>/dev/null; }
do_() { ex "execute('$1')" >/dev/null; }
t() { xdotool type --delay "${D:-70}" -- "$1"; }           # typed text
k() { xdotool key --delay 60 -- "$@"; }                     # keys
cmd() { k colon; t "$1"; sleep .5; k Return; }
until_() { for _ in $(seq 100); do [ "$(ex "$1")" = 1 ] && return; sleep .1; done; echo "$scene: no $1" >&2; }
start() {  # FILE: gvim on a fresh copy of the demo
  W=$(mktemp -d)/demo; cp -r "$CV_ROOT/demo" "$W"; cd "$W" || exit 1
  declare -F "prep_$scene" >/dev/null && "prep_$scene"
  gvim -f --servername "$name" -u "$H/rc.vim" -i NONE -geometry "${COLS}x${ROWS}+0+0" "$1" >/dev/null 2>&1 & GP=$!
  for _ in $(seq 60); do vim --serverlist 2>/dev/null | grep -q "$name" && break; sleep .2; done
  sleep 3
  win=$(xdotool search --onlyvisible --class gvim | tail -1); xdotool windowfocus "$win"
  xdotool mousemove 1279 859
}
rec() { eval "$(xdotool getwindowgeometry --shell "$win")"
  ffmpeg -loglevel error -y -f x11grab -framerate 12 -draw_mouse 0 -video_size "${WIDTH}x${HEIGHT}" -i "$DISPLAY+$X,$Y" "$out/$scene.mkv" </dev/null & FP=$!; sleep .8; }
stop() { sleep "${1:-2}"; kill -INT $FP; wait $FP 2>/dev/null
  ffmpeg -loglevel error -y -i "$out/$scene.mkv" -vf "mpdecimate,split[a][b];[a]palettegen=max_colors=64[p];[b][p]paletteuse=dither=none" -fps_mode vfr "$out/$scene.gif"
  ffmpeg -loglevel error -y -sseof -0.3 -i "$out/$scene.mkv" -frames:v 1 "$out/$scene-end.png"
  do_ 'qa!'; sleep .3; kill $GP 2>/dev/null; wait $GP 2>/dev/null; }
. "$H/scenes.sh"
for scene in "$@"; do "scene_$scene"; done
