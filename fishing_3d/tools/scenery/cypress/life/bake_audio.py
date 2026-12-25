"""A/B-repeatable Caddo sound edit. Field recordings throughout; no synthesised animals.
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
OUT = GAME/'assets/photoreal/cypress/life'
# Source URL, byte length, SHA-256. Freesound's documented public HQ MP3 is the input.
SOURCES = {
    'water.mp3': ('https://cdn.freesound.org/previews/573/573163_97550-hq.mp3',2038464,'915e37f389c9ffa74a58e66170e18385d1d6496a1bddd72e07a1cf935b043694'),
    'bugs.mp3': ('https://cdn.freesound.org/previews/475/475261_9786444-hq.mp3',915936,'950b9ba6337e2d5194e6340ca5f50d7e119c716cd06541999f49179464681022'),
    'bull.mp4': ('https://usgs-ocapsv2-public-input-media.s3.us-west-2.amazonaws.com/assets/palladium/production/s3fs-public/media/video/Bullfrog.mp4',595764,'ecef1fcacf8c3ff7366c0886ee15a8356ee51032246f44a632a4e059680fdbc5'),
    'egret.ogg': ('https://upload.wikimedia.org/wikipedia/commons/8/89/Great_Egret_%28Ardea_alba_alba%29_call.ogg',84462,'7d568b9880bf590a17ae93b530392755bb74c6754e816fa36b7075439623f851'),
    '1845.wav': ('https://bigsoundbank.com/UPLOAD/bwf-en/1845.wav',888198,'e1eb819b6566a1c29a9c12540b3ad0553e146d528a4270e92ffbf1732748fa47'),
    '0495.wav': ('https://bigsoundbank.com/UPLOAD/bwf-en/0495.wav',918852,'1fc9a1686e1441cb17c317943208aba4fa2e084f6281b9759d2da64e6fe6de25'),
}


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
    wet=take_source(root,'water.mp3',(68,6600))
    # Different, nonoverlapping passages. No doubled identical surf at the dock.
    vorbis(out,'open_water.ogg',balanced(loop(wet,4.0,31.8,2.4),-25.5,.39))
    vorbis(out,'piles.ogg',balanced(loop(wet,42.0,23.4,2.8),-23.0,.39))
    bugs=take_source(root,'bugs.mp3',(970,12100))
    vorbis(out,'katydids.ogg',balanced(loop(bugs,2.1,32.2,3.0),-24.5))
    for source,clips,band,target in [
        ('bull.mp4', [('bullfrog_1',1.055,1.97),('bullfrog_2',3.49,5.91)], (60,4500),-22),
        ('egret.ogg',[('egret_pass',.78,2.92)],(260,7200),-22.5),
    ]:
        x=take_source(root,source,band)
        for key,lo,hi in clips: vorbis(out,key+'.ogg',balanced(shot(x,lo,hi),target))
    for source,label,spans,band,target in [
        ('1845.wav','plank',[(.306,.557),(.941,1.222),(1.568,1.825),(4.015,4.281)],(65,9000),-21.5),
        ('0495.wav','mud',[(.514,.829),(1.947,2.250),(3.272,3.602),(7.107,7.420)],(75,8700),-22.6),
    ]:
        x=take_source(root,source,band)
        for i,(lo,hi) in enumerate(spans,1):
            y=balanced(shot(x,lo,hi),target,.59)
            wav(out/f'{label}_{i}.wav',SR,np.rint(y*32767).astype('<i2'))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--sources',type=Path,default=Path.home()/'Sanbit-originals/audio/cypress')
    p.add_argument('--output',type=Path,default=OUT)
    a=p.parse_args(); bake(a.sources,a.output)
