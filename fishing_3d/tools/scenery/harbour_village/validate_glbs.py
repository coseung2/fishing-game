#!/usr/bin/env python3
"""Validate the bytes used by the game, not just Blender source-level counts. Stdlib only."""
import argparse, array, json, math, struct
from pathlib import Path
from hashlib import sha256
P=argparse.ArgumentParser();P.add_argument('asset_dir',nargs='?',type=Path,default=Path(__file__).resolve().parents[3]/'assets/photoreal/harbour_village')
P.add_argument('--output',type=Path);args=P.parse_args();base=args.asset_dir
def readglb(path):
    raw=path.read_bytes();mag,version,size=struct.unpack_from('<4s2I',raw)
    assert (mag,version,size)==(b'glTF',2,len(raw))
    ln,typ=struct.unpack_from('<I4s',raw,12);assert typ==b'JSON'
    g=json.loads(raw[20:20+ln]); blen,btype=struct.unpack_from('<I4s',raw,20+ln);assert btype==b'BIN\0'
    data=raw[28+ln:28+ln+blen];assert len(data)==blen
    assert len(g['nodes'])==1 and len(g['meshes'])==1 and not g.get('images'),"Expect one mesh, no sidecars"
    assert all('uri' not in x for x in g['buffers'])
    def accessor(i):
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];ct=a['componentType']
        cc={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[ct];n={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
        fmt='<'+cc*n;s=struct.calcsize(fmt);d=v.get('byteStride',s);start=v.get('byteOffset',0)+a.get('byteOffset',0)
        assert d>=s and start+(a['count']-1)*d+s<=v.get('byteOffset',0)+v['byteLength']<=len(data)
        return [struct.unpack_from(fmt,data,start+j*d) for j in range(a['count'])]
    count=0;pos=[];surfaces=[];deg=0
    for k in g['meshes'][0]['primitives']:
        assert k.get('mode',4)==4
        q=k['attributes'];assert {'POSITION','NORMAL','TEXCOORD_0','COLOR_0'}<=q.keys()
        p=accessor(q['POSITION']);no=accessor(q['NORMAL']);uv=accessor(q['TEXCOORD_0']);col=accessor(q['COLOR_0'])
        assert len(p)==len(no)==len(uv)==len(col)
        assert all(math.isfinite(e) for a in (p,no,uv,col) for v in a for e in v)
        assert all(.98<sum(t*t for t in n)<1.02 for n in no)
        idx=[i[0] for i in accessor(k['indices'])]
        assert len(idx)%3==0 and min(idx)>=0 and max(idx)<len(p)
        for j in range(0,len(idx),3):
            a,b,c=[p[ii] for ii in idx[j:j+3]];u=[b[t]-a[t] for t in range(3)];v=[c[t]-a[t] for t in range(3)]
            area=sum((u[t]*v[(t+1)%3]-u[(t+1)%3]*v[t])**2 for t in range(3))
            if area<1e-20:deg+=1
        m=g['materials'][k['material']];surfaces.append(m['name'])
        if m['name']=='glass':assert m.get('alphaMode')=='BLEND' or m.get('alphaMode')=='MASK'
        count+=len(idx)//3;pos.extend(p)
    assert len(surfaces)==len(set(surfaces))<=4
    lo=[min(p[i] for p in pos) for i in range(3)];hi=[max(p[i] for p in pos) for i in range(3)]
    assert abs(lo[1])<.0001 and abs(lo[0]+hi[0])<.0001 and abs(lo[2]+hi[2])<.0001
    assert deg==0, (path.name,'degenerate triangles',deg)
    return dict(file=path.name,triangles=count,materials=surfaces,aabb_m=[list(map(lambda x:round(x,4),lo)),list(map(lambda x:round(x,4),hi))],sha256=sha256(raw).hexdigest(),bytes=len(raw))
metrics=json.loads((base/'asset_metrics.json').read_text(encoding='utf8'))
assert len(metrics)==8 and len(list(base.glob('*.glb')))==16
rows=[]
for variant,m in sorted(metrics.items()):
    for lod in ['near','far']:
        s=readglb(base/f'{variant}_{lod}.glb');lo,hi=s['aabb_m']
        assert abs(hi[0]-lo[0]-m['nominal_width_m'])<.001 and abs(hi[2]-lo[2]-m['nominal_depth_m'])<.001
        assert s['triangles']==m[lod]['triangles']
        assert s['triangles']<=(15000 if lod=='near' else 2000)
        if m['main_storeys']:assert set(s['materials'])=={'wall','roof','joinery','glass'}
        rows.append(s)
        print(f"{s['file']:<26} {s['triangles']:>5} triangles  {len(s['materials'])} surfaces  {s['sha256'][:12]}")
if args.output: args.output.write_text(json.dumps(rows,indent=2)+'\n',encoding='utf-8')
print('PASS: indices, normals, UVs, colors, transparent glass, counts, pivots, footprints, self-contained GLB and hashes.')

