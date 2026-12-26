#!/usr/bin/env python3
"""#758 / af2d0042. Original pinned Solbaram meshes, with replacement metric window profiles
and three new authored room types. No network, external items, brands or photos. Blender >=4.3.
Run from repository: blender -b --factory-startup -P <this file> -- --output <house_dir> --inserts <insert_dir>
GLB axes: Y up, +Z points outdoors for canonical inserts. Origin of insert: exterior sill centre.
"""
import argparse, bpy, json, math, random, sys
from pathlib import Path
from mathutils import Vector
from dataclasses import dataclass
from math import sin,cos,pi,sqrt
PARSER=argparse.ArgumentParser()
PARSER.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[4]/'assets/photoreal/harbour_village_windows')
PARSER.add_argument('--only',nargs='*',default=[])
PARSER.add_argument('--inserts',type=Path,required=True)
OPTS=PARSER.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
OUT=OPTS.output; OUT.mkdir(parents=True,exist_ok=True)
V=Vector
NAMES=('wall','roof','joinery','glass')
W,R,J,G=range(4)
# Swatches are sRGB (expanded to linear for glTF COLOR_0).
PLASTER='d0c6af'; LIGHT='c4c1ac'; SOFFIT='8f8a72'; MORTAR='827d6f'; CONC='a09c8d'
CHALK='d4d3bf'; METAL='97a49d'; OXIDE='755b4d'; DARK='40433e'; SLATE='4c5152'
WOOD='826b50'; PAINT='768f85'; GLASS='74887f'; SOIL='514e3c'; ROOM='48473f'
def rgb(h):
    if not isinstance(h,str): return tuple(h)
    return tuple(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 if int(h[i:i+2],16)/255>.04045 else int(h[i:i+2],16)/255/12.92 for i in (0,2,4))
def shade(h,s):
    return tuple(max(0,min(1,v*s)) for v in rgb(h))
def tvec(p): return V((float(p[0]),float(p[1]),float(p[2])))
def normal(ps): return (tvec(ps[1])-tvec(ps[0])).cross(tvec(ps[2])-tvec(ps[0]))
@dataclass
class Opening:
    x:float; z:float; w:float; h:float; kind:str='window'; style:int=0
class Builder:
    def __init__(self,far,seed):
        self.v=[]; self.faces=[]; self.fi=[]; self.colors=[];self.room_ids=[];self.windows=[];self.frame_id=-1;self.frame_marks=[];self.light_role=False;self.light_roles=[];self.frame_depth=.105;self.far=far;self.rng=random.Random(seed)
    def face(self,pts,mat,color,n=None,room_id=-1):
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
        self.fi.append(mat);self.colors.append(rgb(color));self.room_ids.append(room_id);self.frame_marks.append(self.frame_id);self.light_roles.append(self.light_role)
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
    def fit(self,width,depth,identity=False):
        xs,ys,zs=zip(*self.v);x0,x1=min(xs),max(xs);y0,y1=min(ys),max(ys);z0=min(zs)
        def fitp(p):
            if identity:return p
            x,y,z=p
            return ((x-(x0+x1)*.5)*width/(x1-x0),(y-(y0+y1)*.5)*depth/(y1-y0),z-z0)
        self.v=[fitp(v) for v in self.v]
        # Contract is in imported Godot/glTF coordinates, not Blender axes.
        def gp(p):
            x,y,z=fitp(p);return [x,z,-y]
        for rec in self.windows:
            for key in ('pane_centers','back_corners','aperture_corners','frame_probe','rim_probe'):
                rec[key]=[gp(p) for p in rec[key]]
            a=Vector(rec['frame_probe'][0]);c=Vector(rec['frame_probe'][1])
            rec['frame_depth_m']=(a-c).length
            back=Vector(rec['back_corners'][0]);p0=Vector(rec['pane_centers'][-1])
            # Axis-aligned normal after positive nonuniform scaling.
            nn=Vector(rec['normal_godot'])
            rec['min_center_room_depth_m']=min(abs((Vector(p)-back).dot(nn)) for p in rec['pane_centers'])

        # Place each front exactly ten centimetres behind the authored facade, independent
        # of the house generator's own roof-inclusive fitting factors. The runtime uses
        # four UV2 tags to compensate subsequent lot stretching along the facade normal.
        corrected=set()
        for rec in self.windows:
            n=V(rec['normal_godot']); rim=V(rec['rim_probe'][0]); front=V(rec['rim_probe'][1])
            shift=(rim-front).dot(n)-.10; rid=rec['id']
            # Godot XYZ -> Blender X,-Z,Y
            axis=V((n.x,-n.z,n.y))
            for row,mark_id in zip(self.faces,self.frame_marks):
                if mark_id==rid:
                    for vi in row:
                        assert vi not in corrected
                        corrected.add(vi)
                        self.v[vi]=tuple(V(self.v[vi])+axis*shift)
            for ff in (rec['frame_probe'],rec['pane_centers']):
                for i in range(len(ff)):ff[i]=list(V(ff[i])+n*shift)
            rec['rim_probe'][1]=list(V(rec['rim_probe'][1])+n*shift)
            rec['front_inset_m']=.10
            rec['min_center_room_depth_m']=min((V(p)-V(rec['back_corners'][0])).dot(n) for p in rec['pane_centers'])

    def export(self,name):
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(self.v,[],self.faces);mesh.update()
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        palette={m:i for i,m in enumerate(sorted(set(self.fi)))}
        for m in sorted(palette):mesh.materials.append(MATS[m])
        col=mesh.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='CORNER')
        uv=mesh.uv_layers.new(name='SurfaceMetres')
        marker=mesh.uv_layers.new(name='WindowRoomID')
        mesh.uv_layers.active_index=0
        for p,mi,c,rid,mark,emit in zip(mesh.polygons,self.fi,self.colors,self.room_ids,self.frame_marks,self.light_roles):
            p.material_index=palette[mi]
            n=p.normal;axis=max(range(3),key=lambda k:abs(n[k]))
            for li in p.loop_indices:
                k=mesh.loops[li].vertex_index;q=mesh.vertices[k].co
                col.data[li].color=(*c[:3],c[3] if len(c)>3 else 1.0)
                uv.data[li].uv=(32.,.5) if emit else (q[(axis+1)%3],q[(axis+2)%3])
                # UV2 metadata is not sampled as a texture. Only room-back
                # wall vertices are marked, so curtain/frame/returns stay dark.
                if mark>=0:
                    n=self.windows[mark]['normal_godot']
                    axiscode=.125 if n[0]>.5 else .375 if n[0]<-.5 else .625 if n[2]>.5 else .875
                    marker.data[li].uv=(axiscode,.1875)
                elif rid>=0:marker.data[li].uv=((rid+1)/256.0,.375)
                elif rid<=-2:marker.data[li].uv=((-rid-1)/256.0,.28125)
                else:marker.data[li].uv=(0.,0.)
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
        return {'triangles':tris,'height_m':round(max(zz)-min(zz),4),'surfaces':list(NAMES[i] for i in sorted(palette)),'window_count':len(self.windows),'windows':self.windows}

def materials():
    ms=[]
    for name,rough,metal in zip(NAMES,[.88,.73,.64,.18],[0,.09,.18,0]):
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

def authored_room(b,P,rid,o,x0,xa,l,h,recess,N,X):
    """In a real cut opening; u and t run across the aperture, d inward in metres.
    The bulb is one contiguous surface island. UV2 keeps the original back ID;
    secondary room IDs and an emitter sentinel identify physical receivers.
    No painted shadows, planar foliage, dynamic light, emission on the glass, or billboard."""
    kk=(o.style+rid)%3
    w=xa-x0; ht=h-l; D=1.025; far=b.far
    room=['a68f73','81958a','948a7c'][kk]
    X=V(X); N=V(N); U=V((0,0,1))
    def G(q):
        u,d,t=q
        return P(x0+u*w,l+t*ht,-d)
    def FF(qs,c,n=None,emit=False,back=False):
        b.light_role=bool(emit)
        nn=None if n is None else X*n[0]-N*n[1]+U*n[2]
        b.face([G(q) for q in qs],J,c,nn,rid if back else -2-rid)
        b.light_role=False
    def ring_board(u1,u2,d1,d2,t,thick,c,short=False):
        # Arrised timber ledge. Back is fixed to wall/shelf bracket; front lip projects.
        bevel=min(.018,(u2-u1)*.09); cham=min(.021,(d2-d1)*.14)
        footprint=[(u1,d1+cham),(u1+bevel,d1),(u2-bevel,d1),(u2,d1+cham),(u2,d2),(u1,d2)]
        if short:
            FF([(u1,d1,t),(u2,d1,t),(u2,d2,t),(u1,d2,t)],c,(0,0,1))
            FF([(u1,d1,t),(u2,d1,t),(u2,d1,t-thick),(u1,d1,t-thick)],shade(c,.72),(0,-1,0))
            FF([(u1,d1,t-thick),(u1,d1,t),(u1,d2,t),(u1,d2,t-thick)],shade(c,.87),(-1,0,0))
            return
        FF([(u,d,t) for u,d in footprint],shade(c,1.12),(0,0,1))
        FF([(u,d,t-thick) for u,d in footprint],shade(c,.67),(0,0,-1))
        for i,(u,d) in enumerate(footprint):
            v,e=footprint[(i+1)%len(footprint)]
            FF([(u,d,t-thick),(v,e,t-thick),(v,e,t),(u,d,t)],shade(c,.82+.16*(i%2)),(e-d,-(v-u),0))
    def lathe(u,d,profile,c,sides=8,emit=False,cap=True):
        rings=[]
        for rad,t in profile:
            rings.append([(u+rad/w*cos(2*pi*i/sides),d+rad*sin(2*pi*i/sides),t) for i in range(sides)])
        for k in range(len(rings)-1):
            for i in range(sides):
                j=(i+1)%sides
                FF([rings[k][i],rings[k][j],rings[k+1][j],rings[k+1][i]],shade(c,.93+.035*(k%3)),None,emit)
        if cap:
            FF(list(reversed(rings[0])),shade(c,.78),(0,0,-1),emit)
            FF(rings[-1],shade(c,1.05),(0,0,1),emit)
    def stick(a,c,rr,tint,sides=6):
        # Physical tapered stem/hanger, not an engine primitive.
        A=tvec(G(a));C=tvec(G(c));v=C-A
        e=v.normalized();s=e.cross(U if abs(e.z)<.8 else X).normalized();v=e.cross(s)
        aa=[];bb=[]
        for k in range(sides):
            offset=(s*cos(2*pi*k/sides)+v*sin(2*pi*k/sides))*rr
            aa.append(A+offset);bb.append(C+offset)
        for k in range(sides):
            j=(k+1)%sides;b.face([aa[k],aa[j],bb[j],bb[k]],J,tint,s*cos((k+.5)*2*pi/sides)+v*sin((k+.5)*2*pi/sides),-2-rid)
        b.face(aa,J,tint,-e,-2-rid);b.face(bb,J,tint,e,-2-rid)
    # Sealed room: walls not merely an opaque glowing quad. Back IDs alone are legacy markers.
    FF([(0,recess,0),(0,recess,1),(0,D,1),(0,D,0)],shade(room,.76),(1,0,0))
    FF([(1,recess,0),(1,recess,1),(1,D,1),(1,D,0)],shade(room,.65),(-1,0,0))
    FF([(0,recess,1),(1,recess,1),(1,D,1),(0,D,1)],shade(room,.76),(0,0,-1))
    FF([(0,recess,0),(1,recess,0),(1,D,0),(0,D,0)],shade(room,.52),(0,0,1))
    FF([(0,D,0),(1,D,0),(1,D,1),(0,D,1)],room,(0,-1,0),back=True)
    if kk==0:
        # Draped linen against one jamb, caught in a tie at 45% height.
        seg=3 if far else 9
        rows=[(.09,.27,.40),(.46,.11,.35),(.97,.34,.43)] if far else [(.075,.29,.38),(.24,.25,.41),(.46,.105,.35),(.73,.22,.40),(.966,.33,.43)]
        def cloth(i,j):
            t,spread,d=rows[j];s=i/seg
            wave=cos(2*pi*s*(2 if far else 3.15)+.44*t)
            hem=(.009*sin(s*4*pi)+.010*(1-cos(s*pi))) if j==0 else 0.
            return (.024+s*spread, d+.025*wave-.018*s*(1-s),t+hem)
        for j in range(len(rows)-1):
            for i in range(seg):
                FF([cloth(i,j),cloth(i+1,j),cloth(i+1,j+1),cloth(i,j+1)],shade('aaadb1',.84+.12*cos(2*pi*(i+.3)/seg*3)),(0,-1,0))
        # Oatmeal paper task lamp and dark teal turned foot on a timber sill-table.
        u=.70;d=.79
        ring_board(.51,.91,.67,.995,.273,.037,'62483a',far)
        if not far:
            for q in [.545,.855]:stick((q+.012,.717,.041),(q,.735,.24),.017,'6a5a4b',5)
            lathe(u,d,[(.063,.274),(.071,.286),(.05,.304),(.036,.365),(.017,.382)],'536a64',8)
            stick((u,d,.368),(u,d,.50),.012,'645746',6)
            # narrow seams at shade lip: no solid occluder covers diffuser.
            lathe(u,d,[(.114,.485),(.118,.496),(.071,.631),(.062,.637)],'b2a38c',8,False,False)
            lathe(u,d,[(.043,.481),(.115,.488),(.108,.497)],'fff0d2',8,True)
            stick((.04,.432,.976),(.392,.432,.976),.012,'817665',6)
        else:
            lathe(u,d,[(.085,.445),(.116,.486),(.060,.635)],'e6c8a2',4,True)
    elif kk==1:
        # Open crock shelf, ceramic jars with necks & rims; lamp is high right rather than a sheet.
        ring_board(.055,.72,.705,.997,.38,.037,'927456',far)
        if not far:
            ring_board(.073,.63,.80,.994,.71,.030,'846b53')
            for q in [.108,.65]:stick((q,.968,.242),(q,.739,.348),.014,'555846',5)
            lathe(.225,.85,[(.056,.382),(.081,.414),(.085,.469),(.048,.51),(.046,.539),(.052,.546),(.043,.551)],'758777',8)
            lathe(.465,.837,[(.055,.382),(.069,.395),(.073,.465),(.061,.473)],'a69b84',8)
            lathe(.32,.902,[(.041,.711),(.057,.727),(.054,.775),(.044,.781)],'5e6d6f',7)
            stick((.77,.995,.786),(.77,.796,.765),.015,'5f655b',6)
            lathe(.77,.797,[(.031,.681),(.097,.72),(.101,.758),(.067,.787)],'ece4cd',9,True)
            lathe(.77,.797,[(.071,.778),(.076,.788),(.048,.809)],'72796d',8)
        else:
            lathe(.28,.856,[(.048,.385),(.078,.449),(.050,.515)],'758777',4)
            lathe(.77,.797,[(.048,.685),(.099,.745),(.058,.797)],'ece4cd',4,True)
    else:
        # Lifted reed blind with uneven lower edge, suspended conical pendant and shallow bench/books.
        stretches=2 if far else 7
        for i in range(stretches):
            u=.035+.91*i/stretches;v=.035+.91*(i+1)/stretches
            hi=lambda x:.858+.012*cos(x*5.8)+.013*x
            FF([(u,.335,hi(u)),(v,.335,hi(v)),(v,.352,.975),(u,.352,.975)],shade('8f876c',.88+.12*(i%2)),(0,-1,0))
        u=.32;d=.795
        if not far:
            stick((.042,.348,.958),(.932,.348,.958),.020,'746754',7)
            stick((.917,.35,.87),(.923,.35,.62),.0035,'706c59',5)
            stick((u,d,.99),(u,d,.74),.0065,'4e5350',6)
            lathe(u,d,[(.148,.602),(.151,.612),(.121,.651),(.068,.7),(.043,.726),(.017,.741)],'61756a',9,False,False)
            lathe(u,d,[(.038,.584),(.11,.589),(.142,.606)],'fff1cf',9,True)
            ring_board(.49,.965,.69,.994,.29,.044,'6c6057')
            for j in range(3):
                ring_board(.58+.026*j,.78+.015*j,.757+.01*j,.94,.324+j*.031,.027,['637971','a48c64','605f64'][j])
        else:
            # Tapered hanging body with a physical underside and solid shallow ledge.
            lathe(u,d,[(.097,.594),(.147,.613),(.032,.729)],'e3cdae',4,True)
            ring_board(.49,.94,.71,.992,.29,.046,'6c6057',True)
    return kk


def face_wall(b,a,end,z0,z1,op,color):
    """A single external wall actually pierced at each window or door.
    In CCW footprint order, the local outward normal is (dy,-dx,0).
    """
    ax,ay=a; dx=end[0]-ax;dy=end[1]-ay;length=math.hypot(dx,dy)
    ux,uy=dx/length,dy/length;nx,ny=uy,-ux
    def P(u,z,v=0):return (ax+ux*u+nx*v,ay+uy*u+ny*v,z)
    X=(ux,uy,0);N=(nx,ny,0);U=(0,0,1)
    def panel(x0,xa,l,h,v,c,mi):
        b.face([P(x0,l,v),P(xa,l,v),P(xa,h,v),P(x0,h,v)],mi,c,N)
    def bar(x0,xa,l,h,v0,v1,c,mi=J):
        if xa-x0<.0001 or h-l<.0001:return
        panel(x0,xa,l,h,v1,c,mi)
        if b.far:return
        b.face([P(x0,l,v0),P(x0,l,v1),P(x0,h,v1),P(x0,h,v0)],mi,c,(-ux,-uy,0))
        b.face([P(xa,l,v0),P(xa,l,v1),P(xa,h,v1),P(xa,h,v0)],mi,c,X)
        b.face([P(x0,h,v0),P(xa,h,v0),P(xa,h,v1),P(x0,h,v1)],mi,c,U)
        b.face([P(x0,l,v0),P(xa,l,v0),P(xa,l,v1),P(x0,l,v1)],mi,c,(0,0,-1))
    # Rows of masonry faces, holes only in the proper rows. No coplanar overlays.
    cuts=set([z0,z1])
    for o in op:cuts.update((o.z,o.z+o.h))
    levels=sorted(cuts)
    for l,h in zip(levels,levels[1:]):
        if h<=l+.0001:continue
        active=sorted([(o.x-o.w/2,o.x+o.w/2) for o in op if o.z-.0001<=(l+h)*.5<=o.z+o.h+.0001])
        cursor=0
        for xl,xr in active+[(length,length)]:
            if xl>cursor+.0001:panel(cursor,xl,l,h,0,color,W)
            cursor=max(cursor,xr)
    for o in op:
        x0=o.x-o.w/2;xa=o.x+o.w/2;l=o.z;h=o.z+o.h;recess=.145 if o.kind=='window' else .18
        # Recess side returns face the opening. Sill slopes out and casts a shadow.
        b.face([P(x0,l),P(x0,h),P(x0,h,-recess),P(x0,l,-recess)],W,shade(color,.83),X)
        b.face([P(xa,l),P(xa,h),P(xa,h,-recess),P(xa,l,-recess)],W,shade(color,.83),(-ux,-uy,0))
        b.face([P(x0,h),P(xa,h),P(xa,h,-recess),P(x0,h,-recess)],J,SOFFIT,(0,0,-1))
        b.face([P(x0,l),P(xa,l),P(xa,l,-recess),P(x0,l,-recess)],J,MORTAR,U)
        if o.kind=='door':
            panel(x0+.008,xa-.008,l,h,-recess,DARK,J)
            panel(x0+.045,xa-.045,l+.035,h-.045,-recess+.009,['829689','927e63','8a958f'][o.style%3],J)
            if not b.far:
                bar(x0+.075,xa-.075,h-.56,h-.13,-recess+.013,-recess+.025,ROOM)
                for jj in range(2):bar(x0+.08,xa-.08,l+.5+jj*.28,l+.515+jj*.28,-recess+.011,-recess+.022,shade(METAL,.84))
                b.rod(P(xa-.14,l+.9,-recess+.03),P(xa-.14,l+1.15,-recess+.06),.019,J,METAL,6)
            continue
        # Exact existing wall aperture and outer frame plane remain; the
        # previous 30 cm rear quad and paper-thin profiles are replaced,
        # never superimposed. Room cell has four opaque returns and a real
        # closed back >=60cm behind the GLASS after the known lot scaling.
        rid=len(b.windows)
        rv=-1.025
        back=[P(x0,l,rv),P(xa,l,rv),P(xa,h,rv),P(x0,h,rv)]
        style758=authored_room(b,P,rid,o,x0,xa,l,h,recess,N,X)
        b.frame_id=rid
        fv=-recess+.025; bv=fv-b.frame_depth
        frame=['a6a99d','8f9c96','796d59','b5b1a0'][o.style%4]
        # Rectangular closed window-frame section in both LODs. Four front
        # and four back connected quads with the inner/outer depth surfaces;
        # no fake opaque border painted into the glass.
        outer=[(x0,l),(xa,l),(xa,h),(x0,h)]
        inner=[(x0+.045,l+.048),(xa-.045,l+.048),(xa-.045,h-.047),(x0+.045,h-.047)]
        for k in range(4):
            m=(k+1)%4;ox,oz=outer[k];ox2,oz2=outer[m];ix,iz=inner[k];ix2,iz2=inner[m]
            b.face([P(ox,oz,fv),P(ox2,oz2,fv),P(ix2,iz2,fv),P(ix,iz,fv)],J,frame,N)
            b.face([P(ox,oz,bv),P(ix,iz,bv),P(ix2,iz2,bv),P(ox2,oz2,bv)],J,shade(frame,.82),(-nx,-ny,0))
            # On the inner profile orient the visible face toward the glass.
            nn=(0,0,1) if k==0 else (-ux,-uy,0) if k==1 else (0,0,-1) if k==2 else X
            b.face([P(ix,iz,fv),P(ix2,iz2,fv),P(ix2,iz2,bv),P(ix,iz,bv)],J,shade(frame,.91),nn)
            if not b.far:b.face([P(ox,oz,fv),P(ox2,oz2,fv),P(ox2,oz2,bv),P(ox,oz,bv)],J,shade(frame,.82),tuple(-q for q in nn))
        if not b.far:
            # Exactly original exterior sill, unchanged by new inner profile.
            b.frame_id=-1
            bar(x0-.052,xa+.052,l-.045,l,-.01,.102,CONC)
            b.frame_id=rid
        def closed_bar(u0,u1,z0,z1,v0,v1,c,mi):
            aa=[P(u0,z0,v1),P(u1,z0,v1),P(u1,z1,v1),P(u0,z1,v1)]
            bb=[P(u0,z0,v0),P(u1,z0,v0),P(u1,z1,v0),P(u0,z1,v0)]
            b.face(aa,mi,c,N);b.face(bb,mi,c,(-nx,-ny,0))
            norms=[(0,0,-1),X,U,(-ux,-uy,0)]
            for k in range(4):
                if b.far and mi==J and k in (0,2):continue # mortised ends fully inside perimeter profile
                m=(k+1)%4;b.face([aa[k],aa[m],bb[m],bb[k]],mi,c,norms[k])
        div=3 if o.w>2.3 else 2 if o.w>1.0 else 1
        xbase=x0+.045;ww=(o.w-.09)/div
        pane_centers=[]
        for i in range(div):
            s=xbase+i*ww;v=-recess-.006-.015*(i%2)
            # Tiny glass thickness in near, one actual transparent surface
            # in far with same recess & centroid; no opaque glass backing.
            col=shade(GLASS,.88+.09*((o.style+i)%3))
            if b.far:panel(s+.003,s+ww-.003,l+.048,h-.047,v,col,G)
            else:closed_bar(s+.003,s+ww-.003,l+.048,h-.047,v-.008,v,col,G)
            pane_centers.append(P(s+ww*.5,(l+.048+h-.047)*.5,v))
            if i:closed_bar(s-.022,s+.022,l+.048,h-.047,bv-.009,fv-.009,frame,J)
        if o.style%5==0 and not b.far:
            # Old upper transom silhouette retained, actual 8–15cm depth.
            closed_bar(x0+.045,xa-.045,h-.32,h-.29,bv,fv,frame,J)
        b.frame_id=-1
        b.windows.append({
            'id':rid,'style':o.style, 'room_type':('linen_tasklamp','pantry_sconce','reed_pendant')[style758],'normal_godot':[nx,0.,-ny],
            'pane_centers':pane_centers,'back_corners':back,
            'aperture_corners':[P(x0,l,0),P(xa,l,0),P(xa,h,0),P(x0,h,0)],
            'frame_probe':[P(x0+.023,(l+h)*.5,fv),P(x0+.023,(l+h)*.5,bv)],
            'rim_probe':[P(x0+.023,(l+h)*.5,0),P(x0+.023,(l+h)*.5,fv)],
        })
def shell(b,x0,y0,x1,y1,z0,z1,ops,color):
    corners=[(x0,y0),(x1,y0),(x1,y1),(x0,y1)]
    for i,a in enumerate(corners):
        face_wall(b,a,corners[(i+1)%4],z0,z1,ops[i] if i<len(ops) else [],color)
    # Roof and structural slab tops are authored independently. Do not stack a
    # coplanar face under an open first-floor balcony.

def frontwindows(spec,z):
    return [Opening(x,z+s,w,h,k,st) for x,s,w,h,k,st in spec]
def win(x,z,w=1.3,h=1.13,style=0): return Opening(x,z,w,h,'window',style)
def door(x,z,style=0):return Opening(x,z,1.0,2.08,'door',style)

def hipped(b,x0,y0,x1,y1,eave,rise,roof_col='505a5a'):
    # Four swept roof pitches, not bevelled boxes. Ridge is shortened to form hip ends.
    # Height curves up from the eave, and the end of the eave lifts slightly.
    z=eave;cx=(x0+x1)/2;cy=(y0+y1)/2;hip=min((y1-y0)*.43,(x1-x0)*.28)
    corners=[V((x0,y0,z)),V((x1,y0,z)),V((x1,y1,z)),V((x0,y1,z))]
    left=V((x0+hip,cy,z+rise));right=V((x1-hip,cy,z+rise))
    top=[(left,right),(right,right),(right,left),(left,left)]
    for side in range(4):
        a,c=corners[side],corners[(side+1)%4];d,e=top[side]
        def pt(s,t):
            a0=a.lerp(c,s);a1=d.lerp(e,s)
            q=(d.copy() if t==1 and side%2 else (a1.copy() if t==1 else a0.lerp(a1,t)));q.z=z+rise*(.73*t+.27*t*t)+.16*(abs(2*s-1)**3)*(1-t)**2;return q
        ns=3 if b.far else max(5,round((c-a).length/.46));nt=2 if b.far else 8
        for i in range(ns):
            s=i/ns;s2=(i+1)/ns
            p,p2=pt(s,0),pt(s2,0);down=V((0,0,-.16))
            outward=(p+p2)/2-V((cx,cy,z));outward.z=0
            b.face([p,p2,p2+down,p+down],R,shade(roof_col,.81),outward)
            b.face([p+down,p2+down,V((cx,cy,z-.19))],J,WOOD,(0,0,-1))
            for k in range(nt):
                t,t2=k/nt,(k+1)/nt
                b.face([pt(s,t),pt(s2,t),pt(s2,t2),pt(s,t2)],R,shade(roof_col,.86+.05*((k+2*i)%5)),(0,0,1))
        if not b.far:
            # Half-barrel cover tiles follow the curved pitch, terminating in solid circular ends.
            rows=max(7,int((c-a).length/.27));across=(c-a).normalized();up=V((0,0,1))
            for i in range(rows):
                s=(i+.5)/rows;ends=[];bands=6
                for k in range(bands+1):
                    t=k/bands
                    rad=(.063 if side%2==0 else .058)*(1-.62*t if side%2 else 1-.18*t)
                    q=pt(s,t)+up*.012
                    ends.append([q+across*(rad*cos(j*pi/4))+up*(rad*sin(j*pi/4)) for j in range(5)])
                color=shade(roof_col,.84+.08*(i%4))
                for band_no,(r1,r2) in enumerate(zip(ends,ends[1:])):
                    # Successive fired half-rounds lap one another. The narrow proud
                    # lip makes transverse clay courses legible instead of a tin flute.
                    tint=shade(color,.86+.055*((i+3*band_no)%5))
                    if 0<band_no<bands and band_no%2==1:
                        ctr=pt(s,band_no/bands)+up*.012
                        lip=[a+(a-ctr)*.23+up*.004 for a in r1]
                        back=[a.lerp(c,.085) for a,c in zip(r1,r2)]
                        for v in range(4):
                            b.face([r1[v],lip[v],lip[v+1],r1[v+1]],R,shade(tint,.77),(0,0,1))
                            b.face([lip[v],back[v],back[v+1],lip[v+1]],R,shade(tint,1.14),(0,0,1))
                    for j in range(4):
                        b.face([r1[j],r2[j],r2[j+1],r1[j+1]],R,tint,(0,0,1))
                b.face(ends[0],R,shade(roof_col,.75),outward)
            # Round timber rafter ends visible under the front and back eaves.
            if side%2==0:
                for j in range(max(1,int((c-a).length/.45))):
                    s=(j+.5)/int((c-a).length/.45);p=pt(s,0)+V((0,0,-.16))
                    q=pt(s,.2)+V((0,0,-.22));b.rod(p,q,.048,J,WOOD,6)
    # Built-up ridge and hip caps are rounded sweeps, with no branded finials.
    for i,q in enumerate(corners):
        r=(left,right,right,left)[i];start=q+V((0,0,.16));end=r+V((0,0,.045))
        mid=start.lerp(end,.45);mid.z-=rise*.074
        b.pipe([start,mid,end],.075 if b.far else .10,shade(roof_col,1.12),R,5 if b.far else 9)
    b.rod(left+V((-.11,0,.052)),right+V((.11,0,.052)),.13,R,shade(roof_col,1.16),6 if b.far else 10)
def corrugated(b,x0,y0,x1,y1,zfront,zback,color,socket=False):
    # Single continuously folded metal sheet, including a dark return under its snapped edge.
    nx=4 if b.far else max(8,int((x1-x0)/.145)*4)
    hem=.075 if not socket else .049
    def at(i,y):
        k=(y-y0)/(y1-y0)
        return V((x0+(x1-x0)*i/nx,y,zfront+(zback-zfront)*k+(0 if b.far else [0,.022,.031,.006][i%4])))
    for i in range(nx):
        a,c,d,e=at(i,y0),at(i+1,y0),at(i+1,y1),at(i,y1)
        b.face([a,c,d,e],R,shade(color,.93+.045*((i//4)%4)),(0,0,1))
        b.face([a,c,c-V((0,0,hem)),a-V((0,0,hem))],R,shade(color,.65),(0,-1,0))
        b.face([e,d,d-V((0,0,hem)),e-V((0,0,hem))],R,shade(color,.72),(0,1,0))
    b.face([at(0,y0),at(0,y1),at(0,y1)-V((0,0,hem)),at(0,y0)-V((0,0,hem))],R,color,(-1,0,0))
    b.face([at(nx,y0),at(nx,y1),at(nx,y1)-V((0,0,hem)),at(nx,y0)-V((0,0,hem))],R,color,(1,0,0))
    b.face([at(0,y0)-V((0,0,hem)),at(nx,y0)-V((0,0,hem)),at(nx,y1)-V((0,0,hem)),at(0,y1)-V((0,0,hem))],R,shade(color,.62),(0,0,-1))
def mono_fill(b,x0,y0,x1,y1,base,zfront,zback,color):
    # Closed triangular infills beneath a lean-to roof; no light leak at the high end.
    b.face([(x0,y0,base),(x1,y0,base),(x1,y0,zfront),(x0,y0,zfront)],W,color,(0,-1,0))
    b.face([(x0,y1,base),(x1,y1,base),(x1,y1,zback),(x0,y1,zback)],W,color,(0,1,0))
    for x,sgn in [(x0,-1),(x1,1)]:
        b.face([(x,y0,base),(x,y1,base),(x,y1,zback),(x,y0,zfront)],W,color,(sgn,0,0))
def gable_end(b,x,y0,ym,y1,base,zpeak,color,side):
    b.face([(x,y0,base-.005),(x,y1,base-.005),(x,ym,zpeak)],W,color,(side,0,0))
def chimney(b,x,y,z0,h,c):
    b.slab(x-.20,y-.235,x+.20,y+.235,z0,z0+h,J,c,.025)
    b.slab(x-.245,y-.278,x+.245,y+.278,z0+h-.08,z0+h+.035,R,'746c5f',.02)
    if b.far:return
    b.lathe(x,y,[(.102,z0+h+.03),(.12,z0+h+.07),(.10,z0+h+.19)],R,DARK,9)
def ridge_pipes(b,x,y,z0,h):
    # Low ventilation stack, rain hood lip and a collar around the shaft.
    rings=[(.145,z0),(.157,z0+.07),(.095,z0+.095),(.092,z0+h-.09),(.17,z0+h-.065),(.11,z0+h),(.04,z0+h+.025)]
    b.lathe(x,y,rings,R,'7e8681',7 if b.far else 12)
def gutter(b,x0,x1,y,z,col,side=-1):
    if b.far:return
    # C-shaped edge trough; gutter is not plugged at the mouth.
    xs=[x0,x1];r=.079
    ring=[(y+r*cos(a*pi/5),z-r*sin(a*pi/5)) for a in range(6)]
    for j in range(5):
        b.face([(x0,*ring[j]),(x1,*ring[j]),(x1,*ring[j+1]),(x0,*ring[j+1])],J,col,(0,0,1))
    x=x1-.18 if side==1 else x0+.18
    b.pipe([(x,y,z-.055),(x,y,z-.27),(x,y+.14,z-.43),(x,y+.14,.35),(x,y+.06,.22)],.048,'899587',J,7)
    for h in [.65,1.65]:
        if h<z-.4:b.rod((x,y+.14,h-.025),(x,y+.14,h+.025),.058,J,'6f7970',8)
def landing(b,x0,y0,x1,y1,z,c=CONC):
    b.slab(x0,y0,x1,y1,z-.14,z,J,c,.036)
def porch_steps(b,x0,x1,y0,z=.34,n=2):
    for k in range(n):
        h=z*(k+1)/n
        b.slab(x0,y0+k*.245,x1,y0+(k+1)*.245+.02,0,h,J,shade(CONC,.90+.06*k),.022 if not b.far else 0)
def add_tile(b):
    # Long galled-tile main roof with upturned hip ends, porch arcade and attached low kitchen wing.
    x0,x1,y0,y1=-3.38,2.60,-1.75,2.42;h=2.85
    b.slab(x0-.10,y0-.23,x1+.12,y1+.12,0,.24,J,'9b9380',.08)
    shell(b,x0,y0,x1,y1,.22,h,[
        [win(.98,.81,1.08,1.24,2),door(2.55,.245,1),win(4.68,.70,1.81,1.30,1)],
        [win(2.63,1.10,.87,1.04,1)],[win(1.07,.96,1.28),win(4.21,.94,1.43,1.07,2)],[win(2.05,1.05,1.18)]],
        'd8caae')
    hipped(b,x0-.47,y0-.72,x1+.38,y1+.40,h-.07,1.37,'50575a')
    # Recessed jangmaru verandah, not a slab coextensive with the whole house.
    b.slab(-3.22,-2.45,.76,-1.67,.10,.34,J,WOOD,.045)
    for x in (-3.12,-1.27,.63):
        b.slab(x-.109,-2.40,x+.109,-2.19,.0,.25,J,'938f86',.035)
        b.slab(x-.072,-2.36,x+.072,-2.23,.24,h-.065,J,'75634c',.016)
    porch_steps(b,-1.64,-.62,-2.87,.31)
    # Outhouse set forward at right with an independent mono-pitch.
    shell(b,1.36,-2.87,3.63,-.18,.12,1.95,[[door(.97,.12,2)],[],[],[]],'c7bda5')
    mono_fill(b,1.36,-2.87,3.63,-.18,1.95,1.965,2.357,'c7bda5')
    corrugated(b,1.19,-3.06,3.82,.20,1.99,2.48,'75887d',True)
    chimney(b,-2.22,1.72,3.2,1.12,'9c8f7a')
    if not b.far:
        gutter(b,1.19,3.82,-3.05,1.97,'839185',1)
        for k in range(8): b.slab(-3.17+k*.49,-2.42,-3.15+k*.49,-1.78,.335,.349,J,'67563f')
def add_tin(b):
    # Ridge set deliberately behind centre, with a deeper seaward pitch and an offset shed on the left.
    x0,x1,y0,y1=-1.86,2.83,-2.46,2.29;h=2.78;rid=.61;peak=3.77
    b.slab(x0-.12,y0-.14,x1+.13,y1+.1,0,.21,J,'948c77',.04)
    shell(b,x0,y0,x1,y1,.18,h,[[door(.86,.20,2),win(3.18,.84,1.94,1.20,3)],[win(1.05,.89,1.14,1.21,0),win(3.54,1.08,.8,.83,2)],[win(2.34,1.1,1.46,1.05,2)],[]],'b1c2ad')
    gable_end(b,x0,y0,rid,y1,h,peak-.075,'bbc4af',-1)
    gable_end(b,x1,y0,rid,y1,h,peak-.075,'bac3ae',1)
    corrugated(b,x0-.28,y0-.38,x1+.35,rid,h-.035,peak,'6d8888')
    corrugated(b,x0-.28,rid,x1+.35,y1+.35,peak,h+.12,'718b89')
    b.rod((x0-.31,rid,peak+.018),(x1+.37,rid,peak+.018),.085,R,'6c827b',5 if b.far else 8)
    # Narrow lean-to stores fishing gear; diagonal roof edge and two differently-sized doors are legible from the water.
    shell(b,-3.02,-1.48,-1.82,1.72,.1,1.90,[[Opening(.54,.10,.77,1.69,'door',1)],[],[],[]],'c6b789')
    mono_fill(b,-3.02,-1.48,-1.82,1.72,1.90,1.94,2.245,'c6b789')
    corrugated(b,-3.17,-1.73,-1.75,2.01,1.98,2.32,'9d7160',True)
    corrugated(b,-1.84,-3.25,.18,-2.43,2.24,2.38,'a38368',True)
    b.rod((-1.74,-3.11,.12),(-1.74,-3.11,2.24),.041,J,'6f7970',6)
    porch_steps(b,-1.54,-.15,-3.02,.22)
    ridge_pipes(b,1.63,1.18,3.47,.78)
    gutter(b,x0-.25,x1+.28,y0-.39,h-.052,'717f78',1)
def parapet(b,x0,y0,x1,y1,z,h=.55,cut=True,c='c1bdac'):
    a=.135;cap=.023;pieces=[(x0,y0,x1,y0+a),(x1-a,y0+a,x1,y1-a),(x0,y1-a,x1,y1),(x0,y0+a,x0+a,y1-a)]
    if cut:pieces[0:1]=[(x0,y0,x0+(x1-x0)*.38,y0+a),(x0+(x1-x0)*.69,y0,x1,y0+a)]
    for l,f,r,k in pieces:
        b.slab(l,f,r,k,z,z+h,W,c,.016 if not b.far else 0)
        if not b.far:b.slab(l-cap,f-cap,r+cap,k+cap,z+h-.005,z+h+.048,R,'99988c',.018)
def flight(b,x0,x1,y0,y1,z0,z1,n,side_rail=True):
    # Monolithic sawtooth slab with a continuous soffit. The bottom is not stacked boxes.
    run=(y1-y0)/n;rise=(z1-z0)/n
    for i in range(n):
        a=y0+i*run;d=a+run;lo=z0+i*rise;hi=lo+rise
        # sides are trapezoids against the inclined underside
        for x,s in [(x0,-1),(x1,1)]:
            b.face([(x,a,lo-.15),(x,d,hi-.15),(x,d,hi),(x,a,hi)],J,shade(CONC,.91),(s,0,0))
        b.face([(x0,a,hi),(x1,a,hi),(x1,d,hi),(x0,d,hi)],J,shade(CONC,.91+.025*(i%4)),(0,0,1))
        b.face([(x0,a,lo),(x1,a,lo),(x1,a,hi),(x0,a,hi)],J,shade(CONC,.8),(0,-1 if run>0 else 1,0))
    b.face([(x0,y0,z0-.15),(x1,y0,z0-.15),(x1,y1,z1-.15),(x0,y1,z1-.15)],J,'79796d',(0,0,-1))
    if side_rail:b.rail([(x0+.04,y0,z0+rise),(x0+.04,y1,z1)],.84,1.16)
def add_stair(b):
    h=2.91;x0,x1,y0,y1=-2.97,2.82,-2.29,2.48
    b.slab(x0-.1,y0-.11,x1+.13,y1+.12,0,.16,J,CONC,.04)
    shell(b,x0,y0,x1,y1,.13,h,[[win(1.32,.79,1.83,1.29,0),door(3.12,.15),win(4.64,.89,1.28,1.05,1)],[win(1.9,.95,1.53)], [win(1.9,1.04,1.66)],[]],'ccc6ae')
    # Set upper front back from projecting ground floor; seaward balcony has one full masonry end.
    shell(b,x0,y0+.51,x1,y1,h,h*2,[[door(.95,h,1),win(3.59,h+.70,2.67,1.37,0)],[win(1.24,h+.82,1.59,1.22,1)], [win(1.76,h+.87,1.54)], [Opening(1.0,h+0.0,1.0,2.1,'door',2)]],'d2c8b2')
    b.slab(x0-.13,y0-.59,x1+.13,y1+.10,h-.16,h,R,'bebaa7',.05)
    b.slab(x0-.1,y0-.56,x0+.08,y0+.5,h,h+.85,W,'c8bda8',.02)
    b.rail([(x0+.09,y0-.48,h),(x0+2.66,y0-.48,h),(x0+2.66,y0+.48,h)],.89)
    b.slab(x0-.15,y0+.34,x1+.15,y1+.16,h*2-.15,h*2+.04,R,'b6b7a5',.05)
    parapet(b,x0-.08,y0+.39,x1+.09,y1+.1,h*2+.04,.42,False)
    # One straight side flight to upper door, corner landing with open view under the slab.
    flight(b,x0-1.10,x0-.11,-2.68,1.56,.03,h,17,True)
    landing(b,x0-1.15,1.53,x0+.01,2.46,h)
    b.rail([(x0-1.08,1.58,h),(x0-1.08,2.42,h),(x0-.08,2.42,h)],.86)
    ridge_pipes(b,2.23,1.89,h*2+.05,.49)
    if not b.far:
        b.pipe([(x1+.1,1.95,h*2-.06),(x1+.17,1.95,5.51),(x1+.17,1.95,.28),(x1+.28,1.95,.12)],.055,'8c9488')
        for i in range(3):b.slab(x0+.4+i*.96,y0-.55,x0+.45+i*.96,y0+.35,h-.37,h-.15,J,'969784')
def add_corner(b):
    h=2.95;x0,x1,y0,y1=-3.7,3.44,-2.52,2.40
    b.slab(x0-.09,y0-.12,x1+.13,y1+.13,0,.18,J,'9f9a8c',.055)
    shell(b,x0,y0,x1,y1,.16,h,[[win(1.2,.84,1.64,1.30,3),win(3.71,.75,1.73,1.27,3),door(5.9,.17,1)],[win(1.38,.99,1.44,1.10,0)], [win(1.36,1.02,1.36),win(4.61,1.02,1.23)], [win(2.42,1.07,1.52)]],'aebcad')
    # Upper footprint is L-shaped: front-left bay, and the back wing, which leaves the front-right corner OUTSIDE.
    shell(b,x0,y0,.21,y1,h,h*2,[[win(1.95,h+.77,2.75,1.24,1)],[], [win(1.93,h+1.03,1.78)], [win(2.58,h+1.02,1.56,1.03)]],'c0ccba')
    shell(b,.21,-.45,x1,y1,h,h*2,[[win(1.82,h+.66,1.93,1.41,0)],[door(.94,h,2)],[],[]],'bac7b7')
    # Wrap-around balcony with an angled corner, stair-step shadow line and thin tubular rail.
    poly=[(-.06,-.46),(-.06,-3.02),(2.99,-3.02),(3.75,-2.29),(3.75,.77),(3.44,.77),(3.44,-.46)]
    b.prism(poly,h-.19,h,R,'b8bbae')
    b.rail([(.05,-2.94,h),(2.97,-2.94,h),(3.67,-2.24,h),(3.67,.72,h)],.96,1.06,'94a89d')
    b.slab(x0-.12,y0-.15,.31,y1+.13,2*h-.17,2*h+.06,R,'b9bcae',.04)
    b.slab(.29,-.56,x1+.12,y1+.13,2*h-.15,2*h+.06,R,'b7bba8',.04)
    parapet(b,x0-.08,y0-.06,.16,y1+.09,2*h+.06,.40,True)
    for xx in [2.74,3.2]: b.rod((xx,-2.39,h),(xx,-2.39,2*h-.18),.052,J,'9aa89c',6)
    corrugated(b,-.03,-2.66,3.47,-.47,h*2-.39,h*2-.14,'91a095',True)
    if not b.far:
        for i in range(6):
            b.slab(3.50,-2.13+i*.23,3.58,-2.035+i*.23,h+.94,h*2-.28,J,shade('8f9d8e',.86+.03*(i%3)),.008)
        b.pipe([(x0-.09,-1.59,h*2-.02),(x0-.16,-1.59,h*2-.33),(x0-.16,-1.59,.39),(x0-.26,-1.55,.22)],.048,'8c9b90')
    porch_steps(b,1.67,2.71,-2.91,.17)
def add_tank(b):
    h=3.00;x0,x1,y0,y1=-3.78,3.5,-2.55,2.48
    for f in range(2):
        low=f*h;base=.13 if f==0 else low
        front=[door(1.24,base),win(3.65,.86,1.83,1.26,2),win(5.99,.95,1.29,1.16,2)] if f==0 else [win(1.25,low+.85,1.51,1.2,0),win(3.96,low+.78,2.1,1.34,0),win(6.15,low+.97,1.07,1.0,1)]
        shell(b,x0,y0,x1,y1,base,low+h,[front,[win(1.32,low+1.01,1.4),win(3.54,low+1.08,.8,.86,2)],[win(2.34,low+1.07,1.26)], [win(2.47,low+.95,1.42)]],'d0bd9e')
    b.slab(x0-.11,y0-.12,x1+.12,y1+.10,0,.15,J,'928878',.06)
    b.slab(x0-.11,y0-.18,x1+.13,y1+.1,h-.15,h+.02,J,'b7aa93',.035)
    b.slab(x0-.2,y0-.40,x1+.23,y1+.18,h*2-.16,h*2+.06,R,'adac93',.06)
    parapet(b,x0-.12,y0-.31,x1+.16,y1+.10,h*2+.06,.51,True)
    b.rail([(x0+2.68,y0-.23,h*2+.06),(x0+5.01,y0-.23,h*2+.06)],.82)
    # Stairwell room and service door offset from the tank, connected by a roof walk.
    shell(b,-2.94,.08,-.07,2.08,h*2+.06,h*2+2.32,[[Opening(.77,h*2+.075,.83,1.93,'door',2),win(2.13,h*2+1.05,.64,.71,1)],[],[],[]],'cabca3')
    mono_fill(b,-2.94,.08,-.07,2.08,h*2+2.32,h*2+2.325,h*2+2.417,'cabca3')
    corrugated(b,-3.11,-.08,.12,2.22,h*2+2.33,h*2+2.48,'838a7b',True)
    tx,ty=1.99,.82;base=6.77
    # Ring-stiffened rotational water tank with domed base and shoulder, neck/lid and pipe connection.
    profile=[(.39,base),(.65,base+.10),(.756,base+.25),(.776,base+.39)]
    for j in range(3): 
        z=base+.45+j*.27;profile.extend([(.772,z),(.802,z+.037),(.776,z+.078)])
    profile.extend([(.765,base+1.30),(.69,base+1.43),(.48,base+1.54),(.23,base+1.56),(.23,base+1.62),(.27,base+1.635),(.248,base+1.68)])
    if b.far:profile=[profile[i] for i in (0,1,2,3,8,13,14,15,18,19)]
    b.lathe(tx,ty,profile,R,'6c8378',12 if b.far else 24)
    for i in range(4):
        dx=(-.43 if i%2==0 else .43);dy=(-.38 if i<2 else .38)
        b.rod((tx+dx,ty+dy,h*2+.06),(tx+dx*.84,ty+dy*.84,base+.12),.052,J,'766d5e',5 if b.far else 7)
    if not b.far:
        b.pipe([(tx+.62,ty,base+.20),(tx+.91,ty,base+.20),(tx+1.,ty,base+.10),(tx+1.,ty,h*2+.14),(tx+1.11,ty+.14,h*2+.09)],.047,'8e9584')
        for x in [-2.56,-2.12]:b.rod((x,.01,6.25),(x,.01,8.18),.023,J,'8d8d7a',6)
        for j in range(6):b.rod((-2.56,.01,6.36+j*.29),(-2.12,.01,6.36+j*.29),.02,J,'8d8d7a',6)
        # Two rooftop laundry frames; no signs, letters, logos or wire planes.
        for x in [-2.91,-.82]:
            b.rod((x,-1.32,6.08),(x,-1.32,7.32),.029,J,METAL,6)
            b.rod((x,-1.73,7.32),(x,-.94,7.32),.021,J,METAL,6)
        b.rod((-2.91,-1.63,7.32),(-.82,-1.63,7.32),.011,J,DARK,5)
    corrugated(b,-3.41,-3.17,-1.61,-2.40,2.39,2.64,'919580',True)
    porch_steps(b,-3.04,-1.85,-3.05,.16)

def drain_head(b,x,y,z,r=.095):
    # Weep-hole has an annular ceramic rim and a dark cap set INSIDE the sleeve.
    n=8 if b.far else 14
    rings=[]
    for yy,rr in [(y+.013,r*1.16),(y-.027,r*1.16),(y-.027,r*.77),(y+.03,r*.77)]:
        rings.append([(x+rr*cos(2*pi*j/n),yy,z+rr*sin(2*pi*j/n)) for j in range(n)])
    for i in range(3):
        for j in range(n):
            k=(j+1)%n;b.face([rings[i][j],rings[i][k],rings[i+1][k],rings[i+1][j]],J,'797d6e' if i<2 else '51584e')
    b.face(rings[-1],J,'343a32',(0,-1,0))
def wall_stone(b):
    # Sloping rubble wall, four interlocking broken courses on a real mass behind the stones.
    b.prism([(-1.985,-.20),(1.985,-.20),(1.985,.34),(-1.985,.34)],0,1.275,R,'837f70')
    cs=['858477','979487','a4a398','787c72','8b8f86','aba99a','89837b','92948a','a49c8d']
    for row in range(3 if b.far else 4):
        rows=3 if b.far else 4
        z0=.015+row*(1.25/rows);z1=z0+1.25/rows-.028
        widths=[-.0];x=0.0
        while x<3.55:
            step=b.rng.uniform(.58,.91)
            if x==0 and row%2:step*=.59
            if x+step>3.55:break
            x+=step;widths.append(x)
        widths.append(4.)
        for k,(xl,xr) in enumerate(zip(widths,widths[1:])):
            l=xl-2+.014;r=xr-2-.012;h=z1-z0
            # Cropped corners vary at each joint; each stone has a slightly proud, nonflat central face.
            cut=min((r-l)*.18,.10);c=cs[(row*5+k*3)%len(cs)]
            xz=[(l+cut*.7,z0),(r-cut*.8,z0+.012),(r,z0+h*.18),(r-.01,z1-h*.20),(r-cut*.72,z1),(l+cut*.8,z1-.01),(l,z1-h*.16),(l+.003,z0+h*.20)]
            # Neighboring keystones share a battered, slightly crooked bedding line.
            # Perturb internal joints only, preserving the repeatable end interfaces.
            def distort(x,z):
                u=(z-z0)/h
                a=.065*sin(3.8*x+row*1.36)*sin(pi*(x+2.)/4.)
                off0=(.045*sin(2.62*x+row*1.71)+.016*sin(5.2*x-row)) if row else 0.
                off1=(.045*sin(2.62*x+(row+1)*1.71)+.016*sin(5.2*x-row-1)) if row+1<rows else 0.
                return x+a*(2*u-1),z+off0*(1-u)+off1*u
            xz=[distort(x,z) for x,z in xz]
            bevel=.037 if not b.far else .019
            cx=(l+r)/2;cz=(z0+z1)/2;front=-.337+b.rng.uniform(-.012,.012)
            outer=[(x,front+.049+z*.042,z) for x,z in xz]
            inner=[(x+(cx-x)*bevel*2,front+z*.042,z+(cz-z)*bevel*3) for x,z in xz]
            back=[(x,-.194,z) for x,z in xz]
            for m in range(len(xz)):
                i=(m+1)%len(xz)
                if not b.far:b.face([back[m],back[i],outer[i],outer[m]],R,shade(c,.74))
                b.face([outer[m],outer[i],inner[i],inner[m]],R,shade(c,.88),(0,-1,0))
            center=(cx,front-.007+cz*.042,cz)
            for m in range(len(xz)):
                i=(m+1)%len(xz);b.face([center,inner[m],inner[i]],R,shade(c,.96+.032*((m+k)%3)),(0,-1,0))
    # Continuous cap is cast in staggered sections.
    blocks=5
    for i in range(blocks):
        x=-2.+4*i/blocks+.007
        b.slab(x,-.35,x+4/blocks-.014,.35,1.257,1.35,R,shade('a6a398',.93+.032*(i%3)),.022 if not b.far else .01)
    drain_head(b,1.15,-.336,.37,.081)
def wall_cast(b):
    # Chamfered panel cross-section with batter, wet base band, drip groove and sleeved weep holes.
    for j in range(3):
        l=-2.+j*4/3+.004;r=l+4/3-.008
        pr=[(-.325,.00),(.332,.00),(.328,1.25),(-.229,1.25),(-.242,1.19),(-.297,.28)]
        a=[(l,y,z) for y,z in pr];d=[(r,y,z) for y,z in pr];c=shade('aaa798',.92+.035*j)
        b.face(a,R,c,(-1,0,0));b.face(d,R,c,(1,0,0))
        for k in range(len(pr)):
            e=(k+1)%len(pr);b.face([a[k],a[e],d[e],d[k]],R,c,(0, pr[e][1]-pr[k][1],-(pr[e][0]-pr[k][0])))
        b.slab(l-.001,-.349,r+.001,.349,1.25,1.35,R,shade('a8a69a',1+.024*j),.019 if not b.far else 0)
        if j!=1:drain_head(b,(l+r)*.5,-.31,.39,.084)
        if not b.far:
            for a0 in [.29,.76]:
                for h in [.67,1.05]:
                    x=l+(r-l)*a0;y=-.296+(h-.28)*.060-.004
                    n=7;rad=.014
                    b.face([(x+rad*cos(2*pi*i/n),y,h+rad*sin(2*pi*i/n)) for i in range(n)],J,'807f74',(0,-1,0))
def alley(b):
    # 12 rises, separate noses, a narrow open rill, galvanised rail, two grate bridges and a pottery pocket.
    x0,x1=-.70,.48;y0,y1=-2.04,2.04
    n=12;rise=1.8/n;run=(y1-y0)/n
    for i in range(n):
        y=y0+run*i;h=rise*(i+1);h0=h-rise
        b.face([(x0,y,0),(x1,y,0),(x1,y,h),(x0,y,h)],R,shade('aaa899',.82),(0,-1,0)) if i==0 else b.face([(x0,y,h0),(x1,y,h0),(x1,y,h),(x0,y,h)],R,'8e9084',(0,-1,0))
        b.face([(x0,y,h),(x1,y,h),(x1,y+run,h),(x0,y+run,h)],R,shade('b5b4a7',.94+.024*(i%3)),(0,0,1))
        for x,side in [(x0,-1),(x1,1)]:
            b.face([(x,y,0),(x,y+run,0),(x,y+run,h),(x,y,h)],R,shade(CONC,.84),(side,0,0))
        if not b.far:
            b.slab(x0+.008,y+.004,x1-.005,y+.030,h-.016,h+.003,J,shade('a5a69c',1+.038*(i%2)),.003)
    b.face([(x0,y1,0),(x1,y1,0),(x1,y1,1.8),(x0,y1,1.8)],R,CONC,(0,1,0))
    # Rill cross-section. Profile rises UNINTERRUPTED, unlike stair tread.
    prof=[(.48,.14),(.512,.151),(.539,.077),(.632,.064),(.661,.151),(.69,.14)]
    for ((xa,za),(xb,zb)) in zip(prof,prof[1:]):
        b.face([(xa,y0,za),(xb,y0,zb),(xb,y1,zb+1.65),(xa,y1,za+1.65)],R,'94998d',(0,0,1))
    b.face([(.69,y0,0),(.69,y1,0),(.69,y1,1.79),(.69,y0,.14)],R,CONC,(1,0,0))
    b.rail([(-.635,y0+.12,rise),(-.635,y1-.11,1.80)],.84,1.05,'81958a',.026)
    if not b.far:
        for k in [3,9]:
            for t in range(4):
                y=y0+(k+.17+t*.16)*run;z=.16+(y-y0)/4.08*1.65
                b.rod((.505,y,z),(.663,y,z),.012,J,'667169',6)
        # small clay bowl at the crown, hollow mouth and inset soil; no texture or brand.
        b.lathe(.27,1.84,[(.10,1.8),(.12,1.823),(.134,1.92),(.139,1.943),(.148,1.952),(.143,1.971),(.125,1.971),(.121,1.941)],J,'9b7960',12)
        b.lathe(.27,1.84,[(.115,1.943),(.12,1.947)],J,SOIL,12)

KIT={
 'tile_courtyard':(8.4,6.6,2.85,1,add_tile,319),
 'tin_lean_to':(7.0,6.2,2.78,1,add_tin,541),
 'stair_slab':(8.8,6.8,2.91,2,add_stair,883),
 'corner_balcony':(9.3,7.1,2.95,2,add_corner,397),
 'tank_roof':(9.8,7.4,3.00,2,add_tank,419),
 'stone_retaining':(4.,.70,0.,0,wall_stone,811),
 'cast_retaining':(4.,.70,0.,0,wall_cast,709),
 'alley_steps':(1.4,4.08,0.,0,alley,503)}
if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS=materials();stats={}
    depths={'tile_courtyard':.105,'tin_lean_to':.090,'stair_slab':.101,'corner_balcony':.105,'tank_roof':.105}
    for name,(w,d,storey,floors,fn,seed) in KIT.items():
        if floors<=0:continue
        if OPTS.only and name not in OPTS.only: continue
        st={'nominal_width_m':w,'nominal_depth_m':d,'floor_height_m':storey,'main_storeys':floors}
        for far in [False,True]:
            b=Builder(far,seed);b.frame_depth=depths[name];fn(b);b.fit(w,d)
            lod='far' if far else 'near';st[lod]=b.export(name+'_'+lod)
            print('HVSTAT',name,lod,st[lod]['triangles'],st[lod]['height_m'],st[lod]['window_count']);assert st[lod]['triangles']<=(2000 if far else 15000)
        stats[name]=st
    (OUT/'window_contract.json').write_text(json.dumps(stats,indent=2,sort_keys=True)+'\n',encoding='utf-8')


    # Representative drop-in sockets for the local owner of non-village rows.
    # World width and height can vary independently; depth axis must remain 1.
    OUT=OPTS.inserts;OUT.mkdir(parents=True,exist_ok=True)
    for style,key in enumerate(['linen_tasklamp','pantry_sconce','reed_pendant']):
        for lod in ['near','far']:
            b=Builder(lod=='far',758+style);b.frame_depth=.100
            op=Opening(.7,0.,1.40,1.20,'window',style)
            face_wall(b,(-.7,0.),(.7,0.),0.,1.2,[op],PLASTER)
            b.fit(1.40,1.2,identity=True)
            record=b.export(key+'_'+lod)
            print('INSERT',key,lod,record['triangles'])
