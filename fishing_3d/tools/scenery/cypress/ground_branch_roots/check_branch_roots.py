#!/usr/bin/env python3
"""Inspect serialized GLBs (not generator buffers), intrinsic and 18 silhouette tests.
Requires numpy and Pillow. Optional Blender BVH self intersection cross-check:
  blender -b -P bvh_check.py -- path/to/ground_branch_roots
"""
import argparse, hashlib, json, math, struct
from pathlib import Path
from collections import Counter, defaultdict, deque
import numpy as np
from PIL import Image, ImageDraw
HERE=Path(__file__).resolve().parent
ASSETS=HERE.parents[3]/'assets/photoreal/cypress/ground_branch_roots'
def load_glb(path):
    raw=path.read_bytes(); magic,ver,flen=struct.unpack_from('<4sII',raw);assert (magic,ver,flen)==(b'glTF',2,len(raw))
    size=struct.unpack_from('<I',raw,12)[0];g=json.loads(raw[20:20+size]);bs=raw[28+size:]
    assert len(g['meshes'])==len(g['materials'])==len(g['nodes'])==1 and g['materials'][0]['name']=='Bark' and not g['materials'][0]['doubleSided']
    pr=g['meshes'][0]['primitives'][0]
    def arr(id):
        ac=g['accessors'][id];bv=g['bufferViews'][ac['bufferView']]; dt={5126:'<f4',5123:'<u2',5121:'u1'}[ac['componentType']];nd={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[ac['type']]
        return np.frombuffer(bs,dtype=dt,offset=bv.get('byteOffset',0)+ac.get('byteOffset',0),count=nd*ac['count']).reshape(-1,nd)
    return [arr(pr['attributes'][k]).astype(float) for k in ['POSITION','NORMAL','TEXCOORD_0']]+[arr(pr['indices']).reshape(-1,3).astype(int)]
def measure(path):
    p,n,uv,ix=load_glb(path);w,iw=np.unique(p,axis=0,return_inverse=True);fi=iw[ix];a=p[ix]
    assert np.isfinite(p).all() and np.isfinite(n).all() and np.isfinite(uv).all() and np.max(np.abs(np.linalg.norm(n,axis=1)-1))<2e-5
    cr=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);area=np.linalg.norm(cr,axis=1)*.5
    assert area.min()>1e-9 and (fi.min(),fi.max())==(0,len(w)-1)
    ed=np.concatenate([fi[:,[0,1]],fi[:,[1,2]],fi[:,[2,0]]]);counts=Counter(map(tuple,ed));assert all(x==1 and counts.get((k[1],k[0]))==1 for k,x in counts.items())
    assert len(w)-len(counts)//2+len(ix)==2
    graph=defaultdict(set)
    for u,v in ed:graph[int(u)].add(int(v))
    q=deque([0]);seen=set([0])
    while q:
        for v in graph[q.popleft()]:
            if v not in seen:q.append(v);seen.add(v)
    assert len(seen)==len(w)
    vol=float(np.einsum('ij,ij->i',a[:,0],np.cross(a[:,1],a[:,2])).sum()/6);assert vol>0.0001
    cos=np.sum((cr/np.linalg.norm(cr,axis=1,keepdims=True))*np.mean(n[ix],axis=1),axis=1)
    assert cos.min()>.10,(path.name,cos.min())
    duv=uv[ix];uvarea=(duv[:,1,0]-duv[:,0,0])*(duv[:,2,1]-duv[:,0,1])-(duv[:,2,0]-duv[:,0,0])*(duv[:,1,1]-duv[:,0,1])
    assert np.abs(uvarea).min()>1e-10,(path.name,'zero-area UV triangle')
    raw=path.read_bytes();sz=struct.unpack_from('<I',raw,12)[0];meta=json.loads(raw[20:20+sz])["extras"]
    def section(station,direction,limit):
        station=np.array([station[0],0,-station[1]])
        normal=np.array([direction[0],0,-direction[1]]);normal/=np.linalg.norm(normal)
        lat=np.cross(normal,[0,1,0])
        d=(a-station)@normal; points=[]
        for i,j in ((0,1),(1,2),(2,0)):
            mask=(d[:,i]*d[:,j]<0)
            b=a[mask,i]; c=a[mask,j];t=d[mask,i]/(d[mask,i]-d[mask,j]);points.extend(b+(c-b)*t[:,None])
        q=np.array(points);l=(q-station)@lat
        q=q[np.abs(l)<limit];l=(q-station)@lat
        assert len(l)>3,(path.name,station,'missing section')
        return [float(np.ptp(l)),float(np.min(q[:,1])),float(np.max(q[:,1]))]
    ctrls=meta["control_stations_xzy"]
    base=section(ctrls[0][1][:2],np.array(ctrls[0][2][:2])-ctrls[0][0][:2],.28)
    assert .25<=base[0]<=.35,(path.name,"base width",base)
    tips=[]
    for c in ctrls:
        sec=section(c[-2][:2],np.array(c[-1][:2])-c[-3][:2],.10)
        assert .032<=sec[0]<=.068 and sec[2]<.005,(path.name,"buried taper section",sec)
        tips.append(sec)
    mini=p.min(axis=0);maxi=p.max(axis=0);size=maxi-mini
    assert 1.50<=size[0]<=3.0 and .04<=maxi[1]<=.15
    assert mini[0]<-.23 and mini[1]<-.12
    # Cross section beyond attachment at x>0 must remain low and grounded.
    central=section(ctrls[0][len(ctrls[0])//2][:2],np.array(ctrls[0][len(ctrls[0])//2+1][:2])-ctrls[0][len(ctrls[0])//2-1][:2],.23)
    assert central[1]<-.05 and .04<=central[2]<=.15,(path.name,"centre contact",central)
    return dict(file=path.name,sha256=hashlib.sha256(path.read_bytes()).hexdigest(),triangles=len(ix),volume_m3=round(vol,6),size_m=np.round(size,4).tolist(),basal_y_m=round(float(mini[1]),4),crest_y_m=round(float(maxi[1]),4),base_section_w_low_high_m=np.round(base,4).tolist(),central_section_w_low_high_m=np.round(central,4).tolist(),buried_taper_sections_w_low_high_m=np.round(tips,4).tolist(),splits=meta["splits"],min_normal_cos=round(cos.min(),4))

def raster(p,f,ax,ay,limits,n=180):
    pts=np.column_stack((p@ax,p@ay))
    x0,y0,x1,y1=limits;scale=(n-8)/max(x1-x0,y1-y0)
    xy=(pts-[(x1+x0)/2,(y1+y0)/2])*np.array([scale,-scale])+n/2
    xy=np.rint(xy).astype(int);im=Image.new('1',(n,n));d=ImageDraw.Draw(im)
    for t in xy[f]:d.polygon([tuple(row) for row in t],fill=1)
    return np.asarray(im,dtype=bool)
def pair_iou(a,b):
    p,_,_,f=load_glb(a);q,_,_,g=load_glb(b);allpos=np.vstack((p,q)); out=[]
    for yaw in range(0,180,30):
        for pitch in [0,20,55]:
            t,u=map(math.radians,(yaw,pitch));ax=np.array([math.cos(t),0,-math.sin(t)]);ay=np.array([-math.sin(t)*math.sin(u),math.cos(u),-math.cos(t)*math.sin(u)])
            x=allpos@ax;y=allpos@ay;limits=(x.min(),y.min(),x.max(),y.max());m=raster(p,f,ax,ay,limits);n=raster(q,g,ax,ay,limits)
            out.append(float(np.count_nonzero(m&n)/np.count_nonzero(m|n)))
    assert min(out)>.89,(a.name,'LOD silhouette IoU',min(out))
    return round(min(out),4),round(float(np.mean(out)),4)
def main():
    ap=argparse.ArgumentParser();ap.add_argument('--assets',type=Path,default=ASSETS);ap.add_argument('--report',type=Path);args=ap.parse_args()
    rows=[measure(p) for p in sorted(args.assets.glob('*.glb'))];assert len(rows)==8
    pairs=[]
    for i in range(0,8,2):
        a,b=rows[i],rows[i+1];assert a['triangles']+b['triangles']<=1800
        v=pair_iou(args.assets/a['file'],args.assets/b['file']);pairs.append({'pair':a['file'][:-7],'lod_iou_min':v[0],'lod_iou_mean':v[1]})
    r={'models':rows,'pairs':pairs,'direction_samples_per_pair':18,'topology':'8/8 one component, closed two-manifold, Euler=2; positive volume, nondegenerate position/UV faces, outward normal agreement'}
    if args.report:args.report.write_text(json.dumps(r,indent=2)+'\n')
    print('GLB_TOPOLOGY 8/8; LOD IoU(pair-min,mean)',pairs)
if __name__=='__main__':main()
