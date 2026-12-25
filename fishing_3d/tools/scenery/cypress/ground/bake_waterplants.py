"""Bake Caddo backwater vegetation. Python 3 + numpy + Pillow; GLB Y-up/metres.
No photo cards: closed notched leaves and curved petal shells, perforated
duckweed rafts with individual fronds, a metric frond field, and three kinds
of emergent bank plant built from closed, tapered cross sections.
python bake_waterplants.py /path/to/fishing_3d/assets/photoreal/cypress/ground
"""
import argparse
import hashlib
import json
import math
import random
import struct
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image

TAU = math.tau
SEEDS = (184912, 184953, 184974)


class Mesh:
    def __init__(self):
        self.p, self.u, self.c, self.f = [], [], [], []

    def vert(self, p, uv, color):
        self.p.append(p); self.u.append(uv); self.c.append(color)
        return len(self.p)-1

    def shell(self, points, uv, color, faces, depth, back):
        """A sheet rolled/veined in space, backed and joined *along its edge*.
        Top caps use CCW on the x/-z plane; indices remain CW after Godot import.
        """
        n = len(points); start=len(self.p); count=Counter()
        for p,u,c in zip(points,uv,color):
            self.vert(tuple(p), u, c)
        for p,u,c in zip(points,uv,color):
            self.vert((p[0],p[1]-depth,p[2]), u,
                      (c[0]*back[0], c[1]*back[1], c[2]*back[2], c[3]))
        for a,b,c in faces:
            self.f.extend(((start+a,start+b,start+c),(start+n+c,start+n+b,start+n+a)))
            for x,y in ((a,b),(b,c),(c,a)):count[x,y]+=1
        for (a,b),v in count.items():
            if (b,a) not in count:
                # reverse the cap's order at the joined edge
                self.f.extend(((start+b,start+a,start+n+a),(start+b,start+n+a,start+n+b)))

    def arrays(self):
        p=np.array(self.p); f=np.array(self.f)
        cross=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
        assert np.all(np.linalg.norm(cross,axis=1)>1e-13),'degenerate plant triangle'
        e=np.concatenate([f[:,[0,1]], f[:,[1,2]], f[:,[2,0]]])
        _,inv,counts=np.unique(np.sort(e,axis=1),axis=0,return_inverse=True,return_counts=True)
        assert np.all(counts==2) and not np.any(np.bincount(inv,weights=np.where(e[:,0]<e[:,1],1,-1))), 'open plant shell'
        norms=np.zeros_like(p)
        for k in range(3):np.add.at(norms,f[:,k],cross)
        norms/=np.linalg.norm(norms,axis=1)[:,None]
        assert np.isfinite(norms).all()
        return p.astype('<f4'),norms.astype('<f4'),np.array(self.u,dtype='<f4'),np.rint(np.clip(self.c,0,1)*255).astype('u1'),f.astype('<u2').ravel()


def pad(m, origin, rad, az, seed, lod, young):
    r=random.Random(seed)
    L=(26,15,10)[lod]; R=(5,2,1)[lod]
    cleft=r.uniform(.16,.31); age=r.random()
    # Slightly offset the petiole from the centre and turn a younger leaf edge up.
    cx,cz=origin
    pu=r.uniform(.84,1.12); phase=r.random()*TAU; base=r.uniform(.0025,.007)
    top=np.array([.027,.073,.019])*(.79+.31*age)
    p=[(cx,base+.005,cz)]; uv=[(.5,0.)]; cs=[(*top,.15)]; fs=[]
    for j in range(1,R+1):
        t=j/R
        for k in range(L+1):
            a=cleft+(TAU-2*cleft)*k/L
            # Sinus opening at the stem, heart-shaped lobes curve out on either side.
            profile=.84+.14*(1-math.cos(a))*.5-.28*math.exp(-min(a,TAU-a)**2/.070)+.045*math.sin(3*a+phase)+.018*math.sin(9*a-phase)
            x=rad*profile*math.cos(a)*t; z=-rad*profile*math.sin(a)*t*pu
            curled=rad*t*t*((.038 if not young else .14)+(.026 if not young else .09)*math.cos(a-phase))
            y=base+.005*(1-t)+curled+.0025*t**1.6*math.sin(6*a+phase)
            p.append((cx+x*math.cos(az)-z*math.sin(az),y,cz+x*math.sin(az)+z*math.cos(az)))
            uv.append((a/TAU,t))
            pig=top*(.78+.25*t+.11*math.cos(a+phase))
            if young:pig=pig*np.array([1.40,.89,.84])
            cs.append((*pig,.15))
            if j==1 and k>0:fs.append((0,k,k+1))
            elif j>1 and k>0:
                o=1+(j-2)*(L+1)+k-1
                # radial first, angular second => +Y when z= -sin(theta).
                fs.extend(((o,o+L+1,o+L+2),(o,o+L+2,o+1)))
    m.shell(p,uv,cs,fs,.0018 if not young else .0025,(1.8,.51,.84))


def lens(m,xz,low,direction,ext,wid,lift,seed,kind,base,lod,thickness):
    """A cupped lanceolate petal/frond, joined rims, raised midrib. Angle in x/z."""
    r=random.Random(seed); tip=r.uniform(.72,1.1); n=(5,3,2)[lod]; widthscale=r.uniform(.8,1.08)
    v=[]; uv=[]; col=[]; fs=[]; ca,sa=math.cos(direction),math.sin(direction)
    for j in range(n+1):
        t=j/n; w=wid*(.07+.93*max(0.,math.sin(math.pi*t))**.72)*widthscale
        for k in range(3):
            u=k-1; side=w*u
            ahead=ext*t; up=low+lift*(.20*t+tip*.8*t*t)+wid*(.15*(1-abs(u))+.27*abs(u))*math.sin(math.pi*t)
            v.append((xz[0]+ahead*ca-side*sa,up,xz[1]+ahead*sa+side*ca))
            gain=.88+.12*t+.055*(k==1)
            uv.append((k/2,t));col.append((*np.minimum(np.array(base)*gain,1),kind))
            if j and k:
                i=(j-1)*3+k-1; fs.extend(((i,i+1,i+4),(i,i+4,i+3)))
    m.shell(v,uv,col,fs,thickness,(.77,.76,.78))


def flower(m,xz,seed,lod):
    r=random.Random(seed); phase=r.random()*TAU
    for row,N,reach,wide,lift,clr in ((0,10,.074,.014,.023,[.68,.595,.46]),(1,11,.056,.011,.039,[.80,.72,.55]),(2,8,.034,.008,.047,[.75,.595,.31])):
        for i in range(N):
            q=random.Random(seed+411*row+i); az=phase+(i+row*.49)/N*TAU+q.uniform(-.12,.12)
            if lod==2 and row==1:continue
            lens(m,xz,.019+row*.004,az,reach*q.uniform(.82,1.09),wide,lift,seed+row*50+i,.47,clr,lod,.0014)
    for j in range(13 if lod<2 else 5):
        az=phase+j*2.39996; rr=.012*(j/13)**.6
        lens(m,(xz[0]+rr*math.cos(az),xz[1]+rr*math.sin(az)),.036,az,.006,.0018,.017+r.random()*.008,
             seed+j,.62,[.64,.354,.043],2,.0006)


def lilies(seed,k,lod):
    r=random.Random(seed); m=Mesh()
    for i in range(7):
        a=i*2.39996+r.uniform(-.32,.32); spread=.50*math.sqrt((i+.28)/7.)
        x,z=spread*math.cos(a),spread*math.sin(a); sz=r.uniform(.102,.175)
        az=r.random()*TAU; sd=r.randrange(1<<28)
        if not (lod==2 and i==5):pad(m,(x,z),sz,az,sd,lod,i==5 or (k==1 and i==2))
    if k in (0,2):
        # Flowers are irregular islands within a bed rather than one per pad.
        flower(m,(.018,.057),seed*2,lod)
    return m


def duck(seed,lod):
    r=random.Random(seed); ph=r.uniform(0,TAU)
    # Real holes and a ragged, shallow profile. Edges are iso-contours,
    # not the borders of a transparent rectangular tile.
    def field(x,z):
        a=math.atan2(z,x); radius=.47+.098*math.sin(3*a+ph)+.054*math.sin(7*a-ph)+.025*math.cos(13*a+ph)
        v=radius-math.hypot(x,z*1.22)
        for xx,zz,rx,rz in [(-.14,.05,.081,.046),(.13,-.08,.048,.069),(.05,.26,.046,.091)]:
            v=min(v, (math.hypot((x-xx)/rx,(z-zz)/rz)-1)*min(rx,rz))
        return v
    extent=.69; N=(20,14,10)[lod]; coords=np.linspace(-extent,extent,N+1); m=Mesh()
    p=[]; uv=[]; col=[]; faces=[]; ids={}
    def vert(pt):
        x,z=pt; key=tuple(np.round(pt,7))
        if key not in ids:
            ids[key]=len(p); y=.002+.0025*(.5+.5*math.cos(17*x+ph)*math.sin(19*z-4*x))+.0011*math.cos(z*30+ph)
            p.append((x,y,z)); uv.append((x/.128,z/.128))
            light=.83+.17*math.sin(x*10+z*19+ph);col.append((.119*light,.198*light,.048*light,.81))
        return ids[key]
    def polygon(tri):
        cut=[]
        for i,B in enumerate(tri):
            A=tri[i-1]; fa,fb=field(*A),field(*B)
            if (fa>=0)!=(fb>=0):
                t=fa/(fa-fb);cut.append((A[0]+t*(B[0]-A[0]),A[1]+t*(B[1]-A[1])))
            if fb>=0:cut.append(B)
        if len(cut)>=3:
            poly=[vert(x) for x in cut]
            for j in range(1,len(poly)-1):faces.append((poly[0],poly[j],poly[j+1]))
    for j in range(N):
        for i in range(N):
            a=(coords[i],coords[j]);b=(coords[i+1],coords[j]);c=(coords[i+1],coords[j+1]);d=(coords[i],coords[j+1])
            polygon([a,c,b]);polygon([a,d,c])
    m.shell(p,uv,col,faces,.003,(.49,.45,.42))
    if lod==0:
        # Free-floating millimetre-sized mother/daughter leaves at the edge.
        placed=0
        for i in range(7000):
            x,z=r.uniform(-.57,.57),r.uniform(-.48,.48)
            if not -.036<field(x,z)<-.004:continue
            az=r.random()*TAU
            lens(m,(x,.0+z),.002,az,r.uniform(.0035,.007),.0015,.00050,i,.94,[.104,.203,.040],2,.00038)
            lens(m,(x,z),.0021,az+1.9,.0028,.00105,.0003,i+77,.94,[.143,.237,.052],2,.00032)
            placed+=1
            if placed==36:break
    return m


def tile(out):
    r=random.Random(184908); n=512; grid=np.arange(n)
    xx,zz=np.meshgrid(grid,grid); height=np.zeros((n,n)); val=np.zeros((n,n)); mask=np.zeros((n,n))
    for i in range(715):
        x,z=r.uniform(0,n),r.uniform(0,n); a=r.uniform(0,TAU); big=r.uniform(6.5,12.5); w=r.uniform(3.,6.2)
        dx=(xx-x+n*.5)%n-n*.5; dz=(zz-z+n*.5)%n-n*.5
        u=(dx*math.cos(a)+dz*math.sin(a))/big; v=(-dx*math.sin(a)+dz*math.cos(a))/w
        dist=u*u+(v*(1.+.18*u))**2; on=dist<1
        bulge=(1-np.clip(dist,0,1))**.63+.09*np.exp(-v*v*44)
        accepted=on & (bulge>height*.78)
        height[accepted]=bulge[accepted];val[accepted]=r.uniform(.26,.91)*(.90+.10*bulge[accepted]);mask[on]=1.
    gx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))*.35
    # UV.v grows with z; rendered as a conventional tangent-space normal.
    gy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))*.35
    normal=np.sqrt(gx*gx+gy*gy+1.)
    outfield=np.stack([.5-.5*gx/normal,.5+.5*gy/normal,val,mask],axis=-1)
    Image.fromarray(np.uint8(np.clip(outfield*255,0,255))).save(out,lossless=True,method=6)
    print('duckweed 128 mm field: frond occupied fraction',round(float(mask.mean()),3))


def reed_mesh(seed,kind,lod):
    """Original summer emergents. Closed sections, with a folded midrib or three-angled sedge cross section."""
    r=random.Random(seed+{'cattail':949,'sedge':521,'grass':171}[kind]);m=Mesh()
    def body(rings,stops,colors,k):
        base=len(m.p);n=len(rings[0]);p=[];u=[];c=[];f=[]
        for j,ring in enumerate(rings):
            for i,pt in enumerate(ring):
                p.append(pt);u.append((i/n,stops[j]));c.append((*colors[j][i],k))
                if j:
                    a=(j-1)*n+i;b=(j-1)*n+(i+1)%n
                    f.extend(((a,b,b+n),(a,b+n,a+n)))
        for j,last in [(0,False),(len(rings)-1,True)]:
            idx=len(p);p.append(np.mean(rings[j],axis=0));u.append((.5,stops[j]));c.append((*np.mean(colors[j],axis=0),k))
            for i in range(n):
                a=j*n+i; b=j*n+(i+1)%n
                f.append((a,b,idx) if last else (b,a,idx))
        v=np.asarray(p);tri=np.asarray(f,dtype=int)
        if np.sum(np.einsum('ij,ij->i',v[tri[:,0]],np.cross(v[tri[:,1]],v[tri[:,2]])))<0:tri=tri[:,[2,1,0]]
        m.p.extend(p);m.u.extend(u);m.c.extend(c);m.f.extend((tri+base).tolist())
    ct={'cattail':21,'sedge':32,'grass':28}[kind];mx={'cattail':1.65,'sedge':.81,'grass':.44}[kind]
    for i in range(ct):
        a=i*2.399963+r.uniform(-.30,.30); rr=.19*math.sqrt(r.random());o=np.array([rr*math.cos(a),-.018,rr*math.sin(a)])
        a+=r.uniform(-.8,.8);tw=r.uniform(-1.,.9); h=r.uniform(.46,1.0)*mx; w=r.uniform(.011,.023)*(.62 if kind=='grass' else 1.)
        droop=r.uniform(.12,.47) if kind=='cattail' else r.uniform(.27,.77); sidelean=r.uniform(-.14,.14)
        col=np.array([.044,.114,.026])*r.uniform(.75,1.45); straw=r.random()<(.10 if kind=='cattail' else .14); dry_tip=r.uniform(.68,.97); dry=np.array([.19,.139,.058])*r.uniform(.8,1.15)
        if straw:col=np.array([.126,.134,.057])
        if lod==2 and i%2:continue
        stops=np.linspace(0.,1.,(7,4,3)[lod])
        rings=[];cs=[]
        for t in stops:
            d=np.array([math.cos(a+tw*t*.43),0,math.sin(a+tw*t*.43)]); side=np.array([-d[2],0,d[0]])
            end=o+d*(h*(.04*t+.77*droop*t**2.2))+side*h*sidelean*t*t+np.array([0,h*t*(1-droop*t**2*.58),0])
            wid=w*(.027+.973*(1.-t**2.15))*(1+.065*math.sin(8.*t+i))
            # broad U-fold, convex raised keel, and separately shaded underside
            profile=[(-1,0),(-.05,.49),(1,.10),(.95,.01),(.0,.26),(-.95,-.09)] if lod<2 else [(-1,0),(0,.45),(1,0),(0,.12)]
            rings.append([end+side*x*wid+d*y*wid for x,y in profile])
            dryw=max(0.,(t-dry_tip)/(1-dry_tip)) if not straw else .55*t
            tint=(col*(.59+.48*t)*(1-dryw)+dry*dryw)
            cs.append([tint*(.96+.09*(j==1)-.16*(j>2)) for j in range(len(profile))])
        body(rings,stops,cs,.17)
    if kind=='cattail':
        for s in range(3):
            a=r.random()*TAU; pos=np.array([.15*math.cos(a),-.018,.15*math.sin(a)]);h=(1.05+.41*r.random())*mx
            tilt=np.array([r.uniform(-.13,.13),0,r.uniform(-.13,.13)]); n=(9,6,4)[lod];rad=r.uniform(.016,.025); lower=r.uniform(.71,.79)
            # Stem, dense female spike (neck, rounded ends) and bare male spike above.
            stops=[0,.28,lower-.016,lower,lower+.013,.922,.938,.949,.984,1.]
            widths=[.42,.37,.27,.44,.94,1.,.82,.22,.14,.055];greens=np.array([.064,.121,.031]);head=np.array([.095,.045,.017])
            rings=[];cs=[]
            for j,(t,w) in enumerate(zip(stops,widths)):
                c=pos+np.array([0.,h*t,0.])+tilt*t*t; rings.append([c+rad*w*np.array([math.cos(a+i*TAU/n),0.,math.sin(a+i*TAU/n)]) for i in range(n)])
                base=(head if 3<=j<=7 else greens) if j<=7 else head*np.array([1.55,1.61,1.71])
                cs.append([base*(.89+.16*math.sin(a+i*TAU/n+t*4)) for i in range(n)])
            body(rings,stops,cs,.60)
    return m


def export(path):
    blob=bytearray(); views=[]; acc=[]; nodes=[]; meshes=[]
    def add(arr,t,ct,tar,box=False):
        while len(blob)%4:blob.append(0)
        start=len(blob); raw=arr.tobytes();blob.extend(raw)
        a=dict(bufferView=len(views),componentType=ct,count=len(arr),type=t)
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(raw),target=tar))
        if box:a.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
        if ct==5121:a['normalized']=True
        acc.append(a);return len(acc)-1
    for kind in ['lily','duckweed','cattail','sedge','grass']:
        for k,seed in enumerate(SEEDS):
            for lod in range(3):
                m=lilies(seed,k,lod) if kind=='lily' else (duck(seed,lod) if kind=='duckweed' else reed_mesh(seed,kind,lod))
                p,n,uv,col,f=m.arrays(); assert len(p)<65535
                attr={name:add(a,t,c,34962,name=='POSITION') for name,a,t,c in [('POSITION',p,'VEC3',5126),('NORMAL',n,'VEC3',5126),('TEXCOORD_0',uv,'VEC2',5126),('COLOR_0',col,'VEC4',5121)]}
                name=f'{kind}_{k}_l{lod}'
                nodes.append(dict(name=name,mesh=len(meshes)));meshes.append(dict(name=name,primitives=[dict(attributes=attr,indices=add(f,'SCALAR',5123,34963),mode=4)]))
                print(name,len(p),len(f)//3)
    doc=dict(asset=dict(version='2.0',generator='Caddo water plant bake'),buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=acc,meshes=meshes,nodes=nodes,scene=0,scenes=[dict(nodes=list(range(len(nodes))))])
    j=bytearray(json.dumps(doc,separators=(',',':')).encode());j.extend(b' '*((-len(j))%4));blob.extend(b'\0'*((-len(blob))%4))
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(blob))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(blob),b'BIN\0')+blob)


if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('out',type=Path);out=a.parse_args().out;out.mkdir(parents=True,exist_ok=True)
    export(out/'summer_aquatics.glb');tile(out/'duckweed_detail.webp')
    for name in ('summer_aquatics.glb','duckweed_detail.webp'):
        b=(out/name).read_bytes();print(name,len(b),hashlib.sha256(b).hexdigest())
