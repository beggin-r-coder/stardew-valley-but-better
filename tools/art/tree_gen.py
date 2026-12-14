#!/usr/bin/env python3
"""Pixel-art trees in the style of the team's tree reference sheet.

Drawn at 48 px/m, then rebuilt on a CHUNK x CHUNK grid and shipped at 16 px/m (big pixels).

Style:
  * canopies are stacks of leaf clumps in flat cel tones: a mid body, a big bright
    upper-left patch, a darker lower band, a deep-shadow rim and leaf highlight dabs;
    a clump behind shows its shadow right above the lit top of the clump in front
  * muted olive palette; the outline is the darkest green, never black
  * thick trunks that fork into the canopy, wide root flare, grass at the roots
  * conifers are tiers with big saw-tooth edges; the willow hangs wide, splayed fingers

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
CHUNK = 3
PPM = DRAW_PPM // CHUNK
SWAY_PAD = 3
# The reference palette is authored as final on-screen colour; the scene lighting brightens
# sprites ~1.4x, so trees ask the sprite shader to scale their albedo down (props.json).
ALBEDO = 0.66

# [outline, deep shadow, shade, mid, light, highlight]; olive greens sampled from the
# reference sheet (muted, yellow-leaning lights, blue-leaning shadows).
LEAF = {
    "oak": [(24, 48, 32), (32, 62, 38), (54, 92, 42), (88, 130, 44), (148, 182, 48), (176, 202, 72)],
    "deep": [(20, 42, 30), (28, 56, 36), (46, 82, 40), (76, 116, 42), (128, 164, 46), (158, 188, 62)],
    "pine": [(18, 42, 32), (26, 58, 38), (50, 90, 42), (88, 128, 42), (128, 164, 48), (156, 186, 64)],
    "willow": [(24, 48, 32), (34, 70, 40), (66, 108, 42), (102, 142, 43), (156, 188, 48), (184, 208, 80)],
    "autumn": [(60, 30, 22), (96, 46, 26), (148, 74, 32), (196, 112, 40), (226, 156, 58), (242, 196, 96)],
}
BARK = [(44, 30, 24), (84, 58, 42), (120, 82, 51), (152, 98, 61), (178, 116, 68)]
GRASS = [(34, 62, 32), (70, 112, 42), (112, 150, 46), (150, 182, 56)]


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
        self.n_dab = value_noise(w, h, 2 * CHUNK, nrng)      # leaf-sized highlight dabs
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
        """One leaf clump centred at tree coords (cx, cy), shaded in flat cel tones like the
        reference: a mid-green body, a lighter top-left patch with a stepped edge, a darker
        lower band, a deep-shadow underside rim and a few leaf-sized highlight dabs."""
        pal = pal or self.pal
        oid = self.nid()
        lobes = self.rng.randint(5, 7)
        ph = self.rng.uniform(0, 6.28)
        ph2 = self.rng.uniform(0, 6.28)
        X, Y = self.px(cx, cy)
        R = int(r * 1.25) + 2
        ccx, crx = canopy if canopy else (cx, r)
        jit = 0.8 * CHUNK
        side = (cx - ccx) / max(crx, 1)               # -1 left .. 1 right of the canopy
        hl = 0.86 + bias * 1.6 - 0.14 * side          # size of the lit patch
        dk = 0.18 - bias * 1.4 - 0.16 * side          # where the shade band starts
        hx, hy = X - 0.26 * r, Y - 0.42 * r
        for py in range(max(0, Y - R), min(self.h, Y + R + 1)):
            for qx in range(max(0, X - R), min(self.w, X + R + 1)):
                dx, dy = qx - X, py - Y
                d = math.hypot(dx, dy)
                a = math.atan2(dy, dx)
                edge = r * (1 + 0.1 * math.sin(lobes * a + ph) + 0.05 * math.sin(2.3 * lobes * a + ph2)) \
                    + jit * (self.n_small[py, qx] - 0.5) * 2
                if d > edge:
                    continue
                ny = dy / max(r, 1)
                nx = dx / max(r, 1)
                ns = self.n_small[py, qx] - 0.5
                dab = self.n_dab[py, qx]
                if (d > edge - 2.2 * CHUNK and ny > 0.05 + 0.3 * ns) or ny > 0.62 + 0.3 * ns:
                    tone = 1                                   # underside rim
                elif ny + 0.25 * nx > dk + 0.5 * ns:
                    tone = 2                                   # shade band
                elif math.hypot(qx - hx, py - hy) < r * (hl + 0.35 * ns) and ny < 0.22:
                    tone = 4                                   # lit patch
                else:
                    tone = 3
                if dab > 0.84 and tone in (3, 4):
                    tone += 1                                  # leaf highlight
                elif dab < 0.12 and tone == 3:
                    tone -= 1                                  # leaf shadow
                self.rgb[py, qx] = pal[tone]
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
            self.puff(x, y, r, bias + 0.2 * (depth - 0.5), canopy=(cx, rx), pal=pal)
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
                    k = 4 if u < -0.45 else 3 if u < 0.2 else 2 if u < 0.6 else 1
                    if streak and k > 1:
                        k -= 1                          # dark bark lines
                    c = BARK[k]
                    self.rgb[Y, X] = c
                    self.own[Y, X] = oid
                    self.mat[Y, X] = 2

    def trunk(self, top, w0, lean=0.0, flare=1.0):
        w0 *= 1.3
        self.limb(0, 0, lean, top, w0, w0 * 0.8, bend=self.rng.uniform(-2, 2))
        # fork: two thick boughs rising from the top of the trunk into the canopy
        for side in (-1, 1):
            self.limb(lean, top - 6, lean + side * w0 * 0.7, top + 22, w0 * 0.45, 2 * CHUNK,
                      bend=side * 2)
        # root flare
        for side in (-1, 1):
            for k in range(2):
                ex = side * (w0 * 0.5 + self.rng.uniform(8, 16) * flare)
                self.limb(side * w0 * 0.15, 8 + k * 4, ex, -0.5, w0 * 0.5, 2.0 * CHUNK)

    def base_grass(self, spread):
        """A tuft of grass around the roots: blades one shipped texel wide."""
        c = CHUNK
        for k in range(int(spread * 2.4 / c) + 4):
            x0 = round(self.rng.uniform(-spread * 1.5, spread * 1.5) / c) * c
            h = self.rng.randint(2, 4) * c
            lean = self.rng.choice([-1, 0, 0, 1])
            oid = self.nid()
            for i in range(h):
                xx = x0 + (lean * c if i >= h * 0.6 else 0)
                for j in range(c):
                    X, Y = self.px(xx + j, -c + i)
                    if 0 <= X < self.w and 0 <= Y < self.h:
                        self.rgb[Y, X] = GRASS[3] if i >= h - c else GRASS[2] if i >= c else GRASS[1]
                        self.own[Y, X] = oid
                        self.mat[Y, X] = 3

    # -------------------------------------------------------------- conifer & willow parts
    def tier(self, y_base, y_apex, half_w, droop=4.0, pal=None):
        pal = pal or self.pal
        oid = self.nid()
        period = self.rng.uniform(4.0, 5.5) * CHUNK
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
                ns = self.n_small[Y, X] - 0.5
                s = -0.7 * x / max(half_w, 1) + 0.35 * (y - y_base) / max(H, 1) + 0.5 * ns
                if y < edge + 1.4 * CHUNK:
                    tone = 1                         # shadow under each tier's jagged lip
                elif s > 0.16:
                    tone = 4
                elif s > -0.3:
                    tone = 3
                else:
                    tone = 2
                dab = self.n_dab[Y, X]
                if dab > 0.8 and tone > 1:
                    tone = min(tone + 1, 5)
                elif dab < 0.16 and tone in (3, 4):
                    tone -= 1
                c = pal[tone]
                self.rgb[Y, X] = c
                self.own[Y, X] = oid
                self.mat[Y, X] = 1

    def leaf_pal_light(self):
        """Palette shifted one step lighter, for front curtains."""
        p = self.pal
        return [p[1], p[2], p[3], p[4], p[5], p[5]]

    def strands(self, cx, x_half, top_fn, length_fn, pal=None):
        """Hanging willow fingers: 4-6 texel wide leafy lobes with rounded tips, lit on the
        left, a deep-shadow texel on the right that reads as the gap to the next finger."""
        pal = pal or self.pal
        c = CHUNK
        x = -x_half
        while x <= x_half:
            oid = self.nid()
            gw = self.rng.choice([4, 5, 5, 6]) * c
            top = top_fn(x + gw / 2)
            L = length_fn(x + gw / 2) * self.rng.uniform(0.7, 1.1)
            for i in range(int(L)):
                t = i / max(L, 1)
                rem = L - i
                inset = 2 * c if (rem < c or i < c) else c if (rem < 2.5 * c or i < 2.5 * c) else 0
                for dx in range(inset, gw - inset):
                    splay = (x + gw / 2) / max(x_half, 1) * 0.18 * i
                    X, Y = self.px(cx + x + dx + splay, top - i)
                    if not (0 <= X < self.w and 0 <= Y < self.h):
                        continue
                    u = (dx - inset) / max(gw - 2 * inset, 1)
                    if dx >= gw - inset - c:
                        tone = 1
                    elif u < 0.34:
                        tone = 4
                    elif u < 0.7:
                        tone = 3
                    else:
                        tone = 2
                    if t > 0.6 + 0.3 * (self.n_small[Y, X] - 0.5) and tone > 2:
                        tone -= 1                                  # tips sit in shade
                    if self.n_dab[Y, X] > 0.86 and 2 <= tone < 5:
                        tone += 1
                    self.rgb[Y, X] = pal[tone]
                    self.own[Y, X] = oid
                    self.mat[Y, X] = 1
            x += gw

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
        # where a clump in front overlaps one behind it, the clump behind shows its shaded
        # underside right above the front clump's lit top (deep shadow 1 texel, shade 2-3)
        lum = self.rgb.astype(np.int32).sum(axis=2)
        for dist, tone in ((3, 2), (2, 2), (1, 1)):
            nown = shifted(self.own, dist, 0, -1)
            nmat = shifted(self.mat, dist, 0, 0)
            over = filled & (self.mat == 1) & (nmat == 1) & (nown > self.own)
            c = np.array(self.pal[tone])
            over &= lum > int(c.sum())
            rgba[over, :3] = c
        # outline, coloured by what it wraps
        out_leaf = np.zeros_like(filled)
        out_bark = np.zeros_like(filled)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            nmat = shifted(self.mat, dy, dx, 0)
            out_leaf |= ~filled & ((nmat == 1) | (nmat == 3))
            out_bark |= ~filled & (nmat == 2)
        rgba[out_bark, :3] = BARK[0]
        rgba[out_bark, 3] = 255
        rgba[out_leaf, :3] = self.pal[0]  # dark green, never black
        rgba[out_leaf, 3] = 255
        return rgba


def crop(rgba, ox, oy):
    if rgba.shape[0] < oy + 2:  # make room below the root after a downsample
        rgba = np.concatenate([rgba, np.zeros((oy + 2 - rgba.shape[0],) + rgba.shape[1:], rgba.dtype)])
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
    t.canopy(0, 140 * s, 74 * s, 56 * s, 8, 26 * s, 34 * s)
    t.base_grass(16 * s)
    return t


def oak_big(seed):
    t = Tree(300, 320, seed, "deep")
    t.trunk(80, 32, flare=1.5)
    for side in (-1, 1):
        t.limb(side * 4, 56, side * 44, 100, 10, 3)
        t.limb(side * 2, 70, side * 18, 120, 7, 3)
    t.canopy(0, 160, 94, 70, 11, 28, 37)
    t.base_grass(20)
    return t


def oak_tall(seed):
    t = Tree(240, 330, seed, "oak")
    t.trunk(84, 22, flare=1.2)
    t.limb(0, 70, -16, 120, 7, 3)
    t.limb(0, 80, 18, 140, 7, 3)
    t.canopy(0, 160, 52, 86, 9, 22, 29)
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
    back = [t.pal[0], t.pal[1], t.pal[1], t.pal[2], t.pal[3], t.pal[4]]
    t.strands(0, 86, lambda x: 150 - 30 * (abs(x) / 86) ** 2,
              lambda x: 46 + 44 * (1 - (abs(x) / 86) ** 2) * t.rng.uniform(0.45, 1.15), back)
    t.canopy(0, 160, 74, 36, 7, 22, 30)
    t.strands(0, 70, lambda x: 170 - 34 * (abs(x) / 70) ** 2 + t.rng.uniform(-6, 6),
              lambda x: 40 + 46 * (1 - (abs(x) / 70) ** 2) * t.rng.uniform(0.4, 1.15), t.leaf_pal_light())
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
        t.tier(yb, ya, (60 - 30 * f) * s, droop=4 * CHUNK * s)
    t.base_grass(14 * s)
    return t


def oak_wide(seed):
    t = Tree(320, 280, seed, "oak")
    t.trunk(62, 32, flare=1.5)
    for side in (-1, 1):
        t.limb(side * 4, 48, side * 50, 88, 10, 3)
    t.canopy(0, 128, 100, 54, 10, 28, 35)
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
    t.canopy(0, 132, 30, 84, 12, 15, 21)
    t.base_grass(11)
    return t


def young(seed):
    t = Tree(200, 220, seed, "oak")
    t.trunk(50, 14, flare=1.1)
    t.limb(0, 40, -16, 70, 5, 2)
    t.limb(0, 44, 18, 76, 5, 2)
    t.canopy(0, 96, 42, 38, 6, 17, 22)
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
                 "anchor": [int(ax), int(ay)], "pixels_per_meter": PPM, "albedo": ALBEDO}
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
