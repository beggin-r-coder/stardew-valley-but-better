#!/usr/bin/env python3
"""Procedural textures for Willowbrook (Phase 4). No external assets.

Writes 96x96 tileable pixel-art textures into assets/textures/structures/:
  cobble.png        rounded cobblestones with mortar gaps (streets, plaza)
  awning_green.png  green/cream stripes (General Store)
  awning_red.png    red/cream stripes (Tavern, market stall)
  notice.png        pinned paper notes on a cork board
  banner_guild.png  blue guild banner with a gold sword crest
Palette ramps follow tools/art/character_gen.py so the village matches the forest.
"""
import os
import random

import numpy as np
from PIL import Image

OUT = "assets/textures/structures"
S = 96


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32)


def ramp(hs):
    return [hexc(h) for h in hs]


STONE = ramp(["#3c3a40", "#56545a", "#706c6c", "#8c8682", "#a8a098"])
MORTAR = hexc("#2c2826")
MOSS = hexc("#4e6a2e")


def cobble():
    rng = random.Random(7)
    img = np.zeros((S, S, 3), np.float32)
    # jittered grid of stone centres (tileable via wrap distance)
    pts = []
    for gy in range(6):
        for gx in range(6):
            pts.append(((gx + 0.5 + rng.uniform(-0.28, 0.28)) * 16, (gy + 0.5 + rng.uniform(-0.28, 0.28)) * 16,
                        rng.randint(1, 3), rng.random()))
    for y in range(S):
        for x in range(S):
            best, second, bi = 1e9, 1e9, 0
            for i, (px, py, _t, _r) in enumerate(pts):
                dx = min(abs(x - px), S - abs(x - px))
                dy = min(abs(y - py), S - abs(y - py))
                d = (dx * dx + dy * dy) ** 0.5
                if d < best:
                    second, best, bi = best, d, i
                elif d < second:
                    second = d
            edge = second - best
            px, py, tone, r = pts[bi]
            if edge < 1.6:
                c = MORTAR
                if r > 0.82:
                    c = MOSS * 0.8 + MORTAR * 0.2
            else:
                # lit from the upper left: lighter on the top-left rim, darker bottom-right
                dx = ((x - px + S / 2) % S) - S / 2
                dy = ((y - py + S / 2) % S) - S / 2
                shade = -(dx + dy) / 14.0
                t = int(np.clip(round(tone + shade), 0, 4))
                if edge < 2.6:
                    t = max(t - 1, 0)
                c = STONE[t]
            img[y, x] = c
    return img


def stripes(a, b):
    img = np.zeros((S, S, 3), np.float32)
    A, B = ramp(a), ramp(b)
    for y in range(S):
        for x in range(S):
            band = (x // 12) % 2
            r = A if band == 0 else B
            t = 3
            if x % 12 in (0, 11):
                t = 2
            if y % 48 > 42:
                t = 1   # scalloped edge shading
            img[y, x] = r[t]
    return img


def notice():
    rng = random.Random(3)
    cork = ramp(["#5a3a22", "#7a5230", "#9c6c3e", "#b8884f", "#d4a86a"])
    paper = ramp(["#8a7a5c", "#b8a47c", "#d8c8a0", "#ece0c0", "#faf2dc"])
    img = np.zeros((S, S, 3), np.float32)
    for y in range(S):
        for x in range(S):
            img[y, x] = cork[2 + (rng.random() < 0.25) - (rng.random() < 0.2)]
    for (x0, y0, w, h) in [(6, 8, 26, 30), (38, 6, 24, 22), (66, 12, 24, 32), (10, 50, 30, 24), (46, 40, 22, 34), (72, 54, 18, 26)]:
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                t = 3 if (x - x0) > 1 and (y - y0) > 1 else 2
                img[y % S, x % S] = paper[t]
        for ly in range(y0 + 6, y0 + h - 3, 4):
            for x in range(x0 + 3, x0 + w - 3):
                if rng.random() < 0.8:
                    img[ly % S, x % S] = paper[1]
        img[(y0 + 2) % S, (x0 + w // 2) % S] = hexc("#c83c2c")
    return img


def banner():
    blue = ramp(["#141c34", "#22305a", "#344a80", "#4a68a2", "#6c8ec0"])
    gold = ramp(["#4a3014", "#8a6420", "#c8962c", "#e8bc42", "#fae07a"])
    img = np.zeros((S, S, 3), np.float32)
    for y in range(S):
        for x in range(S):
            t = 2 + (1 if x < 10 else 0) - (1 if x > 86 else 0)
            img[y, x] = blue[t]
            if x in (4, 5, 90, 91):
                img[y, x] = gold[2]
    # crest: a sword over a shield outline
    for y in range(20, 76):
        for x in range(30, 66):
            dx, dy = x - 48, y - 40
            if abs(dx) < 16 and dy < 22 and (dy < 6 or abs(dx) < 16 - (dy - 6) * 0.9):
                edge = abs(dx) > 13 or dy < -17
                img[y, x] = gold[3] if edge else blue[1]
    for y in range(18, 80):
        img[y, 47:49] = gold[4] if y < 64 else gold[2]
    img[62:65, 40:57] = gold[3]
    return img


def save(name, img):
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").save(os.path.join(OUT, name))
    print("wrote", name)


def main():
    os.makedirs(OUT, exist_ok=True)
    save("cobble.png", cobble())
    save("awning_green.png", stripes(["#14261a", "#244630", "#346a44", "#4c8a58", "#6caa70"],
                                     ["#6a5a44", "#a89474", "#cab494", "#e2ceac", "#f4e4c6"]))
    save("awning_red.png", stripes(["#340e10", "#5e1a1a", "#8a2a26", "#b04236", "#cc6650"],
                                   ["#6a5a44", "#a89474", "#cab494", "#e2ceac", "#f4e4c6"]))
    save("notice.png", notice())
    save("banner_guild.png", banner())


if __name__ == "__main__":
    main()
