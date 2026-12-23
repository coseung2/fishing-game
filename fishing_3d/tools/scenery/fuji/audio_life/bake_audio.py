"""Bake this map's recorded shore and two sets of real boot contacts. No synthesis.

Run: python bake_audio.py [--source-dir ~/Sanbit-originals/audio/fuji]
Requires Python, NumPy, SciPy, FFmpeg/libvorbis. See README for provenance.
"""
import argparse
import hashlib
from pathlib import Path
import subprocess
import urllib.request

import numpy as np
from scipy.signal import butter, sosfiltfilt
from scipy.io.wavfile import write as write_wav

GAME = Path(__file__).resolve().parents[4]
OUT = GAME / 'assets/photoreal/fuji/audio_life'
SR = 32000
GRAVEL = ('0510', '346f52d1529a960a849d480aba5de9fb0819936aeb85238c58cdb90a504bdbb8',
          ((.345, .590), (1.140, 1.413), (4.944, 5.208), (7.574, 7.845)))
LEAVES = ('0137', '80e56e24128744538e5c5ab2b9365d517e3a9c916f8ae8475276d35248334dff',
          ((1.835, 2.115), (5.447, 5.737), (18.545, 18.809), (31.068, 31.355)))
SHORE_SHA = 'e9df0eb6c166935492bffdaae826655087493ed7b3bdfe9cdccf843b537cad7b'


def checked(path, digest):
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != digest:
        raise ValueError(f'{path.name}: {actual}, expected {digest}')
    return path


def mono(path):
    cmd = ['ffmpeg', '-v', 'error', '-i', str(path), '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-']
    return np.frombuffer(subprocess.check_output(cmd), np.float32).astype(np.float64)


def filter_band(x, low, high):
    return sosfiltfilt(butter(3, (low, high), fs=SR, btype='bandpass', output='sos'), x)


def headroom(x, rms_db, ceiling):
    # Preserve the body, round only the loudest gravel/leaf transients. Merely
    # peak-normalising makes some dry leaves 10 dB quieter than their neighbours.
    goal = 10**(rms_db/20)
    knee = ceiling * .51
    def shaped(gain):
        y = x * gain
        mag = abs(y)
        extreme = mag > knee
        y[extreme] = np.sign(y[extreme]) * (knee + (ceiling-knee)*
            (1-np.exp(-(mag[extreme]-knee)/(ceiling-knee))))
        return y
    low, high = 0.0, goal / np.sqrt(np.mean(x*x)) * 8
    for _ in range(20):
        mid = (low+high)*.5
        if np.sqrt(np.mean(shaped(mid)**2)) < goal: low = mid
        else: high = mid
    return shaped((low+high)*.5)


def heel_takes(label, data, keep):
    number, digest, spans = data
    src = keep / (number + '.wav')
    if not src.is_file():
        # The author offers the WAV on the file's page; do not silently use another recording.
        url = 'https://bigsoundbank.com/UPLOAD/bwf-en/' + number + '.wav'
        req = urllib.request.Request(url, headers={'User-Agent': 'EveningAngler asset-bake'})
        with urllib.request.urlopen(req, timeout=40) as response: src.write_bytes(response.read())
    base = filter_band(mono(checked(src, digest)), 92 if label == 'leaves' else 58,
                       10500 if label == 'leaves' else 9800)
    for i, (lo, hi) in enumerate(spans, 1):
        x = base[round(lo*SR):round(min(hi, lo+.201+.004*i)*SR)].copy()
        # Short attack/release only; the heel and the grit/leaf skid are the recording.
        n, m = round(.007 * SR), round(.035 * SR)
        x[:n] *= np.sin(np.linspace(0, np.pi / 2, n))**2
        x[-m:] *= np.sin(np.linspace(np.pi / 2, 0, m))**2
        # Preserve each take's shape and enough headroom for tackle/UI playing together.
        x = headroom(x, -23.7 if label == "leaves" else -22.5, .64)
        write_wav(OUT / f'{label}_{i}.wav', SR, np.rint(x * 32767).astype('<i2'))


def shore():
    src = checked(GAME / 'nature/shore.mp3', SHORE_SHA)
    # Restless Lake Sounds: keep the smaller shallows, exclude the loudest breaker.
    # The game has its own gusting wind; high-pass rumble, pare back the nearby hiss.
    x = filter_band(mono(src), 76, 6250)
    start, length, overlap = int(1.3 * SR), int(26.4 * SR), int(2.4 * SR)
    buf = x[start:start+length+overlap]
    theta = np.linspace(0, np.pi/2, overlap)
    y = buf[:length].copy()
    y[:overlap] = buf[length:] * np.cos(theta) + buf[:overlap] * np.sin(theta)
    y = headroom(y, -24.0, .62)
    # Put the codec boundary in a *natural* trough whose neighbouring half-
    # seconds have comparable energy. No fade to silence at each repetition.
    k = SR//2
    power = np.r_[0., np.cumsum(y*y)]
    def seam_score(j):
        l = (power[j]-power[j-k])/k
        r = (power[j+k]-power[j])/k
        return abs(10*np.log10((l+1e-12)/(r+1e-12))) + 35*np.sqrt(.5*(l+r))
    pivot = min(range(3*SR, len(y)-SR, SR//40), key=seam_score)
    pivot = min(range(pivot-SR//80, pivot+SR//80), key=lambda j: abs(y[j])+abs(y[j]-y[j-1]))
    y = np.roll(y, -pivot)
    cmd = ['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','1','-i','-',
           '-bitexact','-map_metadata','-1','-c:a','libvorbis','-q:a','5',str(OUT/'shore.ogg')]
    subprocess.run(cmd, input=y.astype('<f4').tobytes(), check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-dir', type=Path, default=Path.home() / 'Sanbit-originals/audio/fuji')
    keep = parser.parse_args().source_dir
    keep.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    shore()
    heel_takes('gravel', GRAVEL, keep)
    heel_takes('leaves', LEAVES, keep)
