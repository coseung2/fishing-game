#!/usr/bin/env python3
"""Synthesises the ambience and one-shot sounds of the newer fishing places
into fishing_3d/maps/audio/*.ogg. Everything is made here from noise and
oscillators (no recordings), so the files are this project's own work.

Loops are seamless: noise is shaped in the frequency domain over the whole
buffer (which makes it circular), slow modulations complete whole cycles over
the loop, and events that run past the end wrap round to the start.

    python3 tools/synth_map_audio.py            # writes every file
    python3 tools/synth_map_audio.py bell  # only these
Needs numpy and ffmpeg with libvorbis.
"""
import subprocess, sys, os
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'fishing_3d', 'maps', 'audio')
rng = np.random.default_rng(20261218)


def shaped(n, slope=0.0, lo=20.0, hi=20000.0, soft=1.4):
    """Circular noise with a 1/f^slope spectrum, band-limited lo..hi."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    gain = f ** (-slope / 2)
    gain *= 1 / (1 + (lo / f) ** (2 * soft)) / (1 + (f / hi) ** (2 * soft))
    x = np.fft.irfft(spec * gain, n)
    return x / (np.std(x) + 1e-12)


def band(x, lo, hi, soft=2.0):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    f[0] = 1e-3
    spec *= 1 / (1 + (lo / f) ** (2 * soft)) / (1 + (f / hi) ** (2 * soft))
    return np.fft.irfft(spec, len(x))


def lfo(n, cycles, phase=0.0):
    """A sine that completes whole cycles over n samples, so it loops."""
    return np.sin(2 * np.pi * cycles * np.arange(n) / n + phase)


def wobble(n, depth=1.0, slow=4):
    """Loopable slow random wander, 0-mean, about +-depth."""
    w = sum(lfo(n, c, rng.uniform(0, 6.3)) * rng.uniform(.3, 1) / c for c in range(1, slow + 1))
    return w / np.max(np.abs(w)) * depth


def add(buf, sig, at, wrap=True):
    n = len(buf)
    at = int(at) % n
    end = at + len(sig)
    if end <= n or not wrap:
        buf[at:min(end, n)] += sig[:min(end, n) - at]
    else:
        buf[at:] += sig[:n - at]
        buf[:end - n] += sig[n - at:]


def glide(f0, f1, dur, curve=1.0):
    t = np.linspace(0, 1, int(dur * SR), endpoint=False)
    f = f0 + (f1 - f0) * t ** curve
    return np.cumsum(2 * np.pi * f / SR)


def write(name, x, peak=-3.0, rms=None):
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x[:, None]
    x = x - x.mean(axis=0)
    if rms is not None:
        x *= 10 ** (rms / 20) / (np.sqrt(np.mean(x ** 2)) + 1e-12)
    top = np.max(np.abs(x))
    limit = 10 ** (peak / 20)
    if top > limit:
        x *= limit / top
    path = os.path.join(OUT, name + '.ogg')
    proc = subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', str(x.shape[1]),
                           '-i', '-', '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', path],
                          input=x.astype(np.float32).tobytes())
    assert proc.returncode == 0, name
    print(name, '%.1fs' % (len(x) / SR), x.shape[1], 'ch')


def cricket(n, freq, pulse_rate, pulses, gap, level):
    out = np.zeros(n)
    t = rng.uniform(0, 1)
    L = int(SR * .012)
    tone = np.sin(2 * np.pi * freq * np.arange(L) / SR) * np.hanning(L)
    while t < n / SR:
        for p in range(pulses):
            add(out, tone * level * rng.uniform(.8, 1), (t + p / pulse_rate) * SR)
        t += pulses / pulse_rate + gap * rng.uniform(.85, 1.15)
    return out


def peeper(n, freq, every, level):
    out = np.zeros(n)
    t = rng.uniform(0, every)
    while t < n / SR:
        ph = glide(freq * .88, freq * 1.04, .14, .6)
        s = np.sin(ph) * np.hanning(len(ph)) * level
        add(out, s, t * SR)
        t += every * rng.uniform(.8, 1.25)
    return out


def bullfrog(dur=.7, f0=95):
    """'Jug-o-rum': a low pulse train with a throaty formant and a drooping pitch."""
    L = int(dur * SR)
    t = np.linspace(0, 1, L, endpoint=False)
    f = f0 * (1.1 - .2 * t)
    ph = np.cumsum(2 * np.pi * f / SR)
    pulses = np.maximum(0, np.sin(ph)) ** 6
    body = band(pulses, 60, 700, 1.3) + band(pulses, 180, 300, 3) * .8
    return body * np.sin(np.pi * t) ** .5 * (1 + .3 * np.sin(2 * np.pi * 24 * t * dur))


def pan(mono, p):
    return np.stack([mono * np.sqrt((1 - p) / 2), mono * np.sqrt((1 + p) / 2)], axis=1)


def bayou():
    """Evening on a southern lake: crickets and katydids, spring peepers in the
    reeds, a few bullfrogs and a low warm wind."""
    n = SR * 40
    st = np.zeros((n, 2))
    st += pan(shaped(n, 1.6, 30, 400) * .12, 0)
    for k in range(9):
        c = cricket(n, rng.uniform(3900, 5200), rng.uniform(26, 38), rng.integers(3, 6), rng.uniform(.35, .9), rng.uniform(.06, .16))
        st += pan(c, rng.uniform(-.9, .9))
    for k in range(3):
        kat = band(shaped(n, 0, 6000, 11000), 6500, 9500) * (np.maximum(0, lfo(n, rng.integers(55, 75) * 40 // 40 * 1)) ** 4) * .05
        st += pan(kat * (.6 + .4 * wobble(n, 1, 3)), rng.uniform(-.8, .8))
    for k in range(6):
        st += pan(peeper(n, rng.uniform(2500, 3100), rng.uniform(.8, 1.6), rng.uniform(.05, .12)), rng.uniform(-1, 1))
    for at in [4.0, 15.5, 27.0, 33.2]:
        f = bullfrog(rng.uniform(.55, .8), rng.uniform(85, 110))
        for r in range(rng.integers(2, 4)):
            add_st = pan(f * rng.uniform(.5, .8), rng.uniform(-.6, .6))
            for ch in range(2):
                col = st[:, ch].copy()
                add(col, add_st[:, ch], (at + r * 1.1) * SR)
                st[:, ch] = col
    write('bayou', st, rms=-20)


def bird_whistle(f0, f1, dur, vib=0.0):
    ph = glide(f0, f1, dur, .8)
    t = np.arange(len(ph)) / SR
    ph += vib * np.sin(2 * np.pi * 28 * t)
    return np.sin(ph) * np.hanning(len(ph))


def uguisu():
    """Japanese bush warbler, 'hoo-hokekyo', three calls in a 30 s loop."""
    n = SR * 30
    x = np.zeros(n)
    for at in [2.0, 12.5, 22.0]:
        k = rng.uniform(.95, 1.05)
        hoo = bird_whistle(1150 * k, 1250 * k, 1.1, .05) * .7
        add(x, hoo, at * SR)
        t = at + 1.25
        for f0, f1, d in [(2100, 2900, .08), (2700, 1900, .14), (2000, 3300, .32)]:
            add(x, bird_whistle(f0 * k, f1 * k, d, .1), t * SR)
            t += d + .03
    write('uguisu', x, rms=-26)


# --- Things ------------------------------------------------------------------

def bell():
    """A temple bell (bonsho) across the lake: a struck thud, then a low hum
    and inharmonic partials in close pairs that beat slowly as they fade."""
    L = SR * 14
    t = np.arange(L) / SR
    f = 98.0
    x = np.zeros(L)
    for ratio, amp, tau, beat in [(.5, .9, 6.5, .35), (1, 1, 5.0, .7), (1.21, .5, 3.2, .9), (1.5, .45, 2.6, .5),
                                  (2.0, .35, 2.2, 1.1), (2.51, .25, 1.6, 1.4), (2.96, .2, 1.2, 0), (4.07, .12, .8, 0)]:
        a = amp * np.exp(-t / tau)
        x += a * (np.sin(2 * np.pi * f * ratio * t) + .6 * np.sin(2 * np.pi * (f * ratio + beat) * t + 1.0))
    thud = band(rng.standard_normal(int(SR * .25)), 80, 900) * np.exp(-np.arange(int(SR * .25)) / 1600) * 2.5
    x[:len(thud)] += thud
    x *= np.clip(t / .004, 0, 1)
    write('bell', x, peak=-4)


def reeds():
    """Dry reeds rubbing as the breeze goes through them: a loop."""
    n = SR * 24
    x = np.zeros(n)
    for lo, hi, a in [(1800, 5200, 1), (4200, 11000, .7)]:
        grain = np.clip(shaped(n, 0, 3, 24), 0, None) ** 1.6
        x += band(rng.standard_normal(n), lo, hi) * grain * a
    x *= .35 + .65 * np.clip(.5 + wobble(n, .6, 5), 0, 1)
    write('reeds', x, rms=-28)


MAKE = dict(bayou=bayou, uguisu=uguisu, bell=bell, reeds=reeds)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name in (sys.argv[1:] or MAKE):
        MAKE[name]()
