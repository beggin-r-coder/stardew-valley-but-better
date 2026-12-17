"""Render the clearing's tactile sounds with no external samples."""
import numpy as np
from audio_gen import SR, write

rng = np.random.default_rng(492)


def felt(t, hz):
    # Felt mallet, a soft double strike and a quiet glass overtone.
    t = np.maximum(t, 0)
    phase = np.pi * 2 * hz * t
    return (1 - np.exp(-260*t)) * (
        np.sin(phase) * np.exp(-6*t)
        + .23 * np.sin(phase * 2.01) * np.exp(-12*t)
        + .08 * np.sin(phase * 3.99) * np.exp(-18*t)
        + .14 * np.sin(phase * 1.003) * np.exp(-4*t))


def brush(t, width):
    noise = rng.normal(size=len(t))
    return np.convolve(noise, np.hanning(width), mode='same') / np.sqrt(width)


def render():
    t = np.arange(SR*2) / SR
    write('dew', (felt(t, 392) + .21 * felt(t-.082, 784))[:SR] * np.minimum(1, (1-t[:SR])*35))
    blossom = sum(felt(t-delay, hz) for delay, hz in [(0,392), (.106,494), (.22,587), (.39,784)])
    write('petals', blossom * np.minimum(1, (2-t)*20))
    for i in range(4):
        t = np.arange(int(SR*.32)) / SR
        soft = brush(t, 116) * (1-np.exp(-135*t)) * np.exp(-23*t)
        # Short, staggered leaf contacts around a muted low footfall.
        for delay in rng.uniform(.004, .11, 6):
            x = np.maximum(0, t-delay)
            soft += .23 * brush(t, 16) * (1-np.exp(-360*x)) * np.exp(-60*x)
        write('meadow_step_'+str(i+1), soft * np.minimum(1, (.32-t)*35))


if __name__ == '__main__':
    render()
