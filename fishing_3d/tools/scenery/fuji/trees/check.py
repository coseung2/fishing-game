#!/usr/bin/env python3
"""Inspect the shipped GLBs, including welded topology and projected LOD coverage.
CPU silhouettes are an engineering check, not a play-camera photo or RTX review.
"""
import argparse,base64,json,struct,math,hashlib,zlib
from pathlib import Path
import numpy as np
from shell_audit import inspect as audit_solid_shells
from PIL import Image,ImageDraw,ImageFilter
root=Path(__file__).resolve().parents[4]; assets=root/'assets/photoreal/fuji/trees'

def decode(path,units=False,height=6.):
    raw=path.read_bytes();magic,version,n,length,tag=struct.unpack_from('<4sIII4s',raw);assert (magic,version,n,tag)==(b'glTF',2,len(raw),b'JSON');g=json.loads(raw[20:20+length]);buf=raw[28+length:]
    def read(i):
        a=g['accessors'][i]; vv=g['bufferViews'][a['bufferView']]; d={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]; n={'SCALAR':1,'VEC3':3,'VEC4':4,'VEC2':2}[a['type']]
        return np.frombuffer(buf,dtype=d,count=a['count']*n,offset=vv.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
    assert [n['name'] for n in g['nodes']]==['l0','l1','l2','l3']
    levels=[];records=[];original={};previous=None;span=lambda a:float(np.sqrt(np.max(np.sum((a[:,None,:]-a[None,:,:])**2,axis=-1))))
    model_height=max(float(g['accessors'][p['attributes']['POSITION']]['max'][1]) for p in g['meshes'][0]['primitives'])
    for lv,mesh in enumerate(g['meshes']):
        ll=[]
        for prim in mesh['primitives']:
            att=prim['attributes'];p=read(att['POSITION']);n=read(att['NORMAL']);f=read(prim['indices']).reshape(-1,3);c=read(att['COLOR_0'])
            if int(prim['material'])==1:
                uv2=read(att['TEXCOORD_1']);delta=(np.column_stack((uv2[:,0],c[:,3]/255.,uv2[:,1]))-.5)*1.12
                if units:
                    rows=np.frombuffer(zlib.decompress(base64.b64decode(prim['extras']['units'])),dtype='<u4').reshape(-1,3)
                    q=0;k=0;seen=set();dmax=[];rel=[];hues=[];anchor_error=[]
                    for tag,nv,nf in rows.tolist():
                        assert tag not in seen;seen.add(tag)
                        part=p[q:q+nv].astype(float); ix=f[k:k+nf].astype(int)-q
                        assert ix.min()>=0 and ix.max()<nv  # no polygon ever spans two leaves
                        here=part-delta[q:q+nv];anchor_error.append(float(np.ptp(here,axis=0).max()))
                        # World metric bound: 6 m specimen vs largest possible 13 m stand tree,
                        # using actual quantized exported UV2/colour-alpha and the vertex shader.
                        near=part*(6./model_height);far=(part-delta[q:q+nv]*(1.-6./13.))*(13./model_height)
                        physical=span(far);dmax.append(physical)
                        if lv==0:original[tag]=span(near)
                        assert tag in original
                        rel.append(physical/original[tag]);rgb=c[q:q+nv,:3].mean(axis=0);hues.append(float(rgb[1]/max(1.,rgb[0])))
                        q+=nv;k+=nf
                    assert q==len(p) and k==len(f) and max(rel)<=1.50 and max(anchor_error)<.0046,(path,lv,max(rel),max(anchor_error))
                    assert previous is None or seen.issubset(previous), 'a leaf cannot jump to a new shoot in a lower LOD'
                    previous=seen
                    if path.stem=='momiji':
                        pc=np.quantile(hues,[.1,.5,.9])
                        assert pc[2]-pc[0]>.07 and (not records or abs(pc[1]-records[0]['linear_G_per_R_p10_p50_p90'][1])<.025),(path,lv,'lost autumn pigments',pc)
                    records.append({'units':len(rows),'max_actual_13m_vs_corresponding_6m_L0':round(max(rel),4),'physical_max_diameter_m':round(max(dmax),4),'max_encoded_anchor_error_m':round(max(anchor_error),5),'linear_G_per_R_p10_p50_p90':[round(float(h),3) for h in np.quantile(hues,[.1,.5,.9])]})
                p=p-delta*(1.-min(1.,6./height))
            ll.append((p,n,f,c))
        levels.append(ll)
    return (levels,records) if units else levels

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
    g,units=decode(path,units=True);result={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'individual_foliage_world_bounds':units,'oriented_shells_and_skin_intersections':audit_solid_shells(path),'levels':[],'coverage':[]};diag=None
    if out:diag=Image.new('RGB',(4*310,2*310),(239,239,233))
    for i,ll in enumerate(g):
        t=[topo(*surface[:3]) for surface in ll];allp=np.vstack([s[0] for s in ll]);result['levels'].append({'surfaces':t,'aabb':np.round([allp.min(axis=0),allp.max(axis=0)],3).tolist()});assert all(not s['degenerate'] and not s['unpaired_edges'] and not s['nonmanifold_edges'] and not s['edge_winding_errors'] and s['opposing_normal_fraction']<.002 for s in t),result['levels'][-1]
        if diag:
            for j,az in enumerate([30,120]):
                img=projected(ll,az,310,illustrate=True);ImageDraw.Draw(img).text((7,7),f'{path.stem}, L{i}, {az}deg',fill=(0,0,0));diag.paste(img,(i*310,j*310))
    if out:out.mkdir(parents=True,exist_ok=True);diag.save(out/(path.stem+'_geometry.png'))
    # At 1080p vertical FOV 70, 38/104/165 m a 10 m frame spans 203/74/47 px.
    # Supersampling prevents subpixel needles from wrongly counting as thick rectangles.
    for i,extent in enumerate([203,74,47]):
        pairs=[]
        for az in [0,45,90,135,180,225,270,315]:
            ims=[]
            for ll in g[i:i+2]:
                rendered=projected(ll,az,3*extent).resize((extent,extent),Image.Resampling.LANCZOS);a=np.asarray(rendered,dtype=float)/255.;ims.append(a)
            a,b=ims;sil_a=a>.42;sil_b=b>.42;d=float((b.sum()-a.sum())/a.sum());s=float(np.count_nonzero(sil_a&sil_b)/max(1,np.count_nonzero(sil_a|sil_b)));pairs.append([round(d,3),round(s,3)])
        assert max(abs(delta) for delta,_ in pairs)<=.08, (path.name,i,pairs)
        assert min(iou for _,iou in pairs)>=.80, (path.name,i,pairs)
        result['coverage'].append({'pair':f'{i}->{i+1}','yaw_every_45deg_area_delta_signed_and_iou':pairs})
    # Actual *natural stand* transition with the physical-size shader active.
    # Large rooted trees must not turn their foliage into palm-sized cutouts.
    # Spatial IoU here is a positional diagnostic, not an art/signoff score.
    result['grove_transition_44m']={}
    for size in (6.,10.,13.):
        gg=decode(path,height=size);h=max(float(x[0][:,1].max()) for x in gg[0]);pixels=round(10.*size/h*540/math.tan(math.radians(35.))/44.)
        vals=[]
        for az in range(0,360,45):
            a,b=[np.asarray(projected(gg[lv],az,pixels*3).resize((pixels,pixels),Image.Resampling.LANCZOS),float)/255. for lv in (2,3)]
            vals.append([round(float((b.sum()-a.sum())/a.sum()),4),round(float(np.count_nonzero((a>.42)&(b>.42))/max(1,np.count_nonzero((a>.42)|(b>.42)))),4)])
        result['grove_transition_44m'][str(size)]=vals
    return result
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,default=assets);a.add_argument('--diagnostics',type=Path);a.add_argument('--json',type=Path);args=a.parse_args();r={k:check(args.assets/(k+'.glb'),args.diagnostics) for k in ['momiji','kuromatsu']};j=json.dumps(r,indent=2);print(j)
    if args.json:args.json.write_text(j+'\n')
