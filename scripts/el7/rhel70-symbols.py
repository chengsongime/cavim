#!/usr/bin/env python3
"""Write rhel70-symbols.txt: what the RHEL 7.0 system libraries export.

usage: rhel70-symbols.py CACHE_DIR > scripts/el7/rhel70-symbols.txt

Runs on a networked host with binutils and cpio.  Downloads the rpms of
rhel70-rpms.txt into CACHE_DIR (kept for the next time), checks their sha256
and lists the dynamic symbols.  check-abi.sh reads the result; it only has to be
made again when Vim is linked with one more library.

Format: "lib NAME RPM", then for each symbol version "ver VERSION" ("ver -":
without one) followed by lines of names.
"""
import collections
import hashlib
import os
import subprocess
import sys
import tempfile
import textwrap
import urllib.request

BASE = "https://vault.centos.org/7.0.1406/os/x86_64/Packages/"
HERE = os.path.dirname(os.path.abspath(__file__))


def fetch(rpm, sha, cache):
    path = os.path.join(cache, rpm)
    if not os.path.exists(path):
        with urllib.request.urlopen(BASE + rpm, timeout=300) as r:
            data = r.read()
        with open(path + ".part", "wb") as f:
            f.write(data)
        os.replace(path + ".part", path)
    with open(path, "rb") as f:
        got = hashlib.sha256(f.read()).hexdigest()
    if got != sha:
        sys.exit(f"{rpm}: sha256 {got}, not {sha}")
    return path


def symbols(lib):
    env = dict(os.environ, LC_ALL="C")
    out = subprocess.run(["nm", "-D", "--defined-only", "--with-symbol-versions", lib],
                         env=env, capture_output=True, text=True, check=True).stdout
    by = collections.defaultdict(set)
    for line in out.splitlines():
        kind, name = line.split()[-2:]
        name, _, ver = name.replace("@@", "@").partition("@")
        if kind != "A" and ver != "GLIBC_PRIVATE":
            by[ver or "-"].add(name)
    if not by:
        sys.exit(f"no symbols in {lib}")
    return by


def main():
    cache = sys.argv[1]
    os.makedirs(cache, exist_ok=True)
    print("# Written by scripts/el7/rhel70-symbols.py from the rpms of rhel70-rpms.txt.")
    for line in open(os.path.join(HERE, "rhel70-rpms.txt")):
        if line.startswith("#") or not line.strip():
            continue
        rpm, sha, *libs = line.split()
        path = fetch(rpm, sha, cache)
        tree = tempfile.mkdtemp(prefix="rpm.", dir=cache)
        cpio = subprocess.run([sys.executable, "-I", os.path.join(HERE, "rpm2cpio.py"), path],
                              capture_output=True, check=True).stdout
        subprocess.run(["cpio", "-idm", "--quiet", "--no-absolute-filenames"], cwd=tree, input=cpio, check=True)
        for lib in libs:
            found = [p for p in (f"{tree}/usr/lib64/{lib}", f"{tree}/lib64/{lib}") if os.path.exists(p)]
            if not found:
                sys.exit(f"{rpm} has no {lib}")
            print(f"lib {lib} {rpm}")
            for ver, names in sorted(symbols(found[0]).items()):
                print(f"ver {ver}")
                print(textwrap.fill(" ".join(sorted(names)), 118, break_long_words=False, break_on_hyphens=False))


if __name__ == "__main__":
    main()
