"""Settles the tidal flat's stone-weir wall from the Doksal rubble pack in
Blender rigid body physics (headless) and writes the pose list for the game.
No physics is run at game runtime.

Run:
  blender.exe -b --factory-startup --python tools/scenery/weir_wall/make_wall.py -- \
      [--pack <Doksal folder>] [--out <weir_wall.json>] [--ground <weir_ground.bin>] \
      [--dist <weir_dist.bin>]

The pack folder is read whole: manifest.json gives the forms (big stones and
fillers, their dimensions, bottom and convex hull), geo/<form>_L0.glb gives
the visual bounds and hulls are the supplied convex collision shapes.
The wall is a ring on the real local tide-flat ground (weir_ground.bin, from
TidalShape.height in ring-local coordinates). Big stones go down first in
courses, broad face down and long axis radial, with fillers chinking the base;
each course is then dropped onto the last. The 74 collapse slots of
scripts/fishing/Weir.gd each get 3-5 upper stones that lie on the convex-hull
face holding their centre of mass and settle 3.4-5.4 cm into the outer foot,
deeper for larger stones. Poses carry world heights, so TidalWeir adds no
ground again. write_dist_map also bakes weir_dist.bin: the world-aligned 2.5 cm
distance from the ground to every standing wall stone's foot (0 at a stone, 255
at 8 cm), which the mud shader reads for contact shadow. Fallen stones move in
and out of the wall at runtime, so TidalWeir draws their contact shadow as
per-slot ground decals instead of baking them here.
"""
import bpy
import bmesh
import json
import math
import os
import random
import struct
import sys
import time
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
PROJECT = os.path.join(REPO, 'fishing_3d')
DEFAULT_PACK = os.path.join(PROJECT, 'assets', 'Doksal')
DEFAULT_GROUND = os.path.join(HERE, 'weir_ground.bin')
DEFAULT_OUT = os.path.join(PROJECT, 'maps', 'photoreal', 'weir_wall.json')
DEFAULT_DIST = os.path.join(PROJECT, 'maps', 'photoreal', 'weir_dist.bin')

# World frame of the weir (Weir.gd SITE / SPAWN) and the baked foot-distance
# map read by TidalMud.gd, TidalMud.gdshader and TidalMud.drawn_vertex:
# 841 x 841 cells of 2.5 cm over 21 m, white at 8 cm away from any stone,
# black under/at a stone's foot.
SITE = (13.0, -10.0)
SPAWN = (0.0, 19.2)
DIST_SPAN = 21.0
DIST_N = 841
DIST_STEP = DIST_SPAN / DIST_N
DIST_AT = (SITE[0] - DIST_SPAN * 0.5, SITE[1] - DIST_SPAN * 0.5)
DIST_RANGE = 0.08

SEED = 20261226
COLUMNS = 76
R_IN = 7.00          # inner foot radius (inner diameter 14.0 m)
R_OUT = 8.45         # outer foot radius (base width 1.45 m)
TOP_W = 0.50         # form width at the top (0.45-0.80 required)
H_WALL = 0.62        # form wall height; stones mound a little over
H_LIP = 0.95         # temporary chute above the wall top
R_MID = (R_IN + R_OUT) * 0.5
TOP_IN = R_MID - TOP_W * 0.5
TOP_OUT = R_MID + TOP_W * 0.5
GAP_HALF = 0.110     # entrance half-angle about local angle 0
FPS = 24
MAX_REL_TOP = 0.86   # stones higher than this above local ground are cut
MIN_REL_BOT = -0.10  # stones sunk deeper than this are cut
SINK = 0.055         # every stone settles this deep into soft mud
FLAT_LIMIT = 25.0    # degrees the longest axis may rise from the horizontal
EXPOSE_TOP = 0.25    # final centre height above ground: top rows must lie flat
EXPOSE_R = 7.85      # centre radius: outer stones must lie flat


def args():
    pack, out, ground, dist = DEFAULT_PACK, DEFAULT_OUT, DEFAULT_GROUND, DEFAULT_DIST
    a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    i = 0
    while i < len(a):
        if a[i] == '--pack': pack = a[i + 1]; i += 2
        elif a[i] == '--out': out = a[i + 1]; i += 2
        elif a[i] == '--ground': ground = a[i + 1]; i += 2
        elif a[i] == '--dist': dist = a[i + 1]; i += 2
        else: i += 1
    return pack, out, ground, dist


# --- Coordinates ------------------------------------------------------------------
# Godot local mesh coordinates are glTF coordinates (x right, y up, z back).
# Blender imports them as (x, -z, y). g_vec maps Blender -> Godot.
def g_vec(v):
    return Vector((v.x, v.z, -v.y))


def g_basis(rot_b):
    """Columns of C R_b C^-1 for a Blender rotation (Godot local -> world)."""
    return [g_vec(rot_b.col[0]), g_vec(rot_b.col[2]), -g_vec(rot_b.col[1])]


def wrap(a):
    return (a + math.pi) % (2.0 * math.pi) - math.pi


# --- Ground height field ------------------------------------------------------------
class Ground:
    """Local ring ground heights (absolute world y), sampled in Blender ring x,y."""
    def __init__(self, path):
        d = open(path, 'rb').read()
        self.x0, self.y0, self.step = struct.unpack_from('<fff', d, 0)
        self.nx, self.ny = struct.unpack_from('<II', d, 12)
        self.h = struct.unpack_from('<%df' % (self.nx * self.ny), d, 20)

    def at(self, x, y):
        fx = max(0.0, min(float(self.nx - 1.001), (x - self.x0) / self.step))
        fy = max(0.0, min(float(self.ny - 1.001), (y - self.y0) / self.step))
        ix = int(fx); iy = int(fy)
        tx = fx - ix; ty = fy - iy
        n = self.nx
        h = self.h
        a = h[iy * n + ix] * (1.0 - tx) + h[iy * n + ix + 1] * tx
        b = h[(iy + 1) * n + ix] * (1.0 - tx) + h[(iy + 1) * n + ix + 1] * tx
        return a * (1.0 - ty) + b * ty


# --- Pack loading -------------------------------------------------------------------
def glb_geometry(path):
    """Unique vertices and triangles of the first primitive, in glTF coords."""
    d = open(path, 'rb').read()
    jl, jt = struct.unpack_from('<II', d, 12)
    j = json.loads(d[20:20 + jl])
    off = 20 + jl
    bl, bt = struct.unpack_from('<II', d, off)
    bin_data = d[off + 8:off + 8 + bl]
    pr = j['meshes'][0]['primitives'][0]

    def read_acc(ai):
        ac = j['accessors'][ai]
        bv = j['bufferViews'][ac['bufferView']]
        start = bv.get('byteOffset', 0) + ac.get('byteOffset', 0)
        ncomp = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[ac['type']]
        ctype = {5126: 'f', 5123: 'H', 5125: 'I', 5121: 'B'}[ac['componentType']]
        size = struct.calcsize('<' + ctype) * ncomp
        stride = bv.get('byteStride', size)
        out = []
        for i in range(ac['count']):
            v = struct.unpack_from('<' + ctype * ncomp, bin_data, start + i * stride)
            out.append(v[0] if ncomp == 1 else v)
        return out

    raw = read_acc(pr['attributes']['POSITION'])
    idx = read_acc(pr['indices']) if 'indices' in pr else list(range(len(raw)))
    uniq = {}
    verts = []
    remap = []
    for p in raw:
        key = (round(p[0], 4), round(p[1], 4), round(p[2], 4))
        if key not in uniq:
            uniq[key] = len(verts)
            verts.append(Vector(key))
        remap.append(uniq[key])
    tris = []
    for t in range(0, len(idx) - 2, 3):
        tris.append((remap[idx[t]], remap[idx[t + 1]], remap[idx[t + 2]]))
    return verts, tris


def load_pack(folder):
    man = json.load(open(os.path.join(folder, 'manifest.json'), encoding='utf-8'))
    forms = []
    for f in man['forms']:
        name = f['name']
        large = bool(f.get('large', False))
        hull_g = [Vector(p) for p in f['hull_points']]
        hull_b = [Vector((p.x, -p.z, p.y)) for p in hull_g]
        vis_g, vis_tri = glb_geometry(os.path.join(folder, 'geo', name + '_L0.glb'))
        vis_b = [Vector((p.x, -p.z, p.y)) for p in vis_g]
        mn = Vector((min(p.x for p in vis_b), min(p.y for p in vis_b), min(p.z for p in vis_b)))
        mx = Vector((max(p.x for p in vis_b), max(p.y for p in vis_b), max(p.z for p in vis_b)))
        hmn = Vector((min(p.x for p in hull_b), min(p.y for p in hull_b), min(p.z for p in hull_b)))
        hmx = Vector((max(p.x for p in hull_b), max(p.y for p in hull_b), max(p.z for p in hull_b)))
        seen = set()
        vis_u = []
        for p in vis_b:
            key = (round(p.x, 5), round(p.y, 5), round(p.z, 5))
            if key in seen:
                continue
            seen.add(key)
            vis_u.append(p)
        forms.append({'name': name, 'large': large, 'hull_b': hull_b,
                      'vis_b': vis_b, 'vis_u': vis_u, 'vis_np': np.array([(p.x, p.y, p.z) for p in vis_u], dtype=np.float32),
                      'vis_tri': vis_tri, 'min': mn, 'max': mx,
                      'hmin': hmn, 'hmax': hmx,
                      'long': mx.x - mn.x, 'wide': mx.y - mn.y, 'deep': mx.z - mn.z,
                      'manifest': f})
    return forms


# --- Blender setup ------------------------------------------------------------------
def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.frame_start = 1
    sc.frame_end = 600
    sc.unit_settings.system = 'METRIC'


def proxy_mesh(form, idx):
    bm = bmesh.new()
    verts = [bm.verts.new(p) for p in form['hull_b']]
    res = bmesh.ops.convex_hull(bm, input=verts)
    interior = res.get('geom_interior', [])
    if interior:
        bmesh.ops.delete(bm, geom=interior, context='VERTS')
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new('hull_%02d_%s' % (idx, form['name']))
    bm.to_mesh(me)
    bm.free()
    me.update()
    return me


def _hull2d_pts(pts):
    p = sorted(set((round(q[0], 7), round(q[1], 7)) for q in pts))
    if len(p) <= 2:
        return p

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lo = []
    for q in p:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], q) <= 1e-9:
            lo.pop()
        lo.append(q)
    hi = []
    for q in reversed(p):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], q) <= 1e-9:
            hi.pop()
        hi.append(q)
    return lo[:-1] + hi[:-1]


def _poly_area(poly):
    a = 0.0
    for i in range(len(poly)):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % len(poly)]
        a += x0 * y1 - x1 * y0
    return abs(a) * 0.5


def _poly_margin(poly, q):
    """Signed distance inside a CCW convex polygon (negative outside)."""
    best = 1e9
    for i in range(len(poly)):
        ax, ay = poly[i]
        bx, by = poly[(i + 1) % len(poly)]
        ex, ey = bx - ax, by - ay
        el = math.hypot(ex, ey)
        if el < 1e-12:
            continue
        d = (ex * (q[1] - ay) - ey * (q[0] - ax)) / el
        if d < best:
            best = d
    return best


def _stable_face(form):
    """The convex-hull face whose interior holds the centre of mass, chosen to
    be the most balanced one (largest margin from the centre to its edges).
    Returns the rotation that puts that face on the ground (outward normal to
    -Z). Cached on the form."""
    if 'stable' in form:
        return form['stable']
    hull = form['hull_b']
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in hull]
    res = bmesh.ops.convex_hull(bm, input=vs)
    interior = res.get('geom_interior', [])
    if interior:
        bmesh.ops.delete(bm, geom=interior, context='VERTS')
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    tris = []
    for f in bm.faces:
        fv = [v.co.copy() for v in f.verts]
        for i in range(1, len(fv) - 1):
            tris.append((fv[0], fv[i], fv[i + 1]))
    bm.free()
    # Volume centroid of the convex hull (origin at the mesh pivot).
    vol6 = 0.0
    csum = Vector((0.0, 0.0, 0.0))
    for a, b, c in tris:
        v6 = a.dot(b.cross(c))
        vol6 += v6
        csum += (a + b + c) * (v6 / 4.0)
    if abs(vol6) > 1e-10:
        com = csum / vol6
    else:
        com = sum((p for p in hull), Vector((0.0, 0.0, 0.0))) / max(1, len(hull))
    # Group coplanar triangles into faces, outward normals checked against COM.
    groups = []
    for a, b, c in tris:
        n = (b - a).cross(c - a)
        ln = n.length
        if ln < 1e-10:
            continue
        n /= ln
        if n.dot(com - a) > 0.0:
            n = -n
        d = n.dot(a)
        for g in groups:
            if g['n'].dot(n) > 0.9995 and abs(g['d'] - d) < 0.001:
                g['pts'] += [a, b, c]
                break
        else:
            groups.append({'n': n, 'd': d, 'pts': [a, b, c]})
    dims = [(form['long'], Vector((1.0, 0.0, 0.0))),
            (form['wide'], Vector((0.0, 1.0, 0.0))),
            (form['deep'], Vector((0.0, 0.0, 1.0)))]
    long_axis = max(dims, key=lambda d: d[0])[1]
    cands = []
    for g in groups:
        n = g['n']
        d = g['d']
        u = n.cross(Vector((0.0, 0.0, 1.0)))
        if u.length < 0.1:
            u = n.cross(Vector((1.0, 0.0, 0.0)))
        u.normalize()
        v = n.cross(u)
        pts2 = [(u.dot(p), v.dot(p)) for p in g['pts']]
        poly = _hull2d_pts(pts2)
        if len(poly) < 3:
            continue
        area = _poly_area(poly)
        if area < 1e-5:
            continue
        cp = com - n * (n.dot(com) - d)
        margin = _poly_margin(poly, (u.dot(cp), v.dot(cp)))
        if margin <= 0.0:
            continue
        tilt = math.degrees(math.asin(max(-1.0, min(1.0, abs(n.dot(long_axis))))))
        cands.append({'n': n, 'area': area, 'margin': margin, 'tilt': tilt})
    if not cands:
        # Degenerate hull fallback: lay the supplied broad face flat.
        best = {'n': Vector((0.0, 0.0, -1.0)), 'area': 0.0, 'margin': 0.0, 'tilt': 0.0}
    else:
        flat = [c for c in cands if c['tilt'] <= 15.0]
        pool = flat if flat else cands
        best = max(pool, key=lambda c: (c['margin'], c['area']))
    n = best['n']
    q = n.rotation_difference(Vector((0.0, 0.0, -1.0)))
    form['stable'] = {'n': n.copy(), 'rot': q.to_matrix(), 'area': best['area'],
                      'margin': best['margin'], 'tilt': best['tilt']}
    print('STABLE %-22s face area %.4f margin %.4f tilt %4.1f n (%.2f %.2f %.2f)' % (
        form['name'], best['area'], best['margin'], best['tilt'], n.x, n.y, n.z), flush=True)
    return form['stable']


def profile_radii(z):
    if z <= H_WALL:
        t = max(0.0, z) / H_WALL
        return R_IN + (TOP_IN - R_IN) * t, R_OUT + (TOP_OUT - R_OUT) * t
    return TOP_IN, TOP_OUT


def make_passive(obj, friction=0.95):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.rigidbody.object_add(type='PASSIVE')
    obj.rigid_body.collision_shape = 'MESH'
    obj.rigid_body.friction = friction
    obj.rigid_body.restitution = 0.0
    obj.rigid_body.use_margin = True
    obj.rigid_body.collision_margin = 0.003
    obj.select_set(False)


def build_ground_slab(ground):
    """Passive collision surface of the real ground under the wall footprint."""
    bm = bmesh.new()
    n = 180
    lo, hi = -9.6, 9.6
    rows = []
    for j in range(n + 1):
        y = lo + (hi - lo) * j / n
        row = []
        for i in range(n + 1):
            x = lo + (hi - lo) * i / n
            row.append(bm.verts.new((x, y, ground.at(x, y))))
        rows.append(row)
    for j in range(n):
        for i in range(n):
            bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    me = bpy.data.meshes.new('ground_surface')
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new('ground_surface', me)
    bpy.context.scene.collection.objects.link(obj)
    make_passive(obj, 0.95)
    return obj


def build_shell(name, radius_at, angle_lo, angle_hi, outward_sign, ground):
    """Curved form strip in polar coords, following the real ground at its foot."""
    bm = bmesh.new()
    zs = [('g', 0.0), ('f', H_WALL * 0.40), ('f', H_WALL * 0.72), ('f', H_WALL), ('t', H_LIP)]
    segs = 180
    rows = []
    for kind, z in zs:
        r = radius_at(z)
        row = []
        for i in range(360 + 1):
            a = angle_lo + (angle_hi - angle_lo) * i / 360
            x = r * math.cos(a); y = r * math.sin(a)
            zz = ground.at(x, y) + z if kind == 'g' else z
            row.append(bm.verts.new((x, y, zz)))
        rows.append(row)
    for k in range(len(zs) - 1):
        for i in range(360):
            bm.faces.new((rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new('thick', 'SOLIDIFY')
    mod.thickness = 0.07
    mod.offset = outward_sign
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    make_passive(obj, 0.92)
    return obj


def build_form(sc, ground):
    a0, a1 = GAP_HALF, 2.0 * math.pi - GAP_HALF
    inner = build_shell('form_inner', lambda z: profile_radii(z)[0], a0, a1, 1.0, ground)
    outer = build_shell('form_outer', lambda z: profile_radii(z)[1], a0, a1, -1.0, ground)
    caps = []
    for a in (GAP_HALF, -GAP_HALF):
        # end caps stand on the ground level at mid width; tall enough for the chute
        zc = ground.at(R_MID * math.cos(a), R_MID * math.sin(a)) + H_LIP * 0.5
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(R_MID * math.cos(a), R_MID * math.sin(a), zc))
        cap = bpy.context.object
        cap.name = 'form_cap'
        cap.scale = (1.8, 0.10, H_LIP + 0.35)
        cap.rotation_euler = (0.0, 0.0, a)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        make_passive(cap, 0.92)
        caps.append(cap)
    return [inner, outer] + caps


# --- Stones --------------------------------------------------------------------------
def rock_quat(angle, rng, tilt_deg, yaw_deg):
    """Broad face down, long axis radial (local X -> radial), small tilt."""
    roll = math.radians(rng.uniform(-tilt_deg, tilt_deg))
    pitch = math.radians(rng.uniform(-tilt_deg, tilt_deg))
    yaw = math.radians(rng.uniform(-yaw_deg, yaw_deg))
    # local tilt about X (roll) and Y (pitch), then yaw to the radial angle
    r = Matrix.Rotation(angle + yaw, 4, 'Z') @ Matrix.Rotation(roll, 4, 'X') @ Matrix.Rotation(pitch, 4, 'Y')
    return r.to_quaternion()


def add_rock(sc, idx, kind, mesh, rng, pos, angle, tilt_deg, yaw_deg, large):
    obj = bpy.data.objects.new('rock_%04d' % idx, mesh)
    sc.collection.objects.link(obj)
    obj.location = Vector(pos)
    obj.rotation_mode = 'QUATERNION'
    obj.rotation_quaternion = rock_quat(angle, rng, tilt_deg, yaw_deg)
    obj['kind_idx'] = kind
    obj['large'] = bool(large)
    obj['friction'] = rng.uniform(0.82, 0.95)
    return {'obj': obj, 'kind': kind, 'large': bool(large), 'friction': obj['friction']}


def configure_rocks(made, forms):
    if not made:
        return
    bpy.ops.object.select_all(action='DESELECT')
    for r in made:
        r['obj'].select_set(True)
    bpy.context.view_layer.objects.active = made[0]['obj']
    bpy.ops.rigidbody.objects_add(type='ACTIVE')
    for r in made:
        obj = r['obj']
        rb = obj.rigid_body
        f = forms[r['kind']]
        sx, sy, sz = f['hmax'].x - f['hmin'].x, f['hmax'].y - f['hmin'].y, f['hmax'].z - f['hmin'].z
        rb.collision_shape = 'CONVEX_HULL'
        rb.friction = r.get('friction', 0.88)
        rb.restitution = 0.0
        rb.linear_damping = 0.28
        rb.angular_damping = 0.55
        rb.use_margin = True
        rb.collision_margin = 0.003
        rb.mass = max(0.15, 0.55 * sx * sy * sz * 2100.0)
        obj.select_set(False)


def advance(sc, n, label=''):
    t0 = time.time()
    for i in range(n):
        sc.frame_set(sc.frame_current + 1)
        if label and (i + 1) % 20 == 0:
            print('  frames %s %d/%d %.1fs' % (label, i + 1, n, time.time() - t0), flush=True)


def pick_big(rng, forms, large):
    ids = [i for i, f in enumerate(forms) if f['large'] == large]
    return rng.choice(ids)


def pick_sized(rng, forms, ids, target):
    """Pick a big stone whose size sits near `target` (0 smallest .. 1 biggest).
    Lower/outer courses target big forms, inner/top courses small ones, so the
    wall reads as graded stonework and not one size sprinkled everywhere."""
    ranked = sorted(set(ids), key=lambda i: max(forms[i]['long'], forms[i]['wide'], forms[i]['deep']))
    if len(ranked) == 1:
        return ranked[0]
    ws = []
    for pos, i in enumerate(ranked):
        rank = pos / float(len(ranked) - 1)
        ws.append(math.exp(-((rank - target) ** 2) / (2.0 * 0.15 * 0.15)))
    u = rng.random() * sum(ws)
    acc = 0.0
    for i, w in zip(ranked, ws):
        acc += w
        if u <= acc:
            return i
    return ranked[-1]


def big_rows(rng, forms, ground, large, kind_ids, layer, nrows, row_lo, row_hi,
             z_level, gap_extra, tilt_deg, yaw_deg, wave, per_row_cap=None,
             clearance=0.022, angle_gap=None):
    """Stones in evenly staggered rows across the form, long axis radial.
    Bigger forms go to the lower and outer courses, smaller ones inward/up."""
    out = []
    if angle_gap is None:
        angle_gap = GAP_HALF + 0.022
    span_a = math.tau - 2.0 * angle_gap
    # average tangential width of the chosen stone kinds (Blender local Y)
    avg_w = sum(forms[i]['wide'] for i in kind_ids) / float(len(kind_ids))
    lift = 1.0 - max(0.0, min(1.0, z_level / 0.35))
    # The low courses lean big over most of their width so roughly a sixth of
    # the base stones are 45-50 cm slabs; upper courses fall off faster.
    t_min = 0.02 + 0.30 * lift
    t_max = 0.42 + 0.57 * lift
    curve = 1.0 - 0.5 * lift
    for row in range(nrows):
        frac = row_lo + (row_hi - row_lo) * (row / float(nrows - 1) if nrows > 1 else 0.5)
        frac_t = frac ** curve
        r_guess = R_IN + (R_MID - R_IN) + (frac - 0.5) * 1.0
        step_ang = (avg_w + gap_extra) / r_guess
        count = max(6, int(span_a / step_ang))
        if per_row_cap is not None:
            count = min(count, per_row_cap)
        if nrows > 1:
            off = 0.5 * (row % 2)
        else:
            off = 0.0
        for k in range(count):
            a = angle_gap + (k + 0.5 + off) * span_a / count
            a += rng.uniform(-0.18, 0.18) * span_a / count
            if a <= angle_gap or a >= math.tau - angle_gap:
                continue
            kind = pick_sized(rng, forms, kind_ids, t_min + (t_max - t_min) * frac_t)
            f = forms[kind]
            # radial fit inside the form profile at this course height
            ri, ro = profile_radii(min(H_WALL, z_level + f['wide'] * 0.5))
            hx = max(abs(f['min'].x), abs(f['max'].x))
            lo = ri + hx + 0.012
            hi = ro - hx - 0.012
            if hi < lo:
                r = (ri + ro) * 0.5
            else:
                r = lo + (hi - lo) * frac + rng.uniform(-0.02, 0.02)
                r = max(lo, min(hi, r))
            x = r * math.cos(a); y = r * math.sin(a)
            z = ground.at(x, y) + z_level + clearance - f['hmin'].z
            out.append({'kind': kind, 'x': x, 'y': y, 'z': z, 'angle': a,
                        'tilt': tilt_deg, 'yaw': yaw_deg, 'large': large,
                        'wave': wave, 'kind_group': 'big'})
    return out


def filler_specs(rng, forms, ground, count, z_top, z_jitter=0.03, clearance=0.02,
                 angle_gap=GAP_HALF + 0.07, radial_lo=0.02, radial_hi=0.98, wave='fill'):
    fids = [i for i, f in enumerate(forms) if not f['large']]
    out = []
    for _ in range(count):
        kind = rng.choice(fids)
        f = forms[kind]
        ri, ro = profile_radii(min(H_WALL, z_top))
        frac = rng.uniform(radial_lo, radial_hi)
        hx = max(abs(f['min'].x), abs(f['max'].x))
        r = ri + 0.02 + (ro - ri - 0.04) * frac
        a = rng.uniform(angle_gap, math.tau - angle_gap)
        x = r * math.cos(a); y = r * math.sin(a)
        z = ground.at(x, y) + z_top + rng.uniform(-z_jitter, z_jitter) + clearance - f['hmin'].z
        out.append({'kind': kind, 'x': x, 'y': y, 'z': z, 'angle': a,
                    'tilt': 25.0, 'yaw': 180.0, 'large': False,
                    'wave': wave, 'kind_group': 'fill'})
    return out


def simulate(sc, forms, ground):
    rng = random.Random(SEED)
    build_ground_slab(ground)
    build_form(sc, ground)
    big = [i for i, f in enumerate(forms) if f['large']]
    small = [i for i, f in enumerate(forms) if not f['large']]
    # Bigger/taller stones are more likely in the base course; smaller plates cap.
    base_pref = sorted(big, key=lambda i: -forms[i]['wide'] * forms[i]['deep'])
    mid_pref = big
    # course specs
    waves = []
    waves.append(('base', big_rows(rng, forms, ground, True, base_pref, 0, 4, 0.0, 1.0,
                                   0.0, 0.026, 4.0, 3.0, 'base'), 46))
    waves.append(('base_fill', filler_specs(rng, forms, ground, 150, 0.10, 0.025, 0.03,
                                           radial_lo=0.02, radial_hi=0.98, wave='base_fill'), 20))
    waves.append(('course2', big_rows(rng, forms, ground, True, mid_pref, 1, 3, 0.05, 0.95,
                                      0.165, 0.034, 6.0, 4.0, 'course2'), 38))
    waves.append(('fill2', filler_specs(rng, forms, ground, 105, 0.34, 0.025, 0.025,
                                        radial_lo=0.10, radial_hi=0.90, wave='fill2'), 20))
    waves.append(('course3', big_rows(rng, forms, ground, True, mid_pref, 2, 2, 0.14, 0.86,
                                      0.315, 0.052, 8.0, 5.0, 'course3'), 32))
    waves.append(('fill3', filler_specs(rng, forms, ground, 75, 0.47, 0.025, 0.025,
                                        radial_lo=0.16, radial_hi=0.84, wave='fill3'), 20))
    waves.append(('fill4', filler_specs(rng, forms, ground, 60, 0.57, 0.02, 0.025,
                                        radial_lo=0.22, radial_hi=0.78, wave='fill4'), 20))

    all_specs = []
    for label, specs, frames in waves:
        all_specs += specs
    print('SPECS %d rocks (big %d fill %d)' % (
        len(all_specs), sum(1 for s in all_specs if s['large']),
        sum(1 for s in all_specs if not s['large'])), flush=True)
    # Create all objects first (shared hull mesh per kind) and add rigid bodies per wave.
    meshes = [proxy_mesh(forms[i], i) for i in range(len(forms))]
    made = []
    for idx, sp in enumerate(all_specs):
        rr = add_rock(sc, idx, sp['kind'], meshes[sp['kind']], rng,
                      (sp['x'], sp['y'], sp['z']), sp['angle'], sp['tilt'], sp['yaw'], sp['large'])
        made.append(rr)
    bpy.context.view_layer.update()
    cursor = 0
    for label, specs, frames in waves:
        group = made[cursor:cursor + len(specs)]
        cursor += len(specs)
        configure_rocks(group, forms)
        bpy.context.view_layer.update()
        pcs = [r['obj'].matrix_world.translation for r in group]
        print('  %-9s %3d rocks z %.2f..%.2f' % (label, len(group), min(p.z for p in pcs), max(p.z for p in pcs)), flush=True)
        advance(sc, frames, label)
    advance(sc, 28, 'rest')
    return made


def relative_extents(obj, form, ground):
    mw = obj.matrix_world
    lo = 1e9; hi = -1e9; rmin = 1e9; rmax = 0.0
    x = mw.translation.x; y = mw.translation.y
    g = ground.at(x, y)
    for p in form['vis_b']:
        q = mw @ p
        lo = min(lo, q.z - g)
        hi = max(hi, q.z - g)
        rr = math.hypot(q.x, q.y)
        rmin = min(rmin, rr)
        rmax = max(rmax, rr)
    return lo, hi, rmin, rmax


def filter_rocks(rocks, forms, ground, label):
    kept = []
    dropped = 0
    n_in = n_top = n_bot = 0
    lo_min = 99.0; hi_max = -99.0
    for r in rocks:
        obj = r['obj']
        lo, hi, rmin, rmax = relative_extents(obj, forms[r['kind']], ground)
        lo_min = min(lo_min, lo); hi_max = max(hi_max, hi)
        inside = R_IN - 0.02 <= rmin and rmax <= R_OUT + 0.02
        if not inside: n_in += 1
        if hi > MAX_REL_TOP: n_top += 1
        if lo < MIN_REL_BOT: n_bot += 1
        if inside and hi <= MAX_REL_TOP and lo >= MIN_REL_BOT:
            kept.append(r)
        else:
            dropped += 1
            bpy.data.objects.remove(obj, do_unlink=True)
    print('KEEP %s %d of %d (dropped %d; outside %d high %d low %d; rel %.3f..%.3f)' % (
        label, len(kept), len(rocks), dropped, n_in, n_top, n_bot, lo_min, hi_max), flush=True)
    return kept


def shifted_visual(obj, form, drop, rot=None):
    off = Vector((0.0, 0.0, -drop))
    mw = obj.matrix_world
    if rot is not None:
        o = mw.translation
        return [o + rot @ p + off for p in form['vis_b']]
    return [mw @ p + off for p in form['vis_b']]


def lower_floating(rocks, forms, ground, drops, passes=5, target=0.004, min_gap=0.006):
    """Drop any stone whose visual mesh sits more than a few mm off the ground
    or its supporting stones (the convex collision hull can bridge a concave
    face), so no visible gap is left. Offsets only go down, in a parallel list;
    the physics objects themselves are left untouched."""
    total = 0
    max_drop = 0.0
    for it in range(passes):
        n = len(rocks)
        wv = []
        boxes = []
        bvhs = []
        for i, r in enumerate(rocks):
            f = forms[r['kind']]
            verts = shifted_visual(r['obj'], f, drops[i], r.get('flat'))
            wv.append(verts)
            boxes.append((Vector((min(p.x for p in verts), min(p.y for p in verts), min(p.z for p in verts))),
                          Vector((max(p.x for p in verts), max(p.y for p in verts), max(p.z for p in verts)))))
            bvhs.append(BVHTree.FromPolygons(verts, f['vis_tri'], all_triangles=True))
        moved = 0
        for i, r in enumerate(rocks):
            obj = r['obj']
            com = obj.matrix_world.translation + Vector((0.0, 0.0, -drops[i]))
            verts = wv[i]
            ok_ground = [p for p in verts if p.z <= com.z + 0.01]
            best = min((p.z - ground.at(p.x, p.y) for p in ok_ground), default=1e9)
            if best > min_gap:
                mn, mx = boxes[i]
                cand = []
                for j in range(n):
                    if j == i:
                        continue
                    b0, b1 = boxes[j]
                    if (mx.x + 0.12 < b0.x or mn.x - 0.12 > b1.x or
                            mx.y + 0.12 < b0.y or mn.y - 0.12 > b1.y or
                            mx.z + 0.12 < b0.z or mn.z - 0.12 > b1.z):
                        continue
                    cand.append(j)
                for p in verts:
                    if p.z > com.z + 0.006:
                        continue
                    for j in cand:
                        res = bvhs[j].find_nearest(p, 0.16)
                        if res[3] is not None and res[3] < best:
                            best = res[3]
                            if best <= min_gap:
                                break
                    if best <= min_gap:
                        break
            if best > min_gap:
                drop = min(best - target, 0.12)
                if drop > 0.001:
                    drops[i] += drop
                    moved += 1
                    total += 1
                    max_drop = max(max_drop, drop)
        print('LOWER pass %d moved %d max %.3f' % (it + 1, moved, max_drop), flush=True)
        if moved == 0:
            break
    print('LOWER total %d max drop %.3f' % (total, max_drop), flush=True)


def _hull2d_py(pts):
    p = sorted(set((round(q[0], 6), round(q[1], 6)) for q in pts))
    if len(p) <= 2:
        return p

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lo = []
    for q in p:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], q) <= 1e-6:
            lo.pop()
        lo.append(q)
    hi = []
    for q in reversed(p):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], q) <= 1e-6:
            hi.pop()
        hi.append(q)
    return lo[:-1] + hi[:-1]


def strict_contacts(rocks, forms, ground, drops, touch=0.005):
    """Real drawn-mesh contacts within 5 mm: every stone must have two separate
    contact points (clustered 3 cm apart) on the mud or on another stone.
    Returns (bad_indices, nearest_gap_per_bad)."""
    n = len(rocks)
    wv = []
    boxes = []
    bvhs = []
    for i, r in enumerate(rocks):
        f = forms[r['kind']]
        vs = shifted_visual(r['obj'], f, drops[i], r.get('flat'))
        wv.append(vs)
        boxes.append((Vector((min(p.x for p in vs), min(p.y for p in vs), min(p.z for p in vs))),
                      Vector((max(p.x for p in vs), max(p.y for p in vs), max(p.z for p in vs)))))
        bvhs.append(BVHTree.FromPolygons(vs, f['vis_tri'], all_triangles=True))
    bad = []
    gaps = {}
    for i, r in enumerate(rocks):
        pts = []
        near_gap = 1e9
        mn, mx = boxes[i]
        cand = []
        for j in range(n):
            if j == i: continue
            b0, b1 = boxes[j]
            if (mx.x + 0.08 < b0.x or mn.x - 0.08 > b1.x or
                    mx.y + 0.08 < b0.y or mn.y - 0.08 > b1.y or
                    mx.z + 0.08 < b0.z or mn.z - 0.08 > b1.z):
                continue
            cand.append(j)
        for p in wv[i]:
            d = p.z - ground.at(p.x, p.y)
            if d <= touch:
                pts.append((p.x, p.y, p.z))
                if d > 0.0: near_gap = min(near_gap, d)
            else:
                near_gap = min(near_gap, d)
            for j in cand:
                res = bvhs[j].find_nearest(p, 0.06)
                if res[3] is None: continue
                dd = res[3]
                if dd <= touch:
                    pts.append((p.x, p.y, p.z))
                if dd > 0.0: near_gap = min(near_gap, dd)
        cl = []
        for q in pts:
            if all((q[0]-c[0])**2 + (q[1]-c[1])**2 + (q[2]-c[2])**2 > 0.03*0.03 for c in cl):
                cl.append(q)
        if len(cl) < 2:
            bad.append(i)
            gaps[i] = near_gap
    return bad, gaps


def seat_strict(rocks, forms, ground, drops, touch=0.005, passes=8):
    """Press stones whose drawn mesh misses a second 5 mm contact down onto
    their support; remove any still unsupported after the presses."""
    pressed = 0
    for it in range(passes):
        bad, gaps = strict_contacts(rocks, forms, ground, drops, touch)
        if not bad:
            break
        moved = 0
        for i in bad:
            g = gaps.get(i, 1e9)
            step = 0.004 if g <= touch + 0.0002 else min(max(0.0, g - 0.0008), 0.012)
            if step > 0.0003:
                drops[i] += step
                moved += 1
        pressed += moved
        print('STRICT press %d moved %d (bad %d)' % (it + 1, moved, len(bad)), flush=True)
        if moved == 0:
            break
    removed = 0
    for it in range(8):
        bad, _ = strict_contacts(rocks, forms, ground, drops, touch)
        if not bad:
            break
        badset = set(bad)
        for i in sorted(bad, reverse=True):
            bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
        rocks = [r for i, r in enumerate(rocks) if i not in badset]
        drops = [d for i, d in enumerate(drops) if i not in badset]
        removed += len(badset)
        # a support removed can leave the stone resting on it without a second contact
        for i in range(len(rocks)):
            pass
        print('STRICT remove pass %d dropped %d' % (it + 1, len(badset)), flush=True)
    print('STRICT total pressed %d, removed %d' % (pressed, removed), flush=True)
    return rocks, drops


def cap_crest(rocks, forms, ground, drops, cap):
    """Keep the crest within `cap` above the mud the test measures: any stone
    standing higher is pressed down into the stones under it (a few cm)."""
    moved = 0
    for i, r in enumerate(rocks):
        obj = r['obj']
        vs = shifted_visual(obj, forms[r['kind']], drops[i], r.get('flat'))
        g = ground.at(obj.matrix_world.translation.x, obj.matrix_world.translation.y)
        top = max(p.z for p in vs) - g
        if top > cap:
            drops[i] += top - cap
            moved += 1
    print('CAP crest lowered %d stones above %.3f' % (moved, cap), flush=True)


def flat_tilt_deg(obj, rot=None):
    """Angle of the stone's longest axis (local X) above the horizontal."""
    m = rot if rot is not None else obj.matrix_world.to_3x3().normalized()
    x_axis = m.col[0]
    return math.degrees(math.asin(max(-1.0, min(1.0, abs(x_axis.z)))))


def seat_ground(rocks, forms, ground, drops, touch=0.075):
    """Put every stone that touches the ground exactly on its drawn surface
    before the uniform mud sink: its lowest vertex becomes level with the mud
    at its own x, y, whatever the remainder of its footprint does."""
    moved = 0
    max_shift = 0.0
    for i, r in enumerate(rocks):
        vs = shifted_visual(r['obj'], forms[r['kind']], drops[i], r.get('flat'))
        low = min(vs, key=lambda p: p.z)
        gap = low.z - ground.at(low.x, low.y)
        if gap <= touch and abs(gap) > 0.0005:
            drops[i] += gap
            moved += 1
            max_shift = max(max_shift, abs(gap))
    print('SEAT %d ground stones, max shift %.3f' % (moved, max_shift), flush=True)


def flatten_exposed(rocks, forms, ground, drops, rng):
    """Lay down exposed stones whose long axis has tipped up: top rows and the
    outer face. Keeps each stone's lowest point so it still rests on what held
    it, with a small random roll/pitch; the lower inner core is left alone."""
    changed = 0
    for i, r in enumerate(rocks):
        obj = r['obj']; f = forms[r['kind']]
        if flat_tilt_deg(obj) <= FLAT_LIMIT:
            continue
        mw = obj.matrix_world
        c = mw.translation
        g = ground.at(c.x, c.y)
        rel = c.z - drops[i] - SINK - g
        rad = math.hypot(c.x, c.y)
        if rel < EXPOSE_TOP - 0.02 and rad < EXPOSE_R - 0.02:
            continue
        xw = mw.to_3x3().normalized().col[0]
        hx = Vector((xw.x, xw.y, 0.0))
        if hx.length < 0.15:
            hx = Vector((c.x, c.y, 0.0))
        ang = math.atan2(hx.y, hx.x)
        crng = random.Random(SEED * 31 + i * 7919)
        rnew = rock_quat(ang, crng, 8.0, 8.0).to_matrix()
        old_low = min(p.z for p in shifted_visual(obj, f, drops[i], r.get('flat')))
        new_rel_low = min((rnew @ p).z for p in f['vis_b'])
        r['flat'] = rnew
        drops[i] = c.z + new_rel_low - old_low
        changed += 1
    print('FLAT laid down %d exposed stones' % changed, flush=True)
    return changed


def support_pass(rocks, forms, ground, drops, touch=0.035):
    """Remove stones whose visual mesh has fewer than two real contacts below
    its centre of mass, or whose centre projects outside those contacts."""
    n = len(rocks)
    world_v = []
    boxes = []
    bvhs = []
    for i, r in enumerate(rocks):
        f = forms[r['kind']]
        vs = shifted_visual(r['obj'], f, drops[i], r.get('flat'))
        world_v.append(vs)
        boxes.append((Vector((min(p.x for p in vs), min(p.y for p in vs), min(p.z for p in vs))),
                      Vector((max(p.x for p in vs), max(p.y for p in vs), max(p.z for p in vs)))))
        bvhs.append(BVHTree.FromPolygons(vs, f['vis_tri'], all_triangles=True))
    bad = []
    for i, r in enumerate(rocks):
        com = r['obj'].matrix_world.translation + Vector((0.0, 0.0, -drops[i]))
        vs = world_v[i]
        pts = []
        for p in vs:
            if p.z > com.z + 0.005:
                continue
            g = ground.at(p.x, p.y)
            d = p.z - g
            hit = (-0.08 <= d <= 0.028)
            if not hit:
                mn, mx = boxes[i]
                for j in range(n):
                    if j == i:
                        continue
                    b0, b1 = boxes[j]
                    if (p.x < b0.x - touch or p.x > b1.x + touch or
                            p.y < b0.y - touch or p.y > b1.y + touch or
                            p.z < b0.z - touch or p.z > b1.z + touch):
                        continue
                    res = bvhs[j].find_nearest(p, touch + 1e-4)
                    if res[3] is not None and res[3] <= touch:
                        hit = True
                        break
            if hit:
                pts.append((p.x, p.y))
        ok = False
        if len(pts) >= 2:
            hull = _hull2d_py(pts)
            cx, cz = com.x, com.y
            if len(hull) == 2:
                a, b = hull
                abx, abz = b[0] - a[0], b[1] - a[1]
                t = max(0.0, min(1.0, ((cx - a[0]) * abx + (cz - a[1]) * abz) / max(1e-8, abx * abx + abz * abz)))
                dx, dz = cx - (a[0] + abx * t), cz - (a[1] + abz * t)
                ok = (dx * dx + dz * dz) ** 0.5 <= 0.002 and 0.15 <= t <= 0.85
            elif len(hull) >= 3:
                ok = True
                for hi in range(len(hull)):
                    a = hull[hi]
                    b = hull[(hi + 1) % len(hull)]
                    cr = (b[0] - a[0]) * (cz - a[1]) - (b[1] - a[1]) * (cx - a[0])
                    if cr < 0.010 * ((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5:
                        ok = False
                        break
        if not ok:
            bad.append(i)
    return bad


def export_stones(rocks, forms, ground, drops):
    stones = []
    stats = {'big': 0, 'fill': 0, 'y_lo': 1e9, 'y_hi': -1e9,
             'rel_lo': 1e9, 'rel_hi': -1e9, 'r_lo': 1e9, 'r_hi': -1e9}
    for i, r in enumerate(rocks):
        obj = r['obj']
        mw = obj.matrix_world
        rot = (r.get('flat') if r.get('flat') is not None else mw.to_3x3()).normalized()
        cols = g_basis(rot)
        flat = []
        for c in cols:
            flat += [round(c.x, 6), round(c.y, 6), round(c.z, 6)]
        o = g_vec(mw.translation + Vector((0.0, 0.0, -drops[i])))
        flat += [round(o.x, 5), round(o.y, 5), round(o.z, 5)]
        stones.append([r['kind']] + flat)
        lo, hi, rmin, rmax = relative_extents(obj, forms[r['kind']], ground)
        stats['rel_lo'] = min(stats['rel_lo'], lo); stats['rel_hi'] = max(stats['rel_hi'], hi)
        stats['rmin'] = min(stats.get('rmin', 99.0), rmin)
        stats['rmax'] = max(stats.get('rmax', 0.0), rmax)
        stats['y_lo'] = min(stats['y_lo'], o.y); stats['y_hi'] = max(stats['y_hi'], o.y)
        rr = math.hypot(mw.translation.x, mw.translation.y)
        stats['r_lo'] = min(stats['r_lo'], rr); stats['r_hi'] = max(stats['r_hi'], rr)
        stats['big' if r['large'] else 'fill'] += 1
    return stones, stats


def build_collapses(rocks, stones, forms, ground, rng):
    """Each of the 74 slots gets 3-5 upper stones and where they spill outside.
    Every fallen stone lies on the convex-hull face that holds its centre of
    mass, and its foot is set 3.4-5.4 cm under the local drawn ground, deeper
    for larger stones (the same mud sink the standing wall gets)."""
    cen = []
    for i, st in enumerate(stones):
        ox, oy, oz = st[10], st[11], st[12]
        cen.append((math.atan2(-oz, ox), oy, math.hypot(ox, oz), i))
    collapses = {}
    used = {}
    bmin = 1e9; bmax = -1e9
    for slot in range(1, COLUMNS - 1):
        # Weir.column_angle(slot) = entrance + (slot+0.5)*tau/columns.
        # Tool ring angle maps to world angle entrance - a, so use the negative.
        a_slot = -((slot + 0.5) * math.tau / COLUMNS)
        cands = []
        for ang, oy, rad, i in cen:
            diff = abs(wrap(ang - a_slot))
            r = rocks[i]
            g0 = ground.at(r['obj'].matrix_world.translation.x, r['obj'].matrix_world.translation.y)
            rel_y = oy - g0
            if diff < 0.135 and rel_y > 0.24:
                score = diff * 5.0 + max(0.0, 0.72 - rel_y) * 2.6 + max(0.0, rad - 8.15) * 1.2
                cands.append((score, i, diff, rel_y))
        cands.sort()
        if len(cands) < 3:
            cands = []
            for ang, oy, rad, i in cen:
                diff = abs(wrap(ang - a_slot))
                r = rocks[i]
                g0 = ground.at(r['obj'].matrix_world.translation.x, r['obj'].matrix_world.translation.y)
                rel_y = oy - g0
                if diff < 0.25 and rel_y > 0.13:
                    score = diff * 4.0 + max(0.0, 0.7 - rel_y) * 2.5
                    cands.append((score, i, diff, rel_y))
            cands.sort()
        take = 3 + (slot % 3)
        chosen = cands[:min(take, len(cands))]
        entries = []
        n = len(chosen)
        for k, (_, si, diff, rel_y) in enumerate(chosen):
            r = rocks[si]
            f = forms[r['kind']]
            spread = k - (n - 1) * 0.5
            ang = a_slot + spread * 0.075 + rng.uniform(-0.018, 0.018)
            rad = R_OUT + 0.36 + (k % 3) * 0.20 + rng.uniform(-0.04, 0.10)
            x = rad * math.cos(ang); y = rad * math.sin(ang)
            stable = _stable_face(f)
            # Lie the chosen hull face on the ground, turned randomly about Z.
            yaw = rng.uniform(0.0, math.tau)
            rot = Matrix.Rotation(yaw, 3, 'Z') @ stable['rot']
            lp = min(f['vis_b'], key=lambda p: (rot @ p).z)
            rp = rot @ lp
            size = max(f['long'], f['wide'], f['deep'])
            t = max(0.0, min(1.0, (size - 0.08) / (0.45 - 0.08)))
            bury = 0.034 + 0.020 * t
            gl = ground.at(x + rp.x, y + rp.y)
            origin = Vector((x, y, gl - bury - rp.z))
            bmin = min(bmin, bury); bmax = max(bmax, bury)
            cols = g_basis(rot)
            flat = []
            for c in cols:
                flat += [round(c.x, 6), round(c.y, 6), round(c.z, 6)]
            o = g_vec(origin)
            flat += [round(o.x, 5), round(o.y, 5), round(o.z, 5)]
            entries.append([si] + flat)
            used[si] = used.get(si, 0) + 1
        collapses[str(slot)] = entries
    print('COLLAPSE burial %.3f..%.3f m under base ground' % (bmin, bmax), flush=True)
    return collapses, used


def write_dist_map(path, stones, forms):
    """Bake how close the ground is to the standing wall stones' feet:
    841 x 841 cells (2.5 cm) world-aligned over 21 m round Weir.SITE, one byte
    per cell, 0 under/at a stone footprint, 255 at 8 cm or more away. Reads the
    horizontal distance to each stone's projected convex silhouette, so a
    stone's own vertices measure 0 and a contact shadow ends at 8 cm. Spilled
    stones are left out: their poses are shown per slot at runtime and get
    per-slot contact-shadow decals so no shadow lies on empty mud."""
    ent = math.atan2(SPAWN[1] - SITE[1], SPAWN[0] - SITE[0])
    th = -ent
    ct, st = math.cos(th), math.sin(th)
    n = DIST_N
    span = DIST_SPAN
    step = DIST_STEP
    ax0 = SITE[0] - span * 0.5
    az0 = SITE[1] - span * 0.5
    dist = np.full((n, n), DIST_RANGE, dtype=np.float32)
    xmin_all = 1e9; xmax_all = -1e9; zmin_all = 1e9; zmax_all = -1e9
    placements = []
    for stn in stones:
        placements.append((int(stn[0]), stn[1:10], stn[10:13]))
    for kind, b9, o3 in placements:
        f = forms[kind]
        c0 = b9[0:3]; c1 = b9[3:6]; c2 = b9[6:9]
        ox, oy, oz = o3
        vis = f['vis_np']  # (M, 3) Blender local vertices (unique)
        rx = c0[0] * vis[:, 0] - c2[0] * vis[:, 1] + c1[0] * vis[:, 2] + ox
        rz = c0[2] * vis[:, 0] - c2[2] * vis[:, 1] + c1[2] * vis[:, 2] + oz
        wx = SITE[0] + ct * rx + st * rz
        wz = SITE[1] - st * rx + ct * rz
        xmin_all = min(xmin_all, float(wx.min())); xmax_all = max(xmax_all, float(wx.max()))
        zmin_all = min(zmin_all, float(wz.min())); zmax_all = max(zmax_all, float(wz.max()))
        poly = _hull2d_pts(list(zip(wx.tolist(), wz.tolist())))
        if len(poly) < 3:
            continue
        pa = np.array(poly, dtype=np.float32)
        pxg = pa[:, 0]; pzg = pa[:, 1]
        bx = np.roll(pxg, -1); bz = np.roll(pzg, -1)
        ex = bx - pxg; ez = bz - pzg
        l2 = np.maximum(ex * ex + ez * ez, 1e-12)
        lo_x = float(pxg.min()) - DIST_RANGE; hi_x = float(pxg.max()) + DIST_RANGE
        lo_z = float(pzg.min()) - DIST_RANGE; hi_z = float(pzg.max()) + DIST_RANGE
        ix0 = max(0, int(math.floor((lo_x - ax0) / step - 0.5)))
        ix1 = min(n - 1, int(math.ceil((hi_x - ax0) / step - 0.5)))
        iz0 = max(0, int(math.floor((lo_z - az0) / step - 0.5)))
        iz1 = min(n - 1, int(math.ceil((hi_z - az0) / step - 0.5)))
        if ix1 < ix0 or iz1 < iz0:
            continue
        xs = ax0 + (np.arange(ix0, ix1 + 1, dtype=np.float32) + 0.5) * step
        zs = az0 + (np.arange(iz0, iz1 + 1, dtype=np.float32) + 0.5) * step
        gx, gz = np.meshgrid(xs, zs)
        qx = gx.ravel()[:, None]
        qz = gz.ravel()[:, None]
        relx = qx - pxg[None, :]
        relz = qz - pzg[None, :]
        cross = ex[None, :] * relz - ez[None, :] * relx
        inside = np.all(cross >= -1e-7, axis=1) | np.all(cross <= 1e-7, axis=1)
        t = np.clip((relx * ex[None, :] + relz * ez[None, :]) / l2[None, :], 0.0, 1.0)
        dx = relx - ex[None, :] * t
        dz = relz - ez[None, :] * t
        d = np.sqrt(np.min(dx * dx + dz * dz, axis=1))
        d = np.where(inside, 0.0, d).astype(np.float32).reshape(iz1 - iz0 + 1, ix1 - ix0 + 1)
        sub = dist[iz0:iz1 + 1, ix0:ix1 + 1]
        np.minimum(sub, d, out=sub)
    arr = np.rint(np.clip(dist / DIST_RANGE, 0.0, 1.0) * 255.0).astype(np.uint8)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as fp:
        fp.write(arr.tobytes())
    boundary = (xmin_all < ax0 or xmax_all > ax0 + span or zmin_all < az0 or zmax_all > az0 + span)
    print('DIST %d placements, %d bytes, stones x %.2f..%.2f z %.2f..%.2f, map x %.2f..%.2f z %.2f..%.2f%s' % (
        len(placements), arr.size, xmin_all, xmax_all, zmin_all, zmax_all,
        ax0, ax0 + span, az0, az0 + span, ' CLIPPED!' if boundary else ''), flush=True)


def main():
    pack, out_path, ground_path, dist_path = args()
    clean_scene()
    sc = bpy.context.scene
    forms = load_pack(pack)
    ground = Ground(ground_path)
    print('PACK %d forms, %d big, %d fill' % (
        len(forms), sum(1 for f in forms if f['large']), sum(1 for f in forms if not f['large'])), flush=True)
    bpy.ops.rigidbody.world_add()
    rbw = sc.rigidbody_world
    rbw.substeps_per_frame = 2
    rbw.solver_iterations = 5
    rbw.use_split_impulse = True
    t0 = time.time()
    rocks_all = simulate(sc, forms, ground)
    print('SIM done %.1fs frame %d' % (time.time() - t0, sc.frame_current), flush=True)
    rocks = filter_rocks(rocks_all, forms, ground, '1')
    # Let stones that lost a support settle; repeat until nothing else leaves
    # the form, so the final pose list has no stone hanging on a removed one.
    for it in range(10):
        before = len(rocks)
        advance(sc, 32, 'trim%d' % (it + 1))
        rocks = filter_rocks(rocks, forms, ground, str(it + 2))
        if len(rocks) == before:
            break
    rocks = list(rocks)
    # Freeze the rigid bodies so the visual-only drop pass can move objects.
    for r in rocks:
        rb = r['obj'].rigid_body
        if rb is not None:
            rb.enabled = False
    bpy.context.view_layer.update()
    drops = [0.0] * len(rocks)
    lower_floating(rocks, forms, ground, drops, passes=4)
    for it in range(12):
        bad = support_pass(rocks, forms, ground, drops)
        if not bad:
            break
        print('SUPPORT pass %d drops %d stones' % (it + 1, len(bad)), flush=True)
        badset = set(bad)
        for i in sorted(bad, reverse=True):
            bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
        rocks = [r for i, r in enumerate(rocks) if i not in badset]
        drops = [d for i, d in enumerate(drops) if i not in badset]
        lower_floating(rocks, forms, ground, drops, passes=2)
    # Remove rare high outliers (tops above 0.80 m) so the measured crest is
    # the broad two-row top, not one leaning stone.
    keep = []
    for i, r in enumerate(rocks):
        vs = shifted_visual(r['obj'], forms[r['kind']], drops[i])
        g = ground.at(r['obj'].matrix_world.translation.x, r['obj'].matrix_world.translation.y)
        hi = max(p.z for p in vs) - g
        if hi <= 0.72:
            keep.append((r, drops[i]))
        else:
            bpy.data.objects.remove(r['obj'], do_unlink=True)
    print('TOP trim keeps %d of %d' % (len(keep), len(rocks)), flush=True)
    rocks = [k[0] for k in keep]
    drops = [k[1] for k in keep]
    # Lay the tipped top and outer stones flat, then check what still rests on
    # two real contacts; remove the rest.
    flatten_exposed(rocks, forms, ground, drops, random.Random(SEED + 11))
    lower_floating(rocks, forms, ground, drops, passes=3)
    for it in range(12):
        bad = support_pass(rocks, forms, ground, drops)
        if not bad:
            break
        print('FLAT support pass %d drops %d stones' % (it + 1, len(bad)), flush=True)
        badset = set(bad)
        for i in sorted(bad, reverse=True):
            bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
        rocks = [r for i, r in enumerate(rocks) if i not in badset]
        drops = [d for i, d in enumerate(drops) if i not in badset]
        lower_floating(rocks, forms, ground, drops, passes=2)
    seat_ground(rocks, forms, ground, drops)
    # A stone pulled down to the mud can leave the one resting on it in the air:
    # keep only stones that still rest on two real contacts.
    for it in range(12):
        bad = support_pass(rocks, forms, ground, drops)
        if not bad:
            break
        print('SEAT support pass %d drops %d stones' % (it + 1, len(bad)), flush=True)
        badset = set(bad)
        for i in sorted(bad, reverse=True):
            bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
        rocks = [r for i, r in enumerate(rocks) if i not in badset]
        drops = [d for i, d in enumerate(drops) if i not in badset]
    cap_crest(rocks, forms, ground, drops, 0.620 + SINK)
    for it in range(4):
        bad = support_pass(rocks, forms, ground, drops)
        if not bad:
            break
        print('CAP support pass %d drops %d stones' % (it + 1, len(bad)), flush=True)
        badset = set(bad)
        for i in sorted(bad, reverse=True):
            bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
        rocks = [r for i, r in enumerate(rocks) if i not in badset]
        drops = [d for i, d in enumerate(drops) if i not in badset]
    # Loose chips perched on the crest read as evenly spaced little stone
    # stacks. Remove about half of them by a fixed roll so the remaining
    # crest chips sit unevenly; they were dropped last and carry no stone
    # above them, so the rest of the wall stays put.
    chip_rng = random.Random(SEED + 29)
    chip_gone = []
    for i, r in enumerate(rocks):
        if r['large']:
            continue
        f = forms[r['kind']]
        mw = r['obj'].matrix_world
        g0 = ground.at(mw.translation.x, mw.translation.y)
        top = max((mw @ p).z for p in f['vis_b']) - g0
        if top > 0.40 and chip_rng.random() < 0.52:
            chip_gone.append(i)
    for i in sorted(chip_gone, reverse=True):
        bpy.data.objects.remove(rocks[i]['obj'], do_unlink=True)
    gone = set(chip_gone)
    rocks = [r for i, r in enumerate(rocks) if i not in gone]
    drops = [d for i, d in enumerate(drops) if i not in gone]
    print('CREST chips removed %d' % len(chip_gone), flush=True)
    # Every stone must touch its support or the mud within 5 mm in two places;
    # press the few whose drawn mesh sits on a convex hull gap, or drop them.
    rocks, drops = seat_strict(rocks, forms, ground, drops)
    # Soft mud: every stone settles several centimetres into the ground it rests on.
    drops = [d + SINK for d in drops]
    stones, stats = export_stones(rocks, forms, ground, drops)
    print('STONES total %d big %d fill %d y %.3f..%.3f rel %.3f..%.3f r %.3f..%.3f' % (
        len(stones), stats['big'], stats['fill'], stats['y_lo'], stats['y_hi'],
        stats['rel_lo'], stats['rel_hi'], stats['r_lo'], stats['r_hi']), flush=True)
    # Height-band radial extents (relative to local ground), for the review sheet.
    bands = [(0.0, 0.15), (0.15, 0.30), (0.30, 0.45), (0.45, 0.60), (0.60, 0.90)]
    bstats = []
    for lo, hi in bands:
        rs = []
        for r in rocks:
            obj = r['obj']; f = forms[r['kind']]
            g0 = ground.at(obj.matrix_world.translation.x, obj.matrix_world.translation.y)
            pts = [obj.matrix_world @ p for p in f['vis_b']]
            zc = sum(p.z for p in pts) / len(pts) - g0
            if lo <= zc < hi:
                rs.append((min(math.hypot(p.x, p.y) for p in pts), max(math.hypot(p.x, p.y) for p in pts)))
        bstats.append((lo, hi, len(rs),
                       round(min((x[0] for x in rs), default=0.0), 3),
                       round(max((x[1] for x in rs), default=0.0), 3)))
    print('BANDS', bstats, flush=True)
    c_rng = random.Random(SEED + 7)
    collapses, used = build_collapses(rocks, stones, forms, ground, c_rng)
    sizes = {}
    for slot, entries in collapses.items():
        sizes[len(entries)] = sizes.get(len(entries), 0) + 1
    print('COLLAPSE per slot sizes', sizes, 'unique stones', len(used),
          'max reuse', max(used.values()) if used else 0, flush=True)
    data = {
        'version': 2,
        'ring': {'r_in': R_IN, 'r_out': R_OUT, 'top_width': TOP_W, 'height': H_WALL,
                 'columns': COLUMNS, 'gap_half': GAP_HALF},
        'kinds': [{'name': f['name'], 'large': f['large']} for f in forms],
        'ground': {'x0': ground.x0, 'y0': ground.y0, 'step': ground.step},
        'stones': stones,
        'collapses': collapses,
    }
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(data, f, separators=(',', ':'))
    print('WROTE %s (%d bytes)' % (out_path, os.path.getsize(out_path)), flush=True)
    write_dist_map(dist_path, stones, forms)


if __name__ == '__main__':
    main()
