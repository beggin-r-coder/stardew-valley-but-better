#!/usr/bin/env python3
"""
DashPanda Games - procedural pixel-art character renderer ("PixelRig").

Builds the player character ("the Wayfarer", derived from the supplied concept
illustration) as a rigged 3D signed-distance-field model, poses it with a small
skeleton, and renders every animation frame in 8 directions straight to crisp
pixel art:

  * orthographic camera at a fixed 3/4 elevation (matches in-game presentation)
  * per-material hand-picked colour ramps sampled from the concept art
  * banded (posterised) lighting from a fixed upper-left key light
  * 1px dark exterior outline + depth-aware interior contour lines
  * painted facial features (anime eyes, blush, mouth) projected from the rig
  * all texture/noise detail evaluated in bone space -> no "swimming" pixels

Output (per animation): a sprite sheet PNG (columns = frames, rows = 8
directions) plus a JSON manifest read by Godot's SpriteSheetAnimationSet.

Usage:
    python3 tools/art/character_gen.py [--out assets/characters/player] [--preview DIR]

Everything here is original procedural content - no external assets.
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

# ---------------------------------------------------------------------------
# Frame / camera configuration
# ---------------------------------------------------------------------------
FRAME_W = 96
FRAME_H = 96
ANCHOR_X = 48          # pixel column of the feet centre
ANCHOR_Y = 90          # pixel row of the ground contact point
ELEVATION_DEG = 24.0   # sprite camera elevation (downward look angle)
PIXELS_PER_METER = 48  # global texel density shared with environment art

# Direction order used everywhere (screen-space, clockwise from east, y down)
DIRECTIONS = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]

# ---------------------------------------------------------------------------
# Palette (sampled from the concept illustration, hand tuned into ramps)
# ramp index: 0 = contour/darkest, 1 = shadow, 2 = mid, 3 = light, 4 = highlight
# ---------------------------------------------------------------------------
OUTLINE = "#2a1a18"
RAMPS = {
    "skin":    ["#a35d47", "#d99d73", "#edb383", "#faca98", "#fde0bc"],
    "hair":    ["#3a1a1a", "#5c2723", "#7a382b", "#984838", "#b4603f"],
    "scarf":   ["#4a181c", "#78282b", "#983433", "#b2433b", "#c85a48"],
    "shirt":   ["#7a5a44", "#c39c74", "#dcb68c", "#f0caa0", "#f9deba"],
    "pants":   ["#2e1b19", "#45282a", "#583430", "#6c4236", "#7d4d3c"],
    "boot":    ["#2e1b19", "#4c2d24", "#683d2c", "#875334", "#9f6840"],
    "cuff":    ["#7a5a44", "#b8926c", "#d6ae86", "#eac69a", "#f6dab4"],
    "leather": ["#2c1b18", "#45281f", "#5c3929", "#764832", "#8b5a3c"],
    "strap":   ["#36201a", "#5c3424", "#7c4630", "#985a38", "#ad6c42"],
    "glove":   ["#2c1b18", "#47292a", "#5e372f", "#72453a", "#84523f"],
    "roll":    ["#6a4a34", "#a07e5c", "#c3a07a", "#dfc098", "#f0d8b4"],
    "metal":   ["#1e1614", "#3a2a22", "#594030", "#79593f", "#9a7a58"],
    "glass":   ["#c88a30", "#f0b048", "#f8c860", "#fedb83", "#fff2c4"],
    "leaf":    ["#232e15", "#3a4720", "#566828", "#76893a", "#97a94a"],
    "buckle":  ["#3a2a22", "#867664", "#ad9c86", "#cdbda5", "#e8dcc8"],
    # ---- environment materials (shared palette keeps the world cohesive) ----
    "foliage": ["#18261a", "#263f26", "#365a2e", "#4f7a36", "#76a046"],
    "foliage_b": ["#162620", "#213f34", "#2f5a40", "#46784a", "#6c9a52"],
    "foliage_c": ["#2a2414", "#4a3e1c", "#6e6024", "#94842e", "#bcaa40"],
    "pine":    ["#101e16", "#1a3222", "#26462c", "#365e34", "#4e7a3c"],
    "bark":    ["#1e140e", "#352316", "#4e3420", "#68462a", "#82603a"],
    "stone":   ["#202026", "#3c3c44", "#57575e", "#787674", "#9c978e"],
    "moss":    ["#1a2612", "#2e441a", "#466422", "#62842c", "#84a63a"],
    "grass":   ["#1a2c16", "#294620", "#3c6229", "#568434", "#7aa844"],
    "fiber":   ["#3a3418", "#64592a", "#88803a", "#aaa04e", "#ccc46c"],
    "herb":    ["#162a1e", "#22462e", "#30663c", "#4a8a48", "#6cae58"],
    "wood":    ["#36211a", "#5a3a22", "#7a5230", "#9c6c3e", "#b8884f"],
    "woodcut": ["#6a4a2a", "#a8845a", "#c6a470", "#dcc08a", "#eed8a6"],
    "fire":    ["#9a2810", "#dc5418", "#f6902a", "#fcc84a", "#fff2b0"],
    "iron":    ["#1c1e22", "#383c44", "#5a606a", "#868c96", "#bcc2ca"],
    "rope":    ["#463620", "#745e34", "#9a824e", "#bca266", "#d8c28a"],
    "petal_w": ["#5e5464", "#a89eb2", "#d4ccda", "#eeeaf0", "#ffffff"],
    "petal_y": ["#6e4e16", "#c08c26", "#e4b638", "#f6d85a", "#fff08a"],
    "petal_p": ["#40243e", "#6e4280", "#8e5aa2", "#ae7cbe", "#d2a4dc"],
    "petal_r": ["#4a1418", "#882a2a", "#b23c34", "#d2604a", "#ee8e6e"],
    "berry":   ["#3a0e1a", "#6a1a2a", "#9a2a3a", "#c64a4e", "#ec8a7a"],
    "cloth":   ["#3a3226", "#6a5c44", "#8e7c5a", "#b09c74", "#cfbe96"],
    "mushcap": ["#4a1414", "#7a2420", "#a8382c", "#c85a44", "#e88a6a"],
    "mushstem": ["#6a5a4a", "#b0a08a", "#d0c2a8", "#e8dcc4", "#f8f0e0"],
}
EMISSIVE = {"glass", "fire"}
EYE_DARK = "#2d1a1a"
EYE_IRIS = "#5a2e24"
EYE_LIGHT = "#8a5038"
EYE_SHINE = "#fff8ee"
BLUSH = "#f2a07e"
MOUTH = "#b8604c"

MAT_NAMES = list(RAMPS.keys())
MAT_ID = {n: i for i, n in enumerate(MAT_NAMES)}


def hex_rgb(h: str) -> tuple[int, int, int]:
    return int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16)


RAMP_RGB = np.array([[hex_rgb(c) for c in RAMPS[n]] for n in MAT_NAMES], dtype=np.uint8)

# ---------------------------------------------------------------------------
# Small matrix helpers (4x4 homogeneous)
# ---------------------------------------------------------------------------

def T(x, y, z):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


def Rx(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    m = np.eye(4)
    m[1, 1], m[1, 2], m[2, 1], m[2, 2] = c, -s, s, c
    return m


def Ry(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    m = np.eye(4)
    m[0, 0], m[0, 2], m[2, 0], m[2, 2] = c, s, -s, c
    return m


def Rz(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    m = np.eye(4)
    m[0, 0], m[0, 1], m[1, 0], m[1, 1] = c, -s, s, c
    return m


def chain(*ms):
    out = np.eye(4)
    for m in ms:
        out = out @ m
    return out


# ---------------------------------------------------------------------------
# Signed distance primitives (vectorised over (N,3) arrays of local points)
# ---------------------------------------------------------------------------

def sd_ellipsoid(p, r):
    r = np.asarray(r, dtype=np.float64)
    k0 = np.linalg.norm(p / r, axis=1)
    k1 = np.linalg.norm(p / (r * r), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def sd_capsule(p, a, b, r):
    a = np.asarray(a, dtype=np.float64)
    b = np.asarray(b, dtype=np.float64)
    pa = p - a
    ba = b - a
    h = np.clip((pa @ ba) / (ba @ ba), 0.0, 1.0)
    return np.linalg.norm(pa - h[:, None] * ba, axis=1) - (r if np.isscalar(r) else (r[0] + (r[1] - r[0]) * h))


def sd_roundbox(p, b, r):
    q = np.abs(p) - (np.asarray(b) - r)
    return (np.linalg.norm(np.maximum(q, 0.0), axis=1)
            + np.minimum(np.max(q, axis=1), 0.0) - r)


def sd_torus(p, R, r):
    q = np.stack([np.sqrt(p[:, 0] ** 2 + p[:, 2] ** 2) - R, p[:, 1]], axis=1)
    return np.linalg.norm(q, axis=1) - r


def sd_cyl_x(p, r, h):
    d0 = np.sqrt(p[:, 1] ** 2 + p[:, 2] ** 2) - r
    d1 = np.abs(p[:, 0]) - h
    return (np.minimum(np.maximum(d0, d1), 0.0)
            + np.sqrt(np.maximum(d0, 0) ** 2 + np.maximum(d1, 0) ** 2))


def noise3(p, f, seed=0.0):
    """Cheap smooth band-limited 3D noise in [-1,1] (sum of sine lattices)."""
    x, y, z = p[:, 0] * f + seed, p[:, 1] * f + seed * 1.7, p[:, 2] * f - seed
    n = (np.sin(x * 1.13 + np.sin(y * 0.71) * 1.3) * np.cos(y * 1.37 + z * 0.53)
         + np.sin(z * 1.21 + x * 0.61) * np.cos(x * 0.93 - y * 1.11)
         + 0.5 * np.sin(x * 2.3 + y * 1.9 + z * 2.1))
    return n / 2.5


class Prim:
    __slots__ = ("kind", "args", "mat", "bone", "noise", "nfreq", "sub", "pattern", "group", "inv")

    def __init__(self, kind, args, mat, bone, noise=0.0, nfreq=0.5, sub=None, pattern=None, group=None):
        self.kind = kind
        self.args = args
        self.mat = mat
        self.bone = bone
        self.noise = noise
        self.nfreq = nfreq
        self.sub = sub          # optional (kind, args) carved away from this primitive
        self.pattern = pattern  # optional tone-pattern name
        self.group = group or mat
        self.inv = None

    def local(self, p):
        inv = self.inv
        return p @ inv[:3, :3].T + inv[:3, 3]

    def dist_local(self, q):
        d = _eval(self.kind, self.args, q)
        if self.sub is not None:
            d = np.maximum(d, -_eval(self.sub[0], self.sub[1], q))
        if self.noise:
            d = d + self.noise * noise3(q, self.nfreq, seed=len(self.args) * 1.31)
        return d

    def dist(self, p):
        return self.dist_local(self.local(p))


def _eval(kind, a, q):
    if kind == "ell":
        return sd_ellipsoid(q - a[0], a[1])
    if kind == "cap":
        return sd_capsule(q, a[0], a[1], a[2])
    if kind == "box":
        return sd_roundbox(q - a[0], a[1], a[2])
    if kind == "tor":
        return sd_torus(q - a[0], a[1], a[2])
    if kind == "cylx":
        return sd_cyl_x(q - a[0], a[1], a[2])
    raise ValueError(kind)


# ---------------------------------------------------------------------------
# Pose definition
# ---------------------------------------------------------------------------

def default_pose():
    return dict(
        lean=0.0, twist=0.0, sway=0.0, head_pitch=0.0, head_yaw=0.0, head_roll=0.0,
        thigh_l=0.0, thigh_r=0.0, knee_l=4.0, knee_r=4.0, spread=3.0,
        arm_l=4.0, arm_r=4.0, elbow_l=10.0, elbow_r=10.0, abd_l=7.0, abd_r=7.0,
        pony_x=0.0, pony_z=0.0, scarf=0.0, lift=0.0, toe_l=0.0, toe_r=0.0,
    )


def anim_pose(anim: str, i: int, n: int):
    """Return a pose dict for frame i of n for the named animation."""
    p = default_pose()
    ph = 2.0 * math.pi * i / n
    s, c = math.sin(ph), math.cos(ph)
    if anim == "idle":
        p["lift"] = -0.55 + 0.55 * math.cos(ph)       # breathing bob (0..-1.1 px)
        p["arm_l"] = 4 + 2.5 * s
        p["arm_r"] = 4 - 2.5 * s
        p["elbow_l"] = p["elbow_r"] = 10 + 3 * (1 - c)
        p["pony_x"] = 5 * math.sin(ph - 0.8)
        p["pony_z"] = 3 * math.sin(ph * 1.0 + 0.6)
        p["scarf"] = 4 * math.sin(ph - 0.4)
        p["head_pitch"] = 1.5 * (1 - c)
        p["thigh_l"], p["thigh_r"] = -2.0, 3.0
    elif anim in ("walk", "run"):
        run = anim == "run"
        A = 38.0 if run else 24.0
        p["thigh_r"] = A * s
        p["thigh_l"] = -A * s
        kb = 62.0 if run else 34.0
        p["knee_r"] = 6 + kb * max(0.0, c) ** 1.2 + (8 if run else 2) * max(0.0, -s)
        p["knee_l"] = 6 + kb * max(0.0, -c) ** 1.2 + (8 if run else 2) * max(0.0, s)
        p["toe_r"] = (18 if run else 10) * max(0.0, -s) * max(0.0, -c)
        p["toe_l"] = (18 if run else 10) * max(0.0, s) * max(0.0, c)
        arm = 40.0 if run else 20.0
        p["arm_r"] = -arm * s + (6 if run else 2)
        p["arm_l"] = arm * s + (6 if run else 2)
        p["elbow_r"] = (70 if run else 14) + (12 if run else 10) * max(0.0, -s)
        p["elbow_l"] = (70 if run else 14) + (12 if run else 10) * max(0.0, s)
        p["abd_l"] = p["abd_r"] = 9.0 if run else 7.0
        p["twist"] = (9.0 if run else 5.0) * s
        p["lean"] = 11.0 if run else 3.0
        p["lift"] = (2.2 * abs(math.sin(ph))) if run else 0.0
        p["pony_x"] = (12 if run else 6) * math.sin(2 * ph - 1.0)
        p["pony_z"] = (-5 if run else -1) + (4 if run else 3) * math.sin(2 * ph - 0.5)
        p["scarf"] = (-14 if run else -5) + 6 * math.sin(2 * ph - 0.3)
        p["head_pitch"] = -4.0 if run else 0.0
    elif anim == "gather":
        # crouch, reach to the ground, pluck and pull up
        keys = [  # lean, crouch(thigh), knee, arm_r, elbow_r, arm_l, head
            (14, 22, 40, 30, 25, 18, 6),
            (30, 44, 82, 62, 10, 26, 12),
            (34, 50, 96, 74, 6, 30, 14),
            (30, 46, 88, 52, 40, 26, 10),
            (20, 32, 60, 26, 80, 20, 4),
            (10, 16, 30, 12, 40, 12, 0),
        ]
        k = keys[i % len(keys)]
        p["lean"], th, kn, p["arm_r"], p["elbow_r"], p["arm_l"], p["head_pitch"] = k
        p["thigh_l"] = p["thigh_r"] = th
        p["knee_l"] = p["knee_r"] = kn
        p["spread"] = 6.0
        p["elbow_l"] = 30.0
        p["pony_x"] = 4 * math.sin(ph)
        p["pony_z"] = k[0] * 0.3
        p["scarf"] = -k[0] * 0.25
        p["thigh_r"] += 8
        p["knee_r"] += 10
    elif anim == "interact":
        keys = [(10, 30, 2), (55, 18, 4), (78, 8, 5), (40, 24, 3)]
        k = keys[i % len(keys)]
        p["arm_r"], p["elbow_r"], p["lean"] = k
        p["abd_r"] = 4.0
        p["arm_l"] = 6.0
        p["pony_x"] = 3 * math.sin(ph)
        p["scarf"] = 2 * math.sin(ph)
        p["head_pitch"] = 3.0
    return p


# ---------------------------------------------------------------------------
# Rig + model construction
# ---------------------------------------------------------------------------
HIP_Y = 30.0
THIGH = 11.0
SHIN = 14.0


def leg_bones(pose, side, root):
    x = 4.7 * side
    sp = pose["spread"] * side
    th = pose["thigh_r"] if side < 0 else pose["thigh_l"]
    kn = pose["knee_r"] if side < 0 else pose["knee_l"]
    toe = pose["toe_r"] if side < 0 else pose["toe_l"]
    up = chain(root, T(x, 0, 0), Rz(sp), Rx(-th))
    lo = chain(up, T(0, -THIGH, 0), Rx(kn))
    foot = chain(lo, T(0, -SHIN, 0), Rx(th - kn - toe * 0.0), Rx(-toe))
    return up, lo, foot


def build_bones(pose):
    # pelvis placement: solve so the lowest sole point rests on the ground
    root0 = chain(T(0, HIP_Y, 0), Ry(pose["twist"] * 0.3))
    lows = []
    for side in (-1, 1):
        _, _, foot = leg_bones(pose, side, root0)
        for pt in ((0, -5.0, -2.6), (0, -5.0, 6.0)):
            w = foot @ np.array([*pt, 1.0])
            lows.append(w[1])
    dy = -min(lows) + pose["lift"]
    root = chain(T(0, HIP_Y + dy, 0), Ry(pose["twist"] * 0.3))
    bones = {"root": root}
    bones["leg_u_r"], bones["leg_l_r"], bones["foot_r"] = leg_bones(pose, -1, root)
    bones["leg_u_l"], bones["leg_l_l"], bones["foot_l"] = leg_bones(pose, 1, root)
    torso = chain(root, Rx(pose["lean"]), Ry(-pose["twist"]))
    bones["torso"] = torso
    head = chain(torso, T(0, 20.5, 0.4), Rx(pose["head_pitch"]), Ry(pose["head_yaw"] - pose["twist"] * 0.5),
                 Rz(pose["head_roll"]))
    bones["head"] = head
    p0 = chain(head, T(0.5, 17.0, -5.2), Rx(-pose["pony_z"] * 0.5), Rz(pose["pony_x"] * 0.5))
    p1 = chain(p0, T(0.3, 1.0, -6.0), Rx(-pose["pony_z"] * 0.8), Rz(pose["pony_x"] * 0.8))
    p2 = chain(p1, T(-0.2, -6.5, -3.0), Rx(-pose["pony_z"]), Rz(pose["pony_x"]))
    bones["pony0"], bones["pony1"], bones["pony2"] = p0, p1, p2
    bones["scarf_tail"] = chain(torso, T(-3.0, 16.0, 4.6), Rx(-pose["scarf"] * 0.6 - pose["lean"] * 0.7),
                                Rz(pose["scarf"] * 0.4))
    bones["scarf_back"] = chain(torso, T(-4.4, 17.5, -2.6), Rx(-pose["scarf"] - pose["lean"] * 0.5),
                                Rz(-8 + pose["scarf"] * 0.3))
    for side, nm in ((-1, "r"), (1, "l")):
        sw = pose["arm_" + nm]
        el = pose["elbow_" + nm]
        ab = pose["abd_" + nm]
        au = chain(torso, T(9.0 * side, 14.6, 0.0), Rz(ab * side), Rx(-sw))
        al = chain(au, T(0, -7.4, 0), Rx(-el))
        bones["arm_u_" + nm] = au
        bones["arm_l_" + nm] = al
    return bones


def build_model():
    """Primitive list in bone-local space. Coordinates are in pixels."""
    P = []
    add = P.append
    # ---- legs (pants + boots) ----
    for s in ("r", "l"):
        add(Prim("cap", ((0, 1.0, 0), (0, -THIGH, 0.2), (5.0, 4.8)), "pants", "leg_u_" + s, pattern="folds"))
        add(Prim("ell", ((0, -3.6, 0.3), (5.5, 6.2, 5.4)), "pants", "leg_l_" + s, pattern="folds", noise=0.25, nfreq=0.9))
        add(Prim("cap", ((0, -SHIN, 0), (0, -7.0, 0.1), 3.5), "boot", "leg_l_" + s, group="boot" + s))
        add(Prim("ell", ((0, -7.4, 0.1), (4.4, 1.8, 4.2)), "cuff", "leg_l_" + s, noise=0.25, nfreq=1.3))
        add(Prim("ell", ((0, -2.4, 1.6), (3.7, 2.8, 5.2)), "boot", "foot_" + s, group="boot" + s, pattern="laces"))
        add(Prim("box", ((0, -4.4, 1.7), (3.8, 0.9, 5.2), 0.8), "leather", "foot_" + s))
    # ---- hips / torso ----
    add(Prim("ell", ((0, 0.5, -0.2), (8.8, 6.0, 6.4)), "pants", "root", pattern="folds"))
    add(Prim("box", ((0, 9.0, 0.0), (7.4, 8.4, 4.9), 3.2), "shirt", "torso", pattern="shirt"))
    add(Prim("ell", ((0, 12.5, 0.7), (7.6, 4.6, 4.9)), "shirt", "torso", pattern="shirt"))
    add(Prim("ell", ((0, 2.2, 0.0), (8.3, 1.5, 5.6)), "strap", "torso", group="belt"))
    add(Prim("box", ((1.2, 2.2, 5.5), (1.5, 1.2, 0.5), 0.3), "buckle", "torso"))
    add(Prim("box", ((-3.4, -1.8, 5.4), (2.5, 2.7, 1.3), 0.7), "leather", "torso", group="pouch"))
    add(Prim("box", ((-3.4, -0.2, 5.9), (2.6, 1.3, 1.1), 0.5), "strap", "torso", group="pouch"))
    for sx in (-1, 1):  # backpack straps
        add(Prim("cap", ((4.3 * sx, 16.4, 4.2), (4.4 * sx, 4.0, 5.1), 1.15), "strap", "torso", group="strapf"))
        add(Prim("cap", ((4.3 * sx, 16.4, 4.2), (4.6 * sx, 16.6, -4.0), 1.15), "strap", "torso", group="strapf"))
    # neck + scarf
    add(Prim("cap", ((0, 15.0, 0.0), (0, 20.0, 0.6), 2.5), "skin", "torso"))
    add(Prim("tor", ((0, 17.8, 0.5), 4.4, 2.7), "scarf", "torso", noise=0.35, nfreq=0.8, pattern="scarf"))
    add(Prim("ell", ((1.2, 16.6, 4.4), (4.4, 3.0, 2.6)), "scarf", "torso", noise=0.35, nfreq=0.9, pattern="scarf"))
    add(Prim("cap", ((0, 0, 0), (-1.0, -8.5, 1.0), (2.4, 1.9)), "scarf", "scarf_tail", noise=0.25, nfreq=1.0, pattern="scarf"))
    add(Prim("cap", ((0, 0, 0), (-1.5, -11.0, -2.5), (2.4, 1.8)), "scarf", "scarf_back", noise=0.25, nfreq=1.0, pattern="scarf"))
    # ---- arms ----
    for s in ("r", "l"):
        add(Prim("cap", ((0, 0.5, 0), (0, -6.4, 0), (3.5, 3.1)), "shirt", "arm_u_" + s, pattern="shirt"))
        add(Prim("ell", ((0, -6.8, 0), (3.6, 1.7, 3.6)), "cuff", "arm_u_" + s, noise=0.2, nfreq=1.4))
        add(Prim("cap", ((0, 0, 0), (0, -4.6, 0.1), 2.2), "skin", "arm_l_" + s))
        add(Prim("cap", ((0, -3.6, 0.1), (0, -6.8, 0.2), (2.6, 2.5)), "glove", "arm_l_" + s))
        add(Prim("ell", ((0, -8.0, 0.4), (2.5, 2.1, 2.3)), "glove", "arm_l_" + s))
        add(Prim("ell", ((0, -9.6, 0.6), (2.1, 1.4, 2.0)), "skin", "arm_l_" + s))
    # ---- backpack ----
    add(Prim("box", ((0.4, 7.4, -9.4), (7.0, 7.6, 3.9), 2.2), "leather", "torso", group="bag"))
    add(Prim("box", ((0.4, 12.3, -9.1), (7.3, 3.0, 4.3), 1.4), "strap", "torso", group="flap"))
    add(Prim("cylx", ((0.4, 17.2, -9.8), 3.8, 8.2), "roll", "torso", pattern="roll"))
    for bx in (-4.6, 4.8):
        add(Prim("cylx", ((0.4 + bx, 17.2, -9.8), 4.15, 0.6), "leather", "torso", group="rollstrap"))
    add(Prim("box", ((8.9, 1.8, -9.4), (1.9, 2.7, 1.9), 0.5), "glass", "torso"))
    add(Prim("box", ((8.9, 4.9, -9.4), (2.3, 0.7, 2.3), 0.3), "metal", "torso", group="lantern"))
    add(Prim("box", ((8.9, -1.3, -9.4), (2.3, 0.7, 2.3), 0.3), "metal", "torso", group="lantern"))
    add(Prim("cap", ((8.9, 5.6, -9.4), (8.2, 7.6, -9.4), 0.55), "metal", "torso", group="lantern"))
    for a, b, r in (((-3, 15, -8.5), (-7.5, 23.0, -6.0), 1.35), ((-1.8, 15, -8.5), (-3.2, 24.0, -7.5), 1.3),
                    ((-4.0, 15, -8.5), (-9.2, 19.5, -8.0), 1.2)):
        add(Prim("cap", (a, b, r), "leaf", "torso", noise=0.3, nfreq=1.2))
    # ---- head ----
    add(Prim("ell", ((0, 8.4, 0.9), (9.1, 9.2, 8.5)), "skin", "head", group="face"))
    add(Prim("ell", ((0, 3.6, 2.6), (5.6, 4.4, 5.6)), "skin", "head", group="face"))
    for sx in (-1, 1):
        add(Prim("ell", ((8.5 * sx, 7.4, 0.2), (1.5, 2.3, 1.7)), "skin", "head", group="ear"))
    # hair cap with face window carved out
    add(Prim("ell", ((0, 10.6, -0.7), (10.5, 10.4, 10.0)), "hair", "head", noise=0.9, nfreq=0.55,
             sub=("ell", ((0, 4.4, 8.6), (8.0, 8.4, 7.2))), pattern="hair", group="hair"))
    add(Prim("ell", ((0, 6.5, -4.2), (9.8, 9.0, 6.8)), "hair", "head", noise=1.0, nfreq=0.6, pattern="hair", group="hair"))
    bangs = [(-6.4, -1.0, 9.6), (-3.4, -0.6, 10.4), (-0.4, 0.3, 9.8), (2.6, 0.6, 10.6), (5.4, 1.0, 9.4), (7.4, 1.4, 8.8)]
    for x, dx, tip in bangs:
        add(Prim("cap", ((x * 0.8, 16.0, 6.0), (x + dx, tip, 8.4 - abs(x) * 0.18), (2.6, 1.35)), "hair", "head",
                 noise=0.3, nfreq=0.9, pattern="hair", group="hair"))
    for sx in (-1, 1):
        add(Prim("cap", ((8.4 * sx, 12.5, 2.2), (9.2 * sx, 1.6, 2.4), (2.1, 1.2)), "hair", "head",
                 noise=0.5, nfreq=0.8, pattern="hair", group="hair"))
        add(Prim("cap", ((7.4 * sx, 12.0, 5.2), (8.0 * sx, 3.0, 6.8), (1.9, 1.1)), "hair", "head",
                 noise=0.4, nfreq=0.9, pattern="hair", group="hair"))
    # ponytail
    add(Prim("ell", ((0, 1.0, -1.6), (4.6, 4.4, 4.4)), "hair", "pony0", noise=0.9, nfreq=0.7, pattern="hair", group="hair"))
    add(Prim("ell", ((0, 0.6, 0.0), (6.0, 5.2, 5.0)), "hair", "pony1", noise=1.3, nfreq=0.55, pattern="hair", group="hair"))
    add(Prim("ell", ((-0.4, -3.4, -2.2), (5.6, 5.6, 5.0)), "hair", "pony1", noise=1.3, nfreq=0.6, pattern="hair", group="hair"))
    add(Prim("ell", ((0, 0.0, 0.0), (4.6, 5.4, 4.2)), "hair", "pony2", noise=1.2, nfreq=0.65, pattern="hair", group="hair"))
    add(Prim("cap", ((0, -2.0, 0.0), (0.8, -9.5, 2.2), (3.6, 1.2)), "hair", "pony2", noise=0.9, nfreq=0.75, pattern="hair", group="hair"))
    add(Prim("tor", ((0, 0.4, 0.0), 3.0, 1.15), "scarf", "pony0", group="ribbon"))
    add(Prim("ell", ((2.9, 1.8, 0.6), (2.4, 1.6, 1.2)), "scarf", "pony0", group="ribbon"))
    add(Prim("ell", ((-2.7, 1.6, 0.8), (2.3, 1.5, 1.2)), "scarf", "pony0", group="ribbon"))
    return P


MODEL = build_model()

# facial features in head space: (pos, normal)
EYES = [((3.7, 6.4, 8.3), "r"), ((-3.7, 6.4, 8.3), "l")]

# ---------------------------------------------------------------------------
# Renderer
# ---------------------------------------------------------------------------

def rotation_for_dir(d):
    ang = DIRECTIONS.index(d) * 45.0  # screen angle, y down, from east
    th = math.radians(ang)
    return math.degrees(math.atan2(math.cos(th), math.sin(th)))  # character yaw


def scene_eval(prims, p, want_id=False):
    best = np.full(p.shape[0], 1e9)
    bid = np.zeros(p.shape[0], dtype=np.int32) if want_id else None
    for k, pr in enumerate(prims):
        d = pr.dist(p)
        if want_id:
            m = d < best
            bid[m] = k
        best = np.minimum(best, d)
    return (best, bid) if want_id else best


def raymarch(prims, bones, yaw, W, H, ax, ay, elevation_deg, light_w=(-0.55, 0.72, 0.48), scale=1.0):
    """Orthographic SDF render. Returns (tone, mat, grp, depth) arrays of shape (H, W).
    scale = model units per output pixel (icons render big models small)."""
    for pr in prims:
        pr.inv = np.linalg.inv(bones[pr.bone])
    e = math.radians(elevation_deg)
    view = np.array([0.0, -math.sin(e), -math.cos(e)])
    up = np.array([0.0, math.cos(e), -math.sin(e)])
    right = np.array([1.0, 0.0, 0.0])
    jj, ii = np.mgrid[0:H, 0:W]
    sx = (ii + 0.5 - ax).ravel() * scale
    sy = (ay - (jj + 0.5)).ravel() * scale
    reach = 40.0 + 1.2 * max(W, H) * scale
    origin_w = sx[:, None] * right + sy[:, None] * up - view * reach
    ry = Ry(-yaw)[:3, :3]
    origin = origin_w @ ry.T
    vdir = ry @ view
    n = origin.shape[0]
    t = np.zeros(n)
    hit = np.zeros(n, dtype=bool)
    alive = np.ones(n, dtype=bool)
    tol = 0.04 * scale
    for _ in range(170):
        idx = np.nonzero(alive)[0]
        if idx.size == 0:
            break
        p = origin[idx] + t[idx, None] * vdir
        d = scene_eval(prims, p)
        h = d < tol
        hit[idx[h]] = True
        alive[idx[h]] = False
        t[idx[~h]] += np.maximum(d[~h] * 0.62, 0.03 * scale)
        alive &= ~(t > reach * 2.2)
    hidx = np.nonzero(hit)[0]
    depth = np.full(n, np.inf)
    matid = np.full(n, -1, dtype=np.int32)
    groupid = np.full(n, -1, dtype=np.int32)
    tone = np.zeros(n, dtype=np.int32)
    if hidx.size:
        P = origin[hidx] + t[hidx, None] * vdir
        _, pid = scene_eval(prims, P, want_id=True)
        eps = 0.35 * scale
        nrm = np.zeros_like(P)
        for a in range(3):
            o = np.zeros(3)
            o[a] = eps
            nrm[:, a] = scene_eval(prims, P + o) - scene_eval(prims, P - o)
        nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-6)
        lw = np.asarray(light_w, dtype=np.float64)
        lw = lw / np.linalg.norm(lw)
        light = ry @ lw
        diff = nrm @ light
        facing = -(nrm @ vdir)
        groups = sorted({pr.group for pr in prims})
        gidx = {g: i for i, g in enumerate(groups)}
        for k in np.unique(pid):
            pr = prims[k]
            sel = pid == k
            lp = pr.local(P[sel])
            dd = diff[sel]
            tn = np.where(dd < -0.12, 1, np.where(dd < 0.32, 2, np.where(dd < 0.78, 3, 4)))
            tn = np.where(facing[sel] < 0.18, np.maximum(tn - 1, 1), tn)
            tn = apply_pattern(pr, lp, tn, dd)
            if pr.mat in EMISSIVE:
                tn = np.where(lp[:, 1] > 0.8, 3, np.where(lp[:, 1] > -1.0, 2, 1)) + (dd > 0.4)
                tn = np.clip(tn, 1, 4)
            tone[hidx[sel]] = tn
            matid[hidx[sel]] = MAT_ID[pr.mat]
            groupid[hidx[sel]] = gidx[pr.group]
        depth[hidx] = t[hidx] / scale
    return (tone.reshape(H, W), matid.reshape(H, W), groupid.reshape(H, W), depth.reshape(H, W),
            (view, up, right))


def render_frame(args):
    anim, frame, nframes, direction = args
    pose = anim_pose(anim, frame, nframes)
    bones = build_bones(pose)
    yaw = rotation_for_dir(direction)
    tone, mat, grp, depth, (view, up, right) = raymarch(MODEL, bones, yaw, FRAME_W, FRAME_H, ANCHOR_X, ANCHOR_Y,
                                                        ELEVATION_DEG)
    img = compose(tone, mat, grp, depth)
    paint_face(img, bones, yaw, view, up, right, depth - 70.0 + 70.0, mat)
    return (anim, frame, direction, img)


def apply_pattern(pr, lp, tn, dd):
    pat = pr.pattern
    if pat == "hair":
        # strand clumps: lateral stripes in bone space, plus a crisp sheen band
        st = np.sin(lp[:, 0] * 1.35 + np.sin(lp[:, 1] * 0.45) * 1.8 + lp[:, 2] * 0.6)
        tn = np.where((st > 0.72) & (tn >= 2), tn - 1, tn)
        tn = np.where((st < -0.85) & (tn == 3) & (dd > 0.5), 4, tn)
    elif pat == "folds":
        f = np.sin(lp[:, 1] * 1.05 + lp[:, 0] * 0.35 + np.sin(lp[:, 2] * 0.7))
        tn = np.where((f > 0.82) & (tn >= 2), tn - 1, tn)
    elif pat == "shirt":
        f = np.sin(lp[:, 1] * 0.9 - lp[:, 0] * 0.55)
        tn = np.where((f > 0.9) & (tn >= 3), tn - 1, tn)
    elif pat == "scarf":
        f = np.sin(lp[:, 0] * 1.1 + lp[:, 1] * 1.2)
        tn = np.where((f > 0.8) & (tn >= 2), tn - 1, tn)
    elif pat == "roll":
        f = np.sin(np.arctan2(lp[:, 1], lp[:, 2]) * 3.0 + lp[:, 0] * 0.1)
        tn = np.where((f > 0.85) & (tn >= 2), tn - 1, tn)
    elif pat == "leaves":
        f = noise3(lp, 0.21, seed=3.0)
        g = noise3(lp, 0.5, seed=7.0)
        tn = np.where((f + 0.35 * g > 0.42) & (tn >= 2), tn - 1, tn)
        tn = np.where((f + 0.35 * g < -0.5) & (tn == 3), 4, tn)
    elif pat == "bark":
        f = np.sin(np.arctan2(lp[:, 0], lp[:, 2]) * 7.0 + lp[:, 1] * 0.12)
        tn = np.where((f > 0.6) & (tn >= 2), tn - 1, tn)
    elif pat == "stone":
        f = np.sin(lp[:, 0] * 0.8 + lp[:, 1] * 1.3) * np.sin(lp[:, 2] * 0.9 - lp[:, 1] * 0.6)
        tn = np.where((f > 0.62) & (tn >= 2), tn - 1, tn)
        tn = np.where((f < -0.75) & (tn == 3), 4, tn)
    elif pat == "grain":
        f = np.sin(lp[:, 1] * 2.2 + np.sin(lp[:, 0] * 0.3) * 1.5)
        tn = np.where((f > 0.8) & (tn >= 2), tn - 1, tn)
    elif pat == "laces":
        f = np.sin(lp[:, 2] * 2.2)
        tn = np.where((f > 0.75) & (lp[:, 1] > -1.2) & (np.abs(lp[:, 0]) < 1.8) & (tn >= 2), 4, tn)
    return np.clip(tn, 1, 4)


def compose(tone, mat, grp, depth):
    H, W = tone.shape
    opaque = mat >= 0
    # majority cleanup of lonely tone pixels inside the same material
    t2 = tone.copy()
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            if not opaque[y, x]:
                continue
            nb = [(y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)]
            same = [tone[a, b] for a, b in nb if mat[a, b] == mat[y, x]]
            if len(same) == 4 and all(v == same[0] for v in same) and same[0] != tone[y, x]:
                t2[y, x] = same[0]
    tone = t2
    img = np.zeros((H, W, 4), dtype=np.uint8)
    ys, xs = np.nonzero(opaque)
    img[ys, xs, :3] = RAMP_RGB[mat[ys, xs], tone[ys, xs]]
    img[ys, xs, 3] = 255
    out_rgb = np.array(hex_rgb(OUTLINE), dtype=np.uint8)
    pad = np.pad(opaque, 1, constant_values=False)
    edge = opaque & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    # interior contour: pixel is noticeably behind a neighbour of another group
    dpad = np.pad(depth, 1, constant_values=np.inf)
    gpad = np.pad(grp, 1, constant_values=-1)
    inner = np.zeros_like(opaque)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        nd = dpad[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx]
        ng = gpad[1 + dy:H + 1 + dy, 1 + dx:W + 1 + dx]
        inner |= opaque & (ng >= 0) & (ng != grp) & (nd < depth - 1.2)
        inner |= opaque & (ng >= 0) & (nd < depth - 3.5)
    ys, xs = np.nonzero(inner & ~edge)
    dark = RAMP_RGB[mat[ys, xs], 0]
    img[ys, xs, :3] = dark
    ys, xs = np.nonzero(edge)
    glass = mat[ys, xs] == MAT_ID["glass"]
    img[ys, xs, :3] = out_rgb
    img[ys[glass], xs[glass], :3] = RAMP_RGB[MAT_ID["metal"], 0]
    return img


def project(pw, yaw, view, up, right):
    """character-space point -> (px, py, depth)."""
    w = Ry(yaw)[:3, :3] @ pw
    sx = w @ right
    sy = w @ up
    px = sx + ANCHOR_X - 0.5
    py = ANCHOR_Y - sy - 0.5
    dep = (40.0 + 1.2 * max(FRAME_W, FRAME_H)) + (w @ view)
    return px, py, dep


def paint_face(img, bones, yaw, view, up, right, depth, mat):
    head = bones["head"]
    skin = MAT_ID["skin"]
    vdir_c = Ry(-yaw)[:3, :3] @ view
    def put(x, y, col):
        if 0 <= x < FRAME_W and 0 <= y < FRAME_H and img[y, x, 3] and mat[y, x] == skin:
            img[y, x, :3] = hex_rgb(col)
    face_c = head @ np.array([0, 6.0, 0.8, 1.0])
    for pos, side in EYES:
        pw = head @ np.array([*pos, 1.0])
        n = pw[:3] - face_c[:3]
        n /= np.linalg.norm(n)
        facing = -(n @ vdir_c)
        if facing < 0.22:
            continue
        px, py, dep = project(pw[:3], yaw, view, up, right)
        x, y = int(round(px)), int(round(py))
        if not (0 <= x < FRAME_W and 0 <= y < FRAME_H):
            continue
        if abs(depth[y, x] - dep) > 2.5:
            continue
        narrow = facing < 0.55
        # eye: lash row, iris rows, shine pixel
        cols = [x] if narrow else [x - 1, x]
        for cx in cols:
            put(cx, y - 2, EYE_DARK)
            put(cx, y - 1, EYE_DARK)
            put(cx, y, EYE_IRIS)
            put(cx, y + 1, EYE_LIGHT)
        if not narrow:
            # outer lash flick on the outer corner
            ox = x + 1 if (side == "r") == (math.cos(math.radians(yaw)) >= 0) else x - 2
            put(ox, y - 2, EYE_DARK)
            put(cols[0], y - 1, EYE_SHINE) if side == "l" else put(cols[-1], y - 1, EYE_SHINE)
        else:
            put(x, y - 1, EYE_SHINE)
        put(x + (1 if side == "r" else -1) * (0 if narrow else 1), y + 2, BLUSH)
    # mouth
    pm = head @ np.array([0.0, 2.4, 8.6, 1.0])
    n = pm[:3] - face_c[:3]
    n /= np.linalg.norm(n)
    if -(n @ vdir_c) > 0.3:
        px, py, dep = project(pm[:3], yaw, view, up, right)
        x, y = int(round(px)), int(round(py))
        if 0 <= x < FRAME_W and 0 <= y < FRAME_H and abs(depth[y, x] - dep) < 2.5:
            put(x, y, MOUTH)


# ---------------------------------------------------------------------------
# Sheet assembly
# ---------------------------------------------------------------------------
ANIMS = {
    # name: (frames, fps, loop)
    "idle": (4, 5, True),
    "walk": (8, 10, True),
    "run": (8, 14, True),
    "gather": (6, 10, False),
    "interact": (4, 9, False),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/characters/player")
    ap.add_argument("--preview", default=None, help="optional directory for upscaled previews")
    ap.add_argument("--only", default=None, help="render a single animation")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    jobs = []
    for anim, (nf, fps, loop) in ANIMS.items():
        if a.only and anim != a.only:
            continue
        for d in DIRECTIONS:
            for f in range(nf):
                jobs.append((anim, f, nf, d))
    with Pool(a.jobs) as pool:
        results = pool.map(render_frame, jobs, chunksize=2)
    frames = {}
    for anim, f, d, img in results:
        frames[(anim, f, d)] = img
    manifest = {
        "frame_width": FRAME_W, "frame_height": FRAME_H,
        "anchor": [ANCHOR_X, ANCHOR_Y], "pixels_per_meter": PIXELS_PER_METER,
        "sprite_elevation_deg": ELEVATION_DEG,
        "directions": DIRECTIONS, "animations": {},
        "generator": "tools/art/character_gen.py",
    }
    for anim, (nf, fps, loop) in ANIMS.items():
        if a.only and anim != a.only:
            continue
        sheet = np.zeros((FRAME_H * len(DIRECTIONS), FRAME_W * nf, 4), dtype=np.uint8)
        for r, d in enumerate(DIRECTIONS):
            for f in range(nf):
                sheet[r * FRAME_H:(r + 1) * FRAME_H, f * FRAME_W:(f + 1) * FRAME_W] = frames[(anim, f, d)]
        fn = f"player_{anim}.png"
        Image.fromarray(sheet, "RGBA").save(os.path.join(a.out, fn))
        manifest["animations"][anim] = {"sheet": fn, "frames": nf, "fps": fps, "loop": loop}
        if a.preview:
            os.makedirs(a.preview, exist_ok=True)
            big = Image.fromarray(sheet, "RGBA").resize((sheet.shape[1] * 3, sheet.shape[0] * 3), Image.NEAREST)
            bg = Image.new("RGBA", big.size, (92, 120, 78, 255))
            bg.alpha_composite(big)
            bg.save(os.path.join(a.preview, f"preview_{anim}.png"))
    if not a.only:
        # combined atlas: rows = animation-major x direction, columns = max frame count
        cols = max(v[0] for v in ANIMS.values())
        rows = len(ANIMS) * len(DIRECTIONS)
        atlas = np.zeros((rows * FRAME_H, cols * FRAME_W, 4), dtype=np.uint8)
        row = 0
        for anim, (nf, fps, loop) in ANIMS.items():
            manifest["animations"][anim]["atlas_row"] = row
            for d in DIRECTIONS:
                for f in range(nf):
                    atlas[row * FRAME_H:(row + 1) * FRAME_H, f * FRAME_W:(f + 1) * FRAME_W] = frames[(anim, f, d)]
                row += 1
        Image.fromarray(atlas, "RGBA").save(os.path.join(a.out, "player_atlas.png"))
        manifest["atlas"] = {"file": "player_atlas.png", "columns": cols, "rows": rows}
        with open(os.path.join(a.out, "player_animations.json"), "w") as fh:
            json.dump(manifest, fh, indent=2)
    print(f"rendered {len(jobs)} frames -> {a.out}")


if __name__ == "__main__":
    main()
