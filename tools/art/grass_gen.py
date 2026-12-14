#!/usr/bin/env python3
"""Hand-style pixel-art grass tufts, flowers, clover and meadow patches.

Each sprite is drawn directly on the pixel grid (1 art pixel = 1 texel at
48 px/m), not raymarched:
  * blades are tapered, curved strokes fanning out from a shared root
  * back blades are darker, front blades lighter, with a lit edge on each blade
  * a 1 px dark outline wraps the silhouette and separates overlapping blades
  * flower heads, clover leaves and pebbles use the same outline rules

Output: assets/environments/props/grass_*.png and entries in props.json
(anchor = root of the tuft, which the decor builder plants on the terrain).

usage: python3 tools/art/grass_gen.py [--out assets/environments/props] [--sheet preview.png]
"""
import argparse
import json
import math
import os
import random

import numpy as np
from PIL import Image

PPM = 48

# ---------------------------------------------------------------- palette
OUT = (28, 52, 22)
G = {  # green ramp, dark -> light
    0: (44, 80, 28),
    1: (64, 110, 34),
    2: (92, 142, 40),
    3: (128, 178, 52),
    4: (166, 206, 72),
}
STEM = (52, 92, 30)
FLOWERS = {
    "white": {"petal": (240, 236, 214), "shade": (196, 192, 170), "eye": (232, 170, 48)},
    "yellow": {"petal": (246, 198, 52), "shade": (214, 146, 34), "eye": (255, 236, 140)},
    "red": {"petal": (220, 72, 62), "shade": (160, 40, 44), "eye": (250, 150, 120)},
    "pink": {"petal": (236, 150, 166), "shade": (190, 98, 122), "eye": (252, 206, 214)},
}
STONE = [(78, 74, 84), (112, 108, 116), (150, 146, 152), (182, 178, 182)]
DIRT = [(92, 62, 40), (122, 86, 54)]


class Canvas:
    """Indexed drawing: colour, owner id (for inner outlines) and draw order."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.rgb = np.zeros((h, w, 3), np.uint8)
        self.own = np.full((h, w), -1, np.int32)
        self.next_id = 0
        # root at bottom centre, a few rows above the bottom for the outline
        self.ox, self.oy = w // 2, h - 3

    def new_id(self):
        self.next_id += 1
        return self.next_id

    def put(self, x, y, col, oid):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.rgb[y, x] = col
            self.own[y, x] = oid

    def to_px(self, x, y):
        """art coords (x right, y up from root) -> pixel"""
        return self.ox + x, self.oy - y

    # ------------------------------------------------------------ primitives
    def blade(self, bx, lean, length, curl=0.35, width=2.6, ramp=(1, 2, 3), lit_left=True, tip_hi=True):
        """Tapered curved blade. lean: radians from vertical (+ = right)."""
        oid = self.new_id()
        steps = max(8, int(length * 3))
        x, y = float(bx), 0.0
        pts = []
        for i in range(steps + 1):
            t = i / steps
            a = lean + curl * t * t * (1 if lean >= 0 else -1)
            pts.append((x, y, t, a))
            x += math.sin(a) * length / steps
            y += math.cos(a) * length / steps
        dark, mid, light = (G[r] for r in ramp)
        cover = {}
        for (x, y, t, a) in pts:
            hw = max(0.5, width * 0.5 * (1.0 - t) ** 0.65 + 0.15)
            nx, ny = math.cos(a), -math.sin(a)  # across-blade direction (right side)
            r = int(math.ceil(hw)) + 1
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    px, py = round(x + dx), round(y + dy)
                    ddx, ddy = px - x, py - y
                    across = ddx * nx + ddy * ny
                    if abs(across) <= hw and (ddx * ddx + ddy * ddy) <= (hw + 0.6) ** 2:
                        key = (px, py)
                        s = across / max(hw, 0.5)
                        if key not in cover or abs(s) < abs(cover[key][0]):
                            cover[key] = (s, t)
        for (px, py), (s, t) in cover.items():
            lit = (s < -0.15) if lit_left else (s > 0.15)
            if t < 0.1:
                col = dark
            elif lit:
                col = light if not (tip_hi and t > 0.72) else G[min(4, ramp[2] + 1)]
            else:
                col = mid
            X, Y = self.to_px(px, py)
            self.put(X, Y, col, oid)
        return pts[-1]

    def disc(self, cx, cy, r, col, shade=None, hi=None, oid=None, squash=1.0):
        oid = oid or self.new_id()
        R = int(math.ceil(r)) + 1
        for dy in range(-R, R + 1):
            for dx in range(-R, R + 1):
                d = (dx * dx + (dy / squash) ** 2) ** 0.5
                if d <= r + 0.25:
                    c = col
                    if shade is not None and (dy < -r * 0.25 or dx > r * 0.45):
                        c = shade
                    if hi is not None and dx <= -r * 0.3 and dy >= r * 0.3 * squash:
                        c = hi
                    X, Y = self.to_px(cx + dx, cy + dy)
                    self.put(X, Y, c, oid)
        return oid

    def mound(self, half_w, h, ramp=(1, 2)):
        """Dark base the blades grow from (reads as the shadowed heart of the clump)."""
        oid = self.new_id()
        for dx in range(-half_w, half_w + 1):
            top = h * (1 - (dx / (half_w + 0.5)) ** 2)
            for y in range(0, int(math.ceil(top)) + 1):
                c = G[ramp[0]] if y < top * 0.55 else G[ramp[1]]
                X, Y = self.to_px(dx, y)
                self.put(X, Y, c, oid)
        return oid

    # ------------------------------------------------------------ finishing
    def outline(self):
        filled = self.own >= 0
        h, w = filled.shape
        out = np.zeros_like(filled)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sh = np.zeros_like(filled)
            ys = slice(max(dy, 0), h + min(dy, 0))
            yd = slice(max(-dy, 0), h + min(-dy, 0))
            xs = slice(max(dx, 0), w + min(dx, 0))
            xd = slice(max(-dx, 0), w + min(-dx, 0))
            sh[yd, xd] = filled[ys, xs]
            out |= sh & ~filled
        # inner lines: a pixel of an older (behind) shape touching a newer (front)
        # shape from above/side becomes outline, like the separation in hand-drawn tufts
        inner = np.zeros_like(filled)
        own = self.own
        for dy, dx in ((-1, 0), (0, -1), (0, 1)):
            nb = np.full_like(own, -1)
            ys = slice(max(dy, 0), h + min(dy, 0))
            yd = slice(max(-dy, 0), h + min(-dy, 0))
            xs = slice(max(dx, 0), w + min(dx, 0))
            xd = slice(max(-dx, 0), w + min(-dx, 0))
            nb[yd, xd] = own[ys, xs]
            inner |= filled & (nb > own) & (nb >= 0)
        rgba = np.zeros((h, w, 4), np.uint8)
        rgba[filled, :3] = self.rgb[filled]
        rgba[filled, 3] = 255
        rgba[inner, :3] = G[0]   # softer than the silhouette outline
        rgba[out, :3] = OUT
        rgba[out, 3] = 255
        return rgba


def crop(rgba, ox, oy, pad=1):
    a = rgba[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, rgba.shape[0])
    half = max(ox - xs.min(), xs.max() + 1 - ox) + pad
    x0, x1 = max(ox - half, 0), min(ox + half, rgba.shape[1])
    return rgba[y0:y1, x0:x1], ox - x0, oy - y0


# ---------------------------------------------------------------- sprite recipes
def fan(rng, c, n, spread, lmin, lmax, width=2.6, base_jit=2, curl=(0.15, 0.55), mound=None, light=False):
    """n blades fanned across +-spread radians; back row first (darker)."""
    if mound:
        c.mound(*mound)
    order = list(range(n))
    rng.shuffle(order)
    leans = sorted([(-spread + 2 * spread * (i + rng.uniform(0.1, 0.9)) / n) for i in range(n)], key=abs)
    # outer (strongly leaning) blades drawn first = behind; central ones in front
    leans = leans[::-1]
    for k, lean in enumerate(leans):
        front = k >= n // 2
        ramp = (2, 3, 4) if (front and light) else (1, 3, 4) if front else (1, 2, 3)
        length = rng.uniform(lmin, lmax) * (1.0 - 0.35 * abs(lean) / max(spread, 0.01))
        c.blade(rng.uniform(-base_jit, base_jit), lean, length, curl=rng.uniform(*curl),
                width=width * rng.uniform(0.85, 1.15), ramp=ramp, lit_left=lean > -0.1)


def flower_head(c, kind, x, y, style="cross"):
    f = FLOWERS[kind]
    oid = c.new_id()
    if style == "cross":      # daisy-like
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
            col = f["petal"] if (dx == 0 or dy == 0) else f["shade"]
            if abs(dx) + abs(dy) == 2 and (dx + dy) % 2 == 0:
                continue
            X, Y = c.to_px(x + dx, y + dy)
            c.put(X, Y, col, oid)
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
            X, Y = c.to_px(x + dx, y + dy)
            c.put(X, Y, f["petal"], oid)
        X, Y = c.to_px(x, y)
        c.put(X, Y, f["eye"], oid)
    elif style == "cup":      # buttercup / tulip: small rounded head
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1, 2):
                if dy == 2 and dx != 0:
                    continue
                col = f["petal"] if dx <= 0 and dy >= 0 else f["shade"]
                X, Y = c.to_px(x + dx, y + dy)
                c.put(X, Y, col, oid)
        X, Y = c.to_px(x - 1, y + 1)
        c.put(X, Y, f["eye"], oid)
    elif style == "bloom":    # big clustered blossom
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if abs(dx) == 2 and abs(dy) == 2:
                    continue
                col = f["petal"] if (dx + dy) % 2 == 0 else f["shade"]
                if dx <= -1 and dy >= 1:
                    col = f["eye"]
                X, Y = c.to_px(x + dx, y + dy)
                c.put(X, Y, col, oid)


def stem(c, x0, x1, h):
    oid = c.new_id()
    for i in range(int(h) + 1):
        t = i / max(h, 1)
        X, Y = c.to_px(round(x0 + (x1 - x0) * t * t), i)
        c.put(X, Y, STEM, oid)


def pebble(c, x, y, r, squash=0.6):
    c.disc(x, y, r, STONE[1], shade=STONE[0], hi=STONE[2], squash=squash)


def clover(rng, c, n, spread):
    c.mound(int(spread * 0.6), 2, (0, 1))
    pts = [(rng.uniform(-spread, spread), rng.uniform(1, 6)) for _ in range(n)]
    pts.sort(key=lambda p: -p[1])   # back (higher) first
    for (x, y) in pts:
        front = y < 3.5
        col, shade, hi = (G[3], G[2], G[4]) if front else (G[2], G[1], G[3])
        c.disc(x, y, rng.uniform(1.7, 2.6), col, shade=shade, hi=hi)


def make(name, seed):
    rng = random.Random(seed * 7919 + 17)
    c = Canvas(96, 72)
    if name == "grass_sprout":
        fan(rng, c, 4, 1.0, 6, 9, width=3.4, mound=(3, 2))
    elif name == "grass_short":
        fan(rng, c, 5, 1.15, 8, 12, width=3.6, mound=(5, 3))
    elif name == "grass_fan":
        fan(rng, c, 6, 1.2, 12, 17, width=4.0, mound=(6, 3))
    elif name == "grass_tall":
        fan(rng, c, 6, 0.95, 16, 22, width=3.8, curl=(0.2, 0.6), mound=(5, 3), light=True)
    elif name == "grass_wide":
        fan(rng, c, 8, 1.35, 9, 14, width=4.0, base_jit=5, mound=(9, 4))
    elif name == "grass_lush":
        fan(rng, c, 8, 1.25, 12, 17, width=4.4, base_jit=4, mound=(8, 4), light=True)
    elif name == "grass_wisp":
        fan(rng, c, 5, 0.85, 15, 21, width=3.2, curl=(0.4, 0.9), mound=(4, 2))
    elif name == "grass_clover":
        clover(rng, c, 7, 6)
    elif name == "grass_clover_big":
        clover(rng, c, 11, 10)
        fan(rng, c, 3, 0.7, 7, 10, width=3.2)
    elif name.startswith("flower_"):
        kind = name.split("_")[1]
        style = {"white": "cross", "yellow": "cup", "red": "cup", "pink": "bloom"}[kind]
        heads = [(-5, rng.uniform(10, 12)), (4, rng.uniform(12, 14))]
        if kind in ("white", "pink"):
            heads.append((rng.choice([-1, 1]) * 1, rng.uniform(14, 16)))
        fan(rng, c, 4, 1.0, 7, 10, width=3.6, mound=(6, 3))
        for (hx, hy) in heads:
            stem(c, hx * 0.3, hx, hy - 2)
            flower_head(c, kind, hx, hy, style)
        fan(rng, c, 4, 1.25, 6, 9, width=3.6)   # foreground leaves over the stems
    elif name == "grass_stones":
        fan(rng, c, 6, 1.2, 11, 16, width=4.0, mound=(7, 3))
        pebble(c, -6, 2, 3.6, 0.75)
        pebble(c, -1, 1, 2.6, 0.75)
    elif name.startswith("meadow_"):
        idx = int(name[-1])
        half = 22 if idx == 1 else 28
        c2 = c
        # dirt lip and base
        oid = c2.new_id()
        for dx in range(-half, half + 1):
            e = 1 - (dx / (half + 0.5)) ** 2
            for y in range(-1, int(2 + 5 * e)):
                col = DIRT[0] if y < 0 else G[0] if y < 2 else G[1]
                X, Y = c2.to_px(dx, y)
                c2.put(X, Y, col, oid)
        for k in range(int(half * 0.55)):
            bx = rng.uniform(-half + 3, half - 3)
            e = 1 - (bx / half) ** 2
            c2.ox += int(bx)
            c2.oy -= int(3 * e)
            fan(rng, c2, 3, 1.0, 6 + 7 * e, 9 + 8 * e, width=3.8, base_jit=1, light=k % 2 == 0)
            c2.ox -= int(bx)
            c2.oy += int(3 * e)
        flowers = ["white", "white", "yellow"] if idx == 1 else ["white", "yellow", "yellow", "white"]
        for kind in flowers:
            fx = rng.uniform(-half + 6, half - 6)
            fy = rng.uniform(5, 9)
            flower_head(c2, kind, fx, fy, "cross" if kind == "white" else "cup")
        pebble(c2, rng.uniform(-half + 6, -4), 1, 3.0)
        if idx == 2:
            pebble(c2, rng.uniform(6, half - 6), 1, 3.4)
    else:
        raise ValueError(name)
    rgba = c.outline()
    return crop(rgba, c.ox, c.oy)


NAMES = [
    "grass_sprout", "grass_short", "grass_fan", "grass_tall", "grass_wide", "grass_lush", "grass_wisp",
    "grass_clover", "grass_clover_big", "grass_stones",
    "flower_white", "flower_yellow", "flower_red", "flower_pink",
    "meadow_1", "meadow_2",
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/environments/props")
    ap.add_argument("--sheet", default=None, help="also write an upscaled preview sheet")
    a = ap.parse_args()
    manifest_path = os.path.join(a.out, "props.json")
    manifest = json.load(open(manifest_path)) if os.path.exists(manifest_path) else {}
    tiles = []
    for i, name in enumerate(NAMES):
        img, ax, ay = make(name, i + 1)
        Image.fromarray(img, "RGBA").save(os.path.join(a.out, f"{name}.png"))
        manifest[name] = {"file": f"{name}.png", "size": [int(img.shape[1]), int(img.shape[0])],
                          "anchor": [int(ax), int(ay)], "pixels_per_meter": PPM}
        tiles.append(img)
        print(name, img.shape[1], "x", img.shape[0])
    with open(manifest_path, "w") as fh:
        json.dump(dict(sorted(manifest.items())), fh, indent=1)
    if a.sheet:
        cols, cell, s = 6, 64, 8
        rows = (len(tiles) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * cell * s, rows * cell * s), (96, 134, 54, 255))
        for i, t in enumerate(tiles):
            im = Image.fromarray(t, "RGBA")
            im = im.resize((im.width * s, im.height * s), Image.NEAREST)
            x = (i % cols) * cell * s + (cell * s - im.width) // 2
            y = (i // cols) * cell * s + (cell * s - im.height) // 2
            sheet.alpha_composite(im, (x, y))
        sheet.save(a.sheet)


if __name__ == "__main__":
    main()
