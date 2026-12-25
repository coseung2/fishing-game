"""Two pinned Poly Haven *displacement* inputs -> scalar banks for GroundPatch.
Usage: python bake_relief.py DOWNLOADED_PNG_DIR OUTPUT_DIR (Pillow, numpy, FFmpeg).
No colour-to-height inference. The RGB16 input's three full 16-bit channels must agree.
"""
import argparse, hashlib, pathlib, subprocess
import numpy as np
from PIL import Image

SRC = {"mud_forest": "844d465f5d7a51b3139410e28a7614aaa2469738144caf9e14774ca4cfb189a0",
       "brown_mud_02": "01e010e2d230f93ab4686b52d588bb74837f4e97d5dfae49f910225bfe57d7bb"}

def main(inputs,out):
    out.mkdir(parents=True,exist_ok=True)
    for name,sha in SRC.items():
        p=inputs/(name+"_disp_1k.png")
        assert hashlib.sha256(p.read_bytes()).hexdigest()==sha
        if name=="mud_forest":
            assert p.read_bytes()[24:26]==b'\x10\x02'
            b=subprocess.check_output(["ffmpeg","-v","error","-i",str(p),"-frames:v","1","-f","rawvideo","-pix_fmt","rgb48be","-"])
            rgb=np.frombuffer(b,dtype='>u2').reshape(1024,1024,3)
            assert np.max(np.ptp(rgb,axis=2))<0x100, "non-grey measurement"
            a=rgb[:,:,0]
        else:
            a=np.asarray(Image.open(p))
            assert a.dtype==np.uint8 and a.shape==(1024,1024)
        low,high=np.percentile(a,[.5,99.5])
        v=np.rint(np.clip((a.astype(float)-low)/(high-low),0,1)*255).astype('u1')
        dst=out/(name+"_height.webp")
        Image.fromarray(v).save(dst, format="WEBP",lossless=True,method=6)
        assert np.array_equal(np.asarray(Image.open(dst).convert("L")),v)
        print(name,low,high,dst.stat().st_size,hashlib.sha256(dst.read_bytes()).hexdigest())

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("originals",type=pathlib.Path);p.add_argument("out",type=pathlib.Path)
    a=p.parse_args();main(a.originals,a.out)
