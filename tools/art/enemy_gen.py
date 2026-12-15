#!/usr/bin/env python3
"""
Creature sprite generator for The Verdant Wilds (Phase 2 enemies).

Same SDF renderer, palette rules, outline and 48 px/m texel density as the
player (tools/art/character_gen.py) and props (env_gen.py), so the creatures sit
in the world without a style break. Each creature is a small rig of primitives
re-posed per frame.

Directions: E, SE, S, N, NE are rendered; W, SW and NW are mirrored at runtime
(SpriteAnimationLibrary). Creatures are near-symmetric, so mirroring is safe.

Outputs  assets/characters/enemies/<name>_atlas.png + <name>_animations.json
Usage    python3 tools/art/enemy_gen.py [--only slime] [--preview DIR]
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
from character_gen import T, Rx, Ry, Rz, chain  # noqa: E402
from env_gen import Builder  # noqa: E402

DIRS = ["E", "SE", "S", "N", "NE"]
PPM = cg.PIXELS_PER_METER


def yaw_for(d):
    th = math.radians(cg.DIRECTIONS.index(d) * 45.0)
    return math.degrees(math.atan2(math.cos(th), math.sin(th)))


# ---------------------------------------------------------------- forest slime
def slime(anim, i, n):
    b = Builder(3)
    ph = 2 * math.pi * i / n
    sx, sy, y0, fz = 1.0, 1.0, 0.0, 0.0      # squash x/z, squash y, hop height, forward lean
    if anim == "idle":
        sy = 1.0 + 0.06 * math.sin(ph)
        sx = 1.0 - 0.04 * math.sin(ph)
    elif anim == "move":
        k = [(1.12, 0.84, 0, 0), (0.92, 1.12, 3, 1), (0.9, 1.14, 8, 2), (0.95, 1.06, 9, 2), (1.0, 1.0, 5, 1),
             (1.16, 0.8, 0, 0)][i]
        sx, sy, y0, fz = k
    elif anim == "windup":
        k = [(1.1, 0.88, 0, -1), (1.2, 0.76, 0, -2), (1.26, 0.68, 0, -3), (1.28, 0.66, 0, -3)][i]
        sx, sy, y0, fz = k
    elif anim == "attack":
        k = [(0.86, 1.2, 4, 4), (0.8, 1.1, 7, 9), (1.0, 0.96, 3, 8), (1.14, 0.84, 0, 4)][i]
        sx, sy, y0, fz = k
    elif anim == "hurt":
        k = [(1.26, 0.74, 0, -2), (1.06, 0.94, 0, -1)][i]
        sx, sy, y0, fz = k
    elif anim == "death":
        k = [(1.2, 0.8, 0, 0), (1.35, 0.62, 0, 0), (1.5, 0.46, 0, 0), (1.66, 0.32, 0, 0), (1.8, 0.22, 0, 0),
             (1.9, 0.16, 0, 0)][i]
        sx, sy, y0, fz = k
    R = (15.0 * sx, 13.0 * sy, 14.0 * sx)
    cy = R[1] + y0 - 1.0
    M = T(0, 0, fz)
    b.add("ell", ((0, cy, 0), R), "slime", M=M, group="body")
    b.add("ell", ((-5 * sx, cy + 5 * sy, 6 * sx), (4.2 * sx, 3.0 * sy, 3.0)), "slime_hi", M=M, group="hi")
    if anim != "death" or i < 3:
        ey = cy + 1.5 * sy
        for ex in (-5.2, 5.2):
            ez = R[2] * math.sqrt(max(1 - (ex * sx / R[0]) ** 2 - ((ey - cy) / R[1]) ** 2, 0.05)) - 1.0
            b.add("ell", ((ex * sx, ey, ez), (2.0, 3.0 * min(sy, 1.1), 1.6)), "eye_k", M=M, group="eye")
            b.add("ell", ((ex * sx - 0.6, ey + 1.0, ez + 1.2), (0.8, 0.9, 0.6)), "petal_w", M=M, group="shine")
        # little leaf sprout on top
        b.add("cap", ((0, cy + R[1] - 1, 0), (2.5, cy + R[1] + 4, -1), (1.6, 1.0)), "leaf", M=M, group="sprout")
        b.add("ell", ((4.0, cy + R[1] + 4.4, -1), (3.2, 1.2, 2.0)), "leaf", M=M, group="sprout")
    return b


# ---------------------------------------------------------------- wild boar
def boar(anim, i, n):
    b = Builder(5)
    ph = 2 * math.pi * i / n
    lift, pitch, head, legs, wob, fold = 0.0, 0.0, 0.0, [0, 0, 0, 0], 0.0, 0.0
    if anim == "idle":
        lift = 0.5 * math.sin(ph)
        head = -4 + 4 * math.sin(ph)
    elif anim in ("walk", "charge"):
        A = 34 if anim == "charge" else 22
        legs = [A * math.sin(ph), -A * math.sin(ph), -A * math.sin(ph), A * math.sin(ph)]
        lift = (2.0 if anim == "charge" else 0.8) * abs(math.sin(ph))
        head = 14 if anim == "charge" else 2 * math.sin(2 * ph)
        pitch = 6 if anim == "charge" else 0
    elif anim == "windup":     # head low, front hoof scrapes, rear end up
        head = [10, 18, 22, 22][i]
        pitch = [4, 8, 10, 10][i]
        legs = [[0, 0, 0, 0], [-30, 0, 0, 0], [20, 0, 0, 0], [-34, 0, 0, 0]][i]
    elif anim == "recover":   # dazed wobble
        wob = [8, -8, 6, -4][i]
        head = -6
    elif anim == "hurt":
        pitch = [-8, -3][i]
        head = [-14, -6][i]
    elif anim == "death":
        fold = [0.15, 0.4, 0.7, 0.9, 1.0][i]
        head = 20 * fold
    leg_h = 9.0 * (1 - 0.75 * fold)
    by = leg_h + 10.0 + lift
    root = chain(T(0, by, 0), Rx(pitch), Rz(wob))
    b.add("ell", ((0, 0, 0), (11.5, 10.0 - 2 * fold, 18.0)), "fur", M=root, pattern="folds", group="body")
    b.add("ell", ((0, 7.5, -1), (5.0, 4.0, 15.0)), "fur_dark", M=root, noise=0.6, nfreq=0.6, group="mane")
    hd = chain(root, T(0, 1.5, 14.5), Rx(head))
    b.add("ell", ((0, 0, 3), (8.0, 7.6, 8.4)), "fur", M=hd, group="head")
    b.add("ell", ((0, -2.0, 10.8), (4.2, 3.6, 2.6)), "snout", M=hd, group="snout")
    for sx in (-1, 1):
        b.add("cap", ((3.6 * sx, -4.0, 9.5), (5.6 * sx, 0.5, 12.0), (1.1, 0.5)), "tusk", M=hd, group="tusk")
        b.add("ell", ((5.6 * sx, 6.5, 0.5), (1.8, 3.4, 1.6)), "fur_dark", M=hd, group="ear")
        b.add("ell", ((4.4 * sx, 2.4, 8.4), (1.1, 1.3, 0.9)), "eye_k", M=hd, group="eye")
    for k, (lx, lz) in enumerate(((-6.5, 10), (6.5, 10), (-6.5, -11), (6.5, -11))):
        lm = chain(root, T(lx, -4, lz), Rx(legs[k]))
        b.add("cap", ((0, 0, 0), (0, -(leg_h + 5), 0), (3.0, 2.2)), "fur_dark", M=lm, group=f"leg{k}")
        b.add("ell", ((0, -(leg_h + 5.5), 0.5), (2.2, 1.6, 2.6)), "eye_k", M=lm, group=f"hoof{k}")
    b.add("cap", ((0, 3, -17.5), (0, -1, -21), 1.0), "fur_dark", M=root, group="tail")
    return b


# ---------------------------------------------------------------- corrupted spirit
def spirit(anim, i, n):
    b = Builder(9)
    ph = 2 * math.pi * i / n
    fy, lean, arms, glow, shrink = 3.0 * math.sin(ph), 0.0, 20.0, 0, 1.0
    if anim == "move":
        lean = 12
        arms = -10
    elif anim == "cast":
        arms = [40, 80, 120, 140, 150, 150][i]
        lean = [-2, -6, -10, -12, -12, -12][i]
        glow = 1 if i >= 3 else 0
    elif anim == "attack":
        arms = [150, 90, 30, 20][i]
        lean = [-10, 6, 14, 8][i]
        glow = 1 if i < 2 else 0
    elif anim == "hurt":
        lean = [-14, -6][i]
        fy = 0
    elif anim == "death":
        shrink = [1.0, 0.9, 0.75, 0.58, 0.4, 0.24][i]
        fy = -6 * (1 - shrink)
    s = shrink
    root = chain(T(0, 14 + fy, 0), Rx(lean))
    # tapering wraith body: wide shoulders, wisping hem, leafy mantle, deep hood
    b.add("ell", ((0, 18 * s, 0), (12 * s, 13 * s, 10 * s)), "spirit", M=root, noise=0.5, nfreq=0.5, group="body")
    b.add("cap", ((0, 10 * s, 0), (0, -2 * s, -1 * s), (8 * s, 2.5 * s)), "spirit", M=root, noise=0.6, nfreq=0.6,
          group="body")
    for k in range(3):
        a = (k - 1) * 0.7 + 0.25 * math.sin(ph + k)
        b.add("cap", ((math.sin(a) * 5 * s, 2 * s, 0), (math.sin(a) * 9 * s, -8 * s, -3 * s), (2.6 * s, 0.6 * s)),
              "spirit", M=root, group=f"wisp{k}")
    for k in range(7):
        a = k / 7 * 2 * math.pi
        b.add("ell", ((math.cos(a) * 10 * s, 26 * s, math.sin(a) * 8 * s), (5.5 * s, 3.2 * s, 5 * s)), "spirit_leaf",
              M=root, pattern="leaves", group=f"mantle{k % 3}")
    hood = chain(root, T(0, 33 * s, 0))
    b.add("ell", ((0, 0, 0), (9.5 * s, 9.5 * s, 9 * s)), "spirit", M=hood, noise=0.4, nfreq=0.6, group="hood")
    b.add("ell", ((0, -1.0 * s, 5.0 * s), (6.5 * s, 6.5 * s, 5 * s)), "eye_k", M=hood, group="face")
    for sx in (-1, 1):
        b.add("ell", ((2.8 * sx * s, -0.5 * s, 9.6 * s), (1.5 * s, 2.0 * s, 1.0 * s)), "glow_v", M=hood, group="eyes")
        # crooked antler branches
        b.add("cap", ((5 * sx * s, 7 * s, -1 * s), (10 * sx * s, 16 * s, -3 * s), 1.4 * s), "bark", M=hood, group="antler")
        b.add("cap", ((8 * sx * s, 12 * s, -2 * s), (13 * sx * s, 14 * s, 1 * s), 1.0 * s), "bark", M=hood, group="antler")
        am = chain(root, T(11 * sx * s, 24 * s, 2 * s), Rx(-arms), Rz(14 * sx))
        b.add("cap", ((0, 0, 0), (0, -12 * s, 1 * s), (2.2 * s, 1.2 * s)), "spirit", M=am, group=f"arm{sx}")
        b.add("cap", ((0, -12 * s, 1 * s), (1.6 * sx * s, -16 * s, 3 * s), 0.8 * s), "bark", M=am, group=f"claw{sx}")
        if glow:
            b.add("ell", ((0, -15 * s, 2 * s), (2.6, 2.6, 2.6)), "glow_v", M=am, group="orb")
    b.add("ell", ((0, 18 * s, 9.6 * s), (2.0 * s, 2.0 * s, 1.0 * s)), "glow_v", M=root, group="heart")
    return b


CREATURES = {
    # name: (builder, frame (w, h), anchor, anims{name: (frames, fps, loop)})
    "slime": (slime, (48, 44), (24, 39), {"idle": (4, 6, True), "move": (6, 10, True), "windup": (4, 8, False),
                                           "attack": (4, 12, False), "hurt": (2, 10, False), "death": (6, 10, False)}),
    "boar": (boar, (72, 60), (36, 52), {"idle": (4, 5, True), "walk": (6, 9, True), "windup": (4, 6, False),
                                          "charge": (4, 14, True), "recover": (4, 6, True), "hurt": (2, 10, False),
                                          "death": (5, 9, False)}),
    "spirit": (spirit, (64, 84), (32, 76), {"idle": (6, 6, True), "move": (6, 7, True), "cast": (6, 7, False),
                                              "attack": (4, 10, False), "hurt": (2, 10, False), "death": (6, 8, False)}),
}


def render(args):
    name, anim, i, n, d = args
    fn, (W, H), (ax, ay), _ = CREATURES[name]
    bld = fn(anim, i, n)
    tone, mat, grp, depth, _ = cg.raymarch(bld.prims, bld.bones, cg.rotation_for_dir(d), W, H, ax, ay, cg.ELEVATION_DEG, scale=1.0)
    return name, anim, i, d, cg.compose(tone, mat, grp, depth)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/characters/enemies")
    ap.add_argument("--only", default=None)
    ap.add_argument("--preview", default=None)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    names = [a.only] if a.only else list(CREATURES)
    jobs = []
    for nm in names:
        for anim, (nf, _, _) in CREATURES[nm][3].items():
            for d in DIRS:
                for f in range(nf):
                    jobs.append((nm, anim, f, nf, d))
    with Pool(os.cpu_count() or 2) as pool:
        res = pool.map(render, jobs, chunksize=2)
    frames = {(nm, an, f, d): img for nm, an, f, d, img in res}
    for nm in names:
        _, (W, H), (ax, ay), anims = CREATURES[nm]
        cols = max(v[0] for v in anims.values())
        rows = len(anims) * len(DIRS)
        atlas = np.zeros((rows * H, cols * W, 4), dtype=np.uint8)
        man = {"frame_width": W, "frame_height": H, "anchor": [ax, ay], "pixels_per_meter": PPM,
               "sprite_elevation_deg": cg.ELEVATION_DEG, "directions": DIRS, "animations": {},
               "generator": "tools/art/enemy_gen.py",
               "atlas": {"file": f"{nm}_atlas.png", "columns": cols, "rows": rows}}
        row = 0
        for anim, (nf, fps, loop) in anims.items():
            man["animations"][anim] = {"frames": nf, "fps": fps, "loop": loop, "atlas_row": row, "atlas_col": 0}
            for d in DIRS:
                for f in range(nf):
                    atlas[row * H:(row + 1) * H, f * W:(f + 1) * W] = frames[(nm, anim, f, d)]
                row += 1
        Image.fromarray(atlas, "RGBA").save(os.path.join(a.out, f"{nm}_atlas.png"))
        with open(os.path.join(a.out, f"{nm}_animations.json"), "w") as fh:
            json.dump(man, fh, indent=2)
        if a.preview:
            os.makedirs(a.preview, exist_ok=True)
            im = Image.fromarray(atlas, "RGBA")
            bg = Image.new("RGBA", im.size, (92, 120, 78, 255))
            bg.alpha_composite(im)
            bg.resize((im.width * 2, im.height * 2), Image.NEAREST).save(os.path.join(a.preview, f"{nm}.png"))
        print(f"{nm}: {len(anims)} animations, atlas {cols * W}x{rows * H}")


if __name__ == "__main__":
    main()
