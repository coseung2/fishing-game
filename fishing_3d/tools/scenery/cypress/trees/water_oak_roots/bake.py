#!/usr/bin/env python3
"""Bake 3 volumetric Quercus nigra bases into copies of the pinned original.
The old bole is opened at an existing edge loop below 2m. Each surface root
grows OUT OF an actual socket (no overlapping tubes, fins or cards) and ends
in a closed, descending tip. Trees remain in original Y-up metre space.
Requires Python3 + numpy; no engine, network or texture generation at bake.
"""
import argparse, copy, hashlib, json, math, struct
from pathlib import Path
import numpy as np
T=math.tau
SOURCE='85e2995c8d840b6813a6b9a527751953bb3424126ef4dff3a3c4b7a7f6115dce'
DT={5126:'<f4',5121:'u1',5123:'<u2',5125:'<u4'}
SZ={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
SIDES=[32,22,15,10,6]; ROWS=[15,15,8,6,6]; CUT=[5,5,3,2,2]
KEYS=['POSITION','NORMAL','TEXCOORD_0','COLOR_0']
def smooth(x):
    x=max(0.,min(1.,float(x)));return x*x*(3.-2*x)
def h(z):return hashlib.sha256(z).hexdigest()
def read_glb(path):
    b=path.read_bytes();ln=struct.unpack_from('<I',b,12)[0]
    assert b[:4]==b'glTF'; j=json.loads(b[20:20+ln]);d=b[28+ln:]
    arrays=[]
    for a in j['accessors']:
        v=j['bufferViews'][a['bufferView']]; assert 'byteStride' not in v
        off=v.get('byteOffset',0)+a.get('byteOffset',0)
        arrays.append(np.frombuffer(d,dtype=DT[a['componentType']],offset=off,count=a['count']*SZ[a['type']]).reshape(-1,SZ[a['type']]).copy())
    return j,arrays
def save(path,j,arrays):
    b=bytearray()
    for a,v in zip(j['accessors'],arrays):
        i=a['bufferView'];vo=j['bufferViews'][i];b.extend(b'\0'*(-len(b)%4))
        vo['byteOffset']=len(b);v=np.ascontiguousarray(v,dtype=DT[a['componentType']]);s=v.tobytes();vo['byteLength']=len(s); b.extend(s);a['count']=len(v)
        if 'min' in a:a.update(min=v.min(axis=0).tolist(),max=v.max(axis=0).tolist())
    b.extend(b'\0'*(-len(b)%4));j['buffers'][0]['byteLength']=len(b)
    s=json.dumps(j,separators=(',',':')).encode();s+=b' '*(-len(s)%4)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(b)+len(s))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(b),b'BIN\0')+b)
def params(var):
    k=[5,6,7][var];g=np.random.Generator(np.random.PCG64(33041+571*var))
    ret=[]
    for i in range(k):
        angle=(i+g.uniform(.39,.65))*T/k;wide=g.uniform(.220,.285)*(6/k)**.43
        ret.append(dict(a=angle,w=wide,sign=(1 if i%2 else -1)*g.uniform(.095,.205),radius=g.uniform(*[(1.06,1.09),(.973,1.00),(.872,.902)][var]),
                        high=g.uniform(1.10,1.22),wave=g.uniform(-.28,.20),arch=g.uniform(.04,.12),grain=g.uniform(.15,.85)))
    return ret
def ring_plan(roots,lv):
    # Socket boundaries are continuous parameters shared by EVERY distance.
    ns,ng=([(6,10),(4,6),(2,3),(1,2),(2,3)])[lv]
    ang=[0.];sockets=[];last=0.
    for i,p in enumerate(roots):
        lo=p['a']-p['w'];hi=p['a']+p['w']
        ni=max(1,round(ng*(lo-last)/(T/len(roots)-2*p['w'])))
        ang.extend(np.linspace(last,lo,ni+1)[1:]);s=len(ang)-1
        ang.extend(np.linspace(lo,hi,ns+1)[1:]);e=len(ang)-1
        sockets.append((s,e));last=hi
    ang.extend(np.linspace(last,T,max(1,round(ng*(T-last)/(T/len(roots)-2*roots[-1]['w'])))+1)[1:])
    return np.array(ang),sockets
def rootsurf(j,arr,lod,var):
    prim=j['meshes'][lod]['primitives'][0];aa=prim['attributes']
    pos,n0,uv0,col0=[arr[aa[k]] for k in KEYS]; faces=arr[prim['indices']].reshape(-1,3)
    n=SIDES[lod];stride=n+1;j0=CUT[lod];baseverts=ROWS[lod]*stride
    # Exact original bark outside the collar, including every bough and cap.
    dead=(np.arange(len(pos))<j0*stride)|(np.arange(len(pos))==baseverts)
    keepface=~np.any(dead[faces],axis=1);used=np.unique(faces[keepface])
    idx=np.full(len(pos),-1,int);idx[used]=np.arange(len(used))
    oldring=np.arange(j0*stride,(j0+1)*stride);seam=idx[oldring]
    seampos=pos[oldring].astype(float);seamuv=uv0[oldring];seamc=col0[oldring];orig_min=float(pos[:stride,1].min())
    centre=seampos[:-1].mean(0); ycut=centre[1];basecol=col0[0].astype(float)
    new_p=[];new_uv=[];new_col=[];new_f=[];nr=len(used)
    def vert(p,uv,c):
        new_p.append(np.asarray(p));new_uv.append(uv);new_col.append(c);return nr+len(new_p)-1
    def face(a,b,c):new_f.append((a,b,c))
    def quad(a,b,c,d):
        face(a,b,c);face(b,d,c)
    def pt(ix):return new_p[ix-nr]
    def interp(a,loop):
        coord=np.clip(a/T*n,0,n);ii=min(n-1,int(coord));f=coord-ii
        return loop[ii]*(1-f)+loop[ii+1]*f
    roots=params(var);ang,holes=ring_plan(roots,lod);N=len(ang)-1
    # Levels around the buried end of each bole; the actual shoulder height
    # varies by root. No horizontal skirt: each socket exits as a round limb.
    profiles=[
        ['base','bottom',.22,.50,.77,'top',1.255,1.315,1.385,1.43],
        ['base','bottom',.34,.68,'top',1.26,1.38],
        ['base','bottom','top',1.36],
        ['bottom','top'],
        ['base','bottom','top',.92]
    ][lod]
    jb=profiles.index('bottom');jt=profiles.index('top')
    # Avoid planar, faceted light bands at the ground line. Roots sit a little
    # higher/lower and drift in azimuth between their collars and buried toes.
    def sigdist(a,b):return math.atan2(math.sin(a-b),math.cos(a-b))
    def nearest(a):return min(roots,key=lambda p:abs(sigdist(a,p['a'])))
    def levels(a):
        q=nearest(a);dist=sigdist(a,q['a']);flow=np.exp(-.5*(dist/(q['w']*1.65))**2)
        top=(.78+(.87-.78)*flow) if lod>=3 else .91+(q['high']-.91)*flow
        return (-.097+.024*math.sin(2*a+.66*var))*flow+(-.093)*(1-flow),top
    def body(a,y):
        # Bole drift, off-axis collars and butt grain are geometry, not colour.
        aa=0. if abs(a-T)<1e-9 else a
        base=np.interp(y,[-.21,-.11,.12,.42,.72,1.0,1.4,1.6],[.44,.48,.50,.485,.451,.42,.39,.38])
        rr=base*(1+.034*math.sin(3*aa+.53*var)+.017*math.cos(5*aa-var))
        for q in roots:
            d=sigdist(aa,q['a']+q['sign']*.5*max(0,y))
            rr+=(.105+q['arch']*.34)*math.exp(-.5*(d/(q['w']*1.17))**2)*math.exp(-max(0,y-.60)*1.95)
        cx=.033*math.sin(1.7*(y+.11))+.014*(var-1)*max(0,1-y)
        cz=.021*math.sin(y*2-.35*var)-.012*math.sin(var+.86)
        p=np.array([cx-math.sin(aa)*rr,y,cz-math.cos(aa)*rr])
        # Return from the live root collars to a smooth continuation of the
        # original cross section. All old data AT and ABOVE that edge is kept.
        s=smooth((y-.65)/(ycut-.65));edge=interp(a,seampos)
        p[[0,2]]=p[[0,2]]*(1-s)+(edge[[0,2]]*(1+.12*(ycut-y)))*s
        p[1]+=s*(edge[1]-ycut)
        return p
    def body_v(a,y):
        p=body(a,y);edge=interp(a,seampos);u=a/T*float(seamuv[-1,0])
        v=seamuv[0,1]+(edge[1]-p[1])/1.9
        blend=smooth((y+.05)/ycut)
        c=basecol*(1-blend)+interp(a,seamc.astype(float))*blend
        return vert(p,[u,v],np.rint(c).astype('u1'))
    rows=[]
    for jj,marker in enumerate(profiles):
        row=[]
        for a in ang:
            b,t=levels(a)
            if marker=='base':y=orig_min+.009+.004*math.sin(4*a+var)
            elif marker=='bottom':y=b if lod!=3 else orig_min+.009+.004*math.sin(4*a+var)
            elif marker=='top':y=t
            elif jb<jj<jt:y=b+(t-b)*marker
            else:y=marker
            row.append(body_v(a,y))
        # Canonicalize UV seam positions for bit-identical index welding.
        new_p[row[-1]-nr]=new_p[row[0]-nr].copy()
        rows.append(row)
    for jj,(r,s) in enumerate(zip(rows,rows[1:])):
        for k in range(N):
            if jb<=jj<jt and any(b<=k<e for b,e in holes):continue
            quad(r[k],r[k+1],s[k],s[k+1])
    bottom=vert([0,orig_min,0],[.5,.5],basecol)
    for k in range(N):face(bottom,rows[0][k+1],rows[0][k])
    # Zipper from adaptive ring to untouched parent ring, monotonically in angle.
    r=rows[-1]; k=b=0
    while k<N or b<n:
        if b==n or (k<N and ang[k+1]/T <= (b+1)/n+1e-13):
            face(r[k],r[k+1],int(seam[b]));k+=1
        else:
            face(r[k],int(seam[b+1]),int(seam[b]));b+=1
    toes=[];traces=[]
    for q,(start,end) in zip(roots,holes):
        # Counterclockwise boundary of the excised patch. Each socket border
        # is reused by exactly one tube. The other end is a descending dome.
        ij=[(jb,k) for k in range(start,end+1)]+[(u,end) for u in range(jb+1,jt+1)]+[(jt,k) for k in range(end-1,start-1,-1)]+[(u,start) for u in range(jt-1,jb,-1)]
        seam_i=(end-start)//2;ij=ij[seam_i:]+ij[:seam_i] # bottom/soil side of socket
        ids=[rows[u][k] for u,k in ij];P=np.asarray([pt(i) for i in ids]);m=len(ids)
        a=q['a'];d=np.array([-math.sin(a),0,-math.cos(a)]);e=np.array([-math.cos(a),0,math.sin(a)])
        rootc=(P.max(0)+P.min(0))*.5;bR=float(np.dot(rootc,d));bot=float(P[:,1].min());top=float(P[:,1].max())
        half=(top-bot)*.5; wd=float(np.ptp(P@e))*.5
        centY=(top+bot)*.5;axisX=float((P@e).max()+(P@e).min())*.5
        phi=np.arctan2((P[:,1]-centY)/half,(P@e-axisX)/wd)
        fwd=q['radius']; path=[rootc.tolist()]
        def loc(t):
            R=bR+(fwd-bR)*(1-(1-t)**1.28)
            a2=a+q['sign']*math.sin(math.pi*(.82*t))+q['wave']*.12*t*t
            d2=np.array([-math.sin(a2),0,-math.cos(a2)]);e2=np.array([-math.cos(a2),0,math.sin(a2)])
            # The tree is sunk into each seat; typical actual grade is local +.77m.
            # A downward/sideways roll closes into soil instead of ending on the model-origin plane.
            highmid=(.59 if lod>=3 else .63)+.45*q['arch']
            st=centY+(highmid-centY)*smooth(t/.43)+.018*math.sin(T*t+.5*var)*math.sin(math.pi*t)
            st=(1-smooth((t-.58)/.42))*st+(-.17)*smooth((t-.58)/.42)
            return d2*R+np.array([0,st,0])+e2*axisX*(1-t)**2,e2
        ticks=[
            [.08,.18,.30,.42,.55,.65,.75,.84,.91,.97],
            [.16,.34,.53,.70,.85,.95],
            [.27,.61,.86],
            [.55],
            [.21,.47,.68,.87]
        ][lod]
        # Branch-style cylindrical bark UV: full perimeter once, V in units of
        # 1.9 m length, seam under the root. Separate UV vertices weld to
        # the trunk/loop for topology and normals, including the wrap.
        us=(np.unwrap(phi)-phi[0])/T;us=list(us)+[1.];assert np.all(np.diff(us)>0)
        baseV=1.-(centY-orig_min)/1.9;travel=0.;lastc=rootc
        old=[vert(P[l%m],[us[l],baseV],new_col[ids[l%m]-nr]) for l in range(m+1)]
        for t in ticks:
            ctr,e2=loc(t);travel+=float(np.linalg.norm(ctr-lastc));lastc=ctr;path.append(ctr.tolist());nxt=[]
            # Smooth wood cross-section flattens only at the buried tip.
            wr=wd*(1-t)**.55*(.94+.12*math.sin(math.pi*t));hr=half*(1-t)**.87*(.87+.06*math.cos(T*t))
            for ii in range(m+1):
                l=ii%m;ph=phi[l]
                dx=wr*math.cos(ph);dy=hr*math.sin(ph)
                dy*=1.0+.06*math.sin(ph*3+var+.3)*math.sin(math.pi*t)
                point=ctr+e2*dx+np.array([0,dy,0])
                # Ease the rectangular throat into a rounded elliptical section.
                a_old=ang[ij[l][1]]; fromcirc=loc(0)[0]+e*wd*math.cos(ph)+np.array([0,half*math.sin(ph),0])
                point+=(P[l]-fromcirc)*(1-smooth(t/.36))
                nxt.append(vert(point,[us[ii],baseV+travel/1.9],basecol))
            for l in range(m):quad(old[l],old[l+1],nxt[l],nxt[l+1])
            old=nxt
        ctr,_=loc(1);path.append(ctr.tolist());travel+=float(np.linalg.norm(ctr-lastc))
        for l in range(m):
            tip=vert(ctr,[(us[l]+us[l+1])*.5,baseV+travel/1.9],basecol);face(old[l],old[l+1],tip)
        toes.append(ctr.tolist());traces.append(path)
    # Remove unused grid points inside the holes; no invisible frozen vertices.
    p=np.concatenate([pos[used],np.array(new_p,'<f4')]);f=np.concatenate([idx[faces[keepface]],np.array(new_f)])
    uv=np.concatenate([uv0[used],np.array(new_uv,'<f4')]);co=np.concatenate([col0[used],np.array(new_col,'u1')])
    vused=np.unique(f);vi=np.full(len(p),-1,int);vi[vused]=np.arange(len(vused));f=vi[f]
    p=p[vused];uv=uv[vused];co=co[vused]
    # Weld UV duplicate normals; preserve every existing seam/upper normal.
    p64=p.astype(float);_,wi=np.unique(p,axis=0,return_inverse=True)
    tr=p64[f];area=np.cross(tr[:,1]-tr[:,0],tr[:,2]-tr[:,0]);al=np.linalg.norm(area,axis=1);unit=area/np.maximum(al,1e-24)[:,None]
    nn=np.zeros((wi.max()+1,3))
    for k in range(3):
        d1=tr[:,(k+1)%3]-tr[:,k];d2=tr[:,(k+2)%3]-tr[:,k]
        np.add.at(nn,wi[f[:,k]],unit*np.arctan2(al,np.sum(d1*d2,axis=1))[:,None])
    nn=nn[wi];nn/=np.maximum(np.linalg.norm(nn,axis=1),1e-18)[:,None];nn=nn.astype('<f4')
    nn[:nr]=n0[used]
    if lod==3:
        # At the far LOD each toe uses one taper ring and a pointed buried
        # roll. Do not smooth its strongly turning terminal cone across its
        # one directly neighboring segment, or even outward-wound faces can
        # receive a back-facing interpolation at this unusually sharp bend.
        last=np.array(toes,dtype='<f4');ends=np.any(np.all(p[:,None,:]==last[None,:,:],axis=2),axis=1)
        ids=np.where(ends[f].any(axis=1))[0];corners=f[ids].copy()
        extra=len(p)+np.arange(len(ids)*3).reshape(-1,3)
        p=np.concatenate((p,p[corners].reshape(-1,3)));uv=np.concatenate((uv,uv[corners].reshape(-1,2)))
        co=np.concatenate((co,co[corners].reshape(-1,4)));nn=np.concatenate((nn,np.repeat(unit[ids],3,axis=0).astype('<f4')))
        f[ids]=extra
    for key,vv in zip(KEYS,[p,nn,uv,co]):arr[aa[key]]=vv
    arr[prim['indices']]=f.reshape(-1,1).astype(DT[j['accessors'][prim['indices']]['componentType']])
    # Guard all old triangles above the seam, independent leaves/moss/crown
    # array equality is checked again on read-back by verify_oak.py.
    assert np.array_equal(p[:nr],pos[used]) and np.array_equal(nn[:nr],n0[used])
    assert np.array_equal(uv[:nr],uv0[used]) and np.array_equal(co[:nr],col0[used])
    assert np.array_equal(p[f[:sum(keepface)]],pos[faces[keepface]])
    newpts=p[nr:];assert newpts[:,1].min()>-.201 and newpts[:,1].max()<2.
    radius=float(np.max(np.linalg.norm(newpts[:,[0,2]],axis=1)))
    assert radius<=1.10001,(lod,var,radius)
    if lod in (2,3):assert len(f)<=1.2*len(faces),(lod,var,len(f),len(faces))
    return dict(level=['l0','l1','l2','l3','shade'][lod],circumference=N,root_count=len(toes),wood_before=len(faces),wood_after=len(f),original_retained_faces=int(sum(keepface)),new_faces=len(new_f),new_y_span=[float(newpts[:,1].min()),float(newpts[:,1].max())],new_max_radius=radius,toes=toes,centerlines=traces)
def main():
    here=Path(__file__).resolve().parents[5]
    ap=argparse.ArgumentParser();ap.add_argument('--original',type=Path,default=here/'assets/photoreal/cypress/trees/water_oak.glb')
    ap.add_argument('--out',type=Path,default=here/'assets/photoreal/cypress/trees');ap.add_argument('--metrics',type=Path)
    args=ap.parse_args();assert h(args.original.read_bytes())==SOURCE,'Water oak LFS original is missing or differs; abort'
    j,arrays=read_glb(args.original);args.out.mkdir(exist_ok=True,parents=True)
    reports=[]
    for var in range(3):
        jj=copy.deepcopy(j);aa=list(arrays);stats=[rootsurf(jj,aa,L,var) for L in range(5)]
        out=args.out/f'water_oak_root{var}.glb';save(out,jj,aa)
        reports.append(dict(file=out.name,bytes=out.stat().st_size,sha256=h(out.read_bytes()),levels=stats))
        print(out.name,h(out.read_bytes()),[(s['circumference'],s['wood_before'],s['wood_after']) for s in stats],flush=True)
    if args.metrics:args.metrics.write_text(json.dumps(dict(base='e661477d86af2d7b22bcf16be06f7681623d0136',src_sha256=SOURCE,variants=reports),indent=2)+'\n')
if __name__=='__main__':main()
