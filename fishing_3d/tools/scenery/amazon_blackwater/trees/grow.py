#!/usr/bin/env python3
"""Neo-tropical species, distance-corresponding axes and actual individual leaves.
Original authored skeletons/geometry, offline deterministic glTF 2.0, units metres."""
from pathlib import Path
import argparse,json,math,struct,hashlib,zlib,base64
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[4]; OUT=ROOT/'assets/photoreal/amazon_blackwater/trees'
TAU=math.tau
def v(x,y,z):return np.array([x,y,z],float)
Y=v(0,1,0);X=v(1,0,0)
def hd(a):return v(math.cos(a),0,math.sin(a))
def unit(x):return x/max(np.linalg.norm(x),1e-14)
def mix(a,b,t):return (1-t)*a+t*b
def rnd(k):
 n=(int(k)*747796405+2891336453)&0xffffffff;n=(((n>>((n>>28)+4))^n)*277803737)&0xffffffff;return ((n>>22)^n)/4294967296.
def on(q,t):
 w=min(len(q)-1.0000001,max(0.,t)*(len(q)-1));j=int(w);return mix(q[j],q[j+1],w-j)
def lin(c):
 c=np.array(c)/255.;return np.where(c>.04045,((c+.055)/1.055)**2.4,c/12.92)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
SEED={'mata_crown':601501,'igapo_single':601521,'igapo_compound':601523,'kapok_crown':601529,'acai_frond':601531,'mata_stem':601541,'igapo_stem':601543,'kapok_stem':601547,'acai_stem':601553,'support':601557}
class Surface:
 def __init__(self):self.p=[];self.n=[];self.uv=[];self.c=[];self.f=[]
 def vert(self,p,uv,c):
  i=len(self.p);self.p.append(p);self.uv.append(uv);self.c.append(c);return i
 def face(self,a,b,c):self.f.append((a,b,c))
 def quad(self,a,b,c,d):self.face(a,b,c);self.face(b,d,c)
 def calc(self):
  if not self.p:return
  a=np.asarray(self.p);f=np.asarray(self.f);tri=np.cross(a[f[:,1]]-a[f[:,0]],a[f[:,2]]-a[f[:,0]]);trilen=np.linalg.norm(tri,axis=1);ntri=tri/np.maximum(trilen[:,None],1e-16)
  # Compound leaflets share their physical petiole, not its optical normal.
  # Stem UV seams should be welded; independent organs' surfaces should not.
  if hasattr(self,'organs'):ids=np.arange(len(a))
  else:_,ids=np.unique(a.astype('<f4'),axis=0,return_inverse=True)
  n=np.zeros((max(ids)+1,3))
  for k in range(3):
   d1=a[f[:,(k+1)%3]]-a[f[:,k]];d2=a[f[:,(k+2)%3]]-a[f[:,k]];theta=np.arctan2(trilen,(d1*d2).sum(axis=1));np.add.at(n,ids[f[:,k]],ntri*theta[:,None])
  self.n=n[ids]/np.maximum(np.linalg.norm(n[ids],axis=1)[:,None],1e-14)

def pipe(s,q,r,sides,col=(.86,.86,.83),shift=0.,material_repeat=1.5):
 """Closed, outward, textured sweep along the indexed path. Authored curve→capped shell."""
 q=np.asarray(q);r=np.asarray(r);rings=[];old=None;travel=0.;worldcirc=max(1,round(TAU*r[0]/material_repeat))
 for j,pt in enumerate(q):
  tan=unit(q[min(j+1,len(q)-1)]-q[max(0,j-1)])
  ref=(unit(np.cross(tan,Y if abs(tan[1])<.91 else X)) if old is None else unit(old-tan*np.dot(tan,old)));z=unit(np.cross(tan,ref));old=ref
  if j:travel+=np.linalg.norm(pt-q[j-1])
  rr=[]
  for k in range(sides+1):
   a=(k%sides)*TAU/sides;rib=1+.045*math.sin(3*a+shift)*math.cos(j*.17)+.023*math.cos(5*a+shift*.67)
   rr.append(s.vert(pt+(ref*math.cos(a)+z*math.sin(a))*r[j]*rib,(k/sides*worldcirc,1-travel/material_repeat),np.array(col)*(.97+.03*math.cos(a+shift))))
  rings.append(rr)
 for a,b in zip(rings,rings[1:]):
  for k in range(sides):s.quad(a[k],a[k+1],b[k],b[k+1])
 for idx in (0,-1):
  c=s.vert(q[idx],(.5,.5),col);ring=rings[idx]
  for k in range(sides):
   s.face(c,ring[k+1],ring[k]) if idx==0 else s.face(c,ring[k],ring[k+1])

def mark(s,start,first,bud,tag):
 if not hasattr(s,'organs'):s.organs=[];s.anchor={}
 s.organs.append((tag,len(s.p)-start,len(s.f)-first));s.anchor[tag]=bud
def leaf(s,p,d,wing,length,width,pig,lv,tag,yaw=.0):
 """Each organ is a separate positive-volume folded blade along an anatomical shoot.
 UV2 and two typed colour channels store its displacement from its OWN petiole, so crown scaling
 does not scale a 2cm compound leaflet into a different species."""
 d=unit(d);r=unit(wing-d*np.dot(wing,d));u=unit(np.cross(d,r));st=len(s.p);nf=len(s.f);l=length;w=width*.5
 # Slightly drooping, ridged midrib; keep its real length at every LOD.
 if lv==0:ts=(.15,.39,.66,.84);sides=4
 elif lv==1:ts=(.25,.58,.80);sides=4
 elif lv==2:ts=(.46,);sides=4
 else:ts=(.46,);sides=3
 if lv==3:
  # Small folded tetra retains physical length, asymmetric width and positive
  # thickness. Four triangles buy enough *actual* outer leaves for the far crown.
  q=[p,p+d*l*.43+r*w+u*w*.11,p+d*l+u*.51*w+r*yaw*w,p+d*l*.57-r*w*.92+u*w*.55]
  cells=[s.vert(q[j],[(.5,.97),(.96,.58),(.49,.02),(.05,.51)][j],pig*[.79,1.04,1.13,.82][j]) for j in range(4)]
  center=np.mean(q,axis=0)
  for a,b,c in [(0,1,2),(0,2,3),(0,3,1),(1,3,2)]:
   if np.dot(np.cross(q[b]-q[a],q[c]-q[a]),(q[a]+q[b]+q[c])/3-center)<0:b,c=c,b
   s.face(cells[a],cells[b],cells[c])
  mark(s,st,nf,p,tag);return
 start=s.vert(p,(.51,.97),pig*.79);rings=[]
 for t in ts:
  half=w*math.sin(math.pi*min(1.,t*1.10))**.77
  curl=(.57*t*t-.34*math.sin(t*math.pi))*w;mid=p+d*l*t+r*yaw*w*t*t+u*curl
  ridge=min(.19*w,.075*l);offs=[r*half-u*ridge*.15,u*ridge,-r*half-u*ridge*.15,-u*ridge*.68] if sides==4 else [r*half-u*ridge*.23,u*ridge,-r*half-u*ridge*.23]
  rings.append([s.vert(mid+off,((.98,.52,.02,.48)[k],.96-.91*t),pig*((.94,1.1,.83,.72)[k])*(.94+.12*t)) for k,off in enumerate(offs)])
 end=s.vert(p+d*l+u*.51*w+r*yaw*w,(.49,.02),pig*1.13)
 for k in range(sides):s.face(start,rings[0][(k+1)%sides],rings[0][k]);s.face(end,rings[-1][k],rings[-1][(k+1)%sides])
 for a,b in zip(rings,rings[1:]):
  for k in range(sides):s.quad(a[k],a[(k+1)%sides],b[k],b[(k+1)%sides])
 mark(s,st,nf,p,tag)
def branch(s,q,r,lvl,order,seed):
 # Ordered anatomy is stable. At long distance use a solid tapered connection
 # rather than a floating leaf or a fully collapsed strip.
 q=np.asarray(q);r=np.asarray(r)
 if lvl==3 and order>=2:
  a=q[0];b=q[-1];ax=unit(b-a);u=unit(np.cross(ax,Y if abs(ax[1])<.91 else X));z=unit(np.cross(ax,u));mid=on(q,.47);rad=r[0]
  p=[a,mid+u*rad+z*rad*.48,b,mid-u*rad+z*rad*.63];ctr=np.mean(p,axis=0);vi=[s.vert(pt,(.22+.18*j,.7 if j!=2 else .04),(.78,.79,.73)) for j,pt in enumerate(p)]
  for a,b,c in [(0,1,2),(0,2,3),(0,3,1),(1,3,2)]:
   if np.dot(np.cross(p[b]-p[a],p[c]-p[a]),(p[a]+p[b]+p[c])/3-ctr)<0:b,c=c,b
   s.face(vi[a],vi[b],vi[c])
  return
 n=([12,8,5,4],[10,6,4,3],[8,4,3,3],[6,3,3,3])[lvl][order]
 if lvl>=2 and len(q)>=4 and order:ids=[0,len(q)//2,len(q)-1];q=q[ids];r=r[ids]
 if lvl==3 and order>=2:q=q[[0,-1]];r=r[[0,-1]]
 pipe(s,q,r,n,shift=rnd(seed)*TAU)
def csel(i,n,lvl,max_n):
 # Even retention, includes tip and base. Lower-level cohort is always a subset.
 if lvl==0:return True
 for levels in range(1,lvl+1):
  if i not in sorted(set(int(round(j*(n-1)/max(1,max_n[levels]-1))) for j in range(max_n[levels]))) and levels==1:return False
 # Explicit nested subsets defined by nearest retained indices.
 sel=list(range(n))
 for levels in range(1,lvl+1):
  m=min(max_n[levels],len(sel));ind=[len(sel)-1] if m==1 else sorted(set(int(round(j*(len(sel)-1)/(m-1))) for j in range(m)));sel=[sel[t] for t in ind]
 return i in sel
def crown(name,level):
 wood,fol=Surface(),Surface();key=SEED[name];broad=name=='mata_crown';ig=name.startswith('igapo');compound=name=='igapo_compound';kap=name=='kapok_crown'
 H=15. if broad else 6. if ig else 12.;span=5.1 if broad else 3.8 if ig else 6.3
 nmain=15 if broad else 12 if compound else 13; ns=3 if compound or kap else 5;nw=2 if compound else 3 if kap else 4;leaves_per_twig=2 if compound or kap else 4
 # Crowns for the tall tier/wet tree/ceiba are actual branch modules, not
 # mini-trees with a trunk dangling below each incoming attachment.
 r0=.44 if broad else .245 if ig else .34;lo=.36*H if broad else .0
 for j in range(nmain):
  if not csel(j,nmain,level,[nmain,nmain,12,9]):continue
  k=j*1709+key;u=j/(nmain-1);a=j*2.399963+rnd(k+3)*.77;t=hd(a);s=hd(a+math.pi/2)
  reach=span*(.52+.52*math.sin(.37+2.55*u))*(.82+.29*rnd(k+5))
  if broad:
   start=Y*(lo+u*H*.49);tip=start+t*reach+Y*(H*(.21-.10*u))
  else:
   start=Y*(u*H*.50);tip=start+t*reach+Y*H*(.46-.07*u)
  sw=(rnd(k+7)-.5)*reach*.41
  q=np.array([start,start+t*reach*.34+s*sw*.28+Y*(tip[1]-start[1])*.20,start+t*reach*.72+s*sw+Y*(tip[1]-start[1])*.59,tip+s*sw*.63])
  branch(wood,q,r0*(1-.48*u)*np.array([1.,.78,.46,.045]),level,1,k)
  for g in range(ns):
   if not csel(g,ns,level,[ns,ns,3,2 if compound or kap else 3]):continue
   sk=k+41*g;frac=.25+.66*(g+.2)/ns;st=on(q,frac);sign=1. if g%2 else -1.
   d=unit(t*(.35+.37*rnd(sk))+s*sign*(.75+.25*rnd(sk+2))+Y*(.12+.32*rnd(sk+4)))
   ext=(.70+.57*rnd(sk+10))*(1.75 if broad else 1.32 if ig else 1.85);side=unit(np.cross(Y,d))
   sec=np.array([st,st+d*ext*.48+Y*.16,st+d*ext+side*.19*(rnd(sk+11)-.5)])
   branch(wood,sec,np.array([.080,.051,.009])*(1.13 if broad else .78),level,2,sk)
   for b in range(nw):
    if not csel(b,nw,level,[nw,3,2,1 if compound or kap else 2]):continue
    bk=sk*8+b; root=on(sec,.24+.70*b/max(1,nw-1));sg=-1 if b%2 else 1
    way=unit(d*.57+side*sg*(.59+.24*rnd(bk))+Y*(.30-.48*rnd(bk+2)));right=unit(np.cross(Y,way))
    ll=(.44+.43*rnd(bk+7))*(1.25 if broad or kap else .84);twig=np.array([root,root+way*ll*.53+Y*.095,root+way*ll+right*(rnd(bk+4)-.5)*.10])
    branch(wood,twig,[.024,.014,.003],level,3,bk)
    # Palette is real-dark underside and olive/sunlit upper leaves, not a green recolour filter.
    tone0=(42,65,44) if not compound else (44,70,44);tone1=(111,143,76) if not broad else (103,132,74)
    tone=mix(lin(tone0),lin(tone1),.12+.33*rnd(bk+502)+.25*u+.17*b/nw)
    for n in range(leaves_per_twig):
     if not csel(n,leaves_per_twig,level,[leaves_per_twig,leaves_per_twig,2 if compound or kap else 3,1 if compound or kap else 3]):continue
     base=on(twig,.20+.77*n/max(1,leaves_per_twig-1));idx=(((j*ns+g)*nw+b)*4+n)*32;seed=bk*29+n
     phase=(-1 if n%2 else 1);ax=unit(way*.43+right*phase*(.76+.22*rnd(seed))+Y*(.18-.50*rnd(seed+9)));rt=unit(np.cross(Y,ax)+Y*(rnd(seed+3)-.5)*.72)
     if compound:
      # Pairs on a slender rachis (10--15 per side in the referenced flora).
      N=10+int(rnd(seed+51)*5);reach=.125+.065*rnd(seed+8)
      st1=base+ax*reach+Y*.005
      pipe(wood,[base,st1],[.0026,.0008],3,shift=rnd(seed),material_repeat=.3)
      for ij in range(N):
       if not csel(ij,N,level,[N,8,5,3]):continue
       at=mix(base,st1,.09+.87*ij/(N-1))
       for sideid in range(2):
        if level==3 and sideid!=ij%2:continue
        sg=1 if sideid else -1;vv=unit(ax*.35+rt*sg+Y*(.09-.17*rnd(seed+ij)))
        leaf(fol,at,vv,unit(np.cross(Y,vv)),.019+.012*rnd(seed+ij*3),.0049+.0035*rnd(seed+ij*3+1),tone*(.94+.12*rnd(seed+ij)),level,idx+2*ij+sideid,.15*(rnd(seed+ij)-.5))
     elif kap:
      # Five to seven distinct leaves meet one terminal point on a real stalk.
      pet=.10+.080*rnd(seed+13);nexus=base+ax*pet;pipe(wood,[base,nexus],[.0042,.0014],3,material_repeat=.5)
      for h in range(7):
       if not csel(h,7,level,[7,5,3,3]):continue
       ang=(h-3)*.50;ld=unit(ax*math.cos(ang)+rt*math.sin(ang)+Y*.14*math.sin(ang*1.3));lr=unit(np.cross(Y,ld));factor=1-.16*abs(h-3)/3
       leaf(fol,nexus,ld,lr,(.105+.067*rnd(seed+h+5))*factor,.029+.015*rnd(seed+h+9),tone*(.93+.12*rnd(seed+h)),level,idx+h,.16*(rnd(seed+h)-.5))
     else:
      leaf(fol,base,ax,rt,(.125+.078*rnd(seed+5)) if broad else (.088+.104*rnd(seed+5)),(.047+.030*rnd(seed+8)) if broad else (.031+.029*rnd(seed+8)),tone,level,idx,.25*(rnd(seed+10)-.5))
 # Actual wood along crown's central branching spine, not a detached ground stem.
 # Broad crown is exactly bole-coaxial at its lowest fork. Other modules start at their sourced canopy anchor.
 high=.89*H if broad else .55*H
 pipe(wood,[Y*lo,Y*(lo+(high-lo)*.45),Y*high],[r0*1.08,r0*.64,.031],max(5,10-level*2))
 return [wood,fol]
def trunk(name,l):
 s=Surface();sp=SEED[name]
 if name=='mata_stem':
  yy=[-.25,0.,.27,.83,1.6,3.5,5.4,8.1,10.6,13.0];rr=[.69,.65,.53,.45,.41,.36,.32,.235,.142,.040];q=[Y*y for y in yy]
 elif name=='igapo_stem':
  yy=[-5.0,-2.15,-.58,.03,.63,2.6,4.9,7.4,9.8];rr=[.70,.59,.5,.445,.362,.314,.264,.204,.082];q=[Y*y+v(.13*math.sin(y*.56)*min(1,abs(y*.31)),0,.18*math.sin(y*.38)*min(1,abs(y*.28))) for y in yy]
 elif name=='kapok_stem':
  yy=[-.25,0,.7,1.7,3.1,5.3,9.5,17.,25.,30.,35.,40.];rr=[2.12,2.03,1.81,1.58,1.36,1.22,1.13,1.04,.99,.84,.64,.31];q=[Y*y+v(.10*math.sin(y*.13),0,.13*math.sin(y*.14)) for y in yy]
 elif name=='acai_stem':
  yy=[0,.34,.78,1.45,2.4,3.8,5.1,6.6,7.85,8.8,9.5,10];rr=[.169,.155,.146,.139,.129,.123,.12,.118,.119,.118,.090,.053];q=[Y*y+v(.042*math.sin(math.pi*y/10),0,.027*math.sin(TAU*y/10)) for y in yy]
 else:yy=[0,.31,.72,1.];rr=[.26,.185,.104,.032];q=[Y*y for y in yy]
 keep=list(range(len(q)))
 if l>=2 and len(q)>5:keep=sorted(set([0,1,len(q)-1]+list(range(2,len(q)-1,2 if l==2 else 3))))
 q=[q[i] for i in keep];rr=[rr[i] for i in keep]
 pipe(s,q,rr,([32,22,14,9] if name=='kapok_stem' else [18,12,8,6] if name!='support' else [10,7,5,4])[l],shift=rnd(sp))
 return [s]
def palm(l):
 s,fol=Surface(),Surface();N=61;seed=SEED['acai_frond']; q=[]
 def mid(t):return v(.11*math.sin(math.pi*t)*math.sin(.4+t*2.1),-3.62*t,.69*t*t-.49*math.sin(t*math.pi))
 for t in np.linspace(0,1,[22,13,8,5][l]):q.append(mid(t))
 pipe(s,q,[.033*(1-t)**.77+.0037 for t in np.linspace(0,1,len(q))],[7,5,4,3][l],(.68,.74,.46),material_repeat=.60)
 for j in range(N):
  if not csel(j,N,l,[61,41,21,11]):continue
  for i in range(2):
   sg=1 if i else -1;k=2*j+i;t=.038+.937*(j+.13*i)/(N-1);p=mid(t);h=math.sin(math.pi*t)**.55
   # In the authored frond frame +Z droops after its 78--122° crown pitch.
   vv=unit(v(sg*(.69+.21*h),-.24-.44*t,.08+.45*h+.12*rnd(seed+k)));rr=unit(v(.18*sg,1.,.20+ .2*rnd(k)))
   if l==0:
    vv=unit(vv+v(0,0,.08*(rnd(k)-.5)))
   length=(.18+.64*h)*(.94+.08*rnd(seed+k+1));width=.009+.011*h
   col=mix(lin((39,69,43)),lin((100,133,65)),.23+.39*t+.22*rnd(seed+k+3))
   leaf(fol,p,vv,rr,length,width,col,l,k,.14*(rnd(k+78)-.5))
 return [s,fol]
class Gltf:
 def __init__(self,name):
  self.buf=bytearray(); self.g={'asset':{'version':'2.0','generator':'Anavilhanas grow.py 1.0'},'scene':0,'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'materials':[{'name':k,'pbrMetallicRoughness':{'roughnessFactor':.88,'metallicFactor':0},'doubleSided':False} for k in ('Bark','Foliage')],'bufferViews':[],'accessors':[],'extras':{'seed':SEED[name],'units':'metres'}}
 def arr(self,data,dtype,tc,size,target,mins=False,normalized=False):
  while len(self.buf)%4:self.buf.append(0)
  a=np.asarray(data,dtype=dtype);iv=len(self.g['bufferViews']);self.g['bufferViews'].append({'buffer':0,'byteOffset':len(self.buf),'byteLength':a.nbytes,'target':target});self.buf.extend(a.tobytes());d={'bufferView':iv,'componentType':tc,'count':len(a),'type':size}
  if mins:d.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
  if normalized:d['normalized']=True
  self.g['accessors'].append(d);return len(self.g['accessors'])-1
 def level(self,i,surfaces):
  primitives=[]
  for mat,s in enumerate(surfaces):
   s.calc();assert len(s.f) and len(s.p)
   p=np.asarray(s.p,dtype='<f4');idx=np.asarray(s.f).reshape(-1);cols=np.asarray(s.c);extra={};aa=np.ones(len(p));at={'POSITION':self.arr(p,'<f4',5126,'VEC3',34962,True),'NORMAL':self.arr(s.n,'<f4',5126,'VEC3',34962),'TEXCOORD_0':self.arr(s.uv,'<f4',5126,'VEC2',34962)}
   if mat==1:
    # High precision (half texcoord space + exact float alpha). This is an
    # opaque surface at all times; alpha is purely metric displacement data.
    org=np.concatenate([np.repeat(s.anchor[tag][None,:],nv,axis=0) for tag,nv,_ in s.organs]);d=p-org
    # UV2 stores X,Y in metres (well inside half-float range on import).
    # Split Z into 16 bits over B/A of COLOR_0: 30.5 micrometres at worst.
    # No coarse 8-bit correction may invert a thin sub-centimetre leaf.
    at['TEXCOORD_1']=self.arr(d[:,0:2],'<f4',5126,'VEC2',34962)
    z=np.rint((np.clip(d[:,2],-1,1)*.5+.5)*65534).astype(np.int32);cols=cols.copy();cols[:,2]=(z//256)/255.;aa=(z%256)/255.
    tab=np.asarray(s.organs,dtype='<u4');extra={'botanical_units':base64.b64encode(zlib.compress(tab.tobytes(),9)).decode(),'encoding':'u32le id,vertex_count,triangle_count; zlib-base64'}
   at['COLOR_0']=self.arr(np.column_stack((cols,aa)).clip(0,1)*255+.5,'u1',5121,'VEC4',34962,normalized=True)
   ix=self.arr(idx,'<u2' if len(p)<65536 else '<u4',5123 if len(p)<65536 else 5125,'SCALAR',34963);prim={'material':mat,'attributes':at,'indices':ix}
   if extra:prim['extras']=extra
   primitives.append(prim)
  self.g['meshes'].append({'name':'l%d'%i,'primitives':primitives});self.g['nodes'].append({'name':'l%d'%i,'mesh':i});self.g['scenes'][0]['nodes'].append(i)
 def save(self,path):
  while len(self.buf)%4:self.buf.append(0)
  self.g['buffers']=[{'byteLength':len(self.buf)}];h=json.dumps(self.g,separators=(',',':')).encode();h+=b' '*(-len(h)%4)
  path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(h)+len(self.buf))+struct.pack('<I4s',len(h),b'JSON')+h+struct.pack('<I4s',len(self.buf),b'BIN\0')+self.buf)
def tissue(out):
 y,x=np.mgrid[:256,:256];xx=(x-127.5)/127.5;yy=y/256.;grain=np.random.default_rng(601583).normal(0,1,yy.shape)
 mid=np.exp(-(xx/.028)**2)*.9;veins=np.exp(-(np.sin((yy*10+abs(xx)*1.96)*math.pi)/.23)**2)*np.exp(-abs(xx)*1.9)
 relief=.19*veins+.70*mid+.018*grain+.035*np.sin(61*xx+yy*31)
 gy,gx=np.gradient(relief);norms=np.stack((-gx*3.8,gy*3.8,np.ones_like(yy)),axis=2);norms/=np.linalg.norm(norms,axis=2)[:,:,None]
 c=202+16*veins+12*mid+2.4*grain+3.7*np.sin(xx*4+yy*7)
 for name,img in [('cuticle_diff',np.stack((c,c*.997,c*.94),axis=2)),('cuticle_nra',np.stack((norms[:,:,0]*127.5+127.5,norms[:,:,1]*127.5+127.5,192+19*veins+2*grain),axis=2))]:Image.fromarray(np.rint(img).clip(0,255).astype('u1')).save(out/(name+'.webp'),lossless=True,method=6)
def bake(name,d):
 l0=None;results=[];g=Gltf(name)
 for l in range(4):
  ss=(crown(name,l) if 'crown' in name or name in ('igapo_single','igapo_compound') else palm(l) if name=='acai_frond' else trunk(name,l));g.level(l,ss);results.append([len(s.f) for s in ss]);print(name,l,results[-1],flush=True)
 fp=d/(name+'.glb');g.save(fp);return {'seed':SEED[name],'lod_triangles_wood_leaf':results,'bytes':fp.stat().st_size,'sha256':sha(fp)}
if __name__=='__main__':
 args=argparse.ArgumentParser();args.add_argument('--out',type=Path,default=OUT);args.add_argument('--species',nargs='+',choices=list(SEED));o=args.parse_args();o.out.mkdir(parents=True,exist_ok=True);tissue(o.out);r={k:bake(k,o.out) for k in o.species or SEED}
 if not o.species:(o.out/'bake.json').write_text(json.dumps({'version':1,'models':r,'cuticle':{p.name:sha(p) for p in sorted(o.out.glob('cuticle_*.webp'))}},indent=2)+'\n')
