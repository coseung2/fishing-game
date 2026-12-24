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
        bend=side*R(-.06,.06);tip_y=R(-.12,-.06);tip_side=side*R(-.09,.09)
        if maple:
            p.limb([v(0,.25,0)+d*.11,d*.26+Y*.13,d*lng*.69+Y*.018+bend,d*lng+Y*tip_y+tip_side],[.135,.105,.058,.012],1)
        else:
            p.limb([v(0,.25,0)+d*.11,d*.22+Y*.19,d*lng*.45+Y*.10+bend*.35,d*lng*.69+Y*.018+bend,d*lng*.89+Y*(tip_y*.65)+tip_side*.65,d*lng+Y*(tip_y-.035)+tip_side],[.147,.137,.109,.071,.037,.012],1)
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
                    p.limb([home,end],[.006,.0025 if maple else .0033],5); idx=len(p.buds)+1
                    p.buds.append(Bud(home,end,side2,idx,R(.87,1.21),.52*R(0,1)+.27*(i/count)+.21*(j/5)))
    if maple:
        base_buds=list(p.buds)
        for b in base_buds:
            axis=norm(b.end-b.base); wing=norm(np.cross(axis,Y))
            for side in (-1,1):
                k=b.key*2+side; at=blend(b.base,b.end,.40+.31*(side>0))
                dr=norm(axis*(.38+.17*randkey(k))+wing*side*(.60+.32*randkey(k+3))+Y*(-.32+.65*randkey(k+7)))
                ln=.115+.10*randkey(k+11); tip=at+dr*ln
                p.limb([at,tip],[.0033,.0017],5)
                p.buds.append(Bud(at,tip,wing,len(p.buds)+1,.90+.20*randkey(k+9),b.tint))
    return p

class Surface:
    def __init__(self): self.p=[]; self.n=[]; self.uv=[]; self.c=[]; self.f=[]; self.members=[]; self.anchors={}; self.coverage_samples={}
    def vertex(self,p,n,tex,col):
        idx=len(self.p); self.p.append(p); self.n.append(n); self.uv.append(tex); self.c.append(col); return idx
    def face(self,a,b,c): self.f.append((a,b,c))


def fine_support(s,br,lowest=False):
    q=br.points
    # Five vertices: capped triangular stem section into two actual endpoints.
    a=q[0];b=q[-1];d=b-a;axis=norm(d);u,w=frame(axis);mid=on(q,.50)
    rad=br.radii[0]*(.65 if br.order>=4 else .73);col=(.78,.60,.46)
    if lowest:
        # Physical volumetric wedge with both actual endpoints, not a line sprite.
        pp=[a,mid+u*rad+w*rad*.53,b,mid-u*rad+w*rad*.61+axis*rad*.2]
        ctr=np.mean(pp,axis=0)
        for face in [(0,1,2),(0,2,3),(0,3,1),(1,3,2)]:
            ids=list(face);p0,p1,p2=[pp[i] for i in ids];no=norm(np.cross(p1-p0,p2-p0))
            if np.dot(no,(p0+p1+p2)/3-ctr)<0:ids[1],ids[2]=ids[2],ids[1];no=-no
            ix=[s.vertex(pp[k],no,(.30+.18*k,.12 if k==2 else .85 if k==0 else .53),col) for k in ids];s.face(*ix)
        return
    ring=[mid+(u*math.cos(t)+w*math.sin(t))*rad for t in (0,TAU/3,2*TAU/3)]
    pp=[a,b]+ring;ctr=np.mean(pp,axis=0)
    for h in (0,1):
        for j in range(3):
            ids=[h,2+(j+1)%3,2+j] if h==0 else [h,2+j,2+(j+1)%3];p0,p1,p2=[pp[i] for i in ids];no=norm(np.cross(p1-p0,p2-p0))
            out=[s.vertex(pp[i],no,(.21+.19*(i%3),.12 if i==1 else .89 if i==0 else .57),col) for i in ids];s.face(*out)

def tube(s, br, level, pine):
    order=br.order; q=br.points; rad=br.radii; key=br.key
    # Branch hierarchy visible beneath small real leaves, instead of
    # isolated far pixels. Retain each secondary and its outer fork.
    # Every submitted foliage node is supported by its original woody
    # parent chain. Coarse boughs use real capped triangle-section branches;
    # all terminal shoots retain their two nonzero rings and real diameter.
    if level>=2 and order in (3,4):
        fine_support(s,br);return
    if pine and level==3 and order==1 and q[-1,1]<.2:return
    N=([23,12,9,6,4,3],[14,9,6,4,3,3],[8,5,4,3,3,3],[6,4,3,3,3,3])[level][order]
    if pine and order==0 and level<2:
        N=(64,36)[level]
        old_q,old_r=q,rad
        q=np.array([on(old_q,i/(len(old_q)-1)/3) for i in range(3*(len(old_q)-1)+1)])
        rad=np.array([np.interp(i/3,np.arange(len(old_r)),old_r) for i in range(len(q))])
    if pine and order==1 and q[-1,1]<.25:N=(16,10,8,6)[level]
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
            if pine and order==0 and level<2:
                # Longitudinal plates: deep, narrow fissures shift slightly
                # around the trunk but do not turn into horizontal rings.
                twist=phi+.062*math.sin(travel*2.3+seed_angle)+.025*math.sin(travel*4.7+phi*3.)
                fissure=(.5+.5*math.cos(twist*11+seed_angle))**8
                fissure2=(.5+.5*math.cos(twist*17-seed_angle*.4))**10
                ripple+=.070*math.sin(7*twist)+.037*math.sin(15*twist+travel*.9)-.22*fissure-.09*fissure2
            if order==0 and point[1]<.8:ripple+=.23*(1-max(0,point[1])/.8)*max(0.,math.cos(5*phi+seed_angle))**3
            rr=rad[j]*(1+ripple); offset=normal*rr; color=(.95,.91,.87) if pine else (.92,.90,.86)
            if pine and order==0 and level<2:
                stain=1.-.30*fissure-.12*fissure2
                color=tuple(stain*x for x in color)
            if order>2: color=(1.,.83,.72) if not pine else (.93,.83,.73)
            row.append(s.vertex(point+offset,norm(normal-a*math.atan2(rad[min(j+1,len(q)-1)]-rad[max(0,j-1)],max(.005,np.linalg.norm(q[min(j+1,len(q)-1)]-q[max(0,j-1)])))),(k/N*(1 if order>=2 else 2.0),1-travel*(1.3 if order<3 else 2.9)),color))
        ring.append(row)
    for j in range(len(ring)-1):
        for k in range(N):
            a,b,c,d=ring[j][k],ring[j][k+1],ring[j+1][k],ring[j+1][k+1]; s.face(a,b,c);s.face(b,d,c)
    for j in [0,len(q)-1]:
        r=ring[j]
        if level>=2 and order==5 and N==3:
            # Terminal micro twig only: same actual radius, closed prism cap
            # uses one triangle instead of three. Main bough/root untouched.
            cap=[s.vertex(s.p[r[k]],(-1 if j==0 else 1)*axes[j],s.uv[r[k]],(.6,.54,.48)) for k in range(3)]
            s.face(cap[0],cap[2],cap[1]) if j==0 else s.face(cap[0],cap[1],cap[2])
            continue
        center=s.vertex(q[j],(-1 if j==0 else 1)*axes[j],(.5,.5),(.6,.54,.48))
        for k in range(N):
            if j==0:s.face(center,r[k+1],r[k])
            else:s.face(center,r[k],r[k+1])

MAPLE=[linear(x) for x in [(77,25,31),(119,31,37),(171,48,30),(188,65,25),(205,92,40),(192,103,39),(135,72,35)]]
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
    xs=xy[:,0];ys=xy[:,1]
    fold=(.045*ys*ys-.11*np.abs(xs)+.045*xs*ys)*L
    pts=origin+axis[None,:]*(ys*L)[:,None]+right[None,:]*(xs*W)[:,None]+up[None,:]*fold[:,None]
    tns=up*.93+right[None,:]*(xs*.28)[:,None]+axis[None,:]*(.03-.15*ys)[:,None]
    bns=-up+right[None,:]*(xs*.12)[:,None]+axis*.08
    tns/=np.maximum(np.linalg.norm(tns,axis=1)[:,None],1e-12);bns/=np.maximum(np.linalg.norm(bns,axis=1)[:,None],1e-12)
    cs=pig[None,:]*(.87+.12*np.maximum(0.,ys)+.09*np.abs(xs))[:,None]
    uvs=[uv(x,y) for x,y in xy]
    for i in range(len(xy)):
        top.append(s.vertex(pts[i],tns[i],uvs[i],cs[i]));bottom.append(s.vertex(pts[i],bns[i],uvs[i],cs[i]*.91))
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
def member(s, tag, start, first_face, anchor):
    # A single physical leaf/needle. Export compact run lengths in primitive.extras
    # so tests can measure the serialized GLB, match against its exact L0 leaf and
    # reject any future return to a branch-sized foliage proxy.
    s.members.append((tag,len(s.p)-start,len(s.f)-first_face));s.anchors[tag]=np.array(anchor)

def far_maple(s,origin,d,right,L,pig,key):
    # A real asymmetric incised lobe, not a diamond or a branch-sized star.
    # Two different triangulations close this folded five-point leaf with six
    # faces. Mirroring selected blades avoids a repeated ridge of left lobes.
    d=norm(d);r=norm(right-d*np.dot(right,d));u=norm(np.cross(r,d));side=1. if key%2 else -1.
    # Nonplanar pentagon with grounded concave notch. The upper fan's two
    # diagonals start at A (raised petiole); the lower fan's two start at E
    # (lowered shoulder). B/C/D lie on the same tilted reference plane.
    # Therefore every interior crossing of these projected diagonals has
    # strictly positive top-minus-bottom clearance; they meet ONLY at the
    # outline. Swapping an index could never cure intersecting skins.
    coords=[(x,y,.013*x-.038*y+offset) for x,y,offset in
            [(0,-.24,.108),(-.84,.29,0.),(-.35,.32,0.),(.05,1.055,0.),(.83,.25,-.093)]]
    pp=[origin+(r*x*side+d*y+u*z)*L for x,y,z in coords]
    # Hold the approved occupied-cell selection fixed while correcting only
    # the folded skins. These are points for prioritising coverage, not faces.
    stable=[origin+(r*x*side+d*y+u*z)*L for (x,y,_),z in zip(coords,(.022,.039,-.024,-.042,.013))]
    flat_samples=[];start=len(s.p)
    for j,tr in enumerate([(0,2,1),(0,3,2),(0,4,3),(4,0,1),(4,1,2),(4,2,3)]):
        ids=list(tr) if side>0 else [tr[0],tr[2],tr[1]]
        flat_samples.extend(stable[k] for k in ids)
        a,b,c=[pp[k] for k in ids];no=norm(np.cross(b-a,c-a));out=[]
        for k in ids:
            x,y,z=coords[k];out.append(s.vertex(pp[k],no,(.25+x*side*.22,.89-y*.72),pig*(1. if j<3 else .89)*(.92+.09*(1+y))))
        s.face(*out)
    s.coverage_samples[start]=np.array(flat_samples)

def maple_bud(s,b,level,grove=False,hero_refine=False):
    # Every point is on its terminal shoot: 8 paired botanical nodes,
    # unchanged IDs/orientation/pigments at every level. Small living blades
    # are not scaled up to inflate the crown.
    axis=norm(b.end-b.base); wing=norm(np.cross(axis,Y)); key=b.key
    micro=key>510
    if grove:
        if micro:return
        nodes=(1,3,7) if level==2 else (3,7)
    elif micro:
        nodes=(0,2,4,7) if level==0 else (0,2,4,7) if level==1 else (2,4,7) if level==2 else (4,7)
    else:
        nodes=(0,1,2,3,4,5,6,7) if level==0 else (0,1,2,3,4,5,6,7) if level==1 else (0,1,3,5,7) if level==2 else (1,3,7)
    if hero_refine and not grove and level>=2:
        nodes=((0,2,4,7) if level==2 else (2,4,7)) if micro else ((0,1,2,3,5,7) if level==2 else (0,1,3,5,7))
    for n in nodes:
        at=blend(b.base,b.end,.12+.81*n/7.)
        phase=randkey(key*.73+n*2.01); shade=randkey(key*.31+n)
        for sign in (-1,1):
            d=norm(axis*(.18+.43*phase)+wing*sign*(.61+.38*phase)+Y*(-.46+.92*shade))
            f=norm(np.cross(d,Y));bend=(-.64+1.28*randkey(key-n+sign))*f
            no=norm(Y+bend+axis*(-.48+.86*phase));right=norm(np.cross(d,no))
            # A full 5–7 cm leaf including its short petiole, in a 6m specimen.
            # Skeleton max height is ~6m; use exact base-space normalization below.
            lobes=(7 if randkey(key*4+n*.7)>.46 else 5) if level==0 else (5 if randkey(key*4+n*.7)>.23 else 3) if level==1 else 3
            xy=MAPLES[lobes].copy()
            xy[0]=(0,-.50) # petiole socket, the only basal point
            xy=np.array(xy,dtype=float)
            # asymmetric outline, still star-shaped around its hub
            xy[:,0]*=1.+(randkey(key*13+n)-.5)*.16
            xy[:,1]*=1.+(randkey(key*17+n+sign)-.5)*.12
            # Normalize actual shape extent; each blade diameter is controlled
            # directly, not multiplied by population/tree/LOD size.
            dist=np.sqrt(np.max(np.sum((xy[:,None]-xy[None,:])**2,axis=-1)))
            wanted=(.055+.008*randkey(key*31+n*2+sign))
            L=wanted/dist
            # exact point at base: same deformation pivot as branch socket
            origin=at-d*(xy[0,1]*L)
            color_key=randkey((key if not micro else (key-511)//2+1)*.31+n*.27)
            if color_key<.10: pigment=linear((103,119,48))
            elif color_key<.31: pigment=linear((104,31,36))
            elif color_key<.65: pigment=linear((174,48,32))
            else:pigment=linear((207,95,38))
            pigment*=.92+.16*shade
            start=len(s.p);ff=len(s.f)
            # folded()'s fold offset at the petiole tip is intentionally removed
            # in its own geometry so the root is on the real wood axis.
            if level<2:
                folded(s,origin,d,right,L,L,xy,pigment,L*.027,'maple',key+n+sign)
                # folded() normalizes winding and reverses our clockwise outline:
                # the base point is now the LAST paired vertex, not the first.
                for off in (2*(len(xy)-1),2*(len(xy)-1)+1):s.p[start+off]=at.copy()
            else:
                # Compact six-face closed three-lobe blade, same physical scale
                # and real branch socket. Do not stretch the leaf to fill gaps.
                L=wanted/1.70
                r=norm(right-d*np.dot(right,d));u=norm(np.cross(r,d))
                far_maple(s,at+d*.24*L-u*(.108+.038*.24)*L,d,right,L,pigment,key+n+sign)
            member(s,key*64+n*2+(sign+1)//2,start,ff,at)

def needle(s,base,d,L,r,pig,key,compact):
    # Triquetrous, curved and closed. Far fascicles retain two real diverging
    # tips, never broad green plates. Their base is on the original bud axis.
    d=norm(d);t,u=frame(d);mid=base+d*L*.43-Y*(.042*L);tip=base+d*L+Y*(.055*L)
    if compact:
        # Four-sided solid edge-on needle/fascicle. The two shoulder points
        # are displaced away from the root-to-tip axis, not a flat quad.
        q=[base,mid+t*r+u*r*.63,tip,mid-t*r+u*r*.48+d*L*.095]
        centre=np.mean(q,axis=0)
        for trio in [(0,1,2),(0,2,3),(0,3,1),(1,3,2)]:
            a,b1,c1=[q[k] for k in trio];nn=norm(np.cross(b1-a,c1-a));ids=list(trio)
            if np.dot(nn,np.mean([a,b1,c1],axis=0)-centre)<0:ids[1],ids[2]=ids[2],ids[1];nn=-nn
            ix=[s.vertex(q[k],nn,[(.72,.89),(.65,.59),(.74,.11),(.81,.51)][k],pig*(.81 if k==0 else 1.12 if k==2 else 1.)) for k in ids]
            s.face(*ix)
        return
    ring=[]
    for j in range(3):
        a=TAU*j/3+key;no=math.cos(a)*t+math.sin(a)*u
        ring.append(s.vertex(mid+no*r,norm(no+.02*d),(.68+j*.061,.59),pig))
    i0=s.vertex(base,-d,(.73,.88),pig*.73);i1=s.vertex(tip,d,(.73,.13),pig*1.16)
    for j in range(3):k=(j+1)%3;s.face(i0,ring[k],ring[j]);s.face(i1,ring[j],ring[k])

def pine_bud(s,b,level):
    key=b.key;axis=norm(b.end-b.base);u,w=frame(axis)
    c=palette(PINE,min(.99,.04+.72*b.tint+.19*randkey(key)))
    # Helical whorls rooted along each real spray; every retained pair has
    # the same position, azimuth and seed for all LODs. No scaled entire shoot.
    ix=tuple(range(11)) if level==0 else (0,1,2,4,6,8,10) if level==1 else (0,2,4,6,8,10) if level==2 else (0,2,4,6,8,10)
    for i in ix:
        a=key*.851+i*2.399963;phase=randkey(key*19+i);at=blend(b.base,b.end,.11+.82*i/10)
        lat=math.cos(a)*u+math.sin(a)*w; across=-math.sin(a)*u+math.cos(a)*w
        for sign in (-1,1):
            d=norm(axis*(.48+.24*phase)+lat*(.66+.18*phase)+across*sign*(.20+.12*phase)+Y*.10)
            l=(.145+.067*randkey(key+i+sign))*b.size;r=l*(.029+.012*randkey(key*.51+i))
            # A few dark, rounder inner needle fascicles anchor each spray.
            # Even their L3 diameter is only centimetres, not a green bough hull.
            if i in (1,2,6,8):r*=3.15
            stretch=(1.,1.04,1.365,1.45)[level];rad=(1.,1.08,1.34,1.47)[level];pigment=c*(.82+.31*phase+.09*(i/10))
            start=len(s.p);ff=len(s.f);needle(s,at,d,l*stretch,r*rad,pigment,a+.27*sign,level>=2)
            member(s,key*64+i*2+(sign+1)//2,start,ff,at)

def select_members(s,limit,kind,lv,allowed):
    # Silhouette-aware *subset* of real leaves, never a merged proxy. Prefer
    # units which cover currently underrepresented screen cells from 16 angles.
    # Rays include below-crown and side views. No SciPy, camera, or runtime cost.
    if len(s.members)<=limit:return s
    starts=np.cumsum([0]+[v[1] for v in s.members[:-1]]);faces=np.cumsum([0]+[v[2] for v in s.members[:-1]])
    vertices=np.asarray(s.p)
    cloud=[s.coverage_samples.get(int(q),vertices[int(q):int(q)+row[1]]) for q,row in zip(starts,s.members)]
    # Extreme surface samples per unit see the *actual* tapered 3D shape.
    directions=np.array([[1,0,0],[-1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]],float)
    pts=np.stack([np.vstack((p.mean(axis=0),p[np.argmax(p@directions.T,axis=0)])) for p in cloud])
    keys=[];view=0;cell=(.130 if kind=='momiji' else .120) if lv==2 else (.19 if kind=='momiji' else .17)
    for angle in np.arange(8)*math.pi/4:
        for elevation in (-.27,.30):
            vx=np.array([math.cos(angle),0,-math.sin(angle)]);eye=np.array([math.sin(angle)*math.cos(elevation),math.sin(elevation),math.cos(angle)*math.cos(elevation)]);vy=np.cross(eye,vx)
            x=np.floor((pts@vx)/cell).astype(np.int64)+200;y=np.floor((pts@vy)/cell).astype(np.int64)+200
            keys.append((view*500+y)*500+x);view+=1
    raw=np.concatenate(keys,axis=1);_,lut=np.unique(raw,return_inverse=True);lut=lut.reshape(raw.shape)
    # Ignore repeated per-leaf samples. Their redundancy should not bias a thin
    # needle that happens to place five vertices in the same cell.
    lut.sort(axis=1);distinct=np.ones_like(lut,dtype=bool);distinct[:,1:]=lut[:,1:]!=lut[:,:-1]
    occ=np.bincount(lut[distinct]);weight=(1.0+occ.astype(float))**-.47
    # Modest diameter bias toward the retained dark inner fascicles of the pines.
    freq=np.array([(.96+.13*randkey(row[0]))*(2.05 if kind=='kuromatsu' and (row[0]%64)//2 in (1,2,6,8) else 1.) for row in s.members])
    # Trim thin internal units preferentially, not only isolated end points.
    # Face area is a per-leaf metric; a polygon may never join adjacent leaves.
    vertices=np.concatenate(cloud,axis=0) # stable coverage metric, not output geometry
    triangles=np.asarray(s.f); surface=np.array([np.sum(np.linalg.norm(np.cross(vertices[triangles[q:q+nf,1]]-vertices[triangles[q:q+nf,0]],vertices[triangles[q:q+nf,2]]-vertices[triangles[q:q+nf,0]]),axis=1)) for q,(_,_,nf) in zip(faces,s.members)])
    freq*=np.clip((surface/np.median(surface))**(.70 if kind=='momiji' else .92),.40,3.3)
    # Parallel greedy: select small blocks, only score once before updating.
    # Angular bins and seeded tie-breaking make the result deterministic.
    legal=np.ones(len(s.members),bool) if allowed is None else np.array([row[0] in allowed for row in s.members])
    assert legal.sum()>=limit
    chosen=np.zeros(len(s.members),bool); remain=limit; scores=np.zeros(len(occ))
    while remain:
        merit=np.sum(weight[lut]*(1./(1.+1.9*scores[lut]))*distinct,axis=1)*freq
        merit[chosen | ~legal]=-1;n=min(6,remain);pick=np.argsort(-merit,kind='stable')[:n];chosen[pick]=True
        for idx in pick:np.add.at(scores,lut[idx,distinct[idx]],1.)
        remain-=n
    o=Surface()
    for it,(tag,n_v,n_f) in enumerate(s.members):
        if not chosen[it]:continue
        start=int(starts[it]);ff=int(faces[it]);base=len(o.p)
        for coli,colj in ((o.p,s.p),(o.n,s.n),(o.uv,s.uv),(o.c,s.c)):coli.extend(colj[start:start+n_v])
        o.f.extend(tuple(base+a-start for a in face) for face in s.f[ff:ff+n_f]);o.members.append((tag,n_v,n_f));o.anchors[tag]=s.anchors[tag]
    return o

def level_mesh(plan,kind,lv,allowed,grove=False,hero_refine=False):
    wood,leaf=Surface(),Surface()
    limit_branches=881 if grove and kind=='momiji' else len(plan.branches)
    for b in plan.branches[:limit_branches]:tube(wood,b,lv,kind=='kuromatsu')
    for b in plan.buds:
        if kind=='momiji':maple_bud(leaf,b,lv,grove,hero_refine)
        else:pine_bud(leaf,b,lv)
    if lv>=2 and kind=='kuromatsu':
        limit=([0,0,3000,2200] if hero_refine else [0,0,1950,1420])[lv]
        leaf=select_members(leaf,limit,kind,lv,allowed)
    return wood,leaf

class GLB:
    def __init__(self,kind):
        self.kind=kind;self.buf=bytearray();self.j={'asset':{'version':'2.0','generator':'Fuji lakeshore grow.py 4.0'},'scene':0,'scenes':[{'name':kind,'nodes':[]}],'nodes':[],'meshes':[],'bufferViews':[],'accessors':[],'materials':[{'name':x,'pbrMetallicRoughness':{'metallicFactor':0.,'roughnessFactor':.87},'doubleSided':False} for x in ('Bark','Foliage')],'extras':{'seed':SEEDS[kind],'metres':True,'levels':'Render exactly one of L0-L3, except during complementary dissolve.'}}
    def accessor(self,ar,typ,type_,target,mm=False,normed=False):
        while len(self.buf)%4:self.buf.append(0)
        view=len(self.j['bufferViews']);self.j['bufferViews'].append({'buffer':0,'byteOffset':len(self.buf),'byteLength':ar.nbytes,'target':target}); self.buf.extend(ar.tobytes())
        a={'bufferView':view,'componentType':typ,'count':len(ar),'type':type_}
        if mm:a.update({'min':ar.min(axis=0).tolist(),'max':ar.max(axis=0).tolist()})
        if normed:a['normalized']=True
        self.j['accessors'].append(a);return len(self.j['accessors'])-1
    def add(self,lv,ss,name=None):
        prim=[]
        for mat,s in enumerate(ss):
            p=np.array(s.p,dtype='<f4');n=np.array(s.n,dtype='<f4');uv=np.array(s.uv,dtype='<f4'); col=np.clip(np.rint(np.array(s.c)*255),0,255).astype('u1'); alpha=np.full(len(p),255,np.uint8)
            if mat==1:
                # Actual metric displacement relative to its own bud; growth of a
                # 13 m tree must not produce a 2x leaf beside a 6 m foreground tree.
                delta=p-np.concatenate([np.repeat(s.anchors[tag][None,:],nv,axis=0) for tag,nv,_ in s.members])
                extent=.16 if self.kind=='momiji' else .88
                assert np.abs(delta).max()<extent*.5
                uv2=(.5+delta[:,[0,2]]/extent).astype('<f4'); alpha=np.rint((.5+delta[:,1]/extent)*255).astype('u1')
            col=np.column_stack((col,alpha))
            idx=np.array(s.f,dtype='<u2' if len(p)<=65535 else '<u4').flatten(); att={'POSITION':self.accessor(p,5126,'VEC3',34962,True),'NORMAL':self.accessor(n,5126,'VEC3',34962),'TEXCOORD_0':self.accessor(uv,5126,'VEC2',34962),'COLOR_0':self.accessor(col,5121,'VEC4',34962,normed=True)}
            if mat==1:att['TEXCOORD_1']=self.accessor(uv2,5126,'VEC2',34962)
            prim.append({'attributes':att,'indices':self.accessor(idx,5123 if idx.itemsize==2 else 5125,'SCALAR',34963),'material':mat})
            if mat==1:
                # IDs and spans for independent GLB-level element-size tests.
                import base64,zlib
                units=np.asarray(s.members,dtype='<u4');prim[-1]['extras']={'unit_table':'u32 little-endian: botanical ID, number of vertices, number of triangles; zlib/base64','units':base64.b64encode(zlib.compress(units.tobytes(),9)).decode('ascii')}
        name=name or 'l%d'%lv;idx=len(self.j['meshes']);self.j['meshes'].append({'name':name,'primitives':prim});node=len(self.j['nodes']);self.j['nodes'].append({'name':name,'mesh':idx});self.j['scenes'][0]['nodes'].append(node)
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
        plan=skeleton(sk);g=GLB(sk);levels=[];prev_units=None
        for lv in range(4):
            ss=level_mesh(plan,sk,lv,prev_units);prev_units={r[0] for r in ss[1].members}; stats=[len(s.f) for s in ss]; print(sk,lv,stats,flush=True);g.add(lv,ss);levels.append(stats)
        if sk=='momiji':
            for lv in (2,3):
                ss=level_mesh(plan,sk,lv,None,True);stats=[len(s.f) for s in ss];print(sk,'grove',lv,stats,flush=True);g.add(lv,ss,'grove_l%d'%lv)
                levels.append(stats)
        path=out/(sk+'.glb');g.save(path);manifest[sk]={'seed':SEEDS[sk],'skeleton_branches':len(plan.branches),'terminal_shoots':len(plan.buds),'bark_foliage_triangles':levels,'bytes':path.stat().st_size,'sha256':hashfile(path)}
    print(json.dumps(manifest,indent=2));
    if not args.species:(out/'bake.json').write_text(json.dumps({'generator':'grow.py 4.0','species':manifest,'tissue_sha256':{n:hashfile(out/n) for n in ['tissue_diff.webp','tissue_nra.webp']}},indent=2)+'\n')
if __name__=='__main__':main()
