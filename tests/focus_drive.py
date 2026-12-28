# focus_drive.py ACTIVATE.PY use WIN | move WIN DESKTOP | desktop N | state WIN
# For test_verdi_focus: real X input (XTest) and window manager state.
import ctypes
import os
import sys
import time
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(sys.argv[1])))
from activate import X
x, op, args = X(), sys.argv[2], [int(a, 0) for a in sys.argv[3:]]
if op == 'use':  # activate the window, then really press a key in it
    x.activate(args[0])
    for i in range(50):
        if x.longs(x.root, '_NET_ACTIVE_WINDOW')[:1] == [args[0]]:
            break
        time.sleep(0.1)
    time.sleep(0.3)
    t = ctypes.cdll.LoadLibrary('libXtst.so.6')
    x.x.XStringToKeysym.restype = ctypes.c_ulong
    code = x.x.XKeysymToKeycode(ctypes.c_void_p(x.d), ctypes.c_ulong(x.x.XStringToKeysym(b'Escape')))
    for down in (1, 0):
        t.XTestFakeKeyEvent(ctypes.c_void_p(x.d), code, down, ctypes.c_ulong(0))
    x.x.XSync(x.d, 0)
    time.sleep(0.3)
elif op == 'move':
    x.ask(args[0], '_NET_WM_DESKTOP', args[1], 2)
elif op == 'desktop':
    x.ask(x.root, '_NET_CURRENT_DESKTOP', args[0], x.now())
elif op == 'state':  # focused window, top window, current workspace
    print('%d %d %d' % ((x.longs(x.root, '_NET_ACTIVE_WINDOW') or [0])[0],
                        (x.longs(x.root, '_NET_CLIENT_LIST_STACKING') or [0])[-1],
                        (x.longs(x.root, '_NET_CURRENT_DESKTOP') or [0])[0]))
