"""Reproducible Rio Negro field edit. No synthesized wildlife or music added;
the separate local source whose recordist reports distant music is excluded.
Needs Python 3, NumPy, SciPy, FFmpeg with libvorbis. Sources remain outside the project.
"""
import argparse
import hashlib
from pathlib import Path
import subprocess
import urllib.request

import numpy as np
from scipy.io.wavfile import write as wav
from scipy.signal import butter, sosfiltfilt

SR = 32_000
GAME = Path(__file__).resolve().parents[4]
OUT = GAME/'assets/photoreal/amazon_blackwater/life'
# Source URL, byte length, SHA-256. Freesound's documented public HQ MP3 is the input.
SOURCES = {'anavilhanas_forest.mp3': ('https://cdn.freesound.org/previews/826/826473_12698134-hq.mp3', 5397120, 'fc7d4471b885731643d08599d4128a7941b074c3e3078f47c69b817611130415'), 'dry_sand.mp3': ('https://cdn.freesound.org/previews/376/376797_6128004-hq.mp3', 597216, '866481beb18b7ed4950e01d67ba8f9a9ecf6cf19eec6fc61c70091c8d2c84c33'), 'quiet_river_lap.mp3': ('https://cdn.freesound.org/previews/577/577323_97550-hq.mp3', 1740576, 'a2f8f75a5048f8c28abc8dbb42e1c6607c2d4b811866d9d707d51006bd469470'), 'pontoon_wood.wav': ('https://bigsoundbank.com/UPLOAD/bwf-en/1845.wav', 888198, 'e1eb819b6566a1c29a9c12540b3ad0553e146d528a4270e92ffbf1732748fa47')}


def take_source(root, name, band):
    url, size, digest = SOURCES[name]
    path = root/name
    if not path.exists():
        req = urllib.request.Request(url, headers={'User-Agent': 'EveningAngler asset-bake'})
        with urllib.request.urlopen(req, timeout=50) as response:
            value = response.read(size+1)
        if len(value) != size or hashlib.sha256(value).hexdigest() != digest:
            raise ValueError('Unexpected download: '+name)
        path.write_bytes(value)
    value = path.read_bytes()
    if len(value) != size or hashlib.sha256(value).hexdigest() != digest:
        raise ValueError('Different source: '+name)
    buf = subprocess.check_output(['ffmpeg','-v','error','-i',str(path),'-map','0:a:0','-ac','1','-ar',str(SR),'-f','f32le','-'])
    x = np.frombuffer(buf, '<f4').astype(np.float64)
    return sosfiltfilt(butter(3, band, btype='bandpass',fs=SR, output='sos'), x)


def balanced(x, rms_db, ceiling=.58):
    # Soft ceiling, only for outlying waveform crests; detect actual decoded true peaks in check_audio.py.
    def shape(gain):
        y = x*gain
        a = np.abs(y); k = ceiling*.56; p = a > k
        y[p] = np.sign(y[p])*(k+(ceiling-k)*(-np.expm1(-(a[p]-k)/(ceiling-k))))
        return y
    goal = 10**(rms_db/20)
    a,b=0,goal/(np.sqrt(np.mean(x*x))+1e-15)*4
    for _ in range(21):
        mid=(a+b)/2
        if np.sqrt(np.mean(shape(mid)**2)) < goal: a=mid
        else: b=mid
    return shape((a+b)/2)


def loop(x, start, duration, blend):
    n, k = round(duration*SR), round(blend*SR)
    seg = x[round(start*SR):round(start*SR)+n+k]
    assert len(seg)==n+k
    y = seg[:n].copy()
    t = np.linspace(0,np.pi/2,k)
    y[:k] = seg[n:]*np.cos(t) + seg[:k]*np.sin(t)
    # Move Vorbis packet boundary to a quiet natural crossing of similar energy on either side.
    e=np.r_[0,np.cumsum(y*y)]; h=SR//2
    def score(i):
        l=(e[i]-e[i-h])/h; r=(e[i+h]-e[i])/h
        return abs(10*np.log10((l+1e-15)/(r+1e-15))) + 36*np.sqrt((l+r)/2)
    q=min(range(k+h,n-h,SR//40),key=score)
    q=min(range(q-SR//100,q+SR//100),key=lambda i:abs(y[i])+abs(y[i]-y[i-1]))
    return np.roll(y,-q)


def shot(x, begin, end):
    y=x[round(begin*SR):round(end*SR)].copy()
    n=round(.010*SR); m=round(.035*SR)
    y[:n] *= np.sin(np.linspace(0,np.pi/2,n))**2
    y[-m:] *= np.cos(np.linspace(0,np.pi/2,m))**2
    return y


def vorbis(out, name, y):
    subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','f32le','-ac','1','-ar',str(SR),'-i','-',
        '-map_metadata','-1','-bitexact','-c:a','libvorbis','-q:a','5',str(out/name)],input=y.astype('<f4').tobytes(),check=True)


def bake(root,out):
    root.mkdir(parents=True,exist_ok=True); out.mkdir(parents=True,exist_ok=True)
    water=take_source(root,'quiet_river_lap.mp3',(64,7800))
    woods=take_source(root,'anavilhanas_forest.mp3',(120,11800))
    # Different crops, deliberately no repeated simultaneous phrase at two bearings.
    for x,key,start,dur,blend,level in [
        (woods,'forest_far',12.,32.,2.4,-25.5),
        (woods,'forest_west',73.,34.,2.9,-24.8),
        (woods,'forest_east',158.,33.,2.6,-26.),
        (water,'channel',1.3,24.,1.5,-25.4),
        (water,'raft_lap',30.2,22.,1.9,-23.5),
    ]: vorbis(out,key+'.ogg',balanced(loop(x,start,dur,blend),level,.40))
    for source,kind,windows,band,gain in [
        ('pontoon_wood.wav','raft',[(.282,.539),(1.537,1.817),(2.700,2.995),(4.608,4.905)],(70,8350),-21.8),
        ('dry_sand.mp3','sand',[(8.844,9.136),(13.748,14.064),(15.611,15.921),(18.666,18.973)],(120,8150),-23.4),
    ]:
        x=take_source(root,source,band)
        for i,(t0,t1) in enumerate(windows,1):
            y=balanced(shot(x,t0,t1),gain,.50)
            wav(out/f'{kind}_{i}.wav',SR,np.rint(y*32767).astype('<i2'))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--sources',type=Path,default=Path.home()/'Sanbit-originals/audio/amazon_blackwater')
    p.add_argument('--output',type=Path,default=OUT)
    a=p.parse_args(); bake(a.sources,a.output)
