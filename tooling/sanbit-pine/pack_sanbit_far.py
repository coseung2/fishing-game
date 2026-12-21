#!/usr/bin/env python3
"""Pack baked views of the actual solid mid pine; no render assets downloaded."""
import argparse,hashlib,json,math,struct,zipfile
from pathlib import Path
import numpy as np
from scipy.ndimage import distance_transform_edt
from PIL import Image

W,H,VIEWS=192,288,48
THRESH=.45
def px(path): return np.asarray(Image.open(path).convert("RGBA"),dtype=np.float32)/255
def lin(a): return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
def encode(a):
    a=np.clip(a,0,1)
    return np.where(a<=.0031308,a*12.92,1.055*a**(1/2.4)-.055)
def reduce(a,w,h):
    if a.ndim==2:return np.asarray(Image.fromarray(a.astype(np.float32)).resize((w,h),Image.Resampling.BOX))
    return np.stack([reduce(a[:,:,i],w,h) for i in range(a.shape[2])],2)
def bleed(a,valid):
    if not np.any(valid):return a
    idx=distance_transform_edt(~valid,return_distances=False,return_indices=True)
    return a[idx[0],idx[1]]
def trace(a): return int(np.count_nonzero(a>=THRESH))
def uint(a):return np.rint(np.clip(a,0,1)*255).astype(np.uint8).tobytes()
def shape(w,h):
    while True:
        yield w,h
        if max(w,h)==1:return
        w=max(1,w//2);h=max(1,h//2)
def color_mips(c,n,m):
    opacity=c[:,:,3]
    # The three engine renders use the same ray geometry. Fail on a pass
    # where a channel would source a different plant/cutout.
    if not np.array_equal(opacity,n[:,:,3]) or not np.array_equal(opacity,m[:,:,3]):
        raise ValueError("different alpha coverage in albedo/geometry-normal/material captures")
    assert opacity.max()==1 and opacity.min()==0 and np.count_nonzero(opacity) > 1800
    base_color=lin(c[:,:,:3])*opacity[:,:,None]
    base_n=(n[:,:,:3]*2-1)*opacity[:,:,None]
    base_leaf=m[:,:,0]*opacity
    view_c=[];view_n=[];stats=[]
    base_cov=None
    for w,h in shape(W,H):
        a=reduce(opacity,w,h)
        rgb=reduce(base_color,w,h)/np.maximum(a[:,:,None],1e-7)
        ns=reduce(base_n,w,h)
        ns/=np.maximum(np.linalg.norm(ns,axis=2,keepdims=True),1e-7)
        msk=reduce(base_leaf,w,h)/np.maximum(a,1e-7)
        good=a>1e-5
        rgb=bleed(rgb,good)
        v=bleed(ns*.5+.5,good)
        mask=bleed(msk,good)
        if base_cov is None:
            base_cov=trace(a)/(w*h)
            mip_scale=1.0
        else:
            # Bounded coverage rescale. A single far texel cannot reproduce
            # every needle gap; verification reports alpha at each level.
            tq=np.quantile(a,1-base_cov)
            mip_scale=max(.85,min(2.2,THRESH/max(1e-5,tq)))
        a2=np.clip(a*mip_scale,0,1)
        view_c.append(uint(np.concatenate([encode(rgb),a2[:,:,None]],2)))
        view_n.append(uint(np.concatenate([v,mask[:,:,None]],2)))
        stats.append(dict(size=[w,h],scale=round(float(mip_scale),3),raw_alpha_coverage=round(trace(a)/(w*h),5),adjusted_alpha_coverage=round(trace(a2)/(w*h),5)))
    return b''.join(view_c),b''.join(view_n),stats
def main():
    p=argparse.ArgumentParser()
    p.add_argument('captures',type=Path);p.add_argument('output',type=Path);p.add_argument('receipt',type=Path)
    args=p.parse_args()
    stat={}; packed={}
    for i in range(VIEWS):
        c,n,mat=[px(args.captures/f'{q}_{i:02d}.png') for q in ('albedo','normal','material')]
        cv,nv,s=color_mips(c,n,mat);packed[f'c{i:02d}.rgba']=cv;packed[f'n{i:02d}.rgba']=nv;stat[i]=s
    receipt=json.loads((args.captures/'receipt.json').read_text())
    assert not receipt['failed'] and len(receipt['frames'])==VIEWS*3 and receipt['views']==VIEWS
    manifest={'version':2,'mid_geometry_sha256':receipt['mid_geometry_sha256'],'wood_source_sha256':receipt['wood_source_sha256'],'views':VIEWS,'pitch_degrees':receipt['pitch_degrees'],'width':W,'height':H,'vertical_span':receipt['vertical_span'],'center_y':receipt['center_y']}
    raw_memory=sum(len(v) for v in packed.values())
    packed['manifest.json']=json.dumps(manifest,sort_keys=True).encode('utf-8')
    with zipfile.ZipFile(args.output,'w') as z:
        for name,raw in packed.items():
            i=zipfile.ZipInfo(name,(1980,1,1,0,0,0));i.create_system=0;i.compress_type=zipfile.ZIP_DEFLATED
            z.writestr(i,raw,compresslevel=9)
    with zipfile.ZipFile(args.output) as z: assert z.testzip() is None
    meta={'sha256':hashlib.sha256(args.output.read_bytes()).hexdigest(),'bytes':args.output.stat().st_size,
          'engine_input_edge':THRESH,'view_count':VIEWS,'per_view_base':[W,H],
          'channels':'RGB sRGB, alpha silhouette. Second RGB signed-object-space normals encoded as unsigned, A foliage selector.',
          'render':str(args.captures.name),'uploaded_sources':0,'raw_memory_rgba8_mips':raw_memory,'manifest':manifest,
          'mips':stat}
    args.receipt.write_text(json.dumps(meta,indent=2)+'\n')
    print({k:v for k,v in meta.items() if k!='mips'})
    print('mip0 silhouette coverage', [s[0]['adjusted_alpha_coverage'] for s in stat.values()])
if __name__=='__main__':main()
