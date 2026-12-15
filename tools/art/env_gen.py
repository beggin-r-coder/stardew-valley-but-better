#!/usr/bin/env python3
"""
Environment prop + item icon generator for The Verdant Wilds.

Uses the same SDF "PixelRig" renderer, palette and lighting as the player
character (tools/art/character_gen.py) so that vegetation, resources, props and
icons share one coherent pixel-art identity and texel density (48 px / metre).

Outputs
  assets/environments/props/<name>.png     + props.json (size, anchor, ppm)
  assets/environments/props/campfire_flames.png (animated, 6 frames)
  assets/ui/icons/<item>.png               (32x32 inventory icons)

Usage: python3 tools/art/env_gen.py [--only name]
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
from character_gen import Prim, T, Rx, Ry, Rz, chain  # noqa: E402

PPM = cg.PIXELS_PER_METER
ELEV = cg.ELEVATION_DEG


class Builder:
    """Collects primitives; each primitive may carry its own transform."""

    def __init__(self, seed=0):
        self.prims = []
        self.bones = {"root": np.eye(4)}
        self.rng = np.random.default_rng(seed)

    def add(self, kind, args, mat, M=None, **kw):
        bone = "root"
        if M is not None:
            bone = f"b{len(self.bones)}"
            self.bones[bone] = M
        self.prims.append(Prim(kind, args, mat, bone, **kw))

    def r(self, a, b):
        return float(self.rng.uniform(a, b))


# ---------------------------------------------------------------------------
# Prop builders (units: pixels, origin = ground contact centre, y up)
# ---------------------------------------------------------------------------

def broadleaf(seed, height=200, width=1.0, mat="foliage", trunk_h=None):
    b = Builder(seed)
    th = trunk_h or height * 0.5
    lean = b.r(-6, 6)
    b.add("cap", ((0, -2, 0), (lean, th, 0), (12, 7)), "bark", pattern="bark", group="trunk", noise=0.6, nfreq=0.3)
    for k in range(4):
        a = k * 90 + b.r(-25, 25)
        dx, dz = math.cos(math.radians(a)), math.sin(math.radians(a))
        b.add("cap", ((dx * 4, 12, dz * 4), (dx * 20, 0, dz * 14), (6, 2.5)), "bark", pattern="bark", group="trunk")
    for k in range(3):
        a = k * 120 + b.r(-30, 30)
        dx, dz = math.cos(math.radians(a)), math.sin(math.radians(a))
        b.add("cap", ((lean * 0.8, th * 0.75, 0), (dx * 46 * width, th * 1.25, dz * 30), (5, 2.5)), "bark",
              pattern="bark", group="trunk")
    cy = th + height * 0.27
    n = 15
    for k in range(n):
        u = b.r(0, 2 * math.pi)
        v = b.r(-0.6, 1.0)
        rad = b.r(0.55, 1.0)
        x = math.cos(u) * math.sqrt(1 - v * v) * 62 * width * rad
        z = math.sin(u) * math.sqrt(1 - v * v) * 48 * rad
        y = cy + v * 44
        s = b.r(26, 38)
        b.add("ell", ((x, y, z), (s * 1.1, s * 0.85, s)), mat, noise=3.2, nfreq=0.11, pattern="leaves", group="canopy")
    b.add("ell", ((0, cy, 0), (60 * width, 48, 46)), mat, noise=3.0, nfreq=0.1, pattern="leaves", group="canopy")
    return b


def pine(seed, height=230, mat="pine"):
    b = Builder(seed)
    b.add("cap", ((0, -2, 0), (0, height * 0.9, 0), (9, 3)), "bark", pattern="bark", group="trunk")
    for k in range(3):
        a = k * 120 + b.r(-20, 20)
        dx, dz = math.cos(math.radians(a)), math.sin(math.radians(a))
        b.add("cap", ((dx * 3, 10, dz * 3), (dx * 14, 0, dz * 10), (5, 2)), "bark", group="trunk")
    tiers = 6
    for k in range(tiers):
        f = k / (tiers - 1)
        y = height * (0.26 + 0.66 * f)
        r = 50 * (1 - f) + 12
        b.add("ell", ((b.r(-3, 3), y, b.r(-2, 2)), (r, 15 + 6 * (1 - f), r * 0.9)), mat, noise=2.6, nfreq=0.16,
              pattern="leaves", group=f"tier{k}")
        b.add("ell", ((0, y - 10, 0), (r * 0.7, 12, r * 0.65)), mat, noise=2.0, nfreq=0.2, pattern="leaves",
              group=f"tier{k}")
    return b


def bush(seed, berries=False, mat="foliage_b"):
    b = Builder(seed)
    for k in range(6):
        x, z = b.r(-20, 20), b.r(-10, 10)
        s = b.r(13, 19)
        b.add("ell", ((x, s * 0.8 + b.r(0, 8), z), (s * 1.15, s, s)), mat, noise=2.0, nfreq=0.2, pattern="leaves",
              group="bush")
    if berries:
        for k in range(14):
            u = b.r(0, 2 * math.pi)
            x, z = math.cos(u) * b.r(10, 26), math.sin(u) * 12 + 6
            b.add("ell", ((x, b.r(10, 30), z + 6), (2.4, 2.4, 2.4)), "berry", group=f"berry{k}")
    return b


def branch_pile(seed):
    b = Builder(seed)
    for k in range(5):
        a = b.r(-70, 70)
        L = b.r(18, 26)
        dx, dz = math.cos(math.radians(a)) * L, math.sin(math.radians(a)) * L * 0.6
        y = 3 + k * 1.4
        b.add("cap", ((-dx, y, -dz), (dx, y + b.r(-1, 2), dz), (3.2, 2.2)), "wood", pattern="grain", group=f"st{k}")
    for k in range(3):
        b.add("cap", ((b.r(-12, 12), 6, b.r(-5, 5)), (b.r(-16, 16), b.r(9, 12), b.r(-8, 8)), 1.6), "foliage_c",
              noise=0.5, nfreq=0.6, group="lv")
    return b


def felled_log(seed, depleted=False):
    b = Builder(seed)
    if depleted:
        for k in range(9):
            b.add("box", ((b.r(-34, 34), 1.5, b.r(-12, 12)), (b.r(2, 4), 1.2, b.r(1.5, 3)), 0.6), "woodcut",
                  M=Ry(b.r(0, 180)), group=f"c{k}")
        b.add("ell", ((0, 0, 0), (30, 2.5, 12)), "moss", noise=1.0, nfreq=0.3, group="m")
        return b
    L = 44
    b.add("cylx", ((0, 13, 0), 13, L), "bark", pattern="bark", group="log", noise=0.6, nfreq=0.35)
    b.add("cylx", ((L + 0.3, 13, 0), 11.4, 1.0), "woodcut", group="end1")
    b.add("cylx", ((-L - 0.3, 13, 0), 11.4, 1.0), "woodcut", group="end2")
    b.add("ell", ((-8, 24, 2), (20, 4, 9)), "moss", noise=1.4, nfreq=0.3, group="moss")
    b.add("cap", ((14, 22, 0), (26, 36, -6), (3.5, 2)), "bark", group="stub")
    b.add("ell", ((26, 38, -6), (6, 4, 5)), "foliage_c", noise=1.0, nfreq=0.4, pattern="leaves", group="stubleaf")
    return b


def stone_node(seed, depleted=False):
    b = Builder(seed)
    if depleted:
        for k in range(6):
            s = b.r(3, 6)
            b.add("ell", ((b.r(-18, 18), s * 0.6, b.r(-8, 8)), (s, s * 0.7, s)), "stone", noise=0.6, nfreq=0.5,
                  pattern="stone", group=f"r{k}")
        return b
    rocks = [((0, 16, 0), (24, 18, 18)), ((-20, 9, 6), (13, 10, 12)), ((18, 8, 8), (12, 9, 10)),
             ((6, 30, -4), (13, 11, 11))]
    for k, (c, r) in enumerate(rocks):
        b.add("ell", (c, r), "stone", noise=2.2, nfreq=0.18, pattern="stone", group=f"rock{k}")
    b.add("ell", ((-4, 30, -2), (16, 6, 12)), "moss", noise=1.6, nfreq=0.25, group="moss")
    for k in range(4):  # pale mineral veins
        b.add("ell", ((b.r(-14, 16), b.r(8, 24), 14), (2.2, 1.6, 2.0)), "buckle", group=f"ore{k}")
    return b


def fiber_grass(seed, depleted=False):
    b = Builder(seed)
    n = 8 if depleted else 22
    for k in range(n):
        a = b.r(0, 2 * math.pi)
        rr = b.r(0, 9)
        x0, z0 = math.cos(a) * rr, math.sin(a) * rr * 0.7
        h = b.r(5, 9) if depleted else b.r(30, 52)
        lean = b.r(6, 18)
        b.add("cap", ((x0, 0, z0), (x0 + math.cos(a) * lean, h, z0 + math.sin(a) * lean * 0.6), (1.9, 0.7)), "fiber",
              group=f"bl{k % 5}")
    if not depleted:
        for k in range(5):
            b.add("ell", ((b.r(-14, 14), b.r(42, 54), b.r(-4, 4)), (2, 3.5, 2)), "foliage_c", group=f"seed{k}")
    return b


def herb_plant(seed, depleted=False):
    b = Builder(seed)
    n = 3 if depleted else 9
    for k in range(n):
        a = k / n * 2 * math.pi + b.r(-0.3, 0.3)
        L = b.r(5, 8) if depleted else b.r(13, 19)
        dx, dz = math.cos(a), math.sin(a)
        b.add("ell", ((dx * L * 0.6, 4 + L * 0.25, dz * L * 0.45), (L * 0.55, 2.0, L * 0.35)), "herb",
              M=None, noise=0.4, nfreq=0.5, pattern="leaves", group=f"leaf{k}")
    if not depleted:
        b.add("cap", ((0, 0, 0), (1, 24, 0), 1.2), "herb", group="stem")
        for k in range(5):
            b.add("ell", ((b.r(-4, 4), b.r(20, 28), b.r(-3, 3)), (2.2, 2.0, 2.2)), "petal_w", group=f"fl{k}")
    return b


def grass_tuft(seed, mat="grass", tall=1.0):
    b = Builder(seed)
    for k in range(9):
        a = b.r(0, 2 * math.pi)
        x0, z0 = math.cos(a) * b.r(0, 6), math.sin(a) * b.r(0, 4)
        h = b.r(9, 17) * tall
        b.add("cap", ((x0, 0, z0), (x0 + math.cos(a) * b.r(3, 8), h, z0 + math.sin(a) * 4), (1.8, 0.6)), mat,
              group=f"g{k % 3}")
    return b


def flowers(seed, petal):
    b = Builder(seed)
    for k in range(4):
        x, z = b.r(-9, 9), b.r(-5, 5)
        h = b.r(8, 16)
        b.add("cap", ((x, 0, z), (x + b.r(-2, 2), h, z), 0.8), "grass", group=f"s{k}")
        b.add("ell", ((x, h + 1.5, z), (3.2, 2.2, 3.2)), petal, group=f"p{k}")
        b.add("ell", ((x, h + 2.6, z + 0.5), (1.2, 1.0, 1.2)), "petal_y" if petal != "petal_y" else "woodcut",
              group=f"c{k}")
    for k in range(3):
        b.add("ell", ((b.r(-8, 8), 3, b.r(-4, 4)), (5, 1.6, 2.4)), "grass", M=None, group=f"l{k}")
    return b


def fern(seed):
    b = Builder(seed)
    for k in range(7):
        a = k / 7 * 2 * math.pi
        dx, dz = math.cos(a), math.sin(a) * 0.7
        b.add("cap", ((0, 2, 0), (dx * 18, 14, dz * 14), (3.2, 1.0)), "foliage_b", noise=0.6, nfreq=0.9,
              pattern="leaves", group=f"f{k}")
        b.add("cap", ((dx * 18, 14, dz * 14), (dx * 26, 6, dz * 20), (1.6, 0.6)), "foliage_b", group=f"f{k}")
    return b


def mushrooms(seed):
    b = Builder(seed)
    for k, (x, z, h, r) in enumerate(((0, 0, 9, 6), (-9, 4, 6, 4), (8, 5, 5, 3.4))):
        b.add("cap", ((x, 0, z), (x, h, z), (1.8, 1.5)), "mushstem", group=f"st{k}")
        b.add("ell", ((x, h + 1, z), (r, r * 0.6, r)), "mushcap", group=f"cap{k}")
        b.add("ell", ((x - r * 0.3, h + r * 0.45, z + r * 0.4), (1.0, 0.6, 1.0)), "mushstem", group=f"dot{k}")
    return b


def pebbles(seed):
    b = Builder(seed)
    for k in range(5):
        s = b.r(3, 8)
        b.add("ell", ((b.r(-16, 16), s * 0.55, b.r(-8, 8)), (s, s * 0.7, s * 0.9)), "stone", noise=0.8, nfreq=0.4,
              pattern="stone", group=f"p{k}")
    return b


def boulder(seed, big=1.0):
    b = Builder(seed)
    b.add("ell", ((0, 26 * big, 0), (44 * big, 32 * big, 34 * big)), "stone", noise=3.0, nfreq=0.09, pattern="stone",
          group="r0")
    b.add("ell", ((26 * big, 14 * big, 14), (22 * big, 16 * big, 18 * big)), "stone", noise=2.0, nfreq=0.12,
          pattern="stone", group="r1")
    b.add("ell", ((-6, 54 * big, -4), (30 * big, 8 * big, 22 * big)), "moss", noise=2.4, nfreq=0.15, group="moss")
    return b


def reeds(seed):
    b = Builder(seed)
    for k in range(12):
        x, z = b.r(-10, 10), b.r(-5, 5)
        h = b.r(26, 44)
        b.add("cap", ((x, 0, z), (x + b.r(-5, 5), h, z), (1.4, 0.6)), "herb", group=f"r{k % 4}")
        if k % 3 == 0:
            b.add("cap", ((x + 1, h - 8, z), (x + 1, h - 1, z), 1.9), "bark", group=f"c{k}")
    return b


def campfire_base(seed):
    b = Builder(seed)
    for k in range(9):
        a = k / 9 * 2 * math.pi
        b.add("ell", ((math.cos(a) * 18, 4, math.sin(a) * 13), (6, 4.5, 5)), "stone", noise=0.6, nfreq=0.5,
              pattern="stone", group=f"s{k}")
    for k in range(4):
        a = k / 4 * math.pi + 0.3
        dx, dz = math.cos(a) * 15, math.sin(a) * 10
        b.add("cap", ((-dx, 3, -dz), (dx * 0.2, 14, dz * 0.2), 2.8), "wood", pattern="grain", group=f"l{k}")
    b.add("ell", ((0, 2, 0), (10, 2.5, 7)), "fire", group="embers")
    return b


def workbench(seed):
    b = Builder(seed)
    b.add("box", ((0, 30, 0), (34, 3.0, 16), 1.0), "wood", pattern="grain", group="top")
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.add("box", ((sx * 28, 14, sz * 11), (2.6, 14, 2.6), 0.6), "wood", group=f"leg{sx}{sz}")
    b.add("box", ((0, 9, 0), (28, 1.6, 10), 0.5), "wood", pattern="grain", group="shelf")
    b.add("box", ((-14, 35, 2), (12, 1.6, 4), 0.4), "woodcut", M=Ry(12), group="plank")
    b.add("cap", ((10, 34.5, 4), (20, 35.5, -2), 1.2), "wood", group="handle")
    b.add("box", ((21, 36, -3), (2.2, 2.2, 3.8), 0.4), "iron", M=None, group="hammer")
    b.add("cylx", ((-10, 13.5, 0), 3.5, 9), "rope", group="rope")
    b.add("box", ((30, 34, 8), (2.5, 2.5, 2.5), 0.6), "woodcut", group="block")
    return b


def tent(seed):
    b = Builder(seed)
    # A-frame canvas: two slanted thin boxes
    for s in (-1, 1):
        b.add("box", ((0, 0, 0), (24.6, 1.4, 30), 0.8), "cloth", M=chain(T(s * 11, 22, 0), Rz(-s * 63)),
              group=f"side{s}", noise=0.4, nfreq=0.4)
    b.add("cap", ((-2, 0, 30), (-2, 46, 26), 1.6), "wood", group="pole1")
    b.add("cap", ((0, 0, -30), (0, 46, -26), 1.6), "wood", group="pole2")
    b.add("cap", ((0, 44, 30), (0, 44, -30), 1.4), "wood", group="ridge")
    return b


def crate(seed):
    b = Builder(seed)
    b.add("box", ((0, 14, 0), (14, 14, 14), 1.0), "wood", pattern="grain", group="c", M=Ry(b.r(-20, 20)))
    b.add("box", ((0, 14, 0), (14.6, 2.0, 14.6), 0.5), "strap", group="band", M=Ry(0))
    return b


def barrel(seed):
    b = Builder(seed)
    M = Rz(90)
    b.add("cylx", ((0, 0, 0), 13, 18), "wood", M=chain(T(0, 18, 0), M), pattern="grain", group="b")
    for y in (6, 30):
        b.add("cylx", ((0, 0, 0), 13.7, 1.3), "iron", M=chain(T(0, y, 0), M), group=f"hoop{y}")
    b.add("cylx", ((0, 0, 0), 11, 0.6), "woodcut", M=chain(T(0, 36.4, 0), M), group="lid")
    return b


def signpost(seed):
    b = Builder(seed)
    b.add("box", ((0, 30, 0), (2.4, 30, 2.4), 0.6), "wood", pattern="grain", group="post")
    b.add("box", ((10, 50, 3), (16, 4.5, 1.2), 0.8), "woodcut", M=Rz(-6), group="sign1")
    b.add("box", ((-8, 40, 3), (14, 4.0, 1.2), 0.8), "woodcut", M=Rz(8), group="sign2")
    return b


def ruin_pillar(seed, h=110):
    b = Builder(seed)
    b.add("box", ((0, 6, 0), (20, 6, 20), 1.5), "stone", pattern="stone", group="base")
    b.add("cap", ((0, 8, 0), (0, h, 0), (13, 12)), "stone", pattern="stone", group="col", noise=1.2, nfreq=0.2)
    b.add("ell", ((0, h, 0), (14, 6, 13)), "stone", noise=3.0, nfreq=0.25, pattern="stone", group="top")
    b.add("ell", ((-4, h * 0.6, 8), (8, 16, 6)), "moss", noise=1.5, nfreq=0.3, group="moss")
    b.add("ell", ((6, 14, 10), (12, 6, 8)), "moss", noise=1.5, nfreq=0.3, group="moss2")
    return b


def lantern_post(seed):
    b = Builder(seed)
    b.add("box", ((0, 40, 0), (2.2, 40, 2.2), 0.6), "wood", pattern="grain", group="post")
    b.add("cap", ((0, 78, 0), (12, 78, 0), 1.3), "wood", group="arm")
    b.add("box", ((12, 66, 0), (4, 6, 4), 0.8), "glass", group="glass")
    b.add("box", ((12, 73, 0), (5, 1.4, 5), 0.5), "iron", group="cap")
    b.add("box", ((12, 59.5, 0), (5, 1.2, 5), 0.5), "iron", group="cap2")
    return b


def young_tree(seed, depleted=False):
    if depleted:
        b = Builder(seed)
        b.add("cap", ((0, 0, 0), (0, 12, 0), (10, 9)), "bark", pattern="bark", group="stump")
        b.add("cylx", ((0, 0, 0), 8.5, 0.8), "woodcut", M=chain(T(0, 13, 0), Rz(90)), group="top")
        for k in range(3):
            a = k * 120
            dx, dz = math.cos(math.radians(a)), math.sin(math.radians(a))
            b.add("cap", ((dx * 4, 6, dz * 4), (dx * 15, 0, dz * 11), (5, 2)), "bark", group="trunk")
        return b
    return broadleaf(seed, height=150, width=0.75, mat="foliage_b", trunk_h=70)


PROPS = {
    "storage_chest": (lambda: chest(2), 0),
    "reward_cache": (lambda: chest(5, True), 20),
    "forest_shrine": (lambda: shrine(3), 0),
    "corrupted_tree": (lambda: corrupted_tree(11), 0),
    "iron_deposit": (lambda: iron_deposit(21), 15),
    "iron_deposit_depleted": (lambda: iron_deposit(21, True), 15),
    # trees (and the young_tree resource) now come from tree_gen.py
    "bush_a": (lambda: bush(3), 0),
    "bush_b": (lambda: bush(8, mat="foliage"), 30),
    "bush_berry": (lambda: bush(13, berries=True), 0),
    "branch_pile": (lambda: branch_pile(4), 10),
    "branch_pile_depleted": (lambda: grass_tuft(77, tall=0.5), 0),
    "log_large": (lambda: felled_log(2), -20),
    "log_large_depleted": (lambda: felled_log(2, True), -20),
    "stone_node": (lambda: stone_node(6), 15),
    "stone_node_depleted": (lambda: stone_node(6, True), 15),
    "fiber_grass": (lambda: fiber_grass(7), 0),
    "fiber_grass_depleted": (lambda: fiber_grass(7, True), 0),
    "herb_plant": (lambda: herb_plant(12), 0),
    "herb_plant_depleted": (lambda: herb_plant(12, True), 0),
    "grass_a": (lambda: grass_tuft(1), 0),
    "grass_b": (lambda: grass_tuft(2, tall=1.4), 0),
    "grass_c": (lambda: grass_tuft(3, mat="foliage_b", tall=1.1), 0),
    "flowers_white": (lambda: flowers(1, "petal_w"), 0),
    "flowers_yellow": (lambda: flowers(2, "petal_y"), 0),
    "flowers_purple": (lambda: flowers(3, "petal_p"), 0),
    "flowers_red": (lambda: flowers(4, "petal_r"), 0),
    "fern": (lambda: fern(5), 0),
    "mushrooms": (lambda: mushrooms(1), 20),
    "pebbles": (lambda: pebbles(9), 0),
    "boulder_a": (lambda: boulder(14, 1.0), 0),
    "boulder_b": (lambda: boulder(19, 0.7), 40),
    "reeds": (lambda: reeds(3), 0),
    "campfire": (lambda: campfire_base(1), 0),
    "workbench": (lambda: workbench(1), -18),
    "tent": (lambda: tent(1), -35),
    "crate": (lambda: crate(1), 0),
    "barrel": (lambda: barrel(1), 0),
    "signpost": (lambda: signpost(1), -15),
    "ruin_pillar": (lambda: ruin_pillar(1), 0),
    "ruin_pillar_broken": (lambda: ruin_pillar(2, 60), 0),
    "lantern_post": (lambda: lantern_post(1), -20),
}


def render_builder(b, yaw, W, H, ax, ay, elev=ELEV, scale=1.0):
    tone, mat, grp, depth, _ = cg.raymarch(b.prims, b.bones, yaw, W, H, ax, ay, elev, scale=scale)
    return cg.compose(tone, mat, grp, depth)


def crop(img, ax, ay, pad=2):
    a = img[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    if ys.size == 0:
        return img, ax, ay
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, img.shape[0])
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad + 1, img.shape[1])
    # keep the anchor column centred so mirroring/placement stays intuitive
    half = max(ax - x0, x1 - ax)
    x0, x1 = max(ax - half, 0), min(ax + half, img.shape[1])
    y1 = max(y1, ay + pad)
    return img[y0:y1, x0:x1], ax - x0, ay - y0


# ---- Phase 2 props --------------------------------------------------------------
def chest(seed, fancy=False):
    b = Builder(seed)
    M = Ry(-15)
    b.add("box", ((0, 9, 0), (16, 9, 10), 1.0), "wood", pattern="grain", group="body", M=M)
    b.add("cylx", ((0, 0, 0), 10, 16), "wood", pattern="grain", group="lid", M=chain(M, T(0, 18, 0)))
    band = "brass" if fancy else "iron"
    for x in (-10, 10):
        b.add("box", ((x, 13, 0), (1.6, 13, 10.6), 0.4), band, group=f"band{x}", M=M)
    b.add("box", ((0, 17, 10.4), (2.4, 2.8, 0.8), 0.4), "brass", group="lock", M=M)
    if fancy:
        b.add("ell", ((-14, 3, 8), (8, 3, 5)), "moss", noise=1.0, nfreq=0.4, group="moss")
    return b


def shrine(seed):
    b = Builder(seed)
    b.add("box", ((0, 4, 0), (34, 4, 24), 1.5), "stone", pattern="stone", group="base")
    b.add("box", ((0, 11, 0), (24, 3, 16), 1.2), "stone", pattern="stone", group="step")
    for x in (-18, 18):
        b.add("cap", ((x, 8, -6), (x, 70, -6), (6, 5)), "stone", pattern="stone", noise=0.8, nfreq=0.25, group=f"col{x}")
    b.add("box", ((0, 74, -6), (26, 5, 7), 1.5), "stone", pattern="stone", group="lintel")
    b.add("ell", ((0, 26, 0), (7, 12, 6)), "stone", noise=1.2, nfreq=0.3, pattern="stone", group="idol")
    b.add("ell", ((0, 30, 5), (2.6, 2.6, 1.6)), "glass", group="gem")
    b.add("ell", ((-14, 62, -2), (10, 6, 6)), "moss", noise=1.6, nfreq=0.3, group="moss1")
    b.add("ell", ((16, 20, 10), (10, 5, 6)), "moss", noise=1.6, nfreq=0.3, group="moss2")
    b.add("ell", ((20, 72, -4), (8, 5, 6)), "foliage_c", noise=1.4, nfreq=0.3, pattern="leaves", group="vine")
    return b


def corrupted_tree(seed):
    b = Builder(seed)
    b.add("cap", ((0, -2, 0), (6, 90, 0), (12, 5)), "spirit", pattern="bark", noise=0.8, nfreq=0.3, group="trunk")
    for k in range(5):
        a = k / 5 * 2 * math.pi + 0.4
        dx, dz = math.cos(a), math.sin(a)
        y = 50 + k * 9
        b.add("cap", ((dx * 3, y, dz * 3), (dx * 34, y + 22 + b.r(-6, 6), dz * 22), (4, 1.4)), "spirit",
              pattern="bark", group=f"br{k}")
        b.add("ell", ((dx * 34, y + 24, dz * 22), (9, 6, 8)), "spirit_leaf", noise=2.0, nfreq=0.2,
              pattern="leaves", group=f"lf{k}")
    for k in range(4):
        a = k / 4 * 2 * math.pi
        b.add("cap", ((math.cos(a) * 6, 8, math.sin(a) * 5), (math.cos(a) * 22, 0, math.sin(a) * 16), (5, 2)),
              "spirit", group=f"root{k}")
    b.add("ell", ((3, 40, 9), (3, 4, 1.6)), "glow_v", group="glow1")
    b.add("ell", ((-4, 66, 8), (2.4, 3, 1.4)), "glow_v", group="glow2")
    return b


def iron_deposit(seed, depleted=False):
    b = stone_node(seed, depleted)
    if not depleted:
        for k in range(9):
            b.add("ell", ((b.r(-20, 20), b.r(8, 32), b.r(14, 22)), (4.6, 3.2, 3.0)), "ore", group=f"vein{k}")
    return b


def render_prop(name):
    fn, yaw = PROPS[name]
    b = fn()
    W, H = 320, 340
    img = render_builder(b, yaw, W, H, W // 2, H - 30)
    img, ax, ay = crop(img, W // 2, H - 30)
    return name, img, ax, ay


# ---------------------------------------------------------------------------
# Item icons
# ---------------------------------------------------------------------------

def icon_wood(b):
    b.add("cylx", ((0, 0, 0), 9, 20), "bark", pattern="bark", M=Ry(25), group="l")
    b.add("cylx", ((0, 0, 0), 7.6, 1), "woodcut", M=chain(Ry(25), T(20.5, 0, 0)), group="e")


def icon_stone(b):
    b.add("ell", ((0, 0, 0), (18, 13, 15)), "stone", noise=1.6, nfreq=0.18, pattern="stone", group="s")
    b.add("ell", ((3, 6, 8), (3, 2, 2)), "buckle", group="v")


def icon_fiber(b):
    for k in range(9):
        a = (k - 4) * 4
        b.add("cap", ((0, -18, 0), (a * 0.8, 20, (k % 3 - 1) * 3), (1.8, 1.0)), "fiber", group=f"f{k % 3}")
    b.add("tor", ((0, -2, 0), 4.6, 1.6), "rope", group="tie")


def icon_herb(b):
    b.add("cap", ((0, -18, 0), (2, 16, 0), 1.2), "herb", group="stem")
    for k in range(5):
        y = -10 + k * 6
        s = 1 if k % 2 else -1
        b.add("ell", ((s * 6, y, 0), (7, 2.6, 3)), "herb", M=None, pattern="leaves", group=f"l{k}")
    b.add("ell", ((2, 18, 0), (3, 3, 3)), "petal_w", group="fl")


def icon_planks(b):
    for k in range(3):
        b.add("box", ((0, -8 + k * 7, 0), (22, 3, 7), 0.6), "wood", M=Ry(20 + k * 8), pattern="grain", group=f"p{k}")


def icon_rope(b):
    b.add("tor", ((0, 0, 0), 13, 4), "rope", M=Rx(60), group="r")
    b.add("tor", ((0, 0, 0), 8, 3.4), "rope", M=Rx(60), group="r2")
    b.add("cap", ((10, -6, 4), (20, -18, 6), 3), "rope", group="end")


def icon_campfire(b):
    for k in range(7):
        a = k / 7 * 2 * math.pi
        b.add("ell", ((math.cos(a) * 16, -10, math.sin(a) * 12), (5.5, 4, 5)), "stone", pattern="stone", group=f"s{k}")
    for k in range(3):
        a = k / 3 * math.pi
        b.add("cap", ((-math.cos(a) * 14, -10, -math.sin(a) * 10), (0, 6, 0), 3), "wood", group=f"l{k}")
    b.add("ell", ((0, 4, 0), (6, 10, 6)), "fire", group="f")


def icon_axe(b):
    b.add("cap", ((-14, -20, 0), (10, 20, 0), 2.4), "wood", pattern="grain", group="h")
    b.add("box", ((0, 0, 0), (9, 6, 2.4), 1.0), "stone", M=chain(T(7, 15, 0), Rz(30)), pattern="stone", group="head")
    b.add("tor", ((0, 0, 0), 3.0, 1.2), "rope", M=chain(T(8, 15, 0), Rz(30)), group="wrap")


def icon_pickaxe(b):
    b.add("cap", ((-14, -20, 0), (8, 18, 0), 2.4), "wood", pattern="grain", group="h")
    b.add("cap", ((-12, 12, 0), (8, 22, 0), (3.6, 1.2)), "stone", pattern="stone", group="a")
    b.add("cap", ((8, 22, 0), (24, 12, 0), (3.6, 1.2)), "stone", pattern="stone", group="b")
    b.add("tor", ((0, 0, 0), 3.2, 1.2), "rope", M=chain(T(8, 19, 0), Rz(30)), group="wrap")


def icon_berries(b):
    for k, (x, y) in enumerate(((0, 0), (-8, -4), (7, -5), (-3, -10), (5, 6))):
        b.add("ell", ((x, y, 0), (5, 5, 5)), "berry", group=f"b{k}")
    b.add("ell", ((2, 10, -2), (8, 2.4, 4)), "herb", pattern="leaves", group="leaf")


def _sword(b, blade, guard="brass", grip="leather"):
    M = Rz(-45)
    b.add("box", ((0, 8, 0), (2.4, 16, 0.9), 0.4), blade, M=M, group="blade")
    b.add("ell", ((0, 25, 0), (2.2, 3.4, 0.8)), blade, M=M, group="tip")
    b.add("box", ((0, -9, 0), (7, 1.4, 1.6), 0.5), guard, M=M, group="guard")
    b.add("cap", ((0, -11, 0), (0, -19, 0), 1.5), grip, M=M, group="grip")
    b.add("ell", ((0, -21, 0), (2.2, 2.2, 2.2)), guard, M=M, group="pommel")


def icon_wooden_sword(b):
    _sword(b, "woodcut", "wood", "rope")


def icon_stone_sword(b):
    _sword(b, "stone", "wood", "leather")


def icon_iron_sword(b):
    _sword(b, "iron", "brass", "leather")


def icon_wood_axe(b):
    b.add("cap", ((-14, -20, 0), (10, 20, 0), 2.4), "wood", pattern="grain", group="h")
    b.add("box", ((0, 0, 0), (9, 6, 2.4), 1.0), "woodcut", M=chain(T(7, 15, 0), Rz(30)), pattern="grain", group="head")
    b.add("tor", ((0, 0, 0), 3.0, 1.2), "rope", M=chain(T(8, 15, 0), Rz(30)), group="wrap")


def icon_gel(b):
    b.add("ell", ((0, -4, 0), (16, 12, 14)), "slime", group="g")
    b.add("ell", ((-6, 2, 9), (4, 3, 2)), "slime_hi", group="hi")


def icon_meat(b):
    b.add("ell", ((2, 0, 0), (15, 11, 8)), "meat", noise=0.6, nfreq=0.4, group="m")
    b.add("cap", ((-10, -6, 0), (-22, -14, 0), 2.6), "tusk", group="bone")
    b.add("ell", ((-23, -15, 0), (3.6, 3.6, 3.6)), "tusk", group="knob")


def icon_hide(b):
    b.add("ell", ((0, 0, 0), (20, 15, 3)), "fur", noise=2.4, nfreq=0.25, pattern="folds", group="h", M=Rx(20))
    b.add("ell", ((4, 4, 3), (8, 4, 1.5)), "fur_dark", group="d", M=Rx(20))


def icon_essence(b):
    b.add("ell", ((0, 0, 0), (9, 9, 9)), "glow_v", group="o")
    for k in range(3):
        a = k / 3 * 2 * math.pi
        b.add("cap", ((math.cos(a) * 8, math.sin(a) * 8, 0), (math.cos(a + 0.9) * 17, math.sin(a + 0.9) * 17, 0), 1.6),
              "spirit", group=f"w{k}")


def icon_heartwood(b):
    b.add("box", ((0, 0, 0), (16, 9, 7), 2.0), "spirit", pattern="bark", group="w", M=Rz(20))
    b.add("cap", ((-10, -2, 7), (8, 4, 7), 1.0), "glow_v", group="v1", M=Rz(20))
    b.add("ell", ((6, 4, 7), (2.4, 2.4, 1.2)), "glow_v", group="v2", M=Rz(20))


def icon_iron_ore(b):
    b.add("ell", ((0, 0, 0), (16, 12, 13)), "stone", noise=1.6, nfreq=0.18, pattern="stone", group="s")
    for k, (x, y) in enumerate(((-5, 4), (6, -2), (1, 8), (8, 6))):
        b.add("ell", ((x, y, 9), (3.2, 2.6, 2.2)), "ore", group=f"o{k}")


def icon_potion(b):
    b.add("ell", ((0, -6, 0), (12, 12, 12)), "potion", group="liquid")
    b.add("ell", ((-5, -1, 9), (2.4, 3.4, 1.6)), "petal_w", group="shine")
    b.add("cap", ((0, 4, 0), (0, 14, 0), 4.0), "glass", group="neck")
    b.add("cap", ((0, 14, 0), (0, 19, 0), 4.4), "woodcut", group="cork")


def icon_chest(b):
    M = Ry(-20)
    b.add("box", ((0, -4, 0), (18, 9, 11), 1.0), "wood", pattern="grain", group="body", M=M)
    b.add("cylx", ((0, 0, 0), 11, 18), "wood", pattern="grain", group="lid", M=chain(M, T(0, 5, 0)))
    b.add("box", ((0, 3, 11.2), (2.6, 3, 0.8), 0.4), "brass", group="lock", M=M)


def icon_cap(b):
    b.add("ell", ((0, 0, 0), (16, 11, 15)), "leather", group="c")
    b.add("box", ((0, -9, 6), (16, 2.2, 8), 1.0), "leather", group="brim")
    b.add("box", ((0, -2, 0), (16.4, 1.6, 15.4), 0.6), "strap", group="band")


def icon_vest(b):
    b.add("box", ((0, 0, 0), (14, 17, 6), 4.0), "fur", pattern="folds", noise=0.8, nfreq=0.4, group="v")
    b.add("box", ((0, 0, 6), (2, 17, 1), 0.4), "leather", group="lace")
    for x in (-9, 9):
        b.add("box", ((x, 15, 0), (4, 3, 6.4), 1.0), "leather", group=f"s{x}")


def icon_charm(b):
    b.add("tor", ((0, 8, 0), 10, 1.0), "rope", M=Rx(80), group="cord")
    b.add("ell", ((0, -8, 0), (6, 8, 3)), "glow_v", group="gem")
    b.add("tor", ((0, -8, 0), 6.5, 1.2), "brass", M=Rx(90), group="frame")


ICONS = {
    "wooden_sword": icon_wooden_sword, "stone_sword": icon_stone_sword, "iron_sword": icon_iron_sword,
    "stone_axe": icon_axe, "slime_gel": icon_gel, "raw_meat": icon_meat, "boar_hide": icon_hide,
    "spirit_essence": icon_essence, "corrupted_heartwood": icon_heartwood, "iron_ore": icon_iron_ore,
    "healing_potion": icon_potion, "storage_chest": icon_chest, "leather_cap": icon_cap, "hide_vest": icon_vest,
    "spirit_charm": icon_charm,
    "wood": icon_wood, "stone": icon_stone, "fiber": icon_fiber, "herb": icon_herb, "planks": icon_planks,
    "rope": icon_rope, "campfire_kit": icon_campfire, "wooden_axe": icon_wood_axe, "stone_pickaxe": icon_pickaxe,
    "berries": icon_berries,
}


def render_icon(name):
    b = Builder(1)
    ICONS[name](b)
    big = render_builder(b, 20, 128, 128, 64, 64, elev=34, scale=0.5)
    a = big[:, :, 3] > 0
    ys, xs = np.nonzero(a)
    ext = max(ys.max() - ys.min(), xs.max() - xs.min()) + 1
    cy = (ys.max() + ys.min()) / 2
    cx = (xs.max() + xs.min()) / 2
    scale = 0.5 * ext / 27.0
    ax = 16 - (cx - 64) * 0.5 / scale
    ay = 16 - (cy - 64) * 0.5 / scale
    img = render_builder(b, 20, 32, 32, ax, ay, elev=34, scale=scale)
    return name, img


# ---------------------------------------------------------------------------
# Animated flames (2D procedural, 6 frames)
# ---------------------------------------------------------------------------

def flames(frames=6, W=36, H=48):
    out = np.zeros((H, W * frames, 4), dtype=np.uint8)
    ramp = np.array([cg.hex_rgb(c) for c in cg.RAMPS["fire"]], dtype=np.uint8)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
    for f in range(frames):
        ph = f / frames * 2 * math.pi
        u = (xx - W / 2) / (W / 2)
        v = (H - 4 - yy) / (H - 6)  # 0 at base, 1 at top
        width = np.clip(1 - v, 0, 1) ** 0.8 * (0.85 + 0.1 * math.sin(ph))
        wob = 0.22 * v * np.sin(v * 5.0 - ph * 2 + 1.0) + 0.08 * np.sin(v * 11 + ph * 3)
        n = (np.sin(xx * 0.9 + yy * 0.55 + ph * 4) * np.sin(yy * 0.8 - ph * 3 + xx * 0.3)) * 0.18
        field = 1 - np.abs(u - wob) / np.maximum(width, 1e-3) + n - (v > 0.98)
        tones = np.digitize(field, [0.0, 0.25, 0.5, 0.72])
        mask = field > 0.0
        img = np.zeros((H, W, 4), dtype=np.uint8)
        idx = np.clip(tones, 1, 4)
        img[mask, :3] = ramp[idx[mask]]
        img[mask, 3] = 255
        out[:, f * W:(f + 1) * W] = img
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--props", default="assets/environments/props")
    ap.add_argument("--icons", default="assets/ui/icons")
    ap.add_argument("--only", default=None)
    ap.add_argument("--list", default=None, help="comma list: render only these props and icons")
    a = ap.parse_args()
    os.makedirs(a.props, exist_ok=True)
    os.makedirs(a.icons, exist_ok=True)
    names = [a.only] if a.only else list(PROPS.keys())
    icon_names = list(ICONS.keys())
    if a.list:
        want = a.list.split(",")
        names = [n for n in want if n in PROPS]
        icon_names = [n for n in want if n in ICONS]
    manifest_path = os.path.join(a.props, "props.json")
    manifest = {}
    if os.path.exists(manifest_path):
        manifest = json.load(open(manifest_path))
    with Pool(os.cpu_count() or 2) as pool:
        for name, img, ax, ay in pool.imap_unordered(render_prop, names):
            Image.fromarray(img, "RGBA").save(os.path.join(a.props, f"{name}.png"))
            manifest[name] = {"file": f"{name}.png", "size": [int(img.shape[1]), int(img.shape[0])],
                              "anchor": [int(ax), int(ay)], "pixels_per_meter": PPM}
            print("prop", name, img.shape[1], "x", img.shape[0])
        if not a.only:
            for name, img in pool.imap_unordered(render_icon, icon_names):
                Image.fromarray(img, "RGBA").save(os.path.join(a.icons, f"{name}.png"))
                print("icon", name)
    fl = flames()
    Image.fromarray(fl, "RGBA").save(os.path.join(a.props, "campfire_flames.png"))
    manifest["campfire_flames"] = {"file": "campfire_flames.png", "size": [36, 48], "frames": 6,
                                   "anchor": [18, 44], "pixels_per_meter": PPM}
    with open(manifest_path, "w") as fh:
        json.dump(dict(sorted(manifest.items())), fh, indent=1)


if __name__ == "__main__":
    main()
