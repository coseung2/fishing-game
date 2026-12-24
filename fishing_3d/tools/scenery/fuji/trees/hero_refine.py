#!/usr/bin/env python3
"""Additional actual hero-only L2/L3 foliage for 35m transition.
Run after grove.py (grove independently retains its exact tested source).
Preserve hero L0/L1 and all different grove geometry/atlas bytes.
"""
import argparse,json,struct,hashlib,zlib,base64
from pathlib import Path
import numpy as np
import grow

def main():
 a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,required=True);a.add_argument('--mesh-cache',type=Path);p=a.parse_args();out=p.assets
 for kind in ('momiji','kuromatsu'):
  path=out/(kind+'.glb');raw=path.read_bytes();ln=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+ln]);buf=raw[28+ln:]
  g=grow.GLB(kind);cache=p.mesh_cache/(kind+'_hero.glb') if p.mesh_cache else None
  if cache is not None and cache.exists():
   tmp=cache.read_bytes();run=struct.unpack_from('<I',tmp,12)[0];g.j=json.loads(tmp[20:20+run]);g.buf=bytearray(tmp[28+run:])
  else:
   plan=grow.skeleton(kind);prior=j['meshes'][1]['primitives'][1]['extras'];rows=np.frombuffer(zlib.decompress(base64.b64decode(prior['units'])),dtype='<u4').reshape(-1,3);allowed=set(rows[:,0].tolist())
   for lv in (2,3):
    ss=grow.level_mesh(plan,kind,lv,allowed,False,True);allowed=set(t for t,nv,nf in ss[1].members);g.add(lv,ss);print(kind,'hero',lv,[len(x.f) for x in ss],flush=True)
   if cache is not None:
    cache.parent.mkdir(parents=True,exist_ok=True);g.save(cache)
  # Repack only hero L2/L3; original grove aliases for pine must continue
  # to refer to the OLD, compact source l2 rather than refined hero l2.
  if kind=='kuromatsu':
   for n in j['nodes']:
    if n['name']=='grove_l2':
     n['mesh']=len(j['meshes']);j['meshes'].append(j['meshes'][2].copy());break
  # Existing accessors/buffers remain immutable. Append new two hero meshes'
  # accessor ranges; no existing geometry or atlas changes. Old hero l2/3
  # accessors may be safely compacted later; actual source alias preserved.
  while len(buf)%4:buf+=b'\0'
  start=len(buf);acc_off=len(j['accessors']);view_off=len(j['bufferViews'])
  for view in g.j['bufferViews']:
   view['byteOffset']+=start;j['bufferViews'].append(view)
  for acc in g.j['accessors']:
   acc['bufferView']+=view_off;j['accessors'].append(acc)
  for index,m in enumerate(g.j['meshes']):
   lv=index+2
   m['name']='l%d'%lv
   for q in m['primitives']:
    q['indices']+=acc_off;q['attributes']={k:v+acc_off for k,v in q['attributes'].items()}
   j['meshes'][lv]=m
  data=buf+g.buf;data+=b'\0'*(-len(data)%4);j['buffers']=[{'byteLength':len(data)}]
  # Compact unreferenced old hero accessor ranges, retaining actual serialized
  # arrays byte-for-byte and all still-referenced old grove alias geometry.
  used=sorted({i for mesh in j['meshes'] for q in mesh['primitives'] for i in [q['indices'],*q['attributes'].values()]})
  lookup={a:i for i,a in enumerate(used)};newacc=[];newviews=[];newdata=bytearray()
  for i in used:
   acc=dict(j['accessors'][i]);v=dict(j['bufferViews'][acc['bufferView']]);offset=v.get('byteOffset',0);blob=data[offset:offset+v['byteLength']]
   while len(newdata)%4:newdata.append(0)
   v['byteOffset']=len(newdata);newdata.extend(blob);acc['bufferView']=len(newviews);newviews.append(v);newacc.append(acc)
  for mesh in j['meshes']:
   for q in mesh['primitives']:
    q['indices']=lookup[q['indices']];q['attributes']={k:lookup[v] for k,v in q['attributes'].items()}
  while len(newdata)%4:newdata.append(0)
  j['accessors']=newacc;j['bufferViews']=newviews;j['buffers']=[{'byteLength':len(newdata)}]
  js=json.dumps(j,separators=(',',':'),ensure_ascii=True).encode();js+=b' '*(-len(js)%4)
  full=struct.pack('<4sII',b'glTF',2,28+len(js)+len(newdata))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(newdata),b'BIN\0')+newdata
  path.write_bytes(full);sha=hashlib.sha256(full).hexdigest();print(kind,sha,len(full),flush=True)
  report=out/'grove_bake.json';m=json.loads(report.read_text());m[kind]['hero_refined_sha256']=sha;m[kind]['final_sha256']=sha;report.write_text(json.dumps(m,indent=2)+'\n')
  bake=out/'bake.json';m=json.loads(bake.read_text());m['species'][kind].update(sha256=sha,bytes=len(full))
  for i in (2,3):m['species'][kind]['bark_foliage_triangles'][i]=[j['accessors'][q['indices']]['count']//3 for q in j['meshes'][i]['primitives']]
  m['hero_refine_generator']='hero_refine.py 1.0';bake.write_text(json.dumps(m,indent=2)+'\n')
if __name__=='__main__':main()
