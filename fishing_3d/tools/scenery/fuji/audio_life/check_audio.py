"""Verify the distributable signals after decoding; numbers are dBFS, not a listening test."""
import argparse
from hashlib import sha256
from pathlib import Path
import subprocess

import numpy as np
from scipy.signal import resample_poly

OUT = Path(__file__).resolve().parents[4] / 'assets/photoreal/fuji/audio_life'
NAMES = ['shore.ogg'] + [f'{surface}_{i}.wav' for surface in ('gravel','leaves') for i in range(1,5)]
SR = 32000


def db(x): return 20*np.log10(max(float(x), 1e-12))
def rms(y): return db(np.sqrt(np.mean(y*y)))


def verify(path):
    y = np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(path),'-ac','1','-ar',str(SR),'-f','f32le','-']),'<f4')
    true_peak = db(np.abs(resample_poly(y,4,1)).max())
    assert true_peak < -2.0 and np.all(np.isfinite(y)) and abs(y.mean()) < .003
    if path.suffix == '.ogg':
        assert abs(len(y)/SR - 26.4)<.008
        jump = abs(y[0] - y[-1])
        ref = np.percentile(abs(np.diff(np.r_[y[-SR//4:],y[:SR//4]])),95)
        assert jump <= ref * 1.3, 'wrap louder than ordinary sample-to-sample transitions'
        before, after = rms(y[-SR//2:]), rms(y[:SR//2])
        assert abs(before - after) < 1.5, 'gain discontinuity across the loop'
        print(f'loop wrap {db(jump):.2f} dBFS; near seam p95 slope {db(ref):.2f}; 500ms rms {before:.2f}/{after:.2f}')
    else:
        assert .19 < len(y)/SR < .22
        assert max(abs(y[0]),abs(y[-1])) < 1/32767
        assert -24.2 < rms(y) < -22.1
    return f'{path.name:16s} {path.stat().st_size:7d} B  {len(y)/SR:7.3f} s  {rms(y):6.2f} rms  {true_peak:6.2f} dBTP   {sha256(path.read_bytes()).hexdigest()}'


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--dir',type=Path,default=OUT)
    args = parser.parse_args()
    print('sample level/true peak after decode (4x oversampling); no device gain or RTX measurement')
    for name in NAMES: print(verify(args.dir / name))
