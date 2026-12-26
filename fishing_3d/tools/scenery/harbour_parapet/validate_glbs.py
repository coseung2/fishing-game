#!/usr/bin/env python3
"""Validate the bytes used by the game, not just Blender source-level counts. Stdlib only."""
import argparse, array, json, math, struct
from pathlib import Path
from hashlib import sha256
P=argparse.ArgumentParser();P.add_argument('asset_dir',nargs='?',type=Path,default=Path(__file__).resolve().parents[3]/'assets/photoreal/harbour_parapet')
P.add_argument('--baseline',type=Path);P.add_argument('--output',type=Path);args=P.parse_args();base=args.asset_dir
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
    count=0;pos=[];surfaces=[];deg=0;faces=[]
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
            if g['materials'][k['material']]['name']=='concrete':faces.append((a,b,c))
        m=g['materials'][k['material']];surfaces.append(m['name'])
        if m['name']=='glass':assert m.get('alphaMode')=='BLEND' or m.get('alphaMode')=='MASK'
        count+=len(idx)//3;pos.extend(p)
    assert len(surfaces)==len(set(surfaces))<=3
    lo=[min(p[i] for p in pos) for i in range(3)];hi=[max(p[i] for p in pos) for i in range(3)]
    expected=[[-.46,0.,-3.75],[.46,1.52,3.75]]
    assert all(abs(x-y)<.0001 for a,b in zip((lo,hi),expected) for x,y in zip(a,b)),(path.name,'expected exact envelope',lo,hi)
    assert 'concrete' in surfaces and set(surfaces)<=set(('concrete','oxide','bio'))
    assert deg==0, (path.name,'degenerate triangles',deg)
    return dict(file=path.name,triangles=count,materials=surfaces,aabb_m=[list(map(lambda x:round(x,4),lo)),list(map(lambda x:round(x,4),hi))],sha256=sha256(raw).hexdigest(),bytes=len(raw)),faces
def ray_x(faces,side,y,z):
    # Project triangles to yz; first intersection on the requested concrete face.
    hits=[]
    for a,b,c in faces:
        ay,az=a[1],a[2];by,bz=b[1],b[2];cy,cz=c[1],c[2]
        den=(by-ay)*(cz-az)-(bz-az)*(cy-ay)
        if abs(den)<1e-14:continue
        u=((y-ay)*(cz-az)-(z-az)*(cy-ay))/den
        v=((by-ay)*(z-az)-(bz-az)*(y-ay))/den
        if min(u,v,1-u-v)>=-1e-6:
            hits.append(a[0]+u*(b[0]-a[0])+v*(c[0]-a[0]))
    return (min(hits) if side==-1 else max(hits)) if hits else None
metrics=json.loads((base/'asset_metrics.json').read_text(encoding='utf8'))
lfs={m['file']:m for m in json.loads((base/'baseline_lfs_manifest.json').read_text(encoding='utf8'))}
assert len(metrics['variants'])==6 and len(list(base.glob('*.glb')))==12 and len(lfs)==12
rows=[];rays=0;closure=0
for name,m in metrics['variants'].items():
    for lod in ['near','far']:
        s,faces=readglb(base/f'{name}_{lod}.glb');rec=m[lod]
        assert s['triangles']==rec['triangles'] and set(s['materials'])==set(rec['materials'])
        orig=rec['baseline_triangles'];limit=min(6000,math.floor(orig*1.3))
        assert s['triangles']<=limit and rec['limit']==limit
        if lod=='far':assert s['triangles']<m['near']['triangles']*.70
        if args.baseline:
            old,_=readglb(args.baseline/s['file'])
            assert old['sha256']==lfs[s['file']]['sha256'] and old['bytes']==lfs[s['file']]['bytes'] and old['triangles']==orig
        assert len(rec['cracks'])==2 and {c['side'] for c in rec['cracks']}=={-1,1}
        depths=[]
        for crack in rec['cracks']:
            side=crack['side']
            for p in crack['probes']:
                center=ray_x(faces,side,p['y'],p['z'])
                shoulder=ray_x(faces,side,p['y'],p['shoulder_z'])
                assert center is not None and shoulder is not None
                depth=side*(shoulder-center)
                rays+=2
                assert abs(center-p['center_x'])<.0025,(s['file'],p,'center ray',center)
                assert depth>=.0045,(s['file'],p,'missing inset',depth)
                depths.append(depth)
            a,b,c,d=crack['rect']
            for i in range(1,11):
                for j in range(1,9):
                    y=c+(d-c)*j/9;z=a+(b-a)*i/11
                    hit=ray_x(faces,side,y,z);closure+=1
                    assert hit is not None and side*hit>.25,(s['file'],'hole in face',y,z,side,hit)
        # Exact new cap plane and both end faces; module-to-module gap is set by integrated placement.
        s['baseline_triangles']=orig;s['growth_percent']=round((s['triangles']/orig-1)*100,3)
        s['real_crack_depth_mm']=[round(min(depths)*1000,3),round(max(depths)*1000,3)]
        rows.append(s)
        print(f"{s['file']:<28} {orig:>5}→{s['triangles']:>5} tris (+{s['growth_percent']:.2f}%), actual crack depth {s['real_crack_depth_mm']} mm, SHA {s['sha256']}")
if args.output:args.output.write_text(json.dumps({'assets':rows,'crack_rays':rays,'face_closure_rays':closure},indent=2)+'\n',encoding='utf8')
print('PASS: 12 binary GLBs, exact AABB, nondegenerate indexed finite geometry, material & +30% budget; '+str(rays)+' crack rays and '+str(closure)+' face-closure rays. Pinned old LFS match checked when --baseline supplied.')
