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

def socket_check(anchors,wood):
    # Actual serialized bark mesh. Candidate bark faces are spatially bucketed
    # by their 3D bounds; exact barycentric rays test either side of a socket.
    from collections import defaultdict
    p,_,f,_=wood;tri=p[f].astype(float);cell=.075;bins=defaultdict(list)
    for i,t in enumerate(tri):
        lo=np.floor((t.min(0)-.015)/cell).astype(int);hi=np.floor((t.max(0)+.015)/cell).astype(int)
        for x in range(lo[0],hi[0]+1):
            for y in range(lo[1],hi[1]+1):
                for z in range(lo[2],hi[2]+1):bins[(x,y,z)].append(i)
    max_gap=0.;bad=[];groups=defaultdict(list)
    for tag,a in anchors:groups[tuple(np.floor(a/cell).astype(int))].append((tag,a))
    for key,group in groups.items():
        ix=bins.get(key,[])
        if not ix:bad.extend(t for t,a in group);continue
        tags=[t for t,a in group];aa=np.asarray([a for t,a in group])
        q=tri[ix];u=q[:,1]-q[:,0];v=q[:,2]-q[:,0];best=np.full(len(aa),np.inf)
        t=aa[:,None,:]-q[None,:,0,:];w=np.cross(t,u[None,:,:])
        for r in np.eye(3):
            cross=np.cross(r,v);det=np.einsum('ij,ij->i',u,cross);valid=np.abs(det)>1.e-12
            safe=np.where(valid,det,1.);b1=np.einsum('mij,ij->mi',t,cross)/safe[None,:]
            b2=(w@r)/safe[None,:];d=np.einsum('mij,ij->mi',w,v)/safe[None,:]
            hit=valid[None,:]&(b1>=-1.e-7)&(b2>=-1.e-7)&(b1+b2<=1.0000001)
            plus=np.min(np.where(hit & (d>=0.),d,np.inf),axis=1)
            minus=np.min(np.where(hit & (d<=0.),-d,np.inf),axis=1)
            best=np.minimum(best,np.maximum(plus,minus))
        okay=best<=.016
        bad.extend(tags[k] for k in np.flatnonzero(~okay))
        if np.any(okay):max_gap=max(max_gap,float(best[okay].max()))
    return {'count':len(anchors),'unbracketed_sockets':len(bad),'max_bracket_distance_m':round(max_gap,5),'first_unbracketed_ids':bad[:8]}

def decode(path,units=False,height=6.):
    raw=path.read_bytes();magic,version,n,length,tag=struct.unpack_from('<4sIII4s',raw);assert (magic,version,n,tag)==(b'glTF',2,len(raw),b'JSON');g=json.loads(raw[20:20+length]);buf=raw[28+length:]
    def read(i):
        a=g['accessors'][i]; vv=g['bufferViews'][a['bufferView']]; d={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]; n={'SCALAR':1,'VEC3':3,'VEC4':4,'VEC2':2}[a['type']]
        return np.frombuffer(buf,dtype=d,count=a['count']*n,offset=vv.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
    names=[n['name'] for n in g['nodes']]
    wanted=['l0','l1','l2','l3']+(['grove_l2','grove_l3','grove_l4','grove_l5'] if 'grove_l5' in names else ['grove_l2','grove_l3'] if path.stem=='momiji' else [])
    assert names==wanted
    physical=[g['meshes'][n['mesh']] for n in g['nodes'] if n['name']!='grove_l5']
    levels=[];records=[];original={};previous=None;span=lambda a:float(np.sqrt(np.max(np.sum((a[:,None,:]-a[None,:,:])**2,axis=-1))))
    model_height=max(float(g['accessors'][p['attributes']['POSITION']]['max'][1]) for p in g['meshes'][0]['primitives'])
    for lv,mesh in enumerate(physical):
        if lv==4:previous=None
        ll=[]
        for prim in mesh['primitives']:
            att=prim['attributes'];p=read(att['POSITION']);n=read(att['NORMAL']);f=read(prim['indices']).reshape(-1,3);c=read(att['COLOR_0'])
            if int(prim['material'])==1:
                uv2=read(att['TEXCOORD_1']);delta=(np.column_stack((uv2[:,0],c[:,3]/255.,uv2[:,1]))-.5)*(.16 if path.stem=='momiji' else .88)
                if units:
                    rows=np.frombuffer(zlib.decompress(base64.b64decode(prim['extras']['units'])),dtype='<u4').reshape(-1,3)
                    q=0;k=0;seen=set();dmax=[];rel=[];hues=[];anchor_error=[];anchors=[];bands=[0,0,0,0]
                    for tag,nv,nf in rows.tolist():
                        assert tag not in seen;seen.add(tag)
                        part=p[q:q+nv].astype(float); ix=f[k:k+nf].astype(int)-q
                        assert ix.min()>=0 and ix.max()<nv  # no polygon ever spans two leaves
                        here=part-delta[q:q+nv];anchor_error.append(float(np.ptp(here,axis=0).max()))
                        anchors.append((tag,here.mean(axis=0)))
                        # World metric bound: 6 m specimen vs largest possible 13 m stand tree,
                        # using actual quantized exported UV2/colour-alpha and the vertex shader.
                        near=part*(6./model_height);far=(part-delta[q:q+nv]*(1.-6./13.))*(13./model_height)
                        physical=span(far);dmax.append(physical)
                        if path.stem=='momiji':
                            assert .05<=physical<=.07,(lv,tag,physical)
                            assert .05<=span(near)<=.07,(lv,tag,span(near))
                        if lv==0:original[tag]=span(near)
                        assert tag in original
                        rel.append(physical/original[tag]);rgb=c[q:q+nv,:3].mean(axis=0);ratio=float(rgb[1]/max(1.,rgb[0]));hues.append(ratio)
                        if path.stem=='momiji':
                            # Four actual material bands, not shader tint claims:
                            # green is G/R >1, orange >.18, darker red low linear R.
                            band=3 if ratio>1. else 2 if ratio>.18 else 0 if rgb[0]<58. else 1
                            bands[band]+=1
                        q+=nv;k+=nf
                    assert q==len(p) and k==len(f) and max(rel)<=1.50 and max(anchor_error)<(.00065 if path.stem=='momiji' else .0036),(path,lv,max(rel),max(anchor_error))
                    assert previous is None or seen.issubset(previous), 'a leaf cannot jump to a new shoot in a lower LOD'
                    previous=seen
                    if path.stem=='momiji':
                        assert min(bands)>0,(lv,bands)
                        pc=np.quantile(hues,[.1,.5,.9])
                        assert pc[2]-pc[0]>.07 and (not records or abs(pc[1]-records[0]['linear_G_per_R_p10_p50_p90'][1])<.025),(path,lv,'lost autumn pigments',pc)
                    sockets=socket_check(anchors,ll[0])
                    if sockets is not None:
                        assert sockets['unbracketed_sockets']==0,(path,lv,sockets)
                    records.append({'socket_bark_brackets':sockets,'pigment_counts_dark_red_red_orange_green':bands if path.stem=='momiji' else None,'units':len(rows),'max_actual_13m_vs_corresponding_6m_L0':round(max(rel),4),'physical_min_diameter_m':round(min(dmax),4),'physical_max_diameter_m':round(max(dmax),4),'max_encoded_anchor_error_m':round(max(anchor_error),5),'linear_G_per_R_p10_p50_p90':[round(float(h),3) for h in np.quantile(hues,[.1,.5,.9])]})
                p=p-delta*(1.-min(1.,6./height))
            ll.append((p,n,f,c))
        levels.append(ll)
    return (levels,records) if units else levels

def trunk_dbh(glb_levels,kind,tree_height=6.):
    p,_,f,_=glb_levels[0][0];h=max(float(x[0][:,1].max()) for x in glb_levels[0]);y=1.3*h/tree_height
    # Generator's first shell: first 10 rings x23 maple or 31 rings x64 pine.
    nface=460 if kind=='momiji' else 3968
    tri=p[f[:nface]].astype(float);pts=[]
    for t in tri:
        for a,b in zip(t,np.roll(t,-1,axis=0)):
            if (a[1]-y)*(b[1]-y)<0:
                pts.append(a+(b-a)*((y-a[1])/(b[1]-a[1])))
    assert pts
    xz=np.array(pts)[:,[0,2]]*tree_height/h
    spans=[float(np.ptp(xz@np.array([math.cos(a),math.sin(a)]))) for a in np.arange(8)*math.pi/8]
    return min(spans)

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
    if path.stem=='momiji':
        dbh=trunk_dbh(g,path.stem)
        ratio=units[0]['physical_max_diameter_m']/dbh
        result['leaf_to_main_trunk_width_at_1_3m']={'treeHeight_m':6.,'dbh_min_over_8_yaws_m':round(dbh,5),'max_leaf_diameter_world_m':units[0]['physical_max_diameter_m'],'conservative_leaf_to_trunk_width':round(ratio,5)}
        assert ratio<=.3,result['leaf_to_main_trunk_width_at_1_3m']
    if out:diag=Image.new('RGB',(4*310,2*310),(239,239,233))
    for i,ll in enumerate(g):
        t=[topo(*surface[:3]) for surface in ll];allp=np.vstack([s[0] for s in ll]);result['levels'].append({'surfaces':t,'aabb':np.round([allp.min(axis=0),allp.max(axis=0)],3).tolist()});assert all(not s['degenerate'] and not s['unpaired_edges'] and not s['nonmanifold_edges'] and not s['edge_winding_errors'] and s['opposing_normal_fraction']<.002 for s in t),result['levels'][-1]
        if diag:
            for j,az in enumerate([30,120]):
                img=projected(ll,az,310,illustrate=True);ImageDraw.Draw(img).text((7,7),f'{path.stem}, L{i}, {az}deg',fill=(0,0,0));diag.paste(img,(i*310,j*310))
    if out:out.mkdir(parents=True,exist_ok=True);diag.save(out/(path.stem+'_geometry.png'))
    # At 1080p vertical FOV 70, 38/104/165 m a 10 m frame spans 203/74/47 px.
    # Supersampling prevents subpixel needles from wrongly counting as thick rectangles.
    for i,extent in enumerate([551,220,103] if len(g)>=7 else [203,74,47]):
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
            a,b=[np.asarray(projected(gg[lv],az,pixels*3).resize((pixels,pixels),Image.Resampling.LANCZOS),float)/255. for lv in ((4,5) if path.stem=='momiji' else (2,3))]
            vals.append([round(float((b.sum()-a.sum())/a.sum()),4),round(float(np.count_nonzero((a>.42)&(b>.42))/max(1,np.count_nonzero((a>.42)|(b>.42)))),4)])
        result['grove_transition_44m'][str(size)]=vals
    return result
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,default=assets);a.add_argument('--diagnostics',type=Path);a.add_argument('--json',type=Path);args=a.parse_args();r={k:check(args.assets/(k+'.glb'),args.diagnostics) for k in ['momiji','kuromatsu']};j=json.dumps(r,indent=2);print(j)
    if args.json:args.json.write_text(j+'\n')
