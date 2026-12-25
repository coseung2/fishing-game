#!/usr/bin/env python3
"""Independent on-disk comparison of original and water-oak roots, all LODs.
Data are read from the finished GLBs; no generator mesh is used as proof.
"""
from pathlib import Path
import hashlib,json,argparse,numpy as np
from bake import read_glb,KEYS,SOURCE
def read(path):
    j,data=read_glb(path)
    def prim(v):return {**{k:data[i] for k,i in v['attributes'].items()},'index':data[v['indices']].reshape(-1,3)}
    return j,[[prim(v) for v in m['primitives']] for m in j['meshes']]
def comp(v,idx,lowest):
    # Weld exact position; separate the living trunk from the deliberately
    # open leaves in the original untextured shade mesh.
    p,k=np.unique(v,axis=0,return_inverse=True);f=k[idx]
    edges=np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]);adj={}
    for a,b in edges:
        adj.setdefault(a,[]).append(b);adj.setdefault(b,[]).append(a)
    seen={k[lowest]};stack=list(seen)
    while stack:
        for b in adj[stack.pop()]:
            if b not in seen:seen.add(b);stack.append(b)
    which=np.isin(f[:,0],list(seen));assert np.all(np.isin(f[which],list(seen)))
    return idx[which].astype('i4')
def normfan(p,n,f):
    t=p[f].astype(float);a=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);area=np.linalg.norm(a,axis=1)
    return float(area.min()),int(np.count_nonzero((a*n[f].sum(axis=1)).sum(axis=1)<=0)),float(np.sum(t[:,0]*np.cross(t[:,1],t[:,2]))/6.)
def topology(p,f):
    _,w=np.unique(p,axis=0,return_inverse=True);faces=w[f];e=np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]);keys=np.sort(e,axis=1)
    _,inv,c=np.unique(keys,axis=0,return_inverse=True,return_counts=True)
    orient=np.bincount(inv,weights=np.where(e[:,0]<e[:,1],1,-1))
    return int((c!=2).sum()),int((orient!=0).sum())
def count_peaks_at_bed(p,indices,y=.57,reach=.70):
    # Surface/plane line segments, intersect rays around actual roots at y=0.
    tri=p[indices].copy();tri[:,:,1]-=y;lo=tri[:,:,1].min(axis=1);hi=tri[:,:,1].max(axis=1);tri=tri[(lo<0)&(hi>=0)];segments=[]
    for xyz in tri:
        hits=[]
        for i in range(3):
            a,b=xyz[i],xyz[(i+1)%3]
            if (a[1]>=0)!=(b[1]>=0):hits.append(a[[0,2]]+(b[[0,2]]-a[[0,2]])*(a[1]/(a[1]-b[1])))
        if len(hits)==2:segments.append(hits)
    seg=np.array(segments);a=seg[:,0];b=seg[:,1];e=b-a;rs=[]
    for t in np.linspace(-np.pi,np.pi,720,endpoint=False):
        d=np.array([np.cos(t),np.sin(t)]);den=e[:,0]*d[1]-e[:,1]*d[0];den=np.where(abs(den)<1e-14,np.nan,den)
        u=-(a[:,0]*d[1]-a[:,1]*d[0])/den;ok=(u>=-1e-6)&(u<=1.000001);ds=(a[ok]+e[ok]*u[ok,None])@d;r=ds[ds>0];assert len(r);rs.append(float(np.max(r)))
    r=np.array(rs);mask=r>reach;return int(np.sum(mask & ~np.roll(mask,1))),[float(r.min()),float(r.max())]
def check_one(d,orig,i):
    srcj,base=orig;out=d/f'water_oak_root{i}.glb';j,models=read(out);assert srcj['nodes']==j['nodes'] and srcj['materials']==j['materials'] and srcj['scenes']==j['scenes']
    levels=[];nchecks=3
    for name,base0,v in zip(['l0','l1','l2','l3','shade'],base,models):
        assert len(v)==len(base0);nchecks+=1
        for src,s in zip(base0[1:],v[1:]):
            for k in ['index']+KEYS:
                assert np.array_equal(src[k],s[k]),(name,k);nchecks+=1
        b,s=base0[0],v[0];p=s['POSITION'];n=s['NORMAL'].astype(float);uv=s['TEXCOORD_0'];f=s['index'];f0=b['index']
        for k in KEYS:
            before=f0[(b['POSITION'][f0][:,:,1]>=2).any(axis=1)];after=f[(p[f][:,:,1]>=2).any(axis=1)]
            assert np.array_equal(b[k][before],s[k][after]),(name,k,'upper changed');nchecks+=1
        trunk=comp(p,f,int(np.argmin(p[:,1])))
        edges,dirs=topology(p,trunk);amin,rev,vol=normfan(p,n,trunk)
        assert amin>1e-9 and rev==0 and edges==0 and dirs==0 and vol>0,(name,amin,rev,edges,dirs,vol);nchecks+=5
        # Existing original cap UV is unchanged at the very top, but every
        # lower new face must have a nonsingular chart for PBR tangent normals.
        low=f[(p[f][:,:,1]<1.46).all(axis=1)];du=uv[low[:,1]]-uv[low[:,0]];dv=uv[low[:,2]]-uv[low[:,0]]
        bad_uv=int(np.sum(abs(du[:,0]*dv[:,1]-du[:,1]*dv[:,0])<1e-10));assert not bad_uv,(name,bad_uv);nchecks+=1
        assert np.isfinite(p).all() and np.isfinite(n).all() and np.isfinite(uv).all();nchecks+=3
        assert np.max(np.abs(np.linalg.norm(n,axis=1)-1))<2e-5;nchecks+=1
        basebb=np.stack([np.vstack([z['POSITION'] for z in base0]).min(0),np.vstack([z['POSITION'] for z in base0]).max(0)])
        newbb=np.stack([np.vstack([z['POSITION'] for z in v]).min(0),np.vstack([z['POSITION'] for z in v]).max(0)])
        assert np.array_equal(basebb,newbb),(name,basebb,newbb);nchecks+=1
        pts=p[np.unique(trunk)];lower=pts[(pts[:,1]>=-.20)&(pts[:,1]<1.46)]
        diam=2.*1.35*float(np.linalg.norm(lower[:,[0,2]],axis=1).max());assert diam<=2.97;nchecks+=1
        peaks,extent=count_peaks_at_bed(p,trunk);assert peaks==[5,6,7][i],(i,name,peaks);nchecks+=1
        bef=sum(len(x['index']) for x in base0);aft=sum(len(x['index']) for x in v)
        if name in ['l2','l3']:assert aft<=1.2*bef and len(f)<=1.2*len(f0);nchecks+=2
        levels.append(dict(level=name,total_before=bef,total_after=aft,bark_before=len(f0),bark_after=len(f),preserved_nonbark=len(v)-1,original_upper_triangles=len(before),
            root_shell_tris=len(trunk),root_volume=round(vol,5),min_double_area=round(amin,9),nonmanifold=edges,reversed_normals=rev,inconsistent_edges=dirs,
            zero_uv_faces=bad_uv,whole_model_AABB_unchanged=True,root_projections_at_bed=peaks,bench_local_y_m=.57,bed_radial_extent_m=extent,bound_at_scale_1_35_m=round(diam,5)))
    return dict(file=out.name,sha256=hashlib.sha256(out.read_bytes()).hexdigest(),checks=nchecks,levels=levels)
def main():
    here=Path(__file__).resolve().parents[5];ap=argparse.ArgumentParser();ap.add_argument('--dir',type=Path,default=here/'assets/photoreal/cypress/trees');ap.add_argument('--out',type=Path);a=ap.parse_args()
    src=a.dir/'water_oak.glb';assert hashlib.sha256(src.read_bytes()).hexdigest()==SOURCE
    orig=read(src);reports=[check_one(a.dir,orig,i) for i in range(3)];r={'base':'e661477d86af2d7b22bcf16be06f7681623d0136','original_sha256':SOURCE,'checks':1+sum(x['checks'] for x in reports),'errors':0,'variants':reports}
    if a.out:a.out.write_text(json.dumps(r,indent=2)+'\n')
    print(r['checks'],'checks, 0 failures');print([(x['file'],[(y['level'],y['root_projections_at_bed'],y['total_after']) for y in x['levels']]) for x in reports])
if __name__=='__main__':main()
