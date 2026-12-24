#!/usr/bin/env python3
"""Original Xingu dugout, mm-scale closed shell and separate naval details.
No photo assets, downloads, runtime shape building, or shared game RNG.
Python 3 + NumPy. OBJ in metres, bow -Z, water datum y=0.
"""
from pathlib import Path
from collections import Counter,defaultdict
import argparse, math, hashlib, json
import numpy as np

MATS=('hull','interior','rim','thwart','paddle','eye','stake','rope')
ROOT=Path(__file__).resolve().parents[3]
DEST=ROOT/'assets/photoreal/casimbu/canoe'
PI=math.pi
X,Y,Z=np.eye(3)
def unit(a): return a/max(1e-12,np.linalg.norm(a))
def pt(a):return np.array(a,dtype=float)
def q(a): return tuple(round(float(x),6) for x in a)

class Mesh:
    def __init__(self,name): self.name=name;self.parts=[]
    def part(self,faces):
        # faces contain material, three positions and metric UVs; exact
        # welded geometry is checked before export, with outward orientation.
        volume=sum(np.dot(a,np.cross(b,c))/6 for _,(a,b,c),_ in faces)
        if volume<0: faces=[(m,(a,c,b),(u,w,v)) for m,(a,b,c),(u,v,w) in faces];volume=-volume
        edges=Counter()
        for m,(a,b,c),_ in faces:
            if np.linalg.norm(np.cross(b-a,c-a))<1e-11:raise ValueError('collapsed '+self.name)
            for p,r in ((a,b),(b,c),(c,a)):
                aa,bb=q(p),q(r)
                if aa==bb:raise ValueError('quantized collapse '+self.name)
                edges[(aa,bb)]+=1
        bad=[e for e,n in edges.items() if n!=1 or edges[e[::-1]]!=1]
        assert not bad and volume>1e-10,(self.name,len(bad),volume)
        self.parts.append((faces,volume))
    def export(self,out):
        tables=[{}, {}, {}];by=defaultdict(list)
        for faces,_ in self.parts:
            smooth=defaultdict(lambda:np.zeros(3))
            for mat,(a,b,c),_ in faces:
                n=np.cross(b-a,c-a)
                for p in (a,b,c):smooth[(mat,q(p))]+=n
            for mat,ps,uvs in faces:
                n=np.cross(ps[1]-ps[0],ps[2]-ps[0])
                ns=[]
                for p in ps:
                    sm=unit(smooth[(mat,q(p))]);ns.append(sm if np.dot(sm,n)>1e-10 else unit(n))
                by[mat].append((ps,uvs,ns))
        lines=[]
        def index(tab,val):
            key=q(val)
            if key not in tab:tab[key]=len(tab)+1
            return tab[key]
        for mat in MATS:
            if mat not in by:continue
            lines.append('usemtl casimbu_'+mat)
            for ps,uvs,ns in by[mat]:
                lines.append('f '+' '.join('/'.join(str(index(t,a)) for t,a in zip(tables,(p,u,n))) for p,u,n in zip(ps,uvs,ns)))
        body=['# Original Xingu dugout; rebuild via tools/scenery/casimbu/bake_canoe.py','mtllib canoe_slots.mtl','o '+self.name]
        for keyword,tab in zip(('v','vt','vn'),tables):body.extend(keyword+' '+' '.join(f'{v:.6f}' for v in a) for a in tab)
        raw=('\n'.join(body+lines)+'\n').encode(); dest=out/(self.name+'.obj');dest.write_bytes(raw)
        xyz=np.array(list(tables[0])); report={'parts':len(self.parts),'triangles':sum(len(f) for f,_ in self.parts),'slots':len(by),'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),'bounds': [xyz.min(0).tolist(),xyz.max(0).tolist()],'volume_m3':sum(v for _,v in self.parts)}
        print(self.name,report);return report

def tri(fs,mat,a,b,c,u,v,w):fs.append((mat,(pt(a),pt(b),pt(c)),(pt(u),pt(v),pt(w))))
def quad(fs,mat,a,b,c,d,uv):
    tri(fs,mat,a,b,c,*uv[:3]);tri(fs,mat,a,c,d,uv[0],uv[2],uv[3])
def cap_strip(fs,mat,a,b,c,d,flip=False):
    # Cross-cut UV across actual terminal face, not repeated plank edges.
    p=[a,b,c,d];uv=[(i[0],i[1]) for i in p]
    if flip:p=p[::-1];uv=uv[::-1]
    quad(fs,mat,*p,uv)

def hull_section(z,angles):
    t=(z+2.60)/5.20; edge=abs(z)/2.60
    w=.45*(.11+.89*max(0.,math.sin(PI*t))**.55)+.014*math.exp(-((z-2.20)/.25)**2)
    rim=.27+.12*edge**3+.012*max(0,-z/2.6)**2
    keel=-.135+.135*edge**3.2
    iw=max(.010,w-.055) if w>.075 else w*.40
    floor=-.078+.132*edge**3.0
    outer=[];inner=[]
    for a in angles:
        u=math.sin(a); v=(1.-math.cos(a))**.90
        # Asymmetric tool-marked wood, <3mm, maintains exact port/starboard shell thickness.
        wav=.0025*math.sin(z*8.1+u*5.2)*math.sin(PI*t)
        outer.append(pt((u*(w+wav),keel+(rim-keel)*v,z)))
        inner.append(pt((u*iw,floor+(rim-.006-floor)*v,z)))
    return np.array(outer),np.array(inner)

def poly_area(poly):return abs(sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(poly,poly[1:]+poly[:1])))/2 if len(poly)>2 else 0.
def below_water(poly):
    out=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        if a[1]<=0:out.append(a)
        if (a[1]<=0)!=(b[1]<=0):out.append(a+(b-a)*(-a[1]/(b[1]-a[1])))
    return out

def hull(mesh):
    zs=np.array(sorted(set(np.linspace(-2.6,2.6,49).tolist()+[-1.70,-.35,1.1,2.30])))
    angles=np.linspace(-PI/2,PI/2,25); n=len(angles)
    rings=[];arc=[];woodarea=[];underarea=[]
    for z in zs:
        outer,inner=hull_section(z,angles)
        ring=np.vstack([outer,inner[::-1]]);rings.append(ring)
        arc.append(np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.vstack([ring,ring[0]]),axis=0),axis=1))])
        woodarea.append(poly_area([p[:2] for p in ring]));underarea.append(poly_area(below_water([p[:2] for p in outer])))
    fs=[]
    for i in range(len(zs)-1):
        for j in range(2*n):
            k=(j+1)%(2*n);mat='hull' if j<n-1 else ('interior' if n<=j<2*n-1 else 'rim')
            # Grain follows longitudinal V; the cross-section arc is true metres.
            uv=[(arc[i][j],zs[i]),(arc[i][j+1],zs[i]),(arc[i+1][j+1],zs[i+1]),(arc[i+1][j],zs[i+1])]
            quad(fs,mat,rings[i][j],rings[i][k],rings[i+1][k],rings[i+1][j],uv)
    # Seal terminal cross-sections through the material's thickness, not a
    # triangle fan spanning the open hollow, and no double-sided backfaces.
    for i,flip in ((0,False),(-1,True)):
        for j in range(n-1):
            a=rings[i][j];b=rings[i][2*n-1-j];c=rings[i][2*n-2-j];d=rings[i][j+1]
            cap_strip(fs,'rim',a,b,c,d,flip)
    mesh.part(fs)
    area=np.array(woodarea);under=np.array(underarea)
    integ=lambda a:float(np.sum((a[:-1]+a[1:])*.5*np.diff(zs)))
    return {'shell_wood_m3':integ(area),'displacement_at_y0_m3':integ(under),'midsection_wall_beam_m':.90,'mid_hollow_depth_m':.342,'nominal_draft_m':.135,'rim_freeboard_m':.27}

def ringed(mesh,mat,rings):
    rs=np.array(rings);n=rs.shape[1];arc=np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.vstack((rs[1],rs[1][0])),axis=0),axis=1))];cent=rs.mean(1);ln=np.r_[0,np.cumsum(np.linalg.norm(np.diff(cent,axis=0),axis=1))];fs=[]
    for i in range(len(rs)-1):
        for j in range(n):
            k=(j+1)%n;quad(fs,mat,rs[i,j],rs[i,k],rs[i+1,k],rs[i+1,j],[(arc[j],ln[i]),(arc[j+1],ln[i]),(arc[j+1],ln[i+1]),(arc[j],ln[i+1])])
    for i in (0,len(rs)-1):
        center=cent[i];a0=unit(rs[i,0]-center);axis=unit(np.cross(rs[i,1]-center,a0))
        for j in range(n):
            p=rs[i,j];r=rs[i,(j+1)%n];uv=lambda x:(float(np.dot(x-center,a0)),float(np.dot(x-center,axis)))
            if i==0:tri(fs,mat,center,r,p,(0,0),uv(r),uv(p))
            else:tri(fs,mat,center,p,r,(0,0),uv(p),uv(r))
    mesh.part(fs)

def sweep(mesh,mat,path,sizes,round_n=8,bevel=.010,up=Y):
    path=np.array(path);sizes=np.array(sizes);sizes=np.tile(sizes,(len(path),1)) if sizes.ndim==1 else sizes
    rings=[];tans=np.array([unit(path[min(i+1,len(path)-1)]-path[max(i-1,0)]) for i in range(len(path))]);guide=up if np.max(np.abs(tans@up))<.94 else min((X,Y,Z),key=lambda u:np.max(np.abs(tans@u)))
    for c,t,(w,h) in zip(path,tans,sizes):
        u=unit(np.cross(guide,t));v=np.cross(t,u)
        if round_n:
            a=np.arange(round_n)*2*PI/round_n;pts=np.column_stack((w*.5*np.cos(a),h*.5*np.sin(a)))
        else:
            a,b=w/2,h/2;d=min(bevel,a*.7,b*.7);pts=np.array([(-a+d,-b),(a-d,-b),(a,-b+d),(a,b-d),(a-d,b),(-a+d,b),(-a,b-d),(-a,-b+d)])
        rings.append([c+u*q[0]+v*q[1] for q in pts])
    ringed(mesh,mat,rings)

def eye(mesh,center):
    # Torus in the X/Y plane, complete positive-volume metal and real hole.
    center=pt(center);rings=[];n=20;k=8
    for a in np.arange(n)*2*PI/n:
        rad=pt((math.cos(a),math.sin(a),0));c=center+rad*.027
        rings.append([c+.005*(rad*math.cos(b)+Z*math.sin(b)) for b in np.arange(k)*2*PI/k])
    fs=[]
    for i in range(n):
        for j in range(k):
            i1,j1=(i+1)%n,(j+1)%k;quad(fs,'eye',rings[i][j],rings[i1][j],rings[i1][j1],rings[i][j1],[(i/n,j/k),((i+1)/n,j/k),((i+1)/n,(j+1)/k),(i/n,(j+1)/k)])
    mesh.part(fs)

def dugout():
    m=Mesh('dugout');hydro=hull(m)
    # Hand-cut thwarts span real gunwale/side contacts. Forward seat receives
    # existing rope coil y=.23, stern saddle supports engine base y=.27..37.
    for z,y,span in ((-1.70,.203,.55),(-.35,.222,.79),(1.10,.225,.69),(2.30,.267,.40)):
        sweep(m,'thwart',[(-span/2,y,z),(-span/2+.013,y,z),(span/2-.013,y+.0015,z),(span/2,y+.0015,z)],[(.22,.044),(.24,.050),(.24,.050),(.22,.044)],0,.010)
    # Two removable narrow footboards sit on three actual timber risers in
    # the excavated bilge; most of the hollow and thick sides remain visible.
    # The centre footboard is above the lake datum, not a water-occlusion plane.
    for z in (-1.,0.,1.):
        sweep(m,'thwart',[(-.145,-.030,z),(.145,-.030,z)],(.083,.094),0,.008)
    for x in (-.063,.063):
        sweep(m,'thwart',[(x,.024,-1.28),(x,.025,-.85),(x,.026,.85),(x,.024,1.28)],(.118,.028),0,.006)
    # Actual paddle shaft, flattened asymmetric spoon and a grip, all closed.
    a=pt((-.115,.252,-.83));b=pt((.06,.252,.45));d=b-a
    sweep(m,'paddle',[a,a+d*.07,a+d*.50,a+d*.92,b],[(.041,.035),(.032,.031),(.029,.029),(.033,.030),(.045,.027)],12)
    sweep(m,'paddle',[b,b+d*.06,b+d*.14+X*.018,b+d*.24,b+d*.29],[(.045,.027),(.094,.021),(.147,.020),(.131,.018),(.067,.016)],0,.005)
    eye(m,(0,.405,-2.49))
    return m,hydro

def rope():
    m=Mesh('rope_link');rings=[];n=12
    for i in range(9):
        a=np.arange(n)*2*PI/n;r=.0085+.0013*np.cos(3*a-i*PI/2);rings.append(np.stack([r*np.cos(a),np.ones(n)*(i/8-.5),r*np.sin(a)],axis=1))
    ringed(m,'rope',rings);return m

def stake():
    m=Mesh('mooring_stake');sweep(m,'stake',[(0,-.08,0),(.003,-.02,.003),(-.006,.18,.005),(-.009,.235,.009)],[(.052,.048),(.061,.054),(.048,.047),(.041,.041)],10);return m

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,default=DEST);args=ap.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    rows=[]
    for mat in MATS:
        scan='rusty_metal_02' if mat=='eye' else 'rough_wood'
        rows.append(f'newmtl casimbu_{mat}\nKd .43 .35 .26\nNs 32\nmap_Kd ../../{scan}_diff.webp\nnorm ../../{scan}_nor.webp\nmap_Pr -imfchan g ../../{scan}_arm.webp')
    (args.out/'canoe_slots.mtl').write_text('\n\n'.join(rows)+'\n')
    m,hydro=dugout(); rep={m.name:m.export(args.out),'hydrostatic_estimate':hydro}
    for m in (rope(),stake()):rep[m.name]=m.export(args.out)
    (args.out/'canoe_report.json').write_text(json.dumps(rep,indent=2)+'\n');print('Hydrostatic estimate',hydro)
if __name__=='__main__':main()
