"""Soft feedback sounds for movement and gathering, synthesised here (no samples).

chime   - a short felt-mallet bell; played in rising pentatonic steps for
          consecutive pickups (Sound.chain_pitch).
land    - a muted footfall for landings.
swish   - an airy brush of cloth for sprint starts and sharp turns.
fell    - a deep wooden settle when a strike node finally gives way.
"""
import numpy as np
from audio_gen import SR, write

rng = np.random.default_rng(1207)


def bell(t, hz):
    t = np.maximum(t, 0)
    ph = 2 * np.pi * hz * t
    return (1 - np.exp(-420 * t)) * (
        np.sin(ph) * np.exp(-9 * t)
        + .32 * np.sin(ph * 2.0) * np.exp(-14 * t)
        + .1 * np.sin(ph * 3.01) * np.exp(-22 * t)
        + .05 * np.sin(ph * 5.43) * np.exp(-30 * t))


def noise_band(n, width):
    x = rng.normal(size=n)
    return np.convolve(x, np.hanning(width), mode='same') / np.sqrt(width)


def fade(sig, ms=12):
    k = int(SR * ms / 1000)
    sig[-k:] *= np.linspace(1, 0, k)
    return sig


def render():
    t = np.arange(int(SR * .5)) / SR
    write('chime', fade(.55 * bell(t, 659.25) + .12 * bell(t - .012, 1318.5)))

    t = np.arange(int(SR * .26)) / SR
    thump = np.sin(2 * np.pi * (70 + 40 * np.exp(-30 * t)) * t) * np.exp(-26 * t)
    leaves = noise_band(len(t), 40) * (1 - np.exp(-200 * t)) * np.exp(-30 * t)
    write('land', fade(.6 * thump + .5 * leaves))

    t = np.arange(int(SR * .3)) / SR
    env = np.sin(np.pi * np.minimum(t / .3, 1)) ** 2
    # A sweep from broad to fine grain reads as air moving past.
    air = noise_band(len(t), 30) * (1 - t / .3) + noise_band(len(t), 8) * (t / .3)
    write('swish', fade(.42 * air * env))

    t = np.arange(int(SR * .7)) / SR
    knock = np.sin(2 * np.pi * (95 + 60 * np.exp(-14 * t)) * t) * np.exp(-7 * t)
    creak = noise_band(len(t), 90) * np.exp(-5 * t) * .5
    write('fell', fade(.65 * knock + .35 * creak + .18 * bell(t - .03, 196)))


if __name__ == '__main__':
    render()
