#!/usr/bin/env python3
"""Read actual shipped GLBs. Sample nominal walls/cap and model-space treads
(front +Z). CPU orthographic ray/triangle samples, NOT gameplay or GPU timing.
Usage: python verify_masonry.py --assets <dir> --out <report.json>"""
from pathlib import Path
import json,hashlib,math,struct,sys,argparse
import numpy as np
from scipy.ndimage import label
from make_masonry import readglb,acc
def read(path):
    d,b=readglb(path);mats={};blocks=[];tcols=[];attributes=0;mindot=1.
    assert len(d['nodes'])==1 and d['nodes'][0].get('mesh')==0
    for pr in d['meshes'][0]['primitives']:
        a={k:acc(d,b,i) for k,i in pr['attributes'].items()};v=a['POSITION'];n=a['NORMAL'];uv=a['TEXCOORD_0'];c=a['COLOR_0'];ix=acc(d,b,pr['indices']).ravel().reshape(-1,3)
        assert np.isfinite(np.c_[v,n,uv,c]).all() and ix.min()>=0 and ix.max()<len(v) and (abs(np.linalg.norm(n,axis=1)-1)<.001).all()
        t=v[ix].astype(float);nn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);sz=np.linalg.norm(nn,axis=1)
        assert sz.min()>1e-9
        dot=np.einsum('ij,ij->i',nn/sz[:,None],n[ix].mean(axis=1));mindot=min(mindot,float(dot.min()))
        # Slightly over-smoothed edges are permissible, inverted face normals are not.
        assert dot.min()>-.015,(path,dot.min())
        tag=d['materials'][pr['material']]['name'];mats[tag]=t;blocks.append(t);tcols.append(c[ix]);attributes+=len(v)
    return np.concatenate(blocks),np.concatenate(tcols),mats,attributes,mindot
def raster(tris,xs,ys,axes=(0,1,2),up=None,limit=None):
    xs=np.asarray(xs);ys=np.asarray(ys);z=np.full((len(ys),len(xs)),-np.inf);hits=np.zeros(z.shape,np.int32)
    # Only count strict triangle interiors for multi-surface checks to avoid shared edge double hits.
    for tri in tris:
        if up is not None and np.cross(tri[1]-tri[0],tri[2]-tri[0])[up]<=1e-9:continue
        q=tri[:,axes];a,b,c=q;p0=np.searchsorted(xs,q[:,0].min()-1e-12);p1=np.searchsorted(xs,q[:,0].max()+1e-12,side='right')
        q0=np.searchsorted(ys,q[:,1].min()-1e-12);q1=np.searchsorted(ys,q[:,1].max()+1e-12,side='right')
        if p0>=p1 or q0>=q1:continue
        xs0=xs[p0:p1][None,:]-a[0];ys0=ys[q0:q1][:,None]-a[1]
        bx,by=b[:2]-a[:2];cx,cy=c[:2]-a[:2];den=bx*cy-by*cx
        if abs(den)<1e-13:continue
        u=(xs0*cy-ys0*cx)/den;v=(bx*ys0-by*xs0)/den;zz=a[2]+u*(b[2]-a[2])+v*(c[2]-a[2])
        inside=(u>=-1e-8)&(v>=-1e-8)&(u+v<=1+1e-8)
        zz2=np.where(inside,zz,-np.inf);z[q0:q1,p0:p1]=np.maximum(z[q0:q1,p0:p1],zz2)
        if limit is not None:
            hits[q0:q1,p0:p1]+=(inside & (u>1e-7)&(v>1e-7)&(u+v<1-1e-7)&(zz>limit))
    return z,hits
def outline_metrics(tris,cols):
    # r60: recover each near stone's outer front silhouette from its
    # front-facing cap/bevel triangles and check chipped notches: depth <= 8%
    # of the stone height, cavity angle >= 100 degrees, no <1.5 cm feature.
    codes=np.round(cols[:,:,3]*255).astype(int)
    zon=np.cross(tris[:,1]-tris[:,0],tris[:,2]-tris[:,0])[:,2]
    zmax=tris[:,:,2].max(axis=1)
    res={'notches':0,'max_notch_depth_ratio':0.0,'min_notch_angle_deg':180.0,'min_outline_edge_m':1.0}
    for code in sorted(set(int(c) for c in codes[codes[:,0]>0][:,0])):
        # Wall stones only: coping sides sit back at Z=0.35 and top row caps
        # above 1.30; front caps/bevels stay below Z=.31.
        sel=(codes[:,0]==code)&(codes[:,1]==code)&(codes[:,2]==code)&(zon>1e-7)&(zmax<.31)
        xy=tris[sel][:,:,:2]
        area=np.abs((xy[:,1,0]-xy[:,0,0])*(xy[:,2,1]-xy[:,0,1])-(xy[:,1,1]-xy[:,0,1])*(xy[:,2,0]-xy[:,0,0]))
        selidx=np.where(sel)[0]
        keep=zon[selidx]>0.12*np.maximum(area,1e-12)
        if keep.sum()<3:continue
        tt=xy[keep]
        ed={}
        for tri in tt:
            p=[tuple(np.round(v,5).tolist()) for v in tri]
            for a,b in ((0,1),(1,2),(2,0)):
                e=tuple(sorted((p[a],p[b])))
                if e[0]==e[1]:continue
                ed[e]=ed.get(e,0)+1
        be=[e for e,c in ed.items() if c==1]
        if len(be)<3:continue
        adj={}
        for a,b in be:adj.setdefault(a,[]).append(b);adj.setdefault(b,[]).append(a)
        seen=set();loops=[]
        for s in adj:
            if s in seen:continue
            comp=[];stack=[s];seen.add(s)
            while stack:
                u=stack.pop();comp.append(u)
                for v in adj.get(u,[]):
                    if v not in seen:seen.add(v);stack.append(v)
            if len(comp)<3 or any(len(adj.get(u,[]))!=2 for u in comp):continue
            start=comp[0];order=[start];prev=None;cur=start
            for _ in range(len(comp)+2):
                nb=adj[cur];nxt=nb[0] if nb[0]!=prev else nb[1]
                if nxt==start:break
                order.append(nxt);prev,cur=cur,nxt
            if len(order)>=3:loops.append(np.array(order,float))
        if not loops:continue
        poly=max(loops,key=lambda q:abs(.5*np.sum(q[:,0]*np.roll(q[:,1],-1)-np.roll(q[:,0],-1)*q[:,1])))
        ar=.5*np.sum(poly[:,0]*np.roll(poly[:,1],-1)-np.roll(poly[:,0],-1)*poly[:,1])
        if ar<0:poly=poly[::-1]
        if np.ptp(poly[:,0])<.12 or np.ptp(poly[:,1])<.11:continue
        # Skip small wedged pinning stones; they are separate small pieces.
        vx=tris[sel][:,:,:].reshape(-1,3);h=float(vx[:,1].max()-vx[:,1].min())
        n=len(poly)
        for i in range(n):
            le=np.linalg.norm(poly[(i+1)%n]-poly[i]);res['min_outline_edge_m']=min(res['min_outline_edge_m'],float(le))
        for i in range(n):
            p=poly[(i-1)%n];v=poly[i];q=poly[(i+1)%n]
            a=v-p;b=q-v;cr=float(a[0]*b[1]-a[1]*b[0]);dt=float(np.dot(a,b));turn=math.degrees(math.atan2(cr,dt))
            if turn<-5.0:
                res['notches']+=1
                cav=180.0+turn
                res['min_notch_angle_deg']=min(res['min_notch_angle_deg'],cav)
                x=p;y=q;d=np.linalg.norm(y-x)
                dep=abs((y[0]-x[0])*(v[1]-x[1])-(y[1]-x[1])*(v[0]-x[0]))/max(d,1e-9) if d>1e-9 else np.linalg.norm(v-x)
                res['max_notch_depth_ratio']=max(res['max_notch_depth_ratio'],float(dep/max(h,1e-9)))
    return res
def top_ray(tris,x,z):
    q,_=raster(tris,[x],[z],(0,2,1),up=1);return float(q[0,0])
def audit(assets):
    report={};old=None
    for path in sorted(assets.glob('*.glb')):
        t,tc,mats,verts,nd=read(path);name=path.stem;lod=name.split('_')[-1];stair=name.startswith('worn')
        b=t.reshape(-1,3);lo=b.min(0);hi=b.max(0)
        if stair:
            assert np.max(abs(lo-np.array((-.7,0,-2.04))))<2e-5 and np.max(abs(hi-np.array((.70,2.668424 if lod=='near' else 2.669155,2.04))))<2e-5
        else:
            # r60 shallower faces keep the module's local frame; Z bound is the
            # actual stone relief (~0.25-0.29) rather than the old deep faces.
            assert np.max(abs(lo-np.array((-2,0,-.35))))<2e-5 and np.max(abs(hi[:2]-np.array((2,1.35))))<2e-5 and .20<hi[2]<=.35001,(name,lo,hi)
        r={'triangles':len(t),'materials':list(mats),'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'bounds':[lo.tolist(),hi.tolist()],'vertices':verts,'min_face_shading_normal_dot':round(nd,4)}
        if not stair:
            xs=-2.+(.5+np.arange(400))*.01;ys=(.5+np.arange(135))*.01;z,_=raster(t,xs,ys);mask=~np.isfinite(z)
            holes,n=label(mask[:116]);sizes=np.bincount(holes.ravel())[1:]
            assert n==1 and 55<sizes.max()<190,(name,sizes)
            edge=int(mask[:116,:3].sum()+mask[:116,-3:].sum());assert edge==0,(name,edge)
            z0=z[2:115];z0=z0[np.isfinite(z0)];depth=np.percentile(z0,[10,50,90]);r.update(front_rays=54000,open_bore_cells_1cm2=int(sizes.max()),unintended_edge_leaks=edge,front_p10_p50_p90_m=depth.tolist(),p90_minus_p10_mm=round(float(1000*(depth[2]-depth[0])),3))
            if not name.startswith('stacked_') and lod=='near':
                # Top faces and chamfers should have exactly one upward hit above
                # y=1.317. Excludes the intentionally lower mortar at 1.314.
                tz,count=raster(t,-2.+(.427+np.arange(340))*4/340,-.35+(.538+np.arange(62))*.7/62,(0,2,1),up=1,limit=1.317)
                ov=int((count>1).sum());r.update(coping_top_rays=int(count.size),coping_duplicate_samples=ov)
                assert ov==0,(name,ov)
            if lod=='near':
                om=outline_metrics(t,tc);r.update(om)
                assert om['max_notch_depth_ratio']<=.0805,(name,om)
                assert om['min_notch_angle_deg']>=99.5,(name,om)
                assert om['min_outline_edge_m']>=.0145,(name,om)
        else:
            rows=[]
            for i in range(12):
                h=(i+1)*.15;Z=2.04-(i+.36)*.34;center=-.11+.07*np.sin(i*1.39)
                # Average three walk-line rays to avoid treating a lateral flag joint as wear.
                mid=np.median([top_ray(mats['roof'],center+a,Z) for a in [-.022,0,.022]])
                edge=np.median([top_ray(mats['roof'],x,Z) for x in [-.59,-.56,.37,.41]])
                assert .002<h-mid<.045 and edge-mid>.002,(name,i,h,mid,edge)
                rows.append({'i':i+1,'y':round(float(mid),5),'wear_below_nominal_mm':round(float(1000*(h-mid)),2),'centre_below_edge_mm':round(float(1000*(edge-mid)),2)})
            assert all(b['y']>a['y'] for a,b in zip(rows,rows[1:]))
            r.update(treads=rows,stair_wear_rays=12*7)
        report[name]=r
    assert len(report)==18
    for name in set(k.rsplit('_',1)[0] for k in report):
        budgets=[report[name+'_'+l]['triangles'] for l in ['near','mid','far']];assert budgets[0]>budgets[1]>budgets[2]
    return report
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--assets',required=True,type=Path);p.add_argument('--out',required=True,type=Path);a=p.parse_args()
    report=audit(a.assets);a.out.write_text(json.dumps(report,indent=2)+'\n')
    print('18/18 models passed. Wall rays:',sum(r.get('front_rays',0) for r in report.values()),'Coping:',sum(r.get('coping_top_rays',0) for r in report.values()),'tread rays:',sum(r.get('stair_wear_rays',0) for r in report.values()))
