#!/usr/bin/env python3
"""One alternate real grove density for RTX A/B from delivered d417 exact assets.
Retains hero, close and far meshes byte-for-byte; changes only actual nested
near/mid leaf subsets and support wood. 65m far atlas policy unchanged.
Run grove_transition.py on the output to bake matching actual sparse source.
"""
import argparse,json,struct,hashlib
from pathlib import Path
import grow,grove

EXPECTED={'momiji':'880add5ed5a77a89027aac5b7618fad8e017affc87afeb4306b2ce45f239e41d','kuromatsu':'94f8a745aa82648a5a62c1e8e4baa8b2164021388b35252d795d9ecc93712265'}
def rebuild(path,near_cap,mid_cap):
 kind=path.stem;before=grow.hashfile(path);assert before==EXPECTED[kind],(kind,before,'expected exact d417 source')
 j,buf,arr=grove.read(path);node={n['name']:n['mesh'] for n in j['nodes']}
 src=grove.leaves(j,arr,node['grove_l2']);plan=grow.skeleton(kind);g=grow.GLB(kind)
 w,l,keys=grove.capped_subset(src,plan,kind,near_cap);near=[len(w.f),len(l.f),len(keys),len(l.members)];g.add(3,(w,l),'grove_l3')
 w,l,keys2=grove.capped_subset(src,plan,kind,mid_cap,keys);mid=[len(w.f),len(l.f),len(keys2),len(l.members)];g.add(4,(w,l),'grove_l4')
 # Replace only the two visible near/mid physical mesh arrays; all hero,
 # other grove and far shaders/materials keep original serialized arrays.
 while len(buf)%4:buf+=b'\0'
 start=len(buf);acc_off=len(j['accessors']);view_off=len(j['bufferViews'])
 for v in g.j['bufferViews']:v['byteOffset']+=start;j['bufferViews'].append(v)
 for a in g.j['accessors']:a['bufferView']+=view_off;j['accessors'].append(a)
 for m in g.j['meshes']:
  for q in m['primitives']:
   q['indices']+=acc_off;q['attributes']={k:v+acc_off for k,v in q['attributes'].items()}
  j['meshes'][node[m['name']]]=m
 data=buf+g.buf;data+=b'\0'*(-len(data)%4)
 used=sorted({i for m in j['meshes'] for q in m['primitives'] for i in [q['indices'],*q['attributes'].values()]})
 lut={x:i for i,x in enumerate(used)};acc=[];views=[];out=bytearray()
 for i in used:
  a=dict(j['accessors'][i]);v=dict(j['bufferViews'][a['bufferView']]);offset=v.get('byteOffset',0);blob=data[offset:offset+v['byteLength']]
  while len(out)%4:out.append(0)
  v['byteOffset']=len(out);out.extend(blob);a['bufferView']=len(views);views.append(v);acc.append(a)
 for m in j['meshes']:
  for q in m['primitives']:
   q['indices']=lut[q['indices']];q['attributes']={k:lut[v] for k,v in q['attributes'].items()}
 while len(out)%4:out.append(0)
 j['accessors']=acc;j['bufferViews']=views;j['buffers']=[{'byteLength':len(out)}]
 js=json.dumps(j,separators=(',',':'),ensure_ascii=True).encode();js+=b' '*(-len(js)%4)
 full=struct.pack('<4sII',b'glTF',2,28+len(js)+len(out))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(out),b'BIN\0')+out
 path.write_bytes(full);sha=hashlib.sha256(full).hexdigest()
 report=path.parent/'grove_bake.json';m=json.loads(report.read_text());q=m[kind];q.update(density_source_sha256=before,final_sha256=sha,near_wood_leaf_shoots_units=near,mid_wood_leaf_shoots_units=mid);report.write_text(json.dumps(m,indent=2)+'\n')
 bake=path.parent/'bake.json';m=json.loads(bake.read_text());q=m['species'][kind];q.update(density_source_sha256=before,sha256=sha,bytes=len(full));q['grove_near_mid_far_triangles'][0]=near[:2];q['grove_near_mid_far_triangles'][1]=mid[:2];m['grove_density_generator']='grove_density.py 1.0';m['grove_density_caps']=[near_cap,mid_cap];bake.write_text(json.dumps(m,indent=2)+'\n')
 print(kind,near,mid,sha,len(full),flush=True)
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,required=True);a.add_argument('--near-cap',type=int,default=14000);a.add_argument('--mid-cap',type=int,default=8000);p=a.parse_args()
 for k in ('momiji','kuromatsu'):rebuild(p.assets/(k+'.glb'),p.near_cap,p.mid_cap)
