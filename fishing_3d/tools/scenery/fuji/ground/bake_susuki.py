"""Original Miscanthus sinensis for a late-autumn Japanese lakeshore; no cards or source scans.
Bake once, never in game. Python 3 + NumPy; glTF 2.0, Y up, metres, CCW.
python bake_susuki.py OUTPUT.glb
"""
import argparse
import json
import math
import random
import struct
from pathlib import Path
import numpy as np

UP = np.array([0., 1., 0.])
TAU = math.tau
SEEDS = (377611, 377624, 377646)


def unit(v):
    return v / max(np.linalg.norm(v), 1e-12)


def heading(a):
    return np.array([math.cos(a), 0., math.sin(a)])


class Slices:
    """Connected closed sections, with nonzero thickness even at an edge-on viewing angle."""
    def __init__(self):
        self.p, self.col, self.uv, self.tris = [], [], [], []

    def sweep(self, centres, widths, depths, side, sides, base, end, organ, fold=False):
        # Profile coordinates may be extremely small at an awn tip, but never repeat.
        first = len(self.p)
        for j, c in enumerate(centres):
            a = unit(centres[min(j+1, len(centres)-1)] - centres[max(0, j-1)])
            across = unit(side - np.dot(side, a)*a)
            thick = np.cross(a, across)
            t = j / (len(centres)-1)
            for k in range(sides):
                cs, sn = math.cos(TAU*k/sides), math.sin(TAU*k/sides)
                ridge = (1 - abs(cs)) * .48 if fold else 0.
                self.p.append(c + across*cs*widths[j] + thick*(sn+ridge)*depths[j])
                pigment = np.array(base)*(1-t) + np.array(end)*t
                if fold:
                    pigment *= .83 + .17*(1-abs(cs)) + max(0., sn)*.08  # pale keel
                self.col.append((*np.clip(pigment, 0., 1.), organ))
                self.uv.append((.5+.5*cs, t))
        for j in range(len(centres)-1):
            for k in range(sides):
                h = (k+1)%sides
                p = first+j*sides
                self.tris.extend(((p+k,p+h,p+sides+h), (p+k,p+sides+h,p+sides+k)))
        for endj,flip in ((0,True),(len(centres)-1,False)):
            p = first + endj*sides
            # Fan about a separate central vertex: avoid triangles sharing the same tip.
            mid = len(self.p)
            self.p.append(np.mean(self.p[p:p+sides], axis=0))
            self.col.append(self.col[p])
            self.uv.append((.5, endj/(len(centres)-1)))
            for k in range(sides):
                h = (k+1)%sides
                self.tris.append((mid, p+h if flip else p+k, p+k if flip else p+h))

    def grain(self, a, b, radius, side, base, tip):
        # A pointed three-sided grain, six opaque faces; always has depth.
        dir_ = unit(b-a)
        cross = unit(side-np.dot(side,dir_)*dir_)
        normal = np.cross(dir_,cross)
        p=len(self.p)
        self.p.extend([a,b])
        self.col.extend([(*base,.94),(*tip,.94)])
        self.uv.extend([(0.5,0.),(.5,1.)])
        for n in range(3):
            ang=TAU*n/3
            self.p.append((a*.52+b*.48)+radius*(math.cos(ang)*cross+.7*math.sin(ang)*normal))
            self.col.append((*((base+tip)*.5),.94))
            self.uv.append((n*.5,.55))
        for n in range(3):
            k=p+2+n; h=p+2+(n+1)%3
            self.tris.extend(((p,h,k),(p+1,k,h)))

    def arrays(self):
        p, f = np.asarray(self.p), np.asarray(self.tris)
        face = np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
        assert np.min(np.linalg.norm(face,axis=1))>1e-12, "degenerate organ"
        # Every side of a shell has exactly one opposite neighbour; a naked
        # card, duplicate face, broken winding or open seam fails the bake.
        edges = np.concatenate([f[:, [0,1]], f[:, [1,2]], f[:, [2,0]]],axis=0)
        undirected = np.sort(edges,axis=1)
        _, inverse, count = np.unique(undirected,axis=0,return_inverse=True,return_counts=True)
        sign = np.where(edges[:,0] < edges[:,1], 1, -1)
        assert (count==2).all() and not np.any(np.bincount(inverse,weights=sign)), "open/reversed shell"
        n = np.zeros_like(p)
        for k in range(3):
            np.add.at(n,f[:,k],face)
        n /= np.linalg.norm(n,axis=1).reshape(-1,1)
        assert np.isfinite(n).all()
        return p.astype('<f4'), n.astype('<f4'), np.rint(np.asarray(self.col)*255).astype('u1'), np.asarray(self.uv,dtype='<f4'), f.astype('<u2').ravel()


def clump(seed, lod):
    rng = random.Random(seed)
    m = Slices()
    stems = 5 + seed%3
    for s in range(stems):
        g = random.Random(rng.randrange(1<<30))
        angle = TAU*s/stems + g.uniform(-.30,.30)
        out, side = heading(angle), heading(angle+TAU/4)
        h = g.uniform(.98,1.56)
        root = g.uniform(.035,.12)*out + g.uniform(-.045,.045)*side - .018*UP
        lean, skew = g.uniform(.095,.36), g.uniform(-.08,.08)
        def culm(t):
            return root + UP*h*t + out*lean*t**1.8 + side*skew*t**2
        ts = np.linspace(0,1, 9 if not lod else 5)
        m.sweep([culm(t) for t in ts], [.0024*(1-.62*t) for t in ts], [.0024*(1-.62*t) for t in ts], side, 6 if not lod else 4,
                [.065,.085,.03], [.34,.25,.095], .12)
        # Staggered leaves fold along the midrib, taper and droop independently.
        for k in range(5):
            u=g.uniform(.11,.23)+.13*k; aa=angle+k*2.399+g.uniform(-.4,.4)
            dr, lr=heading(aa),heading(aa+TAU/4); start=culm(u)
            width=g.uniform(.0065,.013); extent=g.uniform(.28,.55)*(1-.16*u)
            rise=g.uniform(.33,.69); fall=g.uniform(.38,.83); twist=g.uniform(-.08,.08)
            amber=g.uniform(.55,1.) if k<2 else g.uniform(.1,.7)
            if (lod and k==1) or (lod==2 and k==3): continue
            tvals=np.linspace(0,1, 8 if not lod else (5 if lod==1 else 3))
            mids=[start+dr*(extent*t**1.35)+UP*extent*(rise*math.sin(math.pi*t*.8)-fall*t*t)+lr*twist*t*t for t in tvals]
            ww=[width*(.045+.955*max(0.,math.sin(math.pi*(.14+.86*t)))**.73) for t in tvals]
            colour=np.array([.043,.072,.021]) + np.array([.105,.045,.014])*amber
            m.sweep(mids,ww,[max(.00032, w*.26) for w in ww],lr,6 if not lod else 4,
                    colour, np.array([.30,.215,.078])*(.77+amber*.21), .34, True)
        # A loose plume: open, arching racemes, not a solid brush. Both LODs
        # sample the same spike/branch placements, so the overall outline survives.
        head=culm(.98); pan=g.uniform(.24,.34)
        axis=unit(UP*.90+out*.42)
        for j in range(9):
            rg=random.Random(seed*10000+s*130+j)
            u=j/9; aa=angle+j*2.399+rg.uniform(-.3,.3)
            dr=heading(aa); lr=heading(aa+TAU/4)
            base=head+axis*pan*(.16+.68*u)
            reach=pan*rg.uniform(.50,.86)*(1-.65*u)
            def branch(t):
                return base+dr*reach*t**1.05 + axis*pan*(.79-.28*u)*t - UP*pan*.27*t*t
            if (lod and j in (2,5)) or (lod==2 and j in (1,6)): continue
            rs=np.linspace(0,1,4 if not lod else 3)
            m.sweep([branch(t) for t in rs], [.0011*(1-.62*t) for t in rs], [.0011*(1-.62*t) for t in rs],
                    lr, 4 if not lod else 3, [.22,.14,.075],[.52,.40,.22],.62)
            for l in range(1,9):
                r2=random.Random(seed+s*6700+j*150+l)
                if (lod and l%2 and l!=1) or (lod==2 and l not in (2,8)): continue
                t=(l+r2.uniform(-.23,.13))/9.
                origin=branch(t); sign=1. if l%2 else -1.
                length=r2.uniform(.024,.049)*(1-.23*t)
                sprig=unit(axis*r2.uniform(.32,.95)+dr*r2.uniform(.5,1.3)+lr*sign*r2.uniform(.6,1.3))
                middle=origin+sprig*length*.49
                tip=origin+sprig*length+UP*length*.16
                radius=r2.uniform(.0012,.0023)*(1.23 if lod else 1.)
                halo=r2.uniform(.64,1.05)
                if lod:
                    m.grain(origin,tip,radius*(1.2 if lod==1 else 1.7),lr, np.array([.30,.208,.103])*halo,np.array([.72,.60,.38])*halo)
                    continue
                m.sweep([origin,middle,tip], [radius*.30,radius,.00016],[radius*.29,radius*.69,.00014],
                        lr,3 if lod else 4, np.array([.30,.208,.103])*halo,np.array([.72,.60,.38])*halo,.94)
    return m


def write(dst):
    blob=bytearray(); access=[]; views=[]; meshes=[]; nodes=[]
    def add(a,typ,kind,target,bounds=False):
        while len(blob)%4: blob.append(0)
        raw=a.tobytes(); vi=len(views); start=len(blob); blob.extend(raw)
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(raw),target=target))
        v=dict(bufferView=vi,componentType=kind,count=len(a),type=typ)
        if bounds: v.update(min=a.min(0).tolist(),max=a.max(0).tolist())
        if kind==5121: v['normalized']=True
        access.append(v);return len(access)-1
    for k,seed in enumerate(SEEDS):
        for lod in (0,1,2):
            p,n,c,uv,f=clump(seed,lod).arrays()
            assert len(p)<65535
            attr={key:add(a,typ,kind,34962,key=='POSITION') for key,a,typ,kind in
                  [('POSITION',p,'VEC3',5126),('NORMAL',n,'VEC3',5126),('COLOR_0',c,'VEC4',5121),('TEXCOORD_0',uv,'VEC2',5126)]}
            name=f'susuki_{k}_l{lod}'
            meshes.append(dict(name=name,primitives=[dict(attributes=attr,indices=add(f,'SCALAR',5123,34963),mode=4)]))
            nodes.append(dict(name=name,mesh=len(meshes)-1))
            print(name,len(p),'vertices',len(f)//3,'triangles',np.round(p.min(0),3),np.round(p.max(0),3))
    doc=dict(asset=dict(version='2.0',generator='Fuji bake_susuki.py'),scene=0,
             scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,
             buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=access)
    j=bytearray(json.dumps(doc,separators=(',',':')).encode())
    while len(j)%4: j.append(32)
    while len(blob)%4:blob.append(0)
    total=12+8+len(j)+8+len(blob)
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+blob)


if __name__=='__main__':
    ap=argparse.ArgumentParser(); ap.add_argument('out',type=Path); write(ap.parse_args().out)
