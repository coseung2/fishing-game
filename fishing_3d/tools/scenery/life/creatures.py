"""Small living things for the water's edge, and the lodge's closed door.

    blender -b --python creatures.py -- <fishing_3d>

fry.glb, carp.glb  the project's own fish models (catch/models), joined and
                   thinned for schools seen from above; UV as the originals,
                   so they wear the same textures. Head at +X, one unit long.
dragonfly.glb      an autumn darter, 1 unit = its body length, head at +X.
strider.glb        a pond skater standing on its six feet, body 1 unit long.
door.glb           the lodge's double door in metres: bevelled boards, ledges,
                   strap hinges, pull rings and a carved name board.
Everything but the fish is modelled here from nothing.
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

ROOT = sys.argv[sys.argv.index('--') + 1]
OUT = os.path.join(ROOT, 'assets/photoreal/life')
random.seed(20261222)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def export(name):
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', export_yup=True,
                              export_animations=False, export_skins=False, export_vertex_color='ACTIVE')
    print('LIFE', name, [(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in bpy.data.objects if o.type == 'MESH'])


def obj(name, bm, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat(material))
    me.shade_smooth()
    return o


def join(parts, name):
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    return o


def fish(src, out, levels):
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, 'catch/models', src + '.glb'))
    whole = {o.data.name.split('.')[0]: o for o in bpy.data.objects if o.type == 'MESH'}
    made = []
    for level, want in enumerate(levels):
        parts = []
        for part, tris in want.items():
            o = whole[part].copy(); o.data = o.data.copy()
            bpy.context.collection.objects.link(o)
            o.parent = None; o.matrix_world = whole[part].matrix_world
            o.vertex_groups.clear()
            for m in list(o.modifiers): o.modifiers.remove(m)
            have = sum(len(p.vertices) - 2 for p in o.data.polygons)
            m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, tris / have); m.use_collapse_triangulate = True
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='d')
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            o.data.materials.clear(); o.data.materials.append(mat('body' if part == 'Body' else 'fins'))
            parts.append(o)
        made.append(join(parts, 'l%d' % level))
    for o in list(bpy.data.objects):
        if o not in made: bpy.data.objects.remove(o)
    export(out)


def tube(bm, path, radii, sides=8, cap=True):
    """A smooth limb through path, with a radius (or (wide, tall)) at each point."""
    rows = []
    for i, p in enumerate(path):
        d = (Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])).normalized()
        side = d.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-4 else Vector((0, 1, 0))
        up = side.cross(d).normalized()
        w, h = radii[i] if isinstance(radii[i], tuple) else (radii[i], radii[i])
        rows.append([bm.verts.new(Vector(p) + side * math.cos(a) * w + up * math.sin(a) * h) for a in [k * math.tau / sides for k in range(sides)]])
    for a, b in zip(rows, rows[1:]):
        for k in range(sides): bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    if cap:
        bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
    return rows


def dragonfly():
    clear()
    bm = bmesh.new()
    # The abdomen: ten segments, waisted behind the thorax, nipped at each joint.
    path, radii = [], []
    for i in range(41):
        u = i / 40
        x = .12 - .62 * u
        r = .021 + .010 * math.sin(math.pi * min(1, u * 1.4)) - .006 * math.exp(-((u - .12) / .07) ** 2)
        r *= 1 - .10 * abs(math.cos(u * 10 * math.pi)) ** 14
        path.append((x, 0, .004 - .02 * u * u)); radii.append((r, r * .92))
    tube(bm, path, radii, 10)
    abdomen = obj('abdomen', bm, 'abdomen')
    bm = bmesh.new()
    tube(bm, [(.09, 0, .002), (.13, 0, .012), (.20, 0, .022), (.27, 0, .020), (.325, 0, .010), (.345, 0, .006)],
         [(.022, .022), (.046, .056), (.056, .072), (.050, .062), (.026, .030), (.012, .014)], 12)
    # Six bristled legs, gathered forward as it perches or hunts.
    for side in (-1, 1):
        for x, reach in ((.30, .06), (.25, .05), (.20, .02)):
            tube(bm, [(x, side * .03, -.03), (x + reach * .5, side * .085, -.060), (x + reach, side * .075, -.115), (x + reach + .02, side * .080, -.135)],
                 [.0055, .0045, .0032, .0018], 5)
    thorax = obj('thorax', bm, 'thorax')
    parts = [abdomen, thorax]
    for side in (-1, 1):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=10, radius=.052,
                                  matrix=Matrix.Translation((.385, side * .036, .016)) @ Matrix.Diagonal((.92, .95, 1, 1)))
        parts.append(obj('eye', bm, 'eye'))
    body = join(parts, 'body')
    # Wings: real outlines, a little corrugated, UV for the veins.
    for name, x, length, chord, sweep in (('fore', .255, .56, .125, .05), ('hind', .185, .53, .165, -.03)):
        for side in (-1, 1):
            bm = bmesh.new(); uv = bm.loops.layers.uv.new('UVMap'); rows = []
            for i in range(15):
                u = i / 14
                lead = .016 * math.sin(u * math.pi) + sweep * u
                c = chord * (.30 + 1.05 * u ** .55 * (1 - u ** 5) ** .5 * (1.12 - .32 * u))
                if i == 14: c = chord * .12
                row = []
                for k in range(6):
                    w = k / 5
                    z = .040 + .004 * math.sin(w * 9) * (1 - u) + .015 * u - .012 * u * u
                    row.append((bm.verts.new((x + lead - c * w + .02, side * (.03 + u * length), z)), (u, w)))
                rows.append(row)
            for a, b in zip(rows, rows[1:]):
                for k in range(5):
                    q = (a[k], a[k + 1], b[k + 1], b[k]) if side > 0 else (a[k], b[k], b[k + 1], a[k + 1])
                    f = bm.faces.new([v for v, _ in q])
                    for loop, (_, st) in zip(f.loops, q): loop[uv].uv = st
            obj('%s_%s' % (name, 'l' if side > 0 else 'r'), bm, 'wing')
    wings = join([o for o in bpy.data.objects if o.name[:4] in ('fore', 'hind')], 'wings')
    export('dragonfly')


def strider():
    clear()
    bm = bmesh.new()
    tube(bm, [(-.50, 0, .30), (-.42, 0, .31), (-.15, 0, .325), (.15, 0, .335), (.34, 0, .33), (.42, 0, .32), (.50, 0, .32), (.54, 0, .315)],
         [(.02, .02), (.052, .045), (.075, .060), (.085, .070), (.060, .052), (.034, .03), (.05, .042), (.018, .018)], 10)
    for side in (-1, 1):
        # Long middle and hind legs row and steer; the short front pair holds prey.
        for path in ([(.12, side * .07, .31), (.18, side * .62, .52), (.34, side * 1.28, .06), (.40, side * 1.44, .006)],
                     [(-.02, side * .07, .31), (-.42, side * .52, .50), (-1.02, side * .98, .06), (-1.18, side * 1.06, .006)],
                     [(.34, side * .05, .30), (.52, side * .20, .30), (.72, side * .22, .02)]):
            fine = []
            for i in range(len(path) - 1):
                for t in (0, .5): fine.append(Vector(path[i]).lerp(Vector(path[i + 1]), t))
            fine.append(Vector(path[-1]))
            tube(bm, fine, [.020 - .013 * i / (len(fine) - 1) for i in range(len(fine))], 5)
        tube(bm, [(.52, side * .02, .33), (.66, side * .10, .36), (.80, side * .16, .33)], [.010, .008, .005], 4)
    obj('strider', bm, 'strider')
    export('strider')


def board(name, size, at, bevel=.004, uvs=(0, 0), material='wood', turn=0.0, grain='z'):
    """One sawn board, worn edges, UV in metres along its own grain."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((*size, 1)))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, profile=.6, affect='EDGES')
    uv = bm.loops.layers.uv.new('UVMap')
    for f in bm.faces:
        n = [abs(c) for c in f.normal]; axis = n.index(max(n))
        for l in f.loops:
            c = l.vert.co
            # The scans' grain runs along U.
            pair = {0: (c.z, c.y), 1: (c.z, c.x), 2: (c.x, c.y)}[axis]
            if grain != 'z': pair = {0: (c.y, c.z), 1: (c.x, c.z), 2: (c.y, c.x)}[axis]
            l[uv].uv = (pair[0] + uvs[0], pair[1] + uvs[1])
    o = obj(name, bm, material)
    o.data.shade_flat()
    m = o.modifiers.new('n', 'WEIGHTED_NORMAL'); m.keep_sharp = False
    o.data.shade_smooth()
    o.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, 'X')
    return o


def disc(r, depth, at, material='iron', sides=20, dome=.35):
    bm = bmesh.new()
    x, y, z = at
    tube(bm, [(x, y, z), (x - depth * .6, y, z), (x - depth, y, z)], [r, r, r * (1 - dome)], sides)
    return obj('stud', bm, material)


def door():
    """Faces -X. Origin on the sill's middle; Blender Y runs along the wall."""
    clear()
    H, W = 2.02, 1.78 / 2
    parts = []
    for leaf in (-1, 1):
        y0 = leaf * W / 2
        n = 5
        for i in range(n):
            w = (W - .012) / n
            y = y0 - (W - .012) / 2 + w * (i + .5)
            h = H - random.uniform(0, .006)
            parts.append(board('plank', (.036, w - .004, h), (random.uniform(-.0015, .0015), y, .012 + h / 2), .0045, (random.random() * 3, random.random() * 3)))
        # Ledges and a brace on the weather side, as on a farm store.
        for z in (.30, 1.02, 1.74):
            parts.append(board('ledge', (.028, W - .09, .13), (-.032, y0, z), .005, (random.random() * 3, random.random() * 3), grain='y'))
        for z0, z1 in ((.365, .955), (1.085, 1.675)):
            dy, dz = (W - .20) * leaf, z1 - z0
            length = math.hypot(dy, dz) - .05
            parts.append(board('brace', (.024, .105, length), (-.030, y0, (z0 + z1) / 2), .005, (random.random() * 3, 0), turn=math.atan2(dy, dz) * -1))
        # Strap hinges from the jamb, studs, and a ring to pull.
        outer = y0 + leaf * W / 2
        for z in (.30, 1.74):
            bm = bmesh.new()
            pts = [(0, .030), (.10, .026), (.34, .018), (.46, .013), (.49, .026), (.525, .020), (.545, .004)]
            top = [bm.verts.new((-.054, outer - leaf * a, z + b)) for a, b in pts] + [bm.verts.new((-.054, outer - leaf * a, z - b)) for a, b in reversed(pts)]
            f = bm.faces.new(top if leaf > 0 else top[::-1])
            if f.normal.x > 0 or True: f.normal_update()
            if f.normal.x > 0: f.normal_flip()
            r = bmesh.ops.extrude_face_region(bm, geom=[f])
            for v in [g for g in r['geom'] if isinstance(g, bmesh.types.BMVert)]: v.co.x += .009
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > .8 and abs(e.verts[0].co.x - e.verts[1].co.x) < 1e-5 and e.verts[0].co.x < -.05], offset=.002, segments=1, affect='EDGES')
            o = obj('strap', bm, 'iron'); o.data.shade_flat(); parts.append(o)
            bm = bmesh.new()
            tube(bm, [(-.056, outer - leaf * .004, z - .055), (-.056, outer - leaf * .004, z + .055)], [.013, .013], 14)
            parts.append(obj('knuckle', bm, 'iron'))
            for a in (.06, .20, .36, .505): parts.append(disc(.0095, .006, (-.053, outer - leaf * a, z), sides=12))
        inner = -leaf * .085 * -1 if False else leaf * .085
        parts.append(disc(.036, .009, (-.018, inner, 1.02 + .13), sides=24, dome=.2))
        bm = bmesh.new()
        ring_pts = [(-.040 - .012 * math.sin(a) ** 2, inner + .042 * math.sin(a), 1.108 + .042 * math.cos(a)) for a in [k * math.tau / 28 for k in range(29)]]
        tube(bm, ring_pts, [.0062] * 29, 10, cap=False)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        parts.append(obj('ring', bm, 'iron'))
        bm = bmesh.new()
        tube(bm, [(-.022, inner, 1.15), (-.046, inner, 1.15)], [.011, .008], 12)
        parts.append(obj('staple', bm, 'iron'))
    # A cover strip where the leaves meet, and a worn sill under them.
    parts.append(board('strip', (.018, .062, H - .05), (-.026, .012, H / 2 + .01), .005, (.4, 1.3)))
    parts.append(board('sill', (.30, 1.98, .062), (-.055, 0, -.022), .010, (1.1, .2), grain='y'))
    # The name board over the lintel hangs from two hooks.
    parts.append(board('name', (.034, 1.16, .30), (-.175, 0, 2.335), .008, (2.2, .7), material='sign', grain='y'))
    for y in (-.45, .45):
        bm = bmesh.new()
        tube(bm, [(-.175, y, 2.46), (-.175, y, 2.56), (-.13, y, 2.60), (-.06, y, 2.60)], [.006] * 4, 8)
        parts.append(obj('hook', bm, 'iron'))
    font = bpy.data.fonts.load(os.path.join(ROOT, 'Gowun.ttf'))
    c = bpy.data.curves.new('t', 'FONT'); c.font = font; c.body = '산빛 관리소'; c.size = .185
    c.align_x = 'CENTER'; c.align_y = 'CENTER'; c.extrude = .005; c.bevel_depth = .0016; c.bevel_resolution = 0; c.resolution_u = 2
    t = bpy.data.objects.new('t', c); bpy.context.collection.objects.link(t)
    t.matrix_world = Matrix.Translation((-.1955, 0, 2.335)) @ Matrix(((0, 0, -1), (-1, 0, 0), (0, 1, 0))).to_4x4()
    bpy.ops.object.select_all(action='DESELECT'); t.select_set(True); bpy.context.view_layer.objects.active = t
    bpy.ops.object.convert(target='MESH')
    t = bpy.context.view_layer.objects.active
    t.data.materials.clear(); t.data.materials.append(mat('letters')); t.data.shade_flat()
    parts.append(t)
    for p in parts:
        bpy.ops.object.select_all(action='DESELECT'); p.select_set(True); bpy.context.view_layer.objects.active = p
        for m in list(p.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    join(parts, 'door')
    export('door')


def leaves():
    """Single leaves out of the ground litter (understory.py), to fall and float."""
    clear()
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, 'assets/photoreal/understory/litter.glb'))
    o = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.endswith('l0')][0]
    for other in [x for x in bpy.data.objects if x != o]: bpy.data.objects.remove(other)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=1e-6); bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
    singles = sorted([x for x in bpy.data.objects if x.type == 'MESH'], key=lambda x: -max(x.dimensions))
    kept = singles[4:16:4]
    for x in singles:
        if x not in kept: bpy.data.objects.remove(x)
    for i, x in enumerate(kept):
        mid = sum((v.co for v in x.data.vertices), Vector()) / len(x.data.vertices)
        for v in x.data.vertices: v.co -= mid
        x.name = x.data.name = 'leaf%d' % i
        print('LEAF', i, [round(d, 3) for d in x.dimensions], len(x.data.vertices))
    export('leaves')


leaves()
fish('minnow', 'fry', [{'Body': 150, 'Fins': 60}, {'Body': 44, 'Fins': 14}])
fish('common_carp', 'carp', [{'Body': 2200, 'Eyes': 120, 'Fins': 700}, {'Body': 420, 'Fins': 160}])
dragonfly()
strider()
door()
