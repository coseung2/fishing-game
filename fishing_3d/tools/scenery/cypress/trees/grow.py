#!/usr/bin/env python3
"""Offline original Caddo canopy models. Right-handed Y-up, lengths in metres.
Trunks and limbs are solid; leaves and moss are photographed sprays (leaves.py,
run first) hung as small cards on the same limbs at all four distances."""
from pathlib import Path
from dataclasses import dataclass,field
import argparse,json,struct,math,hashlib,random,sys
import numpy as np
HOME=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(HOME/'tools/scenery/sprays'))
from sprays import Cards,Openness
OUT=HOME/'assets/photoreal/cypress/trees'
SEEDS={'bald_fluted':184903,'bald_fork':184921,'water_oak':44173}
TAU=2*math.pi
def v(x,y,z):return np.array((x,y,z),float)
Y=v(0,1,0);X=v(1,0,0)
def h(a):return v(math.cos(a),0,math.sin(a))
def unit(p):return p/max(1e-12,np.linalg.norm(p))
def mix(a,b,t):return a+(b-a)*t
def key(n):z=math.sin(12.347*n+.671)*43752.186;return z-math.floor(z)
def on(q,t):
 t=max(0.,min(.9999999,t))*(len(q)-1);i=int(t);return mix(q[i],q[i+1],t-i)
def lin(rgb):
 a=np.array(rgb)/255.;return np.where(a>.04045,((a+.055)/1.055)**2.4,a/12.92)
def bent(q,r):
 # A limb leaves the bole and turns up over a hand's breadth, never at a corner:
 # square, its elbow was a sawn stump to whoever stood under it.
 q=np.array(q,float);r=np.array(r,float)
 for _ in range(2):
  a=[q[0]];b=[r[0]]
  for i in range(len(q)-1):
   for t in ((.25,.75) if 0<i<len(q)-2 else (.75,) if i==0 else (.25,)):a.append(mix(q[i],q[i+1],t));b.append(mix(r[i],r[i+1],t))
  q=np.array(a+[q[-1]]);r=np.array(b+[r[-1]])
 return q,r
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()

@dataclass
class Bough: q:np.ndarray;r:np.ndarray;order:int;id:int
@dataclass
class Spray: p:np.ndarray;d:np.ndarray;side:np.ndarray;reach:float;wide:float;twist:float;shade:float;id:int
@dataclass
class Beard: p:np.ndarray;side:np.ndarray;long:float;spread:float;id:int;host:int;t:float
@dataclass
class Tree:
 wood:list=field(default_factory=list);fans:list=field(default_factory=list);beards:list=field(default_factory=list)
 def branch(self,q,r,o):
  if o in (1,2) and len(q)==4:q,r=bent(q,r)
  b=Bough(np.array(q),np.array(r),o,len(self.wood));self.wood.append(b);return b

def skeleton(name):
 rng=random.Random(SEEDS[name]);R=rng.uniform;oak=name=='water_oak';fork=name=='bald_fork';p=Tree()
 H=(13.6 if oak else 18.8 if fork else 19.4);offset=R(-.4,.4)
 yy=np.array([-.27,.03,.33,.78,1.35,2.08,3.,4.3,6.5,8.8,11.2,13.4,15.6,17.1,18.4])*H/18.9
 base=np.array([v(.06*(1-math.exp(-max(0,y)))+.38*math.sin(max(0,y-1)*.18+offset),y,.25*math.sin(max(0,y-1)*.24+offset)) for y in yy]);base[:,[0,2]]-=base[0,[0,2]]
 if fork:base[:,0]+=np.maximum(yy-8,0)**1.33*.055
 if oak:base[:,0]-=np.maximum(yy-2,0)*.12
 rad=[.92,.92,.82,.70,.63,.58,.55,.49,.421,.352,.266,.195,.117,.070,.019] if not oak else [.64,.58,.505,.46,.418,.38,.33,.29,.24,.19,.14,.10,.075,.043,.012]
 trunk=p.branch(base,rad,0); forks=[]
 nprim=20 if oak else 24; ns=4 if oak else 5
 for f in range(3 if oak else 2 if fork else 1):
  a=offset+f*2.51+(1 if oak else -.6);start=on(base,.56+.035*f if oak else .66+.055*f);span=R(1.65,2.46) if not oak else R(1.82,3.21)
  d=h(a); s=h(a+1.571);endy=H*R(.87,.997);drise=endy-start[1]
  forks.append(p.branch([start,start+d*span*.28+Y*drise*.20,start+d*span*.70+Y*drise*.53+s*.18,start+d*span+Y*drise*.81,start+d*span*.9+Y*drise],np.array([1,.79,.58,.32,.073])*(.244 if oak else .268),1))
 # Irregularly spaced boughs with competing leaders; older lower limbs may be bare.
 for i in range(nprim):
  t=i/(nprim-1);ang=i*2.399963+R(-.27,.27)+offset;d=h(ang);side=h(ang+math.pi/2)
  parent=forks[i%len(forks)] if i%3==1 and t>.20 else trunk
  pt=.19+.66*t if parent is not trunk else .525+.455*t
  root=on(parent.q,pt) if parent is not trunk else on(base,pt)
  span=(2.15+2.72*math.sin(.15+2.55*t))*R(.86,1.13)
  if oak:span*=1.03
  rise=(.43+(.78+2.36*(1-t))*(1 if oak else .88))*R(.55,1.22)
  if i in (0,3) and not oak:rise*=.72
  sway=R(-.85,.82);j=mix(root,root+d*span+Y*rise,.41)+sway*side*.32-Y*R(.22,.59)
  # A bough never starts thicker than the limb that carries it, so its root
  # ring stays inside the parent or fork instead of showing as a cut stump.
  thick=R(.045,.085)*(1-.23*t)
  if parent is not trunk:thick=min(thick,float(on(parent.r,pt))*.78)
  b=p.branch([root,j,root+d*span*.75+Y*rise*.65+side*sway,root+d*span+Y*rise+side*sway*.86],
   np.array([1.,.56,.22,.022])*thick,2)
  for k in range(ns):
   frac=.26+.70*(k+.25)/ns+R(-.037,.038); st=on(b.q,frac);sg=(-1 if k%2 else 1);dv=unit(d*R(.38,.77)+side*sg*R(.63,1.13));spread=R(.83,1.79)*(1-.20*t);lift=R(.26,1.20) if oak else R(-.28,1.12)
   arm_r=min(.058,float(on(b.r,frac))*.80)
   arm=p.branch([st,st+dv*spread*.46+Y*lift*.23,st+dv*spread+Y*lift+d*.15],np.array([1.,.64,.20])*arm_r,3)
   if k>0 and (2*k+i)%4==0 and (not oak or i%3!=1):
    # Nearby roots spaced ALONG a real branch, not a single floating knot or a
    # circlet randomly placed round the trunk. Long central filaments + short fringe.
    host=.51+.07*math.sin(i+k);long=R(.9,1.99)*(1.08 if i<10 else .97)
    for cuff in range(3 if not oak else 2):
     f=host+(cuff-1)*.19+R(-.035,.035);loc=on(arm.q,f); radius=float(on(arm.r,f));a=unit(arm.q[-1]-arm.q[0]);down=unit(-Y+a*np.dot(Y,a));at=loc+down*radius*.36
     p.beards.append(Beard(at,unit(side+dv*.17),long*(.70+.26*(cuff==1)+.18*key(i+cuff)),R(.135,.25),len(p.beards),arm.id,f))
   group=[]
   for n in range(4 if not oak else 5):
    frac=.22+.73*n/(3 if not oak else 4);at=on(arm.q,frac);lat=unit(np.cross(dv,Y));way=unit(dv*R(.61,.95)+lat*((-1 if n%2 else 1)*R(.33,.86))+Y*R(-.31,.50));reach=R(.86,1.40) if not oak else R(.75,1.29)
    up=unit(Y+lat*R(-.67,.66)+dv*R(-.36,.37));right=unit(np.cross(up,way))
    stw=p.branch([at,at+way*reach*.45+Y*.06,at+way*reach*.83],[.027,.015,.003],4)
    group.append(Spray(at,way,right,reach,reach*R(.24,.39),R(-.22,.23),min(.99,.18+.35*t+.34*rng.random()),sum(map(len,p.fans))+len(group)))
   p.fans.append(group)
 if not oak:
  # More than one leader carries a mature canopy; keep dense lateral foliage
  # within the Caddo image's crown spread instead of stretching the basal flare.
  def crown_xy(pt):
   a=pt.copy();t=np.clip((a[1]-2.)/4.,0.,1.);a[[0,2]]*=1.-.19*t*t*(3.-2.*t);return a
  for limb in p.wood:limb.q=np.array([crown_xy(x) for x in limb.q])
  for fan in p.fans:
   for spr in fan:spr.p=crown_xy(spr.p)
  for beard in p.beards:beard.p=crown_xy(beard.p)
 return p,oak

class Surface:
 def __init__(self):self.p=[];self.n=[];self.uv=[];self.c=[];self.f=[]
 def vert(self,p,uv,c):
  i=len(self.p);self.p.append(p);self.uv.append(uv);self.c.append(c);return i
 def face(self,a,b,c):self.f.append((a,b,c))
 def quad(self,a,b,c,d):self.face(a,b,c);self.face(b,d,c)
 def calc(self):
  if not self.p:return
  a=np.asarray(self.p);f=np.asarray(self.f);tri=np.cross(a[f[:,1]]-a[f[:,0]],a[f[:,2]]-a[f[:,0]]);trilen=np.linalg.norm(tri,axis=1);ntri=tri/np.maximum(trilen[:,None],1e-16)
  _,ids=np.unique(a.astype('<f4'),axis=0,return_inverse=True);n=np.zeros((max(ids)+1,3))
  for k in range(3):
   d1=a[f[:,(k+1)%3]]-a[f[:,k]];d2=a[f[:,(k+2)%3]]-a[f[:,k]];theta=np.arctan2(trilen,(d1*d2).sum(axis=1));np.add.at(n,ids[f[:,k]],ntri*theta[:,None])
  self.n=n[ids]/np.maximum(np.linalg.norm(n[ids],axis=1)[:,None],1e-14)

def tube(s,b,L,oak=False,moss=False,sides=0):
 geom=([32,14,9,6,4],[22,10,6,4,0],[15,7,5,4,0],[10,4,3,0,0])[L][b.order] if not moss else [5,4,3,3][L]
 if sides:geom=sides
 if not geom:return
 q,r=b.q,b.r;i=b.id
 if L>=2 and b.order in (1,2) and len(q)>4:
  ids=np.unique(np.round(np.linspace(0,len(q)-1,5 if L==2 else 4)).astype(int));q=q[ids];r=r[ids]
 elif L>=2 and len(q)>6:
  ids=([0,1,3,5,6,8,10,len(q)-1] if L==2 else [0,1,4,6,9,len(q)-1]);ids=sorted(set(j for j in ids if j<len(q)));q=q[ids];r=r[ids]
 if L>=2 and len(q)==4 and b.order!=2:q=q[[0,2,3]];r=r[[0,2,3]]
 rings=[];last=None; travel=0.;turn=key(i+3)*TAU;tiling=max(1,round(TAU*r[0]/1.9))
 for j,c in enumerate(q):
  tang=unit(q[min(j+1,len(q)-1)]-q[max(0,j-1)]);u=(unit(np.cross(tang,Y if abs(tang[1])<.93 else X)) if last is None else unit(last-tang*np.dot(tang,last)));z=unit(np.cross(tang,u));last=u
  if j:travel+=np.linalg.norm(c-q[j-1])
  rr=[]
  for k in range(geom+1):
   a=(k%geom)*TAU/geom;nn=u*math.cos(a)+z*math.sin(a);rad0=r[j]
   if b.order==0 and not moss:
    # The flutes are *part* of the bole, not triangular planes glued to a cylinder.
    hgt=max(0.,c[1]);fl=max(0,math.cos(7*a+.40*math.sin(3*a+turn)+.035*hgt))**3.5
    rad0*=1+.045*math.sin(3*a+turn)+(.37 if oak else .76)*fl*math.exp(-hgt/(1.55 if oak else 2.22))
   else:rad0*=1+.040*math.sin(3*a+turn)
   if moss:
    pigment=mix(lin((90,96,80)),lin((159,163,142)),.28+.42*key(i*3+.8*j)+.12*(k%geom)/geom)*(.82+.14*j/(len(q)-1))
   else:pigment=np.array([.92,.92,.90])*(.90+.1*key(i+.11*j+.3))
   rr.append(s.vert(c+nn*rad0,(k/geom*tiling,1-travel/(1.9 if not moss else .32)),pigment))
  rings.append(rr)
 for a,bx in zip(rings,rings[1:]):
  for k in range(geom):s.quad(a[k],a[k+1],bx[k],bx[k+1])
 for end in (0,-1):
  center=s.vert(q[end],(.5,.5),(.71,.69,.66) if not moss else lin((107,117,98)));row=rings[end]
  for k in range(geom):
   if end==0:s.face(center,row[k+1],row[k])
   else:s.face(center,row[k],row[k+1])

# --- Leaves and moss: photographed sprays (leaves.py) hung as small cards --------
# The wood above is what it always was. Everything below draws from its own
# seeds, so no limb, twig or old moss anchor moves.

def spray_at(sp,t):
 """Where the twig of a spray passes, 0..1 along it."""
 up=np.cross(sp.d,sp.side)
 return sp.p+sp.d*t*sp.reach*.83+Y*.06*math.sin(t*math.pi)

def level(sp,t):return unit(sp.d*mix(1.,.8,t)-Y*.10*t)

def leaf_cards(tree,oak,L,book):
 """L0 hangs single sprays (.6 m) all along the twigs, L1 half as many and
 larger; farther off whole leafy branch ends (1.2-2 m) take their place."""
 rng=random.Random(SEEDS['water_oak' if oak else 'bald_fork']+100+L);R=rng.uniform
 kind=book['oak' if oak else 'cypress'];page=kind['near' if L<2 else 'far'];cells=list(page['cells'].values());w,tall=page['metres']
 # Every level opens sky between sprays (so the crown reads as tiers instead of
 # a flat card).
 w*=.82;tall*=.82
 out=Cards()
 def hang(at,way,size,flat=.6,**more):
  # Bayou cypress holds its sprays out in level tiers; oak twigs turn every way.
  k=flat if not oak else flat*1.7
  up=unit(Y+np.array((R(-k,k),R(-.2,.2),R(-k,k))))
  out.card(at,way,up,w*size,tall*size,rng.choice(cells),rng.random(),flip=rng.random()<.5,**more)
 arms=[b for b in tree.wood if b.order==3];limbs=[b for b in tree.wood if b.order in (1,2)]
 if L==0:
  n=9 if oak else 9
  for fan in tree.fans:
   for sp in fan:
    for i in range(n):
     t=.10+.90*i/(n-1);s=-1 if (i+sp.id)%2 else 1
     way=level(sp,t) if i==n-1 else unit(level(sp,t)*R(.45,1.)+sp.side*s*R(.55,1.05)+Y*(R(-.34,.20) if not oak else R(-.35,.55)))
     hang(spray_at(sp,t),way,R(.68,1.02)*(1.08-.22*t),rows=2,droop=R(.04,.24) if not oak else R(0,.12),fold=R(.08,.34))
  for b in arms:
   a=unit(b.q[-1]-b.q[0]);side=unit(np.cross(a,Y))
   for i in range(4):
    t=.12+.24*i+R(-.05,.05);s=-1 if i%2 else 1
    hang(on(b.q,t),unit(a*R(.2,.9)+side*s*R(.6,1.)+Y*R(-.25,.35)),R(.55,.9),rows=2,droop=R(.05,.2),fold=R(.1,.3))
  for b in limbs:
   a=unit(b.q[-1]-b.q[0]);side=unit(np.cross(a,Y))
   for i in range(5):
    t=.45+.11*i;s=-1 if i%2 else 1
    hang(on(b.q,t),unit(a*R(.2,.8)+side*s*R(.5,1.)+Y*R(-.1,.6)),R(.5,.85),rows=2,droop=R(.05,.2),fold=R(.1,.3))
 elif L==1:
  for fan in tree.fans:
   for sp in fan:
    for i in range(4):
     t=.10+.28*i;k=-1 if (i+sp.id)%2 else 1
     way=level(sp,t) if i==3 else unit(level(sp,t)*R(.5,1.)+sp.side*k*R(.55,1.05)+Y*(R(-.34,.20) if not oak else R(-.35,.55)))
     hang(spray_at(sp,t),way,R(1.08,1.42)*(1.08-.18*t),rows=1,droop=.10,fold=R(.12,.34))
  for b in arms:
   a=unit(b.q[-1]-b.q[0]);side=unit(np.cross(a,Y))
   for i in range(2):hang(on(b.q,.2+.4*i),unit(a*R(.3,.9)+side*(1 if i else -1)*R(.6,1.)+Y*R(-.2,.35)),R(1.,1.3),rows=1,fold=R(.1,.3))
  for b in limbs:
   a=unit(b.q[-1]-b.q[0]);side=unit(np.cross(a,Y))
   for i in range(2):hang(on(b.q,.5+.28*i),unit(a*R(.2,.8)+side*(1 if i%2 else -1)*R(.5,1.)+Y*R(-.1,.6)),R(.95,1.25),rows=1,fold=R(.1,.3))
 elif L==2:
  for fan in tree.fans:
   for sp in fan:
    hang(spray_at(sp,.0),level(sp,.5),sp.reach*.94/tall*R(.92,1.08),flat=.9,rows=1,fold=.34)
  for b in arms:hang(on(b.q,.2),unit(b.q[-1]-b.q[0]+Y*R(-.1,.4)),R(.62,.8),flat=1.1,rows=1,fold=.34)
 else:
  for fan in tree.fans:
   for gi,g in enumerate((fan[::2],fan[1::2])):
    sp=g[0];d=unit(sum(q.d for q in g));hang(np.mean([q.p for q in g],0)-d*.15,d,(1.16 if not oak else 1.17)*R(.9,1.08),flat=1.,rows=1,fold=.36)
    if gi==0: hang(spray_at(g[-1],.35),unit(g[-1].side*R(-1,1)+d*.5+Y*R(-.1,.5)),(.78 if not oak else .80)*R(.9,1.1),flat=1.2,rows=1,fold=.36)
 return out

def drapes(tree,oak):
 """Where moss clumps hang: old anchors and uneven clusters along limbs.
 Some boughs stay bare; each cluster carries strands of different lengths."""
 rng=random.Random(44+len(tree.wood));R=rng.uniform;spots=[]
 for g in tree.beards:spots.append((g.p,g.side,g.long,g.host))
 for b in tree.wood:
  if b.order not in (1,2,3):continue
  run=float(np.sum(np.linalg.norm(np.diff(b.q,axis=0),axis=1)));a=unit(b.q[-1]-b.q[0]);n=int(run/(.42 if b.order==3 else .32))
  heavy=R(.15,1.25)
  for i in range(n):
   t=(.16 if b.order==3 else .30)+.82*(i+rng.random())/max(1,n)
   if t>.98 or rng.random()>.62:continue
   root=on(b.q,t)-Y*float(on(b.r,t))*.5
   side=unit(a+np.cross(a,Y)*R(-.85,.85))
   for j in range(rng.randint(2,3)):
    at=root+a*R(-.34,.34)+side*R(-.09,.09)+Y*R(-.06,.06)
    spots.append((at,unit(side+a*R(-.3,.3)),max(.16,R(.18,1.88)*(.38+.62*min(1.7,heavy))),b.id))
 for sp in (s for fan in tree.fans for s in fan):
  if rng.random()<(.26 if not oak else .22):
   at=spray_at(sp,R(.2,.8));side=unit(sp.d+sp.side*R(-1,1))
   for j in range(rng.randint(1,2)):
    spots.append((at+side*R(-.24,.24)+Y*R(-.10,.04),unit(side),max(.16,R(.16,1.35)),-1))
 rng.shuffle(spots);return spots

def moss_cards(tree,oak,L,book):
 page=book['moss']['near'];cells=list(page['cells'].values());w,tall=page['metres'];out=Cards()
 rng=random.Random(91);keep=[1.,.72,.38,.14][L];grow=[1.,1.06,1.30,1.75][L]
 spots=drapes(tree,oak)
 # 40% of clumps remain, each wrapped by three narrow cards around the limb:
 # about 60% of the previous moss area, but real thickness from three sides.
 for i,(at,side,long,_) in enumerate(spots[:max(1,int(len(spots)*keep*.40))]):
  own=((i*.61803399)%1.)
  for turn in (-2.08, 0.0, 2.08):
   cs,sn=math.cos(turn),math.sin(turn)
   sk=unit(side*cs+np.cross(Y,side)*sn)
   face=unit(np.cross(sk,Y)+Y*1e-4)
   cell=cells[rng.randrange(len(cells))]
   wide=w*rng.uniform(.29,.56)*(.48+.44*min(1.,long))*grow
   Lg=long*rng.uniform(.62,1.06)
   curl=rng.uniform(-.35,.35)
   off=side*rng.uniform(-.026,.026)+Y*rng.uniform(-.020,.020)
   out.drape(at+off,sk,face,wide,Lg,cell,own,curl,rows=[4,3,2,1][L],flip=rng.random()<.5)
 return out

def tree_level(tree,oak,L,book,seen,crown):
 wood=Surface()
 for b in tree.wood:
  if b.order==3 and (L==3 or (L==2 and b.id%2)):continue
  tube(wood,b,L,oak)
 wood.calc()
 centre,radii=crown
 return [wood,leaf_cards(tree,oak,L,book).finish(centre,radii,seen),moss_cards(tree,oak,L,book).finish(centre,radii,seen,out=.5,lift=.15,flat=.6)]

def shade_mesh(tree,oak):
 """What casts the tree's shadow: its limbs and solid leaf shapes that let as
 much sun through as the cards do. No texture (maps/photoreal/SprayShade)."""
 rng=random.Random(17);R=rng.uniform;s=Surface()
 # Low boughs near the bole are already inside the shade of the trunk and low
 # fans; leaving them out of the caster keeps their short root shadow from
 # reading as a cut stump on the trunk face.
 for b in tree.wood:
  if b.order<3 and not (b.order==2 and b.q[0][1]<6.8):tube(s,b,3,oak,sides=6 if b.order==0 else 3)
 for fan in tree.fans:
  for sp in fan:
   for i in range(2):
    t=.10+.55*i+R(0,.3);k=-1 if (i+sp.id)%2 else 1
    way=unit(level(sp,t)*R(.5,1.)+sp.side*k*R(.3,1.)+Y*R(-.35,.3));side=unit(np.cross(way,unit(Y+np.array((R(-.8,.8),0,R(-.8,.8))))))
    a=spray_at(sp,t);long=R(.85,1.35);wide=R(.15,.25);c=np.ones(3)
    ix=[s.vert(q,(0,0),c) for q in (a,a+way*long*R(.4,.65)-side*wide,a+way*long,a+way*long*R(.4,.65)+side*wide)]
    s.face(ix[0],ix[1],ix[2]);s.face(ix[0],ix[2],ix[3])
 s.calc();return s

def crown_of(tree,oak,book):
 near=leaf_cards(tree,oak,0,book);mid=np.array(near.mid);fill=book['oak' if oak else 'cypress']['near']['fill'];fill=sum(fill.values())/len(fill)
 centre=np.median(mid,axis=0);return Openness(mid,np.array(near.area)*fill),(centre,np.maximum(np.std(mid,axis=0)*1.9,.5))

def knee_level(L):
 s=Surface()
 q=np.array([v(0,-.19,0),v(.01,-.05,0),v(-.01,.15,.02),v(-.05,.34,.02),v(-.055,.47,.041),v(.008,.62,.042),v(.033,.74,.03),v(.050,.786,.035)])
 r=np.array([.207,.193,.16,.129,.103,.066,.04,.0105]);tube(s,Bough(q,r,0,15),L)
 s.calc();return [s]

class GLB:
    def __init__(self,kind):
        self.buf=bytearray();self.j={'asset':{'version':'2.0','generator':'Caddo bayside grow.py 2.0'},'scene':0,'scenes':[{'name':kind,'nodes':[]}],'nodes':[],'meshes':[],'bufferViews':[],'accessors':[],'materials':[{'name':x,'pbrMetallicRoughness':{'metallicFactor':0.,'roughnessFactor':.87},'doubleSided':x!='Bark'} for x in (('Bark',) if kind=='knee' else ('Bark','Foliage','Beard'))],'extras':{'seed':SEEDS.get(kind,184907),'metres':True,'levels':'Render exactly one of L0-L3, except during complementary dissolve.'}}
    def accessor(self,ar,typ,type_,target,mm=False,normed=False):
        while len(self.buf)%4:self.buf.append(0)
        view=len(self.j['bufferViews']);self.j['bufferViews'].append({'buffer':0,'byteOffset':len(self.buf),'byteLength':ar.nbytes,'target':target}); self.buf.extend(ar.tobytes())
        a={'bufferView':view,'componentType':typ,'count':len(ar),'type':type_}
        if mm:a.update({'min':ar.min(axis=0).tolist(),'max':ar.max(axis=0).tolist()})
        if normed:a['normalized']=True
        self.j['accessors'].append(a);return len(self.j['accessors'])-1
    def add(self,name,ss):
        prim=[]
        for mat,s in enumerate(ss):
            p=np.array(s.p,dtype='<f4');n=np.array(s.n,dtype='<f4');uv=np.array(s.uv,dtype='<f4'); col=np.clip(np.rint(np.array(s.c)[:,:3]*255),0,255).astype('u1'); col=np.column_stack((col,np.full(len(col),255,np.uint8)))
            idx=np.array(s.f,dtype='<u2' if len(p)<=65535 else '<u4').flatten(); att={'POSITION':self.accessor(p,5126,'VEC3',34962,True),'NORMAL':self.accessor(n,5126,'VEC3',34962),'TEXCOORD_0':self.accessor(uv,5126,'VEC2',34962),'COLOR_0':self.accessor(col,5121,'VEC4',34962,normed=True)}
            prim.append({'attributes':att,'indices':self.accessor(idx,5123 if idx.itemsize==2 else 5125,'SCALAR',34963),'material':mat})
        at=len(self.j['meshes']);self.j['meshes'].append({'name':name,'primitives':prim});self.j['nodes'].append({'name':name,'mesh':at});self.j['scenes'][0]['nodes'].append(at)
    def save(self,path):
        while len(self.buf)%4:self.buf.append(0)
        self.j['buffers']=[{'byteLength':len(self.buf)}]; js=json.dumps(self.j,separators=(',',':'),ensure_ascii=True).encode();js+=b' '*(-len(js)%4); full=struct.pack('<4sII',b'glTF',2,28+len(js)+len(self.buf))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(self.buf),b'BIN\0')+self.buf;path.write_bytes(full)


def main():
 a=argparse.ArgumentParser();a.add_argument('--out',type=Path,default=OUT);a.add_argument('--one',choices=[*SEEDS,'knee']);args=a.parse_args();out=args.out
 out.mkdir(parents=True,exist_ok=True);record={};book=json.loads((out/'sprays.json').read_text())
 for id in ([args.one] if args.one else [*SEEDS,'knee']):
  g=GLB(id);tree,oak=skeleton(id) if id!='knee' else (None,False);levels=[];cards=[]
  if tree:seen,crown=crown_of(tree,oak,book)
  for L in range(4):
   parts=tree_level(tree,oak,L,book,seen,crown) if tree else knee_level(L);levels.append([len(s.f) for s in parts]);cards.append([len(s.mid) for s in parts[1:]]);g.add('l%d'%L,parts)
   print(id,L,levels[-1],cards[-1],flush=True)
  if tree:g.add('shade',[shade_mesh(tree,oak)])
  path=out/(id+'.glb');g.save(path)
  record[id]={'seed':SEEDS.get(id,184907),'triangles_bark_foliage_beard':levels,'leaf_and_moss_cards':cards,'host_boughs':len(tree.wood) if tree else 0,'moss_host_anchors':len(tree.beards) if tree else 0,'bytes':path.stat().st_size,'sha256':sha(path)}
 if not args.one:(out/'bake.json').write_text(json.dumps({'generator':'grow.py 2.0','assets':record,'sprays':{q.name:sha(q) for q in sorted(out.glob('*_color.webp'))+sorted(out.glob('*_nt.webp'))}},indent=2)+'\n')
if __name__=='__main__':main()
