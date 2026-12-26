#!/usr/bin/env python3
"""Validate actual indexed GLBs; Python stdlib. Provide original marked houses with --baseline to test A/B."""
import argparse,collections,hashlib,json,math,struct
from pathlib import Path
def read(f):
    blob=f.read_bytes();m,v,n=struct.unpack_from('<4sII',blob);assert (m,v,n)==(b'glTF',2,len(blob))
    ln,jtype=struct.unpack_from('<I4s',blob,12);assert jtype==b'JSON';g=json.loads(blob[20:20+ln])
    bn,btype=struct.unpack_from('<I4s',blob,20+ln);assert btype==b'BIN\0'
    data=blob[28+ln:28+ln+bn];assert len(data)==bn and len(g['nodes'])==len(g['meshes'])==1
    def acc(i):
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];components={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        typ=a['componentType'];fmt='<'+{5121:'B',5123:'H',5125:'I',5126:'f'}[typ]*components;size=struct.calcsize(fmt)
        start=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',size)
        assert start+(a['count']-1)*stride+size<=v.get('byteOffset',0)+v['byteLength']<=len(data)
        return [struct.unpack_from(fmt,data,start+j*stride) for j in range(a['count'])]
    out={};total=0;points=[]
    for prim in g['meshes'][0]['primitives']:
        tag=g['materials'][prim['material']]['name'];ix=[i[0] for i in acc(prim['indices'])]
        a={k:acc(v) for k,v in prim['attributes'].items()}
        assert not tag in out and len(ix)%3==0 and min(ix)>=0 and max(ix)<len(a['POSITION'])
        assert set(['POSITION','NORMAL','TEXCOORD_0','TEXCOORD_1','COLOR_0'])<=a.keys()
        assert all(len(k)==len(a['POSITION']) for k in a.values())
        assert all(math.isfinite(z) for vals in a.values() for val in vals for z in val)
        assert all(.998<sum(q*q for q in nn)<1.002 for nn in a['NORMAL'])
        faces=[ix[i:i+3] for i in range(0,len(ix),3)]
        for ff in faces:
            aa,bb,cc=[a['POSITION'][i] for i in ff];x=[bb[k]-aa[k] for k in range(3)];y=[cc[k]-aa[k] for k in range(3)]
            assert sum((x[k]*y[(k+1)%3]-x[(k+1)%3]*y[k])**2 for k in range(3))>1e-20,(f.name,ff,'degenerate')
        points+=a['POSITION'];out[tag]=(a,faces);total+=len(faces)
        if tag=='glass':assert g['materials'][prim['material']].get('alphaMode')=='BLEND'
    return out,total,[[fn(p[i] for p in points) for i in range(3)] for fn in [min,max]],hashlib.sha256(blob).hexdigest(),len(blob)
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def sub(a,b):return [x-y for x,y in zip(a,b)]
def bounds(w,pt):
    ll=w['aperture_corners'][0];lr=w['aperture_corners'][1];ul=w['aperture_corners'][3];n=w['normal_godot']
    t=sub(lr,ll);p=sub(pt,ll);W=math.sqrt(dot(t,t))
    u=dot(t,p)/W;z=p[1];d=dot(n,p)
    return -.06<=u<=W+.06 and -.06<=z<=ul[1]-ll[1]+.06 and -1.6<=d<=.15
def shape(a,ff):return tuple(sorted(tuple(a['POSITION'][i]+a['NORMAL'][i]+a['COLOR_0'][i]+a['TEXCOORD_0'][i]) for i in ff))
def exterior(a,fs,rms):
    ct=collections.Counter()
    for ff in fs:
        if rms:
            p=[sum(a['POSITION'][i][k] for i in ff)/3. for k in range(3)]
            if any(bounds(w,p) for w in rms):continue
        ct[shape(a,ff)]+=1
    return ct
def classify(a,i):
    u,v=a['TEXCOORD_1'][i]
    if abs(u)<1e-7 and (abs(v)<1e-7 or abs(v-1.)<1e-7):return ('plain',-1)
    if abs(abs(v-.5)-.3125)<1e-6:
        assert u in (.125,.375,.625,.875);return ('metric',u)
    rid=round(u*256)-1;assert 0<=rid<255 and abs(u-(rid+1)/256)<1e-7
    if abs(abs(v-.5)-.125)<1e-7:return ('back',rid)
    assert abs(abs(v-.5)-.21875)<1e-7
    return ('emitter' if abs(a['TEXCOORD_0'][i][0]-32.)<1e-6 else 'receiver',rid)
def inspect(f,old=None,meta=None):
    new,nt,bb,sha,sz=read(f);assert nt>0 and nt<=(2000 if '_far' in f.stem else 15000)
    assert set(new)==({'wall','roof','joinery','glass'} if meta else {'wall','joinery','glass'})
    count=collections.Counter();rooms=collections.defaultdict(lambda:collections.defaultdict(set))
    for k,(attrs,fs) in new.items():
        keys=[classify(attrs,i) for i in range(len(attrs['POSITION']))]
        for face in fs:
            assert len({keys[i] for i in face})==1
            role,rid=keys[face[0]];count[role]+=1
            if role in ['back','emitter','receiver']:
                assert k=='joinery';rooms[rid][role].update(face)
        if k=='glass':assert set(role for role,_ in keys)=={'metric'}
    assert set(rooms)==set(range(len(rooms)))
    for room,z in rooms.items():
        assert len(z['back'])==4 and len(z['emitter'])>=6 and len(z['receiver'])>8
    result={'sha256':sha,'bytes':sz,'triangles':nt,'roles_triangles':dict(count),'rooms':len(rooms),'bounds_m':bb}
    if meta:
        assert nt==meta['triangles'] and meta['window_count']==len(rooms)
        for w in meta['windows']:
            assert abs(dot(sub(w['rim_probe'][0],w['rim_probe'][1]),w['normal_godot'])-.10)<.000002
            assert w['min_center_room_depth_m']>.6
        if old:
            before,n0,b0,sha0,_=read(old);assert bb==b0
            eq={};
            for k in ('wall','roof','joinery'):
                rms=meta['windows'] if k=='joinery' else None
                a,fs=new[k];b,fs0=before[k];q=exterior(a,fs,rms);q0=exterior(b,fs0,rms)
                assert q==q0,(f.name,k,'nonwindow geometry or finish changed',len(q-q0),len(q0-q));eq[k]=sum(q.values())
            result.update(old_sha256=sha0,old_triangles=n0,exact_nonwindow_triangles=eq)
    return result
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('houses',type=Path);p.add_argument('inserts',type=Path);p.add_argument('--baseline',type=Path);p.add_argument('--output',type=Path);a=p.parse_args()
    contract=json.loads((a.houses/'window_contract.json').read_text())
    r={}
    for f in sorted(a.houses.glob('*.glb')):
        name,l=f.stem.rsplit('_',1);r[f.name]=inspect(f,(a.baseline/f.name) if a.baseline else None,contract[name][l])
    assert len(r)==10
    for f in sorted(a.inserts.glob('*.glb')):r[f.name]=inspect(f)
    assert len(r)==16
    if a.output:a.output.write_text(json.dumps(r,indent=2,sort_keys=True)+'\n')
    for k,v in r.items():print(k,'triangles=',v['triangles'],'rooms=',v['rooms'],'A/B=',bool(v.get('old_sha256')))
    print('PASS: 16 actual GLBs, closed marker identities per triangle, physical fixture per room, finite valid triangles + near/far budgets and intact exterior where baseline supplied.')

