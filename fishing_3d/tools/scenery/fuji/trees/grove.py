#!/usr/bin/env python3
"""Offline Fuji grove LODs from actual dense GLB bytes. No map/RNG edits.
Run grow.py first, then grove.py --assets <that output>. Keep the four hero
meshes, exact close grove source, compact actual near/mid leaf subsets and
far-only textured 3D branch envelopes (not whole-tree billboard).
"""
import argparse,base64,hashlib,json,math,struct,zlib
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
import grow

def read(path):
 raw=path.read_bytes();ln=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+ln]);buf=raw[28+ln:]
 def arr(i):
  a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];w={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
  return np.frombuffer(buf,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']],offset=v.get('byteOffset',0)+a.get('byteOffset',0),count=a['count']*w).reshape(-1,w)
 return j,buf,arr

def leaves(j,arr,idx):
 q=j['meshes'][idx]['primitives'][1];a=q['attributes'];rows=np.frombuffer(zlib.decompress(base64.b64decode(q['extras']['units'])),dtype='<u4').reshape(-1,3)
 return rows,arr(a['POSITION']),arr(a['NORMAL']),arr(a['TEXCOORD_0']),arr(a['COLOR_0']),arr(q['indices']).reshape(-1,3),arr(a['TEXCOORD_1'])

def chain(plan):
 out={};last={};bud=0
 for b in plan.branches:
  last[b.order]=b.key
  if b.order==5:
   bud+=1;out[bud]=(last.get(3),last.get(4),b.key)
 return out

def real_wood(plan,keep,kind):
 wood=grow.Surface()
 chains=chain(plan);ids=set(x for k in keep for x in chains[k] if x is not None)
 for b in plan.branches:
  if b.order<=2 or b.key in ids:grow.tube(wood,b,3,kind=='kuromatsu')
 return wood

def far_wood(plan,kind):
 wood=grow.Surface()
 for b in plan.branches:
  # Main trunk, major leaders/boughs. No floating mesh at the stem; fine
  # foliage silhouette is sampled from the exact near source mesh below.
  if b.order==1 and b.points[-1,1]<.2:continue # ground-level roots below one pixel at 65m
  if b.order==2:grow.fine_support(wood,b)
  elif b.order<2:grow.tube(wood,b,3,kind=='kuromatsu')
 return wood

def ordered_shoots(source,plan,allowed=None):
 rows=source[0];present=set(int(x)//64 for x in rows[:,0])
 if allowed is not None:present&=allowed
 keys=np.array(sorted(present));pts=np.array([(plan.buds[k-1].base+plan.buds[k-1].end)*.5 for k in keys])
 dist=np.full(len(keys),np.inf);pick=[];priority=np.array([grow.randkey(int(k)*13) for k in keys])
 for i in range(len(keys)):
  k=np.argmax(dist if i else priority);pick.append(int(keys[k]));delta=np.sum((pts-pts[k])**2,axis=1);dist=np.minimum(dist,delta);dist[k]=-1
 return pick

def subset_units(source,plan,kind,selected):
 rows,p,n,uv,c,f,uv2=source;out=grow.Surface();v0=f0=0
 for tag,nv,nf in rows.tolist():
  key=tag//64
  if key in selected:
   base=len(out.p);b=plan.buds[key-1];node=(tag%64)//2
   at=grow.blend(b.base,b.end,.12+.81*node/7 if kind=='momiji' else .11+.82*node/10)
   out.p.extend(p[v0:v0+nv]);out.n.extend(n[v0:v0+nv]);out.uv.extend(uv[v0:v0+nv]);out.c.extend(c[v0:v0+nv,:3]/255.)
   out.f.extend(tuple(int(k-v0+base) for k in tri) for tri in f[f0:f0+nf])
   out.members.append((tag,nv,nf));out.anchors[tag]=at
  v0+=nv;f0+=nf
 return out

def capped_subset(source,plan,kind,cap,allowed=None):
 # One costed deterministic pass; no repeated dense geometry regeneration.
 chains=chain(plan);cost={}
 for b in plan.branches:
  if b.order in (3,4):cost[b.key]=6
  elif b.order==5:cost[b.key]=8
  elif kind=='kuromatsu' and b.order==1 and b.points[-1,1]<.2:cost[b.key]=0
  else:
   n=(6,4,3)[b.order];q=len(b.points)
   if q>5:q=len(list(range(0,q-1,2))+[q-1])
   if b.order>=2 and q>3:q=3
   cost[b.key]=2*n*q
 current=sum(cost[b.key] for b in plan.branches if b.order<=2)
 counts={}
 for tag,nv,nf in source[0].tolist():counts[tag//64]=counts.get(tag//64,0)+nf
 selected=set();used=set()
 for k in ordered_shoots(source,plan,allowed):
  new=set(x for x in chains[k] if x is not None)-used
  extra=counts[k]+sum(cost[x] for x in new)
  if current+extra>cap:continue
  current+=extra;used.update(new);selected.add(k)
 wood=real_wood(plan,selected,kind);leaf=subset_units(source,plan,kind,selected)
 assert len(wood.f)+len(leaf.f)<=cap,(len(wood.f),len(leaf.f),current,cap)
 return wood,leaf,selected

def atlas_and_envelopes(source,kind,out):
 rows,p,n,uv,c,f,uv2=source;groups={};v0=f0=0
 extent=.16 if kind=='momiji' else .88
 d=(np.column_stack((uv2[:,0],c[:,3]/255.,uv2[:,1]))-.5)*extent
 # Far atlas calibrated to nominal 10m grove tree; each leaf is baked at
 # 6/10 of original model size around its own exact petiole, not inflated.
 pp=p-d*.4
 for tag,nv,nf in rows.tolist():
  bud=tag//64
  if kind=='momiji' and bud>510:bud=(bud-511)//2+1
  secondary=(bud-1)//6;group=(secondary//5)*2+int(secondary%5>=2)
  groups.setdefault(group,[]).append(f[f0:f0+nf]);v0+=nv;f0+=nf
 tiles=16;sz=64;pad=3;atlas=Image.new('RGBA',(tiles*sz,tiles*sz),(0,0,0,0));surf=grow.Surface();records=[]
 # Each face is actual 3D box surface; six orthographic projections of the
 # exact model geometry produce alpha silhouettes. No camera-facing node.
 for gi in sorted(groups):
  ix=np.concatenate(groups[gi],axis=0);tri=pp[ix];flat=tri.reshape(-1,3)
  lo=flat.min(0)-.008;hi=flat.max(0)+.008;center=(lo+hi)*.5
  for side,(ax,sg) in enumerate(( (0,-1),(0,1),(1,-1),(1,1),(2,-1),(2,1) )):
   normal=np.eye(3)[ax]*sg;u=(ax+1)%3;v=(ax+2)%3
   # Orthographic projection basis with guaranteed outward winding.
   uu=np.eye(3)[u];vv=np.eye(3)[v]
   if np.dot(np.cross(uu,vv),normal)<0:vv=-vv
   face=np.tile(center,(4,1));face[:,ax]=hi[ax] if sg>0 else lo[ax]
   umin,umax=lo[u],hi[u];vmin,vmax=lo[v],hi[v]
   # texture v increases downward; geometry positive v along direction vv
   face[:,u]=[umin,umax,umax,umin]
   face[:,v]=[vmin,vmin,vmax,vmax] if vv[v]>0 else [vmax,vmax,vmin,vmin]
   pu=(tri[:,:,u]-umin)/max(umax-umin,1e-8)
   pv=(tri[:,:,v]-vmin)/max(vmax-vmin,1e-8)
   if vv[v]<0:pv=1.-pv
   xy=np.stack((pu,1.-pv),axis=-1)
   # 2x supersample for real small leaf edges.
   ss=2;im=Image.new('RGBA',(sz*ss,sz*ss),(0,0,0,0));draw=ImageDraw.Draw(im)
   color=np.mean(c[ix,:3],axis=1)/255.;rgb=np.clip(np.where(color<=.0031308,12.92*color,1.055*color**(1/2.4)-.055)*255,0,255).astype('u1')
   z=np.mean(tri@normal,axis=1);order=np.argsort(z,kind='stable')
   for k in order:
    poly=((pad+xy[k]*(sz-pad*2-1))*ss).tolist();draw.polygon([tuple(t) for t in poly],fill=tuple(int(x) for x in rgb[k])+(255,))
   im=im.resize((sz,sz),Image.Resampling.LANCZOS)
   # Preserve transparent texel colors from neighbors for mip filtering.
   from PIL import ImageFilter
   alpha=im.getchannel('A');rgbim=im.convert('RGB').filter(ImageFilter.MaxFilter(3));im=Image.merge('RGBA',(*rgbim.split(),alpha))
   tile=gi*6+side;tx=(tile%tiles)*sz;ty=(tile//tiles)*sz;atlas.paste(im,(tx,ty))
   # UV is top-origin like the texture / GLTF, same source basis.
   uv4=[((tx+pad+.5)/(tiles*sz),(ty+sz-pad-.5)/(tiles*sz)),((tx+sz-pad-.5)/(tiles*sz),(ty+sz-pad-.5)/(tiles*sz)),((tx+sz-pad-.5)/(tiles*sz),(ty+pad+.5)/(tiles*sz)),((tx+pad+.5)/(tiles*sz),(ty+pad+.5)/(tiles*sz))]
   ids=[surf.vertex(face[k],normal,uv4[k],(1.,1.,1.)) for k in range(4)]
   surf.face(ids[0],ids[1],ids[2]);surf.face(ids[0],ids[2],ids[3])
   records.append({'group':int(gi),'side':side,'tile':[tx,ty,sz],'positions':face.tolist(),'source_triangles':len(ix),'alpha_occupancy':float(np.asarray(alpha).mean()/255)})
 atlas_path=out/('grove_'+kind+'_rgba.webp');atlas.save(atlas_path,lossless=True,method=4)
 return surf,records,atlas_path

def trim_builder(kind,j,buf,keep):
 # Preserve exact hero/close mesh and trim stale unused grove source bytes.
 g=grow.GLB(kind);g.j=j;g.j['meshes']=j['meshes'][:keep];g.j['nodes']=j['nodes'][:keep];g.j['scenes'][0]['nodes']=list(range(keep))
 used=[i for m in g.j['meshes'] for q in m['primitives'] for i in [q['indices'],*q['attributes'].values()]]
 na=max(used)+1;g.j['accessors']=g.j['accessors'][:na];nv=max(a['bufferView'] for a in g.j['accessors'])+1;g.j['bufferViews']=g.j['bufferViews'][:nv]
 end=max(v.get('byteOffset',0)+v['byteLength'] for v in g.j['bufferViews']);g.buf=bytearray(buf[:end])
 return g

def add_envelope(g,wood,foliage):
 # Append wood with generator's regular GLB method, plus independent
 # far-envelope FoliageImpostor primitive with atlas uv and no leaf-pivot data.
 prim=[]
 for mat,s in enumerate((wood,foliage)):
  p=np.array(s.p,dtype='<f4');n=np.array(s.n,dtype='<f4');uv=np.array(s.uv,dtype='<f4');col=np.clip(np.rint(np.array(s.c)*255),0,255).astype('u1');col=np.column_stack((col,np.full(len(p),255,np.uint8)))
  ix=np.array(s.f,dtype='<u2' if len(p)<=65535 else '<u4').flatten();att={'POSITION':g.accessor(p,5126,'VEC3',34962,True),'NORMAL':g.accessor(n,5126,'VEC3',34962),'TEXCOORD_0':g.accessor(uv,5126,'VEC2',34962),'COLOR_0':g.accessor(col,5121,'VEC4',34962,normed=True)}
  prim.append({'attributes':att,'indices':g.accessor(ix,5123 if ix.itemsize==2 else 5125,'SCALAR',34963),'material':0 if mat==0 else 2})
 g.j['materials'].append({'name':'FoliageImpostor','pbrMetallicRoughness':{'metallicFactor':0.,'roughnessFactor':.90},'doubleSided':False})
 m=len(g.j['meshes']);g.j['meshes'].append({'name':'grove_l5','primitives':prim});node=len(g.j['nodes']);g.j['nodes'].append({'name':'grove_l5','mesh':m});g.j['scenes'][0]['nodes'].append(node)

def main():
 cli=argparse.ArgumentParser();cli.add_argument('--assets',type=Path,required=True);a=cli.parse_args();out=a.assets;manifest=json.loads((out/'bake.json').read_text());reports={}
 for kind in ('momiji','kuromatsu'):
  path=out/(kind+'.glb');source_sha=grow.hashfile(path);j,buf,arr=read(path);plan=grow.skeleton(kind);highsrc=leaves(j,arr,0);mid_source=leaves(j,arr,4 if kind=='momiji' else 2)
  close=5 if kind=='momiji' else 4;g=trim_builder(kind,j,buf,close)
  if kind=='kuromatsu':
   node=len(g.j['nodes']);g.j['nodes'].append({'name':'grove_l2','mesh':2});g.j['scenes'][0]['nodes'].append(node)
  w,l,keys=capped_subset(mid_source,plan,kind,6000);g.add(3,(w,l),'grove_l3');near=[len(w.f),len(l.f),len(keys),len(l.members)]
  w,l,keys2=capped_subset(mid_source,plan,kind,2000,keys);g.add(4,(w,l),'grove_l4');mid=[len(w.f),len(l.f),len(keys2),len(l.members)]
  w=far_wood(plan,kind);envelope,records,atlas=atlas_and_envelopes(highsrc,kind,out);add_envelope(g,w,envelope);far=[len(w.f),len(envelope.f)]
  g.save(path);reports[kind]={'dense_source_sha256':source_sha,'final_sha256':grow.hashfile(path),'near_wood_leaf_shoots_units':near,'mid_wood_leaf_shoots_units':mid,'far_wood_envelope_triangles':far,'atlas_sha256':grow.hashfile(atlas),'atlas':atlas.name,'faces':records}
  print(kind,'near',near,'mid',mid,'far',far,flush=True)
  manifest['species'][kind]['dense_source_sha256']=source_sha;manifest['species'][kind]['sha256']=grow.hashfile(path);manifest['species'][kind]['bytes']=path.stat().st_size;manifest['species'][kind]['grove_near_mid_far_triangles']=[near[:2],mid[:2],far]
  manifest['species'][kind]['grove_atlas_sha256']=grow.hashfile(atlas)
 manifest['grove_generator']='grove.py 1.0';(out/'bake.json').write_text(json.dumps(manifest,indent=2)+'\n');(out/'grove_bake.json').write_text(json.dumps(reports,indent=2)+'\n')
if __name__=='__main__':main()
