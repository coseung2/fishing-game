#!/usr/bin/env python3
"""Read actual GLB indices. Edge consistency alone cannot detect a closed inverted
shell, or two skins whose interiors cross. No generator geometry is imported."""
import argparse,base64,zlib,json,struct
from pathlib import Path
import numpy as np

def volume(tri):
    # Centre before calculating: a 1e-6 m³ flattened needle can sit 8m from origin.
    t=tri-tri.mean(axis=(-3,-2),keepdims=True)
    return np.sum(t[...,0,:]*np.cross(t[...,1,:],t[...,2,:]),axis=(-2,-1))/6.

def compact_gap(t):
    # A continuous piecewise-linear surface has its extreme top-minus-bottom
    # clearance at a projected triangulation vertex or a diagonal intersection.
    # The 5 boundary vertices/edges are deliberately shared. Check EVERY interior
    # crossing of the upper/lower diagonals, rather than a few mask-space rays.
    normal=np.cross(t[:3,1]-t[:3,0],t[:3,2]-t[:3,0]).sum(axis=0)
    normal/=np.linalg.norm(normal);diags=[]
    for faces in (t[:3],t[3:]):
        pts,inv=np.unique(faces.reshape(-1,3),axis=0,return_inverse=True);v=inv.reshape(-1,3)
        e,n=np.unique(np.sort(np.concatenate((v[:,[0,1]],v[:,[1,2]],v[:,[2,0]])),axis=1),axis=0,return_counts=True)
        diags.append(pts[e[n==2]]);assert len(diags[-1])==2
    gaps=[]
    for a,b in diags[0]:
        da=b-a
        for c,d in diags[1]:
            db=d-c;den=normal@np.cross(da,db)
            if abs(den)<1e-16:continue
            s=normal@np.cross(c-a,db)/den;u=normal@np.cross(c-a,da)/den
            if 1e-8<s<1.-1e-8 and 1e-8<u<1.-1e-8:gaps.append(float(normal@(a+s*da-c-u*db)))
    return min(gaps) if gaps else float('-inf')

def intersections(batch):
    # All three directed edges of every face against every other face of that
    # SAME botanical unit. Proper interior only: shared vertices/edges are legal.
    t=batch/np.maximum(np.ptp(batch,axis=(1,2)).max(axis=1),1e-20)[:,None,None,None]
    start=t.reshape(len(t),-1,3)[:,:,None,:];end=np.roll(t,-1,axis=2).reshape(len(t),-1,3)[:,:,None,:]
    dr=end-start;a=t[:,None,:,0,:];v1=t[:,None,:,1,:]-a;v2=t[:,None,:,2,:]-a
    h=np.cross(dr,v2);det=np.sum(v1*h,axis=-1);non=np.abs(det)>1e-10
    denom=np.where(non,det,1.);ss=start-a;b1=np.sum(ss*h,axis=-1)/denom
    q=np.cross(ss,v1);b2=np.sum(dr*q,axis=-1)/denom;f=np.sum(v2*q,axis=-1)/denom
    eps=3e-7
    return np.sum(non&(f>eps)&(f<1.-eps)&(b1>eps)&(b2>eps)&(b1+b2<1.-eps),axis=(1,2))

def wood_components(pos,idx):
    # Connected via whole geometric edges (not coincident branch cap centres).
    _,keys=np.unique(pos,axis=0,return_inverse=True);ff=keys[idx];nt=len(ff)
    ee=np.sort(np.concatenate([ff[:,[0,1]],ff[:,[1,2]],ff[:,[2,0]]]),axis=1)
    order=np.lexsort((ee[:,1],ee[:,0])); assert np.array_equal(ee[order[::2]],ee[order[1::2]])
    par=list(range(nt))
    def root(i):
        while par[i]!=i:par[i]=par[par[i]];i=par[i]
        return i
    for i,j in zip(order[::2]%nt,order[1::2]%nt):
        a=root(i);b=root(j)
        if a!=b:par[b]=a
    labels=np.array([root(i) for i in range(nt)]);ix=np.argsort(labels);split=np.flatnonzero(np.diff(labels[ix]))+1
    vs=[float(volume(pos[idx[chunk]])) for chunk in np.split(ix,split)];return len(vs),sum(v<=0 for v in vs),min(vs)

def inspect(path,strict=True):
    blob=path.read_bytes();ln=struct.unpack_from('<I',blob,12)[0];g=json.loads(blob[20:20+ln]);data=blob[28+ln:]
    def arr(i):
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];w={'VEC3':3,'VEC4':4,'VEC2':2,'SCALAR':1}[a['type']]
        return np.frombuffer(data,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']],offset=v.get('byteOffset',0)+a.get('byteOffset',0),count=a['count']*w).reshape(-1,w)
    out=[]
    physical=[g['meshes'][n['mesh']] for n in g['nodes'] if n['name']!='grove_l5']
    for lvl,mesh in enumerate(physical):
        w,l=mesh['primitives'];p=arr(w['attributes']['POSITION']).astype(float);f=arr(w['indices']).reshape(-1,3).astype(int)
        count,neg,wmin=wood_components(p,f);record={'wood_closed_shells':count,'wood_nonpositive':neg,'wood_min_volume_m3':float('%.9g'%wmin)}
        a=l['attributes'];p=arr(a['POSITION']).astype(float);f=arr(l['indices']).reshape(-1,3).astype(int)
        uv=arr(a['TEXCOORD_1']);col=arr(a['COLOR_0']);delta=(np.column_stack([uv[:,0],col[:,3]/255.,uv[:,1]])-.5)*(.16 if path.stem=='momiji' else .88)
        rr=np.frombuffer(zlib.decompress(base64.b64decode(l['extras']['units'])),dtype='<u4').reshape(-1,3);by_size={}
        i=0
        for tag,nv,nf in rr.tolist():
            by_size.setdefault(nf,[]).append(f[i:i+nf]);i+=nf
        assert i==len(f)
        # L0/L1 cannot be submitted by the 1,381-tree grove in FujiTrees.gd.
        # These are actual full-resolution specimen heights from the pinned world.
        # A synthetic 13 m L0/L1 is kept visible as an extrapolation, not passed.
        hero=[6.617506027,6.063385963,7.046379089,6.710219860,7.540825844] if path.stem=='momiji' else [7.102978706]
        sizes=([6.,*hero] if lvl<2 else [6.,13.]);extra=([13.] if lvl<2 else [])
        record['tested_real_height_scope_m']=sizes
        for size in sizes+extra:
            verts=p-delta*(1.-6./size);nonpositive=0;cross=0;pinch=0;compact=0;vmin=float('inf');gmin=float('inf')
            for nf,idx in by_size.items():
                tri=verts[np.asarray(idx,dtype=int)];vs=volume(tri)
                nonpositive+=int((vs<=1e-15).sum());vmin=min(vmin,float(vs.min()))
                for block in range(0,len(tri),48):cross+=int((intersections(tri[block:block+48])>0).sum())
                if nf==6 and path.stem=='momiji':
                    gaps=[compact_gap(t) for t in tri];compact+=len(gaps);gmin=min([gmin,*gaps]);pinch+=sum(k<=1.e-7 for k in gaps)
            label=('%g'%size)+'m';label=('diagnostic_not_instantiated_'+label) if size in extra else label
            record[label]={'individuals':len(rr),'nonpositive':nonpositive,'proper_skin_crossings':cross,'compact_overlap_or_pinch':pinch,'min_signed_volume_model_m3':float('%.9g'%vmin),'compact_units':compact,'min_compact_internal_clearance_model_m':None if not compact else float('%.9g'%gmin)}
        out.append(record)
        if strict:
            assert neg==0 and all(record[k]['nonpositive']==record[k]['proper_skin_crossings']==record[k]['compact_overlap_or_pinch']==0 for k in [('%g'%n)+'m' for n in sizes]),(path.name,lvl,record)
    return out
if __name__=='__main__':
    cli=argparse.ArgumentParser();cli.add_argument('glbs',type=Path,nargs='+');cli.add_argument('--inspect-broken',action='store_true');args=cli.parse_args()
    print(json.dumps({p.name:inspect(p,not args.inspect_broken) for p in args.glbs},indent=2))
