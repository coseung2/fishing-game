#!/usr/bin/env python3
"""Original metric Solbaram working waterfront shell GLBs.
Blender X across, -Y toward sea, Z up. glTF/Godot front +Z, Y up.
Do not normalize or recenter: exact baseline shell/sign pivots.
Build: blender -b --factory-startup -P make_harbour_fishery.py -- --output <dir>
"""
import argparse, bpy, json, math, random, sys
from pathlib import Path
from mathutils import Vector
from dataclasses import dataclass
from math import sin,cos,pi,sqrt
PARSER=argparse.ArgumentParser()
PARSER.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[3]/'assets/photoreal/harbour_fishery')
PARSER.add_argument('--only',nargs='*',default=[])
OPTS=PARSER.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
OUT=OPTS.output; OUT.mkdir(parents=True,exist_ok=True)
V=Vector
NAMES=('wall','finish','metal','glass','lit')
W,R,J,G,L=range(5)
# Swatches are sRGB (expanded to linear for glTF COLOR_0).
PLASTER='d0c6af'; LIGHT='c4c1ac'; SOFFIT='8f8a72'; MORTAR='827d6f'; CONC='a09c8d'
CHALK='d4d3bf'; METAL='97a49d'; OXIDE='755b4d'; DARK='40433e'; SLATE='4c5152'
WOOD='826b50'; PAINT='768f85'; GLASS='74887f'; SOIL='514e3c'; ROOM='48473f'
def rgb(h):
    if not isinstance(h,str): return tuple(h)
    return tuple(.50*(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 if int(h[i:i+2],16)/255>.04045 else int(h[i:i+2],16)/255/12.92) for i in (0,2,4))
def shade(h,s):
    return tuple(max(0,min(1,v*s)) for v in rgb(h))
def tvec(p): return V((float(p[0]),float(p[1]),float(p[2])))
def normal(ps): return (tvec(ps[1])-tvec(ps[0])).cross(tvec(ps[2])-tvec(ps[0]))
@dataclass
class Opening:
    x:float; z:float; w:float; h:float; kind:str='window'; style:int=0
class Builder:
    def __init__(self,far,seed):
        self.v=[]; self.faces=[]; self.fi=[]; self.colors=[];self.far=far;self.rng=random.Random(seed)
    def face(self,pts,mat,color,n=None):
        p=[tuple(q) for q in pts]
        if len(p)<3: return
        # Drop repeated adjacent vertices; do not add triangles with zero area.
        q=[]
        for v in p:
            if not q or (tvec(v)-tvec(q[-1])).length_squared>1e-14:q.append(v)
        if len(q)>1 and (tvec(q[0])-tvec(q[-1])).length_squared<1e-14:q.pop()
        p=q
        if len(p)<3:return
        # Newell normal also works for polygons starting on a straight edge.
        a=V((0,0,0))
        for i,u in enumerate(p): a+=tvec(u).cross(tvec(p[(i+1)%len(p)]))
        if a.length_squared<1.e-14: return
        if n is not None and a.dot(tvec(n))<0:p.reverse()
        start=len(self.v);self.v+=p;self.faces.append(list(range(start,start+len(p))))
        self.fi.append(mat);self.colors.append(rgb(color))
    def prism(self,xy,z0,z1,mat,c,cap=True):
        # Counterclockwise polygon seen from above. Clip corners to form weathered edges.
        xy=list(xy)
        if sum(x*y2-y*x2 for (x,y),(x2,y2) in zip(xy,xy[1:]+xy[:1]))<0:xy.reverse()
        lo=[(x,y,z0) for x,y in xy]; hi=[(x,y,z1) for x,y in xy]
        if cap:self.face(lo,mat,c,(0,0,-1));self.face(hi,mat,c,(0,0,1))
        for i,(a,b) in enumerate(zip(xy,xy[1:]+xy[:1])):
            j=(i+1)%len(xy);self.face([lo[i],lo[j],hi[j],hi[i]],mat,c,(b[1]-a[1],a[0]-b[0],0))
    def slab(self,x0,y0,x1,y1,z0,z1,mat,c,b=0.0):
        if x1<=x0 or y1<=y0 or z1<=z0:return
        b=min(b,(x1-x0)*.22,(y1-y0)*.22)
        poly=[(x0+b,y0),(x1-b,y0),(x1,y0+b),(x1,y1-b),(x1-b,y1),(x0+b,y1),(x0,y1-b),(x0,y0+b)] if b>.0003 else [(x0,y0),(x1,y0),(x1,y1),(x0,y1)]
        self.prism(poly,z0,z1,mat,c)
    def rod(self,a,b,r,mat,c,sides=None,r2=None):
        a,b=tvec(a),tvec(b);v=b-a
        if v.length<.0001:return
        v.normalize();u=v.cross(V((0,0,1)) if abs(v.z)<.8 else V((0,1,0))).normalized();w=v.cross(u)
        sides=sides or (4 if self.far else 8);end=r if r2 is None else r2
        circ=[u*cos(i*2*pi/sides)+w*sin(i*2*pi/sides) for i in range(sides)]
        p=[a+x*r for x in circ];q=[b+x*end for x in circ]
        for i in range(sides):
            j=(i+1)%sides;self.face([p[i],p[j],q[j],q[i]],mat,c,circ[i]+circ[j])
        self.face(p,mat,c,-v);self.face(q,mat,c,v)
    def pipe(self,pts,r,c,mat=J,sides=7):
        # Joined mitred sweeps: no gaps at elbows and no overlapping capped rods.
        pts=[tvec(p) for p in pts];rings=[]
        axis=(pts[-1]-pts[0]).normalized()
        ref=V((1,0,0)) if abs(axis.x)<.8 else V((0,1,0))
        for i,p in enumerate(pts):
            before=(p-pts[i-1]).normalized() if i else (pts[1]-p).normalized()
            after=(pts[i+1]-p).normalized() if i+1<len(pts) else before
            tangent=(before+after).normalized()
            u=(ref-tangent*ref.dot(tangent)).normalized()
            if u.length<.5:u=tangent.cross(V((0,0,1))).normalized()
            v=tangent.cross(u)
            rings.append([p+r*(u*cos(2*pi*k/sides)+v*sin(2*pi*k/sides)) for k in range(sides)])
        for i in range(len(pts)-1):
            for k in range(sides):
                l=(k+1)%sides; self.face([rings[i][k],rings[i][l],rings[i+1][l],rings[i+1][k]],mat,c,rings[i][k]-pts[i]+rings[i][l]-pts[i])
        self.face(rings[0],mat,c,pts[0]-pts[1]);self.face(rings[-1],mat,c,pts[-1]-pts[-2])
    def lathe(self,cx,cy,profile,mat,c,sides):
        # profile=(radius,z). True silhouette rings for vessels, tile caps and vents.
        rings=[[(cx+r*cos(i*2*pi/sides),cy+r*sin(i*2*pi/sides),z) for i in range(sides)] for r,z in profile]
        for k in range(len(rings)-1):
            for i in range(sides):
                j=(i+1)%sides
                self.face([rings[k][i],rings[k][j],rings[k+1][j],rings[k+1][i]],mat,c)
        self.face(rings[0],mat,c,(0,0,-1));self.face(rings[-1],mat,c,(0,0,1))
    def rail(self,pts,h,spacing=1.05,c='85978e',r=.031):
        # actual welded handrail; continuous top rail and midrail, folded returns.
        pts=[tvec(p) for p in pts];up=V((0,0,1));n=4 if self.far else 7
        for i,(a,b) in enumerate(zip(pts,pts[1:])):
            self.rod(a+up*h,b+up*h,r*1.22,J,c,n)
            if not self.far:self.rod(a+up*h*.50,b+up*h*.50,r*.75,J,c,6)
            ct=max(1,math.ceil((b-a).length/spacing));ct=min(ct,2) if self.far else ct
            for j in range(ct):
                p=a.lerp(b,j/ct)
                self.rod(p,p+up*h,r,J,c,n)
            if i==len(pts)-2:self.rod(b,b+up*h,r,J,c,n)
    def export(self,name):
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(self.v,[],self.faces);mesh.update()
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        palette={m:i for i,m in enumerate(sorted(set(self.fi)))}
        for m in sorted(palette):mesh.materials.append(MATS[m])
        col=mesh.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='CORNER')
        uv=mesh.uv_layers.new(name='SurfaceMetres')
        for p,mi,c in zip(mesh.polygons,self.fi,self.colors):
            p.material_index=palette[mi]
            n=p.normal;axis=max(range(3),key=lambda k:abs(n[k]))
            for li in p.loop_indices:
                k=mesh.loops[li].vertex_index;q=mesh.vertices[k].co
                col.data[li].color=(*c[:3],c[3] if len(c)>3 else 1.0)
                uv.data[li].uv=(q[(axis+1)%3],q[(axis+2)%3])
        mesh.color_attributes.active_color=col
        # Mesh faces share vertices only when their normals, UVs and colors actually agree.
        bpy.ops.object.select_all(action='DESELECT');ob.select_set(True);bpy.context.view_layer.objects.active=ob
        dst=OUT/(name+'.glb')
        bpy.ops.export_scene.gltf(filepath=str(dst),export_format='GLB',use_selection=True,
            export_normals=True,export_texcoords=True,export_animations=False,export_yup=True,
            export_materials='EXPORT',export_cameras=False,export_lights=False,
            export_vertex_color='MATERIAL',export_image_format='AUTO',export_extras=False)
        mesh.calc_loop_triangles();tris=len(mesh.loop_triangles)
        zz=[v[2] for v in self.v]
        bpy.data.objects.remove(ob,do_unlink=True);bpy.data.meshes.remove(mesh)
        return {'triangles':tris,'height_m':round(max(zz)-min(zz),4),'surfaces':list(NAMES[i] for i in sorted(palette))}

def materials():
    ms=[]
    for name,rough,metal in zip(NAMES,[.88,.75,.54,.18,.55],[0,.08,.28,0,0]):
        m=bpy.data.materials.new(name=name);m.use_nodes=True
        b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Roughness'].default_value=rough
        b.inputs['Metallic'].default_value=metal
        node=m.node_tree.nodes.new('ShaderNodeVertexColor');node.layer_name='Tint'
        m.node_tree.links.new(node.outputs['Color'],b.inputs['Base Color'])
        if name=='glass':
            b.inputs['Alpha'].default_value=.40
            m.surface_render_method='DITHERED';m.use_transparency_overlap=False
        ms.append(m)
    return ms


# Pinned scene metrics from Godot RandomNumberGenerator seed=5 and seed=200.
HALL_W,HALL_D,HALL_H=18.4,7.2,2.91823267936707
COOP_W,COOP_D,COOP_H=9.55829334259033,7.51927042007446,2.76867246627808
PILOTI=3.5
WALL=.24; RECESS=.15
STONE='bab7aa'; CREAM='c8c5b9'; INNER='aaa89b'; BLUE='668caf'
BLUE2='4b6985'; SLATE='617478'; ZINC='919d9d'; MILD='788481'; DARK='434a46'
SIGN='e4e9e4'; SEAL='343b3b'; SHUTTER='8caaa4'; EDGE='88908a'
# All six-sided slabs and bent sheet profiles form mesh faces directly, not engine primitives.
class Side:
    def __init__(self,b,w,d,side):
        self.b=b;self.side=side;self.long=w if side%2==0 else d
        self.deep=(d if side%2==0 else w)*.5
        self.s=side; self.X=[(1,0,0),(0,1,0),(-1,0,0),(0,-1,0)][side]
        self.N=[(0,-1,0),(1,0,0),(0,1,0),(-1,0,0)][side]
    def p(self,u,z,v=0):
        return (self.X[0]*u+self.N[0]*(self.deep+v),self.X[1]*u+self.N[1]*(self.deep+v),z)
    def panel(self,x0,x1,z0,z1,v,mi,c):
        self.b.face([self.p(x0,z0,v),self.p(x1,z0,v),self.p(x1,z1,v),self.p(x0,z1,v)],mi,c,self.N)
    def box(self,x0,x1,z0,z1,v0,v1,mi,c,bevel=0):
        # Front/rear courses own full corner; side courses butt into their inward
        # faces so an exterior cap is never coplanar with a perpendicular wall.
        if self.side%2 and mi==W and abs(v0+WALL)<.00001 and abs(v1)<.00001:
            x0=max(x0,-self.long*.5+WALL);x1=min(x1,self.long*.5-WALL)
        if min(x1-x0,z1-z0,v1-v0)<.0001:return
        e=min(bevel,(x1-x0)*.22,(v1-v0)*.22)
        a=[(x0+e,v0),(x1-e,v0),(x1,v0+e),(x1,v1-e),(x1-e,v1),(x0+e,v1),(x0,v1-e),(x0,v0+e)] if e>.0002 else [(x0,v0),(x1,v0),(x1,v1),(x0,v1)]
        self.b.prism([self.p(x,0,v)[:2] for x,v in a],z0,z1,mi,c)
    def tube(self,points,r,c=ZINC,sides=8,mi=J):
        self.b.pipe([self.p(u,h,v) for u,h,v in points],r,c,mi,sides)
    def rod(self,a,c,r,col=ZINC,sides=8,mi=J):
        self.b.rod(self.p(*a),self.p(*c),r,mi,col,sides)
    def slope_sheet(self,x0,x1,h0,h1,v0,v1,c,mi=R):
        # Sloped edge and pressed lower return. No coplanar duplicate faces.
        b=self.b;th=.055
        top=[self.p(x0,h0,v0),self.p(x1,h0,v0),self.p(x1,h1,v1),self.p(x0,h1,v1)]
        lo=[(a,b_,z-th) for a,b_,z in top]
        b.face(top,mi,c,(0,0,1));b.face(lo,mi,shade(c,.76),(0,0,-1))
        for i,nn in enumerate([tuple(-n for n in self.N),self.X,self.N,tuple(-n for n in self.X)]):
            k=(i+1)%4;b.face([top[i],top[k],lo[k],lo[i]],mi,shade(c,.86),nn)
    def canopy(self,x0,x1,h,proj,col=BLUE2):
        self.slope_sheet(x0,x1,h+.08,h-.06,-.018,proj,col)
        self.box(x0,x1,h-.145,h-.05,proj-.055,proj+.024,R,shade(col,.80),.012)
        # Slim standing seams and small brackets, visible from quay but no massive slab.
        for k in range(1,max(2,int((x1-x0)/.53))):
            u=x0+k*(x1-x0)/max(2,int((x1-x0)/.53))
            self.rod((u,h+.104,.02),(u,h-.040,proj-.05),.012,col,6,R)
        for k in range(1,max(2,int((x1-x0)/1.32))+1):
            u=x0+(k-.5)*(x1-x0)/max(2,int((x1-x0)/1.32))
            self.rod((u,h-.34,.025),(u,h-.12,proj-.10),.023,MILD,6)
            self.box(u-.042,u+.042,h-.37,h-.25,-.016,.031,J,EDGE,.005)
    def sill(self,x0,x1,low):
        self.box(x0-.045,x1+.045,low-.058,low-.006,-.07,.09,R,'aaa99e',.012)
        # Dado drip nose: tiny underside shadow gap.
        self.box(x0-.030,x1+.030,max(0,low-.068),low-.056,.043,.09,J,EDGE,.002)

def louvre(s,x0,x1,z0,z1,v0=.008):
    s.box(x0-.04,x1+.04,z0-.035,z1+.035,v0,v0+.036,J,EDGE,.007)
    s.box(x0,x1,z0,z1,v0+.034,v0+.047,J,SEAL)
    for j in range(max(4,int((z1-z0)/.074))):
        a=z0+(j+.5)*(z1-z0)/max(4,int((z1-z0)/.074))
        # Folded slat projecting toward front at its lower edge.
        s.slope_sheet(x0+.018,x1-.018,a+.026,a-.005,v0+.050,v0+.099,ZINC,J)

def shutter(s,xa,xb,l,h,fraction):
    # Folded metal shutter only in right-hand sash; left original aperture and probe retained.
    bottom=h-(h-l)*fraction; v=-.063
    s.box(xa-.022,xb+.022,h-.085,h+.045,-.095,.015,J,SHUTTER,.015)
    for edge in [xa,xb]:
        s.box(edge-.016,edge+.016,bottom-.008,h-.08,-.09,v+.015,J,'667c79')
    n=max(4,round((h-bottom)/.065))
    for k in range(n):
        z=bottom+(h-bottom)*k/n;zz=bottom+(h-bottom)*(k+1)/n
        # Form visible pressed profile rather than painted lines.
        a=[(z,-.080),(z+.012,v+.016),(zz-.012,v+.016),(zz,-.080)]
        for (z1,v1),(z2,v2) in zip(a,a[1:]):
            s.b.face([s.p(xa,z1,v1),s.p(xb,z1,v1),s.p(xb,z2,v2),s.p(xa,z2,v2)],J,shade(SHUTTER,.82+.09*(k%4)/3),s.N)
    s.box(xa-.008,xb+.008,bottom-.035,bottom+.012,-.087,-.024,J,'758f88',.004)
    s.box((xa+xb)*.5-.06,(xa+xb)*.5+.06,bottom-.010,bottom+.012,-.020,.016,J,MILD,.006)

def opening(s,x,low,sill,head,wide,bay,style,mode='window'):
    # All baseline left-glass/backing/frame probes exactly retained, including the
    # ground-floor shop bays. Door occupies the other half in designated bays.
    l=low+sill; h=low+head; mid=(l+h)*.5; u0=x-wide*.5;u1=x+wide*.5
    left=x-bay*.5;right=x+bay*.5
    # True structural masonry on both sides of the aperture and complete sill/head.
    car=CREAM if low>3 else STONE
    if mode=='access':
        s.box(left,u0,low,h,-WALL,0,W,car)
        s.box(u1,right,low,h,-WALL,0,W,car)
        s.box(u0,x+.025,low,l,-WALL,0,W,car)
    else:
        s.box(left,right,low,l,-WALL,0,W,car)
        s.box(left,u0,l,h,-WALL,0,W,car)
        s.box(u1,right,l,h,-WALL,0,W,car)
    # Every frame member retains front depth 0.1375 and 95mm profile.
    c=ZINC if style%3 else 'a9ada6'
    door_l=low+.025 if mode=='access' else l
    for u,bot in [(u0+.027,l),(x,min(l,door_l)),(u1-.027,min(l,door_l))]:
        s.box(u-.027,u+.027,bot,h,-.2325,-.1375,J,c)
    s.box(u0+.054,u1-.054,h-.05,h,-.2325,-.1375,J,c)
    s.box(u0+.054,x-.027,l,l+.05,-.2325,-.1375,J,c)
    s.box(x+.027,u1-.054,door_l,door_l+.05,-.2325,-.1375,J,c)
    for k,(xa,xb,bot) in enumerate([(u0,x,l),(x,u1,door_l)]):
        sx=xa+.056 if k==0 else xa+.032;ex=xb-.032 if k==0 else xb-.056
        s.box(sx,ex,bot+.056,h-.056,-.156,-.144,G,'8d9fa0' if (style+k)%3==0 else '627e84')
        # Gaskets border glass but never the middle probes.
        for u in [sx+.005,ex-.005]:s.box(u-.006,u+.006,bot+.05,h-.05,-.147,-.128,J,SEAL)
        for zz in [bot+.050,h-.050]:s.box(sx,ex,zz-.006,zz+.006,-.147,-.128,J,SEAL)
        # Actual room behind glass, original 0.68m setback and style-controlled warm lighting.
        shade_='bbb8a6' if style%4==0 else ['666b63','949588','747a70'][style%3]
        s.box(sx-.01,ex+.01,bot+.065,h-.065,-.691,-.669,L if style%4==0 and k==0 else R,shade_)
    # Deep opening is legible from oblique angles; side jamb returns are true solids.
    s.sill(u0,u1,l)
    if mode=='access':
        s.box(x+.03,u1-.055,door_l,door_l+.06,-.145,-.085,R,'70837c')
        s.rod((x+.12,low+.91,-.105),(x+.12,low+1.18,-.09),.020,ZINC,8)
    elif mode=='shopdoor':
        s.rod((x+.11,low+.88,-.105),(x+.11,low+1.27,-.09),.022,ZINC,9)
        s.rod((x-.11,low+.88,-.105),(x-.11,low+1.27,-.09),.022,ZINC,9)
    elif mode=='shutter':
        shutter(s,x+.058,u1-.055,l,h,.78 if style%2==0 else .48)
    # A narrow blind in the right pane only, preserving the left ray and silhouette.
    elif style%3==0:
        for i in range(7):
            zz=h-.12-i*.095
            if zz>l+.08:s.box(x+.065,u1-.065,zz-.033,zz,-.40,-.35,R,'b5b3a0')
    return {'side':s.side,'x':x,'mid':mid,'deep':s.deep,'wide':wide,'height':h-l,'lit':style%4==0,'probe_x':x-wide*.25,'mode':mode}

def condenser(s,x,z,small=False):
    w=.76 if small else .86;h=.49;d=.31
    s.box(x-w*.5,x+w*.5,z,z+h,.04,.04+d,R,'9fa8a1',.026)
    s.box(x-w*.5-.055,x+w*.5+.055,z-.075,z-.015,.01,.42,J,'7c8984',.015)
    for u in [x-w*.34,x+w*.34]:
        s.rod((u,max(.02,z-.28),.025),(u,z-.075,.34),.022,ZINC,6)
    # Fan/guard: axial rings in façade plane and gridded fins; no decals/brand.
    a=x+.12;z1=z+.245;v=.36
    p=s.p(a,z1,v);rad=.158
    ctr=s.p(a,z1,v+.002)
    pts=[s.p(a+rad*cos(i*2*pi/16),z1+rad*sin(i*2*pi/16),v) for i in range(16)]
    s.b.face(pts,J,'3b4948',s.N)
    for i in range(16):
        q=i*2*pi/16
        s.rod((a+rad*cos(q),z1+rad*sin(q),v+.014),(a+rad*cos(q+.30),z1+rad*sin(q+.30),v+.014),.007,EDGE,5)
    for j in range(6):
        dx=-rad+.024+j*(2*rad-.048)/5;hh=sqrt(max(.001,rad*rad-dx*dx))
        s.rod((a+dx,z1-hh,v+.018),(a+dx,z1+hh,v+.018),.006,ZINC,5)
    for j in range(6):
        zz=z+.09+j*.061
        s.box(x-w*.45,x-.13,zz,zz+.018,.352,.374,J,SEAL,.002)
    s.tube([(x+w*.45,z+.13,.28),(x+w*.60,z+.13,.12),(x+w*.64,z+.35,.08),(x+w*.64,z+.88,.08),(x+w*.64,z+.88,-.10)],.021,'74847d',7)

def downpipe(s,x,zlow,zhi):
    s.tube([(x,zhi,.20),(x,zhi-.18,.20),(x,zhi-.31,.09),(x,zlow+.21,.09),(x,zlow+.07,.19)],.047,'85918d',10)
    for z in [zlow+.52,zlow+1.8,zhi-.54]:
        if z<zhi-.18:s.rod((x,z-.028,.09),(x,z+.028,.09),.056,EDGE,10)
    # Swaged drain end.
    s.rod((x,zlow+.07,.19),(x,zlow+.055,.24),.058,ZINC,10)
def parapet(b,w,d,tall,cooperative):
    h=.56
    for i in range(4):
        s=Side(b,w,d,i);q=s.long*.5
        s.box(-q,q,tall+.03,tall+.03+h,-.12,.04,W,STONE)
        s.box(-q-.028,q+.028,tall+h+.016,tall+h+.074,-.153,.073,R,'a6a79b',.012)
        # Low steel rail on top, interrupted in front of coop crest, so sign remains clear.
        runs=[(-q+.20,q-.20)] if i!=0 or not cooperative else [(-q+.20,-.99),(.99,q-.20)]
        for a,c in runs:
            if c-a<.4:continue
            coords=[s.p(a,tall+h+.08,-.032),s.p(c,tall+h+.08,-.032)]
            b.rail(coords,.36,1.3,'778781',.023)

def roof_services(b,w,d,tall,cooperative):
    h=tall+.03
    # Access cabin is on same footprint as baseline; actual window and door recesses.
    x=w*.27;y=d*.21;x0=x-.95;x1=x+.95;y0=y-.90;y1=y+.90
    cabin_h=1.40;ch=h+cabin_h
    b.slab(x0,y0,x0+.17,y1,h,ch,W,STONE,.012);b.slab(x1-.17,y0,x1,y1,h,ch,W,STONE,.012)
    b.slab(x0+.17,y1-.17,x1-.17,y1,h,ch,W,STONE,.012)
    b.slab(x0+.17,y0,x-.42,y0+.17,h,ch,W,STONE,.012);b.slab(x+.42,y0,x1-.17,y0+.17,h,ch,W,STONE,.012)
    b.slab(x-.42,y0,x+.42,y0+.17,h+1.22,ch,W,STONE,.012)
    b.slab(x-.40,y0+.072,x+.40,y0+.105,h+.045,h+1.22,J,'718a82',.014)
    b.rod((x+.26,y0+.035,h+.50),(x+.26,y0+.035,h+.69),.015,J,ZINC,8)
    b.slab(x-1.06,y-1.01,x+1.06,y+1.01,ch-.02,ch+.11,R,BLUE2,.035)
    # Ribbed water storage reservoir with domed cap, steel stand and overflow.
    tx=-w*.25;ty=d*.21
    for xx in (-.42,.42):
        for yy in (-.42,.42):
            b.slab(tx+xx-.035,ty+yy-.035,tx+xx+.035,ty+yy+.035,h,h+.38,J,MILD,.008)
    b.slab(tx-.56,ty-.56,tx+.56,ty+.56,h+.37,h+.43,J,MILD,.018)
    profile=[(.48,h+.43),(.56,h+.48)]
    for k in range(5):
        z=h+.50+k*.18;profile +=[(.57,z),(.61,z+.024),(.61,z+.052),(.57,z+.068)]
    profile +=[(.56,h+1.45),(.48,h+1.5),(.20,h+1.55)]
    b.lathe(tx,ty,profile,R,'76958a',20)
    b.lathe(tx,ty,[(.20,h+1.55),(.21,h+1.575),(.20,h+1.60)],J,'596e65',16)
    b.pipe([(tx+.56,ty,h+.70),(tx+.79,ty,h+.70),(tx+.79,ty,h+.10),(tx+.96,ty,h+.10)],.035,'9caaa3',J,9)
    # Low curved extractor cowls; layered rings and real visible louvre openings.
    for xx,yy,hh in [(-w*.05,-d*.19,.53),(-w*.04,d*.08,.69)]:
        b.lathe(xx,yy,[(.24,h),(.25,h+.07),(.18,h+.10),(.14,h+hh-.09),(.22,h+hh-.06),(.18,h+hh),(.06,h+hh+.026)],J,'8c9892',12)
    # Two low fan housings on pads, offset from the crest so nameplate remains uncluttered.
    for off in [(w*.31,.0),(-w*.21,-d*.15)]:
        xx,yy=off; ww=.67;dd=.40
        b.slab(xx-ww*.58,yy-dd*.59,xx+ww*.58,yy+dd*.59,h,h+.075,R,CONC,.018)
        b.slab(xx-ww*.5,yy-dd*.5,xx+ww*.5,yy+dd*.5,h+.075,h+.53,R,'a2aaa2',.035)
        for j in range(6):
            z=h+.18+j*.044
            b.slab(xx-ww*.37,yy-dd*.5-.013,xx+ww*.37,yy-dd*.5+.006,z,z+.013,J,SEAL,.002)
        b.pipe([(xx+ww*.5,yy,h+.23),(xx+ww*.5+.13,yy,h+.23),(xx+ww*.5+.13,yy,h+.09),(xx+ww*.5+.23,yy+.28,h+.09)],.024,MILD,J,7)
    mast=(w*.25,-d*.25,h+.04)
    # Rear mast not higher than baseline envelope.
    b.rod(mast,(mast[0],mast[1],mast[2]+1.66),.027,J,ZINC,8)
    b.rod((mast[0]-.36,mast[1],mast[2]+1.52),(mast[0]+.36,mast[1],mast[2]+1.52),.012,J,ZINC,7)

def sign_plate(b,w,d,cx,cy,cz,sw,sh):
    # cy is Godot local +Z (out), cz is local height; no words/logos baked.
    s=Side(b,w,d,0);v=cy-s.deep
    s.box(cx-sw*.5-.04,cx+sw*.5+.04,cz-sh*.5-.03,cz+sh*.5+.03,v-.17,v-.01,J,'768686',.016)
    s.box(cx-sw*.5,cx+sw*.5,cz-sh*.5,cz+sh*.5,v-.0325,v+.0325,R,SIGN,.003)
    for e in [-1,1]:
        xx=cx+e*sw*.36;s.box(xx-.06,xx+.06,cz-sh*.36,cz+sh*.36,v-.23,v-.11,J,MILD,.008)
        xx=cx+e*sw*.42;s.rod((xx,cz,v+.028),(xx,cz,v+.07),.022,ZINC,8)

def coop_crest(b,w,d,tall):
    # EXACT original backing/support positions, letter/emblem nodes remain procedural.
    s=Side(b,w,d,0);z=tall+1.42;v=-.30
    s.box(-.86,.86,z-.86,z+.86,v-.25,v+.05,R,SIGN,.025)
    for e in [-.87,.87]:
        s.box(e-.035,e+.035,z-.905,z+.905,v-.27,v+.09,J,BLUE2,.01)
        s.box(-.905,.905,z+e-.035,z+e+.035,v-.27,v+.09,J,BLUE2,.01)
    for x in [-.46,.46]:
        s.box(x-.03,x+.03,z-.62-.85,z-.62+.85,v-.08,v-.02,J,MILD,.008)
        s.rod((x,z-.75-.55,v-.5-.42),(x,z-.75+.55,v-.5+.42),.028,MILD,8)
    for rail in [-.42,.30]:s.box(-.55,.55,z+rail-.025,z+rail+.025,v-.075,v-.025,J,MILD,.008)

def shell_main(b,w,d,floors,h,base,kind):
    top=base+floors*h; tall=top+.18
    # Exact thin slabs; office ground floor suspended from 10 columns, not a filled base.
    for floor in range(floors+1):
        z=base+floor*h
        b.slab(-w*.5+.06,-d*.5+.06,w*.5-.06,d*.5-.06,z-.17 if floor else max(0,z-.17),z,R,INNER,.012)
    for i in range(4):
        s=Side(b,w,d,i);long=s.long;bay=long/max(2,int(long/(2.35 if kind else 2.65)+.5));bays=round(long/bay)
        for floor in range(floors):
            low=base+floor*h
            for k in range(bays):
                x=-long*.5+(k+.5)*bay;wide=min(bay-.40,2.25); sill=.82;head=h-.52
                if kind and floor==0 and i==0:sill=.06;head=h-.33
                if i%2==1 and k==0 and floor==0:
                    if not kind and i==1:
                        # Service-side access replaces the old blank wall segment, never a tested window.
                        doorw=.98;dh=2.10
                        for a,c in [(x-bay*.5,x-doorw*.5),(x+doorw*.5,x+bay*.5)]:s.box(a,c,low,low+h,-WALL,0,W,STONE)
                        s.box(x-doorw*.5,x+doorw*.5,low+dh,low+h,-WALL,0,W,CREAM)
                        s.box(x-doorw*.5,x-doorw*.5+.047,low,low+dh,-.24,-.14,J,ZINC)
                        s.box(x+doorw*.5-.047,x+doorw*.5,low,low+dh,-.24,-.14,J,ZINC)
                        s.box(x-doorw*.5,x+doorw*.5,low+dh-.05,low+dh,-.24,-.14,J,ZINC)
                        s.box(x-doorw*.5+.05,x+doorw*.5-.05,low+.018,low+dh-.048,-.22,-.18,R,'70847d',.009)
                        s.box(x-.25,x+.25,low+1.43,low+1.88,-.17,-.155,J,'425a56',.008)
                        s.rod((x+.32,low+.92,-.12),(x+.32,low+1.18,-.12),.018,ZINC,8)
                        continue
                    s.box(x-bay*.5,x+bay*.5,low,low+h,-WALL,0,W,STONE)
                    # Actual utility vent in solid service bay, above splash plinth.
                    if kind:
                        louvre(s,x-.34,x+.34,low+1.57,low+2.06)
                    continue
                style=i*19+floor*7+k*3+kind
                mode='window'
                if kind and floor==0 and i==0:
                    mode='shopdoor' if k==bays//2 else 'shutter'
                opening(s,x,low,sill,head,wide,bay,style,mode)
                # Exact wall lintel.
                s.box(x-bay*.5,x+bay*.5,low+head,low+h,-WALL,0,W,CREAM)
                if i in [1,3] and k==bays-1:
                    condenser(s,x,low+.14,kind==0)
            # Subdued glazed tile plinth, shadow gap and blue slab fascia. No crossing windows.
            z=low+.015;hh=.29 if floor>0 else .14
            s.box(-long*.5-.07,long*.5+.07,z-hh*.5 if low>0 else 0,z+hh*.5,-.04,.13,R,BLUE,.005)
        # Thick projecting eave / folded fascia, at the exact base roof extents.
        s.box(-long*.5-.19,long*.5+.19,tall-.15,tall-.045,.0,.255,R,'6d8593',.015)
        s.box(-long*.5-.21,long*.5+.21,tall-.045,tall+.015,.13,.26,R,BLUE2,.006)
        downpipe(s,-long*.5+.15,base+.04,tall+.04)
    b.slab(-w*.5-.26,-d*.5-.26,w*.5+.26,d*.5+.26,tall-.15,tall+.03,R,'657d8a',.020)
    parapet(b,w,d,tall,kind==1)
    roof_services(b,w,d,tall,kind==1)
    if kind:
        s=Side(b,w,d,0)
        # Above lettering plane. Side vents/shutters remain under sheltered band.
        s.canopy(-w*.5+.24,w*.5-.24,base+h+.29,.73,'658caa')
        sign_plate(b,w,d,0,d*.5+.12,base+h-.425,min(w*.75,6.4),.82)
        coop_crest(b,w,d,floors*h)
    else:
        s=Side(b,w,d,0)
        # Eaves supplement only outside the sign zone. Sign ray cone remains open.
        s.canopy(-w*.5+.20,-4.80,base+h-.22,.63,'678ca9')
        s.canopy(4.80,w*.5-.20,base+h-.22,.63,'678ca9')
        sign_plate(b,w,d,0,3.735,base+h-.425,9.2,.82)
        # Service-side wall canopy near stair entry, no interference with railing.
        ss=Side(b,w,d,1);ss.canopy(-3.08,-1.72,base+2.44,.49,'678ca9')
    return tall

def stairs(b):
    # West side visual stair, entirely outside the shell and existing piloti aisle.
    # Single 19 riser straight steel framed flight, a real landing at the access bay.
    # External detail only; no new colliders or gameplay navigation.
    x0=9.24;x1=10.38;y0=2.96;y1=-1.60;z0=.05;z1=3.50;n=19
    run=(y1-y0)/n;rise=(z1-z0)/n
    for i in range(n):
        a=y0+i*run;c=a+run;z=z0+(i+1)*rise
        b.slab(x0,a+run-.018,x1,a+.016,z-.065,z,R,'86938d',.018)
        # Nosing is raised folded strip; actual shadows between treads.
        b.slab(x0,c-.018,x1,c+.016,z-.042,z+.009,J,'687c76',.008)
    for x in [x0+.065,x1-.065]:
        # Continuous triangular steel stringers.
        b.face([(x,y0,.09),(x,y1,z1-.13),(x,y1,z1-.29),(x,y0,.01)],J,MILD,(1,0,0))
        b.rod((x,y0,.055),(x,y1,z1-.19),.045,J,'6e837b',6)
        b.rail([(x,y0,z0+.08),(x,y1,z1)],.96,1.05,'788b81',.032)
    # Landing bridges exactly to upper door (center side+X is Blender Y=0).
    b.slab(9.19,-3.20,10.43,-1.60,3.36,3.50,R,'9ba69b',.035)
    b.rail([(10.40,-1.60,3.50),(10.40,-3.17,3.50),(9.22,-3.17,3.50)],.98,1.04,'748b82',.030)
    for y in [-1.68,-3.05]:
        b.rod((10.3,y,.04),(10.3,y,3.34),.047,J,'748b81',8)
        b.rod((9.28,y,2.34),(10.3,y,3.34),.033,J,MILD,7)
    # Bottom footplates, kept on dock surface.
    for x in [x0+.065,x1-.065]:b.slab(x-.08,y0-.07,x+.08,y0+.07,0,.035,J,'78877e',.014)

def piloti(b):
    # Preserve ALL ten original column centers, original radii & heights.
    for x in [-8.4,-4.2,0,4.2,8.4]:
        for y in [-2.9,2.9]:
            b.lathe(x,y,[(.24,0),(.24,.09),(.24,3.40),(.30,3.50)],W,'9b9c90',16)
        # Original beam positions at y=3.29; each ties original column row.
        b.slab(x-.19,-3,x+.19,3,3.105,3.475,W,'9b9e92',.018)
        for yy in [-1.8,1.8]:
            b.slab(x-.075,yy-.64,x+.075,yy+.64,3.03,3.10,J,'89948f',.012)
            b.rod((x,yy-.53,3.006),(x,yy+.53,3.006),.022,L,'d2ddd5',10)
            for y in [yy-.48,yy+.48]:b.rod((x,y,3.06),(x,y,3.31),.009,J,'81928a',6)
    # Rear row only. Sign and all front column sightlines stay clear.
    b.rod((-8.3,2.68,3.15),(8.3,2.68,3.15),.044,J,ZINC,10)
    for x in [7.1,-6.2]:
        b.rod((x,2.68,.12),(x,2.68,3.15),.029,J,'98a59e',8)
        b.rod((x,2.68,1.07),(x,2.36,1.07),.023,J,'98a59e',8)
    # Original plan coordinates after converting from world-aligned workfloor to hall local.
    x,y=5.9,2.48
    for xx in [-.73,.73]:
        for yy in [-.30,.30]:
            b.slab(x+xx-.033,y+yy-.033,x+xx+.033,y+yy+.033,.02,.88,J,ZINC,.006)
    b.slab(x-.825,y-.37,x+.825,y+.37,.873,.928,J,'a7b5ad',.010)
    for d in [-.35,.35]:b.slab(x-.825,y+d-.018,x+.825,y+d+.018,.917,.987,J,'a7b5ad',.008)
    for d in [-.31,.31]:b.rod((x-.73,y+d,.38),(x+.73,y+d,.38),.021,J,MILD,8)
    x,y=-5.9,2.52
    b.slab(x-.80,y-.39,x+.80,y+.39,.02,.18,R,'527973',.035)
    for side in [-1,1]:
        yy=y+side*.36;b.slab(x-.80,yy-.032,x+.80,yy+.032,.18,.84,R,'527973',.008)
        xx=x+side*.767;b.slab(xx-.032,y-.327,xx+.032,y+.327,.18,.84,R,'527973',.008)
        b.slab(x-.81,yy-.046,x+.81,yy+.046,.812,.867,J,'a0aca5',.012)
        b.slab(xx-.045,y-.345,xx+.045,y+.345,.812,.867,J,'a0aca5',.010)
    # Open tank; water surface separate translucent material, inside below rim.
    b.face([(x-.725,y-.315,.71),(x+.725,y-.315,.71),(x+.725,y+.315,.71),(x-.725,y+.315,.71)],G,'435f5c',(0,0,1))
    b.pipe([(x+.55,y+.28,.92),(x+.55,y+.28,1.06),(x+.55,y+.58,1.06)],.022,ZINC,J,8)

def main():
    global MATS
    bpy.ops.wm.read_factory_settings(use_empty=True);MATS=materials()
    metrics={}
    for name in ('auction_hall','cooperative'):
        if OPTS.only and name not in OPTS.only:continue
        b=Builder(False,353)
        if name=='auction_hall':
            piloti(b);shell_main(b,HALL_W,HALL_D,1,HALL_H,PILOTI,0);stairs(b)
            dims={'wall_width_m':HALL_W,'wall_depth_m':HALL_D,'floors':1,'storey_m':HALL_H,'base_m':PILOTI}
        else:
            shell_main(b,COOP_W,COOP_D,2,COOP_H,0,1)
            dims={'wall_width_m':COOP_W,'wall_depth_m':COOP_D,'floors':2,'storey_m':COOP_H,'base_m':0}
        metrics[name]=dims|b.export(name)
        assert metrics[name]['triangles']<=25000 and len(metrics[name]['surfaces'])<=5,(name,metrics[name])
        print(name,metrics[name])
    (OUT/'asset_metrics.json').write_text(json.dumps(metrics,indent=2)+'\n',encoding='utf-8')
if __name__=='__main__':main()
