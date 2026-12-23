#!/usr/bin/env python3
"""Inspect the shipped GLBs, including welded topology and projected LOD coverage.
CPU silhouettes are an engineering check, not a play-camera photo or RTX review.
"""
import argparse, json,struct,math,hashlib
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
root=Path(__file__).resolve().parents[4]; assets=root/'assets/photoreal/fuji/trees'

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

def projected(surfs,az,size,wood=True,illustrate=False):
    az=math.radians(az);cam=np.array([math.sin(az),.12,math.cos(az)]);cam/=np.linalg.norm(cam);u=np.array([math.cos(az),0,-math.sin(az)]);up=np.cross(cam,u);scale=size/10.; all_faces=[]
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
    g=decode(path);result={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'levels':[],'coverage':[]};diag=None
    if out:diag=Image.new('RGB',(4*310,2*310),(239,239,233))
    for i,ll in enumerate(g):
        t=[topo(*surface[:3]) for surface in ll];allp=np.vstack([s[0] for s in ll]);result['levels'].append({'surfaces':t,'aabb':np.round([allp.min(axis=0),allp.max(axis=0)],3).tolist()});assert all(not s['degenerate'] and not s['unpaired_edges'] and not s['nonmanifold_edges'] and not s['edge_winding_errors'] and s['opposing_normal_fraction']<.002 for s in t),result['levels'][-1]
        if diag:
            for j,az in enumerate([30,120]):
                img=projected(ll,az,310,illustrate=True);ImageDraw.Draw(img).text((7,7),f'{path.stem}, L{i}, {az}deg',fill=(0,0,0));diag.paste(img,(i*310,j*310))
    if out:out.mkdir(parents=True,exist_ok=True);diag.save(out/(path.stem+'_geometry.png'))
    # At 1080p vertical FOV 70, 27/92/165 m a 10 m frame spans 286/84/47 px.
    # Supersampling prevents subpixel needles from wrongly counting as thick rectangles.
    for i,extent in enumerate([286,84,47]):
        pairs=[]
        for az in [0,45,90,135,180,225,270,315]:
            ims=[]
            for ll in g[i:i+2]:
                rendered=projected(ll,az,3*extent).resize((extent,extent),Image.Resampling.LANCZOS);a=np.asarray(rendered,dtype=float)/255.;ims.append(a)
            a,b=ims;sil_a=a>.42;sil_b=b>.42;d=float((b.sum()-a.sum())/a.sum());s=float(np.count_nonzero(sil_a&sil_b)/max(1,np.count_nonzero(sil_a|sil_b)));pairs.append([round(d,3),round(s,3)])
        assert max(abs(delta) for delta,_ in pairs)<=.08, (path.name,i,pairs)
        assert min(iou for _,iou in pairs)>=.80, (path.name,i,pairs)
        result['coverage'].append({'pair':f'{i}->{i+1}','yaw_every_45deg_area_delta_signed_and_iou':pairs})
    return result
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,default=assets);a.add_argument('--diagnostics',type=Path);a.add_argument('--json',type=Path);args=a.parse_args();r={k:check(args.assets/(k+'.glb'),args.diagnostics) for k in ['momiji','kuromatsu']};j=json.dumps(r,indent=2);print(j)
    if args.json:args.json.write_text(j+'\n')
