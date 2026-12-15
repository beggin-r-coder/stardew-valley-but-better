#!/usr/bin/env python3
"""
Procedural placeholder audio for Phase 1 (original, no external samples).

Every sound is synthesised from noise/oscillators so it is 100% original and
license-free. They are *temporary* assets: replace any file in assets/audio/
with a final recording of the same name (or edit data/audio/sound_bank.tres).

Usage: python3 tools/audio/audio_gen.py
"""
from __future__ import annotations

import math
import os
import wave

import numpy as np

SR = 22050
RNG = np.random.default_rng(7)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio")


def write(name, sig, sub="sfx"):
    sig = np.asarray(sig, dtype=np.float64)
    peak = np.max(np.abs(sig)) or 1.0
    sig = sig / peak * 0.85
    path = os.path.join(OUT, sub, name + ".wav")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((sig * 32767).astype("<i2").tobytes())


def t(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return RNG.uniform(-1, 1, int(SR * dur))


def lowpass(x, a):
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def onepole_lp(x, cutoff):
    a = 1 - math.exp(-2 * math.pi * cutoff / SR)
    return lowpass(x, a)


def highpass(x, cutoff):
    return x - onepole_lp(x, cutoff)


def env(n, attack=0.005, decay=0.1):
    tt = np.arange(n) / SR
    e = np.minimum(tt / max(attack, 1e-4), 1.0) * np.exp(-np.maximum(tt - attack, 0) / decay)
    return e


def footstep(seed):
    global RNG
    RNG = np.random.default_rng(seed)
    x = onepole_lp(noise(0.12), 900 + seed * 120) * env(int(SR * 0.12), 0.004, 0.03)
    x += highpass(noise(0.12), 3000) * env(int(SR * 0.12), 0.002, 0.012) * 0.25
    return x


def footstep_dirt(seed):
    """Packed earth / gravel: duller thud plus a short gritty crunch tail."""
    global RNG
    RNG = np.random.default_rng(seed + 40)
    d = 0.16
    n = int(SR * d)
    x = onepole_lp(noise(d), 600 + seed * 70) * env(n, 0.003, 0.025) * 1.1
    grit = highpass(noise(d), 2400) * env(n, 0.004, 0.05)
    grit *= (RNG.random(n) < 0.18) * 1.0 + 0.25   # crackly grains
    return x + grit * 0.35


def splash(seed):
    """Shallow-water step: bubbly low slosh + bright droplets."""
    global RNG
    RNG = np.random.default_rng(seed + 70)
    d = 0.42
    tt = t(d)
    n = len(tt)
    slosh = onepole_lp(noise(d), 1100) * env(n, 0.012, 0.11)
    bub = np.zeros(n)
    for _ in range(6):
        st = int(RNG.uniform(0.0, 0.22) * SR)
        f0 = RNG.uniform(500, 1300)
        L = int(SR * 0.05)
        if st + L < n:
            k = np.arange(L) / SR
            bub[st:st + L] += np.sin(2 * np.pi * f0 * k * (1 + k * 14)) * np.exp(-k / 0.014) * RNG.uniform(0.2, 0.45)
    spray = highpass(noise(d), 3500) * env(n, 0.002, 0.06) * 0.35
    return slosh * 0.9 + bub + spray


def chop(seed):
    global RNG
    RNG = np.random.default_rng(seed)
    d = 0.35
    tt = t(d)
    body = np.sin(2 * np.pi * (140 + seed * 8) * tt * (1 - tt * 0.6)) * env(len(tt), 0.002, 0.08)
    knock = onepole_lp(noise(d), 1800) * env(len(tt), 0.001, 0.025) * 1.4
    return body + knock


def stone_hit(seed):
    global RNG
    RNG = np.random.default_rng(seed)
    d = 0.4
    tt = t(d)
    ping = sum(np.sin(2 * np.pi * f * tt) * a for f, a in ((1180 + seed * 40, 0.5), (2390, 0.3), (3720, 0.2)))
    ping *= env(len(tt), 0.001, 0.07)
    click = highpass(noise(d), 1500) * env(len(tt), 0.0005, 0.015)
    return ping * 0.7 + click


def rustle(seed, dur=0.3):
    global RNG
    RNG = np.random.default_rng(seed)
    n = noise(dur)
    am = 0.5 + 0.5 * np.abs(np.sin(2 * np.pi * 23 * t(dur) + RNG.uniform(0, 6)))
    return highpass(n, 2200) * am * env(len(n), 0.03, 0.09)


def chime(freqs, dur=0.5, gap=0.07, decay=0.25):
    out = np.zeros(int(SR * (dur + gap * len(freqs))))
    for i, f in enumerate(freqs):
        tt = t(dur)
        s = (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(4 * np.pi * f * tt)) * env(len(tt), 0.004, decay)
        o = int(SR * gap * i)
        out[o:o + len(s)] += s
    return out


def ui_click():
    tt = t(0.05)
    return np.sin(2 * np.pi * 1900 * tt) * env(len(tt), 0.001, 0.012)


def whoosh(rev=False):
    n = noise(0.22)
    e = np.sin(np.linspace(0, np.pi, len(n))) ** 2
    s = onepole_lp(n, 1400) * e
    return s[::-1] if rev else s


def buzz():
    tt = t(0.22)
    s = np.sign(np.sin(2 * np.pi * 110 * tt)) * 0.4 * env(len(tt), 0.005, 0.08)
    return onepole_lp(s, 900)


def loop_crossfade(sig, fade):
    n = int(SR * fade)
    head = sig[:n]
    tail = sig[-n:]
    w = np.linspace(0, 1, n)
    out = sig[n:].copy()
    out[-n:] = tail * (1 - w) + head * w
    return out


def campfire_loop(d=5.0):
    global RNG
    RNG = np.random.default_rng(3)
    base = onepole_lp(noise(d + 0.5), 500) * 0.6
    pops = np.zeros_like(base)
    for _ in range(int(d * 14)):
        i = RNG.integers(0, len(pops) - 400)
        L = RNG.integers(60, 360)
        pops[i:i + L] += highpass(RNG.uniform(-1, 1, L), 1800) * env(L, 0.0005, L / SR / 4) * RNG.uniform(0.3, 1.2)
    return loop_crossfade(base + pops, 0.5)


def river_loop(d=7.0):
    global RNG
    RNG = np.random.default_rng(4)
    n = noise(d + 1)
    s = onepole_lp(n, 1100) - onepole_lp(n, 250)
    tt = t(d + 1)
    s *= 0.7 + 0.3 * np.sin(2 * np.pi * 0.31 * tt) * np.sin(2 * np.pi * 0.17 * tt + 1)
    bub = np.zeros_like(s)
    for _ in range(int(d * 6)):
        i = RNG.integers(0, len(bub) - 2000)
        f = RNG.uniform(500, 1100)
        L = 1600
        tb = np.arange(L) / SR
        bub[i:i + L] += np.sin(2 * np.pi * f * tb * (1 + tb * 4)) * env(L, 0.002, 0.02) * 0.15
    return loop_crossfade(s + bub, 1.0)


def forest_loop(d=14.0):
    global RNG
    RNG = np.random.default_rng(5)
    n = noise(d + 1)
    wind = onepole_lp(n, 300) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.08 * t(d + 1)))
    birds = np.zeros_like(wind)
    for _ in range(9):
        i = RNG.integers(0, len(birds) - SR)
        f0 = RNG.uniform(2400, 3600)
        for k in range(RNG.integers(2, 5)):
            L = int(SR * 0.09)
            tb = np.arange(L) / SR
            sweep = np.sin(2 * np.pi * (f0 + 2200 * tb * RNG.choice([-1, 1]) * 6) * tb)
            o = i + k * int(SR * 0.13)
            if o + L < len(birds):
                birds[o:o + L] += sweep * np.sin(np.linspace(0, np.pi, L)) * 0.12
    return loop_crossfade(wind * 0.8 + birds, 1.0)


def music_loop():
    """Gentle original pentatonic theme: pad + plucked lead, 28 s loop."""
    bpm = 72
    beat = 60 / bpm
    bars = 8
    d = bars * 4 * beat
    out = np.zeros(int(SR * d) + SR)
    tt_all = np.arange(len(out)) / SR
    chords = [(220.0, 277.18, 329.63), (196.0, 246.94, 293.66), (174.61, 220.0, 261.63), (196.0, 246.94, 329.63)]
    for b in range(bars):
        f = chords[b % 4]
        s0 = int(SR * b * 4 * beat)
        L = int(SR * 4 * beat * 1.2)
        tt = np.arange(L) / SR
        pad = sum(np.sin(2 * np.pi * fr * tt) + 0.2 * np.sin(2 * np.pi * fr * 2.003 * tt) for fr in f)
        e = np.minimum(tt / 0.8, 1) * np.minimum((L / SR - tt) / 0.8, 1)
        seg = out[s0:s0 + L]
        seg += (pad * e * 0.12)[:len(seg)]
    scale = [440.0, 493.88, 554.37, 659.25, 739.99, 880.0]
    rng = np.random.default_rng(11)
    melody = [0, 2, 3, 2, 4, 3, 2, 1, 0, 1, 2, 4, 5, 4, 3, 2]
    for i in range(bars * 4):
        if rng.random() < 0.18:
            continue
        note = scale[melody[i % len(melody)]]
        s0 = int(SR * i * beat)
        L = int(SR * 1.6)
        tt = np.arange(L) / SR
        pl = (np.sin(2 * np.pi * note * tt) + 0.35 * np.sin(4 * np.pi * note * tt)) * np.exp(-tt * 3.2)
        seg = out[s0:s0 + L]
        seg += (pl * 0.2)[:len(seg)]
    # soft echo
    dl = int(SR * beat * 0.75)
    out[dl:] += out[:-dl] * 0.25
    out = out[:int(SR * d) + int(SR * 0.6)]
    return loop_crossfade(onepole_lp(out, 4200), 0.6)


# ---------------------------------------------------------------- Phase 2: combat + world
def swing(seed, heavy=False):
    """Blade swish: band-limited noise sweeping upward, heavier = longer and lower."""
    global RNG
    RNG = np.random.default_rng(100 + seed)
    d = 0.32 if heavy else 0.2
    n = noise(d)
    k = np.linspace(0, 1, len(n))
    e = np.sin(np.pi * np.minimum(k * 1.25, 1.0)) ** 1.6
    lo = onepole_lp(n, 900 if heavy else 1500)
    hi = highpass(onepole_lp(n, 5200), 1600) * k
    return (lo * 0.7 + hi * 0.6) * e


def impact(seed, flesh=True):
    """Hit on a creature: soft thump + short wet/tonal crack."""
    global RNG
    RNG = np.random.default_rng(200 + seed)
    d = 0.28
    tt = t(d)
    thump = np.sin(2 * np.pi * (95 + seed * 9) * tt * (1 - tt)) * env(len(tt), 0.001, 0.06)
    crack = onepole_lp(noise(d), 2600 if flesh else 4200) * env(len(tt), 0.0005, 0.02) * 1.6
    return thump + crack


def enemy_attack(seed):
    """Creature lunge: growly low burr with a short breath."""
    global RNG
    RNG = np.random.default_rng(300 + seed)
    d = 0.42
    tt = t(d)
    f = 70 + 30 * np.sin(2 * np.pi * 9 * tt)
    burr = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.4
    breath = onepole_lp(noise(d), 1200) * 0.6
    return onepole_lp(burr + breath, 1600) * env(len(tt), 0.04, 0.18)


def slime_squish(seed):
    global RNG
    RNG = np.random.default_rng(350 + seed)
    d = 0.3
    tt = t(d)
    blob = np.sin(2 * np.pi * (220 - 300 * tt) * tt) * env(len(tt), 0.005, 0.09)
    return blob + onepole_lp(noise(d), 900) * env(len(tt), 0.002, 0.05) * 0.6


def defeat():
    """Enemy defeated: falling tone + airy puff."""
    d = 0.7
    tt = t(d)
    tone = np.sin(2 * np.pi * (520 * np.exp(-tt * 3.2)) * tt) * env(len(tt), 0.005, 0.25)
    puff = onepole_lp(noise(d), 2000) * env(len(tt), 0.05, 0.2) * 0.5
    return tone + puff


def dodge():
    n = noise(0.26)
    e = np.sin(np.linspace(0, np.pi, len(n))) ** 3
    return (onepole_lp(n, 700) * 0.9 + highpass(n, 3000) * 0.15) * e


def footstep_stone(seed):
    global RNG
    RNG = np.random.default_rng(400 + seed)
    d = 0.12
    tt = t(d)
    tap = highpass(noise(d), 1800) * env(len(tt), 0.0005, 0.012)
    body = np.sin(2 * np.pi * (330 + seed * 20) * tt) * env(len(tt), 0.001, 0.02) * 0.4
    return tap + body


def item_drop():
    d = 0.25
    tt = t(d)
    return np.sin(2 * np.pi * 330 * tt * (1 + tt)) * env(len(tt), 0.001, 0.04) + \
        onepole_lp(noise(d), 1500) * env(len(tt), 0.001, 0.02) * 0.5


def player_hurt():
    d = 0.3
    tt = t(d)
    return onepole_lp(np.sign(np.sin(2 * np.pi * (180 - 160 * tt) * tt)), 1400) * env(len(tt), 0.002, 0.08) * 0.6 + \
        onepole_lp(noise(d), 2400) * env(len(tt), 0.001, 0.03)


def main_phase2():
    for i in range(3):
        write(f"swing_{i + 1}", swing(i))
        write(f"impact_{i + 1}", impact(i))
        write(f"footstep_stone_{i + 1}", footstep_stone(i))
    write("swing_heavy", swing(9, True))
    write("enemy_attack_1", enemy_attack(1))
    write("enemy_attack_2", enemy_attack(2))
    write("slime_1", slime_squish(1))
    write("slime_2", slime_squish(2))
    write("defeat", defeat())
    write("dodge", dodge())
    write("item_drop", item_drop())
    write("player_hurt", player_hurt())
    write("level_up", chime([523.25, 659.25, 783.99, 1046.5, 1318.5], 0.7, 0.09, 0.35))
    write("discovery", chime([392.0, 587.33, 783.99, 1174.66], 1.1, 0.16, 0.5))
    write("rest", chime([349.23, 440.0, 523.25], 1.2, 0.22, 0.6))


def main():
    for i in range(4):
        write(f"footstep_grass_{i + 1}", footstep(i + 1))
    for i in range(3):
        write(f"chop_wood_{i + 1}", chop(i + 1))
        write(f"stone_hit_{i + 1}", stone_hit(i + 1))
        write(f"rustle_{i + 1}", rustle(i + 10))
    write("pickup", chime([784.0, 1174.66], 0.35, 0.06, 0.12))
    write("craft_complete", chime([523.25, 659.25, 783.99, 1046.5], 0.6, 0.08, 0.25))
    write("ui_click", ui_click(), "ui")
    write("ui_open", whoosh(False), "ui")
    write("ui_close", whoosh(True), "ui")
    write("ui_error", buzz(), "ui")
    write("campfire_loop", campfire_loop(), "ambience")
    write("river_loop", river_loop(), "ambience")
    write("forest_loop", forest_loop(), "ambience")
    write("verdant_theme", music_loop(), "music")
    # appended last so the RNG stream (and output) of the earlier sounds is unchanged
    for i in range(4):
        write(f"footstep_dirt_{i + 1}", footstep_dirt(i + 1))
    for i in range(3):
        write(f"splash_{i + 1}", splash(i + 1))
    print("audio written to", os.path.abspath(OUT))


if __name__ == "__main__":
    import sys
    if "--phase2" in sys.argv:
        main_phase2()  # only the Phase 2 sounds (Phase 1 files stay byte-identical)
    else:
        main()
        main_phase2()
