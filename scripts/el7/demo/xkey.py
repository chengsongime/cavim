# xkey.py "ctrl+j" "f" "shift+y" "click:354,110" ... : real X key and mouse
# events through XTest (python 2.6+ or 3, ctypes; libX11 and libXtst as on
# CentOS 7).  Capital letters need shift+<letter>; key names are X keysyms
# (Return, Escape, colon, Tab, ...).  move:X,Y moves the pointer (without a
# window manager the keyboard focus follows it), click:X,Y / rclick:X,Y press
# button 1 / 3 there, sleep:SECONDS waits, text:STRING types a string
# (letters, digits, space and common punctuation; shift added as needed).
import ctypes, sys, time
x = ctypes.cdll.LoadLibrary('libX11.so.6'); t = ctypes.cdll.LoadLibrary('libXtst.so.6')
x.XOpenDisplay.restype = ctypes.c_void_p
x.XStringToKeysym.argtypes = [ctypes.c_char_p]
d = ctypes.c_void_p(x.XOpenDisplay(None))
if not d.value:
    sys.exit('xkey.py: cannot open display')
def code(name):
    return x.XKeysymToKeycode(d, x.XStringToKeysym(name.encode('ascii')))
PUNCT = {' ': 'space', '.': 'period', ',': 'comma', '-': 'minus', '_': 'shift+minus',
         ':': 'shift+semicolon', ';': 'semicolon', '/': 'slash', '(': 'shift+9', ')': 'shift+0',
         '=': 'equal', "'": 'apostrophe', '"': 'shift+apostrophe', '[': 'bracketleft',
         ']': 'bracketright', '#': 'shift+3', '!': 'shift+1', '<': 'shift+comma', '>': 'shift+period'}
def text_keys(text):
    out = []
    for ch in text:
        if ch.isalpha() and ch.isupper():
            out.append('shift+' + ch.lower())
        elif ch.isalnum():
            out.append(ch)
        else:
            out.append(PUNCT[ch])
    return out
args = []
for k in sys.argv[1:]:
    args.extend(text_keys(k[5:]) if k.startswith('text:') else [k])
for k in args:
    if ':' in k and k.split(':')[0] in ('move', 'click', 'rclick', 'sleep'):
        op, arg = k.split(':', 1)
        if op == 'sleep':
            time.sleep(float(arg)); continue
        px, py = [int(v) for v in arg.split(',')]
        t.XTestFakeMotionEvent(d, -1, px, py, 0); x.XFlush(d); time.sleep(0.15)
        if op != 'move':
            b = 1 if op == 'click' else 3
            t.XTestFakeButtonEvent(d, b, 1, 0); x.XFlush(d); time.sleep(0.05)
            t.XTestFakeButtonEvent(d, b, 0, 0)
        x.XFlush(d); time.sleep(0.3)
        continue
    parts = k.split('+')
    mods = [{'ctrl': 'Control_L', 'shift': 'Shift_L', 'alt': 'Alt_L'}[m] for m in parts[:-1]]
    for m in mods: t.XTestFakeKeyEvent(d, code(m), 1, 0)
    c = code(parts[-1]); t.XTestFakeKeyEvent(d, c, 1, 0); t.XTestFakeKeyEvent(d, c, 0, 0)
    for m in reversed(mods): t.XTestFakeKeyEvent(d, code(m), 0, 0)
    x.XFlush(d); time.sleep(0.08)
