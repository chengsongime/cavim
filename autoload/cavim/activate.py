# activate.py WINDOW-ID: ask the window manager to give that window the focus,
# as a pager does.  Run by cavim#verdi#raise().
#
# Vim's foreground() asks with the time of the last key or click in gvim.
# After working in Verdi that is older than Verdi's, so focus stealing
# prevention refuses: GNOME Shell leaves the keyboard in Verdi, metacity
# leaves gvim behind it, and a minimized gvim only gets a notification.
# Here the request carries the X server's current time and says "pager".
# Python 2.6+ or 3, libX11 through ctypes: nothing to install on RHEL 7.
import ctypes
import sys

PROPERTY_CHANGE = 1 << 22


class ClientMessage(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('send_event', ctypes.c_int),
                ('display', ctypes.c_void_p), ('window', ctypes.c_ulong), ('message_type', ctypes.c_ulong),
                ('format', ctypes.c_int), ('l', ctypes.c_long * 5), ('pad', ctypes.c_long * 24)]


class PropertyEvent(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('send_event', ctypes.c_int),
                ('display', ctypes.c_void_p), ('window', ctypes.c_ulong), ('atom', ctypes.c_ulong),
                ('time', ctypes.c_ulong), ('pad', ctypes.c_long * 24)]


class X(object):
    def __init__(self):
        self.x = x = ctypes.cdll.LoadLibrary('libX11.so.6')
        P, U, L, I = ctypes.c_void_p, ctypes.c_ulong, ctypes.c_long, ctypes.c_int
        x.XOpenDisplay.restype = P
        x.XOpenDisplay.argtypes = [ctypes.c_char_p]
        x.XDefaultRootWindow.restype = U
        x.XDefaultRootWindow.argtypes = [P]
        x.XInternAtom.restype = U
        x.XInternAtom.argtypes = [P, ctypes.c_char_p, I]
        x.XCreateSimpleWindow.restype = U
        x.XCreateSimpleWindow.argtypes = [P, U, I, I, I, I, I, U, U]
        x.XSelectInput.argtypes = [P, U, L]
        x.XChangeProperty.argtypes = [P, U, U, U, I, I, ctypes.c_char_p, I]
        x.XWindowEvent.argtypes = [P, U, L, P]
        x.XSendEvent.argtypes = [P, U, I, L, P]
        x.XSync.argtypes = [P, I]
        x.XFree.argtypes = [P]
        x.XGetWindowProperty.argtypes = [P, U, U, L, L, I, U, ctypes.POINTER(U), ctypes.POINTER(I),
                                         ctypes.POINTER(U), ctypes.POINTER(U), ctypes.POINTER(P)]
        self.d = x.XOpenDisplay(None)
        if not self.d:
            sys.exit('activate.py: cannot open display')
        self.root = x.XDefaultRootWindow(self.d)

    def atom(self, name):
        return self.x.XInternAtom(self.d, name.encode('ascii'), 0)

    def longs(self, window, name):
        """The 32-bit values of a property, [] when it is not set."""
        kind, fmt = ctypes.c_ulong(), ctypes.c_int()
        n, after, data = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.c_void_p()
        self.x.XGetWindowProperty(self.d, window, self.atom(name), 0, 4096, 0, 0, ctypes.byref(kind),
                                  ctypes.byref(fmt), ctypes.byref(n), ctypes.byref(after), ctypes.byref(data))
        if not data.value:
            return []
        out = []
        if fmt.value == 32:
            array = ctypes.cast(data, ctypes.POINTER(ctypes.c_ulong))
            out = [array[i] & 0xffffffff for i in range(n.value)]
        self.x.XFree(data)
        return out

    def now(self):
        """The server's time, from the event a property change causes."""
        w = self.x.XCreateSimpleWindow(self.d, self.root, 0, 0, 1, 1, 0, 0, 0)
        self.x.XSelectInput(self.d, w, PROPERTY_CHANGE)
        self.x.XChangeProperty(self.d, w, self.atom('CV_TIME'), 31, 8, 0, b'x', 1)
        event = PropertyEvent()
        self.x.XWindowEvent(self.d, w, PROPERTY_CHANGE, ctypes.byref(event))
        return event.time

    def ask(self, window, message, *values):
        """Send a request to the window manager."""
        event = ClientMessage()
        event.type, event.window, event.format = 33, window, 32
        event.message_type = self.atom(message)
        for i, value in enumerate(values):
            event.l[i] = value
        self.x.XSendEvent(self.d, self.root, 0, 0x180000, ctypes.byref(event))
        self.x.XSync(self.d, 0)

    def activate(self, window):
        here = self.longs(self.root, '_NET_CURRENT_DESKTOP')
        there = self.longs(window, '_NET_WM_DESKTOP')
        # metacity does not follow a window to its workspace by itself.
        if here and there and there != here and there[0] != 0xffffffff:
            self.ask(self.root, '_NET_CURRENT_DESKTOP', there[0], self.now())
        self.ask(window, '_NET_ACTIVE_WINDOW', 2, self.now(), 0)


if __name__ == '__main__':
    X().activate(int(sys.argv[1], 0))
