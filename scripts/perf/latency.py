#!/usr/bin/env python3
"""Key-to-screen latency of real typing in Vim, in a pseudo terminal.

  latency.py FILE [--line N] [--vim VIM] [--profile OUT] [--settle S] [--json OUT]
             [--root PLUGIN]

Run from the project root, like scripts/perf/run-perf.sh.  Keys are sent at a
fixed pace whatever Vim does, as a person types; a key's latency is the time
from sending it to the first screen update after Vim took it, so a stall under
the fingers counts for every key that waited behind it.  "busy" lists the
longest stretches in which Vim could not take a key, typed or not.
"""
import argparse, fcntl, json, os, pty, select, struct, subprocess, sys, tempfile, termios, time

ap = argparse.ArgumentParser()
ap.add_argument('file')
ap.add_argument('--line', type=int, default=0)
ap.add_argument('--vim', default=os.environ.get('CV_VIM', 'vim'))
ap.add_argument('--profile')
ap.add_argument('--settle', type=float, default=3)
ap.add_argument('--pace', type=float, default=0.03)
ap.add_argument('--json')
ap.add_argument('--bare', action='store_true', help='no plugin, no server: what Vim itself costs')
ap.add_argument('--root', help='the plugin to measure (default: this checkout)')
a = ap.parse_args()

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(os.path.dirname(here))
tmp = tempfile.mkdtemp(prefix='cavim-lat.')
out = tmp + '/log'
env = dict(os.environ, LAT_OUT=out, TERM='xterm-256color', LAT_PROFILE=a.profile or '')
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 48, 150, 0, 0))
rc = 'NONE' if a.bare else (a.root or root) + '/tests/minimal.vim'
start = time.monotonic()
p = subprocess.Popen([a.vim, '-Nu', rc, '-i', 'NONE', '-n', '--cmd', 'set nomore',
                      '--cmd', 'syntax on | filetype plugin indent on',
                      '-c', 'source ' + here + '/latency.vim', a.file],
                     stdin=slave, stdout=slave, stderr=slave, env=env, start_new_session=True)
os.close(slave)
outs, sent = [], []          # output times; (phase, time, key) of every key
cpu = {}                     # phase: keys, ms Vim ran, ms it waited for a CPU


def pump(until):
    while True:
        left = until - time.monotonic()
        if left <= 0:
            return
        if select.select([master], [], [], left)[0]:
            try:
                os.read(master, 1 << 16)
            except OSError:
                return
            outs.append(time.monotonic())


def quiet(s):
    pump(time.monotonic() + s)


def marks():
    try:
        return dict(json.load(open(out + '.marks')))
    except (OSError, ValueError):
        return {}


def sched():
    """(ms Vim ran, ms it was ready to run but had no CPU)"""
    try:
        run, wait = open('/proc/%d/schedstat' % p.pid).read().split()[:2]
        return int(run) / 1e6, int(wait) / 1e6
    except (OSError, ValueError):
        return 0, 0


def keys(phase, seq, pace=None):
    before = sched()
    for k in seq:
        t = time.monotonic()
        sent.append((phase, t, k))
        os.write(master, k.encode())
        pump(t + (pace or a.pace))
    n, run, wait = cpu.get(phase, (0, 0, 0))
    after = sched()
    cpu[phase] = (n + len(seq), run + after[0] - before[0], wait + after[1] - before[1])


def cmd(c):
    keys(None, ':' + c + '\r', 0.01)
    quiet(0.4)


want = 'sourced' if a.bare else 'ready'
while want not in marks() and time.monotonic() - start < 40 and p.poll() is None:
    quiet(0.05)
quiet(0.5 if a.bare else a.settle)
if a.line:
    cmd(str(a.line))
t_type = time.monotonic()
text = 'assign u_sum_result = in_data_reg + cfg_offset_value & mode_enable_mask;'
for i in range(3):
    keys('typing', 'o' + text)
    keys('esc + move', '\x1b' + 'jjjjkkkk' * 5)
keys('normal edits', 'x' * 20 + 'jjkk' * 6)
quiet(1)
keys('scroll', '\x06' * 12 + '\x02' * 12 + 'j' * 40)
quiet(1)
cmd('call LatMark("write")')
cmd('silent write! ' + tmp + '/copy.v')
cmd('call LatMark("end")')
cmd('call LatSave()')
t = time.monotonic()
os.write(master, b':qa!\r')
while p.poll() is None and time.monotonic() - t < 15:
    quiet(0.05)
if p.poll() is None:
    p.kill()
if not os.path.exists(out):
    sys.exit('no log from Vim')

d = json.load(open(out))
m = dict(d['marks'])
res = {'open': round((outs[0] - start) * 1000, 1), 'ready': round((m.get('ready', start) - start) * 1000, 1)}
phases, oi, ki, lost = {}, 0, 0, 0
taken = d['keys']
for ph, ts, key in sent:
    # Vim also reports keys nobody typed (terminal replies, mappings)
    k = ki
    while k < len(taken) and (taken[k][1] != key or taken[k][0] < ts):
        k += 1
    if k == len(taken):
        lost += 1
        continue
    ki, tk = k + 1, taken[k][0]
    while oi < len(outs) and outs[oi] < tk:
        oi += 1
    if ph and oi < len(outs):
        phases.setdefault(ph, []).append(((outs[oi] - ts) * 1000, (tk - ts) * 1000))
if lost > 30:       # the keys after LatSave() are never seen
    print('warning: %d of %d keys not seen' % (lost, len(sent)))
# "waited" is the median share of it that passed before Vim took the key; "cpu"
# is what Vim computed per key and "no cpu" how long the machine kept it from
# running, both on average: compare "cpu" on a busy machine
print('%-14s %5s %7s %7s %7s %7s %6s %7s %7s %7s' % ('ms', 'keys', 'median', 'p95', 'p99', 'max', '>16ms', 'waited', 'cpu', 'no cpu'))
for ph, v in phases.items():
    waited = sorted(w for _, w in v)[len(v) // 2]
    v = sorted(x for x, _ in v)
    q = lambda f: v[min(len(v) - 1, int(len(v) * f))]
    row = [len(v), q(.5), q(.95), q(.99), v[-1], sum(x > 16 for x in v), waited] + [x / cpu[ph][0] for x in cpu[ph][1:]]
    res[ph] = [round(x, 2) for x in row]
    print('%-14s %5d %7.1f %7.1f %7.1f %7.1f %6d %7.1f %7.2f %7.2f' % tuple([ph] + row))
gaps = [(g * 1000, at) for at, g in d['gaps']]
load = sorted((g for g, at in gaps if at < t_type), reverse=True)
work = sorted((g for g, at in gaps if at >= t_type), reverse=True)
res['busy open'], res['busy work'] = [[round(x) for x in v[:6]] for v in (load, work)]
print('open %.0f, server ready %.0f; busy while opening %s; busy while working %s (%d gaps)' % (
    res['open'], res['ready'], res['busy open'], res['busy work'], len(work)))
bad = [x for x in d['messages'] if x.startswith('E') or 'Error' in x]
if bad:
    print('messages:', bad[:5])
if a.json:
    json.dump(res, open(a.json, 'w'))
