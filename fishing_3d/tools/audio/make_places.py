#!/usr/bin/env python3
"""Cuts the places' water, boat and forest beds out of real recordings.

  python make_places.py <folder of source files named by Freesound id> <fishing_3d/maps/audio>

Every source is CC0 1.0 (https://freesound.org/s/<id>/, listed in Credits.txt).
A bed is one even stretch, its end laid over its beginning so it runs on
without a seam, at the loudness its place was mixed for. Stereo files are the
beds around the player; mono ones stand somewhere in the world. Needs ffmpeg
and NumPy.
"""
import pathlib, re, subprocess, sys
import numpy as np

SR = 44100
JOIN = 1.5  # Seconds of overlap at the seam.
# file: Freesound id, from, to (s), channels, high-pass, low-pass (Hz), loudness (LUFS)
MAKE = {
    "surf": (620213, 99.5, 127.5, 2, 75, 15000, -23.9),
    "surf_quay": (411509, 114.5, 173.5, 1, 65, 14000, -23.9),
    "lapping": (710860, 82.5, 103.5, 2, 110, 12500, -22.1),
    "lapping_near": (710860, 82.5, 103.5, 1, 110, 12500, -22.1),
    "lapping_lake": (518467, 9.5, 30.5, 2, 105, 13000, -22.1),
    "lapping_lake_near": (518467, 9.5, 30.5, 1, 105, 13000, -22.1),
    "riffle": (803672, 66.5, 94.5, 2, 90, 14500, -20.0),
    "riffle_near": (803672, 66.5, 94.5, 1, 90, 14500, -20.0),
    "waterfall": (656632, 63.5, 122.5, 1, 55, 15000, -18.0),
    "engine": (264864, 12.5, 71.5, 1, 35, 8500, -18.8),
    "rigging": (360632, 33.5, 92.5, 1, 135, 12000, -19.5),
    "jungle": (408048, 84.5, 143.5, 2, 100, 14500, -18.0),
    "jungle_near": (408048, 84.5, 143.5, 1, 100, 14500, -18.0),
}


def ff(*a, data=None):
    return subprocess.run(["ffmpeg", "-v", "error", "-nostats", "-y", *a], input=data, capture_output=True, check=True)


def loudness(x):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-",
                          "-af", "ebur128", "-f", "null", "-"], input=x.astype("<f4").tobytes(), capture_output=True).stderr.decode()
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])


def main(src, out):
    for name, (sound, a, b, ch, hp, lp, lufs) in MAKE.items():
        path = next(p for p in sorted(src.glob(f"{sound}.*")) if p.suffix in (".wav", ".flac", ".aiff", ".mp3"))
        raw = ff("-i", str(path), "-ss", str(a), "-t", str(b - a), "-af", f"highpass=f={hp},lowpass=f={lp}", "-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-").stdout
        x = np.frombuffer(raw, "<f4").reshape(-1, ch).astype(float)
        assert len(x) > (b - a - .2) * SR, (name, len(x) / SR)
        n = int(JOIN * SR); t = np.linspace(0, np.pi / 2, n)[:, None]
        x[:n] = x[:n] * np.sin(t) + x[-n:] * np.cos(t)
        x = x[:-n]
        gain = 10 ** ((lufs - loudness(x)) / 20)
        peak = np.abs(x).max() * gain
        # A look-ahead limiter takes the few drops that would clip, twice round the
        # loop so its own start is not heard; the second round is kept.
        two = ff("-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-af", f"volume={gain},alimiter=limit=0.8:attack=4:release=60:level=0:latency=1",
                 "-f", "f32le", "-", data=np.concatenate([x, x]).astype("<f4").tobytes()).stdout
        x = np.frombuffer(two, "<f4").reshape(-1, ch)[len(x):2 * len(x)]
        ff("-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
           "-c:a", "libvorbis", "-q:a", "5", str(out / f"{name}.ogg"), data=x.astype("<f4").tobytes())
        print(f"{name:14} {len(x) / SR:5.1f} s  peak before {20 * np.log10(peak):5.1f} dB  LUFS {loudness(x):.1f}")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
