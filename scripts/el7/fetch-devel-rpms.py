#!/usr/bin/env python3
"""Download the exact CentOS 7.9 -devel RPMs listed in devel-rpms.txt.

Runs on an internet-connected host.  Looks each package up in the vault
"os" and "updates" repositories (x86_64 first, noarch second) and saves the
RPM into OUT_DIR.  Already-downloaded files are kept.  Every file must have the
sha256 of the manifest; OUT_DIR/SHA256SUMS lists them for build-vim.sh.

usage: fetch-devel-rpms.py OUT_DIR [MANIFEST]
       fetch-devel-rpms.py --pin [MANIFEST]    print the manifest with the sha256
                                               of the repository's own index
"""
import gzip
import hashlib
import os
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET

VAULT = "https://vault.centos.org/7.9.2009"
REPOS = ["os", "updates"]
NS = {"c": "http://linux.duke.edu/metadata/common",
      "r": "http://linux.duke.edu/metadata/repo"}


def fetch(url):
    with urllib.request.urlopen(url, timeout=120) as r:
        return r.read()


def index(repo):
    base = f"{VAULT}/{repo}/x86_64/"
    repomd = ET.fromstring(fetch(base + "repodata/repomd.xml"))
    href = None
    for d in repomd.findall("r:data", NS):
        if d.get("type") == "primary":
            href = d.find("r:location", NS).get("href")
    primary = ET.fromstring(gzip.decompress(fetch(base + href)))
    out = {}
    for p in primary.findall("c:package", NS):
        name = p.find("c:name", NS).text
        arch = p.find("c:arch", NS).text
        v = p.find("c:version", NS)
        key = (name, f"{v.get('ver')}-{v.get('rel')}", arch)
        c = p.find("c:checksum", NS)
        sha = c.text if c.get("type") == "sha256" else ""
        out[key] = (base + p.find("c:location", NS).get("href"), sha)
    return out


def pin(manifest, idx):
    for line in open(manifest):
        f = line.split("#", 1)[0].split()
        if not f:
            print(line, end="")
            continue
        hit = idx.get((f[0], f[1], "x86_64")) or idx.get((f[0], f[1], "noarch"))
        if not hit or not hit[1]:
            sys.exit(f"no sha256 for {f[0]}-{f[1]}")
        print(f"{f[0]:<20} {f[1]:<22} {hit[1]}")


def main():
    args = sys.argv[1:]
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = args.pop(0)
    manifest = args[0] if args else os.path.join(here, "devel-rpms.txt")
    idx = {}
    for repo in REPOS:
        idx.update(index(repo))
    if out_dir == "--pin":
        return pin(manifest, idx)
    wanted = []
    with open(manifest) as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                wanted.append(line.split())
    os.makedirs(out_dir, exist_ok=True)
    missing, sums = [], []
    for name, vr, sha in wanted:
        hit = idx.get((name, vr, "x86_64")) or idx.get((name, vr, "noarch"))
        if not hit:
            missing.append(f"{name}-{vr}")
            continue
        dst = os.path.join(out_dir, os.path.basename(hit[0]))
        if not os.path.exists(dst):
            data = fetch(hit[0])
            with open(dst + ".part", "wb") as f:
                f.write(data)
            os.replace(dst + ".part", dst)
        with open(dst, "rb") as f:
            got = hashlib.sha256(f.read()).hexdigest()
        if got != sha:
            sys.exit(f"{dst}: sha256 {got}, not {sha} (devel-rpms.txt)")
        sums.append(f"{sha}  {os.path.basename(dst)}\n")
        print("ok  ", os.path.basename(dst))
    if missing:
        print("MISSING:", " ".join(missing), file=sys.stderr)
        sys.exit(1)
    with open(os.path.join(out_dir, "SHA256SUMS"), "w") as f:
        f.writelines(sorted(sums))


if __name__ == "__main__":
    main()
