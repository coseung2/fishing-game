"""Builds the spinning reel, the rod's handle and the bite alarm as separate models.

    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup \
        --python tools/tackle/make_reel_rod.py -- <fishing_3d>

Writes assets/photoreal/tackle/reel.glb (Body, Spool, Rotor, Bail, Crank, each
on the pivot assets/SpinningReel.gd turns it about), rod_handle.glb and
alarm.glb (Alarm, Lamp, Aerial). All
of it is modelled here from scratch; nothing is taken from another model and
no maker's mark is on it. Materials carry only names: assets/TackleFinish.gd
gives them their finish. Lengths are millimetres in the game's own frame, the
rod along -Z and Y up.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

OUT = os.path.join(sys.argv[sys.argv.index("--") + 1], "assets", "photoreal", "tackle")
bpy.ops.wm.read_factory_settings(use_empty=True)
TAU = math.tau
AXIS_Y = -76.0


def G(p):  # game (x, y up, z back) -> Blender (x, y, z up)
    return Vector((p[0], -p[2], p[1]))


def mat(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


def put(name, verts, faces, material, smooth_angle=38.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata([G(v) for v in verts], [], faces)
    me.materials.append(mat(material))
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    crease(ob, smooth_angle)
    return ob


def crease(ob, angle):
    me = ob.data
    for p in me.polygons: p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(angle))


def rounded(profile, r, steps=5):
    """Rounds every inner corner of a (radius, along) profile by about r."""
    out = [profile[0]]
    for i in range(1, len(profile) - 1):
        a, b, c = (Vector(profile[k]) for k in (i - 1, i, i + 1))
        u, v = a - b, c - b
        if u.length < 1e-6 or v.length < 1e-6: continue
        if u.normalized().dot(v.normalized()) < -0.985:
            out.append(tuple(b)); continue
        d = min(r, u.length * .48, v.length * .48)
        p, q = b + u.normalized() * d, b + v.normalized() * d
        for k in range(steps + 1):
            t = k / steps
            out.append(tuple((1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q))
    out.append(profile[-1])
    return out


def lathe(name, profile, material, at=(0, AXIS_Y, 0), along="z", sides=96, bevel=.6, knurl=None, angle=38.0):
    """Turns (radius, station) pairs about an axle through `at`."""
    pts = rounded(profile, bevel) if bevel else profile
    verts, faces = [], []
    for r, s in pts:
        for j in range(sides):
            a = TAU * j / sides
            rr = r
            if knurl and knurl[1] <= s <= knurl[2]: rr = r * (1 - knurl[3] * (.5 + .5 * math.cos(a * knurl[0])) ** 3)
            c, n = math.cos(a) * rr, math.sin(a) * rr
            verts.append((at[0] + c, at[1] + n, s) if along == "z" else (s, at[1] + c, at[2] + n))
    for i in range(len(pts) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j))
    for i, end in ((0, False), (len(pts) - 1, True)):
        if pts[i][0] > .01: faces.append(tuple(i * sides + j for j in (range(sides) if end else reversed(range(sides)))))
    return put(name, verts, faces, material, angle)


def smooth_path(points, n):
    """Catmull-Rom through points of (x, y, z, a, b...) tuples."""
    P = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(P) - 2):
        for k in range(n):
            t = k / n
            out.append(tuple(.5 * (2 * P[i][c] + (P[i + 1][c] - P[i - 1][c]) * t
                                   + (2 * P[i - 1][c] - 5 * P[i][c] + 4 * P[i + 1][c] - P[i + 2][c]) * t * t
                                   + (3 * P[i][c] - P[i - 1][c] - 3 * P[i + 1][c] + P[i + 2][c]) * t ** 3) for c in range(len(P[0]))))
    out.append(tuple(points[-1]))
    return out


def sweep(name, stations, material, side=(1, 0, 0), power=2.6, sides=40, n=8, dome=True, angle=50.0):
    """Lofts a superellipse along stations (x, y, z, half across, half thick)."""
    S = smooth_path(stations, n)
    verts, faces, rings = [], [], []
    side = Vector(side)
    P = [Vector(s[:3]) for s in S]
    for i, s in enumerate(S):
        way = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        u = (side - way * side.dot(way)).normalized()
        v = way.cross(u)
        rings.append((P[i], u, v, s[3], s[4], way))
    if dome:
        first, last = rings[0], rings[-1]
        def cap(ring, sign):
            out = []
            d = min(ring[3], ring[4])
            for k in range(1, 6):
                t = math.pi / 2 * k / 6
                f = math.cos(t)
                out.append((ring[0] + ring[5] * sign * d * .8 * math.sin(t), ring[1], ring[2], ring[3] * f, ring[4] * f, ring[5]))
            return out
        rings = list(reversed(cap(first, -1))) + rings + cap(last, 1)
    for c, u, v, a, b, _ in rings:
        for j in range(sides):
            t = TAU * j / sides
            x, y = math.cos(t), math.sin(t)
            verts.append(tuple(c + u * a * math.copysign(abs(x) ** (2 / power), x) + v * b * math.copysign(abs(y) ** (2 / power), y)))
    for i in range(len(rings) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            faces.append((i * sides + j, i * sides + k, (i + 1) * sides + k, (i + 1) * sides + j))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple((len(rings) - 1) * sides + j for j in range(sides)))
    return put(name, verts, faces, material, angle)


def fuse(name, parts, material, voxel=.42, smooth=7, target=16000):
    """One casting out of several solids, with soft fillets where they meet."""
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in parts: o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    for kind, setup in (("REMESH", {"mode": "VOXEL", "voxel_size": voxel}), ("SMOOTH", {"factor": .5, "iterations": smooth})):
        m = ob.modifiers.new(kind, kind)
        for k, v in setup.items(): setattr(m, k, v)
        bpy.ops.object.modifier_apply(modifier=m.name)
    m = ob.modifiers.new("D", "DECIMATE")
    m.ratio = min(1.0, target / max(1, len(ob.data.polygons) * 2))
    bpy.ops.object.modifier_apply(modifier=m.name)
    ob.data.materials.clear(); ob.data.materials.append(mat(material))
    crease(ob, 60)
    return ob


def panel(name, body, within, material, proud):
    """The body's own skin, raised by `proud` and kept only within a solid:
    a cover plate or a seam that follows the casting exactly."""
    ob = body.copy(); ob.data = body.data.copy(); ob.name = name
    bpy.context.collection.objects.link(ob)
    for o in bpy.context.selected_objects: o.select_set(False)
    ob.select_set(True); bpy.context.view_layer.objects.active = ob
    m = ob.modifiers.new("P", "DISPLACE"); m.strength = proud; m.mid_level = 0.0
    bpy.ops.object.modifier_apply(modifier=m.name)
    m = ob.modifiers.new("B", "BOOLEAN"); m.operation = "INTERSECT"; m.object = within; m.solver = "EXACT"
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(within, do_unlink=True)
    ob.data.materials.clear(); ob.data.materials.append(mat(material))
    for q in ob.data.polygons: q.material_index = 0
    crease(ob, 32)
    return ob


def lettering(words, at, size, body):
    """Figures laid on the left flank of the stem, reading along the rod."""
    c = bpy.data.curves.new("words", "FONT")
    c.body = words; c.size = size; c.extrude = 6.0; c.align_x = "CENTER"; c.align_y = "CENTER"; c.space_character = 1.1
    ob = bpy.data.objects.new("words", c); bpy.context.collection.objects.link(ob)
    out = []
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    for x in (-1, 1):
        cut = bpy.data.objects.new("cut", me.copy()); bpy.context.collection.objects.link(cut)
        # Upright figures: along the rod, their tops to the seat.
        way = G((0, 0, -x)) - G((0, 0, 0)); up = G((0, 1, 0)) - G((0, 0, 0)); face = G((x, 0, 0)) - G((0, 0, 0))
        turn = Matrix((way, up, face)).transposed().to_4x4()
        cut.data.transform(Matrix.Translation(G((x * 5, at[1], at[2]))) @ turn)
        bm = bmesh.new(); bm.from_mesh(cut.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(cut.data); bm.free()
        out.append(panel("figures", body, cut, "gold", .3))
    bpy.data.objects.remove(ob, do_unlink=True)
    return out


def block(low, high):
    a, b = G(low), G(high)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(a + b) / 2)
    ob = bpy.context.object
    ob.scale = [abs(a[i] - b[i]) for i in range(3)]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return ob


def part(name, pivot, objects):
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1: bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name; ob.data.name = name
    ob.data.transform(Matrix.Translation(-G(pivot)))
    ob.data.transform(Matrix.Scale(.001, 4))
    ob.location = G(pivot) * .001
    return ob


def export(objects, name):
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objects: o.select_set(True)
    path = os.path.join(OUT, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_texcoords=False, export_materials="EXPORT", export_animations=False)
    print("WROTE", name, os.path.getsize(path), sum(len(o.data.polygons) for o in objects), "faces")
    for o in objects: bpy.data.objects.remove(o, do_unlink=True)


# --- The reel -------------------------------------------------------------------

def reel():
    foot = sweep("foot", [(0, -17.2, -180, 2.6, .9), (0, -17.6, -196, 5.6, 1.7), (0, -18.2, -226, 7.2, 2.6), (0, -17.6, -258, 5.6, 1.7), (0, -17.2, -273, 2.6, .9)], "body", power=3.0)
    stem = sweep("stem", [(0, -17, -230, 5.0, 13), (0, -25, -229, 4.0, 9.6), (0, -36, -224, 3.9, 8.8), (0, -48, -216, 5.0, 10), (0, -62, -208, 9, 14)], "body", power=2.4)
    case = sweep("case", [(0, -75, -169.5, 11.5, 13), (0, -75.5, -176, 16.5, 19), (0, -76, -188, 20.5, 23.5), (0, -76, -208, 23.5, 25.5), (0, -76, -226, 25.5, 26), (0, -76, -236, 26.5, 26.5)], "body", power=2.5)
    boss = lathe("boss", [(0, -31), (13.5, -31), (15.5, -20), (15.5, 20), (13.5, 26), (0, 26)], "body", at=(0, AXIS_Y, -211), along="x", bevel=2.0)
    body = fuse("BodyCast", [foot, stem, case, boss], "body")
    trims = [
        lathe("front", [(20, -233.5), (28.6, -233.5), (28.6, -237.5), (20, -237.5)], "gold", bevel=.8),
        lathe("rear", [(0, -154.6), (3.4, -154.8), (4.2, -156.2), (8.6, -157.0), (11.4, -159.6), (12.0, -163.4), (12.0, -166.4), (4, -166.4)], "titan", bevel=.8, sides=144, knurl=(24, -165.8, -159.8, .07)),
        lathe("rear3", [(0, -154.0), (2.4, -154.1), (2.9, -155.4), (0, -155.4)], "gold", bevel=.3),
        lathe("rear2", [(4, -166.4), (13.2, -166.4), (13.2, -168.8), (4, -168.8)], "gold", bevel=.5),
        # The anti-reverse lever under the tail.
        sweep("lever", [(0, -90, -171, 2.2, 2.4), (0, -98, -166, 2.0, 1.6), (0, -101.5, -160, 3.4, 1.5), (0, -102, -156, 3.2, 1.3)], "rubber", power=2.6, sides=24),
        lathe("plate", [(0, 28.4), (8.4, 28.4), (11.2, 27.4), (12.0, 25.2), (12.0, 22), (0, 22)], "metal", at=(0, AXIS_Y, -211), along="x", bevel=.8),
        lathe("plate2", [(0, 29.4), (3.4, 29.4), (3.4, 27), (0, 27)], "gold", at=(0, AXIS_Y, -211), along="x", bevel=.5),
        lathe("collar", [(4, -42.6), (10.6, -42.6), (12.4, -38), (12.4, -29), (4, -29)], "metal", at=(0, AXIS_Y, -211), along="x", bevel=1.2),
        lathe("collar2", [(4, -34.4), (12.9, -34.4), (12.9, -32.2), (4, -32.2)], "gold", at=(0, AXIS_Y, -211), along="x", bevel=.3),
    ]
    # A cover on each flank, let in along its own edge, and the line where
    # the two halves of the casing meet.
    for x in (-1, 1):
        edge = [(x * 3, -76, -167.5, 8.5, 5), (x * 3, -75.6, -178, 16, 5), (x * 3, -75, -198, 21.5, 5), (x * 3, -75, -220, 23, 5), (x * 3, -75.6, -230.5, 21.5, 5)]
        for grow, name, high in ((1.1, "rubber", .25), (0, "titan", .95)):
            solid = sweep("plate_cut", [(x * 24, p[1], p[2], p[3] + grow, 21) for p in edge], "body", side=(0, 1, 0), power=3.4, dome=False)
            trims.append(panel("cover", body, solid, name, high))
        # Three slanted flutes milled into the back of each cover.
        for i in range(3):
            z = -175.5 - i * 4.6
            cut = sweep("flute", [(x * 24, -87 + i * .8, z + 2.6, .75, 21), (x * 24, -66 - i * .8, z - 2.6, .75, 21)], "body", side=(0, 0, 1), power=2.2, sides=16, n=4, dome=False)
            trims.append(panel("flute", body, cut, "rubber", 1.12))
    trims.append(panel("seam", body, block((-.45, -110, -260), (.45, -20, -150)), "rubber", .22))
    cover = [t for t in trims if t.name.startswith("cover") and t.data.materials[0].name == "titan"][-1]
    for y, z in ((-64, -189), (-87, -189), (-89, -222), (-62.5, -222)):
        trims.append(lathe("screw", [(0, 1.2), (2.2, 1.2), (2.4, .4), (2.4, -2), (0, -2)], "steel", at=(0, 0, 0), along="x", sides=24, bevel=.3))
        s = trims[-1]
        # Set on the cover's own face.
        hit, at, normal, _ = cover.ray_cast(G((60, y, z)), G((-1, 0, 0)))
        rot = Vector((1, 0, 0)).rotation_difference(normal).to_matrix().to_4x4() if hit else Matrix()
        assert hit, ('no cover under the screw', y, z)
        s.data.transform(Matrix.Translation(at if hit else G((20, y, z))) @ rot)
    # Its size, on both flanks of the stem.
    trims += lettering("3000", (0, -38.5, -223), 5.4, body)
    b = part("Body", (0, 0, 0), [body] + trims)

    s = [
        lathe("skirt", [(20, -254), (39.4, -254), (39.8, -257), (38.2, -262), (35.0, -263.4), (20, -263.4)], "metal", bevel=.9),
        lathe("line", [(20, -263.4), (34.4, -263.6), (35.5, -270), (35.8, -281), (35.5, -293), (34.2, -299.2), (20, -299.2)], "braid", bevel=1.2, sides=128),
        lathe("lip", [(20, -299), (36.6, -299.2), (38.4, -300.6), (38.6, -302.4), (36.8, -304.6), (29, -307.2), (22, -307.6), (18, -307.6)], "metal", bevel=.9, sides=128),
        lathe("lip2", [(30.6, -306.2), (33.6, -305.4), (33.6, -304.4), (30.6, -304.4)], "gold", bevel=.3, sides=128),
        lathe("drag", [(0, -319.4), (9, -319.4), (16.6, -317.6), (18.8, -314.4), (19.4, -308.8), (18.6, -306.8), (0, -306.8)], "body", bevel=1.3, sides=192, knurl=(32, -316.6, -307.6, .055)),
        lathe("cap", [(0, -320.8), (6.2, -320.6), (7.6, -319.6), (7.6, -318), (0, -318)], "gold", bevel=.6),
    ]
    sp = part("Spool", (0, 0, 0), s)

    cup = lathe("cup", [(12, -236.6), (27.6, -236.6), (33.6, -239), (40.6, -247), (42.6, -254), (42.6, -262), (40.8, -262), (40.4, -255), (12, -255)], "body", bevel=1.4)
    arms = [cup]
    for x in (-1, 1):
        arms.append(sweep("arm", [(x * 39, AXIS_Y, -246, 13, 2.6), (x * 42.6, AXIS_Y, -256, 11, 3.0), (x * 45.2, AXIS_Y, -268, 8, 2.9), (x * 46.2, AXIS_Y, -279, 6.6, 2.8), (x * 46.2, AXIS_Y, -283, 6.2, 2.8)], "body", side=(0, 1, 0), power=2.4))
    cast = fuse("RotorCast", arms, "body", voxel=.45, smooth=5)
    caps = [lathe("ring", [(30, -236.2), (33.0, -237.2), (33.6, -238.8), (30, -238.8)], "gold", bevel=.3)]
    for x in (-1, 1):
        caps.append(lathe("pin", [(0, x * 50.4), (3.4, x * 50.2), (4.8, x * 49.0), (4.8, x * 45), (0, x * 45)], "steel", at=(0, AXIS_Y, -281), along="x", sides=40, bevel=.5))
    ro = part("Rotor", (0, AXIS_Y, -281), [cast] + caps)

    wire = [(46.6, AXIS_Y, -281)]
    for i in range(1, 41):
        t = math.pi * i / 40
        wire.append((46 * math.cos(t), AXIS_Y - 34 * math.sin(t), -281 - 47 * math.sin(t) - 28 * (t / math.pi) ** 4))
    ba = [
        sweep("wire", [p + (1.25, 1.25) for p in wire[:-1]] + [(-44.5, AXIS_Y, -309, 1.6, 1.6)], "steel", side=(0, 0, 1), power=2.0, sides=14, n=2),
        sweep("lever", [(-47.6, AXIS_Y, -279, 5.2, 1.7), (-48.4, AXIS_Y, -290, 4.4, 1.7), (-48.4, AXIS_Y, -302, 4.0, 1.6), (-48.0, AXIS_Y, -309, 4.4, 1.6)], "metal", side=(0, 1, 0), power=2.6),
        lathe("roller", [(1, -47), (3.5, -47), (3.0, -45), (3.0, -43.4), (3.6, -41.6), (1, -41.6)], "gold", at=(0, AXIS_Y, -309), along="x", sides=40, bevel=.4),
        lathe("nose", [(0, -38.6), (2.4, -39.4), (3.4, -41.6), (0, -41.6)], "steel", at=(0, AXIS_Y, -309), along="x", sides=32, bevel=.6),
        lathe("hinge", [(0, 48.2), (3.6, 48.2), (3.6, 44), (0, 44)], "metal", at=(0, AXIS_Y, -281), along="x", sides=32, bevel=.5),
    ]
    bl = part("Bail", (0, AXIS_Y, -281), ba)

    cr = [
        lathe("hub", [(0, -51.4), (4.4, -51.2), (6.4, -49.8), (9.6, -48.8), (10.4, -46.6), (10.4, -43.2), (0, -43.2)], "metal", at=(0, AXIS_Y, -211), along="x", bevel=.7),
        lathe("nut", [(0, -53.2), (3.0, -53.2), (3.8, -52.2), (3.8, -50), (0, -50)], "gold", at=(0, AXIS_Y, -211), along="x", sides=6, bevel=0),
        sweep("arm", [(-47.2, -72, -214.5, 6.6, 2.4), (-48.4, -80, -207.5, 6.4, 2.4), (-52.6, -93, -196, 5.0, 2.2), (-58.4, -108, -183, 4.5, 2.1), (-60.6, -118, -174, 5.4, 2.3)], "metal", side=(0, -.66, -.75), power=3.2),
        lathe("eye", [(0, -56.8), (5.4, -56.8), (6.2, -58.4), (6.2, -63.4), (4.6, -65.2), (0, -65.2)], "metal", at=(0, -118, -174), along="x", sides=48, bevel=.7),
        lathe("axle", [(0, -76), (2.6, -76), (2.6, -64), (0, -64)], "steel", at=(0, -118, -174), along="x", sides=32, bevel=.3),
    ]
    ck = part("Crank", (0, AXIS_Y, -211), cr)
    export([b, sp, ro, bl, ck], "reel.glb")


# --- The rod's handle -------------------------------------------------------------

def handle():
    o = (0, 0, 0)
    parts = [
        lathe("butt", [(0, -63.4), (10, -63.8), (15.4, -66.4), (16.6, -71), (16.6, -77), (12, -77)], "rubber", at=o, bevel=1.4),
        lathe("medal", [(0, -62.9), (7.6, -62.9), (8.2, -63.3), (8.2, -65), (0, -65)], "titan", at=o, bevel=.25),
        lathe("medal2", [(8.2, -65), (8.2, -63.0), (9.4, -63.0), (9.4, -65)], "gold", at=o, bevel=.2),
        lathe("buttring", [(12, -77), (16.2, -77), (16.2, -79.6), (12, -79.6)], "gold", at=o, bevel=.4),
        lathe("grip", [(10, -79.6), (15.6, -79.8), (16.0, -92), (15.0, -112), (13.9, -134), (14.4, -154), (16.0, -168), (16.2, -174.6), (10, -174.6)], "cork", at=o, bevel=1.2),
        lathe("gripring", [(10, -174.6), (16.5, -174.6), (16.5, -177.4), (10, -177.4)], "gold", at=o, bevel=.5),
        lathe("hood", [(10, -177.4), (17.0, -177.4), (17.6, -181), (17.2, -188), (15.8, -191), (10, -191)], "metal", at=o, bevel=.9),
        lathe("seat", [(10, -190), (15.4, -190), (15.9, -204), (16.0, -222), (15.6, -242), (14.8, -262), (10, -262)], "carbon", at=o, bevel=.8),
        lathe("hood2", [(10, -260), (16.2, -260), (17.0, -263), (17.0, -271), (16.2, -273), (10, -273)], "metal", at=o, bevel=.8),
        lathe("nut", [(10, -273), (16.8, -273), (16.8, -284), (15.8, -285.6), (10, -285.6)], "metal", at=o, bevel=.7, sides=192, knurl=(40, -283.6, -274.6, .05)),
        lathe("nutring", [(10, -285.6), (15.0, -285.6), (15.0, -287.6), (10, -287.6)], "gold", at=o, bevel=.4),
        lathe("fore", [(6, -287.6), (14.6, -287.8), (14.9, -296), (13.6, -312), (10.8, -330), (9.6, -338), (6, -338)], "cork", at=o, bevel=1.0),
        lathe("check", [(6, -338), (10.0, -338), (10.4, -339.6), (9.4, -342.4), (8.2, -344), (6, -344)], "gold", at=o, bevel=.5),
    ]
    export([part("Handle", (0, 0, 0), parts)], "rod_handle.glb")


# --- The electric bite alarm --------------------------------------------------------

def alarm():
    """Stands on the front post: the rod lies along Z in the notch between the
    ears, over the wheel. The face looks back at the angler (+Z)."""
    o = (0, 0, 0)
    trunk = sweep("trunk", [(0, -58, 0, 15.5, 10.0), (0, -50, 0, 18.5, 11.2), (0, -34, 0, 21.0, 11.8), (0, -18, 0, 23.6, 11.4), (0, -8, 0, 25.0, 10.6)], "body", power=4.2)
    solids = [trunk]
    for x in (-1, 1):
        solids.append(sweep("ear", [(x * 18.6, -14, 0, 6.6, 10.4), (x * 19.8, 0, 0, 5.8, 9.6), (x * 21.4, 14, 0, 4.7, 8.4), (x * 22.6, 23, 0, 3.4, 6.8)], "body", power=3.4))
    cast = fuse("AlarmCast", solids, "rubber", voxel=.5, smooth=6, target=14000)
    # The face: one glossy cover let into the front, following the casting.
    face = sweep("face_cut", [(0, -53, 11, 11.5, 9), (0, -44, 11, 14.0, 9), (0, -30, 11, 16.6, 9), (0, -15.5, 11, 18.6, 9)], "body", power=4.6, dome=False)
    rim = sweep("rim_cut", [(0, -54, 11, 12.6, 9), (0, -44, 11, 15.1, 9), (0, -30, 11, 17.7, 9), (0, -14.4, 11, 19.7, 9)], "body", power=4.6, dome=False)
    bits = [panel("rim", cast, rim, "titan", .35), panel("face", cast, face, "body", 1.3)]
    # Slots for the sound, side by side, and three small dials under them.
    z = 12.9
    for i in range(5):
        y = -19.6 - i * 2.5
        half = 8.6 - i * .5
        bits.append(sweep("slot", [(-half, y, z, .55, .5), (half, y, z, .55, .5)], "rubber", side=(0, 1, 0), power=2.2, sides=16, n=4))
    for i, x in enumerate((-9.2, 0, 9.2)):
        at = (x, -39.6, 0)
        bits.append(lathe("dialring", [(2.4, 13.0), (4.1, 13.0), (4.1, 11), (2.4, 11)], "titan", at=at, sides=48, bevel=.25))
        bits.append(lathe("dial", [(0, 16.0), (2.6, 16.0), (3.2, 15.2), (3.4, 12), (0, 12)], "metal", at=at, sides=96, bevel=.4, knurl=(20, 12.0, 15.1, .10)))
        bits.append(sweep("mark", [(x, -39.6, 16.05, .28, .12), (x, -37.6, 16.05, .28, .12)], "rubber", sides=12, n=3))
    bits.append(sweep("socket", [(0, -48.6, 11.9, 2.3, 1.0), (0, -48.0, 11.9, 2.3, 1.0)], "titan", power=2.4, sides=24, n=3))
    # The wheel the line runs over, in its bearing cheeks.
    bits.append(lathe("wheel", [(0, -11.6), (4.6, -11.4), (5.0, -10.4), (3.3, -4.6), (2.9, 0), (3.3, 4.6), (5.0, 10.4), (4.6, 11.4), (0, 11.6)], "metal", at=(0, -2.4, 0), along="x", sides=64, bevel=.8))
    # Screwed to the post: a lock ring and a threaded stud.
    stud = [(0, -78), (3.6, -78)]
    for i in range(9): stud += [(4.6, -77.2 + i * 1.3), (3.8, -76.55 + i * 1.3)]
    bits.append(turned_up("stud", stud + [(3.8, -64), (0, -64)], "gold"))
    bits.append(turned_up("lock", [(0, -65.6), (8.6, -65.6), (9.4, -64.8), (9.4, -61.6), (8.6, -60.6), (0, -60.6)], "metal", knurl=30))
    body = part("Alarm", (0, 0, 0), [cast] + bits)
    lamps = []
    for x in (-1, 1):
        # A lens let into each ear, seen from behind and from the side.
        lamps.append(sweep("lens", [(x * 19.9, 1.5, 8.6, 2.3, 2.0), (x * 20.8, 9, 8.0, 2.2, 2.0), (x * 21.9, 16.5, 7.0, 1.7, 1.7)], "lamp", power=2.4, sides=32))
    lamp = part("Lamp", (0, 0, 0), lamps)
    rod = [turned_up("whip", [(0, 66), (.8, 65), (1.0, 30), (1.2, 26), (1.2, 18), (0, 18)], "rubber", at=(17.5, 0, -5)),
           turned_up("tip", [(0, 69.5), (1.7, 68.6), (2.1, 67), (1.7, 65.2), (0, 64.6)], "rubber", at=(17.5, 0, -5)),
           turned_up("base", [(0, 28), (2.0, 28), (2.6, 26), (2.8, 12), (0, 12)], "titan", at=(17.5, 0, -5))]
    aerial = part("Aerial", (0, 0, 0), rod)
    export([body, lamp, aerial], "alarm.glb")


def turned_up(name, profile, material, at=(0, 0, 0), knurl=0):
    """A lathe standing upright: (radius, height)."""
    ob = lathe(name, profile, material, at=(0, 0, 0), sides=64, bevel=.25,
               knurl=(knurl, min(p[1] for p in profile), max(p[1] for p in profile), .06) if knurl else None)
    # Its axle is the game's Z, which is Blender's -Y: stand it up.
    ob.data.transform(Matrix.Rotation(math.radians(-90), 4, "X"))
    ob.data.transform(Matrix.Translation(G(at)))
    return ob


os.makedirs(OUT, exist_ok=True)
reel()
handle()
alarm()
