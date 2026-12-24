#!/usr/bin/env python3
"""Exact d417 vs alternate tree-only physical subset checks."""
import argparse,json
from pathlib import Path
import numpy as np
import grow,grove,check

def run(base,path):
 j,_,arr=grove.read(path);old,_,oldarr=grove.read(base);nodes={n['name']:j['meshes'][n['mesh']] for n in j['nodes']};onodes={n['name']:old['meshes'][n['mesh']] for n in old['nodes']}
 report={'source_sha256':grow.hashfile(base),'candidate_sha256':grow.hashfile(path),'unchanged_actual_meshes':{},'near_mid':{}}
 for name in ('l0','l1','l2','l3','grove_l2','grove_l5'):
  aa,bb=nodes[name]['primitives'],onodes[name]['primitives'];same=len(aa)==len(bb)
  for x,y in zip(aa,bb):
   same&=x['material']==y['material'] and set(x['attributes'])==set(y['attributes']) and np.array_equal(arr(x['indices']),oldarr(y['indices']))
   for a in x['attributes']:same&=np.array_equal(arr(x['attributes'][a]),oldarr(y['attributes'][a]))
  assert same,(path.name,name)
  report['unchanged_actual_meshes'][name]=True
 high=max(j['accessors'][q['attributes']['POSITION']]['max'][1] for q in nodes['l0']['primitives'])
 prev=None
 for name in ('grove_l2','grove_l3','grove_l4'):
  mi=next(n['mesh'] for n in j['nodes'] if n['name']==name);rows,p,n,uv,c,f,u2=grove.leaves(j,arr,mi);ids=set(rows[:,0].tolist())
  assert prev is None or ids.issubset(prev),(name,len(ids-prev));prev=ids
  if name=='grove_l2':continue
  q=nodes[name]['primitives'][0];a=q['attributes'];wood=(arr(a['POSITION']),arr(a['NORMAL']),arr(q['indices']).reshape(-1,3),arr(a['COLOR_0']))
  extent=.16 if path.stem=='momiji' else .88;delta=(np.column_stack((u2[:,0],c[:,3]/255.,u2[:,1]))-.5)*extent
  anchors=[];diam=[];band=[0,0,0,0];ratios=[];v0=f0=0;minvol=float('inf');nonpositive=0
  for tag,nv,nf in rows.tolist():
   part=p[v0:v0+nv];dd=delta[v0:v0+nv];anchors.append((tag,(part-dd).mean(0)))
   if path.stem=='momiji':
    for size in (6.,13.):
     z=(part-dd*(1.-6./size))*size/high;diam.append(float(np.sqrt(np.max(np.sum((z[:,None]-z[None,:,:])**2,axis=-1)))))
    rgb=c[v0:v0+nv,:3].mean(0);ratio=float(rgb[1]/max(1.,rgb[0]));ratios.append(ratio);band[3 if ratio>1. else 2 if ratio>.18 else 0 if rgb[0]<58 else 1]+=1
   tri=p[f[f0:f0+nf]].astype(float);tri-=tri.mean(axis=(0,1));vol=float(np.sum(tri[:,0]*np.cross(tri[:,1],tri[:,2]))/6.);minvol=min(minvol,vol);nonpositive+=vol<=0
   v0+=nv;f0+=nf
  socket=check.socket_check(anchors,wood);topo=[check.topo(*wood[:3]),check.topo(p,n,f)]
  assert socket['unbracketed_sockets']==0 and nonpositive==0 and all(not x['degenerate'] and not x['unpaired_edges'] and not x['nonmanifold_edges'] and not x['edge_winding_errors'] and x['opposing_normal_fraction']<.002 for x in topo)
  if diam:assert min(diam)>=.05 and max(diam)<=.07
  item={'units':len(rows),'nested':True,'socket':socket,'topology':topo,'min_signed_volume_model_m3':minvol,'nonpositive':nonpositive,'physical_leaf_world_6_13m':[min(diam),max(diam)] if diam else None,'pigments_dark_red_red_orange_green':band if diam else None,'linear_G_R_median':float(np.median(ratios)) if diam else None}
  report['near_mid'][name]=item;print(path.stem,name,item,flush=True)
 return report
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--baseline',type=Path,required=True);p.add_argument('--assets',type=Path,required=True);p.add_argument('--json',type=Path,required=True);a=p.parse_args()
 result={k:run(a.baseline/(k+'.glb'),a.assets/(k+'.glb')) for k in ('momiji','kuromatsu')};a.json.write_text(json.dumps(result,indent=2)+'\n')
