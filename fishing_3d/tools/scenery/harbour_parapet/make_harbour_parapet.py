#!/usr/bin/env python3
"""Original Solbaram cast-concrete parapet modules, revision f565a90 (r49 re-cut).
Blender X=across, Y=-longitudinal, Z=up; glTF/Godot x ±0.46,
y 0..1.52, z ±3.75. Ocean = -X. No input images, scans or camera-dependent logic.
Build: blender -b --factory-startup -P make_harbour_parapet.py -- --output <dir>
"""
import argparse, bpy, json, math, random, sys
from pathlib import Path
from dataclasses import dataclass
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
from math import sin,cos,pi,sqrt,atan2
P=argparse.ArgumentParser();P.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[3]/'assets/photoreal/harbour_parapet');args=P.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
OUT=args.output; OUT.mkdir(parents=True,exist_ok=True)
WIDTH=.92;HEIGHT=1.52;LENGTH=7.5;HALF=LENGTH*.5;D=WIDTH*.5
C,O,B=range(3);NAMES=('concrete','oxide','bio')
V=Vector
def clamp(x,a=0.,b=1.):return max(a,min(b,x))
def lerp(a,b,t):return a+(b-a)*t
def sm(a,b,x):
    t=clamp((x-a)/(b-a));return t*t*(3-2*t)
def noise(u,h,k=0):
    return .50+.22*sin(u*2.73+h*5.17+k*2.21)+.15*sin(u*6.29-h*3.4+k)+.10*sin(u*15.12+h*12.38+k*8)
def gauss(x,c,r):return math.exp(-((x-c)/r)**2)
def rgb(x):
    if not isinstance(x,str):return tuple(x)
    return tuple(((int(x[i:i+2],16)/255+.055)/1.055)**2.4 if int(x[i:i+2],16)/255>.04045 else int(x[i:i+2],16)/255/12.92 for i in (0,2,4))
def shade(c,t):return tuple(clamp(v*t) for v in rgb(c))
def P3(u,h,depth=0.,side=-1):
    # depth is measured INTO the front/back plane, so positive always recedes.
    return (side*(D-depth),-u,h)
def mats():
    ms=[]
    for i,n in enumerate(NAMES):
        m=bpy.data.materials.new(n);m.use_nodes=True
        p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Roughness'].default_value=[.83,.76,.83][i]
        p.inputs['Metallic'].default_value=[0,.23,0][i]
        a=m.node_tree.nodes.new('ShaderNodeVertexColor');a.layer_name='Tint'
        m.node_tree.links.new(a.outputs['Color'],p.inputs['Base Color'])
        ms.append(m)
    return ms
class Mesh:
    def __init__(self):
        self.verts=[];self.faces=[];self.mi=[];self.cc=[]
    def face(self,ps,mi=0,colors=(.83,.81,.76),normal=None):
        ps=[tuple(map(float,p)) for p in ps]
        if len(ps)<3:return
        cs=[rgb(colors)]*len(ps) if isinstance(colors,str) or isinstance(colors[0],(float,int)) else [rgb(c) for c in colors]
        q=[];cc=[]
        for p,c in zip(ps,cs):
            if not q or (V(p)-V(q[-1])).length_squared>1e-16:q.append(p);cc.append(c)
        if len(q)>1 and (V(q[0])-V(q[-1])).length_squared<1e-16:q.pop();cc.pop()
        if len(q)<3:return
        n=V((0,0,0))
        for i,a in enumerate(q):n+=V(a).cross(V(q[(i+1)%len(q)]))
        if n.length_squared<1e-17:return
        if normal is not None and n.dot(V(normal))<0:q.reverse();cc.reverse()
        start=len(self.verts);self.verts.extend(q);self.faces.append(list(range(start,start+len(q))));self.mi.append(mi);self.cc.append(cc)
    def ringstrip(self,a,b,mi,c,normal_fn):
        assert len(a)==len(b)
        for i in range(len(a)):
            j=(i+1)%len(a);n=normal_fn(i,j)
            self.face([a[i],a[j],b[j],b[i]],mi,c,n)
    def rod(self,a,b,r,mi,c,ns=8,cap=True):
        a,b=V(a),V(b);d=(b-a).normalized();u=d.cross(V((0,0,1)) if abs(d.z)<.9 else V((1,0,0))).normalized();w=d.cross(u)
        ra=[r*(u*cos(2*pi*i/ns)+w*sin(2*pi*i/ns)) for i in range(ns)]
        p=[a+v for v in ra];q=[b+v for v in ra]
        self.ringstrip(p,q,mi,c,lambda i,j:ra[i]+ra[j])
        if cap:self.face(p,mi,c,-d);self.face(q,mi,c,d)
    def export(self,name):
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(self.verts,[],self.faces);mesh.update()
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        used=sorted(set(self.mi));palette={m:j for j,m in enumerate(used)}
        for m in used:mesh.materials.append(MATERIALS[m])
        ca=mesh.color_attributes.new(name='Tint',type='BYTE_COLOR',domain='CORNER')
        uv=mesh.uv_layers.new(name='SurfaceMetres')
        for poly,m,colors in zip(mesh.polygons,self.mi,self.cc):
            poly.material_index=palette[m]
            axis=max(range(3),key=lambda k:abs(poly.normal[k]))
            for li,c in zip(poly.loop_indices,colors):
                co=mesh.vertices[mesh.loops[li].vertex_index].co
                ca.data[li].color=(*c,1.);uv.data[li].uv=(co[(axis+1)%3],co[(axis+2)%3])
        mesh.color_attributes.active_color=ca
        bpy.ops.object.select_all(action='DESELECT');ob.select_set(True);bpy.context.view_layer.objects.active=ob
        path=OUT/(name+'.glb')
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_normals=True,
            export_texcoords=True,export_animations=False,export_yup=True,export_materials='EXPORT',
            export_cameras=False,export_lights=False,export_vertex_color='MATERIAL',export_extras=False)
        mesh.calc_loop_triangles();count=len(mesh.loop_triangles)
        bpy.data.objects.remove(ob,do_unlink=True);bpy.data.meshes.remove(mesh)
        return count,[NAMES[i] for i in used]
@dataclass
class Feature:
    u:float;h:float;rx:float;ry:float;kind:str;side:int=-1
    @property
    def rect(self):
        if self.kind=='mortar':mx,my=1.37,1.37
        elif self.kind=='drain':mx,my=1.62,1.62
        else:mx,my=1.68,1.68
        return (self.u-self.rx*mx,self.u+self.rx*mx,self.h-self.ry*my,self.h+self.ry*my)
    def contains(self,u,h):
        a,b,c,d=self.rect;return a<u<b and c<h<d
    def applies(self,s):return self.side==s or self.kind=='drain'

class Cast:
    def __init__(self,name,var,far):
        self.name=name;self.var=var;self.far=far;self.m=Mesh();self.rand=random.Random(513031+var*91)
        self.spall=(-.68,1.05,.125) if var==1 else (1.50,.70,.087) if var==5 else None
        self.bio=var in (4,5);self.joints=var in (0,3,5)
        self.features=[];self.drain_rings={};self.cracks=[];self.crack_reports=[]
        if var in (0,1,2,4,5):
            for u in ([-2.72,-.99,.96,2.63] if not far else [-2.72,2.63]) if var==0 else ([2.48] if var==5 else [-2.32,2.48]):
                # Round, true blind form-tie sockets. Away from lamps, on the sea side.
                self.features.append(Feature(u,1.16,.030,.030,'tie'))
        if var in (0,3):
            # Knee-height holes/patch on the walkway face, clear of wall lamps at h=1.16.
            for u in ([-1.83,1.65] if not far else [1.65]):
                self.features.append(Feature(u,.77,.023,.023,'tie',1))
        if var==2:self.features.append(Feature(-.72,.245,.073,.073,'drain'));self.features.append(Feature(2.04,.255,.058,.058,'drain'))
        if var==5:self.features.append(Feature(-1.92,.255,.061,.061,'drain'))
        if var==3:
            self.features += [Feature(-1.45,.77,.54,.30,'mortar'),Feature(1.74,.62,.40,.20,'mortar'),Feature(.42,.78,.52,.155,'mortar',1)]
        if var==5:self.features.append(Feature(.24,.62,.45,.22,'mortar'))
        self.seams=([-2.47,-1.21,.03,1.27,2.51] if not far else [-2.47,.03,2.51]) if var==0 else ([-1.28] if var==5 and far else [-1.28,1.34]) if var in (3,5) else [-.03]
        U={-HALF,HALF};H={0.,HEIGHT}
        # Face grids are physically sampled. Near rows include both 30 mm arris and drip relief.
        for i in range(1,10 if not far else 6):U.add(-HALF+LENGTH*i/(10 if not far else 6))
        H.update([.0,.045,.15,.30,.54,.77,1.02,1.20,1.35,1.475,1.52] if not far else [.055,.30,.71,1.20,1.465])
        if not far:
            U.update([-HALF+.04,HALF-.04])
        for s in self.seams:
            U.update([s-.022,s,s+.022] if not far else [s-.025,s,s+.025])
        if var==0 and not far:
            for z in [.375,.745,1.12]:H.update([z-.009,z,z+.009])
        if self.spall:
            center,span,_=self.spall
            vs=[-1,-.85,-.65,-.43,-.2,.15,.39,.6,.84,1] if not far else ([-1,0,1] if var==5 else [-1,-.60,0,.57,1])
            U.update(center+span*t for t in vs);H.update([1.245,1.31,1.39,1.44] if not far else [1.31,1.44])
            if var==1 and not far:
                U.update(center+span*t for t in [-.93,-.74,-.55,-.33,-.08,.27,.49,.71,.94])
                H.update([1.265,1.285,1.335,1.365,1.415])
        for f in self.features:
            a,b,c,d=f.rect
            U.update([a,b]);H.update([c,d])
            if f.kind=='drain' and var==2:
                U.update([f.u] if far else [f.u-.086,f.u-.032,f.u,f.u+.032,f.u+.086])
                if not far:H.update([.085,.19])
        # Keep cuts away from other coincident edge samples; exact rect bounds retained.
        self.U=sorted(U);self.H=sorted(H)
        self.assert_features()
        self.prepare_cracks()
    def assert_features(self):
        for i,f in enumerate(self.features):
            a,b,c,d=f.rect;assert -HALF<a<b<HALF and 0<c<d<HEIGHT,(self.name,f)
            for g in self.features[i+1:]:
                if not(any(f.applies(k) and g.applies(k) for k in [-1,1])):continue
                x,y,z,w=g.rect
                assert b<=x or y<=a or d<=z or w<=c,(self.name,f,g)
    def chip(self,u,h):
        if not self.spall:return 0.
        center,span,deep=self.spall
        x=(u-center)/span
        # Local fractures in the SEA arris. Irregular lip, no part outside the old solid.
        taper=max(0.,1.-abs(x))
        taper=sm(0.,.85,taper)*(.83+.12*sin(u*19.7)+.05*sin(u*41.))
        lip=1.245+.028*sin(u*13.4)+.017*sin(u*33.7)
        return deep*taper*sm(lip,lip+.115,h)
    def bandtop(self,u):return .215+.060*sin(u*1.93+self.var)+.032*sin(u*5.1-self.var)
    def depth(self,u,h,side):
        # On the inside, all lamp and lifebuoy mounting heights remain the original planar face.
        edge=.030*(1-sm(0.,.055,h))+.037*sm(1.468,HEIGHT,h)
        # The physical 18 mm construction gap is created by the aligned
        # placement helper, not by a longitudinal bevel that widens its mouth.
        # Keep the crown/side arris exact up to each section end.
        d=edge
        if side==-1:
            d+=self.chip(u,h)
            for z in self.seams:
                d+=.012*(1-sm(0.,.022,abs(u-z)))*(1-sm(1.44,HEIGHT,h))*sm(.02,.08,h)
            if self.var==0 and not self.far:
                for z in [.375,.745,1.12]:d+=.004*(1-sm(0.,.009,abs(h-z)))
            if self.bio:d+=.032*(1-sm(self.bandtop(u)-.050,self.bandtop(u)+.11,h))*(.83+.17*sin(u*1.82)**2)
            elif self.var==2:d+=.010*(1-sm(.07,.20,h))
        elif self.var in (0,3):
            # Shallow form joints on walkway side below lamp fittings only.
            for z in self.seams:
                d+=.0045*(1-sm(0.,.022,abs(u-z)))*(1-sm(.91,1.04,h))
        return d
    def color(self,u,h,side):
        g=noise(u,h,self.var+side)
        base=.80+.16*g
        dirt=(.44+.30*sin(u*4.7+.33*sin(h*3.8)+self.var*1.9)+.20*sin(u*12.3+h*1.8))
        tone=base*(1-.25*sm(.50,.85,dirt)*(1-sm(1.33,1.52,h)))
        # Broad irregular tide-splash dampness (not a raised tidal level).
        low=(1-sm(.08,.30,h)) if side==-1 else (1-sm(.05,.20,h))
        if self.var in [2,4,5]:tone*=1-.30*low*(.65+.35*g)
        chip=self.chip(u,h) if side==-1 else 0
        tone*=1.-.34*sm(.008,.095,chip)
        for f in self.features:
            if not f.applies(side) or f.kind=='mortar':continue
            down=f.h-h
            if 0<down<.85:
                # Localised wet track directly below the actual socket/drain.
                w=gauss(u, f.u+.035*sin(h*17+self.var),.05+.14*down)
                sat=(1-sm(.30,.78,down))*(.48+.52*g)
                tone*=1- (.67 if f.kind=='drain' else .16)*w*sat
        if side==-1 and self.bio:
            t=(1-sm(self.bandtop(u)-.10,self.bandtop(u)+.13,h))*(.42+.58*g)
            return (tone*(1-.24*t),tone*(1-.06*t),tone*(1-.43*t))
        if side==-1 and chip>.017:
            return (tone*.97,tone*.86,tone*.73)
        return (tone,tone*.99,tone*.96)
    def qp(self,u,h,side):return P3(u,h,self.depth(u,h,side),side)
    def prepare_cracks(self):
        # Actual recessed cracks. A local source-space choice, never an
        # evaluation camera or world view. One sea and one deck-side notch
        # per type, placed away from apertures and high lamp/buoy mounts.
        # Near/far share endpoints and the same bend function; far has fewer
        # interior samples. The patch outer rect uses EXISTING face-grid cuts.
        targets=[
            [( .76,.42,.92, .10,-1),(-.77,.37,.69,-.10, 1)],
            [(-.75,.44,1.16,.18,-1),(1.90,.36,.69,-.10,1)],
            [( .90,.39,.99,-.17,-1),(-.10,.35,.69,.13,1)],
            [( .12,.35,.98,.14,-1),(-1.50,.34,.69,-.14,1)],
            [( .85,.43,1.02,-.14,-1),(-1.51,.37,.69,.11,1)],
            [(1.89,.43,.97,.11,-1),(-.77,.38,.69,-.18,1)],
        ][self.var]
        for ci,(u,h0,h1,du,side) in enumerate(targets):
            spec=self.find_crack_patch(u,h0,h1,du,side,ci)
            assert spec is not None,(self.name,self.far,'no safe crack patch',ci)
            self.cracks.append(spec)
    def find_crack_patch(self,u,h0,h1,du,side,ci):
        phase=self.var*1.79+ci*2.17
        ts=[0.,.25,.5,.75,1.] if self.far else [0.,.125,.25,.375,.5,.625,.75,.875,1.]
        # Alternate candidates only avoid existing structural openings.
        for offset in [0.,-.27,.27,-.54,.54,-.81,.81]:
            for shrink in [1.,.82,.66]:
                x=u+offset;top=h0+(h1-h0)*shrink
                points=[]
                for t in ts:
                    cx=x+du*t+.033*sin(pi*t)*sin(13.1*t+phase)+.016*sin(pi*t)*sin(29.3*t+phase)
                    hh=h0+(top-h0)*t
                    # Width and recess both taper into intact concrete at each tip.
                    tpr=sm(0.,.20,t)*(1-sm(.80,1.,t))
                    half=(.0041+.0014*sin(14.7*t+phase))*tpr
                    depth=(.013+.004*sin(10.8*t+phase))*tpr
                    points.append((cx,hh,half,depth))
                lo=min(q[0]-q[2] for q in points)-.022;hi=max(q[0]+q[2] for q in points)+.022
                left=[q for q in self.U if q<lo][-5:];right=[q for q in self.U if q>hi][:5]
                bottom=[q for q in self.H if q<h0-1e-5][-3:];upper=[q for q in self.H if q>top+1e-5][:3]
                options=[]
                for a in left:
                    for b in right:
                        anchors=[q for q in self.U if a+1e-5<q<b-1e-5]
                        if not anchors or b-a>2.9:continue
                        # Avoid flattening a proper form-work seam.
                        seams=[q for q in self.seams if a+.025<q<b-.025]
                        for c in bottom:
                            for d in upper:
                                if d-c>1.43:continue
                                if any(f.applies(side) and not (b<=f.rect[0]+1e-6 or a>=f.rect[1]-1e-6 or d<=f.rect[2]+1e-6 or c>=f.rect[3]-1e-6) for f in self.features):continue
                                if side==1 and d>1.21:continue
                                if any(z['side']==side and not (b<=z['rect'][0] or a>=z['rect'][1] or d<=z['rect'][2] or c>=z['rect'][3]) for z in self.cracks):continue
                                anchor=min(anchors,key=lambda q:abs(q-x))
                                cost=(b-a)*(d-c)+.10*abs(anchor-x)+.32*len(seams)
                                options.append((cost,(a,b,c,d),anchor))
                if options:
                    _,rect,anchor=min(options,key=lambda q:q[0])
                    return {'side':side,'rect':rect,'anchor':anchor,'points':points,'index':ci}
        return None
    def crack_contains(self,side,u,h):
        return any(q['side']==side and q['rect'][0]<u<q['rect'][1] and q['rect'][2]<h<q['rect'][3] for q in self.cracks)
    def crack_patch(self,spec):
        side=spec['side'];a,b,c,d=spec['rect'];anchor=spec['anchor'];points=spec['points']
        n=(side,0,0); eps=1e-9
        # Join an interior crack tip to a pre-existing grid vertex with a
        # zero-width, zero-depth cut; no T-junction or exterior notch.
        track=[(anchor,c,0.,0.)]+points+[(anchor,d,0.,0.)]
        left=[(u-w,h) for u,h,w,dep in track];right=[(u+w,h) for u,h,w,dep in track]
        us=[u for u in self.U if a-eps<=u<=b+eps];hs=[h for h in self.H if c-eps<=h<=d+eps]
        uleft=[u for u in us if u<=anchor+eps];uright=[u for u in us if u>=anchor-eps]
        # Simple polygons on either flank, cut through the ORIGINAL face,
        # not an overlay. Triangulate in 2D then sample the current depth/
        # continuous vertex colour at each actual mesh corner.
        lp=[(u,c) for u in uleft[:-1]]+left+[(u,d) for u in reversed(uleft[:-1])]+[(a,h) for h in reversed(hs[1:-1])]
        rp=right+[(u,d) for u in uright[1:]]+[(b,h) for h in reversed(hs[1:-1])]+[(u,c) for u in reversed(uright[1:])]
        def fill(poly):
            vec=[Vector((u,h,0.)) for u,h in poly]
            for tri in tessellate_polygon([vec]):
                pts=[(float(vec[q].x),float(vec[q].y)) if isinstance(q,int) else (float(q.x),float(q.y)) for q in tri]
                # The tessellator can emit a collinear boundary triangle
                # when an existing grid cut lies precisely on another edge.
                aa,bb,cc=pts
                if abs((bb[0]-aa[0])*(cc[1]-aa[1])-(bb[1]-aa[1])*(cc[0]-aa[0]))<1e-10:continue
                self.m.face([self.qp(u,h,side) for u,h in pts],C,[self.color(u,h,side) for u,h in pts],n)
        fill(lp);fill(rp)
        # Cross-section is V-shaped, with a narrow recessed actual bottom.
        # No overlaid decal, coplanar patch or black plane.
        bank_l=[];bank_r=[];floor_l=[];floor_r=[];bank_cl=[];bank_cr=[];floor_cols=[]
        for u,h,w,dep in track:
            bank_l.append(self.qp(u-w,h,side));bank_r.append(self.qp(u+w,h,side))
            floor_l.append(P3(u-w*.23,h,self.depth(u-w*.23,h,side)+dep,side))
            floor_r.append(P3(u+w*.23,h,self.depth(u+w*.23,h,side)+dep,side))
            cl=self.color(u-w,h,side);cr=self.color(u+w,h,side)
            bank_cl.append(cl);bank_cr.append(cr)
            # Single smooth scalar darkening; material's existing continuous
            # world-space grain/noise governs surface variation.
            t=sum(self.color(u,h,side))/3.;m=1-.37*sm(0.,.012,dep)
            floor_cols.append((t*m,t*m,t*m))
        for i in range(len(track)-1):
            j=i+1
            if track[i][2]<1e-7 and track[j][2]<1e-7:continue
            self.m.face([bank_l[i],bank_l[j],floor_l[j],floor_l[i]],C,[bank_cl[i],bank_cl[j],floor_cols[j],floor_cols[i]],n)
            self.m.face([floor_l[i],floor_l[j],floor_r[j],floor_r[i]],C,[floor_cols[i],floor_cols[j],floor_cols[j],floor_cols[i]],n)
            self.m.face([floor_r[i],floor_r[j],bank_r[j],bank_r[i]],C,[floor_cols[i],floor_cols[j],bank_cr[j],bank_cr[i]],n)
        # Use cross-section centreline coordinates as ray-probe contract.
        # Godot local z=u, y=h, x=side*(.46-depth). Probe shoulder within 2 cm.
        probe=[]
        for u,h,w,dep in points:
            if w<.001 or dep<.006:continue
            db=self.depth(u,h,side)
            probe.append({'side':side,'z':u,'y':h,'depth_m':dep,'width_m':2*w,'shoulder_depth_m':db,'center_x':side*(D-db-dep),'shoulder_z':u+.022})
        self.crack_reports.append({'side':side,'rect':spec['rect'],'probes':probe})
    def grid_face(self,side):
        m=self.m
        for i,(a,b) in enumerate(zip(self.U,self.U[1:])):
            for j,(c,d) in enumerate(zip(self.H,self.H[1:])):
                if any(f.applies(side) and f.contains((a+b)*.5,(c+d)*.5) for f in self.features) or self.crack_contains(side,(a+b)*.5,(c+d)*.5):continue
                points=[(a,c),(b,c),(b,d),(a,d)]
                m.face([self.qp(u,h,side) for u,h in points],C,[self.color(u,h,side) for u,h in points],(side,0,0))
        for f in self.features:
            if f.applies(side):self.feature(f,side)
        for q in self.cracks:
            if q['side']==side:self.crack_patch(q)
    def feature(self,f,side):
        a,b,c,d=f.rect
        eps=1e-7;us=[u for u in self.U if a-eps<=u<=b+eps];hs=[h for h in self.H if c-eps<=h<=d+eps]
        # The complete perimeter uses every face-grid edge vertex; no T junctions.
        bd=[(u,c) for u in us[:-1]]+[(b,h) for h in hs[:-1]]+[(u,d) for u in reversed(us[1:])]+[(a,h) for h in reversed(hs[1:])]
        raw=[atan2((h-f.h)/f.ry,(u-f.u)/f.rx) for u,h in bd]
        # Round mouths have independent radial tessellation, without multiplying
        # the whole face grid or creating T-junctions at the outer feature border.
        angles=[];anchor=[]
        for i,t in enumerate(raw):
            if i and t<raw[i-1]:t+=2*pi
            while angles and t<angles[-1]:t+=2*pi
            a0=t;t1=raw[(i+1)%len(raw)]
            while t1<=a0:t1+=2*pi
            anchor.append(len(angles))
            ct=max(1,math.ceil((t1-a0)/(pi/(3 if self.far else (5 if f.kind=='tie' else 7)))))
            angles.extend(a0+(t1-a0)*k/ct for k in range(ct))
        base=[self.qp(u,h,side) for u,h in bd]
        n=(side,0,0)
        def ring(radius,dep,irreg=0.0):
            points=[]
            for i,t in enumerate(angles):
                w=1.+irreg*(.65*sin(t*5+self.var)+.35*cos(t*9))
                u=f.u+f.rx*radius*w*cos(t);h=f.h+f.ry*radius*w*sin(t)
                points.append(P3(u,h,self.depth(u,h,side)+dep,side))
            return points
        def strip(p,q,col,mi=C):
            if p is not base:
                self.m.ringstrip(p,q,mi,col,lambda i,j:n);return
            # Exact colour continuity at the feature perimeter, even where
            # a patch overlaps a streak or a form seam. Not a rectangular decal.
            bc=[self.color(u,h,side) for u,h in bd]
            if len(p)==len(q):
                for i in range(len(p)):
                    j=(i+1)%len(p);self.m.face([p[i],p[j],q[j],q[i]],mi,[bc[i],bc[j],col,col],n)
                return
            for i,a0 in enumerate(anchor):
                j=(i+1)%len(anchor);a1=anchor[j] if j else len(q)
                self.m.face([p[i],p[j],q[a1%len(q)]],mi,[bc[i],bc[j],col],n)
                for k in range(a0,a1):
                    self.m.face([p[i],q[(k+1)%len(q)],q[k%len(q)]],mi,[bc[i],col,col],n)
        if f.kind=='mortar':
            # Rough-edged physical patch; chipped perimeter, hairline recess, intact fill.
            r0=ring(1.02,.009,.11);r1=ring(.94,.016,.12);r2=ring(.88,.004,.09);r3=ring(.42,.003,.10)
            strip(base,r0,(.77,.75,.71));strip(r0,r1,(.52,.50,.45));strip(r1,r2,(.91,.89,.83));strip(r2,r3,(.93,.91,.86))
            ctr=P3(f.u,f.h,self.depth(f.u,f.h,side)+.003,side)
            for i,q in enumerate(r3):
                self.m.face([q,r3[(i+1)%len(r3)],ctr],C,[(.93,.91,.86),(.93,.91,.86),(.95,.93,.88)],n)
        elif f.kind=='tie':
            r0=ring(1.11,.007,.07);r1=ring(.84,.026,.035);r2=ring(.68,.064 if not self.far else .045,.025)
            strip(base,r0,(.81,.79,.75));strip(r0,r1,(.58,.54,.48));strip(r1,r2,(.30,.28,.25))
            ctr=P3(f.u,f.h,self.depth(f.u,f.h,side)+(.074 if not self.far else .05),side)
            for i,q in enumerate(r2):self.m.face([q,r2[(i+1)%len(r2)],ctr],C,(.20,.19,.17),n)
        else:
            # Functional through-opening, abrasion at mouth, dark continuous pipe bore.
            r0=ring(1.08,.014,.055);r1=ring(.83,.045,.02)
            r2=[P3(f.u+f.rx*.76*cos(t),f.h+f.ry*.76*sin(t),.078,side) for t in angles]
            strip(base,r0,(.69,.65,.60));strip(r0,r1,(.43,.40,.36));strip(r1,r2,(.22,.21,.19))
            self.drain_rings[(id(f),side)]=r2
    def shell(self):
        for side in [-1,1]:self.grid_face(side)
        # Top and bottom meet the exact face edge samples; can be chipped inward without narrowing the solid envelope.
        for a,b in zip(self.U,self.U[1:]):
            for h,sgn in [(0.,-1),(HEIGHT,1)]:
                fa=self.qp(a,h,-1);fb=self.qp(b,h,-1);ba=self.qp(a,h,1);bb=self.qp(b,h,1)
                self.m.face([fa,fb,bb,ba],C,[self.color(a,h,-1),self.color(b,h,-1),self.color(b,h,1),self.color(a,h,1)],(0,0,sgn))
        for u,sgn in [(-HALF,1),(HALF,-1)]:
            for h,k in zip(self.H,self.H[1:]):
                self.m.face([self.qp(u,h,-1),self.qp(u,h,1),self.qp(u,k,1),self.qp(u,k,-1)],C,(.77,.75,.71),(0,sgn,0))
        for f in self.features:
            if f.kind!='drain':continue
            a=self.drain_rings[(id(f),-1)];b=self.drain_rings[(id(f),1)]
            assert len(a)==len(b)
            # Open tube interior normals face its center; no opaque dark disk, actual hole.
            for i in range(len(a)):
                j=(i+1)%len(a);mid=(V(a[i])+V(a[j]))*.5
                n=V((0.,-f.u-mid.y,f.h-mid.z))
                self.m.face([a[i],a[j],b[j],b[i]],C,(.21,.20,.19),n)
    def rebar(self):
        if not self.spall:return
        c,w,d=self.spall;m=self.m
        # Real oxidised ribbed steel remaining inside the lost sea-side arris.
        for h,l in [(1.425,.76),(1.474,.53)]:
            if self.var==5 and h>1.45:continue
            a=c-w*l;b=c+w*l;depth=.045 if self.var==1 else .040
            # Rod ends enter original concrete, central region remains exposed in cavity.
            m.rod(P3(a,h,depth),P3(b,h,depth),.0105,O,'8e5837',8 if not self.far else 5)
            if not self.far:
                for j in range(1,round((b-a)/.055)):
                    u=a+j*.055
                    if u>b-.015:break
                    m.rod(P3(u,h,depth),P3(u+.009,h,depth),.0135,O,'a06a42',7)
    def shell_barnacle(self,u,h,r,depth,salt):
        # Hollow calcareous conical body with irregular ridges and central aperture.
        m=self.m;ct=7 if self.far else 9;he=min(.020,depth-.003)
        if he<.004:return
        rings=[]
        for radius,rel in [(1.,0.),(.78,he*.55),(.47,he),(.24,he*.52)] if not self.far else [(1.,0.),(.52,he),(.22,he*.55)]:
            rings.append([P3(u+r*radius*(1+.13*sin(j*3.1+salt))*cos(2*pi*j/ct),h+r*radius*(1+.10*cos(j*2.2+salt))*sin(2*pi*j/ct),depth-rel) for j in range(ct)])
        colors=[['a19b83','c8c0a5','746b53'],['999681','b9b199','625f4d'],['aaa18a','c7baa0','847358']][salt%3]
        for i,(a,b) in enumerate(zip(rings,rings[1:])):
            for j in range(ct):
                k=(j+1)%ct;n=(-.45,-cos(2*pi*(j+.5)/ct),sin(2*pi*(j+.5)/ct))
                m.face([a[j],a[k],b[k],b[j]],B,shade(colors[min(i,2)],.82+.28*((j+salt)%3)/2),n)
        center=P3(u,h,depth-he*.33)
        for j in range(ct):m.face([rings[-1][j],rings[-1][(j+1)%ct],center],B,'4b463a',(-1,0,0))
    def algae_blade(self,u,h,depth,r,salt):
        # Folded short attached fronds; not flat billboards. All tips within envelope.
        m=self.m;ct=2 if self.far else 3
        for j in range(ct):
            a=(salt*.81+j*2.15)
            du=cos(a)*r;dh=sin(a)*r*.43+abs(r*.52);wid=r*.16
            p0=P3(u,h,depth);p1=P3(u+du*.38-wid,h+dh*.42,depth-.008);p2=P3(u+du*.40+wid,h+dh*.40,depth-.010)
            p3=P3(u+du*.76-wid*.75,h+dh*.78,max(.002,depth-.016));p4=P3(u+du*.79+wid*.62,h+dh*.75,max(.002,depth-.013));p5=P3(u+du,h+dh,max(.002,depth-.010))
            col=shade(['527547','647a40','3a6342'][j%3],.80+.30*((salt+j)%5)/4)
            for face in [[p0,p1,p2],[p1,p3,p4,p2],[p3,p5,p4]]:
                m.face(face,B,col,(-1,0,0));back=[(min(-.003,p[0]+.0012),p[1],p[2]) for p in face]
                m.face(back,B,shade(col,.75),(1,0,0))
    def crust(self):
        if not self.bio:return
        r=self.rand;count=(8 if self.var==5 else 12) if self.far else (54 if self.var==4 else 24);occupied=[]
        colonies=[u+r.uniform(-.24,.24) for u in [-2.75,-1.48,.02,1.57,2.69]]
        for t in range(count*9):
            if len(occupied)>=count:break
            u=clamp(r.choice(colonies)+r.gauss(0.,.23) if r.random()<.87 else r.uniform(-HALF,HALF),-HALF+.15,HALF-.15)
            h=r.uniform(.065,max(.086,min(.23,self.bandtop(u)-.055)))
            # Clustering derives solely from structural local coordinate and fixed variant seed.
            if noise(u,h,self.var)<.34:continue
            radius=r.uniform(.012,.038)
            if any(abs(u-a)<(radius+c)*1.02 and abs(h-b)<(radius+c)*1.02 for a,b,c in occupied):continue
            if any(f.applies(-1) and f.contains(u,h) for f in self.features):continue
            dep=self.depth(u,h,-1)
            if dep<.020:continue
            occupied.append((u,h,radius));self.shell_barnacle(u,h,radius,dep,t)
        for i in range((4 if self.var==5 else 6) if self.far else (22 if self.var==4 else 9)):
            u=clamp(r.choice(colonies)+r.gauss(0,.27),-HALF+.12,HALF-.12);h=r.uniform(.025,.095);rr=r.uniform(.030,.065)
            if noise(u,h,self.var+4)<.33:continue
            dep=self.depth(u,h,-1);self.algae_blade(u,h,dep,rr,i)
    def build(self):
        self.shell();self.rebar();self.crust()
        # Base and top are preserved on every alternative; all recession/additive details stay in the nominal bounding prism.
        assert all(-D-1e-6<=x<=D+1e-6 and -HALF-1e-6<=y<=HALF+1e-6 and -1e-6<=z<=HEIGHT+1e-6 for x,y,z in self.m.verts),(self.name,'bounds')
        return self.m.export(self.name+('_far' if self.far else '_near'))

def main():
    global MATERIALS
    bpy.ops.wm.read_factory_settings(use_empty=True);MATERIALS=mats()
    names=['cast_joint','spall_rebar','drain_stain','mortar_patch','marine_band','mixed_weather']
    stats={'nominal':{'x_width':WIDTH,'y_height':HEIGHT,'z_length':LENGTH,'front':'-X','base':'Y=0'},'variants':{}}
    baseline={'cast_joint':(4496,1138),'spall_rebar':(4784,998),'drain_stain':(3200,1450),'mortar_patch':(2918,1724),'marine_band':(4994,1118),'mixed_weather':(5558,1822)}
    for k,n in enumerate(names):
        stats['variants'][n]={}
        for far in (False,True):
            obj=Cast(n,k,far);count,materials=obj.build();lod='far' if far else 'near'
            print(n,lod,count,materials,flush=True)
            limit=min(6000,math.floor(baseline[n][1 if far else 0]*1.3))
            assert count<=limit and len(materials)<=3,(n,lod,count,materials,limit)
            stats['variants'][n][lod]={'triangles':count,'baseline_triangles':baseline[n][1 if far else 0],'limit':limit,'materials':materials,'cracks':obj.crack_reports}
    (OUT/'asset_metrics.json').write_text(json.dumps(stats,indent=2)+'\n',encoding='utf8')
if __name__=='__main__':main()
