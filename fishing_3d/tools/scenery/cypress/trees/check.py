#!/usr/bin/env python3
"""Inspect the shipped GLBs, including welded topology and projected LOD coverage.
CPU silhouettes are an engineering check, not a play-camera photo or RTX review.
"""
import argparse, json,struct,math,hashlib
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
root=Path(__file__).resolve().parents[4]; assets=root/'assets/photoreal/cypress/trees'

def decode(path):
    raw=path.read_bytes();magic,version,n,length,tag=struct.unpack_from('<4sIII4s',raw);assert (magic,version,n,tag)==(b'glTF',2,len(raw),b'JSON');g=json.loads(raw[20:20+length]);buf=raw[28+length:]
    def read(i):
        a=g['accessors'][i]; vv=g['bufferViews'][a['bufferView']]; d={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]; n={'SCALAR':1,'VEC3':3,'VEC4':4,'VEC2':2}[a['type']]
        return np.frombuffer(buf,dtype=d,count=a['count']*n,offset=vv.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
    assert [n['name'] for n in g['nodes']]==['l0','l1','l2','l3'];return [[(read(p['attributes']['POSITION']),read(p['attributes']['NORMAL']),read(p['indices']).reshape(-1,3),read(p['attributes']['COLOR_0'])) for p in mesh['primitives']] for mesh in g['meshes']]

def topo(p,n,f):
    assert f.min()>=0 and f.max()<len(p);assert np.all(np.isfinite(p));assert np.max(abs(np.linalg.norm(n,axis=1)-1))<.002
    # Weld identical seam UVs and cap/perimeter normal splits, but not nearby distinct needles.
    _,ids=np.unique(p,axis=0,return_inverse=True);faces=ids[f];ge=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]);area=np.linalg.norm(ge,axis=1);deg=int(np.sum(area<2e-11));rawedges=np.concatenate([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]);edges=np.sort(rawedges,axis=1)
    unique,ei,counts=np.unique(edges,axis=0,return_inverse=True,return_counts=True);signs=np.where(rawedges[:,0]<rawedges[:,1],1,-1);b=np.bincount(ei,weights=signs,minlength=len(unique));bound=int((counts%2!=0).sum());wrong=int((b!=0).sum())
    signed=np.sum(ge*(n[f[:,0]]+n[f[:,1]]+n[f[:,2]]),axis=1);wrong_norm=float((signed<-1e-7).mean());return {'triangles':len(f),'degenerate':deg,'unpaired_edges':bound,'nonmanifold_edges':int((counts>2).sum()),'edge_winding_errors':wrong,'opposing_normal_fraction':round(wrong_norm,4)}

def projected(surfs,az,size,wood=True,illustrate=False,frame=24.):
    az=math.radians(az);cam=np.array([math.sin(az),.12,math.cos(az)]);cam/=np.linalg.norm(cam);u=np.array([math.cos(az),0,-math.sin(az)]);up=np.cross(cam,u);scale=size/frame; all_faces=[]
    im=Image.new('RGB' if illustrate else 'L',(size,size),(229,232,224) if illustrate else 0);draw=ImageDraw.Draw(im)
    for m,(p,n,f,c) in enumerate(surfs):
        if not wood and not m:continue
        pos=np.column_stack(((p@u)*scale+size*.5,size*.90-(p@up)*scale)); xy=(pos[f]*1).astype(np.int32); flat=xy.reshape(-1,6).tolist()
        if illustrate:
            color=c[f[:,:1]].squeeze(axis=1)[:,:3]/255.; color=np.clip(color,0,1)**(1/2.2)
            if m==0:color*=np.array([.46,.37,.28]);
            light=.70+.26*np.clip(n[f[:,0]]@np.array([.24,.67,.53]),0,1);rgb=(color*light[:,None]*255).clip(0,255).astype(np.uint8);z=p@cam;zs=z[f].mean(axis=1);all_faces.extend(zip(zs,flat,rgb.tolist()))
        else:
            for x in flat:draw.polygon(x,fill=255)
    if illustrate:
        all_faces.sort(key=lambda s:s[0])
        for z,x,c in all_faces:draw.polygon(x,fill=tuple(c))
    return im

def check(path,out):
    g=decode(path); result={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'levels':[],'coverage':[]}; diag=None
    scene=path.stem;frame=1.1 if scene=='knee' else 18.4 if scene=='water_oak' else 25.
    if out:diag=Image.new('RGB',(4*420,2*420),(239,239,233))
    for i,ll in enumerate(g):
        t=[topo(*surface[:3]) for surface in ll]
        allp=np.vstack([s[0] for s in ll])
        result['levels'].append({'surfaces':t,'aabb':np.around([allp.min(axis=0),allp.max(axis=0)],3).tolist()})
        if diag:
            for j,az in enumerate([12,100]):
                im=projected(ll,az,420,illustrate=True,frame=frame);ImageDraw.Draw(im).text((5,10),f"{scene} L{i} / {az}",fill=(50,50,50));diag.paste(im,(i*420,j*420))
    if diag:out.mkdir(parents=True,exist_ok=True);diag.save(out/(scene+'.jpg'),quality=87)
    # Full projected canopies viewed around Y; edge pixels coverage-weighted, not
    # just min/max bounds. Each pair at its actual distance, 1080p, 70deg vertical.
    if scene!='knee':
        for lv,distance in [(0,27),(1,92),(2,142),(2,35 if scene=='water_oak' else 46)]:
            px=round(frame*540/(math.tan(math.radians(35))*distance));pairs=[]
            for az in range(0,360,45):
                a,b=[np.asarray(projected(parts,az,2*px,frame=frame).resize((px,px),Image.Resampling.LANCZOS),float)/255. for parts in g[lv:lv+2]]
                iou=np.count_nonzero((a>.42)&(b>.42))/max(1,np.count_nonzero((a>.42)|(b>.42)))
                pairs.append([round(float((b.sum()-a.sum())/a.sum()),4),round(float(iou),4)])
            result['coverage'].append({'distance_m':distance,'a_to_b_areas_iou_yaw_step_45':pairs})
    return result
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,default=assets);a.add_argument('--diagnostics',type=Path);a.add_argument('--json',type=Path);args=a.parse_args()
    results={k:check(args.assets/(k+'.glb'),args.diagnostics) for k in ('bald_fluted','bald_fork','water_oak','knee')}
    if args.json:args.json.write_text(json.dumps(results,indent=2)+'\n')
    bad=0
    for k,r in results.items():
        for i,level in enumerate(r['levels']):
            faults=[s for s in level['surfaces'] if any(s[kn] for kn in ('degenerate','unpaired_edges','nonmanifold_edges','edge_winding_errors')) or s['opposing_normal_fraction']>.002]
            if faults:bad+=1;print('INVALID',k,i,faults)
        print(k,'tris',[sum(s['triangles'] for s in l['surfaces']) for l in r['levels']],'AABB',r['levels'][0]['aabb'])
        for p in r['coverage']:
            m=p['a_to_b_areas_iou_yaw_step_45'];area=max(abs(e[0]) for e in m);overlap=min(e[1] for e in m)
            is_bulk=p['distance_m'] in (35,46)
            if area>(.095 if is_bulk else .065) or overlap<(.80 if is_bulk else .855):
                bad+=1;print('LOD COVERAGE GATE FAILED',k,p)
            print(p['distance_m'],round(area,4),round(overlap,4))
    if bad:raise SystemExit(bad)
