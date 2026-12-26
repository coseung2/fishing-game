#!/usr/bin/env python3
"""Deterministic Solbaram masonry, +Y up/+Z downhill. No third-party asset data.
Uses Python3, NumPy, SciPy and the repository's two original stair GLBs (rails, rill
and small fixtures only). Never edits an input. Run: python make_masonry.py
--source <.../harbour_village> --out <empty output>. No Blender is required."""
from pathlib import Path
import argparse, hashlib, json, math, random, struct
from collections import defaultdict
import numpy as np
from math import sin,cos,pi,atan2,exp
from scipy.spatial import Delaunay
F32=np.dtype('<f4')
def V(a):return np.asarray(a,dtype=float)
def norm(a):return a/max(np.linalg.norm(a),1e-20)
def cross(a,b):return float(a[0]*b[1]-a[1]*b[0])
def linear(hex):
    t=V([int(hex[i:i+2],16)/255 for i in (0,2,4)])
    return np.where(t<=.04045,t/12.92,((t+.055)/1.055)**2.4)
def rng(*i):
    return random.Random(int(hashlib.sha256('|'.join(map(str,i)).encode()).hexdigest()[:15],16))
def readglb(p):
    data=p.read_bytes();l=struct.unpack_from('<I',data,12)[0];doc=json.loads(data[20:20+l]);buf=data[28+l:];return doc,buf
def acc(d,b,i):
    a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];dt={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']];n={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
    return np.ndarray((a['count'],n),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',np.dtype(dt).itemsize*n),np.dtype(dt).itemsize))
class Surf:
    def __init__(self):
        self.v=[];self.n=[];self.c=[];self.uv=[];self.ix=[];self.vertices={};self.alpha=1.0
    def vi(self,p,n,c,t,a=1.0):
        c4=tuple([*[float(x) for x in c[:3]],float(a)])
        k=tuple(np.asarray([*p,*n,*c4,*t],dtype=F32).view('u4'))
        if k in self.vertices:return self.vertices[k]
        i=len(self.v);self.vertices[k]=i;self.v.append(p);self.n.append(n);self.c.append(c4);self.uv.append(t);return i
    def face(self,pts,col,want,cols=None,custom=None,alpha=None):
        # Triangles are explicitly CCW in glTF, cull-safe after the Godot import winding flip.
        pts=list(map(V,pts));want=V(want);cs=[V(col)]*len(pts) if cols is None else list(map(V,cols))
        a=self.alpha if alpha is None else alpha
        for i in range(1,len(pts)-1):
            ix=[0,i,i+1];s=[pts[k] for k in ix];d=np.cross(s[1]-s[0],s[2]-s[0]);le=np.linalg.norm(d)
            if le<1e-9:continue
            n=d/le
            if np.dot(n,want)<0:n=-n;ix[1:]=reversed(ix[1:])
            axes=([0,2] if abs(n[1])>.60 else ([2,1] if abs(n[0])>abs(n[2]) else [0,1]))
            for j in ix:self.ix.append(self.vi(pts[j],norm(custom[j]) if custom is not None else n,np.clip(cs[j],.007,.8),pts[j][axes],a))
    def imported(self,p,n,c,t,ix):
        remap={};count=0
        for tri in ix:
            for j in tri:
                if j not in remap:remap[j]=self.vi(p[j],n[j],c[j][:3],t[j],1.0)
                self.ix.append(remap[j])
            count+=1
        return count
def writeglb(p,surfs):
    d={'asset':{'version':'2.0','generator':'Solbaram masonry / 758 v1'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'name':p.stem,'mesh':0}],'meshes':[{'name':p.stem,'primitives':[]}],'materials':[],'accessors':[],'bufferViews':[],'buffers':[{}]};buf=bytearray()
    def array(a,typ,ctype,target,bounds=False):
        while len(buf)%4:buf.append(0)
        off=len(buf);buf.extend(a.tobytes());d['bufferViews'].append(dict(buffer=0,byteOffset=off,byteLength=a.nbytes,target=target))
        ac={'bufferView':len(d['bufferViews'])-1,'componentType':ctype,'count':len(a),'type':typ}
        if bounds:ac.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
        d['accessors'].append(ac);return len(d['accessors'])-1
    for name,s in surfs.items():
        if not s.ix:continue
        mid=len(d['materials']);d['materials'].append({'name':name,'pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],'metallicFactor':.08 if name=='joinery' else .015,'roughnessFactor':.79},'doubleSided':False})
        a=dict(POSITION=array(np.array(s.v,dtype=F32),'VEC3',5126,34962,True),NORMAL=array(np.array(s.n,dtype=F32),'VEC3',5126,34962),TEXCOORD_0=array(np.array(s.uv,dtype=F32),'VEC2',5126,34962),COLOR_0=array(np.array(s.c,dtype=F32),'VEC4',5126,34962))
        assert len(s.v)<65536
        d['meshes'][0]['primitives'].append({'attributes':a,'indices':array(np.array(s.ix,dtype='<u2'),'SCALAR',5123,34963),'material':mid,'mode':4})
    while len(buf)%4:buf.append(0)
    d['buffers'][0]['byteLength']=len(buf);j=json.dumps(d,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(buf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
# Polygon helpers. XY below is the face plane; Z is the variable face depth.
def clip(poly,normal,k):
    out=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        u,v=np.dot(a,normal)-k,np.dot(b,normal)-k
        if u<=1e-10:out.append(a)
        if (u<-1e-10 and v>1e-10) or (u>1e-10 and v<-1e-10):out.append(a+(b-a)*(u/(u-v)))
    return out
def clean(poly,eps=.0002):
    p=[]
    for a in poly:
        if not p or np.linalg.norm(a-p[-1])>eps:p.append(a)
    if len(p)>2 and np.linalg.norm(p[-1]-p[0])<eps:p.pop()
    return p
def inset(p,dist):
    out=list(p)
    for a,b in zip(p,p[1:]+p[:1]):
        t=norm(b-a);n=V((t[1],-t[0]));out=clip(out,n,np.dot(n,a)-dist)
        if len(out)<3:return []
    return clean(out)
def pt_in_poly(q,poly):
    c=False;n=len(poly)
    for i in range(n):
        a=poly[i];b=poly[(i+1)%n]
        if (a[1]>q[1])!=(b[1]>q[1]) and q[0]<(b[0]-a[0])*(q[1]-a[1])/(b[1]-a[1]+1e-15)+a[0]:c=not c
    return c
def bow_edges(poly,g,amp):
    # r59c: long course edges bow gently outward through 3-5 points instead of
    # a ruled straight side. Outward-only keeps the ring convex so the near
    # Delaunay cap never bridges a dent, and the amplitude stays inside the
    # mortar gap so neighbours never cross.
    q=clean(poly);c=centerpoly(q);out=[];n=len(q)
    for i,a in enumerate(q):
        b=q[(i+1)%n];out.append(a)
        v=b-a;le=np.linalg.norm(v)
        if le<.15:continue
        e=v/le
        horiz=abs(e[1])<.74
        if not horiz and le<.30:continue
        la=min(amp if horiz else amp*.52, le*.022)
        if la<.0012:continue
        nint=1+min(3,int(le/.34))
        nrm=V((e[1],-e[0]))
        if np.dot(nrm,(a+b)*.5-c)<0:nrm=-nrm
        prev=0.0
        for k in range(nint):
            t=(k+1)/(nint+1)
            t=min(.92,max(prev+.08,t+g.uniform(-.055,.055)))
            prev=t
            side=la*math.sin(math.pi*t)*g.uniform(.30,1.0)
            out.append(a+e*(le*t)+nrm*side)
    return clean(out)
def chamfer(poly,r,g,broken=False,height=.30):
    # r60: chipped corners are obtuse knock-offs, never needle V grooves.
    # A cut's sagitta from the original corner stays under 8% of the stone
    # height and its endpoints leave an edge at least 1.5 cm wide.
    cap=.062*height;ans=list(poly);c=centerpoly(ans)
    lo=[float(min(q[0] for q in poly)),float(min(q[1] for q in poly))]
    hi=[float(max(q[0] for q in poly)),float(max(q[1] for q in poly))]
    for i,a in enumerate(poly):
        u=poly[i-1]-a;v=poly[(i+1)%len(poly)]-a
        lu,lv=np.linalg.norm(u),np.linalg.norm(v)
        if lu<1e-5 or lv<1e-5:continue
        eu,ev=u/lu,v/lv
        theta=math.atan2(abs(cross(eu,ev)),np.clip(np.dot(eu,ev),-1,1))
        if theta<math.radians(22):continue
        roll=g.random()
        if roll<.40:continue
        d=cap*(.28+.72*(g.random()**1.25)) if roll<.80 else cap
        d=min(d,cap)
        bis=norm(eu+ev);nout=-bis
        k=np.dot(nout,a)-d
        cand=clip(ans,nout,k)
        if len(cand)<3:continue
        # The new facet must not leave a needle: check its width and the
        # remaining interior angle at both chord endpoints (>=100 deg).
        pts=[p for p in cand if abs(np.dot(nout,p)-k)<1e-6]
        if len(pts)>=2:
            chord=np.linalg.norm(pts[0]-pts[-1])
            if chord<.015:continue
        ang=math.degrees(math.pi-theta*.5)
        if ang<100.0:continue
        ans=cand
    return clean([V([min(hi[0],max(lo[0],q[0])),min(hi[1],max(lo[1],q[1]))]) for q in ans])
def drop_short_edges(poly,minlen=.015):
    q=clean(poly)
    for _ in range(4):
        if len(q)<=3:break
        worst=None;wl=minlen
        for i,a in enumerate(q):
            le=np.linalg.norm(q[(i+1)%len(q)]-a)
            if le<wl:wl=le;worst=i
        if worst is None:break
        q.pop((worst+1)%len(q))
    return q
def centerpoly(poly):
    q=np.array(poly);z=np.roll(q,-1,axis=0);f=q[:,0]*z[:,1]-z[:,0]*q[:,1]
    return np.sum((q+z)*f[:,None],axis=0)/(3*f.sum())
def dense_ring(poly,center,dirs):
    # Circumferential correspondence, including all polygon corners. Hole is open, not a painted disc.
    a=np.array(poly);b=np.roll(a,-1,axis=0);angles=[atan2(z[1],z[0])%(2*pi) for z in a-center]
    for ang in dirs:
        if all(abs((ang-old+pi)%(2*pi)-pi)>.002 for old in angles):angles.append(ang)
    out=[]
    for t in sorted(angles):
        n=V([cos(t),sin(t)]);hits=[]
        for A,B in zip(a,b):
            e=B-A;den=cross(n,e)
            if abs(den)<1e-11:continue
            h=cross(A-center,e)/den;u=cross(A-center,n)/den
            if h>1e-7 and -.000001<=u<=1.000001:hits.append(h)
        if hits:out.append((center+n*min(hits),n,t))
    return out
def xy(v,z):return np.array([v[0],v[1],z])
def quadstrip(s,a,b,col,want):
    for i in range(len(a)):
        j=(i+1)%len(a)
        w=want(i,j) if callable(want) else want
        s.face([a[i],a[j],b[j],b[i]],col,w)
def polycap(s,ring,col,want):
    center=np.mean(ring,axis=0)
    for i in range(len(ring)):s.face([ring[i],ring[(i+1)%len(ring)],center],col,want)
IDS=['shore_rubble','split_ledges','mended_course','bonded_corner','stacked_bond']
# r59c: every stone carries an integer id 1..254 stored as id/255 in COLOR.a
# (0 = mortar), so the shader can decode an exact byte from the interpolated
# attribute and adjacent stones never share a rotation/scan seed.
SID_SALT={'shore_rubble':0,'split_ledges':37,'mended_course':74,'bonded_corner':111,'stacked_bond':148}
PALETTES={
 # r59b: one harbour granite/andesite family, not coloured stones: neutral
 # grey to pale yellow-grey, brightness within about ±12% around the mean.
 'shore_rubble':['9a978f','90908a','9f9c93','95938c','8c8b86','a19d94','92918b','888781','9d9a91','8f8e89'],
 'split_ledges':['98968f','8e8d88','9d9a92','93928c','8a8984','9f9c93','91908a','878680','9b9890','8d8c87'],
 'mended_course':['9b9891','91908a','a09d95','96948d','8d8c87','a19e96','93928c','898883','9e9b92','908f89'],
 'bonded_corner':['999790','8f8e89','9e9b93','94938d','8b8a85','a09d94','92918b','888782','9c9991','8e8d88']}
def noise2(x,y,seed=0):
    # Continuous, seeded value noise, stable at LOD boundaries.
    a=math.floor(x);b=math.floor(y);x=x-a;y=y-b;x=x*x*(3-2*x);y=y*y*(3-2*y)
    def n(i,j):
        h=(i*1597334677 ^ j*3812015801 ^ seed*2246822519)&0xffffffff
        h=((h^(h>>16))*0x7feb352d)&0xffffffff
        h=((h^(h>>15))*0x846ca68b)&0xffffffff
        return (h^(h>>16))/4294967295.
    return (n(a,b)*(1-x)+n(a+1,b)*x)*(1-y)+(n(a,b+1)*(1-x)+n(a+1,b+1)*x)*y
def bedz(x,y):
    # r60: filled lime mortar bed ~1.5-2.5 cm behind the stone faces, not a
    # deep dark cavity. Small undulation keeps the bed from reading as a plate.
    return .232+.004*sin(2.7*x+.8*y)+.004*cos(6.2*y-1.7*x)+.003*(noise2(x*8,y*8,11)-.5)
def field_normal(f,q):
    e=.002
    return norm(V([-(f(q+V([e,0]))-f(q-V([e,0])))/(2*e),-(f(q+V([0,e]))-f(q-V([0,e])))/(2*e),1]))
def facingtri(s,q,f,colour):
    # Near Delaunay can return a clockwise sliver along a bowed edge; its
    # explicit +Z normal would then disagree with the face winding. Keep every
    # cap triangle CCW seen from +Z.
    if len(q)>=3 and cross(q[1]-q[0],q[2]-q[0])<0:q=[q[0]]+list(reversed(q[1:]))
    pts=[xy(v,f(v)) for v in q];cs=[colour(v) for v in q]
    s.face(pts,cs[0],(0,0,1),cs,[field_normal(f,v) for v in q])
def interiorgrid(poly,spacing,seed):
    pts=list(poly);g=rng('grainpoints',seed);ar=np.array(poly);lo=ar.min(0);hi=ar.max(0);counter=0
    for y in np.arange(lo[1]+spacing*.48,hi[1],spacing*.92):
        for x in np.arange(lo[0]+spacing*.48,hi[0],spacing):
            q=V((x+spacing*g.uniform(-.29,.29),y+spacing*g.uniform(-.25,.25)))
            if all(cross(b-a,q-a)>spacing*.09*np.linalg.norm(b-a) for a,b in zip(poly,poly[1:]+poly[:1])):pts.append(q);counter+=1
    if not counter:pts.append(np.mean(poly,axis=0))
    return pts
def seeds_cells(kind):
    g=rng(424,kind);top=1.35 if kind=='stacked_bond' else 1.175;rectangle=list(map(V,[(-2,0),(2,0),(2,top),(-2,top)]))
    rows={'shore_rubble':[6,7,6],'split_ledges':[5,6,5,5],'mended_course':[5,6,6,5],'bonded_corner':[5,5,6,5],'stacked_bond':[5,6,5,6]}[kind]
    if kind=='shore_rubble':
        sites=[];wts=[]
        for row,n in enumerate(rows):
            for i in range(n):
                x=-2+(i+.5+g.uniform(-.22,.22))*(4/n)
                y=(row+.5+g.uniform(-.33,.33))*top/len(rows)
                sites.append(V((x,y)));wts.append(g.uniform(-.012,.014))
        M=np.array([[.57,.10],[.10,1.25]])
        cells=[]
        for i,P in enumerate(sites):
            p=list(rectangle)
            for j,Q in enumerate(sites):
                if i!=j:p=clip(p,2*M@(Q-P),Q@M@Q-P@M@P+wts[i]-wts[j])
            if len(p)>=3:cells.append(clean(p))
        return cells
    # Neighboring rows share the same continuous irregular bedding. A kink is
    # carried through adjoining faces rather than independent floating rectangles.
    nb=len(rows);bands={'split_ledges':[0,.22,.59,.87,top],'mended_course':[0,.36,.61,.94,top],'bonded_corner':[0,.32,.62,.85,top],'stacked_bond':[0,.34,.69,.98,top]}[kind]
    def at(x,k):
        if k in (0,nb):return bands[k]
        return bands[k]+.025*x*sin(k*2.29+(.7 if kind=="mended_course" else 0.))
    cells=[]
    for k,n in enumerate(rows):
        # Vary lengths; split selected long stones into two weathered repair pieces.
        widths=np.array([g.uniform(.42,1.85) for _ in range(n)])
        if k%2:widths[0]*=.64
        edges=[-2]+list(-2+4*np.cumsum(widths)/sum(widths));edges[-1]=2
        if kind=='mended_course' and k in (0,2):
            a,b=edges[2:4];edges.insert(3,a+(b-a)*.40)
        bottom=[];upper=[]
        for i,x in enumerate(edges):
            shift=g.uniform(-.065,.065) if 0<i<len(edges)-1 else 0
            bottom.append(V((x-shift,at(x-shift,k))));upper.append(V((x+shift,at(x+shift,k+1))))
        # Use globally shared knots per band so adjoining non-aligned courses
        # meet along a smooth bed within the mortar width (not stair-step seams).
        for i in range(len(edges)-1):
            bl,br,tl,tr=bottom[i],bottom[i+1],upper[i],upper[i+1]
            cells.append([bl,br,tr,tl])
    return cells
def mini_center(poly):
    c=centerpoly(poly)
    d=min(abs(cross(b-a,c-a))/max(1e-12,np.linalg.norm(b-a)) for a,b in zip(poly,poly[1:]+poly[:1]))
    return c,d
def inset_var(poly,g):
    # r59: deeper, uneven joints. Each edge of the stone shrinks by its own
    # random recess so courses wander instead of keeping one equal gap.
    out=[V(q) for q in poly]
    for i in range(len(poly)):
        a,b=poly[i],poly[(i+1)%len(poly)]
        d=b-a;le=np.linalg.norm(d)
        if le<1e-6:continue
        n=V((d[1],-d[0]))/le
        gap=g.uniform(.008,.032)
        out=clip(out,n,np.dot(n,a)-gap)
        if len(out)<3:return []
    return clean(out)
def chip_ring(poly,g,cap=.016):
    # r60: shallow obtuse spalls along an edge. Base width is >=2.8 cm, depth
    # <= 8% of the stone height and <= 55% of the half-base, so the cavity
    # angle stays well above 100 degrees and no thin sliver is cut off.
    if len(poly)<3:return poly
    out=[]
    for i,a in enumerate(poly):
        b=poly[(i+1)%len(poly)];v=b-a;le=np.linalg.norm(v)
        out.append(a)
        if le<.11 or g.random()>.40:continue
        e=v/le;w=g.uniform(.016,.036)
        if 2*w/le>.52:continue
        d=min(cap,.55*w,g.uniform(.003,.014))
        if d<.0025:continue
        t0=g.uniform(.14,.78);s0=t0*le;s1=s0+2*w
        if s1>.90*le:continue
        nrm=V((-e[1],e[0]))
        c=centerpoly(poly)
        if np.dot(nrm,c-(a+e*(s0+w)))<0:nrm=-nrm
        q0=a+e*s0;q1=a+e*s1;ap=(q0+q1)*.5+nrm*d
        if np.linalg.norm(ap-q0)<.015 or np.linalg.norm(q1-ap)<.015:continue
        out.extend([q0,ap,q1])
    return drop_short_edges(clean(out),.015)
def add_mortar_ooze(s,cells,kind,hc,rad,lod):
    # r59: lime mortar squeezed out along selected joints. Thin, uneven strips
    # sit in front of the recessed bed but behind the stone faces, so they show
    # only through the open joints, with varying width and small bulges.
    if lod=='far':return
    seen=set()
    for ci,poly in enumerate(cells):
        for a,b in zip(poly,poly[1:]+poly[:1]):
            if abs(a[0])>1.93 or abs(b[0])>1.93 or min(a[1],b[1])<.05 or max(a[1],b[1])>1.18:continue
            e=b-a;le=np.linalg.norm(e)
            if le<.15:continue
            t=np.clip(np.dot(hc-a,e)/(le*le),0,1);nearest=a+t*e
            if np.linalg.norm(nearest-hc)<rad+.17:continue
            key=tuple(sorted((tuple(np.round(a,4)),tuple(np.round(b,4)))))
            if key in seen:continue
            seen.add(key)
            g=rng('ooze',kind,key)
            if g.random()>(.26 if lod=='near' else .15):continue
            t0=g.uniform(.05,.30);t1=g.uniform(.58,.98)
            if t1-t0<.28:continue
            ns={'near':5,'mid':3}[lod]
            nrm=V((-e[1],e[0]))/le
            colg=g.uniform(.94,1.04);basecol=linear(['9a968c','a09c92','928f87','9d998f','969289'][g.randrange(5)])*colg
            lo=[];hi=[]
            s.alpha=0.0
            for j in range(ns):
                u=t0+(t1-t0)*j/(ns-1);q=a+e*u
                bulge=.55+.55*sin(u*7.1+g.random()*6.28)+.30*noise2(q[0]*8,q[1]*8,71)
                w=(.014+.038*g.random())*max(.35,bulge)*(1.0 if lod=='near' else 1.1)
                z=min(bedz(*q)+.006+.012*max(.25,bulge),bedz(*q)+.030)
                lo.append(xy(q+nrm*w,z));hi.append(xy(q-nrm*w,min(bedz(*q)+.032,z+g.uniform(-.004,.004))))
            for j in range(ns-1):
                s.face([lo[j],lo[j+1],hi[j+1],hi[j]],basecol*(.90+.10*noise2(j*.4,3.1,17)),(0,0,1))
def module(kind,lod,options=None):
    s=Surf();s.alpha=0.0;P=PALETTES.get(kind,PALETTES['split_ledges']);cells=seeds_cells(kind);withhole=[]
    salt=SID_SALT.get(kind,0);used_codes=set()
    for i,p in enumerate(cells):
        c,r=mini_center(p)
        if r>.095:withhole.append((np.linalg.norm(c-V({'shore_rubble':(.68,.46),'split_ledges':(-.62,.50),'mended_course':(.69,.48),'bonded_corner':(-.25,.48),'stacked_bond':(-1.1,.44)}[kind])),i,c,r))
    _,drain_i,hc,rr=min(withhole,key=lambda v:v[0]);rad=min(.064,rr*.48);nseg={'near':16,'mid':12,'far':9}[lod];angles=[2*pi*i/nseg for i in range(nseg)]
    # Hollow mortar bed spans whole panel. Both front and back have the opening.
    core_x=1.938 if kind=='bonded_corner' else 1.998
    coretop=1.35 if kind=='stacked_bond' else 1.314
    rec=list(map(V,[(-core_x,0),(core_x,0),(core_x,coretop),(-core_x,coretop)]));back=-.35
    fr=dense_ring(rec,hc,angles);opening=rad*1.07;earthen=linear('a29b8e')*.98
    for facez,dep in [(1,None),(-1,back)]:
        outline=fr if dep is None else dense_ring([V((a[0]*2/core_x,a[1])) for a in rec],hc,angles)
        out=[xy(a,bedz(*a) if dep is None else dep) for a,n,t in outline]
        inside=[xy(hc+n*opening,bedz(*(hc+n*opening)) if dep is None else dep) for a,n,t in outline]
        if facez==1 and lod=='near':
            # Relief varies across the exposed joint bed, which is explicitly filled.
            prev=inside
            for r in [.25,.52,.78,1.]:
                ring=[]
                for A,B in zip(inside,out):
                    q=(A*(1-r)+B*r)[:2];ring.append(xy(q,bedz(*q)))
                quadstrip(s,prev,ring,earthen,(0,0,1));prev=ring
        else:quadstrip(s,out,inside,earthen,(0,0,facez))
    front=[xy(a,bedz(*a)) for a in rec];rear=[xy(V((a[0]*2/core_x,a[1])),back) for a in rec]
    quadstrip(s,front,rear,earthen*.90,lambda i,j:(rec[j][1]-rec[i][1],rec[i][0]-rec[j][0],0))
    # Form a continuous bore through the core, narrower than core holes, so no overlapping faces.
    depthstats=[];rock_records=[];all_stones=0
    for i,p in enumerate(cells):
        g=rng(922,kind,i);c,_=mini_center(p)
        code=1+((salt+i*157)%254)
        while code in used_codes:code=1+(code%254)
        used_codes.add(code);s.alpha=code/255.0
        raw=inset_var(p,g)
        if len(raw)<3:continue
        height=float(max(q[1] for q in p)-min(q[1] for q in p))
        raw=drop_short_edges(raw,.015)
        if lod=='near':raw=bow_edges(raw,g,.0065)
        cnt=chamfer(raw,g.uniform(.020,.070),g,False,height)
        if lod=='near':cnt=chip_ring(cnt,g,min(.056*height,.016))
        elif lod=='mid':cnt=chip_ring(cnt,g,min(.056*height,.010))
        cnt=drop_short_edges(clean(cnt),.015)
        cnt=[V([min(2.0,max(-2.0,q[0])),min(1.35,max(0.0,q[1]))]) for q in cnt]
        inner=inset(cnt,g.uniform(.013,.023));inner=inner if len(inner)>=3 else list(cnt)
        inner=[V([min(2.0,max(-2.0,q[0])),min(1.35,max(0.0,q[1]))]) for q in inner]
        # Keep ring topology stable between shoulder and broken face.
        mid=cnt;c=centerpoly(cnt);inner=[c+(q-c)*g.uniform(.896,.94) for q in cnt]
        near_end=max(q[0] for q in p)>1.999 or min(q[0] for q in p)<-1.999
        wrap=kind=='bonded_corner' and near_end
        rgb=linear(P[g.randrange(len(P))])*g.uniform(.91,1.04);rgb*=1-.11*max(0,(.5-c[1])/.5)
        az=g.uniform(0,2*pi);sx=g.uniform(-.009,.009);sy=g.uniform(-.008,.008)
        wdir=V((cos(az),sin(az)));bend=g.uniform(-.035,.055)
        def f(q):
            d=q-c;bz=bedz(q[0],q[1])
            if kind=='stacked_bond' and i==1:return bz+.026+.003*sin(q[0]*3.1+q[1]*2.3)
            raw=bz+.027+sx*d[0]+sy*d[1]-.011*max(0,np.dot(d,wdir)-bend)+.003*float(noise2(q[0]*6.2,q[1]*6.2,i)-.5)+.002*float(noise2(q[0]*15,q[1]*15,i+113)-.5)
            # Filled lime joint: the face stays 1.5-2.6 cm in front of the
            # mortar bed everywhere, so the joint is never a deep dark slot.
            return min(bz+.036,max(bz+.019,raw))
        wet=.25+.16*sin(i*1.78)
        def colface(q):
            x,y=q;midnoise=noise2(x*8.+i,y*8.,291);vein=noise2(x*6+y*.9,y*17+i,378);broad=noise2(x*3.1,y*2.6+i,432)
            # Irregular mineral mottling; a tiny minority of stones have a weathered inclusion band.
            field=.80+.29*midnoise+.17*(broad-.5)+.11*(vein-.5)
            if i%7==1:field+=.13*exp(-((vein-.60)/.093)**2)*(.35+.65*broad)
            damp=(1-min(1.,max(0.,(y-.012)/(.22+.19*broad))))*(.52+.48*midnoise)
            return rgb*field*(1.-.29*damp)*V((1.-.055*damp,1.,1.-.028*damp))
        r1=[xy(q,f(q)-.007-.005*noise2(q[0]*7,q[1]*11,i)) for j,q in enumerate(cnt)]
        r2=[xy(q,f(q)) for q in inner]
        z0=(-.330 if wrap else .129)
        r0=[xy(q,z0 if wrap else min(z0,bedz(*q)-.008)) for q in cnt]
        if lod=='far' and len(cnt)>=6 and i!=drain_i:
            pick=list(range(i%2,len(cnt),2));cnt=[cnt[j] for j in pick];inner=[inner[j] for j in pick];r0=[r0[j] for j in pick];r1=[r1[j] for j in pick];r2=[r2[j] for j in pick]
        elif lod=='mid' and len(cnt)>=7:
            pick=[j for j in range(len(cnt)) if (j+i)%4!=0];cnt=[cnt[j] for j in pick];inner=[inner[j] for j in pick];r0=[r0[j] for j in pick];r1=[r1[j] for j in pick];r2=[r2[j] for j in pick]
        # Bent, through-length quoins turn the corner; don't attach flat veneers to end caps.
        outward=lambda ii,jj:(cnt[jj][1]-cnt[ii][1],cnt[ii][0]-cnt[jj][0],0)
        if wrap and lod!='far':
            rs=[]
            for j,q in enumerate(cnt):
                a=q.copy()
                if abs(q[0])>1.83:a[0]=float(np.clip(a[0]+math.copysign(.010*sin(i+j*.61),q[0]),-2,2))
                rs.append(xy(a,.003+ .045*sin(i*.5+j*.77)))
            quadstrip(s,r0,rs,rgb*.72,outward);quadstrip(s,rs,r1,rgb*.84,outward)
        elif lod=='far':quadstrip(s,r0,r2,rgb*.82,outward)
        else:quadstrip(s,r0,r1,rgb*.76,outward)
        if lod!='far':quadstrip(s,r1,r2,rgb*.93,(0,0,1))
        if i==drain_i:
            ring=dense_ring(inner,hc,angles)
            out=[xy(q,f(q)) for q,n,a in ring]
            # Face hole ends at this lip. There is no face cap across the opening.
            lip=[xy(hc+n*(rad+.015),f(hc+n*(rad+.015))) for q,n,a in ring]
            proud=[xy(hc+n*(rad+.011),f(hc+n*rad)+.003) for q,n,a in ring]
            bore=[xy(hc+n*rad,f(hc+n*rad)-.012) for q,n,a in ring]
            end=[xy(hc+n*rad,back) for q,n,a in ring]
            if lod=='far':
                # Far keeps only the radial annulus; put a flush collar just
                # behind it so the cap edge and the coarse bevel never crack
                # open a one-pixel ray at the drain rim. The bore stays open.
                ext=[]
                for q,n,a in ring:
                    qq=hc+(q-hc)*1.18
                    qq[0]=min(1.995,max(-1.995,qq[0]));qq[1]=min(1.35,max(0.0,qq[1]))
                    ext.append(xy(qq,f(qq)-.007))
                for j in range(len(out)):
                    v=(j+1)%len(out)
                    q2=[out[j][:2],out[v][:2],ext[v][:2],ext[j][:2]]
                    s.face([out[j],out[v],ext[v],ext[j]],colface(np.mean(np.array(q2),axis=0)),(0,0,1),
                        [colface(qq) for qq in q2],[field_normal(f,qq) for qq in q2])
            # Never use flat per-triangle shading for a radial ring around a hole:
            # that made starburst spokes in the grazing view. Two interior rings carry mottling.
            if lod=='far':bore=[xy(z[:2],f(z[:2])) for z in bore]
            rings=[bore if lod=='far' else lip]
            for u in ([.38,.71] if lod=='near' else []):rings.append([xy((a*(1-u)+b*u)[:2],f((a*(1-u)+b*u)[:2])) for a,b in zip(lip,out)])
            rings.append(out)
            for aa,bb in zip(rings,rings[1:]):
                for j in range(len(aa)):
                    v=(j+1)%len(aa);q=[aa[j][:2],aa[v][:2],bb[v][:2],bb[j][:2]];facingtri(s,q,f,colface)
            if lod!='far':
                quadstrip(s,lip,proud,rgb*.84,(0,0,1));quadstrip(s,proud,bore,linear('726b5e'),(0,0,1))
            quadstrip(s,bore,end,linear('48473f'),lambda ii,jj:(-ring[ii][1][0],-ring[ii][1][1],0))
            # Back annulus bridge wraps from the sleeve opening out to core back aperture.
            backrim=[xy(hc+n*opening,back) for q,n,a in ring]
            quadstrip(s,end,backrim,earthen,(0,0,-1))
        else:
            if lod=='near':
                pts=interiorgrid(inner,.074,300*i+len(kind))
                for tri in Delaunay(np.array(pts)).simplices:
                    q=[pts[k] for k in tri]
                    a=abs(cross(q[1]-q[0],q[2]-q[0]))
                    ms=max(np.linalg.norm(q[1]-q[0]),np.linalg.norm(q[2]-q[1]),np.linalg.norm(q[0]-q[2]))**2
                    # Convex-hull Delaunay would bridge a concave broken notch
                    # or make a sideways sliver along a bowed course edge.
                    if a<.008*max(ms,1e-12) or not pt_in_poly(np.mean(np.array(q),axis=0),inner):continue
                    facingtri(s,q,f,colface)
            elif lod=='far':facingtri(s,inner,f,colface)
            else:
                for j in range(len(inner)):facingtri(s,[inner[j],inner[(j+1)%len(inner)],centerpoly(inner)],f,colface)
        depthstats.append(f(c)-bedz(*c))
        rock_records.append(dict(x=float(c[0]),y=float(c[1]),depth=round(float(depthstats[-1]),5),wrap=bool(wrap),weeps=i==drain_i))
        all_stones+=1
    s.alpha=0.0
    add_mortar_ooze(s,cells,kind,hc,rad,lod)
    # Fine pinning stones interrupt selected wide joints. Each is a clipped,
    # tapered piece bedded into the core; never a face-on quad or through-gap.
    candidates=[]
    for cell in cells:
        for a,b in zip(cell,cell[1:]+cell[:1]):
            for q in [a,(a+b)*.5]:
                if abs(q[0])<1.87 and .08<q[1]<1.13 and np.linalg.norm(q-hc)>.25 and not any(np.linalg.norm(q-v)<.10 for v in candidates):candidates.append(q)
    gp=rng(291,kind);gp.shuffle(candidates)
    for qi,q in enumerate(candidates[:8 if lod=='near' else (3 if lod=='mid' else 0)]):
        code=1+((salt+137+qi*79)%254)
        while code in used_codes:code=1+(code%254)
        used_codes.add(code);s.alpha=code/255.0
        stonecol=linear('8e8b7e')*gp.uniform(.78,1.08);wide=gp.uniform(.030,.092);hi=gp.uniform(.014,.043)
        shape=list(map(V,[(wide,0),(wide*.52,hi),(-wide*.64,.79*hi),(-wide,-.26*hi),(-wide*.33,-hi),(.61*wide,-.70*hi)]))
        tilt=gp.uniform(-.92,.84);rot=np.array([[cos(tilt),-sin(tilt)],[sin(tilt),cos(tilt)]])
        shape=[q+rot@z for z in shape];basez=bedz(*q);bottom=[xy(v,basez-.018) for v in shape];end=[xy(q+(v-q)*.85,basez+.037+.009*cos(j)) for j,v in enumerate(shape)]
        quadstrip(s,bottom,end,stonecol*.81,lambda i,j:(shape[j][1]-shape[i][1],shape[i][0]-shape[j][0],0));polycap(s,end,stonecol,(0,0,1))
    # Individually bedded, broad salt-worn coping stones: irregular (not a continuous strip).
    if kind=='stacked_bond':
        # An intermediate lift has full-height through stones instead of
        # repeating a line of exposed coping every 1.35 m up the structure.
        return {'roof':s},{'stones':all_stones,'coping':0,'through_drain_center':hc.tolist(),'through_drain_radius':rad,'records':rock_records}
    g=rng(784,kind);ng={'shore_rubble':6,'split_ledges':5,'mended_course':7,'bonded_corner':5}[kind]
    widths=np.array([g.uniform(.52,1.17) for i in range(ng)]);xx=[-2]+list(-2+4*np.cumsum(widths)/sum(widths));xx[-1]=2
    topcol=linear('98978c')
    for i,(a,b) in enumerate(zip(xx,xx[1:])):
        cg=rng(512,kind,i)
        code=1+((salt+211+i*97)%254)
        while code in used_codes:code=1+(code%254)
        used_codes.add(code);s.alpha=code/255.0
        left=a+(.007 if i else 0);right=b-(.007 if i<ng-1 else 0);front=.35
        # XY footprint here uses (X,+Z); clipped corner magnitudes vary independently.
        fp=chamfer(list(map(V,[(left,-.35),(right,-.35),(right,front),(left,front)])),.023,cg)
        if lod=='near':
            fp2=[]
            for q1,q2 in zip(fp,fp[1:]+fp[:1]):
                fp2.append(q1)
                if np.linalg.norm(q2-q1)>.19:
                    for t in [.28,.57,.77]:
                        q=q1*(1-t)+q2*t
                        if q[1]>.34:q[1]-=.008+.016*noise2(q[0]*11,19.,i)
                        fp2.append(q)
            fp=fp2
        if lod=="far":fp=fp[::2]
        cen=np.mean(fp,axis=0);yf=1.342+cg.uniform(-.010,.005)
        def bot(q):return 1.159+.026*sin(q[0]*4+.7)+.014*(q[1]+.35)+.012*cos(11*q[0]+i)
        def top(q):return min(1.35,1.350 if q[1]<=0 else yf+.008*cos(q[0]*9+i*.75)-.014*(q[1]/.35)*(.2+.8*noise2(q[0]*12,q[1]*8,i)))
        def cp(q,y):return V([q[0],y,q[1]])
        low=[cp(q,bot(q)) for q in fp];should=[cp(q,top(q)-(.026+.006*sin(i+j*1.1))) for j,q in enumerate(fp)]
        in2=[cen+(q-cen)*.94 for q in fp];crest=[cp(q,top(q)) for q in in2]
        co=topcol*cg.uniform(.83,1.04)
        if lod=='far':
            quadstrip(s,low,crest,co*.87,lambda i,j:(fp[j][1]-fp[i][1],0,fp[i][0]-fp[j][0]))
            s.face(crest,co,(0,1,0));s.face(low,co*.66,(0,-1,0));continue
        quadstrip(s,low,should,co*.83,lambda i,j:(fp[j][1]-fp[i][1],0,fp[i][0]-fp[j][0]));quadstrip(s,should,crest,co*.91,(0,1,0));
        if lod=='near':
            # Respect the concave chipped edge. Convex-hull Delaunay here
            # used to spill slivers over the adjoining bevel on the upper lip.
            n=V([0,1,0]);ct=centerpoly(in2);near_center=[ct+(q-ct)*.49 for q in in2]
            def topface(qs):
                cs=[co*(.84+.24*noise2(q[0]*9,q[1]*11,92)+.08*noise2(q[0]*3,q[1]*4,83)) for q in qs]
                s.face([cp(q,top(q)) for q in qs],co,(0,1,0),cs,[n]*len(qs))
            for j,q in enumerate(in2):
                k=(j+1)%len(in2)
                topface([q,in2[k],near_center[k],near_center[j]])
                topface([near_center[j],near_center[k],ct])
        else:polycap(s,crest,co,(0,1,0))
        polycap(s,low,co*.66,(0,-1,0))
    return {'roof':s},{'stones':all_stones,'coping':ng,'through_drain_center':hc.tolist(),'through_drain_radius':rad,'records':rock_records}
# Stair fixtures are retained byte-for-byte as float vertex values wherever
# possible; the old thin applied nosing strips are omitted for the worn slabs.
STAIR_HASH={'near':'a7f2a551c93e5c90b4b2a1c1d69472dbcc878f98efcc4a2c25bb0b5754605818','far':'726d0075a613da3d1c5da39d92173ea423fde80c9411ca129a2f1df31b744fa9'}
def fixtures(source,lod,surfs):
    ref='near' if lod=='near' else 'far'
    path=source/('alley_steps_'+ref+'.glb')
    assert hashlib.sha256(path.read_bytes()).hexdigest()==STAIR_HASH[ref], 'Wrong baseline stair input!'
    d,buf=readglb(path);counts={};drop=0
    for pr in d['meshes'][0]['primitives']:
        tag=d['materials'][pr['material']]['name']
        a={k:acc(d,buf,j) for k,j in pr['attributes'].items()};ix=acc(d,buf,pr['indices']).reshape(-1,3);v=a['POSITION'];n=a['NORMAL'];c=a['COLOR_0'];u=a['TEXCOORD_0']
        if tag=='roof':
            # Entire right-hand drainage rill and its side skirt. No old treads.
            keep=[tri for tri in ix if v[tri][:,0].min()>=.4799 and v[tri][:,0].max()>.50]
        elif tag=='joinery':
            # Remove disconnected bevel strips on the leading edges but preserve
            # connected original rail, grate bridges and planter. Use positions
            # (not indices) to weld *for component identification only*.
            ks=[tuple(np.round(q,5)) for q in v];groups={}
            def find(k):
                while groups[k]!=k:groups[k]=groups[groups[k]];k=groups[k]
                return k
            for tri in ix:
                Q=[ks[j] for j in tri]
                for k in Q:groups.setdefault(k,k)
                for k in Q[1:]:groups[find(k)]=find(Q[0])
            comps=defaultdict(list)
            for tri in ix:comps[find(ks[tri[0]])].append(tri)
            keep=[]
            for tri in comps.values():
                verts=v[np.array(tri).ravel()];sz=verts.max(0)-verts.min(0)
                if sz[0]>1.00 and sz[1]<.08 and sz[2]<.08:drop+=len(tri);continue
                keep.extend(tri)
        else:raise ValueError(tag)
        counts[tag]=surfs[tag].imported(v,n,c,u,keep)
    return counts,drop
def stairs(source,lod):
    stone=Surf();metal=Surf();ss={'roof':stone,'joinery':metal}
    counts,drop=fixtures(source,lod,ss)
    # Each tuff/granite flag has an asymmetric heel trough and a rounded, chipped
    # nosing. Riser and side return are attached bedded stone, not a plane decal.
    H=.15;run=.34;x_left=-.70;x_right=.48;back=-2.04;front=2.04
    wear=[]
    for i in range(12):
        g=rng('steps',i);h=(i+1)*H;z0=front-run*i;z1=z0-run
        stone.alpha=(i+1)/16.0
        split=(i in [1,4,7,10]);joint=g.uniform(-.33,.17);spans=[(x_left,joint-.008),(joint+.008,x_right)] if split else [(x_left,x_right)]
        # Both sides of a joint use the same central valley position and witness edge.
        middle=-.11+.07*sin(i*1.39);amp=g.uniform(.019,.033);chip=g.uniform(-.54,.33);edgechip=g.uniform(.021,.061)
        chip2=g.uniform(-.60,.36);edgechip2=g.uniform(.012,.034)
        def wear_y(x,u):
            return amp*exp(-((x-middle)/.256)**2)*(.29+.71*exp(-((u-.31)/.42)**2)) + .0027*(.5+.5*sin(11*x+3.2*i))*sin(pi*u)**2
        def nose(x):
            return (.007+.008*(.5+.5*sin(10*x+i))) + edgechip*exp(-((x-chip)/.082)**2) + edgechip2*exp(-((x-chip2)/.047)**2)
        def bottom(x,z):return max(0.,h-.19+.005*sin(x*4+i))
        # Bed sits behind the riser and below the trough. The joint can be seen
        # from above/oblique without seeing through to a hollow false staircase.
        if split:
            xa,xb=joint-.015,joint+.015
            stroke=linear('69675d')
            stone.face([(xa,h-.049,z0-.046),(xb,h-.049,z0-.046),(xb,h-.049,z1+.001),(xa,h-.049,z1+.001)],stroke,(0,1,0))
            stone.face([(xa,max(0,h-H-.01),z0-.048),(xb,max(0,h-H-.01),z0-.048),(xb,h-.048,z0-.048),(xa,h-.048,z0-.048)],stroke*.91,(0,0,1))
        for part,(L,R) in enumerate(spans):
            cg=rng('flag',i,part);stone.alpha=(i+1)/16.0;co=linear(['98958d','908e88','9c9990','94918a','8a8984','97958d'][cg.randrange(6)])
            # Irregular sampling includes heel and chip for all three LODs.
            nx={'near':9,'mid':5,'far':2}[lod];xs=list(np.linspace(L,R,nx))
            for t in [middle,chip]:
                if L+.02<t<R-.02 and all(abs(t-q)>.037 for q in xs):xs.append(t)
            xs=sorted(xs);uu={'near':[.00,.23,.52,.81,1.],'mid':[.0,.36,.76,1.],'far':[.0,.44,1.]}[lod]
            def tread(x,u):
                inset_z=.035+nose(x)
                return (x,h-wear_y(x,u),z0-inset_z+(z1-(z0-inset_z))*u)
            def ridge(x,t):
                n=nose(x);wy=wear_y(x,.0)
                if t==0:return (x,h-wy,z0-.035-n)
                if t==1:return (x,h-wy-.010-.003*cos(8*x+i),z0-.015-n)
                if t==2:return (x,h-wy-.029-.003*sin(8*x+i),z0-.009-n*.66)
                if t==3:return (x,h-.065,z0-.014-n*.31)
                return (x,bottom(x,z0),z0-.024)
            for j,(a,b) in enumerate(zip(xs,xs[1:])):
                for u,v in zip(uu,uu[1:]):
                    ps=[tread(a,u),tread(b,u),tread(b,v),tread(a,v)]
                    cs=[]
                    for p in ps:
                        x,y,z=p;track=exp(-((x-middle)/.29)**2);gr=noise2(x*12,z*9,i)
                        shade=.69+.17*gr+.28*track+.06*cos(7*z+i)+.036*sin(6*x+.7*i)
                        edge=(1-track)*(.38+.62*noise2(x*7,z*6,182))
                        cs.append(co*shade*V((1.-.048*edge,1.,1.-.092*edge)))
                    stone.face(ps,co,(0,1,0),cs)
                for v,t in zip([0,1,2,3] if lod!='far' else [0,2,3],[1,2,3,4] if lod!='far' else [2,3,4]):
                    stone.face([ridge(a,v),ridge(b,v),ridge(b,t),ridge(a,t)],co*[.98,.91,.78,.72][v]*(.85+.12*exp(-(((a+b)*.5-middle)/.31)**2)+.07*noise2(a*8,b*4,i)),(0,.4 if v<2 else 0,1))
                stone.face([tread(a,1),tread(b,1),(b,bottom(b,z1),z1),(a,bottom(a,z1),z1)],co*.77,(0,0,-1))
            for x,nxside in [(L,-1),(R,1)]:
                ring=[ridge(x,4),ridge(x,3),ridge(x,2)]+([ridge(x,1)] if lod!='far' else [])+[tread(x,u) for u in uu]+[(x,bottom(x,z1),z1)]
                # Convex long-side segments, no self-crossing triangle fan.
                anchor=np.mean(np.array(ring),axis=0)
                for m in range(len(ring)):stone.face([anchor,ring[m],ring[(m+1)%len(ring)]],co*.82,(nxside,0,0))
            # Place partly exposed founded stone courses below the flag side;
            # there are no overlapping/beating coplanar side surfaces.
            if i>0:
                for x,ns in [(L,-1),(R,1)]:
                    if abs(x-x_left)>.001 and abs(x-x_right)>.001:continue
                    x=x-ns*.012
                    lo0,lo1=bottom(x,z0)+.002,bottom(x,z1)+.002
                    stone.face([(x,0,z0-.026),(x,0,z1),(x,lo1,z1),(x,lo0,z0-.026)],co*.64,(ns,0,0))
            if i==11:
                # Back closure *below* the flag ending. Independent accessory stays on the top.
                stone.face([(L,0,z1),(R,0,z1),(R,bottom(R,z1),z1),(L,bottom(L,z1),z1)],co*.64,(0,0,-1))
        wear.append({'tread':i+1,'middle':middle,'nominal_y':h,'sample_depth':wear_y(middle,.31),'split':split})
    return ss,{'treads':12,'wear':wear,'retained_fixture_triangles':counts,'removed_thin_nosing_triangles':drop}
def run():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',type=Path,required=True);ap.add_argument('--out',type=Path,required=True);ap.add_argument('--metrics',type=Path);a=ap.parse_args();a.out.mkdir(parents=True,exist_ok=True)
    metrics={}
    for kind in IDS+['worn_flight']:
        for lod in ('near','mid','far'):
            ss,rec=stairs(a.source,lod) if kind=='worn_flight' else module(kind,lod)
            p=a.out/(kind+'_'+lod+'.glb');writeglb(p,ss);allv=np.vstack([x.v for x in ss.values() if x.v]);rec.update(triangles=sum(len(x.ix)//3 for x in ss.values()),surfaces=len(ss),bounds=[allv.min(0).tolist(),allv.max(0).tolist()],sha256=hashlib.sha256(p.read_bytes()).hexdigest())
            metrics[p.stem]=rec;print('%-26s %5d tris %8d bytes'%(p.stem,rec['triangles'],p.stat().st_size))
    if a.metrics:a.metrics.write_text(json.dumps(metrics,indent=2),encoding='utf-8')
if __name__=='__main__':run()
