"""Bake Solbaram's unbranded quay equipment. Python 3 + numpy; no downloaded mesh.
Units: metres, Y up. Each connected part is closed, manifold and outward.
GLB materials are class tags; Godot binds the project's CC0 scans at load.
Usage: python <this file> --out <solbaram_work.glb> [--manifest <json>].
"""
import argparse, collections, json, math, struct
from pathlib import Path
import numpy as np
from math import sin, cos, pi
TAU=2*pi
palette={'powder':'adbab6','spruce':'496565','steel':'878d87','iron':'424842','rubber':'383933','cord':'516154','twine':'636d50','vinyl':'4a6d64','brass':'a99661','foam':'dcd6c4','tape':'b09464','glass':'748f8c','amber':'d59948','lens':'d2d5c5','crimson':'8a3f39','canvas':'585d48','bait':'77503e'}
def unit(v): return v/max(np.linalg.norm(v),1e-17)
def vec(*v): return np.array(v,dtype=float)
X,Y,Z=np.eye(3)
def circ(n): return np.arange(n)*TAU/n
def ident(a):return a
def rotate(axis,angle): # Rodrigues
    a=unit(axis); c,s=cos(angle),sin(angle)
    return np.eye(3)*c+(1-c)*np.outer(a,a)+s*np.array([[0,-a[2],a[1]],[a[2],0,-a[0]],[-a[1],a[0],0]])
class Shape:
    def __init__(self,name):
        self.name=name;self.p=collections.defaultdict(list);self.parts=[]
    def add(self,mat,v,f,label):
        v=np.array(v,float);f=np.array(f,int)
        a,b,c=v[f[:,0]],v[f[:,1]],v[f[:,2]]
        signed=np.einsum('ij,ij->i',a-v.mean(axis=0),np.cross(b-a,c-a)).sum()/6
        assert abs(signed)>1e-12,(self.name,label,'zero volume')
        if signed<0: f=f[:,[0,2,1]]
        edges=np.sort(np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),axis=1)
        _,cnt=np.unique(edges,axis=0,return_counts=True)
        directed=np.vstack((f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]))
        assert np.all(cnt==2) and len(np.unique(directed,axis=0))==len(directed),(self.name,label,'nonmanifold')
        face=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]])
        assert np.linalg.norm(face,axis=1).min()>1e-12,(self.name,label,'flat')
        vnorm=np.zeros_like(v)
        for k in range(3):
            e1=v[f[:,(k+1)%3]]-v[f[:,k]];e2=v[f[:,(k+2)%3]]-v[f[:,k]]
            angle=np.arctan2(np.linalg.norm(np.cross(e1,e2),axis=1),np.einsum('ij,ij->i',e1,e2))
            np.add.at(vnorm,f[:,k],face/np.linalg.norm(face,axis=1)[:,None]*angle[:,None])
        vnorm/=np.maximum(np.linalg.norm(vnorm,axis=1)[:,None],1e-10)
        self.p[mat].append((v.astype('<f4'),vnorm.astype('<f4'),f))
        self.parts.append((label,len(f),float(abs(signed))))
def bands(shape,mat,rows,label,loop=False,xform=ident,cappts=None):
    r,n=len(rows),len(rows[0]); v=list(np.asarray(rows).reshape((-1,3))); f=[]
    for i in range(r if loop else r-1):
        nxt=(i+1)%r
        for k in range(n):
            a=i*n+k;b=i*n+(k+1)%n;c=nxt*n+(k+1)%n;d=nxt*n+k
            f.extend(((a,b,c),(a,c,d)))
    if not loop:
        for i in (0,r-1):
            cen=np.mean(rows[i],axis=0) if cappts is None else cappts[int(i>0)]
            vi=len(v);v.append(cen)
            for k in range(n):
                j=i*n+k;q=i*n+(k+1)%n
                f.append((vi,q,j) if i==0 else (vi,j,q))
    shape.add(mat,xform(np.asarray(v)),f,label)
def tube(sh,mat,path,rad,label,n=8,loop=False,phase=0):
    path=np.asarray(path);rows=[];ref=None
    for j,p in enumerate(path):
        f=unit(path[(j+1)%len(path)]-path[j-1]) if loop else unit(path[min(j+1,len(path)-1)]-path[max(j-1,0)])
        if ref is None: ref=unit(np.cross(f,np.eye(3)[np.argmin(abs(f))]))
        a=unit(ref-f*np.dot(ref,f));b=np.cross(f,a)
        ref=a
        r=rad[j] if isinstance(rad,(list,np.ndarray)) else rad
        rows.append([p+r*(a*cos(t+phase)+b*sin(t+phase)) for t in circ(n)])
    bands(sh,mat,rows,label,loop)
def rr(w,d,r,n=4):
    r=min(r,w*.43,d*.43);p=[]
    for ox,oz,ang in ((w/2-r,d/2-r,0),(-w/2+r,d/2-r,90),(-w/2+r,-d/2+r,180),(w/2-r,-d/2+r,270)):
        for a in np.linspace(ang,ang+90,n):
            a=np.radians(a);p.append([ox+r*cos(a),oz+r*sin(a)])
    return np.asarray(p)
def loft(sh,mat,layers,label,loop=False,rot=None,pos=(0,0,0)):
    rings=[]
    for y,w,d,r,ox,oz in layers:
        points=rr(w,d,r)
        rings.append(np.array([vec(x+ox,y,z+oz) for x,z in points]))
    bands(sh,mat,rings,label,loop,lambda v:v@(np.eye(3) if rot is None else rot.T)+np.asarray(pos))
def mould(sh,mat,at,size,b,label,rot=None):
    w,h,d=size;b=min(b,w*.22,h*.24,d*.22);r=min(w,d)*.10
    layers=[(-h/2,w-2*b,d-2*b,max(r-b,.002),0,0),(-h/2+b,w,d,r,0,0),(h/2-b,w,d,r,0,0),(h/2,w-2*b,d-2*b,max(r-b,.002),0,0)]
    loft(sh,mat,layers,label,rot=rot,pos=at)
def ring(sh,mat,c,axis,R,r,label,n=32,sides=7):
    axis=unit(np.asarray(axis,float));a=unit(np.cross(axis,np.eye(3)[np.argmin(abs(axis))]));b=np.cross(axis,a)
    tube(sh,mat,[c+R*(a*cos(t)+b*sin(t)) for t in circ(n)],r,label,sides,True)
def panel(sh,mat,poly,thick,label):
    v=np.asarray(poly); a=unit(np.cross(v[1]-v[0],v[-1]-v[0]))
    bands(sh,mat,[v-a*thick/2,v+a*thick/2],label)
def lathe(sh,mat,origin,axis,profile,label,n=32,loop=False,tread=0):
    axis=unit(np.asarray(axis,float));a=unit(np.cross(axis,np.eye(3)[np.argmin(abs(axis))]));b=np.cross(axis,a)
    rows=[]
    for j,(d,r) in enumerate(profile):
        rows.append([origin+axis*d+(a*cos(t)+b*sin(t))*(r-(tread if (k+2*j)%8<2 and j in (3,4,5) else 0)) for k,t in enumerate(circ(n))])
    bands(sh,mat,rows,label,loop)
def tire(sh,p,rad,width,axis=X,mat='rubber',tag='road',grooves=True):
    w=width/2
    prof=[(-.88*w,.62*rad),(-w,.76*rad),(-.90*w,.925*rad),(-.69*w,rad),(-.20*w,rad),(.35*w,rad),(.74*w,rad),(.99*w,.93*rad),(w,.78*rad),(.87*w,.62*rad)]
    lathe(sh,mat,p,axis,prof,tag+' tire with shoulder and beads',48,True,.008 if grooves else 0)
def truck():
    q=Shape('LightLorry')
    # Modelled as a cab-over flatbed: empty interior, framed panes, visible seat backs.
    for x in [-.48,.48]:
        mould(q,'iron',(x,.55,.10),(.115,.18,3.82),.023,'longitudinal chassis')
    for z in [-1.28,1.44]:
        tube(q,'iron',[vec(-.75,.308,z),vec(.75,.308,z)],.056,'axle',12)
        for side in [-1,1]:
            p=vec(side*.761,.303,z);tire(q,p,.303,.17)
            lathe(q,'steel',p,X,[(-.066,.119),(-.087,.174),(-.057,.188),(.058,.188),(.091,.171),(.066,.119)],'spun wheel with through opening',24,True)
            lathe(q,'iron',p+side*.06*X,X,[(-.033,.061),(.033,.076)],'bearing cap',16)
            for t in circ(6):
                d=Y*cos(t)+Z*sin(t)
                tube(q,'steel',[p+side*.063*X+d*.052,p+side*.075*X+d*.147],.018,'wheel spoke',6)
            points=[p+vec(side*.026,.345*sin(a),.38*cos(a)) for a in np.linspace(.08,pi-.08,20)]
            tube(q,'rubber',points,.027,'rounded lip of wheel spray guard',8)
    layers=[(.62,1.56,1.17,.14,0,-1.38),(.67,1.68,1.36,.15,0,-1.40),(.96,1.75,1.43,.16,0,-1.41),(1.18,1.72,1.40,.16,0,-1.41),(1.22,1.66,1.35,.16,0,-1.39)]
    loft(q,'powder',layers,'pressed sheet-metal front and cab waist')
    loft(q,'powder',[(1.843,1.60,1.10,.15,0,-1.23),(1.881,1.63,1.12,.16,0,-1.23),(1.93,1.50,1.03,.18,0,-1.22)],'rolled rain gutter and roof crown')
    for s in [-1,1]:
        xs=s*.781
        tube(q,'powder',[vec(s*.804,1.205,-1.999),vec(xs,1.34,-1.937),vec(s*.749,1.855,-1.735)],.043,'sloping A pillar',10)
        tube(q,'powder',[vec(s*.81,1.2,-.796),vec(s*.773,1.855,-.724)],.051,'rear cab pillar',10)
        # Side glass does not occupy the front window or share its slab.
        verts=[vec(s*.82,1.25,-1.934),vec(s*.807,1.25,-.857),vec(s*.75,1.823,-.805),vec(s*.75,1.823,-1.703)]
        panel(q,'glass',verts,.009,'side glazing')
        mould(q,'rubber',(s*.47,1.14,-.98),(.41,.42,.13),.042,'upholstered seat back',rotate(X,-.10))
        tube(q,'iron',[vec(s*.80,1.25,-1.79),vec(s*.97,1.34,-1.88),vec(s*1.03,1.38,-1.85)],.018,'mirror bracket',7)
        mould(q,'rubber',(s*1.03,1.41,-1.85),(.09,.19,.13),.028,'wing mirror')
        mould(q,'iron',(s*.857,1.108,-.99),(.026,.035,.122),.008,'door pull')
        lamp=vec(s*.64,.985,-2.145)
        mould(q,'lens',lamp,(.265,.13,.07),.019,'ribbed headlamp')
        mould(q,'amber',lamp+vec(s*.083,-.091,-.004),(.098,.041,.06),.008,'turn signal')
        for yy in [.817,.87]:
            mould(q,'iron',(s*.27,yy,-2.125),(.45,.022,.028),.005,'slatted intake')
        for zz in [-1.838,-.899]:
            tube(q,'iron',[vec(s*.862,.749,zz),vec(s*.852,1.172,zz+.035)],.005,'stamped door reveal',5)
        mould(q,'crimson',(s*.61,.69,2.208),(.255,.082,.075),.017,'stop lamp')
    panel(q,'glass',[vec(-.768,1.259,-2.016),vec(.768,1.259,-2.016),vec(.71,1.817,-1.754),vec(-.71,1.817,-1.754)],.013,'laminated windscreen')
    panel(q,'powder',[vec(-.79,1.19,-.765),vec(.79,1.19,-.765),vec(.75,1.85,-.713),vec(-.75,1.85,-.713)],.035,'cab back')
    mould(q,'iron',(0,1.20,-1.80),(1.44,.15,.31),.040,'dashboard')
    ring(q,'rubber',vec(-.43,1.307,-1.54),vec(0,.60,.8),.138,.013,'steering wheel',24)
    for s in [-1,1]:
        tube(q,'iron',[vec(s*.51,1.279,-2.023),vec(s*.25,1.345,-1.994)],.009,'wiper arm',7)
        tube(q,'rubber',[vec(s*.51,1.337,-2.004),vec(s*.06,1.356,-1.995)],.009,'wiper blade',6)
    mould(q,'rubber',(0,.674,-2.114),(1.73,.13,.15),.028,'front bumper')
    mould(q,'steel',(0,.781,.787),(1.74,.105,2.83),.019,'floor of flatbed')
    mould(q,'spruce',(0,.99,2.162),(1.73,.367,.076),.015,'pressed rear dropside')
    for s in [-1,1]:
        mould(q,'spruce',(s*.843,.995,.79),(.074,.367,2.75),.014,'folding bed sill')
        for y in [.88,1.052,1.16]:mould(q,'spruce',(s*.887,y,.79),(.019,.029,2.64),.005,'stamped external strengthening bead')
        for z in [-.47,.34,1.28,2.015]:
            mould(q,'steel',(s*.897,.829,z),(.039,.067,.123),.010,'dropside hinge')
        tube(q,'steel',[vec(s*.75,.82,-.575),vec(s*.75,1.69,-.575),vec(s*.60,1.76,-.575)],.029,'headboard hoop',8)
    for y in [1.37,1.68]:tube(q,'steel',[vec(-.745,y,-.575),vec(.745,y,-.575)],.018,'load screen',8)
    for x in [-.43,0,.43]:tube(q,'steel',[vec(x,.84,-.575),vec(x,1.68,-.575)],.014,'load screen upright',7)
    return q
def trap(i):
    sh=Shape('Pot%d'%i);r=.327+.014*i;h=[.116,.139,.166][i]
    # Flattened cylindrical spring pot, net slack between real hoops. Folded layers vary by seed.
    def pt(t,u,k=0):
        rad=r*(1-.125*sin(pi*u)**2)+.004*sin(3*t+.9*i)*sin(pi*u)
        return vec(rad*cos(t),.0085+u*h+( .0025*sin(2*t+i)+.0015*cos(3*t))*u,rad*sin(t))
    for u in [0,.44,1]:
        tube(sh,'steel',[pt(t,u) for t in circ(34)],.0085 if u!=.44 else .0065,'galvanised spring circle',6,True)
    for start in circ(14):
        for sign in [-1,1]:
            tube(sh,'cord',[pt(start+sign*(TAU/14)*u,u) for u in np.linspace(0,1,7)],.0033,'interlaced perimeter twine',5)
    # Mouth slopes into the collapsed chamber, held by the surrounding webs. No opaque fake drum.
    ctr=vec(.031*cos(i),0,-.028)
    for t in circ(18):
        path=[]
        for f in np.linspace(0,1,5):
            p=pt(t,.99)*(1-f)+ (ctr+vec(.090*cos(t+.32),h*.46,.090*sin(t+.32)))*f
            p[1]-=.011*sin(f*pi);path.append(p)
        tube(sh,'twine',path,.0035,'entrance net',5)
    ring(sh,'cord',ctr+Y*h*.46,Y,.09,.004,'funnel lip',22,6)
    for j in range(2):
        ang=.7+i*.45+j*pi
        tube(sh,'twine',[pt(ang,0),pt(ang+.10,.44)+X*.006,pt(ang+.18,1)],.006,'binding tie',6)
    return sh
def coolers():
    sh=Shape('FoamCrate')
    # Shell follows moulded outside, rolled lip, inside walls and inset floor.
    loft(sh,'foam',[(0,.566,.347,.029,0,0),(.016,.590,.374,.031,0,0),(.200,.602,.387,.032,0,0),(.212,.596,.380,.030,0,0),(.214,.539,.326,.024,0,0),(.188,.531,.322,.022,0,0),(.029,.503,.296,.021,0,0)],'open EPS tote with 24–37 mm walls')
    lid=Shape('FoamLid')
    loft(lid,'foam',[(0,.538,.328,.021,0,0),(.017,.541,.330,.021,0,0),(.019,.604,.392,.031,0,0),(.039,.607,.394,.032,0,0),(.048,.591,.378,.032,0,0)],'mating EPS lid and recessed lip')
    return [sh,lid]
def washing():
    sh=Shape('WashStand')
    # Axle sits in two continuous bent tube A-frames with flattened feet.
    for x in (-.235,.235):
        for z in (-.24,.24):
            mould(sh,'rubber',(x,.020,z),(.10,.04,.12),.009,'anti-slip foot')
        tube(sh,'steel',[vec(x,.040,-.24),vec(x,.10,-.232),vec(x,.364,-.075),vec(x,.386,0),vec(x,.364,.072),vec(x,.084,.237),vec(x,.04,.24)],.021,'reel trestle',8)
        ring(sh,'spruce',vec(x,.383,0),X,.225,.014,'spoked hose flange',30)
        for a in circ(6):
            tube(sh,'spruce',[vec(x,.383,0),vec(x,.383+.220*cos(a),.220*sin(a))],.009,'flange spoke',6)
    tube(sh,'steel',[vec(-.30,.383,0),vec(.31,.383,0)],.022,'hose axle',12)
    for loop in range(2):
        nturn=9 if not loop else 7
        path=[]
        for k in range(nturn*18+1):
            f=k/(nturn*18);a=TAU*nturn*f
            path.append(vec((-.194+.388*f)*(1 if not loop else -1),.383+(.157+.023*loop)*cos(a),(.157+.023*loop)*sin(a)))
        tube(sh,'vinyl',path,.0124,'compressed helical hose',7)
    tube(sh,'vinyl',[vec(-.194,.563,0),vec(-.22,.55,-.19),vec(-.276,.41,-.26),vec(-.326,.20,-.28),vec(-.31,.042,-.435),vec(-.27,.014,-.51),vec(-.15,.014,-.586),vec(.05,.014,-.60),vec(.23,.014,-.57)],.012,'free washdown tail',8)
    tube(sh,'brass',[vec(.23,.017,-.57),vec(.31,.017,-.55)],.016,'hose nozzle',9)
    tube(sh,'steel',[vec(.31,.383,0),vec(.31,.48,.035),vec(.36,.48,.035)],.012,'bent crank')
    tube(sh,'rubber',[vec(.36,.48,.035),vec(.419,.48,.035)],.019,'crank grip')
    # Dedicated short standpipe / isolation wheel on the quay, not another hall washbasin.
    c=vec(-.64,0,.14)
    lathe(sh,'steel',c,Y,[(0,.092),(.016,.095),(.025,.077)],'anchoring plinth flange')
    tube(sh,'steel',[c+Y*.022,c+Y*.49,c+vec(0,.56,-.015),c+vec(0,.575,-.054),c+vec(0,.575,-.165)],.026,'washdown standpipe',12)
    lathe(sh,'brass',c+vec(0,.575,-.168),Z,[(-.046,.029),(-.035,.033),(-.018,.035),(0,.026)],'threaded bib connector',12)
    tube(sh,'brass',[c+vec(0,.575,-.084),c+vec(0,.628,-.084)],.014,'valve stem')
    ring(sh,'crimson',c+vec(0,.641,-.084),Y,.052,.0062,'isolation handwheel',22,7)
    for a in circ(4):tube(sh,'crimson',[c+vec(0,.641,-.084),c+vec(.048*cos(a),.641,-.084+.048*sin(a))],.0046,'handwheel spoke',6)
    for a in circ(4):lathe(sh,'steel',c+vec(.069*cos(a),.022,.069*sin(a)),Y,[(0,.008),(.009,.008)],'flange stud',6)
    return sh
def discarded():
    sh=Shape('SpareFender')
    tire(sh,vec(0,.093,0),.302,.186,axis=Y,tag='spare')
    return sh
def kit():
    sh=Shape('BaitPail')
    lathe(sh,'vinyl',vec(0,0,0),Y,[(0,.119),(.011,.124),(.23,.153),(.248,.159),(.261,.158),(.265,.142),(.248,.140),(.024,.107)],'open tapered EVA bucket')
    lathe(sh,'bait',vec(0,0,0),Y,[(.024,.106),(.134,.124),(.139,.117)],'bait below rim; not a solid-colour lid',25)
    tube(sh,'steel',[vec(.154*cos(t),.224+.132*sin(t),.021*sin(t)) for t in np.linspace(0,pi,24)],.0042,'pivoted wire bail',7)
    tube(sh,'rubber',[vec(x,.353+(.006*(1-(x/.042)**2)),.021) for x in np.linspace(-.042,.042,5)],.0072,'pail grip')
    bag=Shape('PackedChair')
    path=[vec(-.44+.88*f,.064+.011*sin(pi*f),.012*sin(TAU*f)) for f in np.linspace(0,1,11)]
    tube(bag,'canvas',path,[.037+.035*(sin(pi*f)**.55) for f in np.linspace(0,1,11)],'soft zippered folding-chair bag',12)
    for a in [.14,.39,.63,.84]:
        center=path[round(a*10)]
        ring(bag,'cord',center,X,.037+.035*(sin(pi*a)**.55)+.0008,.0044,'compression welt',17,5)
    tube(bag,'cord',[vec(-.15,.141,-.004),vec(-.12,.185,-.012),vec(-.083,.201,-.015),vec(.087,.201,-.018),vec(.124,.177,-.012),vec(.14,.143,-.009)],.007,'worn carry loop',6)
    stain=Shape('BaitScatter')
    for i in range(15):
        a=i*2.39996;d=.043*np.sqrt(i);c=vec(cos(a)*d,0,sin(a)*d*.62)
        rad=.012+.007*(1+cos(5*i))
        lower=[c+vec(cos(t)*rad*(1+.16*sin(3*t+i)),.0005,sin(t)*rad*(.71+.12*cos(5*t+i))) for t in circ(9)]
        upper=[c+(v-c)*vec(.73,1,.73)+vec(0,.0013+.0012*(1+sin(2*t+i)),0) for v,t in zip(lower,circ(9))]
        bands(stain,'bait',[lower,upper],'low scattered groundbait')
    return [sh,bag,stain]
def bake(dest):
    shapes=[truck(),*(trap(i) for i in range(3)),*coolers(),washing(),discarded(),*kit()]
    g={'asset':{'version':'2.0','generator':'Solbaram Quay authoring 1.0'},'scene':0,'scenes':[{'nodes':list(range(len(shapes)))}],'nodes':[],'meshes':[],'materials':[],'accessors':[],'bufferViews':[],'buffers':[]}
    data=bytearray()
    mats={k:i for i,k in enumerate(palette)}
    for k,col in palette.items():
        rgba=[int(col[i:i+2],16)/255 for i in (0,2,4)]+[.34 if k=='glass' else 1.]
        g['materials'].append({'name':k,'pbrMetallicRoughness':{'baseColorFactor':rgba,'roughnessFactor':.20 if k=='glass' else .64,'metallicFactor':.5 if k in ['steel','brass'] else .03},'alphaMode':'BLEND' if k=='glass' else 'OPAQUE'})
    def save_array(a,typ,component,target):
        arr=np.ascontiguousarray(a);data.extend(b'\0'*(-len(data)%4));o=len(data);data.extend(arr.tobytes())
        vi=len(g['bufferViews']);g['bufferViews'].append({'buffer':0,'byteOffset':o,'byteLength':arr.nbytes,'target':target})
        ai=len(g['accessors']);acc={'bufferView':vi,'componentType':component,'count':len(arr),'type':typ}
        if typ=='VEC3':acc.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
        g['accessors'].append(acc);return ai
    report={}
    for i,sh in enumerate(shapes):
        pr=[]
        for mat,parts in sh.p.items():
            vs=[];ns=[];fs=[];oc=0
            for pos,nor,faces in parts:
                vs.append(pos);ns.append(nor);fs.append(faces+oc);oc+=len(pos)
            v=np.concatenate(vs); n=np.concatenate(ns); f=np.concatenate(fs).reshape(-1)
            ind=f.astype('<u2' if len(v)<=65535 else '<u4')
            pr.append({'attributes':{'POSITION':save_array(v,'VEC3',5126,34962),'NORMAL':save_array(n,'VEC3',5126,34962)},'indices':save_array(ind,'SCALAR',5123 if ind.itemsize==2 else 5125,34963),'material':mats[mat]})
        g['nodes'].append({'name':sh.name,'mesh':i});g['meshes'].append({'name':sh.name,'primitives':pr})
        report[sh.name]={'triangles':sum(p[1] for p in sh.parts),'closed_shells':len(sh.parts),'min_volume_m3':min(p[2] for p in sh.parts),'parts':dict(collections.Counter(p[0] for p in sh.parts))}
    data.extend(b'\0'*(-len(data)%4));g['buffers']=[{'byteLength':len(data)}]
    js=json.dumps(g,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    dest.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(js)+len(data))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(data),b'BIN\0')+data)
    return report
if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--out',required=True,type=Path);parser.add_argument('--manifest',type=Path);a=parser.parse_args()
    r=bake(a.out)
    if a.manifest:a.manifest.write_text(json.dumps(r,indent=2,sort_keys=True)+'\n')
    print({k:(v['triangles'],v['closed_shells']) for k,v in r.items()})
