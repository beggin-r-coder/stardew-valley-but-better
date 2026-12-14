#!/usr/bin/env python3
"""Fetch one file out of Godot's export-template bundle (.tpz, ~1.2 GB) with HTTP
range requests, so CI and local builds only download the ~10 MB web template.

usage: fetch_web_template.py <godot-version e.g. 4.7> <member e.g. web_nothreads_release.zip> <out-file>
"""
import struct
import sys
import urllib.request
import zlib

BASE = "https://github.com/godotengine/godot/releases/download/{v}-stable/Godot_v{v}-stable_export_templates.tpz"


def fetch_range(url: str, start: int, end: int) -> bytes:
    req = urllib.request.Request(url, headers={"Range": f"bytes={start}-{end}"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def main() -> int:
    version, member, out = sys.argv[1], sys.argv[2], sys.argv[3]
    url = BASE.format(v=version)
    with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=60) as r:
        size = int(r.headers["Content-Length"])
    tail = fetch_range(url, max(0, size - 70000), size - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0:
        sys.exit("end of central directory not found")
    cd_size, cd_off = struct.unpack("<II", tail[eocd + 12:eocd + 20])
    if cd_off == 0xFFFFFFFF:  # zip64
        z = tail.rfind(b"PK\x06\x06")
        cd_size, cd_off = struct.unpack("<QQ", tail[z + 40:z + 56])
    cd = fetch_range(url, cd_off, cd_off + cd_size - 1)
    want = "templates/" + member
    p = 0
    while cd[p:p + 4] == b"PK\x01\x02":
        method, = struct.unpack("<H", cd[p + 10:p + 12])
        csize, usize = struct.unpack("<II", cd[p + 20:p + 28])
        nlen, elen, clen = struct.unpack("<HHH", cd[p + 28:p + 34])
        local_off, = struct.unpack("<I", cd[p + 42:p + 46])
        name = cd[p + 46:p + 46 + nlen].decode()
        if name == want:
            lh = fetch_range(url, local_off, local_off + 29)
            ln, le = struct.unpack("<HH", lh[26:30])
            start = local_off + 30 + ln + le
            data = fetch_range(url, start, start + csize - 1)
            if method == 8:
                data = zlib.decompress(data, -15)
            if len(data) != usize:
                sys.exit("size mismatch")
            with open(out, "wb") as f:
                f.write(data)
            print(f"{want}: {len(data)} bytes -> {out}")
            return 0
        p += 46 + nlen + elen + clen
    sys.exit(f"{want} not in bundle")


if __name__ == "__main__":
    sys.exit(main())
