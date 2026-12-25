"""Four worn concrete tetrapods for the harbour's armour, each near and far.

blender --background --factory-startup --python tools/blender/tetrapod.py -- <out.glb> [preview.png]

Sizes after the 2 t unit the game already uses (HarbourTetra.gd: legs 1.12 long from the middle,
0.395 in radius at the root, 0.27 at the end). Cast whole, then struck, chipped at the rims, seamed
where the form shells met and worn by thirty winters. Vertex colour: R how open a place is to the
sky, G 1 where the skin is whole and less where it is broken, B 1.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
DIRS = [Vector((x, -z, y)).normalized() for x, y, z in ((0, 1, 0), (.943, -.333, 0), (-.471, -.333, .816), (-.471, -.333, -.816))]
END = 1.12

def cone(axis):
    a = axis.orthogonal().normalized(); b = axis.cross(a); n = 64
    prof = [(0, .43), (.36, .398), (.74, .350), (1.055, .288), (1.085, .275), (END, .228)]
    bm = bmesh.new(); rings = [[bm.verts.new(axis * t + (a * math.cos(k * math.tau / n) + b * math.sin(k * math.tau / n)) * r) for k in range(n)] for t, r in prof]
    for p, q in zip(rings, rings[1:]):
        for k in range(n): bm.faces.new((p[k], p[(k + 1) % n], q[(k + 1) % n], q[k]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new('leg'); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new('leg', me); bpy.context.collection.objects.link(o); return o

def ss(a, b, x):
    x = max(0., min(1., (x - a) / (b - a))); return x * x * (3 - 2 * x)

def unit(seed):
    bpy.ops.object.select_all(action='DESELECT')
    legs = [cone(d) for d in DIRS]
    for o in legs: o.select_set(True)
    bpy.context.view_layer.objects.active = legs[0]; bpy.ops.object.join(); o = bpy.context.object
    m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = .014
    bpy.ops.object.modifier_apply(modifier='r')
    m = o.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = 3; bpy.ops.object.modifier_apply(modifier='s')
    me = o.data; off = Vector((seed * 17.3, seed * 5.1, seed * 9.7)); skin = [0.] * len(me.vertices)
    frames = [(d, d.orthogonal().normalized()) for d in DIRS]; frames = [(d, a, d.cross(a)) for d, a in frames]
    normals = [v.normal.copy() for v in me.vertices]
    for i, v in enumerate(me.vertices):
        p = v.co.copy(); n = normals[i]
        k = max(range(4), key=lambda q: p.dot(DIRS[q])); d, a, b = frames[k]
        t = p.dot(d); rad = (p - d * t).length; ang = math.atan2(p.dot(b), p.dot(a)) + k * 1.3 + seed
        # Slack forms: long shallow waves and a little lean of the skin.
        push = .0065 * noise.noise(p * 2.6 + off) + .0022 * noise.noise(p * 9 + off)
        # Three shells to a leg: a proud fin where they met, mostly knocked off.
        seam = min(abs((ang / (math.tau / 3)) % 1 - x) for x in (0, 1)) * math.tau / 3 * rad
        kept = ss(-.05, .25, noise.noise(Vector((t * 3.1, k * 7.7, seed))))
        push += .0055 * math.exp(-(seam / .009) ** 2) * kept * ss(.42, .50, t) * (1 - ss(1.02, 1.07, t))
        # Lifts of the pour.
        push -= .0025 * math.exp(-((t - .72 - .02 * noise.noise(p * 3 + off)) / .007) ** 2) * (1 if noise.noise(p * 2 + off * 2) > -.1 else 0)
        # Rims: rounded everywhere, and gone in bites where blocks have knocked.
        rim = math.exp(-((t - 1.082) / .050) ** 2) * ss(.18, .25, rad)
        bite = ss(.10, .62, noise.fractal(p * 4.6 + off * 1.7, 1, 2, 2) + .35 * noise.noise(p * 1.5 + off * 3))
        n = (n - d * .1 - (p - d * t).normalized() * -.35).normalized() if rim > .05 else n
        push -= rim * (.006 + .034 * bite + .006 * bite * noise.noise(p * 30 + off))
        broken = min(1., rim * bite * 1.5)
        # Spalls on the flanks and the crowns, down to the stone.
        spall = ss(.50, .62, noise.fractal(p * 3.3 + off * 2.3, 1, 2, 3))
        push -= spall * (.008 + .004 * noise.noise(p * 40 + off)); broken = max(broken, spall)
        v.co = p + n * push; skin[i] = broken
    me.update()
    col = me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [tuple(f.vertices) for f in me.polygons])
    rays = [Vector((math.cos(q * 2.39996) * math.sqrt(1 - z * z), math.sin(q * 2.39996) * math.sqrt(1 - z * z), z)) for q in range(24) for z in ((q + .5) / 24,)]
    for i, v in enumerate(me.vertices):
        n = v.normal; e = n.orthogonal().normalized(); f = n.cross(e); open_ = 0.
        for r in rays:
            w = e * r.x + f * r.y + n * r.z
            hit = tree.ray_cast(v.co + n * .006, w, .75); open_ += r.z * (1. if hit[0] is None else min(1., hit[3] / .75) ** .7)
        ao = open_ / sum(r.z for r in rays); col.data[i].color = (.30 + .70 * ao, 1 - .62 * skin[i], 1, 1)
    return o

def lighter(o, name, tris):
    c = o.copy(); c.data = o.data.copy(); c.name = name; bpy.context.collection.objects.link(c); bpy.context.view_layer.objects.active = c
    full = sum(len(p.vertices) - 2 for p in c.data.polygons); m = c.modifiers.new('d', 'DECIMATE'); m.ratio = tris / full; m.use_collapse_triangulate = True
    bpy.ops.object.select_all(action='DESELECT'); c.select_set(True); bpy.ops.object.modifier_apply(modifier='d')
    for p in c.data.polygons: p.use_smooth = True
    c.data.name = name; return c

out = []
for s in range(4):
    whole = unit(s + 1)
    out += [lighter(whole, 'tetrapod_%d_near' % s, 5200), lighter(whole, 'tetrapod_%d_far' % s, 900)]
    bpy.data.objects.remove(whole)
bpy.ops.object.select_all(action='SELECT')
print('TETRAPOD', {o.name: len(o.data.polygons) for o in out}, [round(v, 3) for v in out[0].dimensions])
bpy.ops.export_scene.gltf(filepath=args[0], export_format='GLB', export_yup=True, export_tangents=False, export_texcoords=False, export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
if len(args) > 1:
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 32; sc.view_settings.view_transform = 'Standard'
    mt = bpy.data.materials.new('c'); mt.use_nodes = True; T = mt.node_tree; bs = T.nodes['Principled BSDF']; bs.inputs['Roughness'].default_value = .9
    at = T.nodes.new('ShaderNodeVertexColor'); at.layer_name = 'Col'; sp = T.nodes.new('ShaderNodeSeparateColor'); T.links.new(at.outputs[0], sp.inputs[0])
    mx = T.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (.16, .13, .10, 1); mx.inputs[7].default_value = (.36, .35, .33, 1); T.links.new(sp.outputs[1], mx.inputs[0]); T.links.new(mx.outputs[2], bs.inputs['Base Color'])
    for i, o in enumerate(out):
        o.data.materials.clear(); o.data.materials.append(mt); o.location = ((i // 2) * 2.1 - 3.1, (i % 2) * 2.2, 0)
    wd = bpy.data.worlds.new('w'); sc.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.35, .42, .5, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.5; sun.rotation_euler = (.8, .4, .6); bpy.context.collection.objects.link(sun)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); bpy.context.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 42
    cam.location = (0, -7.6, 3.4); cam.rotation_euler = (Vector((0, .5, 0)) - cam.location).to_track_quat('-Z', 'Y').to_euler(); sc.render.resolution_x, sc.render.resolution_y = 1500, 800; sc.render.filepath = args[1]; bpy.ops.render.render(write_still=True)
print('TETRAPOD_OK')
