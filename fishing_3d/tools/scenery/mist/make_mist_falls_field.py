#!/usr/bin/env python3
"""Mist Falls: deterministic tileable data texture, not artwork from a photo.
Input: the seed and size below. R long ropes; G entrained pockets; B broken
foam rims; A signed lateral ripple slope. All fields and warps are toroidal.
Usage: python make_mist_falls_field.py output.png (numpy scipy Pillow)."""
import sys
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image
SIZE, SEED = 512, 7042163
def make():
    rng=np.random.Generator(np.random.PCG64(SEED)); h=SIZE
    y,x=np.mgrid[0:h,0:h].astype(float)
    def field(sy,sx):
        a=gaussian_filter(rng.standard_normal((h,h)),(sy,sx),mode='wrap')
        return (a-a.mean())/max(a.std(),1e-8)
    def displace(a,dx,dy):
        return map_coordinates(a, np.stack((y+dy, x+dx)),order=3,mode='grid-wrap',prefilter=True)
    def unit(a): return np.clip(.5+.205*a,0,1)
    warp=field(28,31)*9+field(8,13)*2
    eddy=displace(.58*field(8,12)+.28*field(3.2,5.3)+.33*field(23,32),warp,field(25,28)*11)
    streak=displace(.52*field(20,2.9)+.22*field(9,1.4)+.26*field(38,7.4),warp,field(19,22)*4.)
    crest=displace(field(8.5,8.2),warp*.65,field(21,18)*9)
    bubble=np.exp(-np.square(crest*3.8))
    slope=(np.roll(streak,-1,axis=1)-np.roll(streak,1,axis=1))
    return np.uint8(np.rint(np.stack((unit(streak*1.39),unit(eddy*1.66),
        np.clip(.17+.54*bubble+.23*unit(field(4.,3.5)),0,1),unit(slope/(slope.std()+1e-9))),axis=2)*255))
if __name__=='__main__':
    out=Path(sys.argv[1]);out.parent.mkdir(parents=True,exist_ok=True)
    Image.fromarray(make()).save(out,compress_level=9,optimize=False)
