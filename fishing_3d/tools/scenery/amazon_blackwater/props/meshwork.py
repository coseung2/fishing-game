#!/usr/bin/env python3
"""Bake the Rio Negro waterfront's original, metre-scale joinery. No downloads or scene RNG.
Python 3 + numpy. Writes editable Wavefront geometry (not an encoded binary);
Godot imports it to ArrayMesh and precomputes LODs. Surface slots bind to the
project's existing CC0 scans at runtime. Axes and pivots are Godot Y-up, -Z north.
"""
from __future__ import annotations
import argparse, collections, math, pathlib, hashlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[4]  # fishing_3d
DEST = ROOT / 'assets/photoreal/amazon_blackwater/props'
MATS = ('deck','hewn','dark','teal','ochre','oxide','hull','white','blue','iron','rope','palm','palm_old','hammock','glass')
PI = math.pi
X, Y, Z = np.eye(3)
def v(a): return np.asarray(a, dtype=float)
def unit(a):
    l=np.linalg.norm(a)
    if l < 1e-9: raise ValueError(f'zero direction: {a}')
    return a/l
def f(n):
    n = round(n, 5)
    return '0' if abs(n)<.000005 else f'{n:.5f}'.rstrip('0').rstrip('.')
def rect(w,h,b):
    x,y=w/2,h/2
    b=min(b,.82*x,.82*y)
    return v([(-x+b,-y),(x-b,-y),(x,-y+b),(x,y-b),(x-b,y),(-x+b,y),(-x,y-b),(-x,-y+b)])
def oval(w,h,n,phase=0):
    a=np.arange(n)*(2*PI/n)+phase
    return np.stack((w/2*np.cos(a),h/2*np.sin(a)),axis=-1)
def sections(size,n):
    a=np.array(size,float)
    return np.tile(a,(n,1)) if a.ndim==1 else a
class Model:
    def __init__(self,name):
        self.name=name; self.parts=0; self.faces=collections.defaultdict(list)
        self._part_faces=[]; self.ranges=[]; self.uv0=(0.,0.)
    def begin(self):
        self.parts+=1
        # Different patches of the scan; same immutable recipe on every bake.
        self.uv0=np.array(((self.parts*.61803399)%1,(self.parts*.75487767)%1))
        self._part_faces=[]
        self.ranges.append(self._part_faces)
    def tri(self,mat,ps,us,out,ns=None):
        ps=np.array(ps); us=np.array(us)+self.uv0
        flat=np.cross(ps[1]-ps[0],ps[2]-ps[0]); area=np.linalg.norm(flat)
        if area < 1e-12: raise ValueError(f'{self.name} {mat}: zero triangle')
        order=[0,1,2]
        if flat @ out<0: flat *= -1; order=[0,2,1]
        if ns is None: ns=[flat/area]*3
        else:
            ns=[unit(v(n)) for n in ns]
            if any(n @ flat < -1e-7 for n in ns): raise ValueError(f'{self.name} {mat}: wrong smooth normal')
        face=tuple((tuple(ps[i]),tuple(us[i]),tuple(ns[i])) for i in order)
        self.faces[mat].append(face)
        self._part_faces.append(tuple(tuple(np.round(ps[i],5)) for i in order))
    def quad(self,mat,p,u,out,n=None):
        for a,b,c in ((0,1,2),(0,2,3)):
            ix=(a,b,c)
            self.tri(mat,[p[i] for i in ix],[u[i] for i in ix],out,None if n is None else [n[i] for i in ix])
    def rings(self,mat,rings,lengths=None,smooth=False,uv_scale=1.,hint=None):
        """Closed swept polygon. Caps share their ring's vertices. No backface copies.
        Periodic UV seam, scan grain travels along V (rather than across a beam)."""
        self.begin()
        rs=np.array(rings,float)
        centers=rs.mean(axis=1); rows,cols,_=rs.shape
        if lengths is None: lengths=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(centers,axis=0),axis=1))]
        # Use the broadest ring for near-pointed e.g. finials and oar blades.
        k=np.argmax(np.sum(np.linalg.norm(rs-centers[:,None,:],axis=2),axis=1))
        per=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(np.vstack((rs[k],rs[k,0])),axis=0),axis=1))]
        for j in range(rows-1):
            for i in range(cols):
                i2=(i+1)%cols
                pts=[rs[j,i],rs[j,i2],rs[j+1,i2],rs[j+1,i]]
                dirs=[pts[0]-centers[j],pts[1]-centers[j],pts[2]-centers[j+1],pts[3]-centers[j+1]]
                out=sum(dirs)
                uv=np.array([(per[i],lengths[j]),(per[i+1],lengths[j]),(per[i+1],lengths[j+1]),(per[i],lengths[j+1])])*uv_scale
                # For lobed caps/profile steps point normals along the geometry, not outward vertically by fiat.
                face_n=np.cross(pts[1]-pts[0],pts[3]-pts[0])
                if np.linalg.norm(face_n)<1e-9: face_n=np.cross(pts[2]-pts[0],pts[3]-pts[0])
                # Handles horizontal annular landings as well as tapered posts.
                if abs(face_n @ out) < 1e-10:
                    out=hint[j] if hint is not None else np.cross(rs[j,i2]-rs[j,i],rs[j+1,i]-rs[j,i])
                self.quad(mat,pts,uv,out,dirs if smooth else None)
        for j,out in [(0,centers[0]-centers[1]),(-1,centers[-1]-centers[-2])]:
            normal=unit(out); ax=unit(rs[j,0]-centers[j]); ay=unit(np.cross(normal,ax))
            for i in range(cols):
                p=[centers[j],rs[j,i],rs[j,(i+1)%cols]]
                uv=[[.0,.0]]+[[np.dot(q-centers[j],ax)*uv_scale,np.dot(q-centers[j],ay)*uv_scale] for q in p[1:]]
                self.tri(mat,p,uv,normal)
    def sweep(self,mat,path,size,bevel=.012,round_n=0,up=Y,uv=1.,smooth=False):
        p=np.array(path,float); sizes=sections(size,len(p)); rs=[]
        tangents=np.array([unit(p[min(j+1,len(p)-1)]-p[max(j-1,0)]) for j in range(len(p))])
        # A single transported frame guide keeps cable, curved cleat and hull
        # rings from flipping as one section of a member nears vertical.
        use_up=up if max(abs(tangents @ up))<.94 else min((Z,X,Y),key=lambda a:max(abs(tangents@a)))
        for j,(ctr,(w,h)) in enumerate(zip(p,sizes)):
            tg=tangents[j]
            right=unit(np.cross(use_up,tg)); above=np.cross(tg,right)
            section=oval(w,h,round_n) if round_n else rect(w,h,bevel)
            rs.append(ctr+section[:,:1]*right+section[:,1:]*above)
        self.rings(mat,rs,smooth=smooth,uv_scale=uv)
    def rail(self,mat,a,b,w,h,bevel=.012,up=Y):
        self.sweep(mat,[a,b],(w,h),bevel=bevel,up=up)
    def turn(self,mat,x,z,profile,n=16,phase=0.,rough=0.,smooth=False):
        """Turned / hand-hewn component; profile: (height, rx[,rz[, roof corner lift]])."""
        rs=[]
        for j,r in enumerate(profile):
            h,rx=r[:2]; rz=r[2] if len(r)>2 else rx; lift=r[3] if len(r)>3 else 0.
            a=np.arange(n)*2*PI/n+phase
            irregular=1+rough*(np.sin(3*a+.73)+.46*np.cos(5*a+j*.54))
            rs.append(np.stack((x+rx*irregular*np.cos(a),h+lift*(.5+.5*np.cos(4*(a-phase))),z+rz*irregular*np.sin(a)),axis=-1))
        self.rings(mat,rs,smooth=smooth)
    def eye(self,mat,center,ax,ay,rx,ry,wire):
        """Forged closed elliptical eye; no cap seam or flat cutout."""
        self.begin(); center=v(center); ax=unit(ax); ay=unit(ay); normal=unit(np.cross(ax,ay))
        n=18; k=8; rings=[]; smooth=[]
        for i in range(n):
            a=i*2*PI/n; c=center+ax*rx*math.cos(a)+ay*ry*math.sin(a)
            rad=unit(ax*ry*math.cos(a)+ay*rx*math.sin(a))
            dirs=[rad*math.cos(j*2*PI/k)+normal*math.sin(j*2*PI/k) for j in range(k)]
            rings.append([c+wire*g for g in dirs]);smooth.append(dirs)
        for i in range(n):
            for j in range(k):
                ij=((i,j),((i+1)%n,j),((i+1)%n,(j+1)%k),(i,(j+1)%k))
                ns=[smooth[a][b] for a,b in ij]
                uv=((i/n,j/k),((i+1)/n,j/k),((i+1)/n,(j+1)/k),(i/n,(j+1)/k))
                self.quad(mat,[rings[a][b] for a,b in ij],uv,sum(ns),ns)
    def export(self,d):
        # Text source is small enough to diff and is not a disguised binary payload.
        tables=[{}, {}, {}]
        strings=[]; triangle_count=0
        for mat in MATS:
            if mat not in self.faces: continue
            strings.append('usemtl negro_'+mat)
            for face in self.faces[mat]:
                corners=[]
                for vert in face:
                    idx=[]
                    for k,x in enumerate(vert):
                        key=tuple(f(q) for q in x)
                        idx.append(tables[k].setdefault(key,len(tables[k])+1))
                    corners.append('/'.join(map(str,idx)))
                strings.append('f '+' '.join(corners)); triangle_count+=1
        txt=['# Original Rio Negro waterfront; see tools/scenery/amazon_blackwater/props/bake.py.',
             'mtllib river_slots.mtl','o '+self.name]
        for typ,tab in zip(('v','vt','vn'),tables):
            txt += [typ+' '+' '.join(val) for val in tab]
        raw=('\n'.join(txt+strings)+'\n').encode('ascii')
        allp=np.array([[float(c) for c in xyz] for xyz in tables[0]])
        # Validate both orientation and welded edge incidence per physical component (intentional interlocks are separate).
        for part,faces in enumerate(self.ranges):
            edges=collections.Counter(); inward=0.;
            for a,b,c in faces:
                aa,bb,cc=np.array([a,b,c]); inward+=aa @ np.cross(bb,cc) / 6.
                for p1,p2 in ((a,b),(b,c),(c,a)):
                    if p1==p2: raise ValueError(f'{self.name}[{part}]: collapsed side')
                    edges[(p1,p2)]+=1
            bad=[(a,b) for (a,b),k in edges.items() if k!=1 or edges[(b,a)]!=1]
            if bad or inward<1e-10: raise ValueError(f'{self.name}[{part}]: non-watertight/inward part {len(bad)}, volume {inward:.7f}')
        with open(d/(self.name+'.obj'),'wb') as file: file.write(raw)
        print(f'{self.name}: parts={self.parts} tris={triangle_count} slots={len(self.faces)} bytes={len(raw)} '
              f'bounds={allp.min(axis=0).round(3)} to {allp.max(axis=0).round(3)} sha256={hashlib.sha256(raw).hexdigest()}')


def skin(m, mat, grid, normal, thickness, uv=None):
    """A closed folded sheet with real cut edges. Vertices/UVs run in the same
    order on both sides. The edge normals come from the adjacent inside row,
    so a curved/upturned bow or a sinusoidal eave does not invert an end."""
    m.begin()
    grid=np.array(grid,float)
    normal=unit(normal)
    left=grid+normal*thickness*.5
    right=grid-normal*thickness*.5
    n,k,_=grid.shape
    if uv is None:
        au=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(grid[0],axis=0),axis=1))]
        av=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(grid[:,k//2],axis=0),axis=1))]
        uv=np.array([[(au[i],av[j]) for i in range(k)] for j in range(n)])
    uv=np.asarray(uv)
    for j in range(n-1):
        for i in range(k-1):
            indices=[(j,i),(j,i+1),(j+1,i+1),(j+1,i)]
            u=[uv[q] for q in indices]
            for g,d in ((left,normal),(right,-normal)):
                m.quad(mat,[g[q] for q in indices],u,d)
    def rim(q,r,inside):
        d=grid[q]-grid[inside]
        length=np.linalg.norm(grid[r]-grid[q])
        m.quad(mat,[left[q],right[q],right[r],left[r]],[(0,0),(0,thickness),(length,thickness),(length,0)],d)
    for j in range(n-1):
        rim((j,0),(j+1,0),(j,1)); rim((j,k-1),(j+1,k-1),(j,k-2))
    for i in range(k-1):
        rim((0,i),(0,i+1),(1,i));rim((n-1,i),(n-1,i+1),(n-2,i))
