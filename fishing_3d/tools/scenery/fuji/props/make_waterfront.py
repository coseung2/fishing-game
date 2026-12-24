#!/usr/bin/env python3
"""Bake the Fuji furnisher's original, metre-scale joinery. No downloads or scene RNG.
Python 3 + numpy. Writes editable Wavefront geometry (not an encoded binary);
Godot imports it to ArrayMesh and precomputes LODs. Surface slots bind to the
project's existing CC0 scans at runtime. Axes and pivots are Godot Y-up, -Z north.
"""
from __future__ import annotations
import argparse, collections, math, pathlib, hashlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[4]  # fishing_3d
DEST = ROOT / 'assets/photoreal/fuji/props'
MATS = ('cedar','vermilion','soot','granite','copper','iron','wick','lantern_moss')
PI = math.pi
X, Y, Z = np.eye(3)
def v(a): return np.asarray(a, dtype=float)
def unit(a):
    l=np.linalg.norm(a)
    if l < 1e-9: raise ValueError(f'zero direction: {a}')
    return a/l
def f(n):
    n = round(n, 5)
    return '0' if abs(n)<.000005 else f'{n:.5f}'.rstrip('0').rstrip('.')
def rect(w,h,b):
    x,y=w/2,h/2
    b=min(b,.82*x,.82*y)
    return v([(-x+b,-y),(x-b,-y),(x,-y+b),(x,y-b),(x-b,y),(-x+b,y),(-x,y-b),(-x,-y+b)])
def oval(w,h,n,phase=0):
    a=np.arange(n)*(2*PI/n)+phase
    return np.stack((w/2*np.cos(a),h/2*np.sin(a)),axis=-1)
def sections(size,n):
    a=np.array(size,float)
    return np.tile(a,(n,1)) if a.ndim==1 else a
class Model:
    def __init__(self,name):
        self.name=name; self.parts=0; self.faces=collections.defaultdict(list)
        self._part_faces=[]; self.ranges=[]; self.uv0=(0.,0.)
    def begin(self):
        self.parts+=1
        # Different patches of the scan; same immutable recipe on every bake.
        self.uv0=np.array(((self.parts*.61803399)%1,(self.parts*.75487767)%1))
        self._part_faces=[]
        self.ranges.append(self._part_faces)
    def tri(self,mat,ps,us,out,ns=None):
        ps=np.array(ps); us=np.array(us)+self.uv0
        flat=np.cross(ps[1]-ps[0],ps[2]-ps[0]); area=np.linalg.norm(flat)
        if area < 1e-12: raise ValueError(f'{self.name} {mat}: zero triangle')
        order=[0,1,2]
        if flat @ out<0: flat *= -1; order=[0,2,1]
        if ns is None: ns=[flat/area]*3
        else:
            ns=[unit(v(n)) for n in ns]
            if any(n @ flat < -1e-7 for n in ns): raise ValueError(f'{self.name} {mat}: wrong smooth normal')
        face=tuple((tuple(ps[i]),tuple(us[i]),tuple(ns[i])) for i in order)
        self.faces[mat].append(face)
        self._part_faces.append(tuple(tuple(np.round(ps[i],5)) for i in order))
    def quad(self,mat,p,u,out,n=None):
        for a,b,c in ((0,1,2),(0,2,3)):
            ix=(a,b,c)
            self.tri(mat,[p[i] for i in ix],[u[i] for i in ix],out,None if n is None else [n[i] for i in ix])
    def rings(self,mat,rings,lengths=None,smooth=False,uv_scale=1.,hint=None):
        """Closed swept polygon. Caps share their ring's vertices. No backface copies.
        Periodic UV seam, scan grain travels along V (rather than across a beam)."""
        self.begin()
        rs=np.array(rings,float)
        centers=rs.mean(axis=1); rows,cols,_=rs.shape
        if lengths is None: lengths=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(centers,axis=0),axis=1))]
        # Use the broadest ring for near-pointed e.g. finials and oar blades.
        k=np.argmax(np.sum(np.linalg.norm(rs-centers[:,None,:],axis=2),axis=1))
        per=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(np.vstack((rs[k],rs[k,0])),axis=0),axis=1))]
        for j in range(rows-1):
            for i in range(cols):
                i2=(i+1)%cols
                pts=[rs[j,i],rs[j,i2],rs[j+1,i2],rs[j+1,i]]
                dirs=[pts[0]-centers[j],pts[1]-centers[j],pts[2]-centers[j+1],pts[3]-centers[j+1]]
                out=sum(dirs)
                uv=np.array([(per[i],lengths[j]),(per[i+1],lengths[j]),(per[i+1],lengths[j+1]),(per[i],lengths[j+1])])*uv_scale
                # For lobed caps/profile steps point normals along the geometry, not outward vertically by fiat.
                face_n=np.cross(pts[1]-pts[0],pts[3]-pts[0])
                if np.linalg.norm(face_n)<1e-9: face_n=np.cross(pts[2]-pts[0],pts[3]-pts[0])
                # Handles horizontal annular landings as well as tapered posts.
                if abs(face_n @ out) < 1e-10:
                    out=hint[j] if hint is not None else np.cross(rs[j,i2]-rs[j,i],rs[j+1,i]-rs[j,i])
                self.quad(mat,pts,uv,out,dirs if smooth else None)
        for j,out in [(0,centers[0]-centers[1]),(-1,centers[-1]-centers[-2])]:
            normal=unit(out); ax=unit(rs[j,0]-centers[j]); ay=unit(np.cross(normal,ax))
            for i in range(cols):
                p=[centers[j],rs[j,i],rs[j,(i+1)%cols]]
                uv=[[.0,.0]]+[[np.dot(q-centers[j],ax)*uv_scale,np.dot(q-centers[j],ay)*uv_scale] for q in p[1:]]
                self.tri(mat,p,uv,normal)
    def sweep(self,mat,path,size,bevel=.012,round_n=0,up=Y,uv=1.,smooth=False):
        p=np.array(path,float); sizes=sections(size,len(p)); rs=[]
        for j,(ctr,(w,h)) in enumerate(zip(p,sizes)):
            tg=unit(p[min(j+1,len(p)-1)]-p[max(0,j-1)])
            use_up=up if abs(tg @ up)<.97 else (Z if abs(tg @ Z)<.9 else X)
            right=unit(np.cross(use_up,tg)); above=np.cross(tg,right)
            section=oval(w,h,round_n) if round_n else rect(w,h,bevel)
            rs.append(ctr+section[:,:1]*right+section[:,1:]*above)
        self.rings(mat,rs,smooth=smooth,uv_scale=uv)
    def rail(self,mat,a,b,w,h,bevel=.012,up=Y):
        self.sweep(mat,[a,b],(w,h),bevel=bevel,up=up)
    def turn(self,mat,x,z,profile,n=16,phase=0.,rough=0.,smooth=False):
        """Turned / hand-hewn component; profile: (height, rx[,rz[, roof corner lift]])."""
        rs=[]
        for j,r in enumerate(profile):
            h,rx=r[:2]; rz=r[2] if len(r)>2 else rx; lift=r[3] if len(r)>3 else 0.
            a=np.arange(n)*2*PI/n+phase
            irregular=1+rough*(np.sin(3*a+.73)+.46*np.cos(5*a+j*.54))
            rs.append(np.stack((x+rx*irregular*np.cos(a),h+lift*(.5+.5*np.cos(4*(a-phase))),z+rz*irregular*np.sin(a)),axis=-1))
        self.rings(mat,rs,smooth=smooth)
    def eye(self,mat,center,ax,ay,rx,ry,wire):
        """Forged closed elliptical eye; no cap seam or flat cutout."""
        self.begin(); center=v(center); ax=unit(ax); ay=unit(ay); normal=unit(np.cross(ax,ay))
        n=18; k=8; rings=[]; smooth=[]
        for i in range(n):
            a=i*2*PI/n; c=center+ax*rx*math.cos(a)+ay*ry*math.sin(a)
            rad=unit(ax*ry*math.cos(a)+ay*rx*math.sin(a))
            dirs=[rad*math.cos(j*2*PI/k)+normal*math.sin(j*2*PI/k) for j in range(k)]
            rings.append([c+wire*g for g in dirs]);smooth.append(dirs)
        for i in range(n):
            for j in range(k):
                ij=((i,j),((i+1)%n,j),((i+1)%n,(j+1)%k),(i,(j+1)%k))
                ns=[smooth[a][b] for a,b in ij]
                uv=((i/n,j/k),((i+1)/n,j/k),((i+1)/n,(j+1)/k),(i/n,(j+1)/k))
                self.quad(mat,[rings[a][b] for a,b in ij],uv,sum(ns),ns)
    def export(self,d):
        # Text source is small enough to diff and is not a disguised binary payload.
        tables=[{}, {}, {}]
        strings=[]; triangle_count=0
        for mat in MATS:
            if mat not in self.faces: continue
            strings.append('usemtl fuji_'+mat)
            for face in self.faces[mat]:
                corners=[]
                for vert in face:
                    idx=[]
                    for k,x in enumerate(vert):
                        key=tuple(f(q) for q in x)
                        idx.append(tables[k].setdefault(key,len(tables[k])+1))
                    corners.append('/'.join(map(str,idx)))
                strings.append('f '+' '.join(corners)); triangle_count+=1
        txt=['# Original Fuji joinery; regenerate with tools/scenery/fuji/props/make_waterfront.py.',
             'mtllib fuji_slots.mtl','o '+self.name]
        for typ,tab in zip(('v','vt','vn'),tables):
            txt += [typ+' '+' '.join(val) for val in tab]
        raw=('\n'.join(txt+strings)+'\n').encode('ascii')
        allp=np.array([[float(c) for c in xyz] for xyz in tables[0]])
        # Validate both orientation and welded edge incidence per physical component (intentional interlocks are separate).
        for part,faces in enumerate(self.ranges):
            edges=collections.Counter(); inward=0.;
            for a,b,c in faces:
                aa,bb,cc=np.array([a,b,c]); inward+=aa @ np.cross(bb,cc) / 6.
                for p1,p2 in ((a,b),(b,c),(c,a)):
                    if p1==p2: raise ValueError(f'{self.name}[{part}]: collapsed side')
                    edges[(p1,p2)]+=1
            bad=[(a,b) for (a,b),k in edges.items() if k!=1 or edges[(b,a)]!=1]
            if bad or inward<1e-10: raise ValueError(f'{self.name}[{part}]: non-watertight/inward part {len(bad)}, volume {inward:.7f}')
        with open(d/(self.name+'.obj'),'wb') as file: file.write(raw)
        print(f'{self.name}: parts={self.parts} tris={triangle_count} slots={len(self.faces)} bytes={len(raw)} '
              f'bounds={allp.min(axis=0).round(3)} to {allp.max(axis=0).round(3)} sha256={hashlib.sha256(raw).hexdigest()}')

def torii():
    m=Model('torii')
    for sign in (-1,1):
        # Hashira rise inward from individually hooped, black waterline sleeves.
        x=2.1*sign
        m.sweep('vermilion',[(x+.06*sign,-.71,0),(x+.035*sign,.22,0),(x-.12*sign,5.60,0)],
                [(.59,.59),(.593,.593),(.51,.51)],round_n=24,smooth=True)
        m.turn('soot',x+.055*sign,0,[(-1,.337),(-.96,.355),(-.50,.354),(.14,.335),(.19,.326)],24,smooth=True)
        for y in (-.5,.10):
            m.turn('iron',x+.055*sign,0,[(y,.354),(y+.008,.359),(y+.047,.356),(y+.053,.348)],24,smooth=True)
        m.rail('cedar',(x-.21,4.44,-.015),(x+.20,4.465,-.015),.37,.075,.011)
    # Rounded-corner nuki, shimaki and a continuous, cambered kasagi with lipped black cap.
    m.rail('vermilion',(-2.8,4.30,0),(2.8,4.30,0),.31,.36,.027)
    m.rail('vermilion',(0,4.45,0),(0,5.46,0),.31,.28,.024,up=Z)
    m.rail('soot',(-.197,4.94,.171),(.197,4.94,.171),.042,.585,.017)
    for s in (-1,1): m.rail('copper',(-.205,4.94+s*.29,.18),(.205,4.94+s*.29,.18),.043,.026,.006)
    for mat,half,y0,upturn,width,rise in [('vermilion',3.45,5.42,.255,.46,.24),('vermilion',3.73,5.61,.30,.53,.24),('soot',3.82,5.82,.35,.62,.16),('soot',3.80,5.904,.35,.49,.052)]:
        t=np.linspace(-1,1,25)
        m.sweep(mat,[(half*a,y0+upturn*abs(a)**2.65,0) for a in t],
                [(width*(1+.035*abs(a)),rise*(1+.08*abs(a))) for a in t],bevel=.021)
    return m

def lantern_crevice_moss(m):
    # Render-only mm-scale moss pads actually grown from a granite triangle;
    # never an unattached sphere or ground-cover clump. Local fixed seed only.
    rng=np.random.default_rng(671228)
    eligible=[]
    for face in m.faces['granite']:
        a,b,c=np.array([q[0] for q in face]); ctr=(a+b+c)/3
        normal=np.cross(b-a,c-a); area=np.linalg.norm(normal)/2
        if area<.00015 or not (.015<ctr[1]<.34 or .99<ctr[1]<1.12): continue
        n=unit(normal)
        if n[1]<-.25: continue  # no conspicuous hanging lumps below the eave
        eligible.append((a,b,c,n,area))
    weights=np.array([q[4]*(.8+(.3 if q[3][2]<0 else 0)) for q in eligible]);weights/=weights.sum()
    count=0; max_contact=0.; max_leaf=0.
    for idx in rng.choice(len(eligible),size=min(15,len(eligible)),replace=False,p=weights):
        a,b,c,n,_=eligible[idx]; u=unit(b-a); vdir=np.cross(n,u)
        bary=rng.uniform(.23,.77,3); bary/=bary.sum(); foot=a*bary[0]+b*bary[1]+c*bary[2]
        for k in range(5):
            q=foot+(u*rng.uniform(-.015,.015)+vdir*rng.uniform(-.011,.011))
            rad=float(rng.uniform(.0038,.0072)); ry=rad*rng.uniform(.55,.88)
            # footprint is entirely on the selected triangle; every point
            # of the shell is within 5mm of the true underlying plane.
            ds=[np.dot(np.cross(e1-e0,q-e0),n)/np.linalg.norm(e1-e0) for e0,e1 in ((a,b),(b,c),(c,a))]
            if min(ds)<rad+.001: continue
            angle=np.arange(7)*2*PI/7+rng.uniform(0,2*PI)
            height=float(rng.uniform(.0022,.0048)); rings=[]
            for y,factor in ((-.0007,.56),(.0006,1.),(height,.24)):
                ring=[q+n*y+factor*(u*rad*np.cos(t)+vdir*ry*np.sin(t)) for t in angle]
                for p in ring:
                    depth=abs(np.dot(p-a,n)); max_contact=max(max_contact,depth)
                    proj=p-n*np.dot(p-a,n)
                    assert min(np.dot(np.cross(e1-e0,proj-e0),n)/np.linalg.norm(e1-e0) for e0,e1 in ((a,b),(b,c),(c,a)))>=-1e-8
                rings.append(ring)
            m.rings('lantern_moss',rings,smooth=False)
            count+=1;max_leaf=max(max_leaf,2*rad)
    assert count>=20 and max_contact<.005
    print(f'lantern: {count} true contact pads, max relief {1000*max_contact:.3f}mm, max diameter {1000*max_leaf:.3f}mm')

def lantern():
    m=Model('lantern')
    m.turn('granite',0,0,[(-.035,.395),(.012,.425),(.105,.423),(.203,.392),(.235,.345),(.252,.281),(.285,.22)],8,PI/8,.014)
    m.turn('granite',0,0,[(.258,.20),(.295,.213),(.34,.185),(.39,.157),(.69,.141),(.85,.148),(.89,.171),(.933,.172),(.954,.151),(.99,.147),(1.03,.177)],12,PI/12,.013)
    m.turn('granite',0,0,[(.993,.155),(1.019,.183),(1.058,.213),(1.097,.255),(1.12,.295),(1.142,.313),(1.191,.309),(1.211,.279)],8,PI/8,.014)
    # A genuinely open hibukuro: square door and opposite windows see through to the oil cup.
    for x in (-.185,.185):
        for z in (-.185,.185):
            m.rail('granite',(x,1.188,z),(x*.96,1.625,z*.96),.10,.10,.019)
    for z in (-.19,.19):
        for y in (1.236,1.604): m.rail('granite',(-.207,y,z),(.207,y,z),.082,.062,.013)
    for x in (-.19,.19):
        # Stone mullion and lintel break the light into narrow slits from the side.
        for y in (1.236,1.604): m.rail('granite',(x,y,-.207),(x,y,.207),.082,.062,.013)
        m.rail('granite',(x,1.255,0),(x,1.59,0),.037,.054,.008)
    m.turn('iron',0,0,[(1.208,.057),(1.22,.064),(1.26,.066),(1.27,.036)],12,smooth=True)
    m.turn('wick',0,0,[(1.26,.008),(1.28,.025),(1.303,.024),(1.335,.014),(1.36,.003)],10,smooth=True)
    # Four ridges rise to the jewel; low edges flare slightly upwards at the corners.
    m.turn('granite',0,0,[(1.614,.237),(1.637,.285),(1.649,.459,.459,.021),(1.682,.483,.483,.029),(1.714,.471,.471,.027),
                        (1.77,.338,.338,.023),(1.843,.219,.219,.018),(1.94,.125,.125,.008),(1.965,.106)],16,PI/4,.007)
    m.turn('granite',0,0,[(1.953,.10),(1.978,.109),(2.008,.084),(2.036,.068),(2.076,.095),(2.118,.09),(2.166,.049),(2.208,.012),(2.213,.007)],12,PI/12,.008)
    lantern_crevice_moss(m)
    return m

def shrine():
    m=Model('shrine')
    # Irregular ashlar plinth, its individual skirtings, perimeter sill and board floor.
    for iz,z in enumerate((-.69,.69)):
        for j in range(4):
            a=-1.596+j*.8; b=a+.796; yc=.255+.008*math.sin(j*1.79+iz)
            m.rail('granite',(a,yc,z),(b,yc+.006*math.cos(j),z),1.373,.54,.039)
    for k in range(14):
        z=-1.241+.19*k
        m.rail('cedar',(-1.394,.578,z),(1.394,.578,z),.184,.085,.012)
    for x in (-1.061,1.061):
        for z in (-.851,.851):
            m.turn('granite',x,z,[(.596,.153),(.628,.159),(.686,.143),(.7,.124)],8,PI/8,.013)
            m.rail('cedar',(x,.659,z),(x,2.54,z),.164,.164,.018)
    # Narrow vertical itabari cladding; edge boards lap under the posts. Front faces +Z.
    for side in (-1,1):
        for k in range(10):
            z=-.736+k*.163
            m.rail('cedar',(1.031*side,.68,z),(1.031*side,2.42,z),.16,.068,.011,up=X)
    for k in range(13):
        x=-.96+k*.16
        m.rail('cedar',(x,.68,-.853),(x,2.41,-.853),.156,.071,.012,up=Z)
    for x in (-.86,.86):
        m.rail('cedar',(x,.69,.844),(x,2.40,.844),.27,.095,.022,up=Z)
    for y in (.79,1.09,2.30,2.50):
        for x in (-1.06,1.06): m.rail('cedar',(x,y,-.95),(x,y,.99),.119,.119,.018)
        for z in (-.865,.865): m.rail('cedar',(-1.16,y,z),(1.16,y,z),.12,.125,.018)
    # Recessed double doors: separate cedar leaves, timber muntins, bronze hinges and ring pulls.
    for s in (-1,1):
        for k in range(5):
            x=s*(.09+k*.143)
            m.rail('cedar',(x,.84,.852),(x,2.30,.852),.14,.076,.013,up=Z)
        for x in [s*.037,s*.73]:
            m.rail('vermilion',(x,.848,.907),(x,2.309,.907),.055,.051,.009,up=Z)
        for y in (.88,1.28,2.26): m.rail('vermilion',(s*.025,y,.91),(s*.728,y,.91),.054,.051,.009)
        for k in range(6):
            x=s*(.102+k*.103)
            m.rail('cedar',(x,1.32,.916),(x,2.23,.916),.025,.036,.004,up=Z)
        for y in (1.02,1.97): m.rail('iron',(s*.58,y,.922),(s*.743,y,.922),.031,.049,.008)
        m.rail('copper',(s*.073,1.38,.921),(s*.073,1.46,.948),.039,.028,.007)
        m.eye('copper',(s*.073,1.39,.960),X,Y,.031,.038,.006)
    # Bracket sets extend out from the post line to carry a real overhanging roof.
    for x in (-1.05,1.05):
        for z in (-.84,.84):
            for i in range(3):
                y=2.48+i*.085
                m.rail('cedar',(x-.15-i*.055,y,z),(x+.15+i*.055,y,z),.179,.102,.022)
    def roof(side,a,z):
        # Slightly cambered copper standing-seam gable, ends sweep upward.
        return (side*(.025+1.687*a),3.432-.97*a+.145*a*a+.06*a*(abs(z)/1.45)**4,z)
    for s in (-1,1):
        # Each pan has its own thickness, folded edges, rain catch and longitudinal grain.
        for k in range(10):
            z=-1.315+k*.292
            p=[roof(s,a,z) for a in np.linspace(0,1,9)]
            m.sweep('copper',p,(.291,.082),bevel=.016)
        for k in range(11):
            z=-1.46+k*.292
            p=np.array([roof(s,a,z) for a in np.linspace(0,1,9)])
            p[:,1]+=.048
            m.sweep('copper',p,(.023,.021),bevel=.005)
        for z in (-1.43,1.43):
            p=np.array([roof(s,a,z) for a in np.linspace(0,1,9)])
            p[:,1]-=.09
            m.sweep('soot',p,(.117,.159),bevel=.024)
        for j in range(8):
            z=-1.225+j*.348
            p=np.array([roof(s,a,z) for a in np.linspace(.04,.985,6)])
            p[:,1]-=.107
            m.sweep('cedar',p,(.065,.106),bevel=.012)
        m.rail('soot',(s*1.694,2.56,-1.44),(s*1.694,2.56,1.44),.075,.09,.015)
        # Split gable planks follow the pitch, closing the attic rather than leaving sky visible.
        for k in range(8):
            x=.092+.131*k
            top=3.426-.97*(x/1.71)+.145*(x/1.71)**2-.06
            for z in (-.862,.862):
                m.rail('cedar',(s*x,2.50,z),(s*x,top,z),.131,.072,.006,up=Z)
    m.sweep('copper',[(0,3.432,-1.50),(0,3.455,-1.38),(0,3.455,1.38),(0,3.432,1.50)],(.19,.157),round_n=12,smooth=True)
    return m

def bridge():
    m=Model('bridge')
    def deck(t): return -.10+1.6*math.sin(PI*t)
    def track(x,y,ts): return [(x,deck(t)+y,10.-20.*t) for t in ts]
    # Slender transverse treads lie on the original arch. Individually bevelled ends catch the morning light.
    count=70
    for i in range(count):
        t=(i+.5)/count; z=10.-20.*t; h=deck(t)
        up=unit(np.array([0,1,1.6*PI/20*math.cos(PI*t)]))
        # 4–5 mm shadow gap; surface remains within the existing tilted collisions.
        m.rail('cedar',(-1.196,h,z),(1.196,h,z),20./count-.0045,.137,.008,up=up)
    for s in (-1,1):
        m.sweep('vermilion',track(s*.997,-.20,np.linspace(0,1,33)),(.192,.245),bevel=.022)
        m.sweep('vermilion',track(s*1.245,1.012,np.linspace(0,1,37)),(.128,.135),bevel=.035)
        m.sweep('vermilion',track(s*1.245,.595,np.linspace(0,1,37)),(.071,.093),bevel=.014)
        m.sweep('vermilion',track(s*1.245,.256,np.linspace(0,1,37)),(.067,.081),bevel=.013)
        # Tapered principal posts, with a shallow patinated giboshi finial above the handrail, not repeated boxes.
        for j in range(9):
            t=.012+.976*j/8; x=s*1.245; z=10.-20.*t; h=deck(t)
            m.sweep('vermilion',[(x,h-.23,z),(x,h+.04,z),(x,h+.99,z)],
                    [(.135,.14),(.152,.155),(.123,.127)],bevel=.018,up=Z)
            m.turn('copper',x,z,[(h+1.048,.071),(h+1.073,.078),(h+1.106,.068),(h+1.131,.055),
                                  (h+1.157,.074),(h+1.190,.068),(h+1.216,.044),(h+1.251,.012)],12,smooth=True)
        for j in range(8):
            t=.073+.976*j/8; x=s*1.245; z=10.-20.*t; h=deck(t)
            m.rail('vermilion',(x,h+.20,z),(x,h+1.0,z),.062,.065,.010,up=Z)
    for z in (4.,-4.):
        t=(10-z)/20
        h=deck(t)-.30
        for s in (-1,1):
            x=s*1.08
            m.sweep('soot',[(x,-4.10,z),(x,-1.10,z),(x,h,z)],
                    [(.267,.265),(.282,.279),(.256,.252)],round_n=14,smooth=True)
            m.turn('iron',x,z,[(-.53,.143),(-.519,.148),(-.458,.148),(-.448,.143)],14,smooth=True)
        m.rail('cedar',(-1.21,h,z),(1.21,h,z),.265,.189,.028)
        m.rail('soot',(-1.058,-.58,z+.14),(1.04,h-.11,z+.14),.124,.136,.014)
    return m

def pier():
    m=Model('pier')
    for i in range(47):
        z=-6+(i+.5)*12./47; y=-.0009+.0022*math.sin(i*1.416)
        m.rail('cedar',(-1.098+.004*math.sin(i*.77),y,z),(1.098+.003*math.sin(i*2.13),y,z),
               12./47-.0058,.137,.009)
    for x in (-.857,.857):
        m.rail('soot',(x,-.161,-5.97),(x,-.161,5.97),.153,.218,.022)
    for z in (-5.5,-2.5,.5,3.5):
        m.rail('cedar',(-1.066,-.285,z),(1.066,-.285,z),.167,.134,.020)
        for s in (-1,1):
            x=s*1.0
            m.turn('cedar',x,z,[(-3.455,.085),(-3.01,.096),(-2.09,.109),(-.94,.100),(-.44,.104),(-.09,.096),
                               (.031,.093),(.047,.088)],12,phase=.22*s,rough=.025,smooth=True)
            m.turn('iron',x,z,[(-.42,.10),(-.412,.108),(-.373,.107),(-.368,.102)],12,smooth=True)
    for side,z in ((-1,-5.45),(1,-2.44),(-1,.52),(1,3.46)):
        # Side-mounted painter eyes on the fascia, below the tread (no extra walk or cast barrier).
        m.sweep('iron',[(side*1.002,-.062,z),(side*1.081,-.066,z)],(.064,.062),round_n=12,up=Y)
        m.eye('iron',(side*1.081,-.118,z),Y,Z,.060,.050,.010)
    # Through-bolts are flush; do not turn the deck into an obstacle for a walking or casting player.
    for j in range(0,47,3):
        z=-6+(j+.5)*12./47
        for x in (-.862,.862):
            m.turn('iron',x,z,[(.065,.020),(.071,.022),(.074,.017)],8)
    # The surveyed walking deck extends landward to local z=+7.2 m
    # (13.2 m collision slab centered at z=.6). Five fitted planks continue
    # the existing 12 m visual deck, with the final broad edge chamfered
    # toward the bank. Flush screws and bearing timbers, no geometry above
    # the original +.074 m bolt crest and never a new collider.
    for i in range(5):
        z=6.0+(i+.5)*.24
        y=-.0007+.0012*math.sin(i*1.91)
        m.rail('cedar',(-1.097,y,z),(1.097,y,z),.234,.137,.009 if i<4 else .015)
        for x in (-.862,.862):
            m.turn('iron',x,z,[(.065,.017),(.070,.020),(.073,.015)],8)
    for x in (-.857,.857):
        m.rail('soot',(x,-.161,5.95),(x,-.161,7.17),.153,.218,.022)
    m.rail('cedar',(-1.066,-.285,6.95),(1.066,-.285,6.95),.177,.134,.020)
    return m

def rowboat():
    m=Model('rowboat')
    def pt(s,t,vv):
        # Bow at -z; rise to a well-defined stem and a truncated stern/transom like the original row().
        w=.923*(.035+.965*(1.-(1.-t)**2.15))*(.86+.14*math.sin(PI*t))*(1.-.24*t**4)
        h=-.239+.077*(2*t-1.)**2
        sheer=.321+.168*(1.-t)**3+.055*t*t
        return np.array((s*w*(.044+.956*vv**.61),h+(sheer-h)*vv**1.27,-1.80+3.60*t))
    ts=np.linspace(0,1,25)
    for s in (-1,1):
        for k in range(5):
            # Clinker planks have their own inner and outer face, rounded top/bottom and end grain.
            # A narrow overlap casts a shadow along the hull, rather than printing lines on a solid shell.
            rs=[]
            for t in ts:
                p0=pt(s,t,max(0,(k-.10)/5.)); p1=pt(s,t,(k+1.)/5.)
                d=p1-p0; out=unit(np.array([s*d[1],-abs(d[0]),0]))
                # tapered laps at the stem; both sides have thickness and close independently.
                g=.017*(.50+.5*math.sin(min(t*4,1.)*PI/2)); lo=p0+out*(.005+.002*k)
                hi=p1+out*(.011+.002*k)
                rs.append([lo+out*.001,lo+out*.005+d*.022,hi+out*.003-d*.021,hi,
                           hi-out*g,hi-out*(g+.002)-d*.015,lo-out*(g+.001)+d*.018,lo-out*g])
            m.rings('soot' if k==0 else 'cedar',rs)
        gun=[pt(s,t,1.)+np.array([s*.005,.006,0]) for t in ts]
        m.sweep('cedar',gun,(.046,.057),bevel=.016)
        inner=[pt(s,t,.91)+np.array([-s*.021,-.004,0]) for t in ts]
        m.sweep('cedar',inner,(.037,.033),bevel=.009)
    # Keel, hand-shaped stem and a planked transom (hull stays hollow).
    keel=[np.array([0,pt(1,t,0)[1]-.013,pt(1,t,0)[2]]) for t in ts]
    m.sweep('soot',keel,(.092,.085),bevel=.019)
    m.sweep('cedar',[(0,-.147,-1.791),(0,.04,-1.818),(0,.30,-1.839),(0,.475,-1.844)],
            [(.056,.055),(.055,.057),(.068,.056),(.083,.051)],bevel=.012,up=Z)
    for k in range(6):
        # A transom is trimmed flush to the bilge rather than a stack of different-length rectangular steps.
        xb,yb,z=pt(1,1,k/6.); xt,yt,_=pt(1,1,(k+1)/6.)
        yb+=.0012; yt-=.0012; xb-=.0025; xt-=.0025
        dy=min(.005,(yt-yb)*.14); bw=.005; xbi=xb+(xt-xb)*dy/(yt-yb);xti=xt-(xt-xb)*dy/(yt-yb)
        outline=v([(-xb+bw,yb),(xb-bw,yb),(xbi,yb+dy),(xti,yt-dy),(xt-bw,yt),(-xt+bw,yt),(-xti,yt-dy),(-xbi,yb+dy)])
        avg=outline.mean(axis=0)
        rings=[]
        for zz,fac in [(1.769,.985),(1.774,1.0),(1.797,1.0),(1.802,.985)]:
            xy=avg+(outline-avg)*fac
            rings.append(np.column_stack((xy,np.full(len(xy),zz))))
        m.rings('cedar',rings)
    xt,yt,z=pt(1,1,1)
    m.rail('cedar',(-xt,yt+.004,z),(xt,yt+.004,z),.061,.055,.011)
    # Small curved breasthook joins the forward gunwale ends and bears the painter eye.
    m.sweep('cedar',[tuple((pt(-1,.03,1)+[0,-.011,0])),(0,.449,-1.803),tuple((pt(1,.03,1)+[0,-.011,0]))],
            (.041,.039),bevel=.009)
    m.eye('iron',(0,.366,-1.842),X,Y,.033,.025,.005)
    # Bent frames follow the bilge and support the floorboards/thwarts.
    for t in (.15,.27,.41,.54,.68,.84):
        sect=[pt(-1,t,h)+[.026,.013,0] for h in (.94,.66,.35,.16)]
        sect.append(np.array((0,pt(1,t,0)[1]+.033,pt(1,t,0)[2])))
        sect.extend([pt(1,t,h)+[-.026,.013,0] for h in (.16,.35,.66,.94)])
        m.sweep('cedar',sect,(.034,.044),bevel=.007,up=Z)
    for x in (-.232,-.117,0,.117,.232):
        t0=.19+abs(x)*.27
        m.rail('cedar',(x,.012,pt(1,t0,0)[2]),(x,.003,1.42),.109,.034,.009)
    for z in (-.5,.6):
        t=(z+1.8)/3.6; x=pt(1,t,.83)[0]-.023
        m.rail('cedar',(-x,.217,z),(x,.217,z),.256,.054,.011)
        for s in (-1,1):
            m.rail('cedar',(s*(x-.11),.177,z-.04),(s*(x+.022),.123,z-.04),.077,.084,.012)
    # Working oars, with tapered shafts, collars, grips and asymmetric spoon blades, stowed inboard.
    for s in (-1,1):
        a=np.array([s*.36,.294,-1.15]); b=np.array([s*.59,.277,1.19]); d=b-a
        m.sweep('cedar',[a,a+.09*d,a+.18*d,a+.64*d,a+.70*d],
                [(.041,.041),(.050,.05),(.045,.045),(.044,.044),(.046,.038)],round_n=10,smooth=True)
        m.sweep('cedar',[a+.685*d,a+.76*d,a+.84*d+[s*.014,0,0],b-.033*d,b],
                [(.043,.034),(.069,.028),(.127,.025),(.124,.021),(.088,.018)],bevel=.006)
        m.sweep('soot',[a+.45*d,a+.488*d],(.051,.051),round_n=10,smooth=True)
    return m

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',type=pathlib.Path,default=DEST)
    ap.add_argument('--only',choices=['torii','lantern','shrine','bridge','pier','rowboat'])
    args=ap.parse_args(); args.out.mkdir(parents=True,exist_ok=True)
    with open(args.out/'fuji_slots.mtl','w',newline='\n') as out:
        # Even outside the game a DCC can resolve the original local scans. Coating and submerged roughness
        # use the Godot shader; map_Pr tells PBR-aware OBJ readers to read roughness from the green channel.
        for mat,col in zip(MATS,['.57 .40 .28','.67 .23 .14','.23 .20 .16','.61 .60 .54','.36 .48 .42','.23 .23 .20','1 .76 .36','.27 .31 .19']):
            if mat != MATS[0]: out.write('\n')
            scan='mossy_rock' if mat in ('granite','lantern_moss') else ('green_metal_rust' if mat in ('copper','iron') else 'rough_wood')
            out.write(f'newmtl fuji_{mat}\nKd {col}\nNs 45\nmap_Kd ../../{scan}_diff.webp\n'
                      f'norm ../../{scan}_nor.webp\nmap_Pr -imfchan g ../../{scan}_arm.webp\n')
    for method in (torii,lantern,shrine,bridge,pier,rowboat):
        if not args.only or args.only==method.__name__: method().export(args.out)
if __name__=='__main__': main()
