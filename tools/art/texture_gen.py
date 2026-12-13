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


def tex_grass(S=128, seed=1, base="grass"):
    r = ramp(base)
    f = fbm(S, seed)
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(f, r[1:4], [0.42, 0.6])
    strokes(img, r, 260, (2, 4), seed + 1, tones=(2, 3, 4))
    flowers = [np.array(cg.hex_rgb(c)) for c in ("#eeeaf0", "#f6d85a", "#d2a4dc")]
    speckles(img, flowers, 10, seed + 2)
    return img


def tex_forest(S=128, seed=2):
    r = ramp("foliage_b")
    d = ramp("bark")
    f = fbm(S, seed)
    g = fbm(S, seed + 5, ((8, 0.6), (16, 0.4)))
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(f, r[0:3], [0.4, 0.58])
    litter = g > 0.62
    img[litter, :3] = quantise(g[litter], d[1:4], [0.68, 0.74])
    strokes(img, r, 160, (2, 3), seed + 1, tones=(2, 3))
    speckles(img, [ramp("foliage_c")[3], ramp("foliage_c")[2], ramp("wood")[3]], 40, seed + 3, size=2)
    return img


def tex_dirt(S=128, seed=3):
    r = ramp("wood")
    f = fbm(S, seed)
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(f, np.array([r[1], r[2], r[3], ramp("woodcut")[1]]), [0.35, 0.52, 0.7])
    pebbles(img, 26, seed + 1)
    speckles(img, [r[0], r[1]], 120, seed + 2)
    return img


def tex_sand(S=128, seed=4):
    r = ramp("woodcut")
    f = fbm(S, seed)
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(f, r[1:4], [0.4, 0.62])
    pebbles(img, 34, seed + 1)
    speckles(img, [r[0], r[4]], 120, seed + 2)
    return img


def tex_rock(S=128, seed=5):
    r = ramp("stone")
    f = fbm(S, seed, ((4, 0.4), (8, 0.35), (32, 0.25)))
    y = np.mgrid[0:S, 0:S][0]
    strata = np.sin(y / S * 2 * math.pi * 6 + f * 5.0)
    field = f * 0.6 + (strata * 0.5 + 0.5) * 0.4
    img = np.zeros((S, S, 4), dtype=np.uint8)
    img[:, :, 3] = 255
    img[:, :, :3] = quantise(field, r[1:5], [0.38, 0.52, 0.66])
    crack = np.abs(np.sin(y / S * 2 * math.pi * 6 + f * 5.0)) < 0.06
    img[crack, :3] = r[0]
    moss = fbm(S, seed + 9) > 0.66
    img[moss & (strata > 0.2), :3] = ramp("moss")[2]
    return img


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
    leaf = blank()
    for (y, x) in ((2, 4), (3, 3), (3, 4), (3, 5), (4, 2), (4, 3), (4, 4), (4, 5), (5, 3), (5, 4), (6, 2)):
        leaf[y, x] = W
    leaf[3, 5] = leaf[4, 5] = np.array([200, 200, 200, 255])
    glow = blank()
    glow[2:6, 3:5] = W
    glow[3:5, 2:6] = W
    glow[1, 3:5] = glow[6, 3:5] = glow[3:5, 1] = glow[3:5, 6] = np.array([255, 255, 255, 110])
    chip = blank()
    chip[3:6, 2:6] = W
    chip[5, 2:6] = np.array([170, 170, 170, 255])
    for name, img in (("dust", dust), ("leaf", leaf), ("glow", glow), ("chip", chip)):
        save(img, os.path.join(out_dir, f"particle_{name}.png"))


def main():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    T = lambda *p: os.path.join(root, "assets", "textures", *p)  # noqa: E731
    U = lambda *p: os.path.join(root, "assets", "ui", "skin", *p)  # noqa: E731
    save(tex_grass(), T("terrain", "grass.png"))
    save(tex_grass(seed=11, base="foliage"), T("terrain", "grass_lush.png"))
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
    for g in ("hand", "bag", "run", "pause", "craft"):
        save(glyph(g), U(f"glyph_{g}.png"))
    particle_textures(os.path.join(root, "assets", "particles"))
    print("textures + ui skin written")


if __name__ == "__main__":
    main()
