#!/usr/bin/env python3
"""Independent reader for final OBJ bytes: edge orientation, incidence, volume
by connected skin, stable normals/UVs, finite dimensions, per-file hash. Does
not import the construction script or accept a render-side backface workaround."""
import collections
import pathlib
import argparse
import hashlib
import numpy as np

P=pathlib.Path(__file__).resolve().parents[4]/'assets/photoreal/amazon_blackwater/props'
EXPECTED=('landing','palafita','ramp_tread','piling','canoa','recreio','rope_link')

def audit(path):
    verts=[]; norms=[]; tex=[]; faces=[]; ns=[]; edges={}; slots=set(); bad=[]
    for line in path.read_text().splitlines():
        if line.startswith('v '): verts.append([float(x) for x in line.split()[1:]])
        elif line.startswith('vn '): norms.append([float(x) for x in line.split()[1:]])
        elif line.startswith('vt '): tex.append([float(x) for x in line.split()[1:]])
        elif line.startswith('usemtl '):slots.add(line.split()[1])
        elif line.startswith('f '):
            f=[tuple(int(x)-1 for x in c.split('/')) for c in line.split()[1:]]
            if not len(f)==3:raise ValueError('nontriangle')
            if any(x[1]<0 or x[1]>=len(tex) for x in f):raise ValueError('invalid UV')
            face=[x[0] for x in f]; ns.append([x[2] for x in f])
            for u,v in zip(face,face[1:]+face[:1]):
                key=(min(u,v),max(u,v));edges.setdefault(key,[]).append((len(faces),u,v))
            faces.append(face)
    V=np.array(verts); N=np.array(norms); F=np.array(faces); n=N[np.array(ns)]
    if len(V)==0 or not np.isfinite(V).all() or not np.isfinite(n).all() or not np.isfinite(tex).all():raise ValueError('nonfinite/missing data')
    A,B,C=V[F[:,0]],V[F[:,1]],V[F[:,2]]
    normal=np.cross(B-A,C-A); area=np.linalg.norm(normal,axis=1)
    if min(area)<1e-11:bad.append('zero triangles')
    face_normal=normal/np.maximum(area[:,None],1e-15)
    # Explicit normals should not be on the hidden side of the actual face.
    accord=(face_normal[:,None,:]*n).sum(axis=2)
    if (accord < -.001).any():bad.append('inverted normal(s): %d'%np.count_nonzero(accord<-.001))
    parent=list(range(len(F)))
    def root(i):
        while i!=parent[i]:
            parent[i]=parent[parent[i]];i=parent[i]
        return i
    bad_edges=0
    for data in edges.values():
        if len(data)!=2:bad_edges+=1;continue
        a,b=data
        if a[1]!=b[2] or a[2]!=b[1]:bad_edges+=1;continue
        pa,pb=root(a[0]),root(b[0]);parent[pa]=pb
    if bad_edges:bad.append('open/nonmanifold/inconsistently directed edges = %d'%bad_edges)
    components=collections.defaultdict(list)
    for i in range(len(F)):components[root(i)].append(i)
    volumes=[]
    for indices in components.values():
        # Local reference avoids cancellation at the long ship's distant bow.
        origin=A[indices[0]]
        a,b,c=A[indices]-origin,B[indices]-origin,C[indices]-origin
        volumes.append(float(np.einsum('ij,ij->i',a,np.cross(b,c)).sum()/6.))
    if min(volumes)<=1e-10:bad.append('non-positive component volume: %.12g'%min(volumes))
    if bad:raise ValueError(str(path.name)+': '+'; '.join(bad))
    print(f'{path.stem}: {len(F)} triangles, {len(components)} outward closed components; zero open/nonmanifold/backward; '
          f'min volume {min(volumes):.9g} m³; {len(slots)} material slots; SHA-256 {hashlib.sha256(path.read_bytes()).hexdigest()}')
    return len(F),len(components)

if __name__=='__main__':
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--dir',type=pathlib.Path,default=P)
    dest=ap.parse_args().dir
    out=[audit(dest/(name+'.obj')) for name in EXPECTED]
    print('TOTAL',len(out),'meshes;',sum(a for a,b in out),'unique triangles;',sum(b for a,b in out),'positive closed parts.')
