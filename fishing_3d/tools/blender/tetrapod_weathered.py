"""Solbaram armour: cast concrete, rim knock-offs and smooth weather masks.

Based on the geometry/profile in fishing_3d/tools/blender/tetrapod.py @
cae150cde4bcef0521b7d246551e22ef9df87689. All shapes are original procedural
derivatives of that project's authored model. No external textures/models.
Blender 4.3.2+, run:
  blender -b -t 4 --factory-startup --python tetrapod_weathered.py -- \
    --out /path/harbour_tetrapod_weathered.glb --report /path/mesh.json \
    --preview-dir /path/previews
Outputs local-origin Y-up glTF meshes. COLOR_0: R shelter AO, G intact surface,
B cap mask, A broad stain intensity. The in-game material uses continuous
world noise to soften the stain boundary; alpha is a mask, not transparency.
"""
import argparse, bpy, bmesh, math, os, random, sys, json, hashlib
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree
from collections import Counter

CLI = argparse.ArgumentParser()
CLI.add_argument("--out", required=True)
CLI.add_argument("--report", required=True)
CLI.add_argument("--preview-dir")
CLI.add_argument("--no-preview", action="store_true")
args = CLI.parse_args(sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
# Godot Y-up (x,y,z) -> Blender Z-up (x,-z,y), the pinned generator convention.
DIRS = [Vector((x,-z,y)).normalized() for x,y,z in
        ((0,1,0),(.943,-.333,0),(-.471,-.333,.816),(-.471,-.333,-.816))]
FRAMES = [(d,d.orthogonal().normalized()) for d in DIRS]
FRAMES = [(d,a,d.cross(a).normalized()) for d,a in FRAMES]
# Match the shipped Blender mesh's actual taper, not a new terrain/world size.
PROFILE = [(0,.43),(.36,.398),(.74,.350),(1.055,.288),(1.085,.275),(1.12,.228)]
SIDES = 64
LOD_BUDGETS = {"near":5600,"mid":1800,"far":560}
SEEDS = (57413,57437,57469)
NAMES = ("worn-rims","single-impact","paired-chips")
def clamp(v,a=0.0,b=1.0): return max(a,min(b,v))
def ss(a,b,x):
    t=clamp((x-a)/(b-a))
    return t*t*(3-2*t)
def angular(a,b): return (a-b+math.pi)%math.tau-math.pi
def n3(p): return noise.noise_vector(p)[0]
def tris(mesh):
    mesh.calc_loop_triangles()
    return len(mesh.loop_triangles)
def bbox(mesh):
    # Return Godot local axes, independent of any review-camera transform.
    coords=[(v.co.x,v.co.z,-v.co.y) for v in mesh.vertices]
    lo=[min(c[i] for c in coords) for i in range(3)]
    hi=[max(c[i] for c in coords) for i in range(3)]
    return dict(min=lo,max=hi,size=[hi[i]-lo[i] for i in range(3)])
def manifold(mesh):
    bm=bmesh.new(); bm.from_mesh(mesh)
    bad=sum(1 for e in bm.edges if not e.is_manifold)
    deg=sum(1 for p in bm.faces if p.calc_area()<=1e-10)
    # Closed shell must be connected, not four overlapping primitive meshes.
    remaining=set(bm.verts); components=0
    while remaining:
        components+=1
        q=[remaining.pop()]
        while q:
            v=q.pop()
            for e in v.link_edges:
                k=e.other_vert(v)
                if k in remaining: remaining.remove(k);q.append(k)
    vol=bm.calc_volume(signed=True)
    bm.free()
    return dict(nonmanifold_edges=bad,degenerate_faces=deg,components=components,volume=vol)
def activate(o):
    bpy.ops.object.select_all(action="DESELECT");o.select_set(True)
    bpy.context.view_layer.objects.active=o
def ring_leg(d,a,b):
    bm=bmesh.new()
    rings=[[bm.verts.new(d*t+(a*math.cos(math.tau*k/SIDES)+b*math.sin(math.tau*k/SIDES))*r)
            for k in range(SIDES)] for t,r in PROFILE]
    for r,s in zip(rings,rings[1:]):
        for k in range(SIDES): bm.faces.new((r[k],r[(k+1)%SIDES],s[(k+1)%SIDES],s[k]))
    bm.faces.new(rings[0]);bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    me=bpy.data.meshes.new("cast-leg");bm.to_mesh(me);bm.free()
    ob=bpy.data.objects.new("cast-leg",me);bpy.context.collection.objects.link(ob)
    return ob
def raw_cast():
    parts=[ring_leg(*f) for f in FRAMES]
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:p.select_set(True)
    bpy.context.view_layer.objects.active=parts[0];bpy.ops.object.join()
    ob=bpy.context.object;ob.name="cast-unweathered"
    rem=ob.modifiers.new("single closed cast", "REMESH");rem.mode="VOXEL";rem.voxel_size=.0125
    bpy.ops.object.modifier_apply(modifier=rem.name)
    sm=ob.modifiers.new("barely soften casting", "SMOOTH");sm.factor=.42;sm.iterations=1
    bpy.ops.object.modifier_apply(modifier=sm.name)
    bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(ob.data);bm.free()
    ob.data.update();return ob
def damage_recipe(v,seed):
    rng=random.Random(seed)
    # Major plane scars: each different leg and rim sector, never whole-leg cut.
    major=(
        [(0,.86,.026),(2,3.35,.022),(3,5.3,.028)],
        [(1,2.35,.075),(3,.45,.030)],
        [(0,4.48,.065),(2,1.32,.082),(3,3.72,.030)],
    )[v]
    cuts=[[] for _ in DIRS]
    for k,(d,a,b) in enumerate(FRAMES):
        for _ in range(2):
            theta=rng.uniform(0,math.tau)
            major=[*major,(k,theta,rng.uniform(.010,.020))]
    for k,theta,depth in major:
        d,a,b=FRAMES[k];out=a*math.cos(theta)+b*math.sin(theta)
        normal=(d*.70+out*.72).normalized()
        # at bevel/flat face arris of the pinned taper.
        thresh=(d*1.096+out*.255).dot(normal)-depth
        cuts[k].append((normal,thresh,depth))
    spalls=[[] for _ in DIRS]
    for k in range(4):
        # few localized irregular recesses, plus tiny round casting voids
        for j in range(2+v):
            spalls[k].append((rng.uniform(.60,.92),rng.uniform(0,math.tau),
                              rng.uniform(.045,.095),rng.uniform(.13,.26),
                              rng.uniform(.009,.020)*(1+.20*v)))
        for j in range(5):
            spalls[k].append((rng.uniform(.46,1.05),rng.uniform(0,math.tau),
                              rng.uniform(.010,.023),rng.uniform(.035,.085),
                              rng.uniform(.003,.007)))
    return cuts,spalls
def weather_cast(base,variant,seed):
    ob=base.copy();ob.data=base.data.copy();ob.name=f"weathered-raw-{variant}"
    bpy.context.collection.objects.link(ob)
    me=ob.data;normals=[v.normal.copy() for v in me.vertices]
    off=Vector((seed*.017,seed*.031,seed*.059));cuts,spalls=damage_recipe(variant,seed)
    mask=me.color_attributes.new(name="Col",type="FLOAT_COLOR",domain="POINT")
    arr=[]
    for i,vert in enumerate(me.vertices):
        p=vert.co.copy();normal=normals[i]
        leg=max(range(4),key=lambda k:p.dot(DIRS[k]));d,a,b=FRAMES[leg]
        t=p.dot(d);rad=(p-d*t).length;theta=math.atan2(p.dot(b),p.dot(a))
        side=ss(.38,.56,t)*(1-ss(1.03,1.12,t))
        # Gentle, mould-following surface only; no swelling/shrinking full unit.
        shift=(.0035*n3(p*3.3+off)+.0018*n3(p*15+off))*side
        seam_dist=min(abs(angular(theta,leg*.46+variant*.78+j*math.tau/3)) for j in range(3))*max(rad,.02)
        shift+=.0038*math.exp(-(seam_dist/.0075)**2)*side*ss(-.35,.4,n3(p*6+off))
        # Worn arrises. Narrow longitudinal seams are real, but subtle.
        rim=math.exp(-((t-1.09)/.045)**2)*ss(.16,.25,rad)
        shift-=rim*(.004+.004*ss(-.5,.7,n3(p*12+off)))
        frac=0.
        for center,phi,ht,hw,depth in spalls[leg]:
            # irregular concave pocket in the existing cast surface.
            dd=((t-center)/ht)**2+(angular(theta,phi)/hw)**2
            pocket=math.exp(-dd*1.8)*(.86+.14*n3(p*30+off))
            if pocket>.008:
                shift-=depth*pocket
                frac=max(frac,clamp(pocket*depth/.014))
        p+=normal*shift
        if t>.78:
            for nn,at,depth in cuts[leg]:
                over=p.dot(nn)-at
                if over>0:
                    # recess by projecting onto rough fracture plane; small
                    # relief retains aggregate irregularity, not spikes.
                    relief=.0017*n3(p*42+off)*ss(0,.012,over)
                    p-=nn*(over+relief)
                    frac=max(frac,ss(0,.012,over))
        vert.co=p
        # cap B=0 only near flat ends; leave B=1 on body. G is a continuous
        # intact-to-exposed aggregate mask; R filled after each LOD decimation.
        t2=p.dot(d)
        cap=1-ss(1.09,1.112,t2)
        # Low spatial frequency stain mask (A), not baked colour boundaries.
        # Shader adds continuous world-space noise before mapping colour.
        broad=.5+.5*n3(p*1.9+off*1.3)
        runoff=.5+.5*n3(Vector((p.x*4,p.y*4,p.z*.9))+off*.7)
        stain=clamp(.17+.64*broad+.10*runoff-.10*frac)
        arr.extend((1.,1.-.67*frac,cap,stain))
    mask.data.foreach_set("color",arr)
    me.color_attributes.active_color=mask
    me.update()
    bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free()
    return ob
def fill_ao(me):
    # Cosine-weighted hemisphere openings. Use real surface occlusion; all
    # masks remain continuous so coarse LODs don't get triangle islands.
    me.update();col=me.color_attributes.get("Col")
    tree=BVHTree.FromPolygons([v.co for v in me.vertices],[tuple(f.vertices) for f in me.polygons])
    rays=[Vector((math.cos(q*2.399963)*math.sqrt(1-z*z),math.sin(q*2.399963)*math.sqrt(1-z*z),z))
          for q in range(12) for z in ((q+.5)/12,)]
    for i,v in enumerate(me.vertices):
        n=v.normal.normalized();e=n.orthogonal().normalized();f=n.cross(e)
        op=0.
        for r in rays:
            w=e*r.x+f*r.y+n*r.z
            hit=tree.ray_cast(v.co+n*.008,w,.70)
            op+=r.z*(1. if hit[0] is None else clamp(hit[3]/.70)**.7)
        c=col.data[i].color
        col.data[i].color=(.48+.52*op/sum(r.z for r in rays),c[1],c[2],c[3])
def make_lod(raw,variant,lod):
    ob=raw.copy();ob.data=raw.data.copy();ob.name=f"weathered_{variant}_{lod}"
    ob.data.name=ob.name;bpy.context.collection.objects.link(ob);activate(ob)
    dm=ob.modifiers.new("budget collapse","DECIMATE")
    dm.ratio=min(1.,(LOD_BUDGETS[lod]-8)/tris(ob.data));dm.use_collapse_triangulate=True
    bpy.ops.object.modifier_apply(modifier=dm.name)
    for p in ob.data.polygons:p.use_smooth=True
    ob.data.update();fill_ao(ob.data)
    return ob
def metric(ob):
    me=ob.data;co=me.color_attributes.get("Col")
    rgbs=[list(x.color) for x in co.data]
    return {"name":ob.name,"tris":tris(me),"verts":len(me.vertices),
            "materials":len(me.materials),"bbox":bbox(me),"topology":manifold(me),
            "matrix_world":[list(x) for x in ob.matrix_world],
            "mask_min":[min(x[i] for x in rgbs) for i in range(4)],
            "mask_max":[max(x[i] for x in rgbs) for i in range(4)],
            "fracture_vertices":sum(x[1]<.82 for x in rgbs),
            "pose_origin":[0,0,0]}
base=raw_cast();base_box=bbox(base.data);base_top=manifold(base.data)
print("BASE",base_box,base_top,flush=True)
models=[];metrics=[];full=[]
for v,seed in enumerate(SEEDS):
    raw=weather_cast(base,v,seed)
    full.append({"variant":v,"seed":seed,"description":NAMES[v],"bbox":bbox(raw.data),"raw_tris":tris(raw.data),"topology":manifold(raw.data)})
    for lod in LOD_BUDGETS:
        ob=make_lod(raw,v,lod);m=metric(ob);models.append(ob);metrics.append(m)
        print("MODEL",m["name"],m["tris"],m["bbox"],m["topology"],m["mask_min"],m["mask_max"],flush=True)
    bpy.data.objects.remove(raw,do_unlink=True)
bpy.data.objects.remove(base,do_unlink=True)
# GLB contains only mesh variants, no cameras, collisions, transforms, branding,
# or texture licenses. Native HarbourTetraWeathered shader is material override.
bpy.ops.object.select_all(action="DESELECT")
for model in models:model.select_set(True)
bpy.context.view_layer.objects.active=models[0]
os.makedirs(os.path.dirname(os.path.abspath(args.out)),exist_ok=True)
bpy.ops.export_scene.gltf(filepath=args.out,export_format="GLB",use_selection=True,
                          export_yup=True,export_tangents=False,export_texcoords=False,
                          export_materials="NONE",export_vertex_color="ACTIVE",
                          export_all_vertex_colors=True)
report={"baseline_commit":"cae150cde4bcef0521b7d246551e22ef9df87689","blender":bpy.app.version_string,
        "profile":PROFILE,"baseline_reconstructed_bbox":base_box,"baseline_topology":base_top,
        "lod_budgets":LOD_BUDGETS,"variants":full,"meshes":metrics,
        "glb_sha256":hashlib.sha256(open(args.out,"rb").read()).hexdigest()}
with open(args.report,"w") as f:json.dump(report,f,indent=2)
assert all(m["tris"]<=LOD_BUDGETS[m["name"].rsplit("_",1)[1]] and m["materials"]<=3 for m in metrics)
assert all(m["topology"]["nonmanifold_edges"]==0 and m["topology"]["components"]==1 and m["topology"]["degenerate_faces"]==0 for m in metrics)
print("GEOMETRY_OK",flush=True)
if args.preview_dir and not args.no_preview:
    # Neutral studio review: procedural material approximates the game's
    # concrete scan, RGB mask interpreted as shader channels, not raw RGB.
    os.makedirs(args.preview_dir,exist_ok=True)
    scene=bpy.context.scene;scene.render.engine="CYCLES";scene.cycles.samples=32;scene.cycles.use_denoising=False
    scene.render.resolution_x=600;scene.render.resolution_y=600;scene.render.resolution_percentage=100
    scene.view_settings.view_transform="AgX"
    world=bpy.data.worlds.new("Grey sky");world.use_nodes=True
    world.node_tree.nodes["Background"].inputs[0].default_value=(.42,.48,.54,1)
    world.node_tree.nodes["Background"].inputs[1].default_value=.58;scene.world=world
    mat=bpy.data.materials.new("Studio concrete (review only)");mat.use_nodes=True
    nt=mat.node_tree;nodes=nt.nodes;links=nt.links;bs=nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value=.88
    col=nodes.new("ShaderNodeVertexColor");col.layer_name="Col"
    sep=nodes.new("ShaderNodeSeparateColor");links.new(col.outputs["Color"],sep.inputs[0])
    tex=nodes.new("ShaderNodeTexNoise");tex.inputs["Scale"].default_value=57;tex.inputs["Detail"].default_value=3.7;tex.inputs["Roughness"].default_value=.78
    bump=nodes.new("ShaderNodeBump");bump.inputs["Strength"].default_value=.31;bump.inputs["Distance"].default_value=.012
    links.new(tex.outputs["Fac"],bump.inputs["Height"]);links.new(bump.outputs["Normal"],bs.inputs["Normal"])
    mix=nodes.new("ShaderNodeMixRGB");mix.blend_type="MIX"
    links.new(sep.outputs["Green"],mix.inputs[0]);mix.inputs[1].default_value=(.24,.22,.19,1);mix.inputs[2].default_value=(.40,.39,.35,1)
    dirt=nodes.new("ShaderNodeMixRGB");dirt.blend_type="MULTIPLY";dirt.inputs[0].default_value=.52
    links.new(mix.outputs[0],dirt.inputs[1])
    ramp=nodes.new("ShaderNodeValToRGB");ramp.color_ramp.elements[0].color=(.48,.47,.43,1);ramp.color_ramp.elements[1].color=(.98,.96,.93,1)
    links.new(tex.outputs["Fac"],ramp.inputs[0]);links.new(ramp.outputs["Color"],dirt.inputs[2])
    stainNoise=nodes.new("ShaderNodeTexNoise");stainNoise.inputs["Scale"].default_value=5.7;stainNoise.inputs["Detail"].default_value=4.
    ad=nodes.new("ShaderNodeMath");ad.operation="ADD";links.new(col.outputs["Alpha"],ad.inputs[0]);links.new(stainNoise.outputs["Fac"],ad.inputs[1])
    st=nodes.new("ShaderNodeMapRange");st.inputs["From Min"].default_value=.59;st.inputs["From Max"].default_value=1.37;links.new(ad.outputs[0],st.inputs["Value"])
    tone=nodes.new("ShaderNodeMixRGB");tone.blend_type="MULTIPLY";links.new(st.outputs["Result"],tone.inputs[0]);links.new(dirt.outputs[0],tone.inputs[1]);tone.inputs[2].default_value=(.65,.63,.58,1)
    links.new(tone.outputs[0],bs.inputs["Base Color"])
    def area(name,loc,power,size,color):
        data=bpy.data.lights.new(name,"AREA");data.energy=power;data.shape="DISK";data.size=size;data.color=color
        ob=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(ob);ob.location=loc;ob.rotation_euler=(-ob.location).to_track_quat("-Z","Y").to_euler()
    area("Key",(-3,-4,6),730,4.5,(1,.92,.81))
    area("Rim",(4,1,4),420,3.4,(.80,.90,1))
    camD=bpy.data.cameras.new("Review");camD.type="ORTHO";camD.ortho_scale=3.0
    cam=bpy.data.objects.new("Review",camD);bpy.context.collection.objects.link(cam);scene.camera=cam
    cam.location=(3.8,-5.8,3.6);cam.rotation_euler=(-cam.location).to_track_quat("-Z","Y").to_euler()
    floorMat=bpy.data.materials.new("Studio");floorMat.use_nodes=True;floorMat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(.22,.235,.25,1)
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,base_box["min"][1]-.015));ground=bpy.context.object;ground.data.materials.append(floorMat)
    for model in models:
        model.data.materials.append(mat);model.hide_render=True
    # 3 near and v1 mid/far at identical camera for visual LOD inspection.
    for name in ("weathered_0_near","weathered_1_near","weathered_2_near","weathered_1_mid","weathered_1_far"):
        model=bpy.data.objects[name];model.hide_render=False
        scene.render.filepath=os.path.join(args.preview_dir,name+".png")
        bpy.ops.render.render(write_still=True);model.hide_render=True
    print("PREVIEWS_OK",flush=True)
