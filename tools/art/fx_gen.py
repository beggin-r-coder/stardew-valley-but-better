#!/usr/bin/env python3
"""
Combat effect sprite sheets for The Verdant Wilds (original, procedural).

  slash.png       4 frames  64x64   light swing trail (crescent sweeping clockwise)
  slash_wide.png  4 frames  96x96   heavy swing trail
  spark.png       4 frames  24x24   impact star
  ring.png        4 frames  48x48   level-up / discovery shockwave

Same 48 px/m density as everything else; hard pixel edges, 4-tone ramp, 2x2 dither on
the fading tail. Frames are laid out horizontally.

Usage: python3 tools/art/fx_gen.py [--out assets/fx]
"""
import argparse
import math
import os

import numpy as np
from PIL import Image

RAMP = [(255, 255, 246), (246, 236, 196), (214, 222, 236), (150, 172, 214)]
BAYER = np.array([[0, 2], [3, 1]]) / 4.0


def slash_frame(size, k, n, thick=0.22):
    """Crescent from angle a0 to a1 (screen space, 0 = right/east, clockwise)."""
    img = np.zeros((size, size, 4), np.uint8)
    c = (size - 1) / 2.0
    r_out = size * 0.47
    sweep = [(-80, 10), (-80, 70), (-40, 85), (20, 90)][k]
    fade = [1.0, 1.0, 0.75, 0.45][k]
    yy, xx = np.mgrid[0:size, 0:size]
    dx, dy = xx - c, yy - c
    r = np.hypot(dx, dy)
    ang = np.degrees(np.arctan2(dy, dx))
    a0, a1 = sweep
    t = np.clip((ang - a0) / max(a1 - a0, 1), 0, 1)  # 0 tail .. 1 head
    inside = (ang >= a0) & (ang <= a1)
    w = thick * size * (0.25 + 0.75 * t)              # thicker toward the leading edge
    band = inside & (r <= r_out) & (r >= r_out - w)
    depth = (r_out - r) / np.maximum(w, 1e-3)          # 0 outer edge .. 1 inner edge
    tone = np.where(depth < 0.35, 0, np.where(depth < 0.65, 1, np.where(depth < 0.85, 2, 3)))
    tone = np.minimum(tone + (t < 0.35) + (t < 0.15), 3)
    keep = band & ((t * fade) > BAYER[yy % 2, xx % 2] * 0.9)
    for i, col in enumerate(RAMP):
        m = keep & (tone == i)
        img[m, :3] = col
        img[m, 3] = 255
    return img


def spark_frame(size, k):
    img = np.zeros((size, size, 4), np.uint8)
    c = size // 2
    L = [5, 10, 8, 4][k]
    w = [1, 1, 1, 0][k]
    for d in range(-L, L + 1):
        for s in range(-w, w + 1):
            for x, y in ((c + d, c + s), (c + s, c + d)):
                if 0 <= x < size and 0 <= y < size:
                    tone = 0 if abs(d) < L * 0.4 else (1 if abs(d) < L * 0.75 else 2)
                    img[y, x, :3] = RAMP[tone]
                    img[y, x, 3] = 255
    if k in (1, 2):
        for d in range(-L // 2, L // 2 + 1):
            for x, y in ((c + d, c + d), (c + d, c - d)):
                img[y, x, :3] = RAMP[1 if abs(d) < L * 0.3 else 2]
                img[y, x, 3] = 255
    return img


def ring_frame(size, k):
    img = np.zeros((size, size, 4), np.uint8)
    c = (size - 1) / 2.0
    yy, xx = np.mgrid[0:size, 0:size]
    r = np.hypot(xx - c, yy - c)
    R = [6, 12, 17, 21][k]
    th = [3, 3, 2, 1.5][k]
    band = np.abs(r - R) <= th
    keep = band & ([1.0, 1.0, 0.8, 0.5][k] > BAYER[yy % 2, xx % 2] * 0.95)
    tone = np.where(r > R, 0, 1)
    for i in (0, 1):
        m = keep & (tone == i)
        img[m, :3] = (255, 246, 190) if i == 0 else (240, 214, 120)
        img[m, 3] = 255
    return img


def sheet(frames):
    return Image.fromarray(np.concatenate(frames, axis=1), "RGBA")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/fx")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    sheet([slash_frame(64, k, 4) for k in range(4)]).save(os.path.join(a.out, "slash.png"))
    sheet([slash_frame(96, k, 4, 0.26) for k in range(4)]).save(os.path.join(a.out, "slash_wide.png"))
    sheet([spark_frame(24, k) for k in range(4)]).save(os.path.join(a.out, "spark.png"))
    sheet([ring_frame(48, k) for k in range(4)]).save(os.path.join(a.out, "ring.png"))
    print("fx written to", a.out)


if __name__ == "__main__":
    main()
