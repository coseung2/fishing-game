"""Independently measure final decoded waveforms; no loudspeaker assessment."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import numpy as np
from scipy.signal import resample_poly
SR=32000
ROOT=Path(__file__).resolve().parents[4]/'assets/photoreal/amazon_blackwater/life'
def db(q): return 20*np.log10(max(float(q),1e-12))
def rms(x):return db(np.sqrt(np.mean(x*x)))
def run(root):
    tracks=sorted(list(root.glob('*.ogg'))+list(root.glob('*.wav')))
    assert len(tracks)==13
    total=0;top=-99; sig=[]
    for p in tracks:
        buf=subprocess.check_output(['ffmpeg','-v','error','-i',str(p),'-ac','1','-ar',str(SR),'-f','f32le','-'])
        x=np.frombuffer(buf,'<f4').astype('f8');dur=len(x)/SR
        peak=db(np.max(np.abs(resample_poly(x,4,1)))); top=max(peak,top);total+=p.stat().st_size
        assert np.all(np.isfinite(x)) and peak < -1.0 and -30<rms(x)<-16
        line=f'{p.name:16s} {dur:6.3f}s; RMS {rms(x):6.2f} dBFS, true peak {peak:6.2f} dBTP'
        sidecar=(root/(p.name+'.import')).read_text()
        if p.stem in ['channel','raft_lap','forest_far','forest_west','forest_east']:
            e=db(abs(x[0]-x[-1])); normal=db(np.quantile(abs(np.diff(x)),.95))
            gap=abs(rms(x[:SR//2])-rms(x[-SR//2:]))
            assert e < normal+3.0 and gap<2.5 and 'loop=true' in sidecar, (p.name,e,normal,gap)
            line+=f'; loop jump {e:.2f} vs P95 {normal:.2f} dBFS, 0.5s sides differ {gap:.2f} dB'
        elif p.suffix=='.wav':
            assert .20<dur<.36 and abs(x[0])<.03 and abs(x[-1])<.03
            assert 'compress/mode=0' in sidecar
        else: assert 'loop=false' in sidecar
        sig.append(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name); print(line)
    print(f'{len(tracks)} recordings {total} bytes; maximum true peak {top:.2f} dBTP')
    return sig
if __name__=='__main__':
    q=argparse.ArgumentParser();q.add_argument('--directory',type=Path,default=ROOT);q.add_argument('--manifest',type=Path);n=q.parse_args()
    lines=run(n.directory)
    if n.manifest:n.manifest.write_text('\n'.join(lines)+'\n')
