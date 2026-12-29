#!/usr/bin/env python3
"""Verdict of the speed gate (compare.sh): compare.py [--certain] LIMITS DIR OLD NEW

DIR has PROJECT.old.N, PROJECT.new.N (compare.vim) and PROJECT.typing.N.json
(latency.py) of the runs N.  Fails when an action took more than twice the time
and 50 ms more in two pairs, does not come to its end any more, or is over its
limit in two runs of the new bundle, or finds nothing in two pairs where the old
one found something (a fast failure is no success); when the server's median peak is above 1.2
times the old one or above its limit; when typing is over its limit in two runs.
The last line is the result.

--certain, after two of three pairs: ends with 0 only when a third could not make it
fail, whatever it brings.  Every finding needs two runs, so there may be none in
either; the median of three numbers is not above the higher of two of them.
"""
import collections, glob, json, os, re, statistics, sys

certain = sys.argv[1] == "--certain"
limits_file, where, old, new = sys.argv[1 + certain:]
limits, peaks, typing = [], {}, 0.0
for line in open(limits_file):
    f = line.split()
    if not f or f[0].startswith("#"):
        continue
    if f[0] == "peak":
        peaks[f[1]] = float(f[2])
    elif f[0] == "typing":
        typing = float(f[1])
    else:
        pat, ms = line.rsplit(None, 1)
        limits.append((re.compile(pat.strip()), None if ms == "-" else float(ms)))
fail = []


def read(name):
    out = collections.OrderedDict()
    for line in open(name):
        m = re.match(r"(server peak MB) +([\d.]+)$", line) or re.match(r"(.{30}) +(-?[\d.]+) +(-?[\d.]+)  (.*)", line)
        if m and m[1] == "server peak MB":
            out[m[1]] = (float(m[2]), "")
        elif m:
            out[m[1].strip()] = (float(m[3]), m[4])
    return out


def ok(run, name):
    return name in run and run[name][0] >= 0 and not run[name][1].startswith("'EXC") and not run[name][1].startswith("EXC")


def empty(run, name):
    return ok(run, name) and run[name][1].strip() in ("0", "''")


show = lambda v: " ".join("%8.0f" % x if x is not None else "       -" for x in v)
for project in sorted({os.path.basename(f).split(".")[0] for f in glob.glob(where + "/*.old.*[0-9]")}):
    runs = {w: [read(f) for f in sorted(glob.glob("%s/%s.%s.*[0-9]" % (where, project, w)))] for w in ("old", "new")}
    if not runs["new"] or len(runs["old"]) != len(runs["new"]):
        fail.append("%s: %d old and %d new runs" % (project, len(runs["old"]), len(runs["new"])))
        continue
    need = 1 if certain else min(2, len(runs["new"]))
    names = list(collections.OrderedDict.fromkeys(n for r in runs["new"] + runs["old"] for n in r if n != "server peak MB"))
    print("\n%s, ms (median of its rounds); old = %s, new = %s" % (project, old, new))
    width = 9 * len(runs["old"])
    print("%-26s %*s %*s  %s" % ("", width - 1, "old", width - 1, "new", "limit"))
    for n in names:
        limit = next((ms for pat, ms in limits if pat.search(n)), None)
        o, w = [[r[n][0] if ok(r, n) else None for r in runs[k]] for k in ("old", "new")]
        notes = []
        if sum(b is None and a is not None for a, b in zip(o, w)) >= need:
            notes.append("does not come to its end")
        if sum(ok(a, n) and not empty(a, n) and empty(b, n) for a, b in zip(runs["old"], runs["new"])) >= need:
            notes.append("finds nothing any more")
        if sum(a is not None and b is not None and b > 2 * a + 50 for a, b in zip(o, w)) >= need:
            notes.append("slower than 2 x old + 50 ms")
        if limit and sum(b is not None and b > limit for b in w) >= need:
            notes.append("over %.0f ms" % limit)
        elif not notes and (certain or all(a is None for a in o)) and any(b is None for b in w):
            notes.append("does not come to its end")
        info = [r[n][1] for k in ("old", "new") for r in runs[k] if ok(r, n)]
        extra = "" if len(set(info)) < 2 or n.startswith("start") else "  answers: " + ", ".join(sorted(set(info)))[:90]
        print("%-26s %s %s  %5s%s%s" % (n, show(o), show(w), "%.0f" % limit if limit else "-", "  <== " + ", ".join(notes) if notes else "", extra))
        fail += ["%s, %s: %s" % (project, n, x) for x in notes]
    o, w = [[r.get("server peak MB", (None,))[0] for r in runs[k]] for k in ("old", "new")]
    limit, note = peaks.get(project), []
    if None in o + w:
        note.append("not measured in every run")
    else:
        a, b = (min(o), max(w)) if certain else (statistics.median(o), statistics.median(w))
        if b > 1.2 * a:
            note.append("%.0f MB, more than 1.2 x %.0f MB" % (b, a))
        if limit and b > limit:
            note.append("%.0f MB, over %.0f MB" % (b, limit))
    print("%-26s %s %s  %5s%s" % ("server peak MB", show(o), show(w), "%.0f" % limit if limit else "-", "  <== " + ", ".join(note) if note else ""))
    fail += ["%s, server peak: %s" % (project, x) for x in note]
    keys = []
    for f in sorted(glob.glob("%s/%s.typing.*.json" % (where, project))):
        keys.append(json.load(open(f)).get("typing", [0, 0, None])[2])
    if len(keys) != len(runs["new"]) or None in keys:
        fail.append("%s, typing: not measured in every run" % project)
    else:
        bad = sum(k > typing for k in keys) >= need
        print("%-26s %s %s  %5.0f%s" % ("typing, 95 of 100 keys", " " * (width - 1), " ".join("%8.1f" % k for k in keys), typing, "  <== over the limit" if bad else ""))
        if bad:
            fail.append("%s, typing: over %.0f ms" % (project, typing))
print()
for f in fail:
    print("FAIL " + f)
print("speed: %s against %s" % ("FAIL, %d findings" % len(fail) if fail else "ok", old))
sys.exit(bool(fail))
