"""Closed bank shelves with erosional through-holes; grounded river litter & sedges.
The shelftops use published scan heights. The shore outline, pockets, leaves, and
plants are original geometry, not photographic planes. Every primitive is checked
for two opposed faces per edge, nonzero triangles and positive solid volume.
"""
import argparse, json, struct, hashlib, math
from collections import Counter
from pathlib import Path
import numpy as np
from bake_scans import height,norm,source_dir

class Mesh:
    def __init__(self): self.p=[];self.c=[];self.u=[];self.f=[]
    def vert(self,p,c,u): self.p.append(p); self.c.append(c);self.u.append(u);return len(self.p)-1
    def add(self,o):
        n=len(self.p);self.p.extend(o.p);self.c.extend(o.c);self.u.extend(o.u)
        self.f.extend(tuple(k+n for k in t) for t in o.f)
    def validate(self):
        p=np.asarray(self.p,dtype='f8');t=np.asarray(self.f,dtype='i4')
        a,b,c=(p[t[:,i]] for i in range(3));area=np.cross(b-a,c-a);
        if np.any(np.sum(area*area,axis=1)<1e-30): raise ValueError('degenerate face')
        volume=float(np.sum(np.einsum('ij,ij->i',a,np.cross(b,c)))/6)
        if volume<0: self.f=[(a,c,b) for a,b,c in self.f];volume=-volume
        if volume<=1e-14:raise ValueError('zero volume')
        es=np.concatenate((t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]))
        pairs,counts=np.unique(np.sort(es,axis=1),axis=0,return_counts=True)
        if np.any(counts!=2) or np.unique(es,axis=0).shape[0]!=len(es):raise ValueError('nonmanifold or inward face')
        return volume
    def arrays(self):
        p=np.array(self.p,dtype='<f4');t=np.array(self.f,dtype='<u2')
        a,b,c=[p[t[:,i]] for i in range(3)]
        normals=np.cross(b-a,c-a);n=np.zeros_like(p)
        for i in range(3):np.add.at(n,t[:,i],normals)
        ls=np.linalg.norm(n,axis=1)
        assert np.min(ls)>1e-15
        n=(n/ls[:,None]).astype('<f4'); c=np.rint(np.clip(self.c,0,1)*255).astype('u1');u=np.array(self.u,'<f4')
        # Preserve the solid winding. At a concave chip or the tightly keeled
        # leaf edge, area-smoothed normals can point into the neighbouring face;
        # split only its offending corner(s). Do not flip any triangles.
        unit=normals/np.linalg.norm(normals,axis=1)[:,None]
        fi,corner=np.nonzero(np.einsum('fci,fi->fc',n[t],unit)<.02)
        if len(fi):
            original=t[fi,corner]; base=len(p)
            p=np.vstack((p,p[original]));n=np.vstack((n,unit[fi]));u=np.vstack((u,u[original]));c=np.vstack((c,c[original]))
            assert len(p)<65535
            t[fi,corner]=np.arange(base,len(p),dtype='u2')
        return p,n,c,u,t
def solid_mask(sdf,attrib,xmid,zmid,nx,nz,bottom,round_edge=0., bevel_drop=.01):
    """Clip a regular triangle lattice against a signed contour. Reuse edge
    intersections exactly, including on holes, then bevel and close both sides."""
    xx=np.linspace(-xmid,xmid,nx+1);zz=np.linspace(-zmid,zmid,nz+1)
    p2=np.stack(np.meshgrid(xx,zz),axis=-1).reshape(-1,2);val=np.array([sdf(x,z) for x,z in p2])
    m=Mesh(); used={};edges={};nrow=nx+1
    def insert(k,p):
        if k not in used:
            x,z=p;y,c,u=attrib(x,z)
            used[k]=m.vert((x,y,z),c,u)
        return used[k]
    for j in range(nz):
        for i in range(nx):
            q=j*nrow+i
            for tri in ((q,q+nrow,q+nrow+1),(q,q+nrow+1,q+1)):
                poly=[]
                for a,b in zip(tri,(tri[1],tri[2],tri[0])):
                    if val[a]>0:poly.append(insert(a,p2[a]))
                    if (val[a]>0)!=(val[b]>0):
                        k=(min(a,b),max(a,b)); frac=val[a]/(val[a]-val[b])
                        poly.append(insert(k,p2[a]+(p2[b]-p2[a])*frac))
                for k in range(1,len(poly)-1):m.f.append((poly[0],poly[k],poly[k+1]))
    top=len(m.p);faces=list(m.f)
    for a,b,c in faces:
        for i,j in ((a,b),(b,c),(c,a)):
            if (j,i) in edges:del edges[j,i]
            else:edges[i,j]=True
    for i,(x,y,z) in enumerate(m.p[:top]):
        m.vert((x,bottom(x,y,z),z),m.c[i],m.u[i])
    m.f.extend((a+top,c+top,b+top) for a,b,c in faces)
    mid={}
    if round_edge:
        for i in set(v for pair in edges for v in pair):
            x,y,z=m.p[i];e=.00017
            gx=(sdf(x+e,z)-sdf(x-e,z))/(2*e);gz=(sdf(x,z+e)-sdf(x,z-e))/(2*e);d=math.hypot(gx,gz)
            mid[i]=m.vert((x-round_edge*gx/max(d,1.e-6),y-bevel_drop,z-round_edge*gz/max(d,1.e-6)),m.c[i],m.u[i])
    def join(a,b,u,v):m.f.extend([(b,a,u),(b,u,v)])
    for a,b in edges:
        if mid:
            join(a,b,mid[a],mid[b]);join(mid[a],mid[b],a+top,b+top)
        else:join(a,b,a+top,b+top)
    m.validate()
    return m
def linear(x):return np.clip(np.power(np.maximum(x,0)/255.,2.2),0,1)
def field(h,u,v):
    x=(u%1)*h.shape[1];y=(v%1)*h.shape[0];a,b=int(x),int(y);x-=a;y-=b
    return (h[b,a]*(1-x)+h[b,(a+1)%h.shape[1]]*x)*(1-y)+(h[(b+1)%h.shape[0],a]*(1-x)+h[(b+1)%h.shape[0],(a+1)%h.shape[1]]*x)*y
def laje(k,lod,h):
    rng=np.random.default_rng(81170+41*k); R=(2.15+.51*k,1.05+.13*k);ph=rng.random(8)*math.tau
    holes=[(rng.uniform(-.68,.68)*R[0],rng.uniform(-.46,.46)*R[1],rng.uniform(.13,.23),rng.uniform(.080,.16)) for _ in range(3+k%3)]
    pits=[(rng.uniform(-.91,.91)*R[0],rng.uniform(-.79,.79)*R[1],rng.uniform(.09,.26),rng.uniform(.065,.17),rng.uniform(.028,.079)) for _ in range(22+k)]
    def sdf(x,z):
        ax=x/R[0];az=z/R[1];angle=math.atan2(az,ax)
        rim=.87+.072*math.sin(3*angle+ph[1])+.068*math.sin(5*angle+ph[2])+.035*math.sin(8*angle+ph[3])+.022*math.cos(12*angle+ph[4])
        # A cleft bitten out of the tongue opens into the river, not a mask painted onto it.
        s=(rim-math.hypot(ax,az))*R[1]
        bite=math.hypot((x-R[0]*.28)/.27,(z+R[1]*.92)/(.38*R[1]))-1
        s=min(s,bite*.27)
        for j,(xx,zz,rx,rz) in enumerate(holes):
            aa=math.atan2((z-zz)/rz,(x-xx)/rx)
            s=min(s,(math.hypot((x-xx)/rx,(z-zz)/rz)-1-.10*math.sin(3*aa+ph[j]))*min(rx,rz))
        return s
    def attr(x,z):
        fine=field(h,x*.46+ph[0],z*.46+ph[1])
        edge=np.clip(sdf(x,z)/.125,0,1)
        pitted=sum(a*math.exp(-2.5*((x-xx)**2/rx**2+(z-zz)**2/rz**2)) for xx,zz,rx,rz,a in pits)
        rise=.052+.020*math.sin(x*2.07+z*.85+ph[1])+.018*math.cos(x*.84-z*1.7+ph[4])+.095*fine
        y=rise-.026*(1-edge)**2-pitted
        oxide=np.clip(.33+.31*math.cos(x*1.25+ph[3])+.24*math.sin(z*1.08+ph[5]),0,1)
        return y,(.52+.45*fine,.25+.65*edge,.23+.64*oxide,1),(x*.5,z*.5)
    n=(72,39,24)[lod]
    return solid_mask(sdf,attr,R[0]*1.17,R[1]*1.18,n,round(n*(R[1]/R[0])*1.12),lambda x,y,z:-.13-.028*math.sin(x*2.4+ph[1])-.016*math.cos(z*3.1),.012 if lod<2 else .008,.026)
def leaf(k,lod):
    r=np.random.default_rng(81184+19*k);length=[.143,.184,.125,.226,.161,.273][k];width=[.037,.041,.032,.056,.029,.016][k]
    ph=r.random()*6;curve=r.uniform(-.27,.34);skew=r.uniform(.05,.22)
    def basis(x,z):
        t=x/length+.5
        w=width*(max(.0001,math.sin(math.pi*np.clip(t,0,1)))**(.76 if k!=5 else .54))*(1+skew*(1-2*t))
        center=width*curve*math.sin(math.pi*t)*math.sin(2*t+ph)
        return t,w,(z-center)/max(w,.0001)
    def sdf(x,z):
        t,w,a=basis(x,z);s=min(t*length,(1-t)*length,(1-abs(a))*w)
        if k in (2,4):
            s=min(s,(math.hypot((x-length*.169)/(.0153 if k==2 else .010),(z-width*.61)/.0085)-1)*.0085)
        if k==3:s=min(s,(math.hypot((x+length*.14)/.0103,(z+width*.74)/.0121)-1)*.0103)
        return s
    pigment=np.array([[118,96,51],[103,78,50],[143,102,55],[78,73,39],[116,81,50],[143,127,80]][k],float)
    def attr(x,z):
        t,w,a=basis(x,z); aa=abs(a);rib=math.exp(-aa*12);fold=.0025*math.cos(7*t+ph)*a+.0048*min(aa,1)**1.45
        veins=max(0,math.cos((t*6.5-aa*.65)*math.tau))**10
        y=.002+.013*max(0.,t-.42)**2+.011*max(0.,.26-t)**2+.0048*rib*(math.sin(np.clip(t,0,1)*math.pi))+.0014*veins*(1-aa)+fold
        col=linear(pigment*(.79+.19*(1-aa)+.15*t+.17*rib+.08*veins))
        return y,(*col,1),(t,a*.5+.5)
    n=(29,14)[lod]
    return solid_mask(sdf,attr,length*.54,width*1.35,n,(14,8)[lod],lambda x,y,z:y-.00095,0.)
def lobed(k,lod): # individual sorted quartz/ferruginous bed chips; closed, not disks
    r=np.random.default_rng(81197+k);n=(12,8)[lod]
    ph=r.random(4)*6;m=Mesh();ell=[(1.,.73,.66),(1.,.60,.86),(1.,.84,.71),(1.,.58,.75)][k]
    palette=np.array([[174,164,142],[144,106,78],[205,193,166],[134,111,96]][k])
    rings=[]
    for j,(height_,rad) in enumerate([(-.32,.44),(-.18,.92),(.05,1.),(.28,.84),(.41,.30)]):
        ring=[]
        for i in range(n):
            a=i*math.tau/n;f=1+.11*math.sin(3*a+ph[0])+.045*math.sin(5*a+ph[1])+.054*math.sin(2*a+j*.4)
            x=rad*.5*ell[0]*f*math.cos(a);z=rad*.5*ell[2]*f*math.sin(a)
            y=height_*ell[1]+.041*math.cos(a+ph[2])+.015*math.sin(4*a+j*.41)
            ring.append(m.vert((x,y,z),(*linear(palette*(.85+.15*math.sin(2.3*a+ph[2])+j*.028)),1),(x,z)))
        rings.append(ring)
    close_rings(m,rings);m.validate();return m
def close_rings(m,rs):
    n=len(rs[0])
    for r,q in zip(rs,rs[1:]):
        for i in range(n):
            j=(i+1)%n;m.f.extend([(r[i],q[i],r[j]),(r[j],q[i],q[j])])
    for end,invert in ((rs[0],False),(rs[-1],True)):
        center=m.vert(np.mean([m.p[i] for i in end],axis=0),np.mean([m.c[i] for i in end],axis=0),(.5,.5))
        for i in range(n):
            a,b=end[i],end[(i+1)%n];m.f.append((center,b,a) if invert else (center,a,b))
def culm(points,widths,colours,sides=5):
    m=Mesh();rs=[];pts=np.array(points)
    for i,p in enumerate(pts):
        d=pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)];d/=np.linalg.norm(d)
        t=np.cross([0,1,0],d)
        if np.linalg.norm(t)<.01:t=np.cross([1,0,0],d)
        t/=np.linalg.norm(t);v=np.cross(d,t)
        ring=[]
        for j in range(sides):
            a=j*math.tau/sides;u,w=widths[i]
            ring.append(m.vert(p+t*u*math.cos(a)+v*w*math.sin(a),(*linear(np.array(colours[i])*(.93+.07*math.cos(a))),1),(j/sides,i/(len(pts)-1))))
        rs.append(ring)
    close_rings(m,rs);m.validate();return m
def sedge(k,lod):
    r=np.random.default_rng(86619+54*k);m=Mesh();count=[19,24,16][k]
    for n in range(count):
        a=n*2.39996+r.uniform(-.22,.22);h=r.uniform(.18,.41)*(1+.16*k);lean=r.uniform(.10,.32);w=r.uniform(.0034,.0077)
        o=np.array([r.uniform(-.027,.027),-.014,r.uniform(-.03,.03)]);d=np.array([math.cos(a),0,math.sin(a)]);cross=np.array([-d[2],0,d[0]])
        bend=r.uniform(-.17,.17)
        if lod==1 and n%4==0:continue
        pts=[];widths=[];cols=[]
        for t in np.linspace(0,1,(8,5)[lod]):
            p=o+d*lean*t**1.42+np.array([0.,h*(1.53*t-.72*t*t-.23*t**4),0.])+cross*lean*bend*t*t
            scale=.058+max(0.,1-t)**.7
            pts.append(p);widths.append((w*scale,max(.00014,w*.185*scale)));cols.append(np.array([56,66,31])*(1-t)+np.array([112,126,56])*t)
        m.add(culm(pts,widths,cols,5 if lod==0 else 4))
    for cl in range(3):
        a=cl*2.4+k;o=np.array([math.sin(a)*.026,-.013,math.cos(a)*.035]);end=o+np.array([math.cos(a)*.09,.275+.028*cl,math.sin(a)*.085]);v=end-o
        m.add(culm([o,o+v*.53,end],[(.0021,.0021),(.0019,.0019),(.0015,.0015)],[[58,71,32],[83,100,57],[110,115,61]]))
        for seed in range(3 if lod==0 else 2):
            lean=np.array([math.sin(a+seed*2)*.013,.013,math.cos(a+seed*2)*.013]);q=end-lean*.6
            m.add(culm([q,q+lean*.36,q+lean,q+lean*1.35],[(.0008,.0007),(.0035,.0026),(.0031,.002),(.0005,.0005)],[[80,76,41],[109,91,45],[120,96,50],[89,74,40]]))
    return m
def save(path,kinds):
    views=[];buf=bytearray();access=[];meshes=[];nodes=[];report={}
    def pack(v,typ,idx,target,bounds=False):
        while len(buf)%4:buf.append(0)
        d=dict(bufferView=len(views),componentType=idx,count=len(v),type=typ)
        if idx==5121:d['normalized']=True
        if bounds:d.update(min=v.min(0).tolist(),max=v.max(0).tolist())
        views.append(dict(buffer=0,byteOffset=len(buf),byteLength=v.nbytes,target=target));buf.extend(v.tobytes());access.append(d);return len(access)-1
    for name,m in kinds:
        vol=m.validate();p,n,c,u,t=m.arrays()
        v=dict(POSITION=pack(p,'VEC3',5126,34962,True),NORMAL=pack(n,'VEC3',5126,34962),COLOR_0=pack(c,'VEC4',5121,34962),TEXCOORD_0=pack(u,'VEC2',5126,34962))
        nodes.append(dict(name=name,mesh=len(meshes)));meshes.append(dict(name=name,primitives=[dict(attributes=v,indices=pack(t.reshape(-1),'SCALAR',5123,34963),mode=4)]))
        report[name]=dict(triangles=len(t),signed_volume_m3=round(vol,10),boundary_edges=0,inconsistent_edges=0)
    j=dict(asset=dict(version='2.0',generator='Rio Negro bank'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,buffers=[dict(byteLength=len(buf))],bufferViews=views,accessors=access)
    raw=json.dumps(j,separators=(',',':')).encode();raw+=b' '*((-len(raw))%4);buf.extend(b'\x00'*((-len(buf))%4))
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(raw)+len(buf))+struct.pack('<I4s',len(raw),b'JSON')+raw+struct.pack('<I4s',len(buf),b'BIN\x00')+buf)
    print(path.name,path.stat().st_size,hashlib.sha256(path.read_bytes()).hexdigest());return report
def bake(raw,out):
    h=norm(height(source_dir(raw)['dry_riverbed_rock','Displacement']))
    kinds=[(f'laje_{k}_l{l}',laje(k,l,h)) for k in range(4) for l in range(3)]
    kinds += [(f'{key}_{k}_l{l}',fn(k,l)) for key,fn,count in [('leaf',leaf,6),('chip',lobed,4),('sedge',sedge,3)] for k in range(count) for l in range(2)]
    return save(out,kinds)
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('raw',type=Path);a.add_argument('out',type=Path);a.add_argument('--report',type=Path);p=a.parse_args();rep=bake(p.raw,p.out)
    if p.report:p.report.write_text(json.dumps(rep,indent=2)+'\n')
    print('verified',len(rep),'meshes;',sum(x['triangles'] for x in rep.values()),'triangles across all LODs')
