#!/usr/bin/env python3
"""Villager sprite atlases for Phase 4, built on the player renderer (character_gen).

Memory budget: instead of one atlas per NPC (12 x ~9 MB), a few *body* atlases are
rendered with palette KEY colours for skin, hair, shirt, trousers and accent cloth.
The sprite shader swaps the keys for each NPC's own 25-colour palette
(pixel_sprite.gdshader `use_npc_palette`), so twelve villagers share four atlases.

Key encoding: R=255, G=255, B=4+8k (k = 0..24): material m (0 skin, 1 hair, 2 shirt,
3 trousers, 4 accent) tone t (0 dark .. 4 light) -> k = m*5 + t.

Only 5 directions are drawn (E, SE, S, NE, N); W, SW and NW are mirrored at runtime
by SpriteAnimationLibrary. Animations: idle, walk, interact (talk), chop (hammer /
work with a held tool), gather (farm / forage), sit, rest (sleep), use (eat / drink).

Usage: python3 tools/art/npc_gen.py [--only BODY] [--jobs N]
Writes assets/characters/npcs/<body>_atlas.png + <body>_animations.json.
"""
import argparse
import json
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import character_gen as cg  # noqa: E402

KEY_MATS = ["skin", "hair", "shirt", "pants", "scarf"]
DRAWN_DIRS = ["E", "SE", "S", "NE", "N"]
NPC_ANIMS = {
    # name: (frames, fps, loop) - same timing as the player where shared
    "idle": (4, 5, True), "walk": (8, 10, True), "interact": (4, 6, True), "chop": (6, 10, True),
    "gather": (6, 8, True), "sit": (4, 4, True), "rest": (4, 3, True), "use": (5, 6, True),
}
BODIES = ["villager", "worker", "elder", "guard"]
COLUMNS = 16
DROP_GROUPS = {"bag", "flap", "rollstrap", "lantern", "pouch", "strapf"}
DROP_MATS = {"roll", "glass", "leaf"}


def key_ramp(m):
    return ["#ffff%02x" % (4 + 8 * (m * 5 + t)) for t in range(5)]


def install_keys():
    for i, m in enumerate(KEY_MATS):
        cg.RAMPS[m] = key_ramp(i)
    cg.RAMP_RGB = np.array([[cg.hex_rgb(c) for c in cg.RAMPS[n]] for n in cg.MAT_NAMES], dtype=np.uint8)


def body_model(body):
    cy, cz = cg.HEAD_C[1], cg.HEAD_C[2]
    P = [p for p in cg.build_model() if p.group not in DROP_GROUPS and p.mat not in DROP_MATS]
    add = P.append
    # Guild colours on the brim, with a brass clasp and a swept plume.
    if body in ("worker", "elder", "guard"):
        P[:] = [p for p in P if p.mat != "hair" or p.kind != "lock"]
        if body != "guard":
            add(cg.Prim("ell", ((0, cy+5, cz), (17, 1.6, 15)), "leather", "head"))
            add(cg.Prim("ell", ((0, cy+8, cz), (13, 7, 12)), "scarf", "head"))
        add(cg.Prim("cap", ((9, cy+6, cz+8), (15, cy+17, cz-2), (2.4, 0.5)), "scarf", "head"))
        add(cg.Prim("ell", ((10, cy+6, cz+9), (2, 2, 2)), "brass", "head"))
    else:
        for side in (-1, 1):
            add(cg.Prim("ell", ((side*12, cy+6, cz-4), (5, 5, 6)), "hair", "head"))
            add(cg.Prim("ell", ((side*12, cy+6, cz+1), (4, 1.6, 2)), "scarf", "head"))
    if body == "worker":
        # work apron (accent) tied over the shirt, hanging over the thighs
        add(cg.Prim("box", ((0, 4.6, 5.4), (6.6, 5.4, 0.9), 0.6), "scarf", "torso", pattern="folds"))
        add(cg.Prim("box", ((0, -3.2, 6.2), (7.6, 5.2, 0.9), 0.6), "scarf", "root", pattern="folds"))
        # no big scarf: a work shirt
        P = [p for p in P if not (p.mat == "scarf" and p.bone in ("scarf_tail", "scarf_back"))]
    elif body == "elder":
        # long coat over the legs and a full beard
        add(cg.Prim("ell", ((0, -5.0, -0.2), (9.6, 9.0, 7.4)), "shirt", "root", pattern="folds", noise=0.25, nfreq=0.8))
        add(cg.Prim("ell", ((0, cy - 10.5, cz + 6.8), (7.2, 6.4, 4.6)), "hair", "head", noise=0.35, nfreq=0.9))
        add(cg.Prim("ell", ((0, cy - 6.5, cz + 9.6), (4.8, 1.6, 1.8)), "hair", "head", noise=0.2, nfreq=1.0))
    elif body == "guard":
        # helmet instead of the tall hair, chest plate and a tabard (accent)
        add(cg.Prim("ell", ((0, cy + 3.0, cz - 0.6), (13.4, 11.6, 13.0)), "iron", "head", noise=0.05,
                    sub=("ell", ((0, cy - 5.0, cz + 10.8), (10.0, 9.0, 8.4)))))
        add(cg.Prim("ell", ((0, cy + 2.0, cz - 0.6), (14.6, 1.6, 14.2)), "iron", "head"))
        add(cg.Prim("box", ((0, 7.0, 0.4), (8.2, 6.6, 5.6), 3.2), "iron", "torso"))
        add(cg.Prim("box", ((0, -2.0, 6.0), (5.0, 7.0, 0.8), 0.5), "scarf", "root", pattern="folds"))
    return P


def init_worker(body):
    install_keys()
    model = body_model(body)
    cg.MODEL = model
    cg.MODELS["none"] = model
    cg.MODELS["axe"] = model + cg.weapon_prims("axe")


def render(job):
    anim, f, nf, d = job
    return cg.render_frame((anim, f, nf, d))


def render_body(body, jobs_n, out):
    jobs = [(a, f, nf, d) for a, (nf, _fps, _l) in NPC_ANIMS.items() for d in DRAWN_DIRS for f in range(nf)]
    with Pool(jobs_n, initializer=init_worker, initargs=(body,)) as pool:
        results = pool.map(render, jobs, chunksize=2)
    frames = {(a, f, d): img for a, f, d, img in results}
    place, nshelves = cg.pack_shelves(NPC_ANIMS, COLUMNS)
    rows = nshelves * len(DRAWN_DIRS)
    atlas = np.zeros((rows * cg.FRAME_H, COLUMNS * cg.FRAME_W, 4), dtype=np.uint8)
    manifest = {
        "frame_width": cg.FRAME_W, "frame_height": cg.FRAME_H, "anchor": [cg.ANCHOR_X, cg.ANCHOR_Y],
        "pixels_per_meter": cg.PIXELS_PER_METER, "sprite_elevation_deg": cg.ELEVATION_DEG,
        "directions": DRAWN_DIRS, "animations": {}, "generator": "tools/art/npc_gen.py",
        "palette_keys": KEY_MATS,
    }
    for anim, (nf, fps, loop) in NPC_ANIMS.items():
        shelf, col = place[anim]
        row0 = shelf * len(DRAWN_DIRS)
        manifest["animations"][anim] = {"frames": nf, "fps": fps, "loop": loop, "atlas_row": row0, "atlas_col": col}
        if anim == "chop":
            manifest["animations"][anim]["weapon"] = "axe"
        for r, d in enumerate(DRAWN_DIRS):
            for f in range(nf):
                y, x = (row0 + r) * cg.FRAME_H, (col + f) * cg.FRAME_W
                atlas[y:y + cg.FRAME_H, x:x + cg.FRAME_W] = frames[(anim, f, d)]
    Image.fromarray(atlas, "RGBA").save(os.path.join(out, f"{body}_atlas.png"), optimize=True)
    manifest["atlas"] = {"file": f"{body}_atlas.png", "columns": COLUMNS, "rows": rows}
    with open(os.path.join(out, f"{body}_animations.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
    print(f"{body}: {len(jobs)} frames, atlas {atlas.shape[1]}x{atlas.shape[0]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/characters/npcs")
    ap.add_argument("--only", default=None)
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for b in BODIES:
        if a.only and b != a.only:
            continue
        render_body(b, a.jobs, a.out)


if __name__ == "__main__":
    main()
