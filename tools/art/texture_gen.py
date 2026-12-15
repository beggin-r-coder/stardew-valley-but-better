#!/usr/bin/env python3
"""
Seamless pixel-art material textures + UI skin generator.

All textures are authored at the global texel density of 48 texels / metre and
quantised to the shared palette ramps from character_gen.RAMPS so terrain,
structures, props and characters read as one world.

Outputs
  assets/textures/terrain/*.png      tileable 96x96 / 128x128 ground textures
  assets/textures/structures/*.png   planks, bricks, shingles, plaster, beams
  assets/ui/skin/*.png               9-slice panels, slots, buttons, touch controls

Usage: python3 tools/art/texture_gen.py
"""
from __future__ import annotations

import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import character_gen as cg  # noqa: E402

RNG = np.random.default_rng(1234)


def ramp(name):
    return np.array([cg.hex_rgb(c) for c in cg.RAMPS[name]], dtype=np.uint8)


def tile_noise(size, cells, seed):
    """Seamless smooth value noise in [0,1]."""
    r = np.random.default_rng(seed).random((cells, cells))
    y, x = np.mgrid[0:size, 0:size] / size * cells
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = x - x0
    fy = y - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cells
    y1 = (y0 + 1) % cells
    x0 %= cells
    y0 %= cells
    a = r[y0, x0] * (1 - fx) + r[y0, x1] * fx
    b = r[y1, x0] * (1 - fx) + r[y1, x1] * fx
    return a * (1 - fy) + b * fy


def fbm(size, seed, octaves=((4, 0.5), (8, 0.3), (16, 0.2))):
    out = np.zeros((size, size))
    for i, (c, w) in enumerate(octaves):
        out += tile_noise(size, c, seed + i * 17) * w
    return out / sum(w for _, w in octaves)


def quantise(field, r, thresholds):
    idx = np.digitize(field, thresholds)
    return r[np.clip(idx, 0, len(r) - 1)]


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(img.astype(np.uint8), "RGBA" if img.shape[2] == 4 else "RGB").save(path)


def strokes(img, r, count, length, seed, tones=(3, 4), size=None):
    """Grass-blade style 1px vertical strokes (seamless wrap)."""
    rng = np.random.default_rng(seed)
    S = img.shape[0]
    for _ in range(count):
        x, y = rng.integers(0, S, 2)
        L = rng.integers(length[0], length[1] + 1)
        t = r[rng.choice(tones)]
        lean = rng.choice([-1, 0, 0, 1])
        for k in range(L):
            yy = (y - k) % S
            xx = (x + (lean if k > L // 2 else 0)) % S
            img[yy, xx, :3] = t
        img[y % S, x, :3] = r[1]


def speckles(img, cols, count, seed, size=1):
    rng = np.random.default_rng(seed)
    S = img.shape[0]
    for _ in range(count):
        x, y = rng.integers(0, S, 2)
        c = cols[rng.integers(0, len(cols))]
        for dy in range(size):
            for dx in range(size):
                img[(y + dy) % S, (x + dx) % S, :3] = c


def pebbles(img, count, seed, base="stone"):
    rng = np.random.default_rng(seed)
    r = ramp(base)
    S = img.shape[0]
    for _ in range(count):
        x, y = rng.integers(0, S, 2)
        w, h = rng.integers(2, 4), rng.integers(1, 3)
        for dy in range(h + 1):
            for dx in range(w + 1):
                c = r[3] if dy == 0 else r[2]
                if dy == h:
                    c = r[0]
                img[(y + dy) % S, (x + dx) % S, :3] = c


# ---------------------------------------------------------------------------
# Terrain materials. RGB = pixel-shaded albedo, A = height (0-255) used by the
# terrain shader to derive per-pixel normals, so the sun and campfires light the
# relief (pebbles, leaf litter, grass clumps, rock ledges) dynamically.
# ---------------------------------------------------------------------------
class Canvas:
    """Seamless (wrapping) RGB + height canvas with pixel-art shading helpers."""

    def __init__(self, S, base_rgb, base_h=96):
        self.S = S
        self.rgb = np.zeros((S, S, 3), dtype=np.int32)
        self.rgb[:] = base_rgb
        self.h = np.full((S, S), float(base_h))

    def px(self, x, y, col, h=None, hmode="max"):
        S = self.S
        x %= S
        y %= S
        self.rgb[y, x] = col
        if h is not None:
            self.h[y, x] = max(self.h[y, x], h) if hmode == "max" else h

    def darken(self, x, y, k):
        S = self.S
        self.rgb[y % S, x % S] = (self.rgb[y % S, x % S] * k).astype(np.int32)

    def blob(self, cx, cy, rx, ry, r, h=40.0, shadow=0.72, outline=True):
        """Shaded ellipse (stone / leaf / clump) lit from the upper left, with a
        1px drop shadow on the ground below-right."""
        pts = []
        for dy in range(-int(ry) - 1, int(ry) + 2):
            for dx in range(-int(rx) - 1, int(rx) + 2):
                q = (dx / max(rx, 0.5)) ** 2 + (dy / max(ry, 0.5)) ** 2
                if q <= 1.0:
                    pts.append((dx, dy, q))
        S = self.S
        cover = {((cx + dx) % S, (cy + dy) % S) for dx, dy, _ in pts}
        for dx, dy, _ in pts:  # drop shadow
            sx, sy = (cx + dx + 1) % S, (cy + dy + 1) % S
            if (sx, sy) not in cover:
                self.darken(sx, sy, shadow)
        for dx, dy, q in pts:
            light = -(dx / max(rx, 0.5)) * 0.6 - (dy / max(ry, 0.5)) * 0.8
            if outline and q > 0.72 and (dx > 0 or dy > 0):
                t = 0
            elif light > 0.55:
                t = 4 if q < 0.35 else 3
            elif light > -0.15:
                t = 3 if light > 0.2 else 2
            else:
                t = 1
            t = min(t, len(r) - 1)
            self.px(cx + dx, cy + dy, r[t], h * (1.0 - q * 0.7) + 96)

    def blade(self, x, y, L, lean, r, h=30.0):
        """Grass blade growing up from (x,y): dark root, light tip."""
        for k in range(L):
            t = k / max(L - 1, 1)
            xx = x + int(round(lean * t * t * 2))
            tone = 1 if t < 0.25 else (2 if t < 0.55 else (3 if t < 0.85 else 4))
            self.px(xx, y - k, r[tone], 96 + h * (0.3 + 0.7 * t))
        self.darken(x + 1, y + 1, 0.8)

    def out(self):
        img = np.zeros((self.S, self.S, 4), dtype=np.uint8)
        img[:, :, :3] = np.clip(self.rgb, 0, 255)
        img[:, :, 3] = np.clip(self.h, 0, 255)
        return img


def _base(S, seed, r, thresholds, cells=((3, 0.55), (6, 0.3), (12, 0.15))):
    f = fbm(S, seed, cells)
    return quantise(f, r, thresholds).astype(np.int32), f


def hexs(*h):
    return np.array([cg.hex_rgb(x) for x in h], dtype=np.int32)


# Ground palettes (shadow -> highlight). Tuned to sit between the shared ramps and
# the soft, saturated meadow look of the art direction references.
G_MEADOW = hexs("#2c4d22", "#3d6a2b", "#4f8434", "#5f9a3c", "#78b448", "#9ccc5c")
G_LUSH = hexs("#24441f", "#33602a", "#447a32", "#53903a", "#6aa846", "#8cc256")
SOIL_RED = hexs("#4a2818", "#683822", "#7e472a", "#935634", "#a86a40", "#c0844e")
SOIL_DARK = hexs("#2c1c12", "#3e2818", "#523420", "#66432a", "#7c5634", "#94693e")


def _mottle(c, S, seed, pal, lo, hi, cells=((5, 0.45), (10, 0.35), (20, 0.2))):
    """Soft two/three tone base: low contrast so motifs carry the texture."""
    f = fbm(S, seed, cells)
    c.rgb[:] = pal[lo]
    c.rgb[f > 0.42] = pal[lo + 1] if hi > lo else pal[lo]
    c.rgb[f > 0.62] = pal[hi]
    c.h[:] = 84 + f * 22
    return f


def tuft(c, x, y, pal, size=1, h=30.0):
    """The reference 'w' tuft: 3-5 short blades fanning from one root, lit tips,
    dark root pixel and a 1px drop shadow under it."""
    blades = [(-2, 2, -1), (0, 3, 0), (2, 2, 1)] if size == 1 else \
             [(-3, 2, -1), (-1, 4, 0), (1, 3, 0), (3, 2, 1)] if size == 2 else \
             [(-1, 2, -1), (1, 2, 1)]
    for bx, L, lean in blades:
        for k in range(L + size - 1):
            t = k / max(L + size - 2, 1)
            xx = x + bx // 2 + (lean if t > 0.55 else 0) + (bx if k > 0 and abs(bx) > 1 and t > 0.3 else 0) // 2
            tone = 2 if t < 0.2 else (3 if t < 0.5 else (4 if t < 0.85 else 5))
            c.px(xx, y - k, pal[tone], 96 + h * (0.3 + 0.7 * t))
    for dx in (-2, -1, 0, 1, 2):
        c.px(x + dx, y + 1, pal[1] if abs(dx) < 2 else pal[2], 80, hmode="set")
    c.darken(x + 2, y + 1, 0.85)


def sprout(c, x, y, pal):
    """Tiny two-leaf seedling (dirt reference)."""
    c.px(x, y, pal[2], 110)
    c.px(x, y - 1, pal[3], 116)
    c.px(x - 1, y - 2, pal[4], 120)
    c.px(x + 1, y - 2, pal[5], 120)
    c.darken(x + 1, y + 1, 0.7)


def stone(c, x, y, rx, ry, h=36):
    c.blob(x, y, rx, ry, ramp("stone")[1:], h=h, shadow=0.66)


def _scatter(S, n, rng, min_d=4.0):
    """Blue-noise-ish (wrapping) points so motifs spread evenly like hand placement."""
    pts = []
    tries = 0
    while len(pts) < n and tries < n * 40:
        tries += 1
        p = rng.integers(0, S, 2)
        ok = True
        for q in pts:
            dx = abs(int(p[0]) - int(q[0]))
            dy = abs(int(p[1]) - int(q[1]))
            dx = min(dx, S - dx)
            dy = min(dy, S - dy)
            if dx * dx + dy * dy < min_d * min_d:
                ok = False
                break
        if ok:
            pts.append((int(p[0]), int(p[1])))
    return pts


def dirt_patch(c, cx, cy, r, rng, soil=SOIL_RED):
    """Irregular bare-earth patch with a dark rim on its upper edge (sunken look)."""
    S = c.S
    n = tile_noise(S, 16, int(rng.integers(0, 9999)))
    cells = []
    for dy in range(-int(r) - 2, int(r) + 3):
        for dx in range(-int(r * 1.4) - 2, int(r * 1.4) + 3):
            q = (dx / (r * 1.4)) ** 2 + (dy / r) ** 2
            if q + (n[(cy + dy) % S, (cx + dx) % S] - 0.5) * 0.9 < 1.0:
                cells.append((dx, dy))
    cs = set(cells)
    for dx, dy in cells:
        tone = 3 if n[(cy + dy) % S, (cx + dx) % S] > 0.5 else 2
        if (dx, dy - 1) not in cs:
            tone = 1          # rim in shadow (patch sits a little lower than the turf)
        elif (dx, dy + 1) not in cs:
            tone = 4
        c.px(cx + dx, cy + dy, soil[tone], 70, hmode="set")
    for _ in range(max(1, int(r))):
        dx, dy = cells[rng.integers(0, len(cells))]
        c.px(cx + dx, cy + dy, ramp("stone")[3], 92, hmode="set")


def tex_grass(S=128, seed=1, base="grass", lush=False):
    """Meadow turf: soft mottled base + evenly scattered 'w' tufts (reference sheet A/B).
    Non-lush turf also gets the odd bare dirt patch, clover and flower specks."""
    pal = G_LUSH if lush else G_MEADOW
    c = Canvas(S, 0)
    rng = np.random.default_rng(seed)
    _mottle(c, S, seed, pal, 2, 3)
    # darker drifts so large areas don't look flat from the high camera
    drift = fbm(S, seed + 9, ((4, 0.6), (8, 0.4))) < 0.3
    c.rgb[drift] = pal[2] if lush else (pal[2] * 0.93).astype(np.int32)
    if not lush:
        for _ in range(2):
            x, y = rng.integers(0, S, 2)
            dirt_patch(c, int(x), int(y), float(rng.uniform(3.5, 6.0)), rng)
    pts = _scatter(S, 150 if lush else 110, rng, 6.5 if lush else 7.5)
    for x, y in pts:
        size = 2 if (lush and rng.random() < 0.55) else rng.choice([0, 1, 1, 2])
        tuft(c, x, y, pal, size=size, h=38 if lush else 28)
    # single blade flecks between tufts
    for _ in range(260 if lush else 180):
        x, y = rng.integers(0, S, 2)
        c.px(x, y, pal[4], 104)
        if rng.random() < 0.5:
            c.px(x, y - 1, pal[5], 110)
    if not lush:
        for _ in range(7):
            cx, cy = rng.integers(0, S, 2)
            for _ in range(4):
                c.blob(int(cx + rng.integers(-3, 4)), int(cy + rng.integers(-2, 3)), 1.2, 1.0, ramp("herb"), h=22)
        flowers = [np.array(cg.hex_rgb(h)) for h in ("#f2eef4", "#f6d85a", "#e8a0c8")]
        for _ in range(10):
            x, y = rng.integers(0, S, 2)
            c.px(x, y, flowers[rng.integers(0, 3)], 140)
            c.darken(x + 1, y + 1, 0.75)
    return c.out()


def tex_forest(S=128, seed=2):
    """Grass/dirt mix with stones (reference C): ragged turf islands over dark soil,
    stones and pebbles, a little leaf litter."""
    c = Canvas(S, 0)
    rng = np.random.default_rng(seed)
    f = _mottle(c, S, seed, SOIL_DARK, 2, 3, cells=((6, 0.5), (12, 0.3), (24, 0.2)))
    c.h[:] = 72 + f * 20
    m = fbm(S, seed + 11, ((4, 0.45), (8, 0.35), (16, 0.2)))
    turf = m > 0.52
    edge = turf & ~(np.roll(turf, 1, 0))      # upper edge of turf islands: lit lip
    under = ~turf & np.roll(turf, 1, 0)       # soil just below turf: shadow
    c.rgb[turf] = G_MEADOW[2]
    c.rgb[turf & (m > 0.58)] = G_MEADOW[3]
    c.rgb[edge] = G_MEADOW[4]
    c.rgb[under] = SOIL_DARK[0]
    c.h[turf] += 16
    for x, y in _scatter(S, 70, rng, 7.0):
        if turf[y % S, x % S]:
            tuft(c, x, y, G_MEADOW, size=rng.choice([0, 1, 1, 2]), h=26)
    for _ in range(9):
        x, y = rng.integers(0, S, 2)
        rx = rng.uniform(1.8, 3.4)
        stone(c, int(x), int(y), rx, rx * rng.uniform(0.6, 0.8), h=44)
    for _ in range(40):
        x, y = rng.integers(0, S, 2)
        if not turf[y, x]:
            c.px(x, y, ramp("stone")[3] if rng.random() < 0.6 else ramp("stone")[2], 100)
            c.darken(x + 1, y + 1, 0.7)
    leaf_ramps = [ramp("foliage_c"), ramp("wood")]
    for _ in range(36):
        x, y = rng.integers(0, S, 2)
        c.blob(int(x), int(y), 1.4, 0.9, leaf_ramps[rng.integers(0, 2)], h=18, shadow=0.7)
    tw = ramp("wood")
    for _ in range(8):
        x, y = rng.integers(0, S, 2)
        dx = rng.choice([-1, 1])
        for k in range(int(rng.integers(4, 9))):
            c.px(x + k * dx, y + k // 3, tw[3] if k % 3 else tw[2], 120)
            c.darken(x + k * dx, y + k // 3 + 1, 0.65)
    return c.out()


def tex_dirt(S=128, seed=3):
    """Red-brown path earth (reference D): darker blotches with lit rims, light grit,
    pebbles and the occasional seedling."""
    c = Canvas(S, 0)
    rng = np.random.default_rng(seed)
    f = _mottle(c, S, seed, SOIL_RED, 3, 4, cells=((6, 0.5), (12, 0.3), (24, 0.2)))
    c.h[:] = 90 + f * 16
    blot = fbm(S, seed + 5, ((8, 0.55), (16, 0.45)))
    dark = blot < 0.36
    c.rgb[dark] = SOIL_RED[2]
    c.rgb[blot < 0.27] = SOIL_RED[1]
    rim = ~dark & np.roll(dark, -1, 0)      # lit lip above each hollow
    c.rgb[rim] = SOIL_RED[5]
    c.h[dark] -= 14
    for _ in range(320):
        x, y = rng.integers(0, S, 2)
        if not dark[y, x]:
            c.px(x, y, SOIL_RED[5] if rng.random() < 0.55 else SOIL_RED[2], None)
    for x, y in _scatter(S, 26, rng, 14.0):
        if rng.random() < 0.55:
            rx = rng.uniform(1.0, 2.2)
            stone(c, x, y, rx, rx * rng.uniform(0.6, 0.85), h=34)
        else:
            for _ in range(3):
                c.px(x + int(rng.integers(-2, 3)), y + int(rng.integers(-2, 3)), ramp("stone")[3], 100)
    for x, y in _scatter(S, 9, rng, 22.0):
        sprout(c, x, y, G_MEADOW)
    return c.out()


def tex_sand(S=128, seed=4):
    r = ramp("woodcut")
    c = Canvas(S, 0)
    c.rgb[:], f = _base(S, seed, r[2:4], [0.45], cells=((6, 0.5), (12, 0.5)))
    yy, xx = np.mgrid[0:S, 0:S]
    warp = fbm(S, seed + 3, ((4, 1.0),)) * 6.0
    rip = np.sin((yy + warp * 3.0) / S * 2 * math.pi * 9)
    c.h[:] = 90 + rip * 14 + f * 10
    c.rgb[(rip > 0.93) & (f > 0.4)] = r[3]
    c.rgb[(rip < -0.93) & (f < 0.5)] = r[1]
    # damp darker patches
    wet = fbm(S, seed + 7, ((4, 0.7), (8, 0.3))) > 0.64
    c.rgb[wet] = (c.rgb[wet] * 0.82).astype(np.int32)
    rng = np.random.default_rng(seed)
    st = ramp("stone")
    for _ in range(26):
        x, y = rng.integers(0, S, 2)
        rx = rng.uniform(0.8, 2.0)
        c.blob(x, y, rx, rx * 0.7, st if rng.random() < 0.8 else ramp("cloth"), h=34)
    return c.out()


def tex_rock(S=128, seed=5):
    """Blocky stone faces (seamless Voronoi cells) with cracks and moss on top edges."""
    r = ramp("stone")
    rng = np.random.default_rng(seed)
    n = 22
    pts = rng.random((n, 2)) * S
    tiles = np.concatenate([pts + np.array([dx, dy]) * S for dx in (-1, 0, 1) for dy in (-1, 0, 1)])
    yy, xx = np.mgrid[0:S, 0:S]
    P = np.stack([xx.ravel(), yy.ravel() * 1.6], axis=1)       # stretch -> horizontal ledges
    T = tiles * np.array([1.0, 1.6])
    d = np.linalg.norm(P[:, None, :] - T[None, :, :], axis=2)
    order = np.argsort(d, axis=1)
    i0 = order[:, 0]
    d0 = d[np.arange(P.shape[0]), i0]
    d1 = d[np.arange(P.shape[0]), order[:, 1]]
    edge = (d1 - d0).reshape(S, S)
    cell = (i0 % n).reshape(S, S)
    cen = tiles[i0].reshape(S, S, 2)
    # face shading: light from the upper left inside each block
    gx = (xx - cen[:, :, 0]) / 12.0
    gy = (yy - cen[:, :, 1]) / 8.0
    light = -gx * 0.5 - gy * 0.9 + (cell % 5) * 0.08 - 0.15
    f = fbm(S, seed, ((8, 0.6), (16, 0.4)))
    tone = np.digitize(light + (f - 0.5) * 0.5, [-0.45, 0.05, 0.5])
    c = Canvas(S, 0)
    c.rgb[:] = r[1:5][np.clip(tone, 0, 3)]
    c.h[:] = 70 + np.clip(edge, 0, 8) * 13 + light * 10
    crack = edge < 1.4
    c.rgb[crack] = r[0]
    c.h[crack] = 50
    under = (edge >= 1.4) & (edge < 2.6) & (yy - cen[:, :, 1] < 0)
    c.rgb[under] = r[1]
    mossm = (fbm(S, seed + 9, ((4, 0.6), (8, 0.4))) > 0.6) & (yy - cen[:, :, 1] < -3) & ~crack
    c.rgb[mossm] = ramp("moss")[2]
    c.rgb[mossm & (tone >= 2)] = ramp("moss")[3]
    return c.out()


def tex_planks(S=96, seed=6, board=12):
    r = ramp("wood")
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    rng = np.random.default_rng(seed)
    g = fbm(S, seed, ((2, 0.5), (24, 0.5)))
    for b0 in range(0, S, board):
        shade = rng.integers(0, 2)
        seg = img[b0:b0 + board]
        grain = np.sin(np.arange(S)[None, :] * 0.05 + np.arange(board)[:, None] * 1.4 + g[b0:b0 + board] * 6)
        seg[:, :, :3] = quantise(grain, r[1 + shade:4 + shade], [-0.3, 0.6])
        seg[0, :, :3] = r[3 + 0 * shade]
        seg[-1, :, :3] = r[0]
        cut = rng.integers(0, S)
        seg[:, cut, :3] = r[0]
        for nx in ((cut + 3) % S, (cut - 4) % S):
            seg[3, nx, :3] = ramp("iron")[1]
            seg[board - 4, nx, :3] = ramp("iron")[1]
    return img


def tex_bricks(S=96, seed=7, bh=12, bw=24):
    r = ramp("stone")
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    f = fbm(S, seed)
    img[:, :, :3] = quantise(f, r[2:5], [0.45, 0.62])
    rng = np.random.default_rng(seed)
    for row, y in enumerate(range(0, S, bh)):
        off = (bw // 2) * (row % 2)
        img[y, :, :3] = r[0]
        img[y + 1, :, :3] = r[1]
        for x in range(off, S + off, bw):
            img[y:y + bh, x % S, :3] = r[0]
            img[y + 1:y + bh, (x + 1) % S, :3] = r[3]
            if rng.random() < 0.3:
                img[y + 2:y + 4, (x + 4) % S:(x + 9) % S or S, :3] = r[4]
    moss = fbm(S, seed + 3) > 0.64
    img[moss, :3] = quantise(f[moss], ramp("moss")[1:4], [0.4, 0.6])
    return img


def tex_shingles(S=96, seed=8, rh=8, sw=12):
    r = ramp("scarf")
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    rng = np.random.default_rng(seed)
    for row, y in enumerate(range(0, S, rh)):
        off = (sw // 2) * (row % 2)
        for x in range(off - sw, S, sw):
            t = rng.integers(1, 4)
            for dy in range(rh):
                for dx in range(sw):
                    c = r[t] if dy < rh - 2 else r[max(t - 1, 0)]
                    if dx == 0:
                        c = r[0]
                    img[(y + dy) % S, (x + dx) % S, :3] = c
            img[(y + rh - 1) % S, x % S:(x + sw) % S or S, :3] = r[0]
    # sparse, darker moss tucked into the shingle overlaps (subtle when tiled)
    moss = (fbm(S, seed + 1) > 0.8) & (np.arange(S)[:, None] % 1 == 0)
    img[moss, :3] = (img[moss, :3] * 0.45 + np.array(ramp("moss")[1]) * 0.55).astype(img.dtype)
    return img


def tex_plaster(S=96, seed=9):
    r = ramp("shirt")
    f = fbm(S, seed)
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(f, r[1:4], [0.36, 0.6])
    speckles(img, [r[1]], 60, seed)
    return img


def tex_beam(S=48, seed=10):
    r = ramp("bark")
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    g = np.sin(np.arange(S)[:, None] * 0.9 + fbm(S, seed, ((2, 0.5), (12, 0.5))) * 8)
    img[:, :, :3] = quantise(g, r[1:4], [-0.2, 0.6])
    return img


# ---------------------------------------------------------------------------
# UI skin (small pixel sources, scaled with nearest filtering in Godot)
# ---------------------------------------------------------------------------
UI_DARK = np.array([28, 22, 22, 232])
UI_MID = np.array([46, 36, 34, 240])
UI_LINE = np.array([120, 92, 70, 255])
UI_GOLD = np.array([212, 172, 112, 255])
UI_GOLD_D = np.array([150, 112, 70, 255])


def ui_panel(w=24, h=24, fill=UI_DARK, border=UI_LINE, accent=UI_GOLD):
    img = np.zeros((h, w, 4), dtype=np.uint8)
    img[1:-1, 1:-1] = fill
    img[0, 2:-2] = border
    img[-1, 2:-2] = border
    img[2:-2, 0] = border
    img[2:-2, -1] = border
    img[1, 1] = img[1, -2] = img[-2, 1] = img[-2, -2] = border
    for (y, x) in ((2, 2), (2, w - 3), (h - 3, 2), (h - 3, w - 3)):  # corner studs
        img[y, x] = accent
    img[1, 3:-3] = np.array([255, 255, 255, 18])  # top inner highlight
    return img


def ui_slot(selected=False):
    w = h = 20
    img = np.zeros((h, w, 4), dtype=np.uint8)
    img[1:-1, 1:-1] = np.array([20, 16, 16, 200])
    col = UI_GOLD if selected else np.array([92, 72, 60, 255])
    img[0, 1:-1] = col
    img[-1, 1:-1] = col
    img[1:-1, 0] = col
    img[1:-1, -1] = col
    img[1, 1:-1] = np.array([0, 0, 0, 90])
    if selected:
        img[1, 1:-1] = UI_GOLD_D
        img[-2, 1:-1] = UI_GOLD_D
        img[1:-1, 1] = UI_GOLD_D
        img[1:-1, -2] = UI_GOLD_D
    return img


def ui_button(state):
    w, h = 24, 12
    base = {"normal": np.array([58, 44, 40, 245]), "hover": np.array([78, 60, 50, 250]),
            "pressed": np.array([40, 30, 28, 250]), "disabled": np.array([40, 36, 36, 200])}[state]
    img = np.zeros((h, w, 4), dtype=np.uint8)
    img[1:-1, 1:-1] = base
    edge = UI_GOLD if state == "hover" else (UI_GOLD_D if state != "disabled" else np.array([80, 70, 66, 255]))
    img[0, 1:-1] = edge
    img[-1, 1:-1] = edge
    img[1:-1, 0] = edge
    img[1:-1, -1] = edge
    if state != "pressed":
        img[1, 2:-2] = np.clip(base + 22, 0, 255)
        img[-2, 2:-2] = np.clip(base - 14, 0, 255)
    return img


def ui_circle(size, ring, fill_alpha, ring_col=UI_GOLD_D, fill=UI_DARK):
    img = np.zeros((size, size, 4), dtype=np.uint8)
    c = (size - 1) / 2
    y, x = np.mgrid[0:size, 0:size]
    d = np.sqrt((x - c) ** 2 + (y - c) ** 2)
    inside = d <= c
    img[inside] = np.array([fill[0], fill[1], fill[2], fill_alpha])
    img[inside & (d > c - ring)] = ring_col
    return img


def glyph(name, size=16):
    """Tiny pixel glyphs for touch buttons."""
    img = np.zeros((size, size, 4), dtype=np.uint8)
    W = np.array([236, 220, 196, 255])
    pts = []
    if name == "hand":
        for x in range(4, 12):
            for y in range(7, 14):
                pts.append((x, y))
        for fx in (4, 6, 8, 10):
            for y in range(3, 7):
                pts.append((fx, y))
        for y in range(8, 11):
            pts.append((2, y)); pts.append((3, y))
    elif name == "bag":
        for x in range(3, 13):
            for y in range(6, 14):
                pts.append((x, y))
        for x in range(5, 11):
            pts.append((x, 3));
        for y in range(3, 6):
            pts.append((5, y)); pts.append((10, y))
    elif name == "run":
        for y in range(2, 14):
            x = 8 - abs(y - 8) // 2
            pts += [(x, y), (x + 1, y), (x + 4, y), (x + 5, y)]
    elif name == "pause":
        for y in range(3, 13):
            pts += [(5, y), (6, y), (9, y), (10, y)]
    elif name == "sword":
        for k in range(3, 12):
            pts += [(k, 14 - k), (k + 1, 14 - k)]  # blade, diagonal
        pts += [(2, 10), (3, 11), (4, 12), (5, 13), (3, 9), (6, 14)]  # guard
        pts += [(2, 13), (1, 14)]  # pommel
    elif name == "dodge":
        for y in range(4, 12):
            for x in range(4, 9):
                if (x - 6) ** 2 + (y - 8) ** 2 <= 9:
                    pts.append((x, y))
        for k in range(3):
            y = 5 + k * 3
            pts += [(10 + k % 2, y), (12 + k % 2, y), (14, y)]
    elif name == "hammer":
        for x in range(3, 13):  # head
            for y in range(3, 6):
                pts.append((x, y))
        pts += [(12, 6), (3, 6)]
        for y in range(6, 15):  # handle
            pts += [(7, y), (8, y)]
    elif name == "craft":
        for k in range(3, 13):
            pts += [(k, k), (k + 1, k), (15 - k, k)]
        for x in range(2, 7):
            for y in range(2, 5):
                pts.append((x, y))
    for x, y in pts:
        if 0 <= x < size and 0 <= y < size:
            img[y, x] = W
    # outline
    a = img[:, :, 3] > 0
    pad = np.pad(a, 1)
    ring = (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]) & ~a
    img[ring] = np.array([30, 20, 20, 255])
    return img


def particle_textures(out_dir):
    """8x8 pixel particle sprites (white-ish so CPUParticles colour ramps can tint them)."""
    def blank():
        return np.zeros((8, 8, 4), dtype=np.uint8)
    W = np.array([255, 255, 255, 255])
    dust = blank()
    dust[3:5, 3:5] = W
    # leaf: light body, shaded lower half and a dark rim so it reads against foliage
    leaf = blank()
    body = {(2, 4), (3, 3), (3, 4), (3, 5), (4, 2), (4, 3), (4, 4), (4, 5), (5, 3), (5, 4)}
    for (y, x) in body:
        leaf[y, x] = W if y < 4 else np.array([205, 205, 205, 255])
    rim = np.array([92, 92, 92, 255])
    for (y, x) in body:
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            q = (y + dy, x + dx)
            if q not in body and 0 <= q[0] < 8 and 0 <= q[1] < 8 and leaf[q][3] == 0:
                leaf[q] = rim
    leaf[6, 2] = rim  # stem
    glow = blank()
    glow[2:6, 3:5] = W
    glow[3:5, 2:6] = W
    glow[1, 3:5] = glow[6, 3:5] = glow[3:5, 1] = glow[3:5, 6] = np.array([255, 255, 255, 110])
    chip = blank()
    chip[3:6, 2:6] = W
    chip[5, 2:6] = np.array([170, 170, 170, 255])
    # soft dust puff: round pixel cloud, lit top-left, dithered rim
    puff = np.zeros((12, 12, 4), dtype=np.uint8)
    for y in range(12):
        for x in range(12):
            d = math.hypot(x - 5.5, y - 5.8) / 5.2
            if d < 1.0:
                v = 255 if (x + y < 11 and d < 0.75) else (214 if d < 0.85 else 170)
                a = 235 if d < 0.7 else (170 if (x + y) % 2 == 0 else 0)
                puff[y, x] = (v, v, v, a)
    # water droplet: 2x3 bead with a highlight and a darker rim so it reads on pale water
    drop = blank()
    for (y, x) in ((2, 3), (2, 4), (3, 2), (3, 5), (4, 2), (4, 5), (5, 3), (5, 4)):
        drop[y, x] = np.array([120, 150, 170, 255])
    drop[3:5, 3:5] = W
    drop[3, 3] = np.array([255, 255, 255, 255])
    drop[4, 4] = np.array([205, 225, 235, 255])
    # ripple ring (drawn flat on the water surface by particle_flat.gdshader)
    ring = np.zeros((16, 16, 4), dtype=np.uint8)
    for y in range(16):
        for x in range(16):
            d = math.hypot(x - 7.5, y - 7.5)
            if 5.6 < d < 7.4:
                ring[y, x] = (255, 255, 255, 255 if d > 6.4 else 150)
    # wind streak: a thin wisp line with tapered ends
    wind = np.zeros((4, 24, 4), dtype=np.uint8)
    for x in range(24):
        a = int(255 * math.sin(math.pi * x / 23) ** 0.7)
        y = 2 if x < 8 else (1 if x < 18 else 2)
        wind[y, x] = (255, 255, 255, a)
        if 6 < x < 15:
            wind[y + 1 if x < 10 else y, x] = (255, 255, 255, a // 2)
    for name, img in (("puff", puff), ("drop", drop), ("ring", ring), ("wind", wind)):
        save(img, os.path.join(out_dir, f"particle_{name}.png"))
    for name, img in (("dust", dust), ("leaf", leaf), ("glow", glow), ("chip", chip)):
        save(img, os.path.join(out_dir, f"particle_{name}.png"))


def main():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    T = lambda *p: os.path.join(root, "assets", "textures", *p)  # noqa: E731
    U = lambda *p: os.path.join(root, "assets", "ui", "skin", *p)  # noqa: E731
    save(tex_grass(), T("terrain", "grass.png"))
    save(tex_grass(seed=11, base="foliage", lush=True), T("terrain", "grass_lush.png"))
    save(tex_forest(), T("terrain", "forest_floor.png"))
    save(tex_dirt(), T("terrain", "dirt_path.png"))
    save(tex_sand(), T("terrain", "riverbank.png"))
    save(tex_rock(), T("terrain", "cliff_rock.png"))
    save(tex_planks(), T("structures", "planks.png"))
    save(tex_bricks(), T("structures", "stone_bricks.png"))
    save(tex_shingles(), T("structures", "roof_shingles.png"))
    save(tex_plaster(), T("structures", "plaster.png"))
    save(tex_beam(), T("structures", "timber_beam.png"))
    save(ui_panel(), U("panel.png"))
    save(ui_panel(fill=np.array([36, 28, 26, 248])), U("panel_solid.png"))
    save(ui_slot(False), U("slot.png"))
    save(ui_slot(True), U("slot_selected.png"))
    for s in ("normal", "hover", "pressed", "disabled"):
        save(ui_button(s), U(f"button_{s}.png"))
    save(ui_circle(48, 2, 90), U("joystick_base.png"))
    save(ui_circle(22, 2, 220, ring_col=UI_GOLD, fill=UI_MID), U("joystick_knob.png"))
    save(ui_circle(32, 2, 170), U("touch_button.png"))
    for g in ("hand", "bag", "run", "pause", "craft", "sword", "dodge"):
        save(glyph(g), U(f"glyph_{g}.png"))
    particle_textures(os.path.join(root, "assets", "particles"))
    print("textures + ui skin written")


if __name__ == "__main__":
    main()
