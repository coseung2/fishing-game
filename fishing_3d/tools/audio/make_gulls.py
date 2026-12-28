#!/usr/bin/env python3
"""Cuts the game's gulls out of one real recording.

Source: "Gull.wav" by nigelcoop, CC0 1.0, https://freesound.org/s/73497/
(one herring gull, 3.7 s, eleven cries). Chosen by ear by the owner, 2026-12-29.

  python make_gulls.py <source.wav|mp3> <fishing_3d/maps/audio>

Writes gull_cry_1..5.ogg (mono, near; placed in the world) and gulls.ogg
(stereo, 96 s, seamless; far cries with long quiet between them). Needs ffmpeg
and NumPy. The same source always gives the same samples.
"""
import pathlib, subprocess, sys
import numpy as np

SR = 44100
# Seconds, at the quiet between cries.
CUTS = [(0.04, 1.02), (1.02, 1.99), (1.99, 3.10), (2.66, 3.58), (0.67, 1.70)]


def ffmpeg(*a, data=None):
    return subprocess.run(["ffmpeg", "-v", "error", "-y", *a], input=data, stdout=subprocess.PIPE, check=True).stdout


def fade(x, a, b):
    x = x.copy(); n, m = int(a * SR), int(b * SR)
    x[:n] *= np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x


def lowpass(x, hz):
    f = np.fft.rfft(x, 2 * len(x)); w = np.fft.rfftfreq(2 * len(x), 1 / SR)
    return np.fft.irfft(f / (1 + (w / hz) ** 4) ** 0.5)[: len(x)]


def save(path, x, q):
    x = np.atleast_2d(x.T).T.astype("<f4")
    ffmpeg("-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-", "-map_metadata", "-1",
           "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(q), str(path), data=x.tobytes())


def main(src, out):
    raw = np.frombuffer(ffmpeg("-i", src, "-af", "adeclick,highpass=f=280:p=2", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"), np.float32).astype(float)
    cries = [fade(raw[int(a * SR):int(b * SR)], 0.012, 0.07) for a, b in CUTS]
    for i, c in enumerate(cries, 1):
        save(out / f"gull_cry_{i}.ogg", c * 0.5 / np.abs(c).max(), 6)
    # The far flock: every cry further off, duller, with the air's slow echo.
    rng = np.random.default_rng(73497); n = 96 * SR; bed = np.zeros((n, 2)); at = 2.0; last = -1
    while at < 92:
        for _ in range(rng.choice([1, 1, 2])):
            k = rng.choice([i for i in range(len(cries)) if i != last]); last = k
            pitch, far, side = rng.uniform(.9, 1.1), rng.uniform(0, 1), rng.uniform(.15, .85)
            c = cries[k]; c = np.interp(np.arange(0, len(c) - 1, pitch), np.arange(len(c)), c)
            c = np.concatenate([c, np.zeros(int(1.6 * SR))]); c = lowpass(c, 5200 - 3200 * far)
            wet = np.zeros((len(c), 2))
            for ch in (0, 1):
                tail = rng.standard_normal(int(1.3 * SR)) * np.exp(-np.arange(int(1.3 * SR)) / (.26 * SR))
                tail = lowpass(tail, 2600); tail /= np.sqrt((tail ** 2).sum())
                m = 2 * len(c); wet[:, ch] = np.fft.irfft(np.fft.rfft(c, m) * np.fft.rfft(tail, m))[: len(c)]
            dry = np.stack([c * np.cos(side * np.pi / 2), c * np.sin(side * np.pi / 2)], 1)
            mix = (dry * (1 - .55 * far) + wet * (.12 + .35 * far)) * (1 - .6 * far)
            i = (int(at * SR) + np.arange(len(mix))) % n
            np.add.at(bed, i, mix); at += rng.uniform(1.0, 2.4)
        at += rng.uniform(4.0, 11.0)
    save(out / "gulls.ogg", bed * 0.32 / np.abs(bed).max(), 5)


if __name__ == "__main__":
    main(sys.argv[1], pathlib.Path(sys.argv[2]))
