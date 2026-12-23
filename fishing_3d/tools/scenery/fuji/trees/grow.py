#!/usr/bin/env python3
"""Offline Fuji lakeshore trees. Metres, right-handed, +Y up; no addon or network.
Every level reads exactly the same branch skeleton and bud positions.
Python 3.11+, numpy and Pillow. Run from anywhere: python grow.py [--out DIR].
"""
from dataclasses import dataclass, field
from pathlib import Path
import argparse, hashlib, json, math, random, struct
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[4]
OUT = ROOT/'assets/photoreal/fuji/trees'
SEEDS = {'momiji': 43191, 'kuromatsu': 17437}
Y=np.array((0.,1.,0.)); X=np.array((1.,0.,0.))
TAU=2*math.pi

def v(x,y,z): return np.array((x,y,z),float)
def norm(a): return a/max(float(np.linalg.norm(a)),1e-12)
def hor(a): return v(math.cos(a),0,math.sin(a))
def fract(x): return x-math.floor(x)
def randkey(x): return fract(math.sin(x*91.1234+18.523)*8734.697)
def linear(rgb):
    return np.array([((x/255.+.055)/1.055)**2.4 if x>10 else x/(255.*12.92) for x in rgb])
def blend(a,b,t): return a*(1-t)+b*t
def frame(axis):
    axis=norm(axis); u=norm(np.cross(axis,Y if abs(axis[1])<.92 else X)); return u,norm(np.cross(axis,u))
def on(points,t):
    t=min(max(t,0.),1.)*(len(points)-1); i=min(int(t),len(points)-2)
    return blend(points[i],points[i+1],t-i)
def hashfile(p): return hashlib.sha256(p.read_bytes()).hexdigest()

@dataclass
class Branch:
    points: np.ndarray; radii: np.ndarray; order: int; key: int
@dataclass
class Bud:
    base: np.ndarray; end: np.ndarray; side: np.ndarray; key: int; size: float; tint: float
@dataclass
class Plan:
    ids: int=0; branches: list=field(default_factory=list); buds:list=field(default_factory=list)
    def limb(self,pts,rads,order):
        self.ids+=1; self.branches.append(Branch(np.asarray(pts),np.asarray(rads),order,self.ids)); return self.branches[-1].points


def skeleton(kind):
    maple=kind=='momiji'; rng=random.Random(SEEDS[kind]); p=Plan(); R=rng.uniform
    trunk=(np.array([v(0,-.20,0),v(.03,.05,-.015),v(.07,.38,-.04),v(.05,.84,-.06),v(-.10,1.41,-.015),v(-.35,2,.1),v(-.28,2.85,.25),v(-.63,3.68,.35),v(-.67,4.36,.63),v(-.88,5.13,.85)]) if maple else np.array([v(0,-.23,0),v(-.02,.08,.025),v(-.10,.5,.075),v(-.31,1.15,.16),v(-.54,2.25,.28),v(-.42,3.27,.45),v(-.11,4.11,.49),v(-.28,4.95,.70),v(-.53,5.68,.76),v(-.38,6.15,.78),v(-.05,6.56,.86)]))
    radius=([.30,.26,.206,.180,.157,.12,.084,.055,.031,.008] if maple else [.41,.384,.31,.276,.235,.19,.153,.112,.076,.044,.010])
    p.limb(trunk,radius,0)
    # Shared fluted collar, roots flatten into the soil rather than ending at y=0.
    for i in range(9 if maple else 11):
        a=i*2.399963+R(-.22,.22); d=hor(a); side=hor(a+1.57); lng=R(.43,.88)*(1.1 if not maple else 1.)
        p.limb([v(0,.25,0)+d*.11,d*.26+Y*.13,d*lng*.69+Y*.018+side*R(-.06,.06),d*lng+Y*R(-.12,-.06)+side*R(-.09,.09)], [.135,.105,.058,.012],1)
    # Boughs split from multiple leaders, not rings around a straight pole.
    if maple:
        stems=[trunk]
        for j,(a,h,w) in enumerate([(0.15,4.11,1.48),(2.8,3.99,1.85),(4.56,4.34,1.62),(1.62,4.35,1.15)]):
            o=trunk[3+j%2]; d=hor(a); s=hor(a+1.57)
            stems.append(p.limb([o,o+d*.32+Y*.45,o+d*(w*.58)+Y*1.33+s*.15,o+d*w+Y*2.33-s*.17,o+d*(w+R(.05,.34))+Y*(h-o[1])], [.123,.105,.071,.044,.015],1))
    else: stems=[trunk]
    count=17 if maple else 16
    for i in range(count):
        u=i/(count-1); a=i*2.399963+R(-.26,.28); d=hor(a); side=hor(a+math.pi*.5)
        if maple:
            stem=stems[i%len(stems)]; org=on(stem,.43+.48*u if i%len(stems) else .51+.44*u)
            if i%len(stems): d=norm(d*.63+norm(stem[-1]*v(1,0,1))*.71); side=norm(np.cross(d,Y))
            length=R(1.28,2.04)*(1.12-.25*u); rise=R(.42,1.20)+u*.16
            if i%len(stems)==0: length*=1.16
        else:
            # Older boughs sag and grow horizontally; upper crown fans sideways.
            org=on(trunk,.45+.53*u); length=(3.18-1.92*u)*R(.76,1.18); rise=R(-.06,.31)+u*.08
        base_rad=(.084 if maple else .125)*(1-.55*u); elbow=R(-.24,.23)*length
        primary=p.limb([org,org+d*(length*.23)+side*elbow*.34+Y*(rise*.26+.10),org+d*(length*.57)+side*elbow+Y*(rise*.56-(.08 if maple else .27)),org+d*length+side*(elbow*.73)+Y*rise],[base_rad,base_rad*.84,base_rad*.55,base_rad*.12],2)
        # Each outer fork bears several noncoplanar terminal twigs.
        for j in range(5):
            f=.28+j*(.68/4)+R(-.025,.025); base=on(primary,f); sg=(-1 if j%2 else 1)
            dr=norm(d*R(.30,.73)+side*(sg*R(.7,1.1))); ln=(1.19 if maple else .95)*R(.64,1.22)*(1-.22*u)
            lift=R(.25,.82) if maple else R(.07,.52)
            sec=p.limb([base,base+dr*ln*.55+Y*(lift*.27),base+dr*ln+Y*lift+d*R(.0,.17)], [base_rad*.38,base_rad*.24,.008],3)
            for k in range(3):
                b=on(sec,.36+.30*k if maple else .26+.36*k); turn=(-1 if k%2 else 1); side2=norm(np.cross(dr,Y));
                axis=norm(dr*R(.55,.9)+side2*R(.35,.95)*turn+Y*R(.12,.68)); length2=R(.29,.60) if maple else R(.21,.43)
                mid=b+axis*length2*.49-Y*(.026 if maple else .045); tip=b+axis*length2+Y*R(.0,.095)
                twig=p.limb([b,mid,tip],[.014 if maple else .019,.0085 if maple else .011,.0035],4)
                # Opposite leaf pairing in maple, needle-bearing terminal shoots in pine.
                for kk in range(2):
                    home=on(twig,.5+.5*kk if maple else .39+.56*kk); rot=R(-.3,.3); fl=norm(axis*.65+side2*((-1 if kk%2 else 1)*R(.35,.73))+Y*rot)
                    reach=R(.18,.30) if maple else R(.15,.29); end=home+fl*reach+Y*R(.01,.12)
                    p.limb([home,end],[.006,.0025],5); idx=len(p.buds)+1
                    p.buds.append(Bud(home,end,side2,idx,R(.87,1.21),.52*R(0,1)+.27*(i/count)+.21*(j/5)))
    return p

class Surface:
    def __init__(self): self.p=[]; self.n=[]; self.uv=[]; self.c=[]; self.f=[]
    def vertex(self,p,n,tex,col):
        idx=len(self.p); self.p.append(p); self.n.append(n); self.uv.append(tex); self.c.append(col); return idx
    def face(self,a,b,c): self.f.append((a,b,c))


def tube(s, br, level, pine):
    order=br.order; q=br.points; rad=br.radii; key=br.key
    if (level==3 and (order>=3 or (order==1 and key<=12))) or (level==2 and (order>3 or (order==3 and key%2))) or (level==1 and order==5):return
    N=([23,12,9,6,4,3],[14,9,6,4,3,3],[8,5,4,3,0,0],[6,4,3,0,0,0])[level][order]
    if level>=2 and len(q)>5: ids=list(range(0,len(q)-1,2))+[len(q)-1]; q=q[ids]; rad=rad[ids]
    if level>=2 and order>=2 and len(q)>3:q=q[[0,2,-1]];rad=rad[[0,2,-1]]
    ring=[]; travel=0.; seed_angle=randkey(key)*TAU; axes=[]; last_u=None
    for j,point in enumerate(q):
        a=norm(q[min(j+1,len(q)-1)]-q[max(0,j-1)]); u=frame(a)[0] if last_u is None else norm(last_u-a*np.dot(last_u,a)); z=norm(np.cross(a,u)); last_u=u
        if j: travel+=float(np.linalg.norm(point-q[j-1]))
        row=[]; axes.append(a)
        for k in range(N+1):
            phi=(k%N)*TAU/N; normal=math.cos(phi)*u+math.sin(phi)*z
            ripple=.032*math.sin(3*phi+seed_angle)+.045*math.cos(5*phi+seed_angle*.7)
            if order==0 and point[1]<.8:ripple+=.23*(1-max(0,point[1])/.8)*max(0.,math.cos(5*phi+seed_angle))**3
            rr=rad[j]*(1+ripple); offset=normal*rr; color=(.95,.91,.87) if pine else (.92,.90,.86)
            if order>2: color=(1.,.83,.72) if not pine else (.93,.83,.73)
            row.append(s.vertex(point+offset,norm(normal-a*math.atan2(rad[min(j+1,len(q)-1)]-rad[max(0,j-1)],max(.005,np.linalg.norm(q[min(j+1,len(q)-1)]-q[max(0,j-1)])))),(k/N*(1 if order>=2 else 2.0),1-travel*(1.3 if order<3 else 2.9)),color))
        ring.append(row)
    for j in range(len(ring)-1):
        for k in range(N):
            a,b,c,d=ring[j][k],ring[j][k+1],ring[j+1][k],ring[j+1][k+1]; s.face(a,b,c);s.face(b,d,c)
    for j in [0,len(q)-1]:
        center=s.vertex(q[j],(-1 if j==0 else 1)*axes[j],(.5,.5),(.6,.54,.48)); r=ring[j]
        for k in range(N):
            if j==0:s.face(center,r[k+1],r[k])
            else:s.face(center,r[k],r[k+1])

MAPLE=[linear(x) for x in [(106,58,32),(150,52,26),(186,69,27),(197,94,36),(203,122,49),(173,116,39),(122,80,37)]]
PINE=[linear(x) for x in [(43,62,43),(49,73,52),(54,81,54),(65,86,57),(73,94,62),(83,101,65)]]

def palette(pal,t):
    i=min(len(pal)-2,int(t*(len(pal)-1))); return blend(pal[i],pal[i+1],t*(len(pal)-1)-i)

def folded(s,origin,axis,right,length,width,coords,pig,depth,kind,key):
    """Closed serrated/folded blade: two ridged caps share one geometric perimeter.
    The fold is not a camera-facing plane and never uses an alpha card.
    """
    axis=norm(axis); right=norm(right-axis*np.dot(right,axis)); up=norm(np.cross(right,axis))
    # Local outline is radial about the vein nexus; ensure its winding in +normal.
    xy=np.asarray(coords); area=sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(xy,np.roll(xy,-1,axis=0)))
    if area<0:xy=xy[::-1]
    def uv(x,y):
        # [0..1/2] palmate vein map; [1/2..1] longitudinal needle cuticle.
        xx=max(.02,min(.98,.5+.46*x)); yy=max(.02,min(.98,.90-.77*y)); return ((xx+(kind=='pine'))*.5,yy)
    # Multiplying the blade skin by a shader tissue atlas keeps species pigment.
    L=length; W=width; h=depth; top=[];bottom=[]; shade=.88+.18*randkey(key+1.9); pig=np.clip(pig*shade,0,1)
    for x,y in xy:
        fold=(.045*y*y-.11*abs(x)+.045*x*y) * L
        pt=origin+axis*(y*L)+right*(x*W)+up*fold
        tn=norm(up*.93+right*(x*.28)+axis*(.03-.15*y)); bn=norm(-up+right*(x*.12)+axis*.08)
        t=uv(x,y); c=pig*(.87+.12*max(0.,y)+.09*abs(x)); top.append(s.vertex(pt,tn,t,c));bottom.append(s.vertex(pt,bn,t,c*.91))
    cent=origin+axis*(.09*L); at=s.vertex(cent+up*h,up,uv(0,.09),pig*1.07); ab=s.vertex(cent-up*h*.40,-up,uv(0,.09),pig*.86)
    for i in range(len(top)):
        j=(i+1)%len(top);s.face(at,top[i],top[j]);s.face(ab,bottom[j],bottom[i])

def maple_shape(lobes):
    angles=([-106,-72,-38,0,38,72,106] if lobes==7 else [-92,-48,0,48,92] if lobes==5 else [-57,0,57]); cs=[(0,-.31)]
    for i,deg in enumerate(angles):
        a=math.radians(deg); r=1.04-.35*(abs(deg)/108.)**1.2; cs.append((math.sin(a)*r,math.cos(a)*r))
        if i+1<len(angles):
            b=math.radians((deg+angles[i+1])*.5); r=.32+.07*(1-abs(deg)/120); cs.append((math.sin(b)*r,math.cos(b)*r))
    return cs
MAPLES={n:maple_shape(n) for n in (3,5,7)}
PINEPAD=[(0,-.36),(-.78,-.22),(-.41,.025),(-.98,.31),(-.4,.29),(-.77,.74),(-.22,.49),(0,1.04),(.21,.47),(.71,.72),(.40,.22),(.88,.21),(.51,0),(.69,-.25)]
PINEFAR=[(0,-.35),(-.72,-.19),(-.40,.16),(-.81,.44),(-.26,.38),(0,1.0),(.23,.46),(.72,.51),(.45,.12),(.64,-.12)]

def maple_bud(s,b,level):
    # A twig's opposite leaf pairs share their node but not their final orientation.
    axis=norm(b.end-b.base); wing=norm(np.cross(axis,Y)); key=b.key; rng=random.Random(key+18301)
    if level<2:
        pairs=2; count_index=[0,3]
        for n in range(pairs):
            i=count_index[n]; at=blend(b.base,b.end,.28+.21*i); phase=randkey(key*.73+i*2.01); shade=randkey(key*.31+i)
            for sign in (-1,1):
                if level==1 and n==key%2 and sign==(-1 if key%4<2 else 1):continue
                d=norm(axis*(.23+.45*phase)+wing*sign*(.62+.4*phase)+Y*(-.41+.72*shade)); f=norm(np.cross(d,Y)); bend=(-.44+.88*randkey(key-i+sign))*f
                normal=norm(Y+bend+axis*(-.33+.54*phase)); right=norm(np.cross(d,normal)); length=(.098+.045*randkey(2*key+i-sign))*b.size*(1.44 if level else 1.19)
                folded(s,at+d*.009,d,right,length,length*1.04,MAPLES[5 if level else 7],palette(MAPLE,min(.98,.04+.63*b.tint+.32*shade)),length*.020,'maple',key+i+sign)

def needle(s,base,d,L,r,pig,key):
    # A curved 3-sided lancet, closed at both tips. Not a double-sided ribbon.
    d=norm(d); t,u=frame(d); mid=base+d*L*.41-Y*.009; tip=base+d*L+Y*(.018*L); root=base
    verts=[]
    for j in range(3):
        a=TAU*j/3+key; no=math.cos(a)*t+math.sin(a)*u
        verts.append(s.vertex(mid+no*r,norm(no+.04*d),(.68+j*.061,.59),pig))
    i0=s.vertex(root,-d,(.73,.88),pig*.68);i1=s.vertex(tip,d,(.73,.13),pig*1.18)
    for j in range(3):
        k=(j+1)%3;s.face(i0,verts[k],verts[j]);s.face(i1,verts[j],verts[k])

def pine_bud(s,b,level):
    key=b.key; d=norm(b.end-b.base); u,w=frame(d); length=np.linalg.norm(b.end-b.base); pig=palette(PINE,min(.99,.1+.72*b.tint+.15*randkey(key)))
    # Persistent three-dimensional shoot cores anchor true pairs of needles.
    # Split at both sides; local slender tips and notches form holes against sky.
    steps=2; lng=(.233,.274,.32,.46)[level]*b.size
    for i in range(steps):
        at=blend(b.base,b.end,.34+.44*i); other=norm(np.cross(d,Y))
        dd=norm(d*.64+other*((-1 if i%2 else 1)*(.38+.22*randkey(key)))+Y*.25); no=norm(Y+other*((-.48 if i%2 else .45))+d*.13); rr=norm(np.cross(dd,no))
        folded(s,at,dd,rr,lng,lng*(.53 if level<2 else .71),PINEPAD if level==0 else PINEFAR,pig,lng*(.14 if level<2 else .22),'pine',key+i)
    if level<2:
        # Stiff needles grow in pairs from exactly the same sheath; stagger along shoot.
        for i in range(6 if level==0 else 1):
            a=key*.851+i*2.39996;f=.15+.71*fract(.127+i*.17673);at=blend(b.base,b.end,f); lat=math.cos(a)*u+math.sin(a)*w; orth=-math.sin(a)*u+math.cos(a)*w
            for sign in (-1,1):
                nd=norm(d*.61+lat*(.57+.28*randkey(key+i))+.27*orth*sign+Y*.15); L=(.115+.073*randkey(key+i+sign))*b.size
                needle(s,at,nd,L,L*(.023 if level==0 else .032),pig*(1.04+.13*f),a+sign*.3)

def cloud_proxy(s,points,c,key,kind,lv):
    # PCA is fit to the actual authored twig group; eigenvector signs are
    # canonicalized for repeatable vertex order and no mirrored flips.
    mid=np.mean(points,axis=0); pts=points-mid; _,vec=np.linalg.eigh(pts.T@pts)
    u=vec[:,2]; u*=1 if u[np.argmax(abs(u))]>=0 else -1
    z=vec[:,1]; z*=1 if z[np.argmax(abs(z))]>=0 else -1
    n=norm(np.cross(u,z)); local=np.stack((pts@u,pts@z,pts@n),axis=1); axes=np.maximum(np.quantile(np.abs(local),.965,axis=0),.024)
    # Alternate longer sprays with notches; these are small sharp foliage groups.
    # Thickness varies with the 3D spread measured on this exact group.
    nr=9 if lv==2 else 8; pigment=np.mean(c,axis=0);ring=[];phase=randkey(key)*TAU
    base_scale=(.96 if kind=='momiji' else 1.01) if lv==2 else (.99 if kind=='momiji' else 1.07)
    for k in range(nr):
        a=TAU*k/nr+phase; cs,sn=math.cos(a),math.sin(a);j=(.69 if k%2 else 1.15)*base_scale
        p=mid+u*(axes[0]*cs*j)+z*(axes[1]*sn*j)+n*(axes[2]*(randkey(key*2+k)-.5)*.42)
        vector=norm(u*(cs*.47)+z*(sn*.62)+n*.20);tx=.5*(.5+cs*.43+(kind=='kuromatsu'));ty=.52+sn*.40
        ring.append(s.vertex(p,vector,(tx,ty),np.clip(pigment*(.82+.25*randkey(key*3+k)),0,1)))
    t=s.vertex(mid+n*axes[2]*.99-u*axes[0]*.14, n,(.25+.5*(kind=='kuromatsu'),.5),pigment*1.06)
    b=s.vertex(mid-n*axes[2]*.84+z*axes[1]*.14,-n,(.25+.5*(kind=='kuromatsu'),.57),pigment*.82)
    for i in range(nr):s.face(t,ring[i],ring[(i+1)%nr]);s.face(b,ring[(i+1)%nr],ring[i]);

def level_mesh(plan,kind,lv):
    wood,leaf=Surface(),Surface()
    for b in plan.branches:tube(wood,b,lv,kind=='kuromatsu')
    grow=maple_bud if kind=='momiji' else pine_bud
    if lv<2:
        for b in plan.buds:grow(leaf,b,lv)
    else:
        # Fit proxy sprays to the actual near terminal foliage rather than
        # thinning random buds or replacing each crown with a solid ball. Adjacent
        # shoots share a sculpted 3D mini-cluster; gaps remain *between* sprays.
        stride=(2 if lv==2 else 6)
        for j in range(0,len(plan.buds),stride):
            buds=plan.buds[j:j+stride];src=Surface()
            for b in buds:grow(src,b,1)
            cloud_proxy(leaf,np.asarray(src.p),np.asarray(src.c),j+1,kind,lv)
    return wood,leaf

class GLB:
    def __init__(self,kind):
        self.buf=bytearray();self.j={'asset':{'version':'2.0','generator':'Fuji lakeshore grow.py 1.0'},'scene':0,'scenes':[{'name':kind,'nodes':[]}],'nodes':[],'meshes':[],'bufferViews':[],'accessors':[],'materials':[{'name':x,'pbrMetallicRoughness':{'metallicFactor':0.,'roughnessFactor':.87},'doubleSided':False} for x in ('Bark','Foliage')],'extras':{'seed':SEEDS[kind],'metres':True,'levels':'Render exactly one of L0-L3, except during complementary dissolve.'}}
    def accessor(self,ar,typ,type_,target,mm=False,normed=False):
        while len(self.buf)%4:self.buf.append(0)
        view=len(self.j['bufferViews']);self.j['bufferViews'].append({'buffer':0,'byteOffset':len(self.buf),'byteLength':ar.nbytes,'target':target}); self.buf.extend(ar.tobytes())
        a={'bufferView':view,'componentType':typ,'count':len(ar),'type':type_}
        if mm:a.update({'min':ar.min(axis=0).tolist(),'max':ar.max(axis=0).tolist()})
        if normed:a['normalized']=True
        self.j['accessors'].append(a);return len(self.j['accessors'])-1
    def add(self,lv,ss):
        prim=[]
        for mat,s in enumerate(ss):
            p=np.array(s.p,dtype='<f4');n=np.array(s.n,dtype='<f4');uv=np.array(s.uv,dtype='<f4'); col=np.clip(np.rint(np.array(s.c)*255),0,255).astype('u1'); col=np.column_stack((col,np.full(len(col),255,np.uint8)))
            idx=np.array(s.f,dtype='<u2' if len(p)<=65535 else '<u4').flatten(); att={'POSITION':self.accessor(p,5126,'VEC3',34962,True),'NORMAL':self.accessor(n,5126,'VEC3',34962),'TEXCOORD_0':self.accessor(uv,5126,'VEC2',34962),'COLOR_0':self.accessor(col,5121,'VEC4',34962,normed=True)}
            prim.append({'attributes':att,'indices':self.accessor(idx,5123 if idx.itemsize==2 else 5125,'SCALAR',34963),'material':mat})
        self.j['meshes'].append({'name':'l%d'%lv,'primitives':prim});self.j['nodes'].append({'name':'l%d'%lv,'mesh':lv});self.j['scenes'][0]['nodes'].append(lv)
    def save(self,path):
        while len(self.buf)%4:self.buf.append(0)
        self.j['buffers']=[{'byteLength':len(self.buf)}]; js=json.dumps(self.j,separators=(',',':'),ensure_ascii=True).encode();js+=b' '*(-len(js)%4); full=struct.pack('<4sII',b'glTF',2,28+len(js)+len(self.buf))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(self.buf),b'BIN\0')+self.buf;path.write_bytes(full)


def tissue(out):
    # Veins and cuticle, not bitmap leaves: the silhouette/holes are wholly geometric.
    size=256; y,x=np.mgrid[0:size,0:size]; x=(x/size-.5)/.46;y=(.90-y/size)/.77; r=np.hypot(x,y);a=np.arctan2(x,y)
    n=np.random.default_rng(2753).normal(0,1,(size,size)); n2=np.random.default_rng(9578).normal(0,1,(size,size));
    veins=np.zeros_like(x)
    for deg in [-106,-72,-38,0,38,72,106]:
        h=math.radians(deg); long=x*math.sin(h)+y*math.cos(h); off=np.abs(x*math.cos(h)-y*math.sin(h)); veins=np.maximum(veins,np.exp(-off*off/(.010+.008*(1-r.clip(0,1)))**2)*np.clip(long*8,0,1))
    little=np.exp(-np.square(np.sin(r*37+np.sin(a*11)*.50))/.032)*(.43+.57*np.square(np.cos(a*4)))
    mott=.29*np.sin(x*15+np.sin(y*9))+.19*np.sin(y*22+x*10)+.14*np.cos(x*43-y*17); h1=(.70*veins+.20*little+.11*mott+.017*n)
    h2=.49*np.sin(x*87+np.sin(y*4.1)*.43)+.10*np.cos(x*163+y*.8)+.045*n2
    c1=np.clip(201+12*mott+17*veins-7*little+3*n,0,255);c2=np.clip(204+7*h2+2*n2+5*np.sin(x*24.6),0,255)
    def pix(c,h,rr):
        dx,dy=np.gradient(h);N=np.stack((-dy*1.8,-dx*1.8,np.ones_like(h)),-1);N/=np.linalg.norm(N,axis=-1,keepdims=True)
        return np.stack((c,np.clip(c*.997,0,255),np.clip(c*.978,0,255)),axis=-1),np.stack((N[:,:,0]*127.5+127.5,N[:,:,1]*127.5+127.5,np.clip(rr,0,255)),axis=-1)
    a,b=pix(c1,h1,198+10*little+6*n-18*veins);c,d=pix(c2,h2,189+11*h2+5*n2)
    for nm,ims in [('tissue_diff',[a,c]),('tissue_nra',[b,d])]:Image.fromarray(np.round(np.concatenate(ims,axis=1)).astype(np.uint8)).save(out/(nm+'.webp'),lossless=True,method=6)

def main():
    pa=argparse.ArgumentParser();pa.add_argument('--out',type=Path,default=OUT);pa.add_argument('--species',choices=list(SEEDS),action='append');args=pa.parse_args();out=args.out;out.mkdir(parents=True,exist_ok=True)
    tissue(out); manifest={}
    for sk in (args.species or SEEDS):
        plan=skeleton(sk);g=GLB(sk);levels=[]
        for lv in range(4):
            ss=level_mesh(plan,sk,lv); stats=[len(s.f) for s in ss]; print(sk,lv,stats,flush=True);g.add(lv,ss);levels.append(stats)
        path=out/(sk+'.glb');g.save(path);manifest[sk]={'seed':SEEDS[sk],'skeleton_branches':len(plan.branches),'terminal_shoots':len(plan.buds),'bark_foliage_triangles':levels,'bytes':path.stat().st_size,'sha256':hashfile(path)}
    print(json.dumps(manifest,indent=2));
    if not args.species:(out/'bake.json').write_text(json.dumps({'generator':'grow.py 1.0','species':manifest,'tissue_sha256':{n:hashfile(out/n) for n in ['tissue_diff.webp','tissue_nra.webp']}},indent=2)+'\n')
if __name__=='__main__':main()
