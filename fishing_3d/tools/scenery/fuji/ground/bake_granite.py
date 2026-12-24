"""Bake periodic matched granite grain from four interiors of the Japanese Stone Wall CC0 scan.
CLI: python bake_granite.py ORIGINAL_2K_PNGS OUT. Needs numpy + Pillow.
No mortar or joint gets projected across the separate three-dimensional capstones.
"""
from argparse import ArgumentParser
from pathlib import Path
from hashlib import sha256
import numpy as np
from PIL import Image

HASH={"diff":"c3955e60decab93f14214e9e3da6cac32166294bdc6590fa66927756637f30e9",
"nor_gl":"c43f175a648b38cda0fe532df4dc4c20fdd30a153e3a5d8e82c2763972e874ab",
"arm":"32ff7890b9c2185c19c606246fd591e0b865b150dcf1ab039595312b5596da0c",
"disp":"e2ec410281ef1f96e320f16946f5bd5a3bce8e45ee7a2c66a4350f04a87b0cf1"}
CENTERS=[(84,93),(178,168),(287,170),(390,169)] # published scan preview drawn 520 px wide
def bake(raw,out):
    out.mkdir(parents=True,exist_ok=True)
    fields={}
    for key,val in HASH.items():
        p=raw/f"japanese_stone_wall_{key}_2k.png"
        assert sha256(p.read_bytes()).hexdigest()==val
        im=Image.open(p)
        fields[key]=np.asarray(im if key=="disp" else im.convert("RGB")).astype(float)
    N=192; pad=32; overlap=32; total=N+overlap
    y,x=np.mgrid[:N,:N]; wx=np.clip(x/overlap,0,1); wy=np.clip(y/overlap,0,1)
    wx=wx*wx*(3-2*wx);wy=wy*wy*(3-2*wy);wx=wx[:,:,None];wy=wy[:,:,None]
    make={"diff":"color","nor_gl":"normal","arm":"arm"}
    for key,name in make.items():
        dst=np.zeros((512,512,3),dtype='u1')
        for i,(cx,cy) in enumerate(CENTERS):
            xx=int(round(cx*2048/520))-total//2;yy=int(round(cy*2048/520))-total//2
            h=fields["disp"][yy:yy+total,xx:xx+total]
            assert np.percentile(h,5)>23500, "crop includes an unfilled mortar joint"
            a=fields[key][yy:yy+total,xx:xx+total]
            a00=a[y,x];a01=a[y,x+np.minimum(N,N+overlap-1-x)];a10=a[y+np.minimum(N,N+overlap-1-y),x];a11=a[y+np.minimum(N,N+overlap-1-y),x+np.minimum(N,N+overlap-1-x)]
            patch=(a00*wx+a01*(1-wx))*wy+(a10*wx+a11*(1-wx))*(1-wy)
            if key=="nor_gl":
                v=patch/127.5-1;v/=np.maximum(np.linalg.norm(v,axis=2,keepdims=True),1e-6);patch=(v+1)*127.5
            b=np.pad(np.rint(np.clip(patch,0,255)).astype('u1'),((pad,pad),(pad,pad),(0,0)),mode='wrap')
            rr=i//2*256;cc=i%2*256;dst[rr:rr+256,cc:cc+256]=b
        p=out/f"bank_granite_{name}.webp"
        Image.fromarray(dst).save(p,"WEBP",lossless=True,method=6)
        assert np.array_equal(dst,np.asarray(Image.open(p).convert("RGB")))
        print(p.name,p.stat().st_size,sha256(p.read_bytes()).hexdigest())

if __name__=="__main__":
    p=ArgumentParser();p.add_argument("raw",type=Path);p.add_argument("out",type=Path)
    a=p.parse_args();bake(a.raw,a.out)
