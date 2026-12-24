#!/usr/bin/env python3
"""CPU projection of the serialized real grove and alpha-tested 3D envelopes.
No claim of GPU performance or visual signoff. Exact physical camera distances,
8 azimuths and 65m far start. Does not relax the original ±8%/0.80 mask gate.
"""
import argparse,json,math
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
import grow,grove,check

def decode(path):
 j,buf,arr=grove.read(path);nodes={n['name']:j['meshes'][n['mesh']] for n in j['nodes']}
 def surfaces(name,tree_height=10.):
  out=[]
  for m,q in enumerate(nodes[name]['primitives']):
   a=q['attributes'];p=arr(a['POSITION']).astype(float);n=arr(a['NORMAL']);f=arr(q['indices']).reshape(-1,3);c=arr(a['COLOR_0'])
   if m and name!='grove_l5':
    uv=arr(a['TEXCOORD_1']);extent=.16 if path.stem=='momiji' else .88
    delta=(np.column_stack((uv[:,0],c[:,3]/255.,uv[:,1]))-.5)*extent
    p=p-delta*(1.-min(1.,6./tree_height))
   out.append((p,n,f,c))
  return out
 return j,arr,nodes,surfaces

def far_mask(path,arr,node,surfs,az,extent,distance=70.,tree_height=10.):
 # Actual asset's far branch atlas+envelope UVs, alpha-tested at shader's
 # .32 threshold. Affine orthographic raster projected per actual face.
 q=node['primitives'][1];att=q['attributes'];p=arr(att['POSITION']);n=arr(att['NORMAL']);uv=arr(att['TEXCOORD_0']);f=arr(q['indices']).reshape(-1,3)
 mask=np.asarray(check.projected(surfs[:1],az,extent),np.uint8).copy()
 dense=Image.open(path.parent/('grove_'+path.stem+'_rgba.webp')).getchannel('A')
 transition=path.parent/('grove_'+path.stem+'_transition_rgba.webp')
 if transition.exists():
  sparse=Image.open(transition).getchannel('A')
  t=float(np.clip((distance-75.)/60.,0,1));weight=t*t*(3.-2.*t)
  x,y=np.meshgrid(np.arange(dense.width),np.arange(dense.height));h=(52.9829189*((x*.06711056+y*.00583715)%1.))%1.
  alpha=Image.fromarray(np.where(h<weight,np.asarray(dense),np.asarray(sparse)).astype('u1'))
 else:alpha=dense
 alpha=alpha.point(lambda v:255 if v>=.32*255 else 0)
 aw,ah=alpha.size;az=math.radians(az);cam=np.array([math.sin(az),.12,math.cos(az)]);cam/=np.linalg.norm(cam);right=np.array([math.cos(az),0,-math.sin(az)]);up=np.cross(cam,right)
 components=np.sort(np.abs(cam));primary=components[-1];secondary=components[-2]
 hmix=float(np.clip((tree_height-7.)/6.,0.,1.));hmix=hmix*hmix*(3.-2.*hmix)
 xx,yy=np.meshgrid(np.arange(aw),np.arange(ah));rnd=(52.9829189*((xx*.109561+yy*.037227+13.73)%1.))%1.
 face_textures={}
 scale=extent/10.;screen=np.column_stack(((p@right)*scale+extent*.5,extent*.90-(p@up)*scale))
 assert len(p)%4==0 and len(f)==len(p)//2
 for base in range(0,len(p),4):
  facing=float(cam@n[base])
  if facing<=0.:continue
  ax=int(np.argmax(np.abs(n[base])))
  if ax not in face_textures:
   normalized=min(1.,math.sqrt(facing/max(primary,.0001))*(1.-.30*secondary/max(primary,.0001)))
   weight=1.-hmix+hmix*normalized
   face_textures[ax]=Image.fromarray(np.where(rnd<weight,np.asarray(alpha),0).astype('u1'))
  poly=screen[base:base+4];src=uv[base:base+4]*[aw,ah]
  a=np.column_stack((poly[[0,1,3]],np.ones(3)));det=np.linalg.det(a)
  if abs(det)<1e-10:continue
  mat=np.linalg.solve(a,src[[0,1,3]])
  lo=np.maximum(0,np.floor(poly.min(0)-1).astype(int));hi=np.minimum(extent,np.ceil(poly.max(0)+2).astype(int));sz=hi-lo
  if np.any(sz<=0):continue
  mat[2]+=lo@mat[:2];ulo=np.maximum(0,np.floor(src.min(0)-3).astype(int));uhi=np.minimum([aw,ah],np.ceil(src.max(0)+4).astype(int));mat[2]-=ulo
  coeff=tuple(mat[:,0])+tuple(mat[:,1])
  tile=face_textures[ax].crop((*ulo,*uhi)).transform(tuple(sz),Image.Transform.AFFINE,coeff,resample=Image.Resampling.BILINEAR)
  clip=Image.new('L',tuple(sz));ImageDraw.Draw(clip).polygon([tuple(x-lo) for x in poly],fill=255)
  dst=mask[lo[1]:hi[1],lo[0]:hi[0]];dst[:]=np.maximum(dst,np.minimum(np.asarray(tile),np.asarray(clip)))
 return Image.fromarray(mask)

def test(path):
 j,arr,nodes,surfaces=decode(path);high=max(float(x[0][:,1].max()) for x in surfaces('l0',6.))
 result={'sha256':grow.hashfile(path),'tiers':{},'transitions':{}}
 for name in ('grove_l2','grove_l3','grove_l4','grove_l5'):
  ss=surfaces(name);topo=[check.topo(*z[:3]) for z in ss]
  assert all(not t['degenerate'] and not t['unpaired_edges'] and not t['nonmanifold_edges'] and not t['edge_winding_errors'] and t['opposing_normal_fraction']<.002 for t in topo), (name,topo)
  result['tiers'][name]={'triangles':sum(t['triangles'] for t in topo),'topology':topo}
 for size in (7.,10.,13.):
  gg={name:surfaces(name,size) for name in ('grove_l2','grove_l3','grove_l4','grove_l5')}
  for near,far,dist in [('grove_l2','grove_l3',11),('grove_l3','grove_l4',35),('grove_l4','grove_l5',70)]:
   px=round(10.*size/high*540/math.tan(math.radians(35.))/dist)
   pairs=[]
   for az in range(0,360,45):
    a=check.projected(gg[near],az,3*px).resize((px,px),Image.Resampling.LANCZOS)
    b=(far_mask(path,arr,nodes[far],gg[far],az,3*px,dist,size) if far=='grove_l5' else check.projected(gg[far],az,3*px)).resize((px,px),Image.Resampling.LANCZOS)
    aa,bb=np.asarray(a,float)/255.,np.asarray(b,float)/255.;delta=float((bb.sum()-aa.sum())/max(1,aa.sum()));iou=float(np.count_nonzero((aa>.42)&(bb>.42))/max(1,np.count_nonzero((aa>.42)|(bb>.42))))
    pairs.append([round(delta,5),round(iou,5)])
   print(path.stem,size,near,far,px,pairs,flush=True)
   result['transitions'][f'{size:g}m_{near}_{far}']={'distance_m':dist,'projection_px':px,'yaw_each45deg':pairs,'pass':max(abs(a) for a,b in pairs)<=.08 and min(b for a,b in pairs)>=.80,'local_area_25_pass':max(abs(a) for a,b in pairs)<=.25}
 if (path.parent/('grove_'+path.stem+'_transition_rgba.webp')).exists():
  # Same normalized viewport extent at every distance isolates atlas
  # density movement from perspective minification. Actual GPU/camera
  # movement remains a separate RTX check.
  result['far_motion_normalized_75_to_135m']={}
  gg=surfaces('grove_l5',10.);px=round(10.*10./high*540/math.tan(math.radians(35.))/75.)
  for az in range(0,360,45):
   masks=[np.asarray(far_mask(path,arr,nodes['grove_l5'],gg,az,3*px,d).resize((px,px),Image.Resampling.LANCZOS),float)/255. for d in (75,90,105,120,135)]
   pairs=[]
   for aa,bb in zip(masks,masks[1:]):
    pairs.append([round(float((bb.sum()-aa.sum())/max(1,aa.sum())),5),round(float(np.count_nonzero((aa>.42)&(bb>.42))/max(1,np.count_nonzero((aa>.42)|(bb>.42)))),5)])
   result['far_motion_normalized_75_to_135m'][str(az)]=pairs
 return result

if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,required=True);a.add_argument('--json',type=Path,required=True);p=a.parse_args()
 out={kind:test(p.assets/(kind+'.glb')) for kind in ('momiji','kuromatsu')};p.json.write_text(json.dumps(out,indent=2)+'\n')
 print('GROVE_STRICT_OLD_COVERAGE_PASS',all(x['pass'] for species in out.values() for x in species['transitions'].values()))
 print('GROVE_LOCAL_AREA25_PASS',all(x['local_area_25_pass'] for species in out.values() for x in species['transitions'].values()))
