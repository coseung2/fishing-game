"""Fallen leaves for the forest floor: litter.glb, four patches of dry leaves.

    blender -b --python litter.py -- <fishing_3d>

Each leaf is one of fallen_leaves.py's scanned maple, oak and toothed leaves,
folded along its rib, cupped and curled as leaves dry, with its stem or tip in
the air. They lie in
drifts, one propped on another, and a few stand on edge. Vertex colour: r how
open to the sky the leaf's own point is (its rim against the hollow under it),
b one number to a leaf. GroundLeaf.gdshader sets each on the ground's relief.
"""
import bpy, math, os, random, sys
from mathutils import Matrix, Vector

OUT = os.path.join(sys.argv[sys.argv.index('--') + 1], 'assets/photoreal/understory/litter.glb')
# Rows of the atlas: how often each falls, and half a leaf's length in metres.
ROWS = [(.24, .046, .066), (.46, .042, .062), (.30, .030, .046)]
COUNT, FAR = 72, 40
bpy.ops.wm.read_factory_settings(use_empty=True)
R = random.Random(9); done = []

for n in range(4):
    drifts = [(math.sqrt(R.random()) * .72, R.random() * math.tau, R.uniform(.10, .26)) for _ in range(9)]
    lay = []
    for k in range(COUNT):
        r, a, wide = R.choice(drifts)
        x, y = math.cos(a) * r + R.gauss(0, wide), math.sin(a) * r + R.gauss(0, wide)
        if R.random() < .28: d, b = math.sqrt(R.random()) * .85, R.random() * math.tau; x, y = math.cos(b) * d, math.sin(b) * d
        under = sum(1 for o in lay if (o['x'] - x) ** 2 + (o['y'] - y) ** 2 < .0016)
        row = R.choices(range(3), [q[0] for q in ROWS])[0]; col = R.randrange(6); s = R.uniform(*ROWS[row][1:])
        steep = R.random() < .16   # caught on edge among the others
        lay.append(dict(x=x, y=y, s=s, uv=(col / 6, row / 3, (col + 1) / 6, (row + 1) / 3), yaw=R.random() * math.tau,
            tx=R.uniform(-.38, .38) if not steep else R.choice((-1, 1)) * R.uniform(.7, 1.2), ty=R.uniform(-.35, .35),
            fold=R.uniform(.10, .85), curl=R.uniform(.05, 1.0), cup=R.uniform(-.1, .55), twist=R.uniform(-.8, .8), tip=R.choice((-1, 1, 1)),
            z=.003 + min(under, 4) * .009, own=(k * 37 % 128 + .5) / 128))
    for level in (0, 1):
        V, F, U, C = [], [], [], []
        cols, rows = (4, 5) if level == 0 else (2, 1)
        for o in (lay if level == 0 else lay[:FAR]):
            s = o['s'] * (1 if level == 0 else 1.25)
            M = Matrix.Rotation(o['yaw'], 4, 'Z') @ Matrix.Rotation(o['tx'], 4, 'X') @ Matrix.Rotation(o['ty'], 4, 'Y')
            pts = []
            for j in range(rows + 1):
                for i in range(cols + 1):
                    x, y = i / cols * 2 - 1, j / rows * 2 - 1
                    z = abs(x) * .6 * o['fold'] + y * y * .62 * o['curl'] * (1.5 if y * o['tip'] > 0 else .25) + x * x * o['cup'] * .5 + x * y * o['twist'] * .5
                    lean = 1 - .16 * o['fold']
                    pts.append(M @ Vector((x * lean * s, y * s * (1 - .10 * abs(o['curl'])), z * s)))
            low = min(q.z for q in pts); high = max(q.z for q in pts); b = len(V); u0, v0, u1, v1 = o['uv']
            for m, q in enumerate(pts):
                i, j = m % (cols + 1), m // (cols + 1)
                V.append((q.x + o['x'], q.y + o['y'], q.z - low + o['z']))
                U.append((u0 + (u1 - u0) * i / cols, 1 - (v0 + (v1 - v0) * (1 - j / rows))))
                C.append((min(1, .30 + .70 * (q.z - low) / max(.010, high - low) * min(1, (high - low) / .012) + .12 * o['z'] / .03), 0, o['own'], 1))
            for j in range(rows):
                for i in range(cols):
                    k = b + j * (cols + 1) + i; F.append((k, k + 1, k + cols + 2, k + cols + 1))
        me = bpy.data.meshes.new('%d_l%d' % (n, level)); me.from_pydata(V, [], F)
        uv = me.uv_layers.new(name='UVMap'); col = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT')
        for l in me.loops: uv.data[l.index].uv = U[l.vertex_index]
        for i, d in enumerate(col.data): d.color = C[i]
        for p in me.polygons: p.use_smooth = True
        mat = bpy.data.materials.get('leaf') or bpy.data.materials.new('leaf'); me.materials.append(mat)
        ob = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(ob); done.append(ob)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_materials='EXPORT', export_vertex_color='ACTIVE', export_animations=False)
print('LITTER', [sum(len(p.vertices) - 2 for p in o.data.polygons) for o in done], os.path.getsize(OUT) // 1024, 'KB', flush=True)
