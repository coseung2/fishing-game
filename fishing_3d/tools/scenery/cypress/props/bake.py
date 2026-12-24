#!/usr/bin/env python3
"""Bake the Caddo-inspired marina's original, metre-scale joinery. No downloads or scene RNG.
Python 3 + numpy. Writes editable Wavefront geometry (not an encoded binary);
Godot imports it to ArrayMesh and precomputes LODs. Surface slots bind to the
project's existing CC0 scans at runtime. Axes and pivots are Godot Y-up, -Z north.
"""
from __future__ import annotations
import argparse, collections, math, pathlib, hashlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[4]  # fishing_3d
DEST = ROOT / 'assets/photoreal/cypress/props'
MATS = ('deck','pile','siding','trim','roof','galvanised','iron','rope','glass','bulb','filament','mesh','enamel','signwood','jon_cowl','jon_rubber')
# Boards cut from the plank scan (weathered_brown_planks, 1.8 m, 13 planks across).
PLANKED = ('deck','siding','trim','signwood')
PLANK_TILE = 1.8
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
        self.row=(self.parts*5)%13
        self._part_faces=[]
        self.ranges.append(self._part_faces)
    def tri(self,mat,ps,us,out,ns=None):
        ps=np.array(ps); us=np.array(us)+(self.uv0*(1.,0.) if mat in PLANKED else self.uv0)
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
                if mat in PLANKED: uv=self.plank(uv,per[i:i+2] if cols==8 else (per[0],per[-1]))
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
                if mat in PLANKED: uv=[(q[0]/PLANK_TILE,np.clip(q[1]/PLANK_TILE,-.030,.030)+self.row/13.) for q in uv]
                self.tri(mat,p,uv,normal)
    def plank(self,uv,face):
        """Each modelled board is one board of the scan: its 13 planks run along
        the picture's U, so a board's length goes to U and every face keeps
        inside a single plank, clear of the painted joints."""
        middle=(face[0]+face[1])*.5; wide=max(1e-6,face[1]-face[0]); k=min(1./PLANK_TILE,.062/wide)
        return np.stack((uv[:,1]/PLANK_TILE,(uv[:,0]-middle)*k+self.row/13.),axis=1)
    def sweep(self,mat,path,size,bevel=.012,round_n=0,up=Y,uv=1.,smooth=False):
        p=np.array(path,float); sizes=sections(size,len(p)); rs=[]
        tangents=np.array([unit(p[min(j+1,len(p)-1)]-p[max(j-1,0)]) for j in range(len(p))])
        # A single transported frame guide keeps cable, curved cleat and hull
        # rings from flipping as one section of a member nears vertical.
        use_up=up if max(abs(tangents @ up))<.94 else min((Z,X,Y),key=lambda a:max(abs(tangents@a)))
        for j,(ctr,(w,h)) in enumerate(zip(p,sizes)):
            tg=tangents[j]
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
            strings.append('usemtl cypress_'+mat)
            for face in self.faces[mat]:
                corners=[]
                for vert in face:
                    idx=[]
                    for k,x in enumerate(vert):
                        key=tuple(f(q) for q in x)
                        idx.append(tables[k].setdefault(key,len(tables[k])+1))
                    corners.append('/'.join(map(str,idx)))
                strings.append('f '+' '.join(corners)); triangle_count+=1
        txt=['# Original Caddo marina; regenerate with tools/scenery/cypress/props/bake.py.',
             'mtllib marina_slots.mtl','o '+self.name]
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


def skin(m, mat, grid, normal, thickness, uv=None):
    """A closed folded sheet with real cut edges. Vertices/UVs run in the same
    order on both sides. The edge normals come from the adjacent inside row,
    so a curved/upturned bow or a sinusoidal eave does not invert an end."""
    m.begin()
    grid=np.array(grid,float)
    normal=unit(normal)
    left=grid+normal*thickness*.5
    right=grid-normal*thickness*.5
    n,k,_=grid.shape
    if uv is None:
        au=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(grid[0],axis=0),axis=1))]
        av=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(grid[:,k//2],axis=0),axis=1))]
        uv=np.array([[(au[i],av[j]) for i in range(k)] for j in range(n)])
    for j in range(n-1):
        for i in range(k-1):
            indices=[(j,i),(j,i+1),(j+1,i+1),(j+1,i)]
            u=[uv[q] for q in indices]
            for g,d in ((left,normal),(right,-normal)):
                m.quad(mat,[g[q] for q in indices],u,d)
    def rim(q,r,inside):
        d=grid[q]-grid[inside]
        length=np.linalg.norm(grid[r]-grid[q])
        m.quad(mat,[left[q],right[q],right[r],left[r]],[(0,0),(0,thickness),(length,thickness),(length,0)],d)
    for j in range(n-1):
        rim((j,0),(j+1,0),(j,1)); rim((j,k-1),(j+1,k-1),(j,k-2))
    for i in range(k-1):
        rim((0,i),(0,i+1),(1,i));rim((n-1,i),(n-1,i+1),(n-2,i))

def boards(m,xl,xr,z0,z1,top,wanted,offset=0):
    """Equal end fill, independently bevelled edges, alternating worn ends and
    small camber. Each board sits 1-2 cm above or below its neighbours on the
    visual deck; the original collision top is unchanged."""
    n=max(1,round((z1-z0)/wanted))
    for j in range(n):
        z=z0+(j+.5)*(z1-z0)/n; width=(z1-z0)/n-.0048
        dy=.0075*math.sin(j*3.17+offset*2.1)+.0040*math.cos(j*1.37+offset*.7)
        y=top-.034 + dy + .0012*math.sin(j*1.91+offset)
        dx=.0025*math.sin(j*2.67)
        # The 9 m T-head is laid with staggered splices, not impossible 9 m planks.
        seam=(xl+xr)*.5+.58*math.sin(j*1.8+.17) if xr-xl>6 else None
        for a,b in ([(xl,seam-.0024),(seam+.0024,xr)] if seam is not None else [(xl,xr)]):
            m.sweep('deck',[(a+dx,y-.001,z),(a+.045,y,z+.001),((a+b)/2,y+.0009,z),(b-.045,y,z),(b-dx,y-.0015,z+.001)],
                    [(width-.008,.054),(width,.068),(width,.068),(width,.068),(width-.006,.055)],bevel=.006)
        if j%2==0: # recessed galvanized nail heads. Small, not a black painted seam.
            for a in [xl+.115,xr-.115]+([] if seam is None else [seam-.095,seam+.095]):
                m.turn('iron',a,z+.045*math.sin(j+.2),[(y+.033,.008),(y+.035,.0095),(y+.036,.0065)],7)

def post(m,x,z,top=1.,under=-.12):
    m.sweep('trim',[(x,under,z),(x,top-.065,z),(x,top-.018,z),(x,top,z)],
            [(.102,.108),(.102,.108),(.094,.099),(.077,.081)],bevel=.008)

def cleat(m,at,scale=1.0):
    x,y,z=at
    m.sweep('galvanised',[(x,y+.006,z),(x,y+.016*scale,z)],[(.065*scale,.168*scale),(.07*scale,.18*scale)],bevel=.008,up=Z)
    for s in (-1,1):
        m.sweep('galvanised',[(x,y+.019*scale,z+s*.046*scale),(x,y+.068*scale,z+s*.049*scale),(x,y+.077*scale,z+s*.139*scale)],
                [(.035*scale,.03*scale),(.042*scale,.039*scale),(.024*scale,.024*scale)],round_n=8,smooth=True)
    m.rail('galvanised',(x,y+.074*scale,z-.07*scale),(x,y+.074*scale,z+.07*scale),.043*scale,.034*scale,.008)

def catwalk():
    # World origin at (0, deck, 0). T-head meets this at z=6 exactly, without
    # placing two coplanar tops in the overlapping historic collision envelope.
    m=Model('catwalk')
    boards(m,-1.2,1.2,6.,36.,0.,.253)
    for x in (-.91,0,.91):
        m.rail('pile',(x,-.18,5.96),(x,-.18,35.98),.149,.225,.012)
    for z in np.arange(7.6,35.,2.4):
        m.rail('pile',(-1.22,-.31,z),(1.22,-.31,z),.18,.155,.012)
    for sx in (-1,1):
        x=1.15*sx
        for i in range(11):
            z=6.06+2.988*i
            post(m,x,z,.913,-.28)
            if i<10:
                m.sweep('deck',[(x,.851,z-.015),(x,.852,z+.045),(x,.85,z+2.95),(x,.846,z+3.003)],
                        [(.077,.077),(.092,.088),(.092,.088),(.077,.076)],bevel=.016)
                m.rail('deck',(x+.014*sx,.404,z+.05),(x+.014*sx,.4,z+2.932),.064,.118,.011)
                for yy in (.403,.812):
                    m.sweep('galvanised',[(x+.049*sx,yy,z),(x+.058*sx,yy,z)],(.038,.038),round_n=6)
    return m

def piled():
    m=Model('pile')
    # A tapered hewn timber, asymmetrical checks/lobes and a worn shoulder. The
    # old per-position lean is still applied via the original Transform3D array.
    m.turn('pile',0,0,[(-1.6,.136),(-1.43,.142),(-.71,.125),(-.1,.126),(.55,.117),(1.53,.113),(1.567,.110),(1.60,.091)],15,.11,.032)
    return m

def timber(x):return .009*math.sin(x*.77)+.004*math.sin(3*x+.2)

def sheet_roof(m, at, slope, half, length, along_z, sign, panels, mat='roof'):
    """Individually hemmed galvanized panels (0.114 m pitch, raised 24 mm)
    with crests *along* run-off, world metres independent of texture tiling."""
    x,y,z=at; along=Z if along_z else X; across=X if along_z else Z
    for i in range(panels):
        span=length/panels; start=-length/2+i*span; over=.008 if i<panels-1 else 0
        count=max(24,round((span+over)/.118)*6)
        us=np.linspace(0,span+over,count+1)
        vs=[0.,.12,half*.51,half-.035,half]
        grid=[]; uu=[]
        for r in vs:
            row=[]; ur=[]
            for u in us:
                q=start+u
                lift=.012*math.cos(q*2*PI/.118)+.0013*math.sin(q*2.1+r*2.42)
                if i<panels-1: lift += .006*max(0.,min(1.,(u-span+.022)/.022))
                pt=np.array((x,y,z))+along*q+across*(sign*r)+Y*(-r*slope+lift-.004*(r/half)**2)
                row.append(pt); ur.append((q/1.1,r/1.1))
            grid.append(row);uu.append(ur)
        skin(m,mat,grid,Y,.004, np.array(uu))
    # Profiled edge drip and separate folded ridge prevent a thin roof outline.
    along_ends=[-length*.5,length*.5]
    a=np.array([x,y-half*slope-.014,z])+across*sign*half
    m.sweep(mat,[a+along*t for t in along_ends],(.052,.053),bevel=.009)
    for q in np.linspace(-length*.46,length*.46,8):
        for s in (.24,.71):
            r=half*s;p=np.array([x,y-r*slope+.015,z])+across*(sign*r)+along*q
            m.turn('galvanised',p[0],p[2],[(p[1]-.002,.016),(p[1]+.005,.016),(p[1]+.009,.011)],6,.25)
    # ridge caps only once (positive side) rather than coplanar duplicates
    if sign>0:
        a=np.array((x,y+.025,z))
        m.sweep(mat,[a+along*t for t in along_ends],(.155,.064),bevel=.023)

def landing():
    m=Model('landing')
    boards(m,-4.5,4.5,-3.,6.,0.,.247)
    for x in (-4.27,-2.17,0,2.17,4.27):
        m.rail('pile',(x,-.18,-2.97),(x,-.18,5.99),.169,.248,.014)
    for z in (-2.62,.54,3.6,5.65):
        m.rail('pile',(-4.49,-.292,z),(4.49,-.292,z),.17,.195,.013)
        for x in (-4.26,4.26):
            # Unobstructed under-deck piles transfer load to the lake bed.
            m.turn('pile',x,z,[(-3.14,.151),(-2.02,.147),(-.7,.138),(-.19,.133),(-.088,.119)],13,.121,.026)
    for z in (-2.88,1.4,5.65): cleat(m,(-4.32,0.,z))
    cleat(m,(4.38,0.,-.6),1.25)
    return m

def boathouse():
    m=Model('boathouse')  # local y=0 is walking surface, z equals old z.
    # Paired top plates, kingposts and diagonal struts below a real cut-metal roof.
    for s in (-1,1):
        x=4.3*s
        for z in (1.2,3.6,6.0):
            m.sweep('pile',[(x,-.17,z),(x,.36,z),(x,2.78,z),(x,3.03,z)],[(.204,.199),(.206,.205),(.198,.202),(.19,.195)],bevel=.017)
            for dz in (-1,1):
                if z+dz*.52<.79 or z+dz*.52>6.4: continue
                m.rail('deck',(x,2.22,z+dz*.095),(x,2.94,z+dz*.79),.095,.119,.01)
            for yy in (.20,2.53):
                m.sweep('galvanised',[(x+s*.098,yy,z),(x+s*.112,yy,z)],(.045,.044),round_n=6)
        m.rail('pile',(x,2.98,.72),(x,2.98,6.46),.17,.215,.016)
    # The scanned life ring at x=4.18/z=2.4 is hung between, not inside,
    # the 1.2 and 3.6 m posts. A back rail touches its rear face.
    m.rail('pile',(4.304,2.08,1.20),(4.304,2.08,3.60),.114,.163,.011)
    for a,b in [((4.296,2.082,2.4),(4.185,2.082,2.4)),((4.185,2.082,2.4),(4.17,2.158,2.4))]:
        m.sweep('galvanised',[a,b],(.023,.024),round_n=8,smooth=True)
    for z in (.81,2.17,3.61,4.99,6.38):
        m.rail('deck',(-4.66,2.81,z),(0,4.19,z),.099,.165,.013)
        m.rail('deck',(0,4.19,z),(4.66,2.81,z),.099,.165,.013)
        if z in (.81,3.61,6.38):
            m.rail('pile',(-4.36,2.87,z),(4.36,2.87,z),.135,.185,.012)
            m.rail('deck',(0,2.95,z),(0,4.15,z),.102,.103,.012)
            for s in (-1,1): m.rail('deck',(s*2.65,2.94,z),(s*.13,4.05,z),.094,.117,.009)
    for x in (-3.2,-1.3,0,1.3,3.2):
        m.rail('deck',(x,4.17-abs(x)*.316,.71),(x,4.17-abs(x)*.316,6.49),.097,.074,.008)
    for s in (-1,1): sheet_roof(m,(0,4.27,3.6),.314,4.78,5.83,True,s,7)
    rope=[(x,2.77-.245*math.cos(x/4.1*PI/2),.85) for x in np.linspace(-4.1,4.1,25)]
    m.sweep('iron',rope,(.014,.014),round_n=6,smooth=True)
    for i in range(12):
        x=-4.1+i*(8.2/11)
        y=2.77-.245*math.cos(x/4.1*PI/2)
        m.turn('iron',x,.85,[(y-.10,.024),(y-.056,.027),(y-.036,.013),(y,.0075)],10)
        m.turn('bulb',x,.85,[(y-.214,.018),(y-.202,.04),(y-.176,.053),(y-.14,.052),(y-.116,.037),(y-.092,.023)],12,smooth=True)
        wire=[(x-.008,y-.12,.85),(x-.007,y-.176,.85),(x+.008,y-.169,.85),(x+.011,y-.12,.85)]
        for a,b in zip(wire,wire[1:]):
            m.sweep('filament',[a,b],(.006,.006),round_n=8,smooth=True)
    return m

def wall_plank(m,p,q,width,thick):
    # Build a clapboard with a proud weather lip, not a flat printed wall. For
    # horizontal claps extruded along the wall, independently chamfered UV ends.
    m.rail('siding',p,q,thick,width,.007)

def ranges(low,high,holes):
    cursor=low
    for l,h in sorted(holes):
        if h<=cursor:continue
        if l>cursor: yield cursor,min(l,high)
        cursor=max(cursor,h)
    if cursor<high: yield cursor,high

def portal(m,cx,front,cy,w,h):
    for s in (-1,1):
        m.rail('trim',(cx+s*(w*.5+.035),cy-h*.5-.061,front-.042),(cx+s*(w*.5+.035),cy+h*.5+.06,front-.042),.072,.103,.011)
    m.rail('trim',(cx-w*.5-.088,cy+h*.5+.02,front-.06),(cx+w*.5+.088,cy+h*.5+.02,front-.06),.13,.077,.009)
    m.rail('deck',(cx-w*.5-.095,cy-h*.5-.025,front-.075),(cx+w*.5+.095,cy-h*.5-.025,front-.075),.172,.072,.011)
    # Exact-size UVs for the putty/glass. Air gap to the first shelf is .6 m.
    xs=(cx-w*.5+.019,cx+w*.5-.019); ys=(cy-h*.5+.025,cy+h*.5-.028)
    grid=[[(x,y,front+.026) for x in xs] for y in ys]
    skin(m,'glass',grid,-Z,.006,np.array([[(0,0),(1,0)],[(0,1),(1,1)]]))
    for x in xs:
        m.rail('trim',(x,ys[0],front+.003),(x,ys[1],front+.003),.026,.043,.003)
    m.rail('trim',(cx,ys[0],front+.003),(cx,ys[1],front+.003),.036,.042,.005)
    m.rail('trim',(xs[0],cy,front+.002),(xs[1],cy,front+.002),.042,.029,.003)
    m.rail('deck',(xs[0]-.018,cy-.015,front-.002),(xs[1]+.018,cy-.015,front-.002),.049,.024,.003)

def bait_shop():
    m=Model('bait_shop'); front=-1.5
    boards(m,-3.8,3.8,-3.9,3.1,.07,.236)
    for x in (-3.6,3.6):
        for z in (-2.8,2.8):
            m.sweep('pile',[(x,-1.7,z),(x,-1.1,z),(x,-.39,z),(x,.072,z)],
                    [(.255,.242),(.243,.239),(.219,.215),(.219,.218)],bevel=.018)
        m.rail('pile',(x,-.18,-3.91),(x,-.18,3.13),.156,.25,.014)
    for z in (-3.61,-1.48,1.15,2.89):
        m.rail('pile',(-3.78,-.225,z),(3.78,-.225,z),.145,.237,.015)
    # Real front openings: a screen door with daylight through the mesh and
    # two full windows. Each shiplap finishes at the surrounding frame.
    for j in range(17):
        y1=j*3./17; y2=(j+1)*3./17
        y=(y1+y2)/2; w=y2-y1+.003
        holes=[]
        if y1<2.15: holes+=[(-.55,.55)]
        if y1<2.10 and y2>.99: holes += [(-2.94,-1.66),(1.66,2.94)]
        # Long boards with butt joints staggered by row every 2.4-3.6 m.
        jo=-3.70+((j*2.73+1.37)%7.0)
        jh=[(jo-.006,jo+.006)] if -3.55<jo<3.55 else []
        z=front+.018+.002*math.sin(j*1.34)
        for a,b in ranges(-3.7,3.7,holes+jh):
            if b-a>.08: wall_plank(m,(a+.001,y,z),(b-.001,y,z+.003*math.sin(j)),w,.059)
        back=(-3.70+((j*2.91+2.2)%7.0))
        for a,b in ranges(-3.7,3.7,[(back-.006,back+.006)]):
            wall_plank(m,(a,y,3.09),(b,y,3.09),w,.061)
        for s in (-1,1):
            sj=-1.48+((j*2.37+0.8)%4.55)
            for a,b in ranges(-1.48,3.07,[(sj-.006,sj+.006)]):
                wall_plank(m,(s*3.676,y,a),(s*3.676,y,b),w,.061)
    for x in (-3.68,3.68):
        for z in (-1.50,3.08):
            m.rail('trim',(x,-.01,z),(x,3.03,z),.115,.136,.011,up=Z)
    # The ridge runs across the house. Ends are closed with separately fitted
    # diagonal ends: no enormous luminous backboard behind the shop's windows.
    for side in (-1,1):
        xx=3.669*side
        for j in range(8):
            yy=3.047+.102*j
            half=(4.08-yy)/.46
            half=min(half,2.29)
            if half>.10:wall_plank(m,(xx,yy,.8-half),(xx,yy,.8+half),.106,.051)
    for s in (-1,1):
        sheet_roof(m,(0,4.11,.80),.426,3.11,8.24,False,s,9)
    for xx in (-3.91,-2.62,-1.31,0.,1.31,2.62,3.91):
        for s in (-1,1):
            # In front they stop at the wall: the porch has rafters of its own.
            r=3.07 if s>0 else 2.36
            m.rail('deck',(xx,4.03,.8),(xx,4.03-1.29*r/3.07,.8+r*s),.106,.141,.012)
    # Barge boards close the gables' stepped shiplap against the sheets.
    for side in (-1,1):
        for s in (-1,1):
            m.rail('trim',(3.715*side,3.985,.8),(3.715*side,3.985-.426*2.36,.8+2.36*s),.045,.19,.008)
    # A boarded ceiling: nobody sees the roof from the porch.
    for j in range(20):
        zz=-1.39+j*.229
        m.rail('siding',(-3.62,2.955,zz),(3.62,2.955,zz),.226,.022,.004)
    # Single falling porch roof (different pitch from the main gable).
    for panel in range(10):
        a=-3.84+.768*panel
        xs=np.linspace(a,a+.768+(.006 if panel<9 else 0.),43)
        zs=(-1.55,-2.1,-3.02,-3.84)
        gr=[[(x,2.70+.172*(z+2.31)+.0095*math.cos(x*2*PI/.122)+(.005*max(0.,min(1.,(x-a-.746)/.022)) if panel<9 else 0.),z) for x in xs] for z in zs]
        skin(m,'roof',gr,Y,.004)
    for xx in (-3.62,-2.62,-1.31,0.,1.31,2.62,3.62):
        m.rail('deck',(xx,2.757,-1.57),(xx,2.388,-3.72),.072,.098,.010)
    m.rail('trim',(-3.77,2.281,-3.65),(3.77,2.281,-3.65),.117,.119,.012)
    for x in (-3.5,3.5):
        m.sweep('trim',[(x,-.035,-3.6),(x,.19,-3.6),(x,2.24,-3.6)],[(.153,.154),(.145,.148),(.134,.14)],bevel=.014)
        m.rail('deck',(x,1.80,-3.60),(x-.57*math.copysign(1,x),2.245,-3.6),.076,.089,.011)
        m.rail('deck',(x,1.80,-3.59),(x,2.46,-2.89),.076,.089,.011)
    # Shop door: tongue-and-groove lower panel and screen insert held in
    # a milled wood frame. Screen holes use fine perspective-filtered coverage.
    for xx in (-.49,.49):
        m.rail('trim',(xx,.013,front-.025),(xx,2.092,front-.025),.081,.062,.006,up=Z)
    for yy in (.081,.873,2.051):
        m.rail('trim',(-.458,yy,front-.022),(.458,yy,front-.022),.06,.086,.006)
    for j in range(8):
        x=-.405+j*.116
        m.rail('trim',(x,.105,front+.014),(x,.836,front+.014),.111,.048,.006,up=Z)
    for xx in (-.55,.55):
        m.rail('deck',(xx,.002,front+.02),(xx,2.13,front+.02),.072,.087,.008,up=Z)
    m.rail('deck',(-.586,2.12,front+.018),(.585,2.12,front+.018),.091,.068,.008)
    gs=[[(-.451,.916,front+.008),(.451,.916,front+.008)],[(-.451,2.007,front+.008),(.451,2.007,front+.008)]]
    skin(m,'mesh',gs,-Z,.0025)
    m.sweep('galvanised',[(.422,.95,front-.048),(.422,.949,front-.087),(.344,.949,front-.096)],(.023,.023),round_n=9,smooth=True)
    for yy in (.29,1.73):
        m.rail('iron',(-.531,yy,front-.049),(-.409,yy,front-.049),.014,.051,.004)
    for cx in (-2.3,2.3): portal(m,cx,front,1.545,1.28,1.11)
    # Rough board and charred edge follow the painted sign; the map retains
    # its original brandless BAIT & TACKLE label as readable real type.
    m.sweep('signwood',[(-3.10,2.543,-1.53),(-3.03,2.545,-1.53),(-1.39,2.54,-1.53),(-1.32,2.543,-1.53)],
            [(.044,.52),(.055,.58),(.055,.574),(.042,.54)],bevel=.013)
    for x in (-2.90,-1.52):
        m.sweep('iron',[(x,2.59,-1.555),(x,2.59,-1.568)],(.027,.027),round_n=7)
    # Behind both windows there is a real dim room, including shelves,
    # angling floats and wooden bins. No emissive plates masquerade as glass.
    for cx in (-2.31,2.31):
        for y in (.94,1.42):
            m.rail('deck',(cx-.83,y,-.66),(cx+.83,y,-.66),.38,.067,.008)
            for s in (-1,1):
                m.rail('iron',(cx+s*.65,y-.19,-.53),(cx+s*.65,y-.045,-.77),.024,.032,.003)
        for j in range(5):
            x=cx-.41+j*.19
            m.turn('enamel',x,-.623,[(1.459,.031),(1.483,.049),(1.574+.012*(j%2),.049),(1.586+.012*(j%2),.041)],11,smooth=True)
            m.turn('galvanised',x,-.623,[(1.586+.012*(j%2),.045),(1.604+.012*(j%2),.045)],10)
    for i in range(4):
        yy=-.88+i*.25; z=-4.1-(3-i)*.32
        for k in (-1,1):
            m.rail('deck',(-.8,yy,z+k*.084),(.8,yy,z+k*.084),.161,.099,.01)
    for x in (-.65,.65):
        m.rail('pile',(x,-1.04,-5.17),(x,-.165,-3.95),.102,.16,.014)
    return m

def jon():
    m=Model('jon')
    # Plain historic hull is 4.4 x 1.55 m. A real jon has a broad, raked
    # transom-like bow, defined chine, flat pressed sole and riveted gunwales,
    # not a pointed rowboat. Waterline is y=0; stern +Z.
    ts=np.linspace(0.,1.,41)
    old_ts=np.linspace(0.,1.,15)
    def anchor(t):
        taper=max(0.,1.-t/.30)**1.65
        return -2.10+4.19*t,.766-.207*taper-.031*t, -.175+.219*taper, .288+.117*taper-.026*t
    def pt(s,t,h):
        z,w,b,top=anchor(t)
        # The pressed alloy panels are not planar. Small local dents and
        # two pressed ribs taper out at transom, bow, chine and gunwale, so
        # the original outline, rope eye, flat floor and AABB stay intact.
        end=math.sin(PI*t)**2
        edge=math.sin(PI*h)**2
        dents=(.0115*math.exp(-((t-.30)/.072)**2-((h-.67)/.18)**2) if s>0 else
                .0090*math.exp(-((t-.63)/.075)**2-((h-.48)/.17)**2))
        beads=end*(.0044*math.exp(-((h-.36)/.056)**2)+.0031*math.exp(-((h-.73)/.055)**2))
        offset=(beads-dents)*edge if abs(s)>.999 else 0.
        return np.array([s*(w*(.84+.16*h)+offset),b+(top-b)*h,z+.095*(1-h)*max(0.,1-t/.30)])
    for s in (-1,1):
        g=[[pt(s,t,h) for t in ts] for h in (0,.12,.22,.30,.36,.42,.51,.61,.67,.73,.80,.90,1)]
        skin(m,'galvanised',g,X*s,.011)
        m.sweep('galvanised',[pt(s,t,1)+[.005*s,.006,0] for t in old_ts],(.04,.044),round_n=10,smooth=True)
        m.sweep('galvanised',[pt(s,t,.37)+[.007*s,.002,0] for t in old_ts],(.028,.027),bevel=.007)
        # Real rivets along exterior lap line, individual heads rather than painted dots.
        for t in np.linspace(.035,.975,16):
            p=pt(s,t,.61)+np.array([s*.005,0,0])
            m.sweep('iron',[p,p+np.array([s*.007,0,0])],(.018,.018),round_n=9)
        for t in (.17,.33,.52,.69,.87):
            # Rivets at the real reinforcement and chine lap; heads emerge
            # only 3–5mm above the actual deformed plate, not painted dots.
            for h in (.22,.76):
                p=pt(s,t,h)+np.array([s*.0038,0,0])
                m.sweep('iron',[p,p+np.array([s*.0065,0,0])],(.013,.013),round_n=8)
    g=[[pt(float(s),t,0.) for s in np.linspace(-1.,1.,7)] for t in old_ts]
    skin(m,'galvanised',g,-Y,.011)
    for t,sgn in ((0.,-1),(1.,1)):
        grid=[[pt(float(s),t,h) for s in np.linspace(-1.,1.,7)] for h in (0.,.52,1.)]
        skin(m,'galvanised',grid,sgn*Z,.011)
        m.rail('galvanised',pt(-1,t,1),pt(1,t,1),.041,.042,.012)
    for s in (-1,0,1):
        m.sweep('galvanised',[np.array((s*.36,anchor(t)[2]-.012,anchor(t)[0]+.025)) for t in old_ts[2:-1]],(.048,.039),bevel=.012)
    for t in (.17,.33,.52,.69,.87):
        p=pt(-1,t,.91); q=pt(-1,t,.06); r=pt(1,t,.06);u=pt(1,t,.91)
        m.sweep('galvanised',[p+[.009,0,0],q+[.025,0,0],r+[-.025,0,0],u+[-.009,0,0]],(.045,.037),bevel=.009,up=Z)
    for zz in (-.6,.8):
        m.rail('enamel',(-.716,.24,zz),(.716,.24,zz),.309,.069,.018)
        for s in (-1,1):
            m.rail('galvanised',(s*.61,.18,zz),(s*.68,-.115,zz),.099,.042,.008)
    # Compact articulated outboard: rounded cowling, mounting clamp, tiller and
    # bent anti-ventilation plate. Propeller is underwater, modelled not textured.
    m.sweep('jon_cowl',[(0,.47,2.135),(0,.47,2.18),(0,.48,2.36),(0,.49,2.47),(0,.49,2.50)],
            [(.269,.312),(.352,.377),(.379,.374),(.311,.329),(.208,.249)],bevel=.065)
    # Cowling gasket lip, compact ventilation louvres and over-centre latch,
    # all recessed within the existing motor envelope and distinct finish.
    for side in (-1,1):
        m.sweep('jon_rubber',[(side*.126,.335,2.16),(side*.159,.331,2.22),(side*.171,.331,2.36),(side*.145,.338,2.44)],(.013,.014),bevel=.003)
        for k in range(4):
            z=2.215+k*.045
            m.rail('jon_cowl',(side*.172,.514,z),(side*.172,.514,z+.024),.015,.023,.004,up=X)
        m.sweep('iron',[(side*.142,.342,2.45),(side*.144,.374,2.45)],(.017,.043),bevel=.004,up=Z)
    m.rail('galvanised',(0,.291,2.29),(0,-.26,2.375),.093,.136,.017,up=Z)
    # Forward pivot bushing and transverse clamp bolts are real 3D parts.
    m.sweep('iron',[(0,.211,2.295),(0,.173,2.303)],(.131,.119),round_n=12,smooth=True)
    m.sweep('galvanised',[(-.072,.165,2.31),(.072,.165,2.31)],(.032,.032),round_n=10)
    for side in (-1,1):
        m.sweep('iron',[(side*.068,.165,2.31),(side*.081,.165,2.31)],(.049,.049),round_n=6)
    m.sweep('galvanised',[(0,-.229,2.373),(0,-.268,2.425),(0,-.248,2.521)],[(.071,.08),(.09,.083),(.061,.061)],round_n=10)
    m.rail('enamel',(-.14,-.091,2.40),(.14,-.091,2.40),.134,.021,.004)
    for i in range(3):
        a=i*2*PI/3; radial=X*math.cos(a)+Y*math.sin(a); arc=-X*math.sin(a)+Y*math.cos(a); c=np.array((0,-.246,2.53))
        m.sweep('galvanised',[c+radial*.022,c+radial*.070+arc*.018,c+radial*.107+arc*.05],
                [(.019,.016),(.047,.016),(.035,.011)],bevel=.003,up=Z)
    for x in (-.111,.111):
        m.sweep('galvanised',[(x,.326,2.14),(x,.219,2.017),(x,.125,2.034)],(.041,.043),bevel=.008)
    m.sweep('iron',[(.118,.322,2.22),(.216,.326,2.03),(.279,.354,1.752)],[(.03,.037),(.033,.032),(.049,.046)],round_n=9,smooth=True)
    # Model the handle's grippy rubber sleeve, including annular ribbing;
    # cover the actual original tiller axis, not a detached cylinder.
    a=np.array((.216,.326,2.03));b=np.array((.279,.354,1.752));path=[];sizes=[]
    for k,t in enumerate(np.linspace(.44,.98,19)):
        path.append(a+(b-a)*t)
        d=.051 if k%2 else .058
        if k in (0,18): d=.048
        sizes.append((d,d*.96))
    m.sweep('jon_rubber',path,sizes,round_n=14,smooth=True)
    m.eye('galvanised',(0,.235,-2.106),X,Y,.039,.027,.006)
    for s in (-1,1):cleat(m,(s*.62,.271,1.82),.65)
    return m

def painter_link():
    m=Model('painter_link')
    # A real rope cross-section in metres. The map stretches only its long
    # axis between catenary points; transverse strands never grow with length.
    rs=[]; n=12
    for j in range(9):
        a=np.arange(n)*2*PI/n
        rr=.0132+.0015*np.cos(3*a-j*PI/2)
        rs.append(np.stack((rr*np.cos(a),np.ones(n)*(j/8.-.5),rr*np.sin(a)),axis=-1))
    m.rings('rope',rs,smooth=True)
    return m

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=pathlib.Path,default=DEST)
    p.add_argument('--only',choices=['catwalk','pile','landing','boathouse','bait_shop','jon','painter_link'])
    args=p.parse_args(); args.out.mkdir(parents=True,exist_ok=True)
    woods={'deck','rope',*PLANKED}
    metal={'roof','galvanised','iron','enamel','filament','jon_cowl','jon_rubber'}
    rows=[]
    for mat in MATS:
        scan='rough_wood' if mat=='pile' else 'weathered_brown_planks' if mat in woods else ('worn_corrugated_iron' if mat=='roof' else 'green_metal_rust' if mat in metal else 'weathered_brown_planks')
        rows.append(f'newmtl cypress_{mat}\nKd .60 .57 .51\nNs 40\nmap_Kd ../../{scan}_diff.webp\nnorm ../../{scan}_nor.webp\nmap_Pr -imfchan g ../../{scan}_arm.webp')
    (args.out/'marina_slots.mtl').write_text('\n\n'.join(rows)+'\n',encoding='ascii')
    for fn in (catwalk,piled,landing,boathouse,bait_shop,jon,painter_link):
        if not args.only or args.only==('pile' if fn is piled else fn.__name__): fn().export(args.out)
if __name__=='__main__':main()
