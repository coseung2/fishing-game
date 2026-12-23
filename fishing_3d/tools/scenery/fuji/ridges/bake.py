"""Kawaguchiko foothills: bake measured relief and a *separate* authored forest microrelief.
Run with Python 3 + NumPy/Pillow. See README.md for geographic and art transforms.
No terrain service, Python or random-number generation dependency in a shipped game.
"""
from __future__ import annotations
import argparse, concurrent.futures, hashlib, io, math, pathlib, sys, urllib.request
import numpy as np
from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[3] / "assets/photoreal/fuji/ridges"
RAYS = 512
OFFSETS = (-2, 0, 3, 6, 10, 15, 21, 28, 36, 45, 54, 64, 75, 86, 98, 111, 124, 138, 153,
           170, 188, 207, 227, 249, 273, 299, 327, 357, 389, 423, 459, 497, 537, 579, 624,
           672, 723, 777, 835, 897, 964, 1036, 1113, 1195, 1283)
EDGE = 121.0
# Camera for the reflection reference; 6782 EXIF. A surveyed skyline, not a 1:1 lakeshore.
CAM_GEO = (35.497930, 138.769066)
SUMMIT = (35.36072, 138.72743)
SPAWN = (-3.0, 12.5)
FUJI = (-40.0, -372.0)
SCALE = .142
LAKE = 831.0
M_PER_DEG = 111320.0
Z = 12
URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
UA = "FishingGame-FujiScenery/1.0 (offline build, terrain-tiles)"
SEED = 48927


def xy():
    th = np.arange(RAYS, dtype=float) * (2*math.pi/RAYS)
    dx, dz = np.sin(th), -np.cos(th)
    rim = EDGE / np.maximum(np.abs(dx), np.abs(dz))
    r = np.array(OFFSETS)[:, None] + rim
    return r*dx, r*dz


def locations(x, z):
    lat, lon = CAM_GEO
    lon_m = M_PER_DEG * math.cos(math.radians(lat))
    goal = math.atan2((SUMMIT[1] - lon)*lon_m, (SUMMIT[0] - lat)*M_PER_DEG)
    game_goal = math.atan2(FUJI[0] - SPAWN[0], -(FUJI[1] - SPAWN[1]))
    dx, dz = x-SPAWN[0], z-SPAWN[1]
    bearing = goal + np.arctan2(dx, -dz) - game_goal
    distance = np.hypot(dx, dz) / SCALE
    return lat + distance*np.cos(bearing)/M_PER_DEG, lon + distance*np.sin(bearing)/lon_m


def tiles(la, lo, cache, offline):
    # Terrarium texels have their centre half a pixel into the global grid.
    tx = (lo+180)/360*(1 << Z); ty = (1 - np.arcsinh(np.tan(np.radians(la)))/math.pi)/2*(1 << Z)
    fx, fy = tx*256-.5, ty*256-.5
    x0, x1 = int(fx.min())//256, (int(fx.max())+1)//256
    y0, y1 = int(fy.min())//256, (int(fy.max())+1)//256
    canvas = np.empty(((y1-y0+1)*256, (x1-x0+1)*256), dtype=np.float64)
    def load(pair):
        x, y = pair; path = cache/f"terrarium_{Z}_{x}_{y}.png"
        if not path.is_file():
            if offline: raise FileNotFoundError(path)
            req = urllib.request.Request(URL.format(z=Z, x=x, y=y), headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=45) as res: data=res.read()
            image = Image.open(io.BytesIO(data)); image.verify()
            if image.size != (256,256): raise ValueError(f"not Terrarium: {path}")
            path.write_bytes(data)
        data = path.read_bytes()
        rgb = np.asarray(Image.open(io.BytesIO(data)).convert("RGB"), dtype=np.float64)
        return x, y, rgb[:,:,0]*256 + rgb[:,:,1] + rgb[:,:,2]/256 - 32768, len(data), hashlib.sha256(data).hexdigest()
    pairs=[(x,y) for y in range(y0,y1+1) for x in range(x0,x1+1)]
    rows=["# tile(z/x/y) bytes sha256"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        for x,y,t,n,h in pool.map(load,pairs):
            ix,iy=(x-x0)*256,(y-y0)*256; canvas[iy:iy+256, ix:ix+256]=t
            rows.append(f"{Z}/{x}/{y} {n} {h}")
    px,py=fx-x0*256,fy-y0*256
    ix,iy=np.floor(px).astype(int),np.floor(py).astype(int); u,v=px-ix,py-iy
    heights=(canvas[iy,ix]*(1-u) + canvas[iy,ix+1]*u)*(1-v)+(canvas[iy+1,ix]*(1-u)+canvas[iy+1,ix+1]*u)*v
    return heights, "\n".join(rows)+"\n"


def relief_bitmap(x,z,elev):
    # Preserve measured metrology; no trees, extra erosion or water included in packed R/G elevations.
    code=np.rint(elev*10).astype(np.int32)
    assert code.min()>0 and code.max()<65536
    # Colour-field channels: covary warm stands and ravines with elevation/aspect.
    # They are art-directed, not sensed land-cover classifications.
    th=np.arange(RAYS)*(2*math.pi/RAYS)
    da=(np.roll(elev,-1,axis=1)-np.roll(elev,1,axis=1))/(2*2*math.pi/RAYS*np.hypot(x,z)/SCALE)
    dr=np.gradient(elev, np.array(OFFSETS)/SCALE, axis=0)
    east= np.cos(th)*da+np.sin(th)*dr
    folded=(.47 + .19*np.sin(x*.0107+z*.0083+1.4)*np.cos(z*.0063-x*.0021)
           +.13*np.sin(z*.027+x*.018+2.1)+.08*np.sin(x*.053-z*.031)
           -.31*east + .06*np.sin(z*.088+x*.069)-np.clip((elev-1150)/1900,0,.23))
    grade=np.hypot(da,dr)
    return np.uint8(np.stack([code>>8,code&255,np.rint(np.clip(folded,0,1)*255),
                              np.rint(np.clip(grade,0,1)*255)],axis=-1))


def crown_imprint(size=512):
    # Toroidal crown-height field: overlapping, asymmetric broadleaf lobes and
    # leaning conifer whorls. Only its micro-normal and shelter are used; the sun
    # and macro terrain normals still light the scene at runtime. Never a billboard.
    r=np.random.default_rng(SEED); h=np.zeros((size,size),float); group=np.zeros_like(h)
    count=0
    for k in range(280):
        cx,cy=r.uniform(0,size,2)
        broad=r.random() < .54
        angle=r.uniform(-math.pi,math.pi); radius=r.uniform(9,23)*(1 if broad else .84)
        shape=r.uniform(.66,.91); strength=r.uniform(.66,1.09)
        lobes=int(r.integers(3,7)) if broad else int(r.integers(3,5))
        side=np.array([math.cos(angle),math.sin(angle)])
        # Distinct attached lobes, rather than identical clipped spheres.
        for m in range(lobes):
            a=angle+m*2*math.pi/lobes+r.uniform(-.6,.6)
            off=radius*r.uniform(.12,.67)*(1 if broad else .48)
            px,py=cx+math.cos(a)*off,cy+math.sin(a)*off
            rad=radius*r.uniform(.58,1.0)
            xx=np.arange(math.floor(px-rad*1.4),math.ceil(px+rad*1.4)+1)
            yy=np.arange(math.floor(py-rad*1.4),math.ceil(py+rad*1.4)+1)
            dx,dy=np.meshgrid(xx-px,yy-py)
            uu=dx*side[0]+dy*side[1]; vv=-dx*side[1]+dy*side[0]
            rr=np.sqrt((uu/rad)**2+(vv/(rad*shape))**2); az=np.arctan2(vv,uu)
            rr *= 1+.11*np.cos(az*(3 if broad else 5)+a)+.055*np.cos(az*7-a)
            surf=np.maximum(1-rr**(1.52 if broad else .81),0)**(.74 if broad else .9)*strength
            ind=np.ix_(yy%size,xx%size); h[ind]=np.maximum(h[ind],surf)
            group[ind]=np.maximum(group[ind],(1 if broad else .58)*surf)
            count+=1
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*2.0
    dz=(np.roll(h,-1,0)-np.roll(h,1,0))*2.0
    return np.uint8(np.rint(np.clip(np.stack([.5-dx,.5-dz,.24+.64*np.minimum(h,1)+.12*np.minimum(group,1)],-1),0,1)*255)),count


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--cache",type=pathlib.Path,default=pathlib.Path.home()/"Sanbit-originals/dem")
    ap.add_argument("--offline", action="store_true")
    ap.add_argument("--check", action="store_true", help="compare the pinned raw hashes and final decoded texels without writing project assets")
    args=ap.parse_args()
    args.cache.mkdir(parents=True,exist_ok=True)
    x,z=xy(); elev,ledger=tiles(*locations(x,z),args.cache,args.offline)
    raw=relief_bitmap(x,z,elev); crowns,count=crown_imprint()
    a=OUT/"kawaguchi_relief.png"; b=OUT/"stand_microrelief.webp"; source=HERE/"tiles.sha256"
    if args.check:
        assert source.read_text(encoding="utf-8")==ledger, "source tiles changed"
        assert np.array_equal(np.asarray(Image.open(a).convert("RGBA")),raw)
        assert np.array_equal(np.asarray(Image.open(b).convert("RGB")),crowns)
    else:
        OUT.mkdir(parents=True,exist_ok=True)
        Image.fromarray(raw).save(a,compress_level=9)
        Image.fromarray(crowns).save(b,lossless=True,quality=100,method=6)
        source.write_text(ledger,encoding="utf-8")
    print("RAYS", RAYS, "RINGS",len(OFFSETS),"TRIANGLES", RAYS*(len(OFFSETS)-1)*2, "DEM",round(elev.min(),1),round(elev.max(),1),"LOBES",count)
    for deg in (-120,-85,-55,-35,-19,-6,0,15,38,60,90,120,180):
        i=round((deg%360)/360*RAYS)%RAYS
        incline=(elev[:,i]-LAKE)*SCALE / np.hypot(x[:,i]-SPAWN[0],z[:,i]-SPAWN[1])
        print(f"  az {deg:+4d}: survey maximum angle {np.rad2deg(np.arctan(incline.max())):.1f} deg")
    for p in (a,b):
        data=p.read_bytes(); print(p.name,len(data),hashlib.sha256(data).hexdigest())
if __name__ == "__main__": main()
