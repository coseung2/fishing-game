"""Caddo floodplain and meshed tree-crown study; no imagery used from the reference photos.

Use Python 3.10+, numpy, Pillow. See README. No native add-on/runtime dependency.
"""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import random
import struct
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
SPECIES = ("bald_cypress", "water_tupelo", "water_oak", "loblolly")
HEIGHT = (20.5, 16.7, 17.8, 23.0)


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


def unit(v):
    return v / max(1.e-12, np.linalg.norm(v))


def xyz(x,y,z):
    return np.array([x,y,z],dtype=float)


def basis(axis):
    u = unit(np.cross(axis, xyz(0,1,0) if abs(axis[1]) < .94 else xyz(0,0,1)))
    return u, unit(np.cross(axis,u))


class Mesh:
    def __init__(self):
        self.pos=[]; self.uv=[]; self.col=[]; self.indices=[]; self.pieces=0

    def v(self,p,uv,leaf,light,salt):
        self.pos.append(p); self.uv.append(uv)
        self.col.append([255*leaf, round(light*255), round(salt*255),255])
        return len(self.pos)-1

    def face(self,i,j,k):
        self.indices.append([i,j,k])

    def shell(self,rings,lows,highs):
        # Counterclockwise outward in glTF; Godot changes handed winding on import.
        n=len(rings[0])
        for i in range(n):
            k=(i+1)%n
            self.face(lows,rings[0][k],rings[0][i])
            self.face(highs,rings[-1][i],rings[-1][k])
        for ra,rb in zip(rings,rings[1:]):
            for i in range(n):
                k=(i+1)%n
                self.face(ra[i],ra[k],rb[k]); self.face(ra[i],rb[k],rb[i])
        self.pieces+=1

    def tube(self,path,radii,sides,rng):
        axis=unit(path[-1]-path[0]); u,v=basis(axis); rings=[]; roll=rng.uniform(-.6,.6)
        salt=rng.random()
        for j,(at,r) in enumerate(zip(path,radii)):
            ring=[]
            for i in range(sides):
                th=2*math.pi*i/sides+roll
                rr=r*(1+.11*math.sin(3*th+.7))
                pos=at+rr*(u*math.cos(th)+v*math.sin(th))
                ring.append(self.v(pos,(i/sides,j*.9),0,.6 + .25*j/(len(path)-1),salt))
            rings.append(ring)
        self.shell(rings,self.v(path[0],(.2,.2),0,.62,salt),self.v(path[-1],(.2,.2),0,.86,salt))

    def spray(self,p,d,length,width,thick,droop,rng,detail):
        # A genuinely volumetric foliage bough with tapered lobes and two open
        # notches. A folded upper spine and a hanging underside catch light from
        # the side. No quads, opposed cards, billboard or smooth sphere.
        d=unit(d)
        side=unit(np.cross(xyz(0,1,0),d))
        normal=unit(np.cross(d,side))
        roll=rng.uniform(-.42,.42)
        side,normal=side*math.cos(roll)+normal*math.sin(roll),normal*math.cos(roll)-side*math.sin(roll)
        if normal[1]<0: normal=-normal; side=-side
        salt=rng.random(); kink=rng.uniform(-.25,.25)
        front=rng.uniform(.84,1.18); back=rng.uniform(.84,1.18)
        # Order around this longitudinal axis is CCW (side x normal points along d).
        section=([(0.12,.38),(.38,1),(.53,.60),(.72,.91),(.89,.37)] if detail
                 else [(.17,.50),(.46,1),(.73,.63)])
        rings=[]
        for t,w in section:
            center=p+d*(t*length)+side*(kink*width*math.sin(math.pi*t))+xyz(0,thick*.36*math.sin(t*math.pi)-droop*t*t,0)
            off=[(front*width*w,-.24*thick*w, .69),(0,thick*w,.95),
                 (-back*width*w,-.05*thick*w,.71),(-.10*width*w,-thick*.72*w,.44)]
            rings.append([self.v(center+side*x+normal*y,(t*1.7, k*.22+salt*.19),1,lit,salt)
                          for k,(x,y,lit) in enumerate(off)])
        self.shell(rings,self.v(p,(0,.5),1,.56,salt),
                   self.v(p+d*length+xyz(0,-droop,0),(1,.5),1,.78,salt))

    def data(self):
        vs=np.asarray(self.pos,dtype="<f4"); fs=np.asarray(self.indices,dtype=np.int32)
        raw=np.cross(vs[fs[:,1]]-vs[fs[:,0]],vs[fs[:,2]]-vs[fs[:,0]])
        if np.min(np.linalg.norm(raw,axis=1)) < 1.e-7:
            raise ValueError("Degenerate geometry")
        normals=np.zeros_like(vs)
        for i in range(3): np.add.at(normals,fs[:,i],raw)
        normals/=np.linalg.norm(normals,axis=1)[:,None]
        return [vs,normals.astype("<f4"),np.asarray(self.uv,dtype="<f4"),np.asarray(self.col,dtype=np.uint8),fs.flatten().astype("<u2")]


def tree(kind,detail):
    m=Mesh(); rng=random.Random(184922+kind*379)
    h=HEIGHT[kind]
    # A flared base in flooded trees; narrower roots on the drier outer shelf.
    rad=[.055,.045,.045,.029][kind]*h; foot=[1.65,1.45,1.15,1.10][kind]; sides=7 if detail else 5
    lean=xyz(rng.uniform(-.047,.047)*h,0,rng.uniform(-.04,.04)*h)
    def spine(t): return xyz(0,t*h,0)+lean*t*t+xyz(.014*h*math.sin(t*3.2),0,.012*h*math.sin(t*4.1))
    ts=[-.010,.015,.065,.36,.60,.78,.93]
    m.tube([spine(t) for t in ts],[rad*v for v in [foot,.77,.56,.45,.32,.20,.085]],sides,rng)
    # Pinwheel boughs never form a single lid; entire sky channels are left in
    # the crown. The cypress has spreading leaders, the tupelo an uneven arch,
    # the oak a broad bifurcation and the pine irregular high emergents.
    n=[9,8,10,8][kind] if detail else [7,6,7,6][kind]
    phase=rng.uniform(0,2*math.pi)
    for i in range(n):
        q=i/max(1,n-1); a=phase+2.399963*i+rng.uniform(-.31,.31)
        sep=xyz(math.cos(a),0,math.sin(a)); tangent=xyz(-math.sin(a),0,math.cos(a))
        low=[.38,.40,.31,.47][kind]+q*[.48,.46,.48,.40][kind]
        spread=[.24,.205,.295,.21][kind]*(.7+.3*math.sin(q*math.pi))*(1-.28*q)*rng.uniform(.83,1.16)*h
        start=spine(low); mid=start+sep*spread*.54+xyz(0,spread*.18,0)
        rise=spread*([.63,1.02,.90,.45][kind]+rng.uniform(-.15,.15))
        end=start+sep*spread+tangent*spread*rng.uniform(-.16,.16)+xyz(0,rise,0)
        if detail:
            m.tube([start,mid,end],[rad*.29,rad*.19,rad*.035],4,rng)
        else:
            m.tube([start,end],[rad*.25,rad*.045],3,rng)
        na=3 if detail else 2
        for side_index in range(na):
            dev=[-.80,.65,.05][side_index]+rng.uniform(-.2,.2)
            out=unit(sep*math.cos(dev)+tangent*math.sin(dev)+xyz(0,rng.uniform(-.06,.39),0))
            at=mid*.18+end*.82 if side_index<2 else mid
            length=h*rng.uniform(.097,.164)*[1.0,1.05,1.13,1.01][kind]
            wd=length*[.39,.48,.52,.34][kind]*rng.uniform(.85,1.17)
            m.spray(at-out*length*.31,out,length*1.45,wd*1.23,
                    wd*rng.uniform(.48,.82),length*[.18,.19,.13,.28][kind],rng,detail)
    # Split the top into interleaved upper leaders instead of a round central mass.
    for i in range(3 if detail else 2):
        a=phase+.5+2.36*i; d=unit(xyz(math.cos(a),.40 if kind!=3 else .65,math.sin(a)))
        length=h*(.11 if kind!=3 else .10)
        m.spray(spine(.89+i*.016)-d*.50,d,length*1.16,length*.52,length*.41,length*.09,rng,detail)
    return m


def glb():
    blob=bytearray(); views=[]; access=[]; meshes=[]; nodes=[]
    def write(a,t,ct,tar,normalized=False):
        raw=a.tobytes(); offset=len(blob); blob.extend(raw); blob.extend(bytes((-len(blob))%4))
        views.append(dict(buffer=0,byteOffset=offset,byteLength=len(raw),target=tar))
        entry=dict(bufferView=len(views)-1,componentType=ct,count=len(a),type=t)
        if t=="VEC3": entry.update(min=a.min(axis=0).round(6).tolist(),max=a.max(axis=0).round(6).tolist())
        if normalized: entry["normalized"]=True
        access.append(entry); return len(access)-1
    for kind,id_ in enumerate(SPECIES):
        for detail,name in [(True,"grove"),(False,"distant")]:
            shape=tree(kind,detail);v,n,uv,c,ix=shape.data()
            attrs={k:write(a,t,s,34962,norm) for k,a,t,s,norm in [
                ("POSITION",v,"VEC3",5126,False),("NORMAL",n,"VEC3",5126,False),
                ("TEXCOORD_0",uv,"VEC2",5126,False),("COLOR_0",c,"VEC4",5121,True)]}
            nodes.append(dict(name=id_+"_"+name,mesh=len(meshes)))
            meshes.append(dict(name=id_+"_"+name,primitives=[dict(attributes=attrs,indices=write(ix,"SCALAR",5123,34963),mode=4)]))
    g=dict(asset=dict(version="2.0",generator="Cypress floodplain bake/1"),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],
           nodes=nodes,meshes=meshes,buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=access)
    js=json.dumps(g,separators=(",",":")).encode(); js+=b" "*((-len(js))%4)
    return struct.pack("<4sII",b"glTF",2,12+8+len(js)+8+len(blob))+struct.pack("<I4s",len(js),b"JSON")+js+struct.pack("<I4s",len(blob),b"BIN\0")+blob


def audit_shapes():
    for kind,name in enumerate(SPECIES):
        for detail in (True,False):
            shape=tree(kind,detail); rows=shape.data()
            pos=rows[0].astype(np.float64); fs=rows[-1].reshape(-1,3)
            edges={}; parent=list(range(len(pos)))
            def root(i):
                while i!=parent[i]:
                    parent[i]=parent[parent[i]]; i=parent[i]
                return i
            for face in fs:
                for ai,bi in zip(face,np.roll(face,-1)):
                    a,b=int(ai),int(bi); parent[root(a)]=root(b)
                    key=(min(a,b),max(a,b))
                    n,orientation=edges.get(key,(0,0))
                    edges[key]=(n+1,orientation+(1 if a<b else -1))
            if any(v!=(2,0) for v in edges.values()): raise ValueError("Open or non-orientable branch/crown shell")
            volumes={}
            for a,b,c in fs:
                k=root(int(a)); p,q,r=pos[[a,b,c]]-pos[k]
                volumes[k]=volumes.get(k,0.0)+np.dot(p,np.cross(q,r))/6.
            if len(volumes)!=shape.pieces or min(volumes.values())<=.000001:
                raise ValueError(f"Inside-out, collapsed or disconnected shell: {name}")
            print(f"{name:13} {('grove' if detail else 'far'):6} tri={len(fs):4} closed_solids={len(volumes):2}"
                  f" silhouette={np.round(np.ptp(pos,axis=0),2).tolist()}")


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
    for name,data in [("caddo_bare_earth.png",source(args.cache,args.offline)),("bottomland_forms.glb",glb()),(SKY,sky)]:
        path=args.output/name
        if args.check:
            if path.read_bytes()!=data: raise ValueError(f"Rebake differs: {name}")
        else:
            path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
        print(f"{name:24} {len(data):9d} {sha(data)}")
    if args.audit: audit_shapes(); sky_disc(sky)
    else:
        for k,s in enumerate(SPECIES):
            print(s,*[len(tree(k,d).indices) for d in (True,False)])


if __name__=="__main__": main()
