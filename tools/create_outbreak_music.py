#!/usr/bin/env python3
"""The Outbreak mode's own music, made from nothing but sine waves and noise.

  python3 tools/create_outbreak_music.py [OUTPUT_DIR]

Writes calm.ogg (plays now and then), tense.ogg and chase.ogg (both loop)
into sound/music/outbreak. Needs numpy and ffmpeg.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
RATE = 32000


def pitch(steps):
    """Steps are half tones from A at 220 Hz."""
    return 220 * 2 ** (steps / 12)


def tone(freq, seconds, partials=((1, 1), (2, 0.3), (3, 0.12)), wobble=0.0):
    t = np.arange(int(seconds * RATE)) / RATE
    bend = wobble * np.sin(2 * np.pi * 5 * t) if wobble else 0
    return sum(share * np.sin(2 * np.pi * freq * n * t + n * bend) for n, share in partials)


def swell(length, rise, fall):
    shape = np.ones(length)
    up, down = min(length, int(rise * RATE)), min(length, int(fall * RATE))
    shape[:up] *= np.sin(np.linspace(0, np.pi / 2, up)) ** 2
    shape[length - down:] *= np.cos(np.linspace(0, np.pi / 2, down)) ** 2
    return shape


def pluck(freq, seconds=2.5):
    t = np.arange(int(seconds * RATE)) / RATE
    wave = sum(share * np.sin(2 * np.pi * freq * n * t) * np.exp(-t * (1.6 + n)) for n, share in ((1, 1), (2, 0.45), (3, 0.2), (4, 0.1)))
    return wave * np.minimum(1, t / 0.006)


def add(track, sound, at, level):
    """Lays sound into a track that loops: what hangs over the end comes back at the start."""
    places = (int(at * RATE) + np.arange(len(sound))) % len(track)
    np.add.at(track, places, sound * level)


def low(noise, width):
    return np.convolve(noise, np.ones(width) / width, 'same')


def echo(track, gap=0.37, share=0.35, times=4):
    out = track.copy()
    for n in range(1, times + 1):
        out += np.roll(track, int(gap * n * RATE)) * share ** n
    return out


def calm(rng):
    track = np.zeros(48 * RATE)
    # A minor, F, C, G and back, one chord every six seconds.
    for bar, chord in enumerate(((-12, 0, 3, 7), (-16, -4, 0, 3), (-9, 3, 7, 10), (-14, -2, 2, 5)) * 2):
        for step in chord:
            pad = tone(pitch(step), 8, wobble=0.05)
            add(track, pad * swell(len(pad), 2.5, 3), bar * 6, 0.09)
    tune = ((0, 12), (3, 10), (4.5, 7), (6, 8), (10.5, 7), (12, 3), (15, 7), (16.5, 10), (18, 5), (22.5, 2),
            (24, 12), (27, 15), (28.5, 14), (30, 12), (34.5, 8), (36, 10), (39, 7), (40.5, 3), (42, 2), (45, -2))
    for at, step in tune:
        add(track, pluck(pitch(step), 4), at, 0.3)
    track = echo(track)
    return track * swell(len(track), 1.5, 5)


def tense(rng):
    track = np.zeros(32 * RATE)
    for at, step in ((0, -24), (8, -24), (16, -23), (24, -25)):
        drone = tone(pitch(step), 10, ((1, 1), (1.005, 0.7), (2, 0.5), (3, 0.3)))
        add(track, drone * swell(len(drone), 1.5, 2), at, 0.22)
    # High strings a half tone apart, never settling.
    for at, step in ((2, 7), (6, 8), (11, 6), (14, 7), (18, 8), (22, 12), (26, 11), (29, 6)):
        for off in (0, 1):
            thin = tone(pitch(step + off), 4.5, ((1, 1), (2, 0.5), (3, 0.35), (4, 0.2)), wobble=0.2)
            add(track, thin * swell(len(thin), 2, 2), at, 0.035)
    # A heart, once a second.
    for beat in range(32):
        for at, level in ((beat, 0.5), (beat + 0.28, 0.3)):
            t = np.arange(int(0.3 * RATE)) / RATE
            add(track, np.sin(2 * np.pi * (52 * t - 30 * t * t)) * np.exp(-t * 16), at, level)
    for at in (5, 13, 21, 28.5):
        wind = low(rng.standard_normal(4 * RATE), 24)
        add(track, wind * swell(len(wind), 2, 2), at, 0.16)
    return track


def chase(rng):
    beat = 60 / 132
    bars = 16
    track = np.zeros(int(round(bars * 4 * beat * RATE)))
    roots = (-24, -24, -28, -26) * 4
    for bar, root in enumerate(roots):
        start = bar * 4 * beat
        for n, step in enumerate((0, 0, 12, 0, 7, 0, 12, 3)):
            note = tone(pitch(root + step), beat * 0.48, ((1, 1), (2, 0.6), (3, 0.4), (4, 0.25), (5, 0.15)))
            add(track, note * swell(len(note), 0.004, 0.09), start + n * beat / 2, 0.24)
        for n in range(4):
            t = np.arange(int(0.25 * RATE)) / RATE
            add(track, np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 30)))) * np.exp(-t * 13), start + n * beat, 0.75)
            tick = rng.standard_normal(int(0.05 * RATE))
            add(track, (tick - low(tick, 6)) * np.exp(-np.arange(len(tick)) / RATE * 70), start + (n + 0.5) * beat, 0.09)
        for n in (1, 3):
            crack = low(rng.standard_normal(int(0.2 * RATE)), 3)
            add(track, crack * np.exp(-np.arange(len(crack)) / RATE * 22), start + n * beat, 0.3)
        if bar >= 4:
            for step in ((12, 15, 19), (12, 15, 20), (8, 12, 15), (10, 14, 17))[bar % 4]:
                stab = tone(pitch(step - 12), beat * 3, ((1, 1), (2, 0.5), (3, 0.3), (4, 0.2)), wobble=0.15)
                add(track, stab * swell(len(stab), 0.02, beat * 2), start, 0.05)
    return track


def main():
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'sound/music/outbreak'
    folder.mkdir(parents=True, exist_ok=True)
    for piece, loud in ((calm, 0.085), (tense, 0.09), (chase, 0.13)):
        track = piece(np.random.default_rng(7))
        track = np.tanh(track * loud / np.sqrt(np.mean(track ** 2)) * 1.1) / 1.1
        pcm = (np.clip(track, -1, 1) * 32767).astype('<i2').tobytes()
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(RATE), '-ac', '1', '-i', '-',
                        '-c:a', 'libvorbis', '-q:a', '3', '-map_metadata', '-1', str(folder / f'{piece.__name__}.ogg')],
                       input=pcm, check=True)


if __name__ == '__main__':
    main()
