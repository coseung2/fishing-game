#!/usr/bin/env python3
"""Cuts the reel, the cast, a leaping fish and the scissors out of real recordings.

  python make_tackle.py <folder of source files named by Freesound id> <fishing_3d/assets/audio>

Every source is CC0 1.0 (https://freesound.org/s/<id>/, listed in Credits.txt).
The reel is one even stretch of a spinning reel being wound, its end laid over
its beginning so that it runs on without a seam; the others sound once.
Needs ffmpeg and NumPy.
"""
import pathlib, sys
import numpy as np
from make_places import SR, ff, loudness

JOIN = 0.35  # Seconds of overlap at the reel's seam.
# file: Freesound id, from, to (s), high-pass, low-pass (Hz), loops, level: LUFS for a loop, peak dBFS for the rest
MAKE = {
    "reel_wind": (509902, 0.55, 3.65, 140, 14500, True, -21.0),
    "cast_throw": (464697, 0.13, 0.84, 95, 15500, False, -4.0),
    "fish_leap_1": (507091, 0.78, 1.88, 70, 15500, False, -4.0),
    "fish_leap_2": (507091, 1.96, 3.05, 70, 15500, False, -4.0),
    "fish_leap_3": (507091, 3.49, 4.99, 70, 15500, False, -4.0),
    "line_scissors": (445965, 0.19, 0.39, 220, 15000, False, -8.0),
}


def main(src, out):
    for name, (sound, a, b, hp, lp, loops, level) in MAKE.items():
        path = next(p for p in sorted(src.glob(f"{sound}.*")) if p.suffix in (".wav", ".flac", ".aiff", ".mp3"))
        raw = ff("-i", str(path), "-ss", str(a), "-t", str(b - a), "-af", f"highpass=f={hp},lowpass=f={lp}", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-").stdout
        x = np.frombuffer(raw, "<f4").astype(float)
        assert len(x) > (b - a - .02) * SR, (name, len(x) / SR)
        if loops:
            n = int(JOIN * SR); t = np.linspace(0, np.pi / 2, n)
            x[:n] = x[:n] * np.sin(t) + x[-n:] * np.cos(t)
            x = x[:-n]
            x *= 10 ** ((level - loudness(x[:, None])) / 20)
            x *= min(1.0, .85 / np.abs(x).max())
        else:
            n = int(.003 * SR); x[:n] *= np.linspace(0, 1, n)
            n = int(.03 * SR); x[-n:] *= np.linspace(1, 0, n)
            x *= 10 ** (level / 20) / np.abs(x).max()
        ff("-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
           "-c:a", "libvorbis", "-q:a", "6", str(out / f"{name}.ogg"), data=x.astype("<f4").tobytes())
        print(f"{name:14} {len(x) / SR:5.2f} s  peak {20 * np.log10(np.abs(x).max()):5.1f} dB  rms {20 * np.log10(np.sqrt((x * x).mean())):5.1f} dB")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
