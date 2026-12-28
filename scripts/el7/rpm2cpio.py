#!/usr/bin/env python3
"""Minimal rpm2cpio: write the decompressed cpio payload of an RPM to stdout.

usage: rpm2cpio.py FILE.rpm | cpio -idm
"""
import gzip
import lzma
import shutil
import struct
import subprocess
import sys


def skip_header(f, align):
    magic = f.read(8)
    if magic[:3] != b"\x8e\xad\xe8":
        raise SystemExit("bad rpm header magic")
    nindex, hsize = struct.unpack(">II", f.read(8))
    size = nindex * 16 + hsize
    if align:
        size += (8 - size % 8) % 8
    f.seek(size, 1)


def main():
    with open(sys.argv[1], "rb") as f:
        if f.read(4) != b"\xed\xab\xee\xdb":
            raise SystemExit("not an rpm")
        f.seek(96)
        skip_header(f, align=True)   # signature header
        skip_header(f, align=False)  # main header
        start = f.tell()
        head = f.read(6)
        f.seek(start)
        out = sys.stdout.buffer
        if head.startswith(b"\xfd7zXZ"):
            shutil.copyfileobj(lzma.LZMAFile(f), out)
        elif head.startswith(b"\x1f\x8b"):
            shutil.copyfileobj(gzip.GzipFile(fileobj=f), out)
        elif head.startswith(b"\x28\xb5\x2f\xfd"):
            out.flush()
            subprocess.run(["zstd", "-dc"], stdin=f, stdout=out, check=True)
        else:
            raise SystemExit("unknown payload compression")


if __name__ == "__main__":
    main()
