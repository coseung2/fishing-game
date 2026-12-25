#!/usr/bin/env python3
"""Verify actual window replacement binaries, UV2 back IDs and original shell/roof.
No third-party Python packages. Optional --baseline points at existing 16-GLB kit.
"""
import argparse,collections,hashlib,json,math,struct
from pathlib import Path
R=argparse.ArgumentParser()
R.add_argument('asset_dir',type=Path,nargs='?',default=Path(__file__).resolve().parents[3]/'assets/photoreal/harbour_village_windows')
R.add_argument('--baseline',type=Path)
R.add_argument('--output',type=Path)
args=R.parse_args()
def parse(path,markers=False):
    raw=path.read_bytes();magic,version,total=struct.unpack_from('<4s2I',raw);assert (magic,version,total)==(b'glTF',2,len(raw))
    length,chunk=struct.unpack_from('<I4s',raw,12);assert chunk==b'JSON'
    j=json.loads(raw[20:20+length]);ln,kind=struct.unpack_from('<I4s',raw,20+length);assert kind==b'BIN\0'
    data=raw[28+length:28+length+ln];assert len(data)==ln
    assert len(j['meshes'])==len(j['nodes'])==1 and not j.get('images') and all('uri' not in b for b in j['buffers'])
    def acc(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']]
        fmt='<'+{5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[a['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        size=struct.calcsize(fmt);step=v.get('byteStride',size);start=v.get('byteOffset',0)+a.get('byteOffset',0)
        assert start+(a['count']-1)*step+size<=v.get('byteOffset',0)+v['byteLength']<=len(data)
        return [struct.unpack_from(fmt,data,start+step*k) for k in range(a['count'])]
    prim={};pos=[];tri_count=0;groups={}
    for p in j['meshes'][0]['primitives']:
        assert p.get('mode',4)==4
        tag=j['materials'][p['material']]['name'];assert tag not in prim
        q=p['attributes'];required={'POSITION','NORMAL','COLOR_0','TEXCOORD_0'}|({'TEXCOORD_1'} if markers else set());assert required<=q.keys()
        verts=acc(q['POSITION']);norm=acc(q['NORMAL']);col=acc(q['COLOR_0']);tex=acc(q['TEXCOORD_0'])
        assert len(verts)==len(norm)==len(col)==len(tex) and all(math.isfinite(x) for a in (verts,norm,col,tex) for z in a for x in z)
        assert all(.98<sum(x*x for x in n)<1.02 for n in norm)
        idx=[x[0] for x in acc(p['indices'])];assert min(idx)>=0 and max(idx)<len(verts) and len(idx)%3==0
        if markers:
            uv2=acc(q['TEXCOORD_1']);assert len(uv2)==len(verts)
            ids=[]
            for i,(u,v) in enumerate(uv2):
                if abs(u)<1e-7:assert abs(v-1.)<1e-7;ids.append(-1)
                else:
                    rid=round(u*256.)-1
                    assert tag=='joinery' and 0<=rid<64 and abs(u-(rid+1)/256.)<1e-7 and abs(v-.625)<1e-7
                    ids.append(rid);groups.setdefault(rid,[]).append(verts[i])
        for k in range(0,len(idx),3):
            a,b,c=[verts[t] for t in idx[k:k+3]]
            u=[b[t]-a[t] for t in range(3)];v=[c[t]-a[t] for t in range(3)]
            area=sum((u[t]*v[(t+1)%3]-u[(t+1)%3]*v[t])**2 for t in range(3));assert area>1e-20,(path.name,'degenerate triangle')
            if markers:assert len({ids[t] for t in idx[k:k+3]})==1,(path.name,'mixed UV2 identity triangle')
        # Canonical triangle corners preserve geometry AND original colour; order irrelevant.
        tris=collections.Counter(tuple(sorted(tuple(verts[t])+tuple(norm[t])+tuple(col[t])+tuple(tex[t]) for t in idx[k:k+3])) for k in range(0,len(idx),3))
        prim[tag]={'tris':tris,'v':verts,'ix':idx};tri_count+=len(idx)//3;pos.extend(verts)
        if tag=='glass':assert j['materials'][p['material']].get('alphaMode') in ('BLEND','MASK')
    assert set(prim)=={'wall','roof','joinery','glass'}
    bounds=[[min(p[i] for p in pos) for i in range(3)],[max(p[i] for p in pos) for i in range(3)]]
    return {'triangles':tri_count,'materials':sorted(prim),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'bounds':bounds,'prim':prim,'groups':groups}
def dist(a,b):return math.sqrt(sum((x-y)**2 for x,y in zip(a,b)))
def rounded(p):return tuple(round(x,5) for x in p)
base=args.asset_dir;contract=json.loads((base/'window_contract.json').read_text());assert len(contract)==5 and len(list(base.glob('*.glb')))==10
rows=[]
for name,stats in sorted(contract.items()):
    for lod in ('near','far'):
        meta=stats[lod];path=base/(name+'_'+lod+'.glb');r=parse(path,True)
        assert r['triangles']==meta['triangles']<=(15000 if lod=='near' else 2000)
        assert len(r['materials'])==4 and set(r['groups'])==set(range(meta['window_count']))
        assert all(len(c)==4 for c in r['groups'].values())
        # Marker vertices must be exactly the opaque physical back-wall quad.
        for w in meta['windows']:
            g=r['groups'][w['id']]
            assert {rounded(v) for v in g}=={rounded(v) for v in w['back_corners']},(path.name,w['id'],'back quad')
            assert .08<=w['frame_depth_m']<=.15
            assert w['min_center_room_depth_m']>=.60
        lo,hi=r['bounds'];assert abs(lo[1])<.0001 and abs(hi[0]-lo[0]-stats['nominal_width_m'])<.001 and abs(hi[2]-lo[2]-stats['nominal_depth_m'])<.001
        baseline_match=None
        if args.baseline:
            old=parse(args.baseline/path.name)
            assert all(abs(a-b)<.00002 for u,v in zip(r['bounds'],old['bounds']) for a,b in zip(u,v)),(path.name,'AABB changed')
            for tag in ('wall','roof'):assert r['prim'][tag]['tris']==old['prim'][tag]['tris'],(path.name,tag,'outer geometry/material changed')
            # Prior outer glass front surface positions remain; near now adds thickness.
            def geom(p):
                vs=p['v'];ix=p['ix']
                return collections.Counter(tuple(sorted(rounded(vs[t]) for t in ix[k:k+3])) for k in range(0,len(ix),3))
            old_g=geom(old['prim']['glass']);new_g=geom(r['prim']['glass'])
            assert all(new_g[t]>=n for t,n in old_g.items()),(path.name,'old glass face changed')
            baseline_match=True
        rows.append({k:r[k] for k in ('sha256','bytes','bounds','triangles','materials')}|{'file':path.name,'rooms':meta['window_count'],'nominal_min_depth_m':min(w['min_center_room_depth_m'] for w in meta['windows']),'nominal_frame_min_m':min(w['frame_depth_m'] for w in meta['windows']),'nominal_frame_max_m':max(w['frame_depth_m'] for w in meta['windows']),'old_shell_roof_glass_match':baseline_match})
        print(f"{path.name:<26} {r['triangles']:>5} tris, rooms {meta['window_count']:>2}, frame {rows[-1]['nominal_frame_min_m']:.3f}..{rows[-1]['nominal_frame_max_m']:.3f}m, room >= {rows[-1]['nominal_min_depth_m']:.3f}m, old shell match {baseline_match}")
if args.output:args.output.write_text(json.dumps(rows,indent=2)+'\n',encoding='utf-8')
print("PASS: 10 actual house GLBs, exact envelope, original shell/roof and glazing fronts (when baseline supplied), 4 house surfaces, room marker IDs and depths, finite triangles/normals/UV/colors, LOD budgets.")
