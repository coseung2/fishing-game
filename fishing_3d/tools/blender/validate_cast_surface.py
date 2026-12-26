"""Exact active baseline vs new nine LODs; no Blender or dependencies needed."""
import argparse, pathlib, struct, json, math, hashlib, collections
P=argparse.ArgumentParser()
P.add_argument('--baseline',type=pathlib.Path,required=True)
P.add_argument('--new',type=pathlib.Path,required=True)
P.add_argument('--out',type=pathlib.Path,required=True)
args=P.parse_args()
BASE='cf59e942ec8e7ae973c7ea09881a5264ed0fb454328b6b0ee4c2de9bc1a11326'
def parse(p):
    raw=p.read_bytes();magic,v,n=struct.unpack_from('<4sII',raw);assert (magic,v,n)==(b'glTF',2,len(raw))
    n=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+n]);b=raw[28+n:]
    def a(i):
        x=j['accessors'][i];v=j['bufferViews'][x['bufferView']]
        fmt='<'+{5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[x['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[x['type']]
        stride=v.get('byteStride',struct.calcsize(fmt));off=v.get('byteOffset',0)+x.get('byteOffset',0)
        rows=[struct.unpack_from(fmt,b,off+stride*q) for q in range(x['count'])]
        return [tuple(v/{5121:255,5123:65535}[x['componentType']] for v in r) for r in rows] if x.get('normalized') else rows
    out={}
    assert len(j.get('materials',[]))<=3
    for node in j['nodes']:
        assert node.get('translation',[0,0,0])==[0,0,0] and node.get('rotation',[0,0,0,1])==[0,0,0,1] and node.get('scale',[1,1,1])==[1,1,1] and 'matrix' not in node
        prim=j['meshes'][node['mesh']]['primitives'];assert len(prim)==1
        p=prim[0];assert p.get('mode',4)==4
        at=p['attributes'];xs=a(at['POSITION']);cols=a(at['COLOR_0']);uv=a(at['TEXCOORD_0']) if 'TEXCOORD_0' in at else [(0,0)]*len(xs)
        role=[0 if x[0]<.25 else (1 if x[0]<.75 else 2) for x in uv];idx=[z[0] for z in a(p['indices'])];fs=[tuple(idx[i:i+3]) for i in range(0,len(idx),3)]
        assert len(xs)==len(cols)==len(uv)
        out[node['name']]=(xs,cols,role,fs)
    return hashlib.sha256(raw).hexdigest(),out
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
DIRS=[(0,1,0),(.943,-.333,0),(-.471,-.333,.816),(-.471,-.333,-.816)]
DIRS=[tuple(x/math.sqrt(dot(d,d)) for x in d) for d in DIRS]
def bounds(p):
    return [min(v[d] for v in p) for d in range(3)]+[max(v[d] for v in p) for d in range(3)]
def topology(p,r,faces):
    # Weld exact positions per role, since Blender may split GLB normal/UV
    # vertices; no false positive from coincident roles.
    welded={};ids=[]
    for q,role in zip(p,r):
        k=(q,role);i=welded.setdefault(k,len(welded));ids.append(i)
    adj=collections.defaultdict(set);edges=collections.Counter();signed=collections.Counter();role_tris=collections.Counter()
    for f in faces:
        assert len(set(r[q] for q in f))==1
        role_tris[r[f[0]]]+=1
        w=[ids[q] for q in f];assert len(set(w))==3
        a,b,c=(p[q] for q in f);normal=cross(sub(b,a),sub(c,a));assert dot(normal,normal)>1.e-24
        for x,y in zip(w,w[1:]+w[:1]):
            key=tuple(sorted((x,y)));edges[key]+=1;signed[key]+=1 if x<y else -1;adj[x].add(y);adj[y].add(x)
    assert all(c==2 for c in edges.values()),collections.Counter(edges.values())
    assert all(c==0 for c in signed.values()),'Inconsistent directed winding'
    role_by_id={i:k[1] for k,i in welded.items()}
    remain=set(adj);comps=collections.Counter()
    while remain:
        seed=remain.pop();role=role_by_id[seed];comps[role]+=1;queue=[seed]
        while queue:
            for n in adj[queue.pop()]:
                if n in remain:assert role_by_id[n]==role;remain.remove(n);queue.append(n)
    assert comps[0]==1 and comps[1]>0 and comps[2]>0
    return dict(role_triangles=dict(role_tris),closed_role_components=dict(comps),welded_vertices=len(welded),edges=len(edges))
bh,old=parse(args.baseline);nh,new=parse(args.new);assert bh==BASE
assert set(old)==set(new)=={f'weathered_{i}_{l}' for i in range(3) for l in ['near','mid','far']}
report={}
for name,(p,co,r,f) in new.items():
    bp,bc,br,bf=old[name]
    v={q:c for q,c,role in zip(p,co,r) if role==0}
    assert set(bp)<=set(v),(name,'missing unchanged baseline position')
    maskdiff=max(abs(x-y) for q,c in zip(bp,bc) for x,y in zip(c,v[q]))
    assert maskdiff<=1/65535+1.e-7,(name,maskdiff)
    bb=bounds(bp);nb=bounds(p);bboxdiff=max(abs(x-y) for x,y in zip(bb,nb))
    tipdiff=max(abs(max(dot(q,d) for q in bp)-max(dot(q,d) for q in p)) for d in DIRS)
    assert bboxdiff<1.e-7 and tipdiff<1.e-7,(name,bboxdiff,tipdiff)
    assert len(f)<=math.floor(len(bf)*1.3)
    t=topology(p,r,f)
    report[name]={'baseline_triangles':len(bf),'triangles':len(f),'ratio':len(f)/len(bf),'original_positions_preserved':len(bp),'max_original_color_delta':maskdiff,'max_bbox_delta_mm':bboxdiff*1000,'max_axis_tip_delta_mm':tipdiff*1000,**t}
args.out.write_text(json.dumps({'status':'PASS','baseline_sha256':bh,'new_sha256':nh,'meshes':report},indent=2))
print('PASS',nh,len(report),'LOD meshes; exact current bbox, positions, masks, and closed role topology')
