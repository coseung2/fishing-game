"""The reservoir's real recordings, cut and levelled for the game.

Every source is CC0 or dedicated to the public domain (see SOURCES and
fishing_3d/Credits.txt). The originals stay outside the repository in
~/Sanbit-originals/audio and are fetched again when missing; their SHA-256 is
checked. Needs numpy, scipy and ffmpeg.

    python tools/field_recordings.py [name ...]
"""
import hashlib
import subprocess
import sys
import urllib.request
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfiltfilt

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'fishing_3d/maps/audio'
KEEP = Path.home() / 'Sanbit-originals/audio'
INAT = 'https://static.inaturalist.org/sounds/'
WIKI = 'https://upload.wikimedia.org/wikipedia/commons/'

# name: address, SHA-256, what it is
SOURCES = {
    'cricket_a': (INAT + '817068.m4a', '8135e1ff6c7d28469b51281d4235eb311c1098da8f1e9b0531d7ce1789f125db', 'Velarifictorus micado, South Carolina'),
    'cricket_b': (INAT + '1240304.m4a', 'c4c44213d50ce8ba9121c51e98c205c31c616390f9f86ee43622bef32d7b2ecc', 'Velarifictorus micado, Connecticut'),
    'tree_cricket': (INAT + '536632.mp3', '88dcd16bfbedd02cbe1722bbf41a968b2af957de0f0d601d1204bdcfa6dc3658', 'Oecanthus pellucens, Kursk'),
    'owl': (INAT + '608299.mp3', '08938955b9ae59769d7017e59ff441a1a38547fac0f8c6a9cf65a6e151ce7238', 'Bubo bubo, North Ossetia'),
    'pond_frog_a': (INAT + '1517706.wav', 'f66f4ca75039a6a6eb0e6296d0e4d1f81478edd62b4bfd39d04735cb66d6c50a', 'Pelophylax esculentus, Hilzingen'),
    'pond_frog_b': (INAT + '1433876.m4a', '06af2ea343a1e7fd0f579ac51f8d8d0fdea83f18277cc563bada759acca12df4', 'Pelophylax esculentus, Driebergen'),
    'tree_frog': (INAT + '1024541.m4a', '5a4725af0904a9fe3ec898252a648fff4a6152fcc99d3e84d6779f07c3fe5bee', 'Hyla arborea, Friedrichshafen'),
    'woodpecker': (INAT + '794281.wav', '20e8f09600c0e5fa89f0b47d5110e52ce65467d06925aa577312f4d3ec932d7a', 'Dendrocopos major, Southwest Finland'),
    'tit_a': (INAT + '1315153.m4a', '652cf877f9b50ee9c6585812d33446f859b86191e790418f92329432f6939183', 'Parus cinereus, Ningbo'),
    'tit_b': (INAT + '1998102.mp3', '771e3d6e781d4c973db0e2a02f8c0794e80926f69a3e2cbf369120fd5f7ca2df', 'Parus cinereus, Sagamihara'),
    'heron': (INAT + '1186323.m4a', 'b4b58530b051d659fae75c1fc4e7e2fc6dc2d12273116ab2bd8f5b09b686f2e1', 'Ardea cinerea, Glasgow'),
    'rain': (WIKI + 'b/b6/Light_Rain_Distant_Thunder_July_5th_2016.wav', 'aa85a4aa26b261b8d8d9da52df3cb1c7f09aa86f5253e835ff5e15513e2451cb', 'light rain in deep woods, kvgarlic'),
    'breeze': (WIKI + '0/0e/Gentle_breeze_and_birds_singing.ogg', '399c31051dfe42f5f5af4bb2334b16aee9263ceaf594158654fa6f06d036d483', 'gentle breeze'),
    'splash': (WIKI + '8/83/Bathtub_water_splashes.ogg', '471b9c2cc35a183d74af61abc1352c93ecc457450cef1c29aa79669113010f38', 'water splashes, gradha'),
    'creak': (WIKI + '4/4d/Creaky_wooden_swivel_chair.ogg', '4593efa9c75a66a66771a5ea4c8b706940cd43d653923cd342de48755b50d54a', 'old wood creaking, chocoholic'),
}


def original(name):
    url, sha, _ = SOURCES[name]
    KEEP.mkdir(parents=True, exist_ok=True)
    path = KEEP / (name + Path(url).suffix)
    if not path.exists():
        ask = urllib.request.Request(url, headers={'User-Agent': 'field-recordings/1.0'})
        path.write_bytes(urllib.request.urlopen(ask, timeout=60).read())
    got = hashlib.sha256(path.read_bytes()).hexdigest()
    if got != sha:
        raise SystemExit(f'{name}: SHA-256 is {got}, expected {sha}')
    return path


def cut(name, start=0.0, end=None, low=60.0, high=16000.0, hush=0.0):
    """Mono samples of start..end seconds, band-passed; hush dB of steady noise taken out."""
    chain = f'afftdn=nr={hush}:nf=-45:tn=1' if hush else 'anull'
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', original(name), '-af', chain, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    x = sosfiltfilt(butter(4, [low, min(high, SR * .47)], 'band', fs=SR, output='sos'), x)
    return x[int(start * SR):None if end is None else int(end * SR)]


def ends(x, up=.02, down=.12):
    n, m = int(up * SR), int(down * SR)
    x = x.copy()
    x[:n] *= np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x


def loop(x, seconds, blend=2.0):
    """x repeated to fill seconds and closed on itself without a seam."""
    b = int(min(blend, len(x) / SR / 3) * SR)
    want = int(seconds * SR)
    fade = np.sin(np.linspace(0, np.pi / 2, b))
    out = np.zeros(want + len(x) + b)
    at = 0
    while at < want + b:
        piece = x.copy()
        piece[:b] *= fade
        piece[-b:] *= fade[::-1]
        out[at:at + len(x)] += piece
        at += len(x) - b
    head = out[want:want + b] * fade[::-1] + out[:b] * fade
    out = out[:want]
    out[:b] = head
    return out


def stereo(x, side, far=0.0):
    """Placed left (-1) to right (1); far takes the treble off as distance does."""
    if far:
        x = sosfiltfilt(butter(2, 9000 * (1 - .7 * far), 'low', fs=SR, output='sos'), x)
    a = (side + 1) * np.pi / 4
    lag = int(abs(side) * .0005 * SR)
    left, right = x * np.cos(a), x * np.sin(a)
    return np.stack([np.roll(left, lag if side > 0 else 0), np.roll(right, lag if side < 0 else 0)], 1)


def level(x, db):
    """Loud passages (95th percentile of 50 ms) at db below full scale, peaks under -1."""
    m = x.mean(1) if x.ndim == 2 else x
    n = SR // 20
    k = np.sqrt((m[:len(m) // n * n].reshape(-1, n) ** 2).mean(1))
    x = x * 10 ** (db / 20) / np.percentile(k, 95)
    return x * min(1.0, .89 / np.abs(x).max())


def unit(x):
    return x / np.sqrt(np.percentile(x ** 2, 98))


def night():
    """Four crickets at different distances and a tree cricket behind, 48 s."""
    a = cut('cricket_a', 1.2, 16.3, 2500, 14000)
    b = cut('cricket_b', 1.7, 14.0, 2800, 14000, 10)
    c = cut('tree_cricket', .1, 9.7, 1500, 9000, 14)
    T = 48
    out = sum((stereo(np.roll(loop(unit(x), T, .5), int(s * SR)), side, far) * gain for x, side, far, gain, s in (
        (a, -.55, .15, .34, 0), (b, .6, .3, .26, 5.3), (a, .15, .8, .13, 11.7), (b, -.9, .9, .10, 23.1),
        (c, .35, .4, .20, 2.0), (c, -.3, .9, .10, 7.7))))
    return level(out, -23)


def day():
    """Breeze in the leaves with one far cricket, 40 s."""
    air = cut('breeze', 1.0, None, 180, 1700)  # below the European birds in it
    c = cut('cricket_b', 1.7, 14.0, 2800, 14000, 10)
    out = stereo(loop(unit(air), 40), -.25) * .5 + stereo(np.roll(loop(unit(air), 40), 13 * SR), .4, .2) * .45
    return level(out + stereo(loop(unit(c), 40, .5), .7, .95) * .05, -26)


def rain():
    x = unit(cut('rain', 12.0, 44.0, 120, 15000))
    return level(stereo(loop(x, 30), -.5) + stereo(np.roll(loop(x, 30), 11 * SR), .5), -22)


def takes(name, spots, low, high, db, hush=0.0, up=.02, down=.12):
    whole = cut(name, 0, None, low, high, hush)
    return [level(ends(whole[int(a * SR):int(b * SR)], up, down), db) for a, b in spots]


MAKE = {
    'reservoir_night': lambda: [night()],
    'reservoir_day': lambda: [day()],
    'reservoir_rain': lambda: [rain()],
    'pond_frog': lambda: takes('pond_frog_a', [(11.1, 15.6), (16.8, 18.6), (20.9, 23.2)], 250, 8000, -17, 8)
    + takes('pond_frog_b', [(.35, 2.1), (3.15, 5.6)], 250, 8000, -17, 8),
    'tree_frog': lambda: takes('tree_frog', [(1.4, 4.6), (5.2, 10.0), (11.0, 15.3)], 600, 9000, -18, 8),
    'woodpecker': lambda: takes('woodpecker', [(5.1, 6.0), (9.85, 11.0), (16.2, 17.3), (21.35, 22.4)], 250, 9000, -16, 10),
    'eagle_owl': lambda: takes('owl', [(.35, 1.9), (8.5, 10.2), (20.4, 22.0)], 150, 3000, -17, 8, .06, .3),
    'tit': lambda: takes('tit_a', [(1.9, 2.9), (5.9, 6.9), (9.3, 10.3)], 2200, 10000, -19, 8) + takes('tit_b', [(.1, 2.6), (13.4, 16.1)], 2200, 10000, -19, 8),
    'heron': lambda: takes('heron', [(2.4, 3.2), (6.0, 7.0)], 250, 8000, -18, 8),
    'frog_plop': lambda: takes('splash', [(3.4, 4.4), (10.0, 10.9)], 120, 7000, -20, 0, .004, .3),
    'dock_creak': lambda: takes('creak', [(1.25, 1.85), (2.8, 3.3), (3.65, 4.15)], 120, 5000, -22, 12),
}


def main():
    for name in sys.argv[1:] or MAKE:
        made = MAKE[name]()
        for i, x in enumerate(made):
            path = OUT / (name + ('' if i == 0 else f'_{i + 1}') + '.ogg')
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', str(1 if x.ndim == 1 else 2), '-i', '-',
                            '-c:a', 'libvorbis', '-q:a', '5', '-map_metadata', '-1', path], input=x.astype(np.float32).tobytes(), check=True)
            print(f'{path.name:24s} {len(x) / SR:5.1f} s peak {np.abs(x).max():.2f}  {path.stat().st_size // 1024} KB')


if __name__ == '__main__':
    main()
