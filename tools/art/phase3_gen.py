#!/usr/bin/env python3
"""
Phase 3 art: building / mine textures, the crop growth atlas, mine deposit props
and inventory icons for every Phase 3 item and buildable.

Same pipeline and palette discipline as the earlier generators:
  * textures: seamless, 48 texels / metre, quantised to shared ramps
  * props + icons: the SDF PixelRig renderer from character_gen (via env_gen)
  * crops: hand-placed 2D pixel art, 32x48 cells, anchored bottom-centre
No baked shadows or glow: lighting comes from the engine.

Usage: python3 tools/art/phase3_gen.py [--only icons|props|textures|crops|glyphs]
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import character_gen as cg  # noqa: E402

# ---- extra ramps (registered before any rendering so material ids exist) -----
EXTRA_RAMPS = {
    "copper":   ["#3a1a10", "#7a3a1e", "#b0602e", "#d88a48", "#f2b878"],
    "coal":     ["#0a0a0c", "#16161a", "#24242a", "#36363e", "#4c4c56"],
    "crystal":  ["#1a3a5a", "#2a6a9a", "#48a2cc", "#86d2ec", "#d6f6ff"],
    "wheat":    ["#5a4214", "#94702a", "#c49c3e", "#e2c25a", "#f6e08a"],
    "carrot":   ["#5a1e0a", "#a2401a", "#d4642a", "#ee8a3c", "#fcb466"],
    "tomato":   ["#4a0e10", "#8e1e1e", "#c8342a", "#e85a40", "#fc9070"],
    "potato":   ["#3e2a18", "#6a4c2c", "#94703e", "#b89256", "#d6b47a"],
    "turnip":   ["#3e1a3a", "#7a3a6e", "#b46aa0", "#e0b4d0", "#f8eef0"],
    "scale":    ["#2a3038", "#4e5a66", "#7a8896", "#a8b6c2", "#dce6ee"],
    "perch":    ["#22301a", "#3e5a26", "#6a8a34", "#a4b44a", "#dcd67a"],
    "carp":     ["#4a2a0e", "#8a5418", "#c88a2a", "#e8b448", "#f8dc86"],
    "trout":    ["#3a2a3a", "#6a5a6e", "#a08aa0", "#d4b0b8", "#f4dede"],
    "catfish":  ["#1e1a16", "#3a3228", "#5a4e3c", "#7c6c52", "#a2926e"],
    "silverfin": ["#183a4a", "#2e6a86", "#5aa4c0", "#a2dcec", "#f2feff"],
    "soup":     ["#4a2010", "#8a4a1e", "#c07a34", "#dea456", "#f4ce84"],
    "bread":    ["#4a2a10", "#8a5a24", "#be8a3c", "#dcb262", "#f2d896"],
    "linen":    ["#5a5650", "#948e84", "#c2bcae", "#e0dacc", "#f6f2e8"],
    "rugred":   ["#3a1212", "#6a1e1c", "#94302a", "#b84c3a", "#d4745a"],
    "tea":      ["#2a3a14", "#4a6020", "#6e8a2e", "#9ab444", "#c8d878"],
}
for _n, _r in EXTRA_RAMPS.items():
    if _n not in cg.RAMPS:
        cg.RAMPS[_n] = _r
cg.MAT_NAMES = list(cg.RAMPS.keys())
cg.MAT_ID = {n: i for i, n in enumerate(cg.MAT_NAMES)}
cg.RAMP_RGB = np.array([[cg.hex_rgb(c) for c in cg.RAMPS[n]] for n in cg.MAT_NAMES], dtype=np.uint8)

import env_gen as eg  # noqa: E402  (after the ramp registration)
import texture_gen as tg  # noqa: E402
from character_gen import T, Rx, Ry, Rz, chain  # noqa: E402

Builder = eg.Builder


def R(name):
    return np.array([cg.hex_rgb(c) for c in cg.RAMPS[name]], dtype=np.uint8)


# =============================================================================
# Textures (96 px = 2 m at 48 texels / metre)
# =============================================================================
def _img(S):
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    return img


def tex_soil(S=96, seed=31):
    """Tilled soil: dark furrows running across the plot."""
    r = R("wood")
    f = tg.fbm(S, seed, ((6, 0.5), (12, 0.3), (24, 0.2)))
    img = _img(S)
    y = np.arange(S)[:, None]
    furrow = (np.sin(y / S * 2 * np.pi * 8) + (f - 0.5) * 0.9)
    img[:, :, :3] = tg.quantise(furrow, np.array([r[0], r[1], r[2], r[1]]), [-0.6, 0.1, 0.75])
    tg.speckles(img, [R("stone")[2], R("stone")[3]], 40, seed)
    return img


def tex_cave_rock(S=96, seed=32):
    r = R("stone")
    f = tg.fbm(S, seed, ((3, 0.4), (6, 0.35), (12, 0.25)))
    g = tg.fbm(S, seed + 5, ((8, 0.6), (16, 0.4)))
    img = _img(S)
    img[:, :, :3] = tg.quantise(f * 0.75 + g * 0.25, np.array([r[0], r[1], r[1], r[2], r[3]]), [0.3, 0.42, 0.55, 0.68])
    strata = (np.abs(np.sin(np.arange(S)[:, None] / S * 2 * np.pi * 5 + f * 4)) < 0.08)
    img[strata, :3] = r[0]
    return img


def tex_cave_floor(S=96, seed=33):
    r = R("stone")
    f = tg.fbm(S, seed)
    img = _img(S)
    img[:, :, :3] = tg.quantise(f, np.array([r[0], r[1], r[2]]), [0.4, 0.6])
    tg.speckles(img, [r[3], R("wood")[1]], 70, seed)
    return img


def tex_cave_water(S=96, seed=34):
    f = tg.fbm(S, seed, ((4, 0.5), (8, 0.5)))
    pal = np.array([[14, 30, 42], [20, 44, 58], [30, 62, 78], [56, 98, 112]], dtype=np.uint8)
    img = _img(S)
    img[:, :, :3] = tg.quantise(f, pal, [0.4, 0.55, 0.72])
    return img


def tex_floorboards(S=96, seed=35):
    return tg.tex_planks(S, seed, board=8)


def tex_thatch(S=96, seed=36):
    r = R("fiber")
    img = _img(S)
    rng = np.random.default_rng(seed)
    f = tg.fbm(S, seed)
    img[:, :, :3] = tg.quantise(f, r[1:4], [0.42, 0.6])
    for _ in range(420):
        x = int(rng.integers(0, S))
        y = int(rng.integers(0, S))
        ln = int(rng.integers(5, 12))
        c = r[int(rng.integers(2, 5))]
        for k in range(ln):
            img[(y + k) % S, (x + k // 4) % S, :3] = c
    for y in range(0, S, 12):
        img[y, :, :3] = r[0]
    return img


def tex_linen(S=96, seed=37):
    r = R("linen")
    img = _img(S)
    yy, xx = np.mgrid[0:S, 0:S]
    weave = ((xx // 2 + yy // 2) % 2) * 0.15 + tg.fbm(S, seed) * 0.85
    img[:, :, :3] = tg.quantise(weave, r[1:4], [0.42, 0.62])
    return img


def tex_rug(S=96, seed=38):
    r = R("rugred")
    g = R("brass")
    img = _img(S)
    yy, xx = np.mgrid[0:S, 0:S]
    d = np.maximum(np.abs(xx - S / 2 + 0.5), np.abs(yy - S / 2 + 0.5))
    f = tg.fbm(S, seed)
    img[:, :, :3] = tg.quantise(f, r[2:4], [0.55])
    for b, col in ((44, r[0]), (40, g[2]), (30, r[1]), (16, g[1]), (8, r[3])):
        img[(d >= b - 2) & (d < b), :3] = col
    return img


def tex_iron_plate(S=96, seed=39):
    r = R("iron")
    img = _img(S)
    f = tg.fbm(S, seed)
    img[:, :, :3] = tg.quantise(f, r[1:4], [0.45, 0.65])
    for y in range(0, S, 24):
        img[y, :, :3] = r[0]
        for x in range(4, S, 16):
            img[y + 4, x, :3] = r[4]
    return img


def tex_red_bricks(S=96, seed=40):
    img = tg.tex_bricks(S, seed, 12, 24)
    # recolour the stone bricks to a fired-clay ramp (mortar stays grey)
    st = R("stone")
    cl = R("copper")
    for i in range(2, 5):
        m = np.all(img[:, :, :3] == st[i], axis=2)
        img[m, :3] = cl[i - 1]
    return img


def tex_leaves(S=48, seed=41):
    r = R("foliage")
    f = tg.fbm(S, seed, ((6, 0.6), (12, 0.4)))
    img = _img(S)
    img[:, :, :3] = tg.quantise(f, r[1:5], [0.38, 0.52, 0.66])
    return img


TEXTURES = {
    "soil": tex_soil, "cave_rock": tex_cave_rock, "cave_floor": tex_cave_floor, "cave_water": tex_cave_water,
    "floorboards": tex_floorboards, "thatch": tex_thatch, "linen": tex_linen, "rug": tex_rug,
    "iron_plate": tex_iron_plate, "red_bricks": tex_red_bricks, "leaves": tex_leaves,
}


# =============================================================================
# Crop atlas: 5 stages x 6 crops, 32 x 48 px cells, bottom-centre anchor
# =============================================================================
CROPS = [  # row: (leaf ramp, produce ramp, shape)
    ("wheat", "fiber", "wheat", "stalks"),
    ("carrot", "herb", "carrot", "tops"),
    ("potato", "foliage", "potato", "bush"),
    ("tomato", "foliage_b", "tomato", "vine"),
    ("turnip", "herb", "turnip", "bulb"),
    ("medicinal_herb", "tea", "petal_w", "herb"),
]


def _px(img, x, y, col):
    if 0 <= x < img.shape[1] and 0 <= y < img.shape[0]:
        img[y, x, :3] = col
        img[y, x, 3] = 255


def _leaf(img, x, y, dx, dy, length, ramp, rng):
    length = max(int(round(length)), 1)
    """A pixel leaf blade from (x, y) along (dx, dy), lit on its upper side."""
    for k in range(length):
        t = k / max(length - 1, 1)
        px = int(round(x + dx * k))
        py = int(round(y + dy * k))
        w = 1 if t < 0.15 or t > 0.8 else 2
        for o in range(w):
            col = ramp[3] if o == 0 else ramp[2]
            _px(img, px + (o if abs(dy) > abs(dx) else 0), py + (0 if abs(dy) > abs(dx) else o), col)
    _px(img, int(round(x + dx * length)), int(round(y + dy * length)), ramp[4])


def _blob(img, cx, cy, rx, ry, ramp):
    for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
        for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
            d = ((x - cx) / max(rx, 0.5)) ** 2 + ((y - cy) / max(ry, 0.5)) ** 2
            if d <= 1.0:
                lit = (x - cx) * -0.5 + (y - cy) * -0.8
                tone = 3 if lit > rx * 0.4 else (2 if lit > -rx * 0.3 else 1)
                if d > 0.75:
                    tone = 0 if lit < 0 else 1
                _px(img, x, y, ramp[tone])


def crop_cell(row, stage):
    name, leaf_n, prod_n, shape = CROPS[row]
    img = np.zeros((48, 32, 4), dtype=np.uint8)
    leaf = R(leaf_n)
    prod = R(prod_n)
    rng = np.random.default_rng(row * 10 + stage)
    base = 45
    cx = 16
    if stage == 0:  # seeds pressed into the soil
        for x, y in ((12, base), (16, base - 1), (20, base)):
            _px(img, x, y, R("wood")[4])
            _px(img, x + 1, y, R("wood")[3])
        return img
    if stage == 1:  # germinating: a bent shoot
        _px(img, cx, base, leaf[2])
        _px(img, cx, base - 1, leaf[3])
        _px(img, cx + 1, base - 2, leaf[4])
        return img
    height = {2: 9, 3: 18, 4: 26}[stage]
    if shape == "stalks":
        n = 3 if stage == 2 else 6
        for k in range(n):
            x = cx + (k - n / 2) * 2.5
            h = height - (k % 2) * 3
            _leaf(img, x, base, (k - n / 2) * 0.06, -1, h, leaf, rng)
            if stage == 4:
                _blob(img, x + (k - n / 2) * 0.06 * h, base - h - 2, 1.4, 3.2, prod)
    elif shape in ("tops", "bulb"):
        n = 3 if stage == 2 else 5
        for k in range(n):
            a = -math.pi / 2 + (k - (n - 1) / 2) * 0.32
            _leaf(img, cx, base - 1, math.cos(a), math.sin(a), height * 0.75, leaf, rng)
        if stage >= 3:
            r = 2.5 if stage == 3 else 4.5
            if shape == "tops":
                _blob(img, cx, base - 1, r * 0.8, r * 0.6, prod)
            else:
                _blob(img, cx, base - r * 0.6, r, r * 0.9, prod)
    elif shape in ("bush", "vine", "herb"):
        n = 4 if stage == 2 else (7 if stage == 3 else 10)
        for k in range(n):
            a = -math.pi / 2 + (k - (n - 1) / 2) * (0.45 if shape != "vine" else 0.25)
            ln = height * (0.55 + 0.45 * rng.random())
            _leaf(img, cx, base, math.cos(a) * 0.9, math.sin(a), ln, leaf, rng)
            if shape == "bush" and stage >= 3:
                _blob(img, cx + math.cos(a) * ln * 0.9, base + math.sin(a) * ln, 2.2, 1.6, leaf)
        if shape == "vine":
            for y in range(base - height, base):  # stake
                _px(img, cx + 5, y, R("wood")[2])
        if stage == 4:
            if shape == "vine":
                for (x, y) in ((cx - 4, base - 12), (cx + 3, base - 18), (cx - 2, base - 22), (cx + 5, base - 9)):
                    _blob(img, x, y, 2.6, 2.6, prod)
            elif shape == "herb":
                for k in range(5):
                    _blob(img, cx + (k - 2) * 3.5, base - height + 1 + (k % 2) * 3, 1.5, 1.5, prod)
            else:  # potato: pale flowers on top
                for k in range(3):
                    _blob(img, cx + (k - 1) * 5, base - height + 2, 1.4, 1.4, R("petal_w"))
    return img


def crop_atlas():
    cols, rows = 5, len(CROPS)
    atlas = np.zeros((rows * 48, cols * 32, 4), dtype=np.uint8)
    for r in range(rows):
        for s in range(cols):
            atlas[r * 48:(r + 1) * 48, s * 32:(s + 1) * 32] = crop_cell(r, s)
    return atlas


# =============================================================================
# Props (mine deposits)
# =============================================================================
def deposit(seed, vein_mat, shard=False):
    b = eg.stone_node(seed)
    if shard:
        for k in range(6):
            x = b.r(-18, 18)
            z = b.r(4, 16)
            h = b.r(14, 26)
            b.add("cap", ((x, 18, z), (x + b.r(-6, 6), 18 + h, z + 2), b.r(2.6, 4.0)), vein_mat, group=f"sh{k}")
    else:
        for k in range(10):
            b.add("ell", ((b.r(-20, 20), b.r(8, 32), b.r(14, 22)), (4.6, 3.2, 3.0)), vein_mat, group=f"vein{k}")
    return b


PROPS = {
    "coal_deposit": (lambda: deposit(31, "coal"), 10),
    "copper_deposit": (lambda: deposit(32, "copper"), -10),
    "crystal_deposit": (lambda: deposit(33, "crystal", True), 20),
}


def render_prop(name):
    fn, yaw = PROPS[name]
    b = fn()
    W, H = 320, 340
    img = eg.render_builder(b, yaw, W, H, W // 2, H - 30)
    img, ax, ay = eg.crop(img, W // 2, H - 30)
    return name, img, ax, ay


# =============================================================================
# Icons
# =============================================================================
def _handle(b, top=(10, 20, 0), mat="wood"):
    b.add("cap", ((-14, -20, 0), top, 2.4), mat, pattern="grain", group="h")


def icon_axe_of(mat):
    def f(b):
        _handle(b)
        b.add("box", ((0, 0, 0), (9, 6, 2.4), 1.0), mat, M=chain(T(7, 15, 0), Rz(30)), group="head")
        b.add("box", ((0, 0, 0), (2, 7, 2.6), 0.4), "leather", M=chain(T(2, 13, 0), Rz(30)), group="wrap")
    return f


def icon_pick_of(mat):
    def f(b):
        _handle(b, (8, 18, 0))
        b.add("cap", ((-12, 12, 0), (8, 22, 0), (3.6, 1.2)), mat, group="a")
        b.add("cap", ((8, 22, 0), (24, 12, 0), (3.6, 1.2)), mat, group="b")
    return f


def icon_sword_of(mat):
    def f(b):
        eg._sword(b, mat, "brass", "leather")
    return f


def icon_hoe(b):
    _handle(b, (10, 22, 0))
    b.add("box", ((0, 0, 0), (8, 2.4, 6), 0.6), "stone", M=chain(T(13, 18, 0), Rz(-20)), group="blade")


def icon_watering_can(b):
    b.add("cylx", ((0, 0, 0), 11, 10), "copper", M=chain(Rz(90), T(0, -2, 0)), group="body")
    b.add("cap", ((8, -4, 0), (22, 8, 0), 2.2), "copper", group="spout")
    b.add("tor", ((0, 0, 0), 8, 1.6), "iron", M=chain(T(-2, 10, 0)), group="handle")


def icon_hoe_of(mat):
    def f(b):
        _handle(b, (10, 22, 0))
        b.add("box", ((0, 0, 0), (9, 2.4, 7), 0.6), mat, M=chain(T(13, 18, 0), Rz(-20)), group="blade")
    return f


def icon_can_of(body, trim):
    """Upgraded cans: the body in their metal, a trim band and a sprinkler rose."""
    def f(b):
        b.add("cylx", ((0, 0, 0), 11, 10), body, M=chain(Rz(90), T(0, -2, 0)), group="body")
        b.add("cylx", ((0, 0, 0), 11.6, 2.2), trim, M=chain(Rz(90), T(0, 2, 0)), group="band")
        b.add("cap", ((8, -4, 0), (22, 8, 0), 2.2), body, group="spout")
        b.add("ell", ((23, 9, 0), (3.2, 3.2, 3.2)), trim, group="rose")
        b.add("tor", ((0, 0, 0), 8, 1.6), trim, M=chain(T(-2, 10, 0)), group="handle")
    return f


def icon_rod_of(mat):
    def f(b):
        b.add("cap", ((-18, -20, 0), (18, 24, 0), 1.5), mat, group="rod")
        b.add("cap", ((-18, -20, 0), (-12, -12, 0), 2.4), "leather", group="grip")
        b.add("tor", ((0, 0, 0), 4, 1.4), "iron", M=chain(T(-8, -8, 3)), group="reel")
        b.add("cap", ((18, 24, 0), (20, 2, 0), 0.4), "petal_w", group="line")
        b.add("ell", ((20, 0, 0), (2.6, 2.6, 2.6)), "scarf", group="bob")
    return f


def icon_hammer(b):
    _handle(b, (8, 18, 0))
    b.add("box", ((0, 0, 0), (10, 5, 5), 0.8), "iron", M=chain(T(8, 18, 0), Rz(30)), group="head")


def icon_lump(mat, spots=None):
    def f(b):
        b.add("ell", ((0, 0, 0), (15, 11, 12)), mat, noise=1.6, nfreq=0.2, pattern="stone", group="s")
        if spots:
            for k, (x, y) in enumerate(((-5, 4), (6, -2), (1, 8), (8, 6))):
                b.add("ell", ((x, y, 9), (3.2, 2.6, 2.2)), spots, group=f"o{k}")
    return f


def icon_crystal(b):
    for k, (x, h, a) in enumerate(((0, 24, 0), (-8, 16, 20), (8, 14, -18))):
        b.add("cap", ((x, -12, 0), (x + math.sin(math.radians(a)) * h, -12 + h, 0), 4.0), "crystal", group=f"c{k}")
    b.add("ell", ((0, -14, 0), (14, 4, 8)), "stone", pattern="stone", group="base")


def icon_ingot(mat):
    def f(b):
        for k in range(2):
            b.add("box", ((0, -6 + k * 8, 0), (14, 3.4, 7), 1.2), mat, M=Ry(20 + k * 25), group=f"i{k}")
    return f


def icon_seeds(mat):
    def f(b):
        b.add("ell", ((0, -4, 0), (14, 13, 11)), "cloth", pattern="folds", noise=0.6, nfreq=0.4, group="sack")
        b.add("tor", ((0, 8, 0), 5, 1.6), "rope", M=Rx(90), group="tie")
        b.add("ell", ((0, 13, 0), (6, 4, 6)), "cloth", group="top")
        b.add("ell", ((4, -4, 10), (5, 5, 2)), mat, group="tag")
    return f


def icon_wheat(b):
    for k in range(5):
        a = (k - 2) * 6
        b.add("cap", ((0, -20, 0), (a, 12, 0), 1.0), "fiber", group=f"s{k}")
        b.add("ell", ((a, 16, 0), (2.4, 6, 2.4)), "wheat", group=f"e{k}")
    b.add("tor", ((0, -8, 0), 3.4, 1.4), "rope", M=Rx(90), group="tie")


def icon_carrot(b):
    b.add("cap", ((-10, -14, 0), (8, 10, 0), (5.0, 1.4)), "carrot", group="root")
    for k in range(3):
        b.add("cap", ((8, 10, 0), (12 + k * 4, 22 - k * 2, 0), 1.4), "herb", group=f"l{k}")


def icon_potato(b):
    b.add("ell", ((0, 0, 0), (15, 11, 11)), "potato", noise=1.2, nfreq=0.3, group="p")
    for k, (x, y) in enumerate(((-6, 3), (5, -2), (2, 6))):
        b.add("ell", ((x, y, 10), (1.4, 1.4, 1.0)), "wood", group=f"eye{k}")


def icon_tomato(b):
    b.add("ell", ((0, -2, 0), (14, 12, 13)), "tomato", group="t")
    for k in range(5):
        a = k / 5 * 2 * math.pi
        b.add("ell", ((math.cos(a) * 4, 10, math.sin(a) * 4), (4, 1.4, 2)), "herb", group=f"l{k}")


def icon_turnip(b):
    b.add("ell", ((0, -4, 0), (13, 12, 12)), "turnip", group="t")
    b.add("cap", ((0, -16, 0), (2, -22, 0), 1.2), "turnip", group="tail")
    for k in range(3):
        b.add("cap", ((0, 7, 0), ((k - 1) * 8, 22, 0), 1.6), "herb", group=f"l{k}")


def icon_med_herb(b):
    b.add("cap", ((0, -18, 0), (0, 14, 0), 1.2), "tea", group="stem")
    for k in range(6):
        s = 1 if k % 2 else -1
        b.add("ell", ((s * 6, -12 + k * 5, 0), (6, 2.4, 3)), "tea", group=f"l{k}")
    for k in range(3):
        b.add("ell", (((k - 1) * 4, 17, 0), (2.2, 2.2, 2.2)), "petal_w", group=f"f{k}")


def icon_fish_of(mat, length=1.0, fins="fins"):
    def f(b):
        L = 18 * length
        b.add("ell", ((0, 0, 0), (L, 7 * (0.8 + 0.2 * length), 4)), mat, M=Rz(-15), group="body")
        b.add("ell", ((-L - 4, 0, 0), (5, 7, 1.2)), mat, M=Rz(-15), group="tail")
        b.add("ell", ((L * 0.6, 2, 3.4), (1.4, 1.4, 1.0)), "eye_k", M=Rz(-15), group="eye")
        b.add("ell", ((0, 6, 0), (6, 3, 1.0)), mat, M=Rz(-15), group="fin")
    return f


def icon_plate_food(food_mat, kind="lump"):
    def f(b):
        b.add("cylx", ((0, 0, 0), 15, 1.6), "linen", M=chain(Rz(90), T(0, -10, 0)), group="plate")
        if kind == "fish":
            b.add("ell", ((0, -4, 0), (13, 5, 4)), food_mat, M=Rz(-10), group="f")
            b.add("cap", ((-18, -6, 0), (16, -2, 0), 0.8), "wood", group="stick")
        elif kind == "meat":
            b.add("ell", ((2, -4, 0), (12, 7, 8)), food_mat, noise=0.6, nfreq=0.4, group="m")
            b.add("cap", ((-8, -6, 0), (-18, -4, 0), 2.2), "tusk", group="bone")
        elif kind == "bread":
            b.add("ell", ((0, -2, 0), (14, 8, 9)), food_mat, group="b")
            for k in range(3):
                b.add("box", (((k - 1) * 6, 5, 4), (0.8, 1, 5), 0.3), "wood", group=f"c{k}")
        else:
            b.add("ell", ((0, -4, 0), (11, 7, 9)), food_mat, noise=0.5, nfreq=0.4, group="f")
    return f


def icon_bowl(food_mat, extra=None):
    def f(b):
        b.add("ell", ((0, -4, 0), (15, 9, 13)), "wood", pattern="grain", group="bowl")
        b.add("ell", ((0, 3, 0), (13, 2.2, 11)), food_mat, group="soup")
        if extra:
            for k, (x, z) in enumerate(((-5, 2), (4, -3), (1, 5))):
                b.add("ell", ((x, 5, z), (2.4, 1.6, 2.4)), extra, group=f"x{k}")
    return f


def icon_mug(b):
    b.add("cylx", ((0, 0, 0), 9, 10), "woodcut", M=chain(Rz(90), T(0, -2, 0)), group="mug")
    b.add("cylx", ((0, 0, 0), 7.4, 1), "tea", M=chain(Rz(90), T(0, 8.5, 0)), group="tea")
    b.add("tor", ((0, 0, 0), 5, 1.6), "woodcut", M=chain(Ry(90), T(10, 0, 0)), group="handle")


def icon_tart(b):
    b.add("cylx", ((0, 0, 0), 14, 4), "bread", M=chain(Rz(90), T(0, -4, 0)), group="crust")
    for k in range(6):
        a = k / 6 * 2 * math.pi
        b.add("ell", ((math.cos(a) * 7, 0, math.sin(a) * 7), (3, 3, 3)), "berry", group=f"b{k}")


def icon_meal(b):
    icon_plate_food("trout", "fish")(b)
    b.add("ell", ((10, -6, 6), (5, 3, 4)), "bread", group="bread")
    b.add("ell", ((-9, -6, 6), (3, 3, 3)), "tomato", group="tom")


# ---- buildables: small box models --------------------------------------------
def icon_boxes(parts, yaw=-25):
    def f(b):
        for k, (c, s, m) in enumerate(parts):
            b.add("box", (c, s, 0.6), m, M=Ry(yaw), group=f"p{k}")
    return f


BUILD_ICONS = {
    "b_foundation": [((0, -8, 0), (18, 6, 18), "wood"), ((0, -1, 0), (18, 1.2, 18), "woodcut")],
    "b_stone_foundation": [((0, -6, 0), (18, 8, 18), "stone")],
    "b_floor": [((0, 0, 0), (18, 2, 18), "woodcut")],
    "b_wall": [((0, 0, 0), (20, 18, 3), "wood"), ((0, -17, 0), (20, 1.4, 3.4), "bark")],
    "b_stone_wall": [((0, 0, 0), (20, 18, 4), "stone")],
    "b_window_wall": [((0, -10, 0), (20, 8, 3), "wood"), ((0, 14, 0), (20, 4, 3), "wood"),
                      ((-15, 2, 0), (5, 8, 3), "wood"), ((15, 2, 0), (5, 8, 3), "wood"), ((0, 2, 0), (1, 8, 2), "bark")],
    "b_doorway": [((-15, 0, 0), (5, 18, 3), "wood"), ((15, 0, 0), (5, 18, 3), "wood"), ((0, 15, 0), (10, 3, 3), "bark")],
    "b_door": [((0, 0, 0), (9, 18, 1.6), "woodcut"), ((5, 0, 2), (1.2, 1.2, 1), "iron")],
    "b_roof": [((0, -4, 0), (20, 3, 20), "scarf"), ((0, 2, 0), (14, 3, 14), "scarf"), ((0, 7, 0), (7, 3, 7), "scarf")],
    "b_thatch_roof": [((0, -4, 0), (20, 3, 20), "fiber"), ((0, 2, 0), (14, 3, 14), "fiber"), ((0, 7, 0), (7, 3, 7), "fiber")],
    "b_fence": [((-14, 0, 0), (2, 12, 2), "wood"), ((14, 0, 0), (2, 12, 2), "wood"), ((0, 4, 0), (16, 1.6, 1.2), "woodcut"),
                ((0, -4, 0), (16, 1.6, 1.2), "woodcut")],
    "b_fence_gate": [((-14, 0, 0), (2, 12, 2), "wood"), ((14, 0, 0), (2, 12, 2), "wood"), ((0, 0, 0), (11, 9, 1.2), "woodcut")],
    "b_stairs": [((0, -12, -6), (14, 2, 4), "woodcut"), ((0, -6, -2), (14, 2, 4), "woodcut"), ((0, 0, 2), (14, 2, 4), "woodcut"),
                 ((0, 6, 6), (14, 2, 4), "woodcut")],
    "b_platform": [((0, 2, 0), (18, 2, 18), "woodcut"), ((-14, -8, -14), (2, 8, 2), "wood"), ((14, -8, 14), (2, 8, 2), "wood"),
                   ((-14, -8, 14), (2, 8, 2), "wood"), ((14, -8, -14), (2, 8, 2), "wood")],
    "b_bed": [((0, -6, 0), (18, 4, 10), "wood"), ((0, -1, 0), (17, 2, 9.4), "linen"), ((-14, 0, 0), (2.4, 8, 10), "wood"),
              ((-10, 1.6, 0), (4, 1.6, 7), "linen"), ((4, 1.0, 0), (10, 1.2, 9.6), "scarf")],
    "b_straw_bed": [((0, -6, 0), (18, 4, 10), "fiber"), ((-10, -1, 0), (4, 1.6, 7), "linen")],
    "b_table": [((0, 6, 0), (16, 2, 10), "woodcut"), ((-12, -4, -7), (1.6, 10, 1.6), "wood"), ((12, -4, 7), (1.6, 10, 1.6), "wood"),
                ((-12, -4, 7), (1.6, 10, 1.6), "wood"), ((12, -4, -7), (1.6, 10, 1.6), "wood")],
    "b_chair": [((0, -2, 0), (8, 1.6, 8), "woodcut"), ((0, 8, -7), (8, 10, 1.4), "wood"), ((-6, -10, -6), (1.2, 8, 1.2), "wood"),
                ((6, -10, 6), (1.2, 8, 1.2), "wood")],
    "b_bench": [((0, -2, 0), (18, 1.6, 6), "woodcut"), ((-14, -8, 0), (1.6, 6, 5), "wood"), ((14, -8, 0), (1.6, 6, 5), "wood")],
    "b_bookshelf": [((0, 0, 0), (14, 20, 6), "wood"), ((-6, 4, 6.2), (2, 5, 1), "scarf"), ((-2, 4, 6.2), (2, 5, 1), "herb"),
                    ((3, -6, 6.2), (2, 5, 1), "petal_p"), ((7, -6, 6.2), (2, 5, 1), "brass")],
    "b_lantern": [((0, -10, 0), (2, 14, 2), "iron"), ((0, 8, 0), (6, 7, 6), "fire"), ((0, 12, 0), (7, 1.4, 7), "iron")],
    "b_torch_post": [((0, -8, 0), (2.4, 18, 2.4), "wood"), ((0, 12, 0), (4, 5, 4), "fire")],
    "b_rug": [((0, -6, 0), (20, 1, 14), "rugred"), ((0, -5.4, 0), (14, 1, 8), "brass")],
    "b_plant": [((0, -10, 0), (8, 8, 8), "copper"), ((0, 2, 0), (10, 8, 10), "foliage")],
    "b_large_chest": [((0, -4, 0), (20, 10, 10), "wood"), ((0, 6, 0), (20, 3, 10), "woodcut"), ((0, 0, 10.4), (3, 3, 1), "brass")],
    "b_crate": [((0, 0, 0), (14, 14, 14), "woodcut"), ((0, 0, 14.2), (14, 2, 1), "wood")],
    "b_pantry": [((0, 0, 0), (14, 20, 8), "wood"), ((0, 2, 8.2), (12, 1, 1), "bark"), ((0, 8, 8.2), (5, 3, 1), "carrot")],
    "b_workbench": [((0, 4, 0), (18, 3, 10), "woodcut"), ((-14, -6, 0), (2, 12, 9), "wood"), ((14, -6, 0), (2, 12, 9), "wood"),
                    ((6, 8, 0), (6, 2, 2), "iron")],
    "b_anvil": [((0, -10, 0), (8, 6, 8), "wood"), ((0, -2, 0), (6, 4, 5), "iron"), ((0, 3, 0), (16, 4, 6), "iron")],
    "b_furnace": [((0, -4, 0), (16, 16, 14), "stone"), ((0, -6, 14.2), (6, 6, 1), "fire"), ((0, 10, 0), (6, 10, 6), "stone")],
    "b_sawmill": [((0, -4, 0), (20, 8, 8), "wood"), ((0, 6, 0), (1.4, 10, 10), "iron"), ((0, 1, 0), (18, 3, 3), "bark")],
    "b_cooking_pot": [((0, -8, 0), (12, 2, 12), "stone"), ((0, 0, 0), (12, 10, 12), "iron"), ((0, 6, 0), (10, 1, 10), "soup")],
    "b_stove": [((0, -2, 0), (18, 16, 12), "red_bricks_stub"), ((0, 8, 0), (18, 2, 12), "iron"), ((0, -4, 12.2), (7, 5, 1), "fire")],
}


def _build_icon_fn(parts):
    fixed = [(c, s, ("copper" if m == "red_bricks_stub" else m)) for (c, s, m) in parts]
    return icon_boxes(fixed)


ICONS = {
    "coal": icon_lump("coal"), "copper_ore": icon_lump("stone", "copper"), "crystal": icon_crystal,
    "copper_ingot": icon_ingot("copper"), "iron_ingot": icon_ingot("iron"), "charcoal": icon_lump("coal", "fire"),
    "hoe": icon_hoe, "watering_can": icon_watering_can,
    "copper_hoe": icon_hoe_of("copper"), "iron_hoe": icon_hoe_of("iron"),
    "copper_watering_can": icon_can_of("copper", "brass"), "iron_watering_can": icon_can_of("iron", "copper"), "fishing_rod": icon_rod_of("woodcut"),
    "copper_fishing_rod": icon_rod_of("copper"), "hammer": icon_hammer,
    "copper_axe": icon_axe_of("copper"), "copper_pickaxe": icon_pick_of("copper"),
    "iron_axe": icon_axe_of("iron"), "iron_pickaxe": icon_pick_of("iron"), "copper_sword": icon_sword_of("copper"),
    "wheat_seeds": icon_seeds("wheat"), "carrot_seeds": icon_seeds("carrot"), "potato_seeds": icon_seeds("potato"),
    "tomato_seeds": icon_seeds("tomato"), "turnip_seeds": icon_seeds("turnip"), "herb_seeds": icon_seeds("tea"),
    "wheat": icon_wheat, "carrot": icon_carrot, "potato": icon_potato, "tomato": icon_tomato, "turnip": icon_turnip,
    "medicinal_herb": icon_med_herb,
    "minnow": icon_fish_of("scale", 0.7), "river_perch": icon_fish_of("perch", 0.9), "carp": icon_fish_of("carp", 1.1),
    "trout": icon_fish_of("trout", 1.0), "catfish": icon_fish_of("catfish", 1.15), "silverfin": icon_fish_of("silverfin", 1.0),
    "roasted_fish": icon_plate_food("carp", "fish"), "cooked_meat": icon_plate_food("meat", "meat"),
    "vegetable_soup": icon_bowl("soup", "carrot"), "bread": icon_plate_food("bread", "bread"),
    "baked_potato": icon_plate_food("potato"), "herbal_tea": icon_mug, "hunters_stew": icon_bowl("soup", "meat"),
    "adventurers_meal": icon_meal, "roasted_carrots": icon_plate_food("carrot"), "berry_tart": icon_tart,
}
for _k, _parts in BUILD_ICONS.items():
    ICONS[_k] = _build_icon_fn(_parts)


def render_icon(name):
    b = Builder(1)
    ICONS[name](b)
    big = eg.render_builder(b, 20, 128, 128, 64, 64, elev=34, scale=0.5)
    a = big[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    ext = max(ys.max() - ys.min(), xs.max() - xs.min()) + 1
    cy = (ys.max() + ys.min()) / 2
    cx = (xs.max() + xs.min()) / 2
    scale = 0.5 * ext / 27.0
    ax = 16 - (cx - 64) * 0.5 / scale
    ay = 16 - (cy - 64) * 0.5 / scale
    img = eg.render_builder(b, 20, 32, 32, ax, ay, elev=34, scale=scale)
    return name, img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default=None)
    ap.add_argument("--list", default=None)
    a = ap.parse_args()
    root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    tex_dir = os.path.join(root, "assets/textures/structures")
    icon_dir = os.path.join(root, "assets/ui/icons")
    prop_dir = os.path.join(root, "assets/environments/props")
    crop_dir = os.path.join(root, "assets/environments/crops")
    if a.only in (None, "textures"):
        for n, fn in TEXTURES.items():
            tg.save(fn(), os.path.join(tex_dir, f"{n}.png"))
            print("texture", n)
    if a.only in (None, "glyphs"):
        tg.save(tg.glyph("hammer"), os.path.join(root, "assets/ui/skin/glyph_build.png"))
        print("glyph build")
    if a.only in (None, "crops"):
        os.makedirs(crop_dir, exist_ok=True)
        Image.fromarray(crop_atlas(), "RGBA").save(os.path.join(crop_dir, "crops.png"))
        print("crop atlas")
    with Pool(os.cpu_count() or 2) as pool:
        if a.only in (None, "props"):
            manifest_path = os.path.join(prop_dir, "props.json")
            manifest = json.load(open(manifest_path)) if os.path.exists(manifest_path) else {}
            for name, img, ax, ay in pool.imap_unordered(render_prop, list(PROPS.keys())):
                Image.fromarray(img, "RGBA").save(os.path.join(prop_dir, f"{name}.png"))
                manifest[name] = {"file": f"{name}.png", "size": [int(img.shape[1]), int(img.shape[0])],
                                  "anchor": [int(ax), int(ay)], "pixels_per_meter": eg.PPM}
                print("prop", name)
            with open(manifest_path, "w") as fh:
                json.dump(dict(sorted(manifest.items())), fh, indent=1)
        if a.only in (None, "icons"):
            names = a.list.split(",") if a.list else list(ICONS.keys())
            for name, img in pool.imap_unordered(render_icon, names):
                Image.fromarray(img, "RGBA").save(os.path.join(icon_dir, f"{name}.png"))
                print("icon", name)


if __name__ == "__main__":
    main()
