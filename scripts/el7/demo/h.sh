# Helpers for demo screenshots and real-key checks of cavim under Xvfb
# (screens and keys).  Source it from bash on the CentOS 7 box, after
# installing the bundle (cavim on PATH):
#
#   . scripts/el7/demo/h.sh
#   start rtl/chip_top.sv          # Xvfb :91 + gvim (server DEMO) on a fresh demo copy
#   keys '\<C-j>'                  # typed keys: mappings apply
#   X shift+colon v c s Return     # real X key events (XTest), as a person types
#   shot vcs                       # $CV_SHOT_DIR/vcs.xwd (convert to PNG on the host)
#   killdemo
#
# --remote-send keys are not remapped (Vim inserts them as if typed with
# :normal!), so a demo of a mapping (<C-j>, <leader>f, ...) must use keys()
# (feedkeys(..., 't')) or X; send()/ex() are for plain Ex commands only.
#
# Environment: CV_DEMO_SRC demo project to copy (default: demo/ of this
# checkout), CV_DEMO_WORK work copy (default /tmp/cv-demo-$USER),
# CV_SHOT_DIR screenshot directory (default: current directory),
# CV_DISPLAY X display number (default 91).
_h_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CV_DEMO_SRC=${CV_DEMO_SRC:-$_h_dir/../../../demo}
W=${CV_DEMO_WORK:-/tmp/cv-demo-$USER}
CV_SHOT_DIR=${CV_SHOT_DIR:-$PWD}
export DISPLAY=:${CV_DISPLAY:-91}

_h_wait() { for i in $(seq 30); do cavim --serverlist 2>/dev/null | grep -q DEMO && break; sleep 0.5; done; sleep 2; }
killdemo() {
  pkill -f "[v]im/bin/vim .*servername DEMO"
  for i in 1 2 3 4 5; do pgrep -f "[v]im/bin/vim .*servername DEMO" >/dev/null || break; sleep 1; done
  pkill -9 -f "[v]im/bin/vim .*servername DEMO"
}
start() {  # Xvfb (once) and a fresh gvim on a fresh copy of the demo
  pgrep -f "Xvfb $DISPLAY" >/dev/null || { setsid nohup Xvfb "$DISPLAY" -screen 0 1400x900x24 >/dev/null 2>&1 & sleep 2; }
  killdemo
  W=$(mktemp -d "${CV_DEMO_WORK:-/tmp/cv-demo-$USER}.XXXX") && cp -r "$CV_DEMO_SRC"/. "$W" && cd "$W" || return 1
  setsid nohup cavim -f --servername DEMO -geometry 150x46+0+0 "$@" >/dev/null 2>&1 &
  _h_wait
}
restart() {  # gvim again on the current work copy
  killdemo; cd "$W" || return 1
  setsid nohup cavim -f --servername DEMO -geometry 150x46+0+0 "$@" >/dev/null 2>&1 &
  _h_wait
}
send() { cavim --servername DEMO --remote-send "$1"; }
ex()   { cavim --servername DEMO --remote-send "<C-\\><C-N>:$1<CR>"; }
expr() { cavim --servername DEMO --remote-expr "$1"; }
keys() { cavim --servername DEMO --remote-expr "feedkeys(\"$1\", \"t\")" >/dev/null; }
X()    { python2 "$_h_dir/xkey.py" "$@"; }
shot() { sleep "${2:-1}"; mkdir -p "$CV_SHOT_DIR"; xwd -root -silent > "$CV_SHOT_DIR/$1.xwd"; }
