"""Poly Haven's scanned ground plants, stumps and roots as game pieces.

    blender -b --python understory.py -- <originals/plants> <assets out dir>

Each GLB holds <n>_l0 (near) and <n>_l1 (middle distance) meshes, n = 0, 1...
Grass is set out in patches of many clumps, since a meadow is drawn in
thousands. Textures are packed separately (textures.py).
"""
import bpy, glob, math, os, random, sys
from mathutils import Matrix, Vector

SRC, OUT = sys.argv[sys.argv.index('--')+1:][:2]
os.makedirs(OUT, exist_ok=True)
# id: (scan, objects used, scale, l0 triangles, l1 triangles, patch (clumps, radius), kind)
PIECES = {
    'grass': ('grass_medium_02', 'bcde', 2.0, 330, 84, (11, .62), 'blade'),
    'meadow': ('grass_medium_02', 'de', 3.1, 420, 96, (6, .5), 'blade'),
    'fern': ('fern_02', 'abcd', 1.35, 2400, 420, None, 'leaf'),
    'shrub': ('shrub_02', 'abcd', 1.0, 6500, 900, None, 'leaf'),
    'herb': ('shrub_03', 'abcd', 1.7, 1500, 260, (3, .28), 'leaf'),
    'dock': ('weed_plant_02', 'abc', 2.0, 1300, 220, (2, .3), 'leaf'),
    'stump_a': ('tree_stump_01', '', 1.0, 6000, 700, None, 'wood'),
    'stump_b': ('tree_stump_02', '', 1.0, 6000, 700, None, 'wood'),
    'roots': ('root_cluster_01', '', .8, 14000, 1800, None, 'wood'),
    'branch': ('dry_branches_medium_01', 'abc', 1.5, 900, 160, None, 'wood'),
}


def tris(me): return sum(len(p.vertices)-2 for p in me.polygons)


def simplified(src, want):
    o = src.copy(); o.data = src.data.copy(); bpy.context.collection.objects.link(o)
    n = tris(o.data)
    if want < n:
        m = o.modifiers.new('d', 'DECIMATE'); m.ratio = want/n; m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
        bpy.ops.object.modifier_apply(modifier='d')
    return o


def finish(o, name, kind):
    me = o.data; top = max(v.co.z for v in me.vertices); low = min(v.co.z for v in me.vertices); tall = max(top-max(low, 0), .01)
    wide = max(math.hypot(v.co.x, v.co.y) for v in me.vertices)+.01
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    c = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT')
    for v in me.vertices:
        h = min(1, max(0, v.co.z/tall)); r = math.hypot(v.co.x, v.co.y)/wide
        open_ = 1.0 if kind == 'wood' else (.42+.58*min(1, h*1.5) if kind == 'blade' else .45+.55*min(1, h*.8+r*.55))
        s = math.sin(v.co.x*41.0+v.co.y*57.0)*43758.5453
        c.data[v.index].color = (open_, h if kind != 'wood' else 0, (s-math.floor(s))*.6+.2, 1)
    if kind != 'wood':
        # Light a clump as one soft volume: its normals lean up and outward.
        up = .75 if kind == 'blade' else .45; ns = []
        for v in me.vertices:
            out = Vector((v.co.x, v.co.y, tall*.35)).normalized()
            ns.append((v.normal*(1-up)+(out*.45+Vector((0, 0, 1))*.55)*up).normalized())
        me.shade_smooth(); me.normals_split_custom_set_from_vertices(ns)
    me.materials.clear(); me.materials.append(bpy.data.materials.get('leaf') or bpy.data.materials.new('leaf'))
    o.name = me.name = name


for id, (scan, use, scale, l0, l1, patch, kind) in PIECES.items():
    bpy.ops.wm.read_factory_settings(use_empty=True); rnd = random.Random(id)
    bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(SRC, scan, '*.gltf'))[0])
    src = []
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        tail = o.name.replace(scan, '').replace('_LOD0', '').strip('_')
        if use and tail not in use: bpy.data.objects.remove(o); continue
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
        o.location = (0, 0, 0); bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        floor = min(v.co.z for v in o.data.vertices)
        lo = [v.co for v in o.data.vertices if v.co.z < floor+.04] or [Vector()]
        mid = sum(lo, Vector())/len(lo); o.data.transform(Matrix.Diagonal((scale,)*3).to_4x4()@Matrix.Translation((-mid.x, -mid.y, 0)))
        src.append(o)
    src.sort(key=lambda o: o.name); done = []; stat = []
    if patch:
        forms = [[simplified(o, w) for o in src] for w in (l0, l1)]
        for n in range(3):
            lay = [(rnd.randrange(len(src)), math.sqrt(rnd.random())*patch[1], rnd.random()*math.tau, rnd.random()*math.tau, rnd.uniform(.62, 1.18), rnd.uniform(-.16, .16)) for _ in range(patch[0])]
            for level in (0, 1):
                made = []
                for k, r, a, yaw, s, lean in lay:
                    o = forms[level][k].copy(); o.data = o.data.copy(); bpy.context.collection.objects.link(o)
                    o.data.transform(Matrix.Translation((math.cos(a)*r, math.sin(a)*r, 0))@Matrix.Rotation(yaw, 4, 'Z')@Matrix.Rotation(lean, 4, 'X')@Matrix.Diagonal((s, s, s, 1)))
                    made.append(o)
                bpy.ops.object.select_all(action='DESELECT')
                for o in made: o.select_set(True)
                bpy.context.view_layer.objects.active = made[0]; bpy.ops.object.join()
                finish(made[0], '%d_l%d' % (n, level), kind); done.append(made[0]); stat.append(tris(made[0].data))
    else:
        for n, o in enumerate(src):
            for level, w in ((0, l0), (1, l1)):
                p = simplified(o, w); finish(p, '%d_l%d' % (n, level), kind); done.append(p); stat.append(tris(p.data))
    for o in list(bpy.data.objects):
        if o not in done: bpy.data.objects.remove(o)
    for o in done: o.location = (0, 0, 0)
    size = max(max(o.dimensions) for o in done)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, id+'.glb'), export_format='GLB', export_yup=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_animations=False)
    print('PIECE', id, stat, 'size %.2f' % size, 'height %.2f' % max(o.dimensions.z for o in done), flush=True)

# Fallen leaves: shrub_01's yellowed leaves, curled, in patches.
LEAVES = [(.05, .075, .21, .30), (.015, .585, .25, .90), (.21, .41, .47, .78), (.445, .02, .683, .355), (.717, .395, .922, .71)]  # u0, v0, u1, v1 from the top
bpy.ops.wm.read_factory_settings(use_empty=True); rnd = random.Random(9); done = []
for n in range(4):
    lay = [(rnd.choice(LEAVES), math.sqrt(rnd.random())*.8, rnd.random()*math.tau, rnd.random()*math.tau, rnd.uniform(.02, .046), rnd.uniform(-.45, .45), rnd.uniform(-.4, .4), rnd.uniform(.2, 1.0)) for _ in range(130)]
    for level in (0, 1):
        V, F, U = [], [], []
        for (u0, v0, u1, v1), r, a, yaw, s, tx, ty, curl in lay[:130 if level == 0 else 60]:
            s *= 1 if level == 0 else 1.45; cols = 3 if level == 0 else 1; rows = 3 if level == 0 else 1
            M = Matrix.Translation((math.cos(a)*r, math.sin(a)*r, .012+s*.22))@Matrix.Rotation(yaw, 4, 'Z')@Matrix.Rotation(tx, 4, 'X')@Matrix.Rotation(ty, 4, 'Y'); b = len(V)
            for j in range(rows+1):
                for i in range(cols+1):
                    x, y = i/cols*2-1, j/rows*2-1
                    V.append(tuple(M@Vector((x*s*.72, y*s, (x*x+y*y*.6)*s*curl)))); U.append((u0+(u1-u0)*i/cols, 1-(v0+(v1-v0)*(1-j/rows))))
            for j in range(rows):
                for i in range(cols):
                    k = b+j*(cols+1)+i; F.append((k, k+1, k+cols+2, k+cols+1))
        me = bpy.data.meshes.new('m'); me.from_pydata(V, [], F); uv = me.uv_layers.new(name='UVMap')
        for l in me.loops: uv.data[l.index].uv = U[l.vertex_index]
        o = bpy.data.objects.new('m', me); bpy.context.collection.objects.link(o); finish(o, '%d_l%d' % (n, level), 'blade'); done.append(o)
        c = me.color_attributes['Color']
        # One number to a leaf, for its colour.
        per = 16 if level == 0 else 4; at = range(len(me.vertices)) if c.domain == 'POINT' else [l.vertex_index for l in me.loops]
        for i, d in zip(at, c.data): d.color = (1, 0, (i//per*37 % 128+.5)/128, 1)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'litter.glb'), export_format='GLB', export_yup=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_animations=False)
print('PIECE litter', [tris(o.data) for o in done], flush=True)
