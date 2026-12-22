#!/usr/bin/env python3
"""Synthesises the ambience and one-shot sounds of the newer fishing places
into fishing_3d/maps/audio/*.ogg. Everything is made here from noise and
oscillators (no recordings), so the files are this project's own work.

Loops are seamless: noise is shaped in the frequency domain over the whole
buffer (which makes it circular), slow modulations complete whole cycles over
the loop, and events that run past the end wrap round to the start.

    python3 tools/synth_map_audio.py            # writes every file
    python3 tools/synth_map_audio.py surf bell  # only these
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


def env_ad(n, attack, decay_tau):
    t = np.arange(n) / SR
    return np.minimum(1, t / max(attack, 1e-4)) * np.exp(-np.maximum(0, t - attack) / decay_tau)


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


def bubbles(n, rate, lo, hi, level, life=(.012, .05)):
    """Babbling water: many tiny resonant bubbles whose pitch rises as they shrink."""
    out = np.zeros(n)
    count = int(rate * n / SR)
    for _ in range(count):
        dur = rng.uniform(*life)
        f0 = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        ph = glide(f0, f0 * rng.uniform(1.2, 1.9), dur * 4)
        s = np.sin(ph) * env_ad(len(ph), .001, dur) * rng.uniform(.3, 1) * level
        add(out, s, rng.integers(0, n))
    return out


# --- Water ---------------------------------------------------------------

def waterfall():
    n = SR * 30
    roar = shaped(n, 1.4, 60, 2400) * (1 + .12 * wobble(n, 1, 6))
    body = shaped(n, .6, 300, 5000) * .55 * (1 + .2 * wobble(n, 1, 8))
    hiss = shaped(n, 0, 3000, 12000) * .18
    x = roar + body + hiss + bubbles(n, 120, 250, 1400, 2.5)
    write('waterfall', x, rms=-15)


def riffle():
    n = SR * 24
    base = shaped(n, 1.0, 120, 3000) * .5 * (1 + .25 * wobble(n, 1, 5))
    hiss = shaped(n, 0, 2500, 9000) * .12
    x = base + hiss + bubbles(n, 260, 400, 2600, 3.2) + bubbles(n, 40, 180, 500, 4.0, (.03, .09))
    write('riffle', x, rms=-17)


def surf():
    """Three waves in 24 s on a sand and shingle beach: a building swell, the
    break, a long fizzing wash, and the drag of pebbles back down."""
    n = SR * 24
    x = shaped(n, 1.8, 30, 500) * .5  # distant sea
    x += shaped(n, .3, 700, 8000) * .07 * (1 + .5 * wobble(n, 1, 6))  # foam further along the beach
    starts = [0.6, 8.9, 16.4]
    for s in starts:
        L = int(SR * 7.5)
        t = np.arange(L) / SR
        swell = shaped(L, 1.5, 40, 900) * np.clip(t / 1.6, 0, 1) ** 2 * (t < 1.7)
        crash_env = np.where(t >= 1.4, np.clip((t - 1.4) / .22, 0, 1) * np.exp(-np.maximum(0, t - 1.62) / .6), 0)
        crash = shaped(L, .8, 80, 7000) * crash_env * 1.8
        wash_env = np.where(t >= 1.9, np.exp(-(t - 1.9) / 1.9) * np.clip((t - 1.9) / .3, 0, 1), 0)
        wash = band(shaped(L, 0, 1500, 11000) * (1 + .8 * (rng.random(L) < .02)), 1800, 10000) * wash_env * .7
        drag_env = np.where(t >= 4.6, np.exp(-(t - 4.6) / 1.1) * np.clip((t - 4.6) / .5, 0, 1), 0)
        clicks = np.zeros(L)
        for k in range(rng.integers(160, 260)):
            at = int(SR * rng.uniform(4.6, 7.2))
            c = shaped(int(SR * .006), 0, 2000, 9000) * np.exp(-np.arange(int(SR * .006)) / 40)
            add(clicks, c * rng.uniform(.2, 1), at, wrap=False)
        add(x, swell * .8 + crash + wash + clicks * drag_env * 1.4, s * SR)
    write('surf', x, rms=-16)


def lapping():
    """Small chop slapping a concrete quay or a boat hull."""
    n = SR * 20
    x = shaped(n, 1.6, 40, 600) * .35
    t = 0.0
    while t < 20:
        L = int(SR * rng.uniform(.25, .6))
        slap = band(shaped(L, .6, 100, 2500), 150, 1800) * env_ad(L, .01, rng.uniform(.06, .15))
        add(x, slap * rng.uniform(.6, 1.6), t * SR)
        t += rng.uniform(.4, 1.6)
    x += bubbles(n, 25, 300, 1200, 1.5)
    write('lapping', x, rms=-18)


# --- Creatures ---------------------------------------------------------------

def gull_note(dur, top, base, rough=.25):
    """One 'kyow': fast rise, held, falling tail, many harmonics through a
    nasal formant, with some breath noise."""
    L = int(dur * SR)
    t = np.linspace(0, 1, L, endpoint=False)
    f = base + (top - base) * np.sin(np.pi * np.clip(t * 1.6, 0, 1)) ** .6 * (1 - .35 * t)
    ph = np.cumsum(2 * np.pi * f / SR)
    sig = sum(np.sin(k * ph) * (1 / k ** .7) for k in range(1, 9))
    sig = band(sig, 900, 4200, 1.5)
    sig += band(rng.standard_normal(L), 1500, 5000) * rough
    a = np.clip(t / .08, 0, 1) * np.clip((1 - t) / .25, 0, 1) ** 1.5
    return sig * a


def gulls():
    n = SR * 30
    x = np.zeros(n)
    t = 1.0
    while t < 29:
        voice = rng.uniform(.85, 1.15)
        for k in range(rng.integers(2, 6)):
            d = rng.uniform(.18, .34) if k else rng.uniform(.3, .45)
            note = gull_note(d, 1500 * voice * rng.uniform(.95, 1.05), 820 * voice)
            add(x, note * rng.uniform(.5, 1), t * SR)
            t += d + rng.uniform(.05, .14)
        t += rng.uniform(2.0, 6.0)
    write('gulls', x, rms=-22)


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


def jungle():
    """Amazon afternoon under the canopy: cicada swells, an insect chorus,
    frog clicks, the falling whistle of a forest bird and distant parrots."""
    n = SR * 40
    st = np.zeros((n, 2))
    for k in range(2):
        am = np.maximum(0, lfo(n, rng.integers(2400, 3600))) ** 2
        swell = np.clip(.5 + .7 * lfo(n, rng.integers(2, 4), rng.uniform(0, 6)), 0, 1)
        cic = band(shaped(n, 0, 3500, 9000), 4200 + k * 1100, 7000 + k * 900) * am * swell * .09
        st += pan(cic, -.5 + k)
    for k in range(12):
        c = cricket(n, rng.uniform(2800, 6500), rng.uniform(18, 60), rng.integers(2, 9), rng.uniform(.15, .7), rng.uniform(.03, .08))
        st += pan(c, rng.uniform(-1, 1))
    for k in range(4):
        clicks = np.zeros(n)
        t = rng.uniform(0, 2)
        f = rng.uniform(1300, 2600)
        L = int(SR * .02)
        tick = np.sin(2 * np.pi * f * np.arange(L) / SR) * np.exp(-np.arange(L) / 140)
        while t < 40:
            for r in range(rng.integers(3, 8)):
                add(clicks, tick * rng.uniform(.5, 1) * .2, (t + r * .09) * SR)
            t += rng.uniform(1.5, 5)
        st += pan(clicks, rng.uniform(-1, 1))
    # A falling three-note whistle, now and then, from one side then the other.
    for at in [3.0, 13.5, 24.0, 35.5]:
        p = rng.uniform(-.8, .8)
        for i, (a, b) in enumerate([(2900, 2600), (2500, 2200), (2100, 1650)]):
            w = bird_whistle(a, b, .32, .2) * .18
            for ch, g in enumerate(pan(np.ones(1), p)[0]):
                col = st[:, ch].copy()
                add(col, w * g, (at + i * .42) * SR)
                st[:, ch] = col
    # Distant parrot squawks: harsh, noisy harmonic bursts.
    for at in [8.0, 8.5, 21.0, 21.35, 30.2]:
        L = int(SR * .18)
        t = np.linspace(0, 1, L, endpoint=False)
        ph = np.cumsum(2 * np.pi * (650 + 300 * np.sin(np.pi * t)) / SR)
        sq = sum(np.sin(k * ph) / k for k in range(1, 12)) * (1 + .6 * rng.standard_normal(L))
        sq = band(sq, 700, 3500) * np.sin(np.pi * t) * .06
        col = st[:, 0].copy(); add(col, sq * .7, at * SR); st[:, 0] = col
        col = st[:, 1].copy(); add(col, sq * .4, at * SR); st[:, 1] = col
    st += pan(shaped(n, 1.7, 30, 300) * .08, 0)
    write('jungle', st, rms=-20)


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


def engine():
    """A small diesel fishing boat at idle, heard from the shore: a loop."""
    n = SR * 6
    fire = 11.0  # firings per second; 66 in 6 s, so it loops
    ph = 2 * np.pi * fire * np.arange(n) / SR
    pulses = np.maximum(0, np.sin(ph + .25 * wobble(n, 1, 3))) ** 10
    thump = band(pulses, 40, 260, 1.5) * 1.0 + band(pulses, 300, 1200, 1.5) * .25
    mech = band(shaped(n, .5, 400, 3000), 600, 2600) * (.5 + .5 * np.maximum(0, np.sin(ph)) ** 4) * .15
    x = thump + mech + band(shaped(n, 1.2, 40, 400), 50, 300) * .2
    write('engine', x, rms=-17)


def wind_chime():
    """The rigging and mooring buoys of a harbour: halyard taps on masts."""
    n = SR * 24
    x = np.zeros(n)
    t = .5
    while t < 24:
        f = rng.choice([1800, 2350, 3100])
        L = int(SR * .9)
        tt = np.arange(L) / SR
        tap = (np.sin(2 * np.pi * f * tt) + .5 * np.sin(2 * np.pi * f * 2.76 * tt)) * np.exp(-tt / .18)
        add(x, tap * rng.uniform(.15, .45), t * SR)
        t += rng.uniform(.8, 3.5)
    write('rigging', x, rms=-28)


# --- A Korean reservoir ------------------------------------------------------
# Calls are built the way the animals make them: a pulse train (a wing file's
# teeth, a frog's glottis, a bill on wood) exciting a few resonances.

def ring(pulses, modes):
    """Impulses through damped resonances: modes are (Hz, seconds, level)."""
    out = np.zeros(len(pulses))
    for f, tau, level in modes:
        L = int(SR * tau * 7)
        t = np.arange(L) / SR
        h = np.sin(2 * np.pi * f * t) * np.exp(-t / tau) * level
        m = len(pulses) + L
        out += np.fft.irfft(np.fft.rfft(pulses, m) * np.fft.rfft(h, m), m)[:len(pulses)]
    return out


def outdoors(x, wet=.16, tau=.35, late=.035, dull=2600):
    """The valley answering: sparse early returns off the far wood, then a
    short dull wash."""
    x = np.concatenate([np.zeros(int(SR * .02)), x])
    L = int(SR * tau * 5)
    t = np.arange(L) / SR
    h = band(rng.standard_normal(L), 180, dull) * np.exp(-t / tau) * np.clip((t - late) / .04, 0, 1)
    h /= np.sqrt(np.sum(h ** 2))
    n = len(x) + L
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(h, n), n)
    dry = np.concatenate([x, np.zeros(L)])
    y *= wet * np.sqrt(np.sum(x ** 2) / (np.sum(y ** 2) + 1e-12))
    # The calls are built of one-sided pulses: take their standing offset out.
    out = band(dry + y, 90, 17000)
    return out * np.clip((n - np.arange(n)) / (SR * .05), 0, 1)


def field_cricket(n, freq, level, gap):
    """Teleogryllus emma: a bright opening pulse, then a run that quickens and
    softens, rested between chirps."""
    out = np.zeros(n)
    t = rng.uniform(0, 1.5)
    while t < n / SR:
        k = rng.integers(11, 18)
        at = t
        for i in range(k):
            d = .030 if i == 0 else .017
            L = int(SR * d)
            tt = np.arange(L) / SR
            f = freq * (1.012 - .02 * tt / d)
            env = np.sin(np.pi * np.clip(tt / d, 0, 1) ** .7) ** 1.3
            tone = np.sin(2 * np.pi * f * tt) + .10 * np.sin(4 * np.pi * f * tt)
            add(out, tone * env * level * (1 if i == 0 else .85 - .45 * i / k) * rng.uniform(.9, 1), at * SR)
            at += .055 if i == 0 else .036 - .008 * i / k
        t = at + gap * rng.uniform(.6, 1.6)
        if rng.random() < .12:
            t += rng.uniform(2, 5)
    return out


def tree_cricket(n, freq, rate, level):
    """Oecanthus: a soft unbroken trill that swells and dies away."""
    out = np.zeros(n)
    t = rng.uniform(0, 3)
    L = int(SR * .72 / rate)
    tone = np.sin(2 * np.pi * freq * np.arange(L) / SR) * np.hanning(L)
    while t < n / SR:
        dur = rng.uniform(4, 10)
        m = int(dur * rate)
        for i in range(m):
            u = i / m
            add(out, tone * level * min(1, u * 6, (1 - u) * 5) * rng.uniform(.88, 1), (t + i / rate) * SR)
        t += dur + rng.uniform(1.5, 5)
    return out


def bell_cricket(n, freq, level):
    """Homoeogryllus japonicus, 'riiin, riiin': a shimmering trill in waves."""
    out = np.zeros(n)
    t = rng.uniform(0, 4)
    while t < n / SR:
        for w in range(rng.integers(4, 8)):
            L = int(SR * rng.uniform(.62, .8))
            tt = np.arange(L) / SR
            am = .55 + .45 * np.sin(2 * np.pi * 31 * tt)
            add(out, np.sin(2 * np.pi * freq * tt) * am * np.sin(np.pi * np.arange(L) / L) ** 1.4 * level, t * SR)
            t += L / SR + .06
        t += rng.uniform(3, 8)
    return out


def bush_cricket(n, level):
    """Katydids in the grass by day: dry noisy strokes, 'tsk tsk tsirrrr'."""
    out = np.zeros(n)
    hiss = band(rng.standard_normal(n), 7000, 13500)
    hiss /= np.std(hiss)
    t = rng.uniform(0, 3)
    gate = np.zeros(n)
    while t < n / SR:
        for i in range(rng.integers(2, 5)):
            L = int(SR * .035)
            add(gate, np.hanning(L), t * SR)
            t += .16
        L = int(SR * rng.uniform(.7, 1.6))
        tt = np.arange(L) / SR
        add(gate, (.5 + .5 * np.sin(2 * np.pi * 42 * tt)) ** 2 * np.sin(np.pi * np.arange(L) / L) ** .5, t * SR)
        t += L / SR + rng.uniform(2.0, 6.5)
    out = hiss * gate * level
    return out


def reservoir_night():
    """An autumn night on the bank: field crickets near and far, tree crickets
    holding the middle, bell crickets now and then, and still air under it."""
    n = SR * 48
    st = pan(shaped(n, 1.8, 30, 320) * .004, 0)
    for k in range(5):
        far = k > 1
        c = field_cricket(n, rng.uniform(4050, 4700), .05 if far else .15, rng.uniform(.5, 1.0))
        st += pan(band(c, 200, 5200) if far else c, rng.uniform(-.85, .85))
    for k in range(4):
        st += pan(tree_cricket(n, rng.uniform(2350, 2800), rng.uniform(42, 52), rng.uniform(.025, .06)), rng.uniform(-.9, .9))
    for k in range(2):
        st += pan(bell_cricket(n, rng.uniform(4300, 4550), .05), -.6 + 1.2 * k)
    write('reservoir_night', st, rms=-27)


def reservoir_day():
    """The same bank by day: one or two crickets under cover, katydids in the
    warm grass and a faint insect haze."""
    n = SR * 40
    haze = band(shaped(n, .4, 3500, 9000), 4200, 8000) * (.6 + .4 * wobble(n, 1, 3)) * .0009
    st = pan(haze, .2) + pan(np.roll(haze, SR * 7), -.4)
    for k in range(3):
        st += pan(band(field_cricket(n, rng.uniform(4200, 4800), .05, rng.uniform(1.2, 2.4)), 200, 6000), rng.uniform(-.9, .9))
    for k in range(3):
        st += pan(bush_cricket(n, rng.uniform(.006, .014)), rng.uniform(-.9, .9))
    write('reservoir_day', st, rms=-32)


def tree_frog():
    """Dryophytes japonicus: 'gwaek gwaek gwaek', a hard fast run of notes."""
    notes = 26
    n = int(SR * (notes * .142 + .3))
    x = np.zeros(n)
    t = .02
    for i in range(notes):
        k = 9
        L = int(SR * .1)
        p = np.zeros(L)
        for j in range(k):
            p[int(j * .0082 * SR * rng.uniform(.98, 1.02))] = (.35 + .65 * np.sin(np.pi * (j + .8) / (k + .6)))
        note = ring(p, [(1420, .0040, 1.0), (2850, .0026, .75), (560, .005, .18)])
        add(x, note * min(1, .35 + i / 7) * rng.uniform(.88, 1), t * SR, wrap=False)
        t += .142 * rng.uniform(.96, 1.04)
    write('tree_frog', outdoors(x, .2), peak=-4)


def pond_frog():
    """Pelophylax nigromaculatus: a low rolling 'kkureureuk, kkureuk'."""
    n = int(SR * 2.1)
    x = np.zeros(n)
    t = .02
    for group in (5, 3, 4):
        for i in range(group):
            L = int(SR * .12)
            p = np.zeros(L)
            rate = rng.uniform(92, 104)
            for j in range(8):
                p[int(j / rate * SR)] = np.sin(np.pi * (j + 1) / 9.5)
            note = ring(p, [(880 + 60 * i, .0052, 1.0), (1850 + 90 * i, .0030, .6), (330, .008, .35)])
            add(x, note * (.55 + .45 * i / group) * rng.uniform(.9, 1), t * SR, wrap=False)
            t += .108 * rng.uniform(.95, 1.05)
        t += rng.uniform(.16, .3)
    write('pond_frog', outdoors(x, .18), peak=-4)


def frog_plop():
    """A frog off the bank: a slap, the cavity closing, then a few bubbles."""
    n = int(SR * .9)
    x = np.zeros(n)
    slap = band(rng.standard_normal(int(SR * .09)), 500, 5200) * np.exp(-np.arange(int(SR * .09)) / (SR * .013))
    add(x, slap * .5, .01 * SR, wrap=False)
    for at, f0, f1, d, a in [(.035, 270, 520, .085, 1.0), (.15, 620, 980, .05, .4), (.21, 760, 1250, .04, .28), (.33, 900, 1350, .035, .16)]:
        ph = glide(f0, f1, d, 1.6)
        add(x, np.sin(ph) * np.exp(-np.linspace(0, 4.2, len(ph))) * np.clip(np.arange(len(ph)) / 90, 0, 1) * a, at * SR, wrap=False)
    wash = band(rng.standard_normal(n), 900, 5000) * np.exp(-np.arange(n) / (SR * .16)) * np.clip(np.arange(n) / (SR * .05), 0, 1)
    x = band(x + wash * .035, 90, 17000) * np.clip((n - np.arange(n)) / (SR * .08), 0, 1)
    write('frog_plop', x, peak=-5)


def woodpecker():
    """A spotted woodpecker drumming on a dead limb across the water."""
    n = int(SR * 1.0)
    p = np.zeros(n)
    t = .02
    for i in range(14):
        p[int(t * SR)] = (.6 + .4 * np.sin(np.pi * (i + 2) / 13)) * rng.uniform(.9, 1)
        t += .056 - .0016 * i
    x = ring(p, [(1180, .0085, 1.0), (760, .012, .7), (2100, .004, .45), (3300, .002, .3)])
    write('woodpecker', outdoors(x, .55, .45, .05), peak=-5)


def eagle_owl():
    """An eagle owl far off at night: 'bu-eong', low and round."""
    x = np.zeros(int(SR * 1.6))
    for at, f0, f1, d, a in [(.05, 335, 318, .20, .55), (.36, 352, 300, .62, 1.0)]:
        ph = glide(f0, f1, d, 1.3)
        u = np.linspace(0, 1, len(ph))
        env = np.clip(u / .16, 0, 1) * (1 - u) ** .7
        breath = band(rng.standard_normal(len(ph)), 260, 520) * .10
        add(x, (np.sin(ph) + .16 * np.sin(2 * ph) + .05 * np.sin(3 * ph) + breath) * env * a, at * SR, wrap=False)
    write('eagle_owl', outdoors(x, .6, .7, .08, 900), peak=-6)


def dock_creak():
    """Planks and piles working against each other as the pier takes a ripple."""
    n = int(SR * 1.5)
    p = np.zeros(n)
    t = .03
    while t < 1.15:
        u = t / 1.15
        p[int(t * SR)] = np.sin(np.pi * u) ** .8 * rng.uniform(.5, 1)
        t += 1 / (34 + 46 * np.sin(np.pi * u) + rng.uniform(-5, 5))
    x = ring(p, [(410, .012, 1.0), (690, .009, .8), (1240, .005, .5), (2300, .0025, .2)])
    write('dock_creak', outdoors(x, .12), peak=-8)


def reeds():
    """Dry reeds rubbing as the breeze goes through them: a loop."""
    n = SR * 24
    x = np.zeros(n)
    for lo, hi, a in [(1800, 5200, 1), (4200, 11000, .7)]:
        grain = np.clip(shaped(n, 0, 3, 24), 0, None) ** 1.6
        x += band(rng.standard_normal(n), lo, hi) * grain * a
    x *= .35 + .65 * np.clip(.5 + wobble(n, .6, 5), 0, 1)
    write('reeds', x, rms=-28)


def reservoir_rain():
    """Steady rain on open water with drops off the leaves behind: a loop."""
    n = SR * 30
    st = np.zeros((n, 2))
    for k in range(2):
        hiss = band(shaped(n, .7, 900, 11000), 1100, 9500) * (.86 + .14 * wobble(n, 1, 5)) * .10
        st[:, k] += hiss + band(shaped(n, 1.2, 200, 1500), 250, 1300) * .05
    for i in range(2600):
        # A drop on water: a tiny bubble closing.
        f = rng.uniform(1400, 5200)
        L = int(SR * rng.uniform(.006, .018))
        ph = glide(f, f * rng.uniform(1.05, 1.5), (L + 2) / SR)[:L]
        s = np.sin(ph) * np.exp(-np.linspace(0, 5, L)) * rng.uniform(.02, .16) ** 1.3
        p = rng.uniform(-.95, .95)
        for ch, g in enumerate(pan(np.ones(1), p)[0]):
            add(st[:, ch], s * g, rng.uniform(0, n))
    for i in range(220):
        # Heavy ones from the eaves and leaves.
        L = int(SR * .05)
        s = band(rng.standard_normal(L), 300, 2600) * np.exp(-np.arange(L) / (SR * .007)) * rng.uniform(.03, .10)
        p = rng.uniform(-.8, .8)
        for ch, g in enumerate(pan(np.ones(1), p)[0]): add(st[:, ch], s * g, rng.uniform(0, n))
    write('reservoir_rain', st, rms=-24)


MAKE = dict(waterfall=waterfall, riffle=riffle, surf=surf, lapping=lapping, gulls=gulls, bayou=bayou,
            jungle=jungle, uguisu=uguisu, bell=bell, engine=engine, rigging=wind_chime,
            reservoir_night=reservoir_night, reservoir_day=reservoir_day, tree_frog=tree_frog, pond_frog=pond_frog,
            frog_plop=frog_plop, woodpecker=woodpecker, eagle_owl=eagle_owl, dock_creak=dock_creak, reeds=reeds,
            reservoir_rain=reservoir_rain)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for name in (sys.argv[1:] or MAKE):
        MAKE[name]()
