#!/usr/bin/env python3
"""Offline original Caddo canopy models. Right-handed Y-up, lengths in metres.
Draw order, bough attachments and shoot cohorts are shared across all four LOD.
Numpy + Pillow only; no session, model download or add-on at runtime."""
from pathlib import Path
from dataclasses import dataclass,field
import argparse,json,struct,math,hashlib,random
import numpy as np
from PIL import Image
HOME=Path(__file__).resolve().parents[4]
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
  root=on(parent.q,.19+.78*t) if parent is not trunk else on(base,.525+.455*t)
  span=(2.15+2.72*math.sin(.15+2.55*t))*R(.86,1.13)
  if oak:span*=1.03
  rise=(.43+(.78+2.36*(1-t))*(1 if oak else .88))*R(.55,1.22)
  if i in (0,3) and not oak:rise*=.43
  sway=R(-.85,.82);j=mix(root,root+d*span+Y*rise,.41)+sway*side*.32-Y*R(.22,.59)
  b=p.branch([root,j,root+d*span*.75+Y*rise*.65+side*sway,root+d*span+Y*rise+side*sway*.86],np.array([1,.76,.43,.10])*R(.12,.23)*(1-.23*t),2)
  for k in range(ns):
   frac=.26+.70*(k+.25)/ns+R(-.037,.038); st=on(b.q,frac);sg=(-1 if k%2 else 1);dv=unit(d*R(.38,.77)+side*sg*R(.63,1.13));spread=R(.83,1.79)*(1-.20*t);lift=R(.26,1.20) if oak else R(-.28,1.12)
   arm=p.branch([st,st+dv*spread*.46+Y*lift*.23,st+dv*spread+Y*lift+d*.15],[.066,.043,.011],3)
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
 geom=([32,14,9,6,4],[22,10,7,4,3],[15,7,5,4,0],[10,4,3,0,0])[L][b.order] if not moss else [5,4,3,3][L]
 if sides:geom=sides
 if not geom:return
 q,r=b.q,b.r;i=b.id
 if L>=2 and len(q)>6:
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

def frond(s,sp,L,oak,scale=1.):
 """Closed bilateral spray whose sawtooth sections follow a curling rachis. The
 folds, not a plane or alpha-test image, expose both the top and the underside."""
 p,d,rt=sp.p,sp.d,sp.side;up=unit(np.cross(d,rt));rt=unit(np.cross(up,d))
 n=(9 if not oak else 7) if L==0 else (5 if L==1 else 3)
 lng=sp.reach*scale;width=sp.wide*scale*(1 if L==0 else .98 if L==1 else .97);ii=sp.id
 pal0,pal1=((48,71,44),(116,144,82)) if not oak else ((39,60,37),(99,126,69))
 pig=mix(lin(pal0),lin(pal1),sp.shade);rows=[]
 begin=s.vert(p,(.51,.99),pig*.66)
 for j in range(n):
  t=(j+.64)/(n+.23);base=p+d*t*lng+up*lng*(.14*math.sin(t*math.pi)-.087*t*t)+rt*(sp.twist*lng*t*t)
  half=math.sin(math.pi*t)**(.70 if oak else .88)*(1.0 if oak else 1.0+.16*(1.-t))
  if oak:half*=.6+.7*t # short water-oak leaves broaden distally; not ground-maples.
  notch=(.80 if oak else .29) if j%2==0 and L<2 else 1.
  rr=rt*width*half;uu=up*(.12+.055*key(ii*4+j))*width*half
  row=[]
  for edge,point in enumerate([base+rr*notch*(.86+.23*key(j+ii))-.33*uu,base+uu+rt*width*.07,base-rr*(1 if j%2==0 else notch)*(.88+.18*key(ii+3*j+.3))-.31*uu,base-.75*uu]):
   row.append(s.vert(point,([(1,.5-t*.44),(.50,.5-t*.44),(0,.5-t*.44),(.48,.5-t*.44)][edge]),pig*(.86+.20*t+.11*(edge==1))))
  rows.append(row)
 end=s.vert(p+d*lng+rt*(sp.twist*lng)-up*lng*.105,(.50,.08),pig*1.10)
 for k in range(4):
  s.face(begin,rows[0][(k+1)%4],rows[0][k]);s.face(end,rows[-1][k],rows[-1][(k+1)%4])
 for a,b in zip(rows,rows[1:]):
  for k in range(4):s.quad(a[k],a[(k+1)%4],b[k],b[(k+1)%4])

def leaflets(s,sp,oak):
 """Actual individual blades on terminal branchlets. Rest of a massive mature crown
 is represented by collective modeled sprays, not by disproportionately enlarged needles."""
 rt,d=sp.side,sp.d;up=unit(np.cross(d,rt));ii=sp.id
 if oak:
  for k in range(4):
   t=.27+.17*k;sense=-1 if k%2 else 1;edge=unit(d*.38+sense*rt*.77+up*(.23-.48*key(ii+k)))
   short=sp.reach*(.085+.042*key(ii+k+.2));pt=sp.p+d*(t*sp.reach)+up*sp.reach*(.14*math.sin(t*math.pi)-.087*t*t)+rt*(sp.twist*sp.reach*t*t)
   frond(s,Spray(pt,edge,unit(np.cross(up,edge)),short,short*.30,key(ii+k+.3)*.13,sp.shade,k+ii),1,True)
 else:
  # Each feathered terminal is a branchlet with ALTERNATE linear leaves appearing
  # in two ranks (not paired pine needles). Real blades 12–23mm at unit scale.
  scale=sp.reach;start=sp.p+d*scale*.84+up*scale*.002+rt*sp.twist*scale*.69
  stalk=unit(d*.62+rt*(.54 if ii%2 else -.54)+up*.03);lat=unit(np.cross(up,stalk));lng=.129
  # Correct attachment: primary spray at t=.84 has this actual centre.
  t=.84;start=sp.p+d*(t*scale)+up*scale*(.14*math.sin(t*math.pi)-.087*t*t)+rt*(sp.twist*scale*t*t)
  tube(s,Bough(np.array([start,start+stalk*lng]),np.array([.0018,.0007]),4,ii),0,False,True)
  pig=mix(lin((54,83,44)),lin((111,142,73)),sp.shade)
  for k in range(11):
   point=start+stalk*lng*((k+.5)/12.);sign=-1 if k%2 else 1
   leaf=unit(stalk*(.30+.15*k/11)+sign*lat+up*(.10*math.sin(k)));lm=.012+.011*key(ii*11+k)
   radial=unit(np.cross(leaf,up));up2=unit(np.cross(leaf,radial));mid=point+leaf*lm*.41;ring=[]
   for v2 in [radial*.00115,up2*.00051,-radial*.00115,-up2*.00042]:
    ring.append(s.vert(mid+v2,(.5,.38),pig))
   a=s.vert(point,(.45,.8),pig*.82);b=s.vert(point+leaf*lm,(.5,.1),pig*1.12)
   for j in range(4):
    s.face(a,ring[(j+1)%4],ring[j]);s.face(b,ring[j],ring[(j+1)%4])

def canopy(s,fan,L,oak):
 if L<3:
  for sp in fan:
   frond(s,sp,L,oak)
   # Off-axis branchlets break the sweep into several depths, not a solid mound.
   for j in range(3 if L<2 else 1):
    side=(-1 if (sp.id+j)%2 else 1);t=.27+.27*j;up=unit(np.cross(sp.d,sp.side));p=sp.p+sp.d*(t*sp.reach)+up*sp.reach*(.14*math.sin(t*math.pi)-.087*t*t)+sp.side*sp.twist*sp.reach*t*t
    d=unit(sp.d*.52+side*sp.side*.78+up*(.15-.28*key(sp.id+j)));rt=unit(np.cross(up+side*.24*sp.side,d))
    child=Spray(p,d,rt,sp.reach*(.54 if not oak else .65),sp.wide*(.52 if not oak else .68),sp.twist*.6,sp.shade,sp.id*7+j)
    frond(s,child,min(2,L+1),oak)
   if L==0 and sp.id%3==0:leaflets(s,sp,oak)


def compact(s,fan,L,oak):
 # Real non-coplanar point clouds of the same leafy terminal shoots. Radial
 # support follows the asymmetric authored tips, not a sphere around the crown.
 groups=[[q] for q in fan] if L==2 else [fan[::2],fan[1::2]]
 for group in groups:
  src=Surface()
  for q in group:
   frond(src,q,2,oak)
   for j in range(3):
    side=-1 if (q.id+j)%2 else 1;t=.27+.27*j;up=unit(np.cross(q.d,q.side))
    p=q.p+q.d*(t*q.reach)+up*q.reach*(.14*math.sin(t*math.pi)-.087*t*t)+q.side*q.twist*q.reach*t*t
    d=unit(q.d*.52+side*q.side*.78+up*(.15-.28*key(q.id+j)));rt=unit(np.cross(up+side*.24*q.side,d))
    frond(src,Spray(p,d,rt,q.reach*(.54 if not oak else .65),q.wide*(.52 if not oak else .68),q.twist*.6,q.shade,q.id*7+j),2,oak)
  xyz=np.asarray(src.p);mid=(xyz.min(axis=0)+xyz.max(axis=0))*.5;q=xyz-mid;_,e=np.linalg.eigh(q.T@q);d=e[:,2];rt=e[:,1]
  if np.dot(d,group[-1].d)<0:d=-d
  if rt[np.argmax(abs(rt))]<0:rt=-rt
  n=unit(np.cross(d,rt));uv=np.column_stack((q@d,q@rt));height=q@n;ext=np.max(np.abs(uv),axis=0).clip(.001)
  nr=8 if L==2 else 6; dirs=np.column_stack((np.cos(np.arange(nr)*TAU/nr),np.sin(np.arange(nr)*TAU/nr)))
  # Elliptic support over actual convex extremities; notches between outer tips.
  rng=key(group[0].id+.34); norm=uv/ext;ring=[]
  pg=mix(lin((45,69,42)),lin((112,141,78)),np.mean([q.shade for q in group]))
  k0=group[0].id
  for j,way in enumerate(dirs):
   radius=max(.1,np.quantile(norm@way,.983));gain=(1.20 if L==2 else 1.25)*(1 if j%2==0 else .84+.11*key(k0+j))
   loc=way*radius*ext*gain
   ring.append(s.vert(mid+d*loc[0]+rt*loc[1]+n*(key(k0*3+j)-.5)*np.ptp(height)*.16,(.5+.47*way[0],.5+.46*way[1]),pg*(.89+.18*key(j+4*k0))))
  top=s.vert(mid+n*np.quantile(height,.988),(0.48,.45),pg*1.12);bot=s.vert(mid+n*np.quantile(height,.012),(.50,.48),pg*.81)
  for j in range(nr):s.face(top,ring[j],ring[(j+1)%nr]);s.face(bot,ring[(j+1)%nr],ring[j])

def hanging(k,L):return not ((L==3 and k%4!=1) or (L==2 and k%3!=1))

def moss(s,g,L):
 # Clumped, split, bowing Tillandsia stems; no vertical quads. All secondary
 # cords start inside a primary cord; a primary penetrates the precise curved host limb.
 k=g.id;tall=g.long;start=g.p
 if not hanging(k,L):return
 nx=3 if L==0 else 2 if L==1 else 2 if L==2 else 1
 for i in range(nx):
  sway=h((k*.93+i*2.39996)%TAU);spread=g.spread*(.52+.88*key(k*7+i));ff=.64+.32*key(k+21*i);rad=(.0155 if L<2 else .022 if L==2 else .031)*(1.14 if i==0 else 1.)
  q=[start]
  for j in range(1,8 if L<2 else 5 if L==2 else 4):
   f=j/(7 if L<2 else 4 if L==2 else 3)
   q.append(start-Y*(tall*ff*f)+sway*spread*(.52*math.sin(f*math.pi*2+i*.25)*f+f*.72)+g.side*spread*.70*math.sin(f*8+k*.33)*f)
  b=Bough(np.asarray(q),np.array([mix(rad,rad*.26,n/(len(q)-1)) for n in range(len(q))]),2,k*40+i)
  tube(s,b,L,moss=True)
  for j in range(2 if L<2 else 0):
   off=on(b.q,.29+.31*j);side=h(k+.91+i*1.48+j*1.77);ln=tall*(.14+.21*key(4*k+i+j));end=off-Y*ln+side*spread*.35
   tube(s,Bough(np.asarray([off,off-Y*ln*.37+side*spread*.42,end]),np.array([rad*.64,rad*.46,rad*.19]),2,k*217+i*3+j),L,moss=True)

def tree_level(tree,oak,L):
 parts=[Surface(),Surface(),Surface()]
 retained={}
 for g in tree.beards:
  if hanging(g.id,L):
   retained[g.host]=max(g.t,retained.get(g.host,0.))
   host=tree.wood[g.host]
   assert np.linalg.norm(g.p-on(host.q,g.t)) < float(on(host.r,g.t))*.43, 'moss root must lie inside its actual supporting bough'
 for b in tree.wood:
  skip_arm=b.order==3 and (L==3 or (L==2 and b.id%2))
  if skip_arm:
   if b.id in retained:
    # Truncate the *same* curved arm just past the last surviving suspension
    # point. Never leave a far bromeliad hanging from an eliminated branch.
    t=min(1.,retained[b.id]+.045);ix=int(t*(len(b.q)-1))
    q=np.concatenate((b.q[:ix+1],on(b.q,t)[None,:]));r=np.append(b.r[:ix+1],on(b.r,t))
    tube(parts[0],Bough(q,r,3,b.id),L,oak,sides=4)
   continue
  tube(parts[0],b,L,oak)
 for fan in tree.fans:
  (canopy if L<2 else compact)(parts[1],fan,L,oak)
 for beard in tree.beards:moss(parts[2],beard,L)
 for part in parts:part.calc()
 return parts

def knee_level(L):
 s=Surface()
 q=np.array([v(0,-.19,0),v(.01,-.05,0),v(-.01,.15,.02),v(-.05,.34,.02),v(-.055,.47,.041),v(.008,.62,.042),v(.033,.74,.03),v(.050,.786,.035)])
 r=np.array([.207,.193,.16,.129,.103,.066,.04,.0105]);tube(s,Bough(q,r,0,15),L)
 s.calc();return [s]

class GLB:
    def __init__(self,kind):
        self.buf=bytearray();self.j={'asset':{'version':'2.0','generator':'Caddo bayside grow.py 1.0'},'scene':0,'scenes':[{'name':kind,'nodes':[]}],'nodes':[],'meshes':[],'bufferViews':[],'accessors':[],'materials':[{'name':x,'pbrMetallicRoughness':{'metallicFactor':0.,'roughnessFactor':.87},'doubleSided':False} for x in (('Bark',) if kind=='knee' else ('Bark','Foliage','Beard'))],'extras':{'seed':SEEDS.get(kind,184907),'metres':True,'levels':'Render exactly one of L0-L3, except during complementary dissolve.'}}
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
 # Fine cuticle ridges & fine trichome/cuticle roughness. No alpha or silhouettes.
 y,x=np.mgrid[:256,:256];u=x/256.;v=y/256.;rng=np.random.default_rng(184913)
 n=rng.normal(0,1,u.shape);fine=.48*np.sin(2*math.pi*(u*19+.11*np.sin(2*math.pi*v*3)))+.21*np.cos(2*math.pi*(u*43+v*2))+.03*n
 co=204+10*fine+4*np.sin(2*math.pi*(v*3+u))+2*n
 dy,dx=np.gradient(fine);N=np.stack((-dx*1.28,-dy*1.28,np.ones_like(u)),-1);N/=np.linalg.norm(N,axis=2)[:,:,None]
 rough=np.clip(195+10*fine+2*n,0,255)
 for nm,arr in [('tissue_diff',np.stack((co,co*.995,co*.954),-1)),('tissue_nra',np.stack((N[:,:,0]*127.5+127.5,N[:,:,1]*127.5+127.5,rough),-1))]:
  Image.fromarray(np.round(arr).clip(0,255).astype('uint8')).save(out/(nm+'.webp'),lossless=True,method=6)
def main():
 a=argparse.ArgumentParser();a.add_argument('--out',type=Path,default=OUT);a.add_argument('--one',choices=[*SEEDS,'knee']);args=a.parse_args();out=args.out
 out.mkdir(parents=True,exist_ok=True);tissue(out);record={}
 for id in ([args.one] if args.one else [*SEEDS,'knee']):
  g=GLB(id);tree,oak=skeleton(id) if id!='knee' else (None,False);levels=[]
  for L in range(4):
   parts=tree_level(tree,oak,L) if tree else knee_level(L);levels.append([len(s.f) for s in parts]);g.add(L,parts)
   print(id,L,levels[-1],flush=True)
  path=out/(id+'.glb');g.save(path)
  record[id]={'seed':SEEDS.get(id,184907),'triangles_bark_foliage_beard':levels,'host_boughs':len(tree.wood) if tree else 0,'moss_host_anchors':len(tree.beards) if tree else 0,'retained_moss_roots_each_lod':[sum(hanging(b.id,L) for b in tree.beards) for L in range(4)] if tree else [0]*4,'retained_host_limbs_each_lod':[len({b.host for b in tree.beards if hanging(b.id,L)}) for L in range(4)] if tree else [0]*4,'max_moss_host_offset_m':round(max((np.linalg.norm(b.p-on(tree.wood[b.host].q,b.t)) for b in tree.beards),default=0),3) if tree else 0,'bytes':path.stat().st_size,'sha256':sha(path)}
 if not args.one:(out/'bake.json').write_text(json.dumps({'generator':'grow.py 1.0','assets':record,'tissue':{n:sha(out/(n+'.webp')) for n in ('tissue_diff','tissue_nra')}},indent=2)+'\n')
if __name__=='__main__':main()
