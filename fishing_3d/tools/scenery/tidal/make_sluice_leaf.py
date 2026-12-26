#!/usr/bin/env python3
"""Bake the TidalFlat vertical-lift leaf, in metres, without DCC/addon/runtime dependencies.
Three authored solid geometry tiers; X is across the opening, -Z faces the approach.
All rings closed. No external source meshes, vendor marks or texture bytes in the GLB.
"""
from __future__ import annotations
import argparse, array, hashlib, json, math, pathlib, struct, sys
from collections import Counter
P=pathlib.Path
TOP=1.10; Z=25.62; SHAFT=25.60; ROWS=(.215,.845,1.50,2.18)
GROUPS=('Paint','Metal','Rubber')
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def add(a,b): return tuple(x+y for x,y in zip(a,b))
def mul(a,t): return tuple(x*t for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def cr(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def un(a): return mul(a,1/math.sqrt(dot(a,a)))
def cross2(a,b,c): return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def ccw(p): return p if sum(q[0]*r[1]-r[0]*q[1] for q,r in zip(p,p[1:]+p[:1]))>0 else p[::-1]
def triangulate(p):
    ids=list(range(len(p))); out=[]
    while len(ids)>3:
        for j,b in enumerate(ids):
            a,c=ids[j-1],ids[(j+1)%len(ids)]
            if cross2(p[a],p[b],p[c])<=1.e-11: continue
            if any(min(cross2(p[a],p[b],p[d]),cross2(p[b],p[c],p[d]),cross2(p[c],p[a],p[d]))>=-1e-12 for d in ids if d not in (a,b,c)): continue
            out.append((a,b,c)); ids.pop(j); break
        else: raise ValueError(('bad cap',p,ids))
    return out+[tuple(ids)]
def clip_corners(p,bevel):
    if not bevel: return p
    ret=[]
    for i,b in enumerate(p):
        a,c=p[i-1],p[(i+1)%len(p)]
        L,R=sub(a,b),sub(c,b)
        d=min(bevel,math.sqrt(dot(L,L))*.27,math.sqrt(dot(R,R))*.27)
        ret.extend([add(b,mul(un(L),d)),add(b,mul(un(R),d))])
    return ret
class Part:
    def __init__(self): self.v=[]; self.n=[]; self.uv=[]; self.c=[]; self.ix=[]; self.cache={}; self.tag=''; self.count=Counter()
    def tri(self,a,b,c,paint,norm=None):
        face=un(cr(sub(b,a),sub(c,a))); pts=(a,b,c)
        ax=max(range(3),key=lambda k:abs(face[k]))
        for i,p in enumerate(pts):
            n=norm[i] if norm is not None else face
            # Meter-space UVs; orient each face consistently, no UV flattening on cut edges.
            if ax==0: uv=(p[2]*(1 if face[0]<0 else -1),p[1])
            elif ax==1: uv=(p[0],p[2]*(-1 if face[1]>0 else 1))
            else: uv=(p[0]*(1 if face[2]>0 else -1),p[1])
            key=tuple(round(t,7) for t in (*p,*n,*uv))+tuple(paint)
            if key not in self.cache:
                self.cache[key]=len(self.v); self.v.append(p); self.n.append(n); self.uv.append(uv); self.c.append(paint)
            self.ix.append(self.cache[key])
        self.count[self.tag]+=1
    def quad(self,a,b,c,d,paint):
        self.tri(a,b,c,paint); self.tri(a,c,d,paint)
# Cross-section coordinate u,v, extrusion travel t. In all frames cross(u,v)=travel.
BASIS={'x':((1,0,0),(0,1,0),(0,0,1)), 'y':((0,1,0),(0,0,1),(1,0,0)), 'z':((0,0,1),(1,0,0),(0,1,0))}
def extr(g,tag,axis,origin,section,begin,end,attr,bev=0):
    g.tag=tag; d,u,v=BASIS[axis]; sec=ccw(clip_corners(section,bev))
    def row(t): return [add(add(origin,mul(d,t)),add(mul(u,a),mul(v,b))) for a,b in sec]
    lo,hi=row(begin),row(end)
    for a,b,c in triangulate(sec): g.tri(lo[c],lo[b],lo[a],attr); g.tri(hi[a],hi[b],hi[c],attr)
    for a in range(len(sec)):
        b=(a+1)%len(sec);g.quad(lo[a],lo[b],hi[b],hi[a],attr)
def guide_liner(g,side,t):
    # The fixed outer web/rear flange never break. Only the inboard front lip
    # scallops back at each original roller (1.44 and 3.14m world Y); without
    # these inspection mouths a player would see a black strip, not hardware.
    g.tag='C guide with inspection scallops'; rings=[]
    schedule=[(.005,0.),(.205,0.),(.234,1.),(.452,1.),(.500,0.),
              (1.920,0.),(1.949,1.),(2.152,1.),(2.200,0.),(2.479,0.)]
    for h,opening in schedule:
        toe=-.139+.176*opening
        sec=[(-.174,toe),(-.174,.089),(.160,.089),(.160,-.139),(.135,-.139),(.135,.059),(-.150,.059),(-.150,toe)]
        sec=ccw(clip_corners([(z,side*x) for z,x in sec],.004 if t<2 else 0.))
        rings.append([(side*2.50+x,TOP+h,25.58+z) for z,x in sec])
    for lo,hi in zip(rings,rings[1:]):
        for j in range(len(lo)):
            k=(j+1)%len(lo);g.quad(lo[j],lo[k],hi[k],hi[j],GALV)
    for a,b,c in triangulate(sec):
        g.tri(rings[0][c],rings[0][b],rings[0][a],GALV)
        g.tri(rings[-1][a],rings[-1][b],rings[-1][c],GALV)
def rect(h,k): return [(-h,-k),(h,-k),(h,k),(-h,k)]
def lathe(g,tag,o,d,profile,seg,attr,smooth=True):
    g.tag=tag; d=un(d); u=un(cr((0,0,1) if abs(d[2])<.9 else (0,1,0),d)); v=cr(d,u)
    rr=[add(mul(u,math.cos(i*math.tau/seg)),mul(v,math.sin(i*math.tau/seg))) for i in range(seg)]
    grids=[[add(add(o,mul(d,t)),mul(q,r)) for q in rr] for t,r in profile]
    for j, (lo,hi) in enumerate(zip(grids,grids[1:])):
        dt=profile[j+1][0]-profile[j][0]; dr=profile[j+1][1]-profile[j][1]
        n=[un(sub(mul(q,dt),mul(d,dr))) for q in rr]
        for i in range(seg):
            k=(i+1)%seg
            g.tri(lo[i],lo[k],hi[k],attr,(n[i],n[k],n[k]) if smooth else None)
            g.tri(lo[i],hi[k],hi[i],attr,(n[i],n[k],n[i]) if smooth else None)
    for j in (0,-1):
        cent=add(o,mul(d,profile[j][0]))
        for i in range(seg):
            k=(i+1)%seg
            a,b=(k,i) if j==0 else (i,k)
            g.tri(cent,grids[j][a],grids[j][b],attr)
# BYTE metadata, not pre-lit colors: red=joint susceptibility, green=rub strip, blue=finish identity
PAINT=(8,0,0,255); RIB=(35,0,0,255); EDGE=(108,20,0,255); WELD=(235,0,0,255)
GALV=(85,55,70,255); BOLT=(42,60,145,255); TREAD=(10,226,225,255); EPDM=(0,0,0,255)
def bolt(g,o,r,tier):
    d=(0,0,-1)
    if tier==0:
        lathe(g,'washer',o,d,[(0,r*1.39),(.005,r*1.39),(.007,r*1.25)],9,GALV)
    a=.007 if tier==0 else 0
    lathe(g,'forged hex',add(o,mul(d,a)),d,[(0,r),(r*.69,r),(r*.88,r*.79)] if tier<2 else [(0,r),(r*.8,r)],6,BOLT,False)
def H(h,dep,ft,wt):
    # (vertical, depth), two flanges AND the intervening web on one closed profile.
    y=h/2; z=dep/2; w=wt/2
    return [(-y,-z),(y,-z),(y,-z+ft),(w,-z+ft),(w,z-ft),(y,z-ft),(y,z),(-y,z),(-y,z-ft),(-w,z-ft),(-w,-z+ft),(-y,-z+ft)]
def weld(g,x0,x1,y,front,variant,tier):
    # Deposit cap and two toes form a closed asymmetric fillet. The toes sit on the joint.
    g.tag='intermittent fillet'; profile=[(-.008,-.002),(-.004,-.008),(.002,-.010),(.008,-.002),(.000,.003)]
    profile=ccw(profile); n=(3 if variant%2==0 else 4) if tier==0 else 2
    rows=[]
    for i in range(n+1):
        t=i/n; x=x0+(x1-x0)*t
        env=.50 if i in (0,n) else (1+.12*math.sin(i*2.20+variant))
        rows.append([(x,y+yy*env,front+zz*env) for yy,zz in profile])
    for j,(l,h) in enumerate(zip(rows,rows[1:])):
        for i in range(len(profile)):
            k=(i+1)%len(profile);g.quad(l[i],l[k],h[k],h[i],WELD)
    for a,b,c in triangulate(profile):
        g.tri(rows[0][c],rows[0][b],rows[0][a],WELD);g.tri(rows[-1][a],rows[-1][b],rows[-1][c],WELD)
def make(t):
    p,m,g=[Part() for _ in range(3)]; bv=1 if t<2 else 0
    # 60 mm solid plate with folded/chamfered outline; exact envelope 5.50 x 2.36.
    extr(p,'rolled plate','z',(0,TOP+1.18,Z),rect(2.75,1.18),-.030,.030,PAINT,.020 if t<2 else .013)
    for j,y in enumerate(ROWS):
        d=.245 if j in (0,3) else .214; h=.157 if j in (0,3) else .133
        extr(p,'H section','x',(0,TOP+y,Z-.030-d*.50),H(h,d,.019,.019),-2.245,2.245,RIB,.0042*bv)
        if t<2:
            # Individual intermittent beads along both weld toes: no pretended broad noise band.
            for k in range(7):
                x=-2.025+.645*k+(.025 if j%2 else 0)
                for q in (1,-1):
                    weld(p,x,x+.175+.025*((j+k)%3),TOP+y+q*(h/2-.002),Z-.044,j*8+k,t)
    # Paired pressed-knee brackets connecting the webs to the skin. Open triangular bays.
    for sx in (-1,1):
        for j,y in enumerate(ROWS[:-1]):
            if t<2:
                yz=[(.00,-.031),(.315,-.031),(.309,-.086),(.047,-.203),(.006,-.205)]
                extr(p,'tapered knee','x',(sx*1.48,TOP+y,Z),yz,-.012,.012,RIB,.007 if t==0 else .003)
        # End stiles and their legible return flange, leaving the four H ends open.
        extr(p,'return stile','y',(sx*2.267,TOP,Z-.093),[(-.06,-.055),(.06,-.055),(.06,.055),(.039,.055),(.039,-.033),(-.06,-.033)],.048,2.319,EDGE,.003*bv)
        # P-seal with a genuine compressed bulb and retaining foot, on the observer side of the steel.
        # y extrusion uses (z,x); mirror points, not a negative-scale mesh.
        sec=[(-.118,-.042),(-.14,-.022),(-.138,.001),(-.114,.021),(-.094,.018),(-.073,-.002),(-.028,-.002),(-.028,-.039),(-.079,-.039)]
        extr(g,'side bulb seal','y',(sx*2.335,TOP,Z),[(a,sx*b) for a,b in sec],.035,2.320,EPDM,.003*bv)
        extr(m,'seal retainer','y',(sx*2.34,TOP,Z-.079),rect(.013,.041),.064,2.305,GALV,.004*bv)
        # Open channel lining in the original pier slot: interior spans z=25.446..25.714.
        # A visibly open section; no black texture used to fake the groove.
        guide_liner(m,sx,t)
        for j,y in enumerate((.18,.60,1.03,1.46,1.89,2.29)):
            if t==2 and j%2: continue
            bolt(m,(sx*2.433,TOP+y,25.405),.023,t)
            if t<2 and j not in (0,5):
                bolt(m,(sx*2.342,TOP+y+.050,Z-.094),.017,t)
        for y in (.34,2.04):
            # Axle centres kept at the original four world coordinates. Extended inboard hub
            # and two yoke ears reveal wheel depth below the lip even with the piers present.
            c=(sx*2.59,TOP+y,25.57); a=(sx,0,0); n=(20,12,8)[t]
            lathe(m,'guide roller',c,a,[(-.103,.094),(-.093,.112),(-.062,.112),(-.057,.105),(.040,.105),(.045,.114),(.062,.114),(.071,.098)] if t==0 else [(-.103,.094),(-.09,.112),(.060,.112),(.071,.098)],n,TREAD)
            lathe(m,'axle shoulder',c,a,[(-.218,.033),(-.206,.050),(-.169,.050),(-.160,.041),(.080,.041)] if t<2 else [(-.215,.043),(.080,.043)],n,BOLT)
            if t<2:
                sec=[(-.161,-.067),(-.117,-.089),(.04,-.077),(.088,-.046),(.091,.045),(.042,.077),(-.15,.071)]
                extr(m,'fork cheeks','x',(sx*2.59,TOP+y,25.57),sec,*sorted((sx*-.175,sx*-.146)),GALV,.005*bv)
    # Rather than a separate black line, the sill seal is a thick D profile anchored to the plate.
    sec=[(.010,.012),(.010,-.090),(.020,-.122),(.043,-.137),(.072,-.128),(.086,-.100),(.078,-.035),(.055,-.021),(.055,.012)]
    extr(g,'bottom bulb seal','x',(0,TOP,Z),sec,-2.69,2.69,EPDM,.003*bv)
    extr(m,'sill keeper','x',(0,TOP+.105,Z-.070),rect(.029,.014),-2.31,2.31,GALV,.004*bv)
    if t<2:
        for x in (-2.10,-1.50,-.90,-.30,.30,.90,1.50,2.10): bolt(m,(x,TOP+.105,Z-.085),.017,t)
    # Existing upper connection block at the same placement as before; original clevis/pin/screw retained untouched.
    extr(p,'clevis foot','z',(0,TOP+2.30,Z-.08),rect(.145,.090),-.10,.10,EDGE,.014*bv)
    return dict(zip(GROUPS,(p,m,g)))

def write_glb(path):
    chunks=bytearray(); views=[]; access=[]; meshes=[]; nodes=[]
    def buf(vals,code,kind,count,target,normalized=False,bounds=None):
        a=array.array(code,vals)
        if sys.byteorder!='little': a.byteswap()
        while len(chunks)%4: chunks.append(0)
        off=len(chunks); chunks.extend(a.tobytes()); views.append(dict(buffer=0,byteOffset=off,byteLength=len(a)*a.itemsize,target=target))
        acc=dict(bufferView=len(views)-1,componentType={'f':5126,'H':5123,'B':5121}[code],count=count,type=kind)
        if normalized: acc['normalized']=True
        if bounds: acc.update(min=bounds[0],max=bounds[1])
        access.append(acc);return len(access)-1
    totals={}; manifest={}
    for tier in range(3):
        groups=make(tier); manifest[str(tier)]={}; totals[tier]=0
        for role,g in groups.items():
            name=role+str(tier)
            bounds=[[f(c) for c in zip(*g.v)] for f in (min,max)]
            flat=lambda rows: (x for row in rows for x in row)
            p=buf(flat(g.v),'f','VEC3',len(g.v),34962,bounds=bounds)
            n=buf(flat(g.n),'f','VEC3',len(g.n),34962)
            uv=buf(flat(g.uv),'f','VEC2',len(g.uv),34962)
            color=buf(flat(g.c),'B','VEC4',len(g.c),34962,True)
            ix=buf(g.ix,'H','SCALAR',len(g.ix),34963)
            prim=dict(attributes=dict(POSITION=p,NORMAL=n,TEXCOORD_0=uv,COLOR_0=color),indices=ix,mode=4)
            meshes.append(dict(name=name,primitives=[prim]));nodes.append(dict(name=name,mesh=len(meshes)-1))
            manifest[str(tier)][role]={'triangles':len(g.ix)//3,'parts':dict(g.count),'bounds':bounds}
            totals[tier]+=len(g.ix)//3
    assert 0<totals[2]<totals[1]<totals[0]<=20000, totals
    while len(chunks)%4: chunks.append(0)
    model=dict(asset=dict(version='2.0',generator='Tidal sluice leaf/notched steel fabrication v34'),scene=0,scenes=[{'nodes':list(range(len(nodes)))}],nodes=nodes,meshes=meshes,accessors=access,bufferViews=views,buffers=[{'byteLength':len(chunks)}])
    js=json.dumps(model,separators=(',',':'),allow_nan=False).encode()
    js+=b' '*(-len(js)%4)
    b=struct.pack('<4sII',b'glTF',2,28+len(js)+len(chunks))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(chunks),b'BIN\0')+chunks
    path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(b)
    return {'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'counts':totals,'geometry':manifest}

if __name__=='__main__':
    args=argparse.ArgumentParser();args.add_argument('--output',type=P,default=P(__file__).resolve().parents[3]/'assets/photoreal/tidal_sluice/leaf.glb');args.add_argument('--manifest',type=P)
    opt=args.parse_args(); result=write_glb(opt.output)
    if opt.manifest: opt.manifest.write_text(json.dumps(result,indent=2)+'\n')
    print('TIDAL STEEL L0/L1/L2',result['counts'],result['bytes'],result['sha256'])

