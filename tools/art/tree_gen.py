#!/usr/bin/env python3
"""Pixel-art trees drawn directly on the pixel grid (1 art px = 1 texel, 48 px/m).

Style (from the team's reference sheet):
  * canopies are stacks of round, scallop-edged leaf "puffs"; each puff is lit
    from the upper left (highlight, light, mid, dark, darkest) with a clustered
    leaf texture, lower puffs overlap the ones above them
  * a 1 px dark outline wraps the silhouette; puffs are separated by their dark
    undersides, never by black lines
  * thick tapering trunks with a root flare, lit left / dark right, bark streaks,
    visible forks between canopy tiers, a little grass at the roots
  * conifers are stacked jagged tiers; the willow hangs curtains of strands

Every sprite gets SWAY_PAD transparent texels left and right so the sprite
shader can lean the canopy by whole texels in the wind (see pixel_sprite.gdshader).

usage: python3 tools/art/tree_gen.py [--out assets/environments/props] [--sheet preview.png]
"""
import argparse
import json
import math
import os
import random

import numpy as np
from PIL import Image

# Trees are drawn at 48 texels/m, then rebuilt on a CHUNK x CHUNK grid (each block takes
# its most common colour / owner / material) and outlined at that coarser size. The result
# is shipped at PPM / CHUNK texels per metre: same on-screen size, chunkier pixels and
# flatter colour bands that match the character and props.
DRAW_PPM = 48
CHUNK = 2
PPM = DRAW_PPM // CHUNK
SWAY_PAD = 3

LEAF = {
    "oak": [(34, 60, 26), (50, 88, 34), (72, 118, 40), (102, 150, 46), (140, 184, 60), (180, 210, 88)],
    "deep": [(30, 54, 28), (44, 80, 34), (62, 106, 40), (88, 136, 46), (122, 170, 58), (160, 198, 80)],
    "pine": [(26, 50, 30), (38, 72, 38), (54, 98, 46), (78, 128, 54), (112, 160, 66), (148, 190, 84)],
    "willow": [(40, 66, 26), (62, 100, 34), (92, 136, 40), (126, 170, 52), (164, 200, 74), (200, 222, 110)],
    "autumn": [(70, 36, 20), (116, 58, 26), (170, 88, 32), (212, 128, 44), (236, 170, 66), (250, 212, 112)],
}
BARK = [(48, 30, 20), (84, 52, 32), (116, 76, 44), (150, 104, 62), (182, 134, 84)]
GRASS = [(36, 66, 28), (70, 116, 40), (110, 160, 52), (150, 194, 70)]


# ------------------------------------------------------------------ noise helpers
def value_noise(w, h, cell, rng):
    gw, gh = w // cell + 2, h // cell + 2
    g = rng.random((gh, gw))
    ys, xs = np.mgrid[0:h, 0:w]
    fx, fy = xs / cell, ys / cell
    x0, y0 = fx.astype(int), fy.astype(int)
    tx, ty = fx - x0, fy - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b = g[y0, x0], g[y0, x0 + 1]
    c, d = g[y0 + 1, x0], g[y0 + 1, x0 + 1]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


class Tree:
    """Drawing surface: colour, owner id and material (0 none, 1 leaf, 2 bark, 3 grass)."""

    def __init__(self, w, h, seed, leaf="oak"):
        self.w, self.h = w, h
        self.rng = random.Random(seed)
        nrng = np.random.default_rng(seed)
        self.rgb = np.zeros((h, w, 3), np.uint8)
        self.own = np.full((h, w), -1, np.int32)
        self.mat = np.zeros((h, w), np.uint8)
        self.n_small = value_noise(w, h, 4 * CHUNK, nrng)
        self.n_big = value_noise(w, h, 9 * CHUNK, nrng)
        self.pal = LEAF[leaf]
        self.ox, self.oy = w // 2, h - 4     # root of the trunk (pixel coords)
        self.next_id = 0

    def nid(self):
        self.next_id += 1
        return self.next_id

    def px(self, x, y):
        """tree coords (x right, y up from the root) -> pixel"""
        return int(round(self.ox + x)), int(round(self.oy - y))

    # -------------------------------------------------------------- foliage
    def puff(self, cx, cy, r, bias=0.0, canopy=None, pal=None):
        """One scallop-edged leaf clump centred at tree coords (cx, cy)."""
        pal = pal or self.pal
        oid = self.nid()
        lobes = max(7, int(r / 2.1))
        ph = self.rng.uniform(0, 6.28)
        ph2 = self.rng.uniform(0, 6.28)
        X, Y = self.px(cx, cy)
        R = int(r * 1.2) + 2
        ccx, crx = canopy if canopy else (cx, r)
        for py in range(max(0, Y - R), min(self.h, Y + R + 1)):
            for qx in range(max(0, X - R), min(self.w, X + R + 1)):
                dx, dy = qx - X, py - Y
                d = math.hypot(dx, dy)
                a = math.atan2(dy, dx)
                edge = r * (1 + 0.06 * math.sin(lobes * a + ph) + 0.035 * math.sin(1.7 * lobes * a + ph2)) \
                    + 2.2 * (self.n_small[py, qx] - 0.5)
                if d > edge:
                    continue
                nx, ny = dx / max(r, 1), dy / max(r, 1)
                s = -0.62 * nx - 0.78 * ny                  # light from upper left
                s += 0.12 * (1 - d / max(edge, 1))          # rounded
                s -= 0.22 * (qx - self.ox - ccx) / max(crx, 1)  # whole canopy lit from the left
                s += 0.3 * (self.n_small[py, qx] - 0.5) + 0.3 * (self.n_big[py, qx] - 0.5)
                s += bias
                if d > edge - 1.3 and ny > 0.2:
                    s -= 0.45                               # dark underside rim
                if s > 0.72:
                    c = pal[5]
                elif s > 0.4:
                    c = pal[4]
                elif s > 0.02:
                    c = pal[3]
                elif s > -0.36:
                    c = pal[2]
                else:
                    c = pal[1]
                self.rgb[py, qx] = c
                self.own[py, qx] = oid
                self.mat[py, qx] = 1

    def canopy(self, cx, cy, rx, ry, n, rmin, rmax, bias=0.0, pal=None):
        """Fill an ellipse with puffs, upper (back) first so lower puffs overlap."""
        pts = []
        tries = 0
        while len(pts) < n and tries < n * 60:
            tries += 1
            a = self.rng.uniform(0, 6.283)
            k = math.sqrt(self.rng.uniform(0, 1))
            x = cx + math.cos(a) * rx * 0.72 * k
            y = cy + math.sin(a) * ry * 0.72 * k
            r = self.rng.uniform(rmin, rmax)
            if all(math.hypot(x - p[0], y - p[1]) > (r + p[2]) * 0.5 for p in pts):
                pts.append((x, y, r))
        pts.sort(key=lambda p: -p[1])  # top first
        for (x, y, r) in pts:
            depth = (y - (cy - ry)) / (2 * ry)  # 0 bottom .. 1 top
            self.puff(x, y, r, bias + 0.12 * (depth - 0.5), canopy=(cx, rx), pal=pal)
        return pts

    # -------------------------------------------------------------- wood
    def limb(self, x0, y0, x1, y1, w0, w1, bend=0.0):
        """Tapered (optionally curved) branch/trunk segment in tree coords."""
        oid = self.nid()
        L = math.hypot(x1 - x0, y1 - y0)
        steps = max(6, int(L * 2))
        nx, ny = -(y1 - y0) / max(L, 1), (x1 - x0) / max(L, 1)
        for i in range(steps + 1):
            t = i / steps
            off = bend * math.sin(math.pi * t)
            x = x0 + (x1 - x0) * t + nx * off
            y = y0 + (y1 - y0) * t + ny * off
            hw = (w0 + (w1 - w0) * t) / 2
            for dx in range(-int(hw) - 1, int(hw) + 2):
                if abs(dx) > hw + 0.25:
                    continue
                X, Y = self.px(x + dx, y)
                if 0 <= X < self.w and 0 <= Y < self.h:
                    u = dx / max(hw, 0.5)          # -1 left .. 1 right
                    streak = self.n_small[Y, X] < 0.28 and abs(u) < 0.8
                    if u < -0.45:
                        c = BARK[3] if not streak else BARK[2]
                    elif u < 0.25:
                        c = BARK[2] if not streak else BARK[1]
                    else:
                        c = BARK[1]
                    if hw >= 3 and u < -0.7 and self.n_big[Y, X] > 0.6:
                        c = BARK[4]
                    self.rgb[Y, X] = c
                    self.own[Y, X] = oid
                    self.mat[Y, X] = 2

    def trunk(self, top, w0, lean=0.0, flare=1.0):
        self.limb(0, 0, lean, top, w0, w0 * 0.62, bend=self.rng.uniform(-2, 2))
        # root flare
        for side in (-1, 1):
            for k in range(2):
                ex = side * (w0 * 0.5 + self.rng.uniform(2, 5) * flare)
                self.limb(side * w0 * 0.2, 4 + k * 2, ex, -0.5, w0 * 0.42, 2.0)

    def base_grass(self, spread):
        for k in range(int(spread * 0.9)):
            x0 = self.rng.uniform(-spread, spread)
            h = self.rng.uniform(2, 5)
            lean = self.rng.uniform(-0.6, 0.6)
            oid = self.nid()
            for i in range(int(h) + 1):
                X, Y = self.px(x0 + lean * i, -1 + i)
                if 0 <= X < self.w and 0 <= Y < self.h and self.mat[Y, X] != 2:
                    self.rgb[Y, X] = GRASS[3] if i == int(h) else GRASS[2] if i > 1 else GRASS[1]
                    self.own[Y, X] = oid
                    self.mat[Y, X] = 3

    # -------------------------------------------------------------- conifer & willow parts
    def tier(self, y_base, y_apex, half_w, droop=4.0, pal=None):
        pal = pal or self.pal
        oid = self.nid()
        period = self.rng.uniform(6.5, 8.5)
        ph = self.rng.uniform(0, period)
        H = y_apex - y_base
        for y in np.arange(y_base - droop - 1, y_apex + 1, 1.0):
            for x in range(-int(half_w) - 2, int(half_w) + 3):
                rel = (y_apex - y) / H if H else 0
                hw = half_w * min(max(rel, 0), 1.15) * (0.92 + 0.08 * math.sin(y * 0.9))
                if abs(x) > hw:
                    continue
                # jagged drooping lower edge
                tri = abs(((x + ph) % period) / period * 2 - 1)
                edge = y_base - droop * (1 - tri) * min(1, abs(x) / max(half_w * 0.3, 1))
                if y < edge:
                    continue
                X, Y = self.px(x, y)
                if not (0 <= X < self.w and 0 <= Y < self.h):
                    continue
                s = -0.6 * x / max(half_w, 1) + 0.5 * (y - y_base) / max(H, 1) - 0.1
                s += 0.28 * (self.n_small[Y, X] - 0.5) + 0.25 * (self.n_big[Y, X] - 0.5)
                if y < edge + 2.2:
                    s -= 0.5
                c = pal[5] if s > 0.62 else pal[4] if s > 0.3 else pal[3] if s > -0.05 else pal[2] if s > -0.42 else pal[1]
                self.rgb[Y, X] = c
                self.own[Y, X] = oid
                self.mat[Y, X] = 1

    def leaf_pal_light(self):
        """Palette shifted one step lighter, for front curtains."""
        p = self.pal
        return [p[1], p[2], p[3], p[4], p[5], p[5]]

    def strands(self, cx, x_half, top_fn, length_fn, pal=None):
        """Hanging willow curtains: 4-6 px wide leafy strand groups with lumpy tips."""
        pal = pal or self.pal
        x = -x_half
        while x <= x_half:
            oid = self.nid()
            gw = self.rng.choice([6, 7, 8]) if CHUNK > 1 else self.rng.choice([4, 5, 5, 6])
            top = top_fn(x + gw / 2)
            L = length_fn(x + gw / 2) * self.rng.uniform(0.75, 1.1)
            sway = self.rng.uniform(-1.5, 1.5)
            for i in range(int(L)):
                t = i / max(L, 1)
                tip = L - i
                ragl = 1 if (i // 3 + int(x)) % 3 == 0 else 0
                ragr = 1 if (i // 3 + int(x) * 7) % 4 == 1 else 0
                for dx in range(-ragr, gw + ragl):
                    if tip < 3 and (dx <= 0 or dx >= gw - 1) and self.rng.random() < 0.6:
                        continue
                    if (dx < 0 or dx >= gw) and self.rng.random() < 0.35:
                        continue
                    X, Y = self.px(cx + x + dx + sway * t * t, top - i)
                    if 0 <= X < self.w and 0 <= Y < self.h:
                        u = max(-1.0, min(1.0, dx / max(gw - 1, 1) * 2 - 1))
                        sv = -0.55 * u - 0.35 * (x / max(x_half, 1)) + 0.6 * (self.n_small[Y, X] - 0.5) - 0.3 * t
                        if dx >= gw - 1:
                            sv -= 0.5
                        if CHUNK == 1 and (i + dx * 3) % 7 == 0:
                            sv += 0.35
                        c = pal[4] if sv > 0.35 else pal[3] if sv > -0.05 else pal[2] if sv > -0.45 else pal[1]
                        self.rgb[Y, X] = c
                        self.own[Y, X] = oid
                        self.mat[Y, X] = 1
            x += gw + (self.rng.choice([1, 2, 2]) if CHUNK > 1 else self.rng.choice([0, 1, 1]))

    # -------------------------------------------------------------- finish
    def downsample(self, k):
        """Rebuild the tree on a k x k grid: a block is filled if at least half of it is,
        and takes the most common owner, material and colour of its filled pixels."""
        h, w = self.own.shape
        H, W = h // k, w // k
        rgb = np.zeros((H, W, 3), self.rgb.dtype)
        own = np.full((H, W), -1, self.own.dtype)
        mat = np.zeros((H, W), self.mat.dtype)
        for Y in range(H):
            for X in range(W):
                bo = self.own[Y * k:(Y + 1) * k, X * k:(X + 1) * k].ravel()
                filled = bo >= 0
                if filled.sum() * 2 < k * k:
                    continue
                bm = self.mat[Y * k:(Y + 1) * k, X * k:(X + 1) * k].ravel()[filled]
                bc = self.rgb[Y * k:(Y + 1) * k, X * k:(X + 1) * k].reshape(-1, 3)[filled]
                fo = bo[filled]
                vals, cnt = np.unique(fo, return_counts=True)
                own[Y, X] = vals[np.argmax(cnt)]
                vals, cnt = np.unique(bm, return_counts=True)
                mat[Y, X] = vals[np.argmax(cnt)]
                cols, cnt = np.unique(bc, axis=0, return_counts=True)
                rgb[Y, X] = cols[np.argmax(cnt)]
        self.rgb, self.own, self.mat = rgb, own, mat
        self.h, self.w = H, W
        self.ox, self.oy = self.ox // k, self.oy // k

    def finish(self):
        filled = self.own >= 0
        h, w = filled.shape

        def shifted(a, dy, dx, fill):
            out = np.full_like(a, fill)
            ys = slice(max(dy, 0), h + min(dy, 0))
            yd = slice(max(-dy, 0), h + min(-dy, 0))
            xs = slice(max(dx, 0), w + min(dx, 0))
            xd = slice(max(-dx, 0), w + min(-dx, 0))
            out[yd, xd] = a[ys, xs]
            return out

        rgba = np.zeros((h, w, 4), np.uint8)
        rgba[filled, :3] = self.rgb[filled]
        rgba[filled, 3] = 255
        # puffs drawn later (lower, in front) cast a dark lip onto the puff behind them
        for dy, dx in ((-1, 0), (0, -1), (0, 1)):
            nown = shifted(self.own, dy, dx, -1)
            nmat = shifted(self.mat, dy, dx, 0)
            lip = filled & (self.mat == 1) & (nmat == 1) & (nown > self.own)
            rgba[lip, :3] = self.pal[0] if dy == 0 else self.pal[1]
        # outline, coloured by what it wraps
        out_leaf = np.zeros_like(filled)
        out_bark = np.zeros_like(filled)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            nmat = shifted(self.mat, dy, dx, 0)
            out_leaf |= ~filled & ((nmat == 1) | (nmat == 3))
            out_bark |= ~filled & (nmat == 2)
        rgba[out_bark, :3] = BARK[0]
        rgba[out_bark, 3] = 255
        rgba[out_leaf, :3] = self.pal[0]
        rgba[out_leaf, 3] = 255
        return rgba


def crop(rgba, ox, oy):
    a = rgba[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    y0, y1 = ys.min(), max(ys.max() + 1, oy + 2)
    half = max(ox - xs.min(), xs.max() + 1 - ox) + SWAY_PAD
    out = np.zeros((y1 - y0, 2 * half, 4), np.uint8)
    sx0 = ox - half
    for x in range(2 * half):
        X = sx0 + x
        if 0 <= X < rgba.shape[1]:
            out[:, x] = rgba[y0:y1, X]
    return out, half, oy - y0


# ------------------------------------------------------------------ recipes
def oak_round(seed, leaf="oak", s=1.0):
    t = Tree(260, 300, seed, leaf)
    t.trunk(70 * s, 26 * s, flare=1.3)
    for side in (-1, 1):
        t.limb(side * 3, 52 * s, side * 30 * s, 92 * s, 8 * s, 3)
    t.canopy(0, 128 * s, 70 * s, 58 * s, 11, 22 * s, 30 * s)
    t.base_grass(16 * s)
    return t


def oak_big(seed):
    t = Tree(300, 320, seed, "deep")
    t.trunk(80, 32, flare=1.5)
    for side in (-1, 1):
        t.limb(side * 4, 56, side * 44, 100, 10, 3)
        t.limb(side * 2, 70, side * 18, 120, 7, 3)
    t.canopy(0, 148, 92, 72, 15, 24, 33)
    t.base_grass(20)
    return t


def oak_tall(seed):
    t = Tree(240, 330, seed, "oak")
    t.trunk(84, 22, flare=1.2)
    t.limb(0, 70, -16, 120, 7, 3)
    t.limb(0, 80, 18, 140, 7, 3)
    t.canopy(0, 160, 52, 86, 13, 18, 25)
    t.base_grass(14)
    return t


def tiered(seed):
    t = Tree(280, 300, seed, "oak")
    t.trunk(96, 26, flare=1.3)
    t.limb(0, 60, -40, 78, 9, 3, bend=3)
    t.limb(0, 66, 44, 82, 9, 3, bend=-3)
    t.limb(0, 92, 12, 140, 8, 3)
    t.canopy(0, 84, 80, 24, 9, 17, 24, bias=-0.04)    # lower tier
    t.canopy(4, 150, 70, 40, 9, 19, 27, bias=0.04)    # upper tier
    t.base_grass(18)
    return t


def willow(seed):
    t = Tree(280, 300, seed, "willow")
    t.trunk(110, 28, flare=1.4)
    for side in (-1, 1):
        t.limb(side * 3, 90, side * 36, 130, 9, 3)
    # curtains hang behind and below the dome; the dome is drawn over their roots
    t.strands(0, 80, lambda x: 150 - 34 * (abs(x) / 80) ** 2,
              lambda x: 44 + 40 * (1 - (abs(x) / 80) ** 2) * t.rng.uniform(0.7, 1.15))
    t.canopy(0, 150, 80, 48, 13, 20, 30)
    t.strands(0, 56, lambda x: 128 - 30 * (abs(x) / 56) ** 2,
              lambda x: 26 + 22 * (1 - (abs(x) / 56) ** 2) * t.rng.uniform(0.6, 1.2), t.leaf_pal_light())
    t.base_grass(18)
    return t


def pine(seed, s=1.0):
    t = Tree(220, 340, seed, "pine")
    t.trunk(48 * s, 20 * s, flare=1.2)
    tiers = 5
    base = 34 * s
    top = 232 * s
    for i in range(tiers):
        f = i / (tiers - 1)
        yb = base + (top - base) * 0.78 * f
        ya = yb + (top - base) * (0.42 - 0.08 * f)
        if i == tiers - 1:
            ya = top
        t.tier(yb, ya, (58 - 30 * f) * s, droop=5 * s)
    t.base_grass(14 * s)
    return t


def oak_wide(seed):
    t = Tree(320, 280, seed, "oak")
    t.trunk(62, 32, flare=1.5)
    for side in (-1, 1):
        t.limb(side * 4, 48, side * 50, 88, 10, 3)
    t.canopy(0, 118, 100, 56, 14, 24, 31)
    t.base_grass(20)
    return t


def branchy(seed):
    t = Tree(280, 320, seed, "oak")
    t.limb(0, 0, 6, 130, 26, 10, bend=6)
    for side in (-1, 1):
        for k in range(2):
            ex = side * (11 + 4 * k)
            t.limb(side * 4, 4 + 2 * k, ex, -0.5, 9, 2)
    t.limb(2, 60, -48, 92, 9, 3, bend=4)
    t.limb(4, 96, 50, 120, 8, 3, bend=-4)
    t.limb(5, 122, -34, 166, 7, 3)
    t.canopy(-50, 92, 34, 20, 4, 14, 19)
    t.canopy(52, 120, 34, 22, 4, 14, 19)
    t.canopy(-30, 168, 34, 22, 4, 14, 19)
    t.canopy(10, 194, 44, 28, 6, 15, 21, bias=0.05)
    t.base_grass(16)
    return t


def cypress(seed):
    t = Tree(170, 330, seed, "deep")
    t.trunk(70, 16, flare=1.2)
    t.canopy(0, 132, 30, 84, 20, 12, 17)
    t.base_grass(11)
    return t


def young(seed):
    t = Tree(200, 220, seed, "oak")
    t.trunk(50, 14, flare=1.1)
    t.limb(0, 40, -16, 70, 5, 2)
    t.limb(0, 44, 18, 76, 5, 2)
    t.canopy(0, 96, 42, 38, 8, 14, 19)
    t.base_grass(10)
    return t


def stump(seed):
    t = Tree(100, 80, seed, "oak")
    t.limb(0, 0, 0, 14, 30, 29)
    for side in (-1, 1):
        t.limb(side * 6, 4, side * 21, -0.5, 11, 3)
    # cut top: rings
    oid = t.nid()
    for dy in range(-5, 6):
        for dx in range(-15, 16):
            if (dx / 15.0) ** 2 + (dy / 4.6) ** 2 <= 1:
                X, Y = t.px(dx, 15 + dy)
                ring = int(math.hypot(dx / 15.0, dy / 4.6) * 4.2) % 2
                t.rgb[Y, X] = (214, 176, 120) if ring == 0 else (176, 132, 84)
                t.own[Y, X] = oid
                t.mat[Y, X] = 2
    t.base_grass(12)
    return t


TREES = {
    "tree_oak_round": (lambda: oak_round(11), 1.6),
    "tree_oak_big": (lambda: oak_big(12), 1.4),
    "tree_oak_tall": (lambda: oak_tall(13), 1.7),
    "tree_tiered": (lambda: tiered(14), 1.5),
    "tree_willow": (lambda: willow(15), 2.0),
    "tree_pine_tall": (lambda: pine(16, 1.0), 1.0),
    "tree_pine_small": (lambda: pine(17, 0.8), 1.1),
    "tree_oak_wide": (lambda: oak_wide(18), 1.4),
    "tree_branchy": (lambda: branchy(19), 1.6),
    "tree_cypress": (lambda: cypress(20), 0.9),
    "tree_autumn": (lambda: oak_round(21, "autumn", 0.95), 1.6),
    "young_tree": (lambda: young(22), 1.8),
    "young_tree_depleted": (lambda: stump(23), 0.0),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/environments/props")
    ap.add_argument("--sheet", default=None)
    ap.add_argument("--only", default=None)
    a = ap.parse_args()
    manifest_path = os.path.join(a.out, "props.json")
    manifest = json.load(open(manifest_path)) if os.path.exists(manifest_path) else {}
    tiles = []
    for name, (fn, sway) in TREES.items():
        if a.only and name not in a.only.split(","):
            continue
        t = fn()
        if CHUNK > 1:
            t.downsample(CHUNK)
        img, ax, ay = crop(t.finish(), t.ox, t.oy)
        Image.fromarray(img, "RGBA").save(os.path.join(a.out, f"{name}.png"))
        entry = {"file": f"{name}.png", "size": [int(img.shape[1]), int(img.shape[0])],
                 "anchor": [int(ax), int(ay)], "pixels_per_meter": PPM}
        if sway > 0:
            entry["sway_px"] = round(max(sway / CHUNK, 0.8), 2)  # texels of the shipped sprite
        manifest[name] = entry
        tiles.append(img)
        print(name, img.shape[1], "x", img.shape[0])
    with open(manifest_path, "w") as fh:
        json.dump(dict(sorted(manifest.items())), fh, indent=1)
    if a.sheet and tiles:
        s = 2 * CHUNK
        cw = max(t.shape[1] for t in tiles) * s
        chh = max(t.shape[0] for t in tiles) * s
        cols = 5
        rows = (len(tiles) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * cw, rows * chh), (96, 134, 54, 255))
        for i, tl in enumerate(tiles):
            im = Image.fromarray(tl, "RGBA")
            im = im.resize((im.width * s, im.height * s), Image.NEAREST)
            sheet.alpha_composite(im, ((i % cols) * cw + (cw - im.width) // 2, (i // cols) * chh + chh - im.height))
        sheet.save(a.sheet)


if __name__ == "__main__":
    main()
