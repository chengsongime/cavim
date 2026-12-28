"""Vim in a pseudo terminal, for test_idle.vim: type, rest longer than
'updatetime', type again.  Vim collects garbage only while it waits for a key,
which a test with its input from /dev/null never does.
usage: idle_edit.py VIM VIMRC FILE EDITS; prints what became of Vim."""
import fcntl
import os
import pty
import select
import struct
import sys
import termios
import time

vim, vimrc, path, edits = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
pid, fd = pty.fork()
if pid == 0:
    os.environ['TERM'] = 'xterm'
    # An EDA tool's Python sets these for itself.
    os.environ.pop('LD_LIBRARY_PATH', None)
    os.environ.pop('PYTHONHOME', None)
    os.execvp(vim, [vim, '-Nu', vimrc, '-i', 'NONE', '-c', 'set updatetime=100 nomore', path])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 40, 120, 0, 0))


def rest(seconds, until=None):
    seen = b''
    end = time.time() + seconds
    while time.time() < end and not (until and until()):
        if select.select([fd], [], [], 0.02)[0]:
            try:
                seen += os.read(fd, 65536)
            except OSError:
                return False
    return True


def typed(keys):
    try:
        os.write(fd, keys)
        return True
    except OSError:
        return False


# The client is attached once it has registered its listener.
flag = path + '.ready'
ready = ":call timer_start(50, {t -> empty(getbufvar(1, 'LspListenerIds', [])) ? 0 : writefile([], '%s')}, {'repeat': 400})\r" % flag
alive = rest(1) and typed(ready.encode()) and rest(20, lambda: os.path.exists(flag))
done = 0
while alive and done < edits:
    alive = typed(b'ggOwire w%d;' % done) and rest(0.1) and typed(b'\x1b') and rest(0.45)
    done += alive
if alive:
    alive = typed(b':w\r') and rest(1)
    typed(b':qall!\r')
    rest(10, lambda: os.waitid(os.P_PID, pid, os.WEXITED | os.WNOHANG | os.WNOWAIT) is not None)
gone, status = os.waitpid(pid, os.WNOHANG)
if not gone:
    os.kill(pid, 9)
    os.waitpid(pid, 0)
print('attached %d, edits %d, signal %d' % (os.path.exists(flag), done, status & 127))
