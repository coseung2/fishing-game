"""Caddo floodplain relief and sky; its trees are the bayou's own far meshes (../trees).

Use Python 3.10+, numpy, Pillow. See README. No native add-on/runtime dependency.
"""
import argparse
import hashlib
import io
from pathlib import Path
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image

OUTPUT = Path(__file__).resolve().parents[4] / "assets/photoreal/cypress/ridges"
DEM_BASE = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"
DEM_QUERY = {"bbox": "-10477900,3856469,-10476222,3858147", "bboxSR": "3857", "imageSR": "3857",
             "size": "257,257", "format": "tiff", "pixelType": "F32", "interpolation": "RSP_BilinearInterpolation",
             "renderingRule": '{"rasterFunction":"None"}', "f": "image"}
DEM_URL = DEM_BASE + "?" + urllib.parse.urlencode(DEM_QUERY)
GRID_HASH = "dd2baac428a580eb88fa19f83d707c7eece934ab98b7b89afe0c09cdcb57f48e"  # Float32 samples; the service may rewrite TIFF metadata.
SKY = "autumn_field_puresky_2k.hdr"
SKY_URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/" + SKY
SKY_HASH = "c54d0b38c90417419f83ed695c56f47675565536b0d3aa9a023a7472a70ed844"


def sha(b):
    return hashlib.sha256(b).hexdigest()


def fetch(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "FishingGame-Caddo-bake/1"}), timeout=50).read()


def source(cache, offline):
    path = cache / "caddo_f32.tif"
    if not path.exists():
        if offline:
            raise FileNotFoundError(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(fetch(DEM_URL))
    with Image.open(path) as im:
        a = np.array(im)
        if im.mode != "F" or a.shape != (257, 257) or not np.isfinite(a).all():
            raise ValueError("Expected USGS 257² Float32 bare-earth terrain, not a rendered image.")
    decoded = sha(np.asarray(a, "<f4").tobytes())
    if decoded != GRID_HASH:
        raise ValueError(f"USGS source changed: {decoded}; do not silently regenerate another surface.")
    out = io.BytesIO()
    Image.fromarray(np.rint((a - 51.5) * 32).astype(np.uint8)).save(out, "PNG", optimize=False, compress_level=9)
    return out.getvalue()


def sky_disc(data):
    stream=io.BytesIO(data)
    while stream.readline().strip(): pass
    sy,h,sx,w=stream.readline().split()
    assert sy==b"-Y" and sx==b"+X"
    h,w=int(h),int(w)
    # Only the sky half is needed. Keep the original linear RGBE luminance,
    # not the white plateau of a tonemapped PNG.
    row=np.empty((w,4),dtype=np.uint8); brightest=(-1.,0,0)
    for y in range(h//2):
        if stream.read(4)!=bytes([2,2,w>>8,w&255]): raise ValueError("Unexpected RGBE scanline")
        for c in range(4):
            x=0
            while x<w:
                v=stream.read(1)[0]
                if v>128:
                    count=v-128; row[x:x+count,c]=stream.read(1)[0]
                else:
                    count=v; row[x:x+count,c]=np.frombuffer(stream.read(count),dtype=np.uint8)
                if count==0 or x+count>w: raise ValueError("Invalid RGBE run")
                x+=count
        rgb=np.ldexp(row[:,:3].astype(np.float32),row[:,3:].astype(np.int16)-136)
        lum=rgb @ [.2126,.7152,.0722]
        x=int(lum.argmax())
        if lum[x]>brightest[0]: brightest=(float(lum[x]),x,y)
    _,x,y=brightest
    if (w,h,x,y)!=(2048,1024,1230,346): raise ValueError("HDR sun changed")
    print(f"HDR disc ({x+.5:.1f},{y+.5:.1f}) el={90-(y+.5)*180/h:.6f}° u-bearing={(x+.5)*360/w:.6f}°")


def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument("--cache",required=True,type=Path)
    p.add_argument("--output",type=Path,default=OUTPUT); p.add_argument("--offline",action="store_true")
    p.add_argument("--check",action="store_true"); p.add_argument("--audit",action="store_true"); args=p.parse_args()
    args.cache.mkdir(parents=True,exist_ok=True)
    s = args.cache / SKY
    if not s.exists() and not args.offline: s.write_bytes(fetch(SKY_URL))
    sky = s.read_bytes()
    if sha(sky) != SKY_HASH: raise ValueError("The pinned Poly Haven sky source has changed.")
    for name,data in [("caddo_bare_earth.png",source(args.cache,args.offline)),(SKY,sky)]:
        path=args.output/name
        if args.check:
            if path.read_bytes()!=data: raise ValueError(f"Rebake differs: {name}")
        else:
            path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
        print(f"{name:24} {len(data):9d} {sha(data)}")
    if args.audit: sky_disc(sky)


if __name__=="__main__": main()
