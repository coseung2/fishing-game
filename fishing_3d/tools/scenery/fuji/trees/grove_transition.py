#!/usr/bin/env python3
"""Bake exact low-cost real mid geometry into identical 3D far envelope tiles.
Source: actual final GLB grove_l4, no generated/missing leaf reconstruction.
"""
import argparse,json,math
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
import grove,grow

def source_groups(path):
 j,buf,arr=grove.read(path);kind=path.stem
 mi=next(n['mesh'] for n in j['nodes'] if n['name']=='grove_l4')
 rows,p,n,uv,c,f,uv2=grove.leaves(j,arr,mi);extent=.16 if kind=='momiji' else .88
 d=(np.column_stack((uv2[:,0],c[:,3]/255.,uv2[:,1]))-.5)*extent;pp=p-d*.4;groups={};offset=0
 plan=grow.skeleton(kind);chains=grove.chain(plan);branch_groups={}
 def group_for(bud):
  if kind=='momiji' and bud>510:bud=(bud-511)//2+1
  sec=(bud-1)//6;return (sec//5)*2+int(sec%5>=2)
 for tag,nv,nf in rows.tolist():
  bud=tag//64;group=group_for(bud)
  tri=pp[f[offset:offset+nf]];rgb=np.mean(c[f[offset:offset+nf],:3],axis=1)/255.
  groups.setdefault(group,[]).append((tri,rgb))
  for key in chains[bud]:
   if key is not None:branch_groups[key]=group
  offset+=nf
 # Real mid fine twig geometry is part of transition silhouette. Keep coarse
 # trunk/boughs physical in the far GLB; bake only serialized order3-5
 # branches which the far coarse bark model intentionally omits.
 wood=j['meshes'][mi]['primitives'][0];a=wood['attributes'];wp=arr(a['POSITION']);wc=arr(a['COLOR_0']);wf=arr(wood['indices']).reshape(-1,3)
 bark=Image.open(grow.ROOT/'assets/photoreal'/('jolcham_oak_bark_01_diff.webp' if kind=='momiji' else 'knotted_pine_bark_diff.webp')).convert('RGB')
 bark_rgb=np.asarray(bark.resize((32,32)),float).mean(axis=(0,1))/255.;bark_linear=np.where(bark_rgb<=.04045,bark_rgb/12.92,((bark_rgb+.055)/1.055)**2.4)
 included=[b for b in plan.branches if b.order<=2 or b.key in branch_groups]
 replay=None
 for compact_primary in (False,True):
  seq=[]
  for b in included:
   tmp=grow.Surface()
   if compact_primary and b.order==2:grow.fine_support(tmp,b)
   else:grow.tube(tmp,b,3,kind=='kuromatsu')
   seq.append(len(tmp.f))
  if sum(seq)==len(wf):replay=seq;break
 assert replay is not None,(kind,len(wf))
 base=0
 for b,nf in zip(included,replay):
  if b.order>=3 and b.key in branch_groups and nf:
   ix=wf[base:base+nf];tri=wp[ix];rgb=np.mean(wc[ix,:3],axis=1)/255.*bark_linear[None,:]*.82
   groups.setdefault(branch_groups[b.key],[]).append((tri,rgb))
  base+=nf
 assert base==len(wf),(kind,base,len(wf))
 return groups

def bake(path,records):
 groups=source_groups(path);image=Image.new('RGBA',(1024,1024),(0,0,0,0));result=[]
 for row in records:
  face=np.asarray(row['positions']);tx,ty,sz=row['tile'];pad=3;ss=2;side=row['side'];ax=side//2;sign=1 if side%2 else -1
  normal=np.eye(3)[ax]*sign;u=(ax+1)%3;v=(ax+2)%3
  group=row['group'];im=Image.new('RGBA',(sz*ss,sz*ss),(0,0,0,0));draw=ImageDraw.Draw(im)
  if group in groups:
   tri=np.concatenate([x[0] for x in groups[group]],axis=0);rgb=np.concatenate([x[1] for x in groups[group]],axis=0)
   uu=face[1]-face[0];vv=face[3]-face[0];pu=((tri-face[0])@uu)/np.dot(uu,uu);pv=((tri-face[0])@vv)/np.dot(vv,vv)
   xy=np.stack((pu,1.-pv),axis=-1);rgb=np.clip(np.where(rgb<=.0031308,12.92*rgb,1.055*rgb**(1/2.4)-.055)*255,0,255).astype('u1')
   z=np.mean(tri@normal,axis=1)
   for k in np.argsort(z,kind='stable'):
    poly=((pad+xy[k]*(sz-pad*2-1))*ss).tolist();draw.polygon([tuple(t) for t in poly],fill=tuple(int(x) for x in rgb[k])+(255,))
  im=im.resize((sz,sz),Image.Resampling.LANCZOS);alpha=im.getchannel('A');rgbim=im.convert('RGB').filter(ImageFilter.MaxFilter(3));im=Image.merge('RGBA',(*rgbim.split(),alpha));image.paste(im,(tx,ty))
  result.append(float(np.asarray(alpha).mean()/255.))
 out=path.parent/('grove_'+path.stem+'_transition_rgba.webp');image.save(out,lossless=True,method=4)
 return out,result

if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--assets',type=Path,required=True);a=parser.parse_args();report=a.assets/'grove_bake.json';m=json.loads(report.read_text());bake_manifest=a.assets/'bake.json';b=json.loads(bake_manifest.read_text())
 for kind in ('momiji','kuromatsu'):
  path=a.assets/(kind+'.glb');out,alpha=bake(path,m[kind]['faces'])
  m[kind]['transition_atlas']=out.name;m[kind]['transition_atlas_sha256']=grow.hashfile(out);m[kind]['transition_alpha_occupancy_each_face']=alpha
  b['species'][kind]['grove_transition_atlas_sha256']=grow.hashfile(out)
  print(kind,out.name,grow.hashfile(out),out.stat().st_size,'mean_alpha',float(np.mean(alpha)),flush=True)
 report.write_text(json.dumps(m,indent=2)+'\n');bake_manifest.write_text(json.dumps(b,indent=2)+'\n')
