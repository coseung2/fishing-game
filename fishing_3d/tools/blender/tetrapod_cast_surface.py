"""Detail exact PR293 current tetrapods without moving any existing vertices.

Blender 4.3+: blender -b -t 4 --factory-startup --python tetrapod_cast_surface.py -- --baseline ORIGINAL.glb --out NEW.glb --report report.json
Input must be the f565a90 weathered LFS bytes; output can replace the existing asset path.
No external models, textures, or random scene state. Color RGBA masks stay valid.
UV.x role per triangle: concrete=0, shell=.5, weed=1. Marine vertices are
separate closed relief components; shader enforces actual world-height clipping.
"""
import bpy, math, json, struct, hashlib, pathlib, random, sys, argparse
from mathutils import Vector
from collections import Counter
P=argparse.ArgumentParser()
for k in ('baseline','out','report'): P.add_argument('--'+k,type=pathlib.Path,required=True)
args=P.parse_args(sys.argv[sys.argv.index('--')+1:])
BASE_SHA='cf59e942ec8e7ae973c7ea09881a5264ed0fb454328b6b0ee4c2de9bc1a11326'
raw=args.baseline.read_bytes()
assert hashlib.sha256(raw).hexdigest()==BASE_SHA, 'baseline must be exact active PR293 LFS object; keep a copy before replacing'
bpy.ops.wm.read_factory_settings(use_empty=True)
DIRS=[Vector((x,-z,y)).normalized() for x,y,z in ((0,1,0),(.943,-.333,0),(-.471,-.333,.816),(-.471,-.333,-.816))]
FRAMES=[(d,d.orthogonal().normalized(),d.cross(d.orthogonal().normalized()).normalized()) for d in DIRS]
size=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+size]);binary=raw[28+size:]
def access(i):
    x=j['accessors'][i];v=j['bufferViews'][x['bufferView']]
    k={5123:'H',5125:'I',5126:'f'}[x['componentType']];w={'SCALAR':1,'VEC3':3,'VEC4':4}[x['type']]
    fmt='<'+k*w;stride=v.get('byteStride',struct.calcsize(fmt));start=v.get('byteOffset',0)+x.get('byteOffset',0)
    rows=[struct.unpack_from(fmt,binary,start+stride*q) for q in range(x['count'])]
    return [tuple(c/65535 for c in row) for row in rows] if x.get('normalized') else rows
def smooth(a,b,x):
    t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
def lerp(a,b,t):return tuple(x+(y-x)*t for x,y in zip(a,b))
def area(a,b,c):return (b-a).cross(c-a).length*.5
def leg(p):return max(range(4),key=lambda i:p.dot(DIRS[i]))
def orient(f,points,expect):
    a,b,c=[points[q] for q in f]
    return f if (b-a).cross(c-a).dot(expect)>0 else (f[0],f[2],f[1])
def polygon_tri(poly,pts):
    if len(poly)==3:return [tuple(poly)]
    assert len(poly)==4
    a,b,c,d=poly
    opts=[[(a,b,c),(a,c,d)],[(a,b,d),(b,c,d)]]
    return max(opts,key=lambda fs:min(area(*(pts[q] for q in f)) for f in fs))
class Detail:
    def __init__(self,prim,lod,variant):
        at=prim['attributes'];self.p=[Vector((x,-z,y)) for x,y,z in access(at['POSITION'])]
        self.c=access(at['COLOR_0']);self.role=[0.]*len(self.p)
        ids=[x[0] for x in access(prim['indices'])];self.f=[tuple(ids[q:q+3]) for q in range(0,len(ids),3)]
        self.oldpts=len(self.p);self.oldtris=len(self.f);self.budget=math.floor(self.oldtris*1.3);self.lod=lod
        self.min=[min(v[i] for v in self.p) for i in range(3)];self.max=[max(v[i] for v in self.p) for i in range(3)]
        self.tips=[max(v.dot(d) for v in self.p) for d in DIRS]
        self.rng=random.Random(682019+variant*711+{'near':0,'mid':103,'far':201}[lod]);self.variant=variant
        self.info={'seams':0,'seam_center_vertices':0,'pore_count':0,'aggregate_pockets':0,'shells':0,'weed_blades':0,'body_original_vertices':self.oldpts}
    def inside_envelope(self,p,tol=1.e-7):
        return all(self.min[i]-tol<=p[i]<=self.max[i]+tol for i in range(3)) and all(p.dot(d)<=t+tol for d,t in zip(DIRS,self.tips))
    def add(self,p,c,role=0.):
        k=len(self.p);self.p.append(p);self.c.append(tuple(c));self.role.append(role);return k
    def plane(self,d,radial,tangent,offset):
        # Mark intersections only on one positive radial side of this leg.
        # Adjacent triangles also split any marked shared edge, even when not
        # themselves in the seam zone: no T-junctions.
        v=[p.dot(tangent)-offset for p in self.p];edges={}
        for f in self.f:
            a,b,c=[self.p[q] for q in f];m=(a+b+c)/3
            if leg(m)!=max(range(4),key=lambda q:d.dot(DIRS[q])) or not .35<m.dot(d)<1.11 or m.dot(radial)<.10:continue
            for x,y in zip(f,(f[1],f[2],f[0])):
                if v[x]*v[y]>=0:continue
                t=v[x]/(v[x]-v[y])
                # Avoid pathological micro triangles around an existing point.
                if not .018<t<.982:continue
                key=tuple(sorted((x,y)))
                if key not in edges:edges[key]=(x,y,t)
        if not edges:return []
        new={}
        for key,(x,y,t) in edges.items():new[key]=self.add(self.p[x].lerp(self.p[y],t),lerp(self.c[x],self.c[y],t))
        out=[]
        for f in self.f:
            ring=[];cuts=[]
            for x,y in zip(f,(f[1],f[2],f[0])):
                ring.append(x)
                q=new.get(tuple(sorted((x,y))))
                if q is not None: cuts.append(len(ring));ring.append(q)
            if not cuts:out.append(f)
            elif len(cuts)==1:
                k=cuts[0];r=ring[k:]+ring[:k];out.extend([(r[0],r[1],r[2]),(r[0],r[2],r[3])])
            else:
                assert len(cuts)==2
                a,b=cuts;out.extend(polygon_tri(ring[a:b+1],self.p));out.extend(polygon_tri(ring[b:]+ring[:a+1],self.p))
        self.f=out
        return list(new.values())
    def seams(self,reserve):
        # Narrow form mould parting groove; smooth tapered endpoints.
        # Body original vertices remain unchanged (exact support envelope).
        for k in range(4):
            if self.lod=='far':break
            if self.lod=='mid' and k in (1,3):continue
            d,a,b=FRAMES[k];phi=(k*.39+self.variant*.67+.64)%math.tau
            radial=a*math.cos(phi)+b*math.sin(phi);tan=d.cross(radial).normalized()
            p0=len(self.p);oldf=self.f[:]
            half=.009 if self.lod=='near' else .013
            self.plane(d,radial,tan,-half);self.plane(d,radial,tan,half)
            centers=self.plane(d,radial,tan,0.)
            if len(self.f)>self.budget-reserve or len(centers)<3:
                self.p=self.p[:p0];self.c=self.c[:p0];self.role=self.role[:p0];self.f=oldf;continue
            for i in centers:
                p=self.p[i];t=p.dot(d);f=smooth(.39,.55,t)*(1-smooth(.98,1.09,t))
                # Intermittent worn flash: not a hard unbroken black line.
                f*=.65+.35*math.sin(t*24+k+self.variant)**2
                v=p-radial*(.009*f)
                if self.inside_envelope(v):self.p[i]=v
                r,g,b,a=self.c[i];self.c[i]=(r*(1-.09*f),g*(1-.09*f),b,a)
            self.info['seams']+=1;self.info['seam_center_vertices']+=len(centers)
    def candidates(self):
        fs=[]
        for i,f in enumerate(self.f):
            a,b,c=[self.p[q] for q in f];m=(a+b+c)/3.;ar=area(a,b,c)
            sides=[(b-a).length,(c-b).length,(a-c).length]
            inc=2*ar/max(sum(sides),1e-9)
            if inc<.005 or ar<.00015:continue
            l=leg(m);t=m.dot(DIRS[l])
            if t<.43 or t>1.105:continue
            fs.append((i,l,inc,ar,m))
        return fs
    def pockets(self,limit,marine_reserve):
        # Sample surface faces by geometry and distribute between all four arms.
        # Each cavity replaces a triangle with a real, closed recessed patch;
        # surrounding edges remain identical, alpha interpolates from baseline.
        cand=self.candidates();rng=self.rng;ranks=[]
        for i,k,inc,ar,m in cand:
            intact=sum(self.c[q][1] for q in self.f[i])/3.
            ranks.append((rng.random()*(.4+.6*min(1,inc/.018))*(1.25-.45*intact),i,k,inc))
        ranks.sort(reverse=True)
        pool={i:(k,inc) for _,i,k,inc in ranks};new={};used={};counts=Counter()
        def make(i,inc,kind):
            f=self.f[i];v=[self.p[q] for q in f];co=[self.c[q] for q in f]
            n=(v[1]-v[0]).cross(v[2]-v[0]).normalized()
            w=[.28+rng.random()*.12 for _ in range(3)];su=sum(w);w=[x/su for x in w]
            m=sum((v[q]*w[q] for q in range(3)),Vector())
            # Six directions alternate corner and edge-midpoint. The inner
            # vertices are barycentric, not a texture/noise-only effect.
            def blend(q):return tuple(sum(co[k][channel]*q[k] for k in range(3)) for channel in range(4))
            target=(rng.uniform(.008,.017) if kind=='pore' else rng.uniform(.017,.035))*(1 if self.lod=='near' else 1.16)
            inner=[];circle=[]
            for z in range(6):
                a=z//2;b=(a+1)%3
                edge=[0.,0.,0.];edge[a]=1. if z%2==0 else .5
                if z%2:edge[b]=.5
                e=sum((v[q]*edge[q] for q in range(3)),Vector())
                ratio=min(.70,target/max((e-m).length,.0001))*rng.uniform(.78,1.14)
                q=[w[k]*(1-ratio)+edge[k]*ratio for k in range(3)]
                pos=sum((v[k]*q[k] for k in range(3)),Vector())
                circle.append((pos,q));inner.append(self.add(pos,blend(q)))
            out=[]
            for a in range(3):
                b=(a+1)%3;i0=2*a;i1=(i0+1)%6;i2=(i0+2)%6
                out.extend([(f[a],f[b],inner[i1]),(f[b],inner[i2],inner[i1]),(f[a],inner[i1],inner[i0])])
            depth=(rng.uniform(.006,.012) if kind=='pore' else rng.uniform(.009,.019))
            depth=min(depth,target*.78)
            if kind=='pore':
                cc=list(blend(w));cc[0]*=.75;cc[1]*=.72
                p=m-n*depth
                if not self.inside_envelope(p):p=m
                center=self.add(p,cc)
                for z in range(6):out.append((inner[z],inner[(z+1)%6],center))
            else:
                bottom=[]
                for pos,q in circle:
                    qw=[w[k]*.47+q[k]*.53 for k in range(3)]
                    raw=sum((v[k]*qw[k] for k in range(3)),Vector());p=raw-n*depth*rng.uniform(.75,1.13)
                    if not self.inside_envelope(p):p=raw
                    cc=list(blend(qw));cc[0]*=rng.uniform(.73,.92);cc[1]*=rng.uniform(.46,.69)
                    bottom.append(self.add(p,cc))
                # A small central exposed stone rises *inside* the recess.
                cc=list(blend(w));cc[0]*=.91;cc[1]*=.54
                p=m-n*depth*.40
                if not self.inside_envelope(p):p=m
                center=self.add(p,cc)
                for z in range(6):
                    k=(z+1)%6
                    out.extend([(inner[z],inner[k],bottom[k]),(inner[z],bottom[k],bottom[z]),(bottom[z],bottom[k],center)])
            return out
        budget=self.budget-marine_reserve;usedtris=len(self.f)
        for _,i,k,inc in ranks:
            if len(new)>=limit or usedtris+14>budget:break
            if counts[k]>min(counts.get(z,0) for z in range(4))+3:continue
            kind='aggregate' if (inc>.011 and self.info['aggregate_pockets']<max(4,limit//3) and rng.random()<.58) else 'pore'
            extra=26 if kind=='aggregate' else 14
            if usedtris+extra>budget:continue
            new[i]=make(i,inc,kind);usedtris+=extra;counts[k]+=1
            self.info['aggregate_pockets' if kind=='aggregate' else 'pore_count']+=1
        self.f=[g for i,f in enumerate(self.f) for g in new.get(i,[f])]
    def marine(self,ns,nw):
        # Separate CLOSED physical relief. Marker stays constant per triangle.
        # All original placement, rotation & scale are untouched; world height
        # is evaluated per fragment by the existing material override.
        candidates=self.candidates();self.rng.shuffle(candidates)
        rng=self.rng;counts=Counter();anchors=[]
        def append_shape(vs,fs,role,expect):
            if not all(self.inside_envelope(p) for p in vs):return False
            if len(self.f)+len(fs)>self.budget:return False
            start=len(self.p)
            # Base colour masks remain conventional; shader role bypasses mineral.
            for p in vs:self.add(p,(.9,.7,1.,.5),role)
            # orient closed geometry with signed volume (surface order below).
            vol=sum(vs[a].dot(vs[b].cross(vs[c])) for a,b,c in fs)
            if vol<0:fs=[(a,c,b) for a,b,c in fs]
            self.f.extend(tuple(start+q for q in f) for f in fs)
            return True
        # Evenly distributed tiny clusters; actual visible low band picked
        # by shader for every arbitrary transformed instance.
        for i,k,inc,ar,m in candidates:
            if counts['shell']>=ns and counts['weed']>=nw:break
            if inc<.011 or any((m-p).length<.052 for p in anchors):continue
            vs0=[self.p[q] for q in self.f[i]]
            if any(self.role[q]!=0 for q in self.f[i]):continue
            n=(vs0[1]-vs0[0]).cross(vs0[2]-vs0[0]).normalized()
            a=n.orthogonal().normalized();b=n.cross(a).normalized()
            kind='shell' if counts['shell']<ns and (counts['weed']>=nw or rng.random()<.76) else 'weed'
            if kind=='shell':
                sides=5 if self.lod=='near' else 4
                rad=min(inc*.57,rng.uniform(.005,.013));h=rad*rng.uniform(.49,.76)
                v=[]
                for z in range(sides):
                    th=z*math.tau/sides
                    radial=(a*math.cos(th)+b*math.sin(th))*rad*rng.uniform(.88,1.10)
                    v.append(m+radial-n*.0015)
                for z in range(sides):
                    th=z*math.tau/sides
                    v.append(m+(a*math.cos(th)+b*math.sin(th))*rad*.55+n*h)
                v.extend([m+n*h*.22,m-n*.0025])
                fs=[]
                for z in range(sides):
                    q=(z+1)%sides
                    fs.extend([(z,q,sides+q),(z,sides+q,sides+z),(sides+z,sides+q,2*sides),(q,z,2*sides+1)])
                ok=append_shape(v,fs,.5,n)
            else:
                # Bent tapered closed blade, not a billboard; no floating caps.
                width=min(.008,inc*.5);length=rng.uniform(.025,.055)
                tip=n*length+a*length*.47;root=m-n*.0015
                v=[root+b*width*.45,root-b*width*.45,root+n*.004,
                   m+tip*.48+b*width,m+tip*.48-b*width,m+tip*.48+n*.0035,m+tip]
                fs=[(0,2,1),(0,1,4),(0,4,3),(1,2,5),(1,5,4),(2,0,3),(2,3,5),(3,4,6),(4,5,6),(5,3,6)]
                ok=append_shape(v,fs,1.,n)
            if ok:counts[kind]+=1;anchors.append(m)
        self.info['shells']=counts['shell'];self.info['weed_blades']=counts['weed']
    def mesh(self,name):
        assert len(self.f)<=self.budget
        assert all(self.inside_envelope(p,2.e-6) for p in self.p)
        # Face winding and exterior remain preserved. Test exact welded topology.
        edges=Counter(tuple(sorted((a,b))) for f in self.f for a,b in zip(f,(f[1],f[2],f[0])))
        assert all(c==2 for c in edges.values()),(name,Counter(edges.values()))
        ar=[area(*(self.p[q] for q in f)) for f in self.f];assert min(ar)>1e-12,(name,min(ar))
        assert all(len({self.role[q] for q in f})==1 for f in self.f)
        mesh=bpy.data.meshes.new(name);mesh.from_pydata(self.p,[],self.f);mesh.update()
        col=mesh.color_attributes.new(name='Col',type='FLOAT_COLOR',domain='POINT')
        col.data.foreach_set('color',[a for c in self.c for a in c]);mesh.color_attributes.active_color=col
        uv=mesh.uv_layers.new(name='GrowthRole')
        for p in mesh.polygons:
            p.use_smooth=True
            for l in p.loop_indices:uv.data[l].uv=(self.role[mesh.loops[l].vertex_index],0.)
        ob=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(ob)
        self.info.update(name=name,triangles=len(self.f),original_triangles=self.oldtris,budget=self.budget,body_triangles=sum(self.role[f[0]]==0 for f in self.f),growth_triangles=sum(self.role[f[0]]!=0 for f in self.f),min_face_area=min(ar),original_vertices_untouched=self.oldpts)
        return ob
meshes=[];report=[]
for node in j['nodes']:
    name=node['name'];_,var,lod=name.split('_');v=int(var)
    obj=Detail(j['meshes'][node['mesh']]['primitives'][0],lod,v)
    cfg={'near':(30,6,44),'mid':(8,3,14),'far':(2,1,4)}[lod]
    ns,nw,limit=cfg;marine_reserve=ns*(20 if lod=='near' else 16)+nw*10
    # Seam budget reserves a meaningful population of recesses as well as growth.
    obj.seams(marine_reserve+min(450 if lod=='near' else 150,limit*14))
    obj.pockets(limit,marine_reserve)
    obj.marine(ns,nw)
    meshes.append(obj.mesh(name));report.append(obj.info);print('DETAIL',obj.info,flush=True)
bpy.ops.object.select_all(action='DESELECT')
for o in meshes:o.select_set(True)
bpy.context.view_layer.objects.active=meshes[0]
args.out.parent.mkdir(parents=True,exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(args.out),export_format='GLB',use_selection=True,export_yup=True,export_tangents=False,export_texcoords=True,export_materials='NONE',export_vertex_color='ACTIVE',export_all_vertex_colors=True)
args.report.write_text(json.dumps({'baseline_sha256':BASE_SHA,'blender':bpy.app.version_string,'meshes':report,'glb_sha256':hashlib.sha256(args.out.read_bytes()).hexdigest()},indent=2))
