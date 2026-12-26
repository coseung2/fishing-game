"""Settles the tidal flat's stone-weir wall (stones, spilling groups, LOD) in
Blender rigid body physics (headless) and writes the pose list and low-poly
meshes for the game. No physics is run at game runtime.

Run:
  blender.exe -b --factory-startup --python tools/scenery/weir_wall/make_wall.py -- \
      [--out <weir_wall.json>] [--lod <weir_wall_lod.bin>] [--stills <dir>]

The wall is a ring of one pile, built inside a trapezoid form (base 1.45 m,
top 0.55 m, height 0.80 m) with a walk-through entrance gap. Big stones are
dropped first in three courses, small fist stones fill the gaps; the settled
poses are recorded. The 74 collapse slots of scripts/fishing/Weir.gd each get
a group of 3-5 upper stones that fall to scatter on the outer foot.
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
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
PROJECT = os.path.join(REPO, 'fishing_3d')
GLB = os.path.join(PROJECT, 'assets', 'photoreal', 'basalt_boulders.glb')
DEFAULT_OUT = os.path.join(PROJECT, 'maps', 'photoreal', 'weir_wall.json')
DEFAULT_LOD = os.path.join(PROJECT, 'maps', 'photoreal', 'weir_wall_lod.bin')

KINDS = ['boulder_0', 'boulder_1', 'boulder_2', 'boulder_3', 'boulder_4',
         'boulder_5', 'stone_0', 'stone_1']
SEED = 20261226
COLUMNS = 76
R_IN = 7.00          # inner face at the foot (inner diameter 14.0 m)
R_OUT = 8.45         # outer face at the foot (base width 1.45 m)
TOP_W = 0.52         # top width (top 7.465 .. 7.985)
H_WALL = 0.70        # form height; stones mound a little over
H_LIP = 1.12         # temporary chute above the wall top to hold late drops
GAP_HALF = 0.110     # entrance half-angle about angle 0
R_MID = (R_IN + R_OUT) * 0.5
TOP_IN = R_MID - TOP_W * 0.5
TOP_OUT = R_MID + TOP_W * 0.5
FPS = 24
MAX_TOP_Z = 0.88


def args():
    out, lod, stills = DEFAULT_OUT, DEFAULT_LOD, ''
    a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    i = 0
    while i < len(a):
        if a[i] == '--out': out = a[i + 1]; i += 2
        elif a[i] == '--lod': lod = a[i + 1]; i += 2
        elif a[i] == '--stills': stills = a[i + 1]; i += 2
        else: i += 1
    return out, lod, stills


# --- Godot frame ------------------------------------------------------------------
# Blender (x, y, z) -> Godot (x, z, -y); the original glb mesh keeps its own
# local coordinates, so a Blender world matrix M becomes C M C^-1.
def g_vec(v):
    return (v.x, v.z, -v.y)


def g_basis_columns(m):
    """The three columns of C M C^-1 for a Blender 3x3."""
    cols = []
    for i in range(3):
        c = m.col[i]
        cols.append(g_vec(c))
    return cols


def wrap(a):
    return (a + math.pi) % (2.0 * math.pi) - math.pi


# --- Blender setup -----------------------------------------------------------------
def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.frame_start = 1
    sc.frame_end = 400
    sc.unit_settings.system = 'METRIC'


def import_rocks():
    bpy.ops.import_scene.gltf(filepath=GLB)
    objs = {}
    for name in KINDS:
        o = bpy.data.objects.get(name)
        if o is None:
            for cand in bpy.data.objects:
                if cand.type == 'MESH' and cand.name.split('.')[0] == name:
                    o = cand
                    break
        if o is None:
            raise RuntimeError('rock mesh missing: ' + name)
        objs[name] = o
    return objs


def hull_mesh(orig, name):
    bm = bmesh.new()
    bm.from_mesh(orig.data)
    res = bmesh.ops.convex_hull(bm, input=list(bm.verts))
    interior = res.get('geom_interior', [])
    if interior:
        bmesh.ops.delete(bm, geom=interior, context='VERTS')
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    bm2 = bmesh.new()
    bm2.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm2, faces=list(bm2.faces))
    bm2.to_mesh(me)
    bm2.free()
    return me


def lod_mesh(orig, target_tris):
    """Decimated rock mesh for distance and shadows, keeping UVs and normals."""
    me = orig.data.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    tris = sum(len(f.verts) - 2 for f in bm.faces)
    bm.free()
    if tris > target_tris * 1.25:
        tmp = bpy.data.objects.new('lod_tmp', me)
        bpy.context.scene.collection.objects.link(tmp)
        bpy.context.view_layer.objects.active = tmp
        tmp.select_set(True)
        mod = tmp.modifiers.new('dec', 'DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.ratio = max(0.05, min(1.0, target_tris / float(tris)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        tmp.select_set(False)
        bpy.data.objects.remove(tmp, do_unlink=True)
    # triangulate what is left
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.to_mesh(me)
    bm.free()
    return me


# --- Formwork ----------------------------------------------------------------------
def profile_radii(z):
    if z <= H_WALL:
        t = z / H_WALL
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


def build_shell(name, radius_at, angle_lo, angle_hi, outward_sign):
    """Curved wall strip in polar coords, solidified to a closed passive form."""
    bm = bmesh.new()
    zs = [0.0, H_WALL * 0.33, H_WALL * 0.66, H_WALL, H_LIP]
    segs = 180
    rows = []
    for z in zs:
        r = radius_at(z)
        row = []
        for i in range(segs + 1):
            a = angle_lo + (angle_hi - angle_lo) * i / segs
            row.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rows.append(row)
    for k in range(len(zs) - 1):
        for i in range(segs):
            vs = [rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i]]
            bm.faces.new(vs)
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


def build_form(sc):
    # floor slab with its top at z=0
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, -0.5))
    floor = bpy.context.object
    floor.name = 'form_floor'
    floor.scale = (40.0, 40.0, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    make_passive(floor, 0.95)
    a0, a1 = GAP_HALF, 2.0 * math.pi - GAP_HALF
    inner = build_shell('form_inner', lambda z: profile_radii(z)[0], a0, a1, 1.0)
    outer = build_shell('form_outer', lambda z: profile_radii(z)[1], a0, a1, -1.0)
    # radial end caps at both sides of the entrance gap
    caps = []
    for a in (GAP_HALF, -GAP_HALF):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(R_MID * math.cos(a), R_MID * math.sin(a), (H_LIP) * 0.5))
        cap = bpy.context.object
        cap.name = 'form_cap'
        cap.scale = (1.7, 0.10, H_LIP)
        cap.rotation_euler = (0.0, 0.0, a)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        make_passive(cap, 0.92)
        caps.append(cap)
    return [floor, inner, outer] + caps


# --- Rocks -------------------------------------------------------------------------
def make_proxy_mesh(base_hull, sx, sy, sz, name):
    me = base_hull.copy()
    me.name = name
    for v in me.vertices:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    me.update()
    return me


def add_rock(sc, kind_idx, kind_name, base_hull, size_m, rng, pos, axis_len):
    """size_m is the longest axis of the rock's tight rotated box before jitter."""
    # kind AABB longest dimension
    scale0 = size_m / axis_len
    # a little individual shape variation per rock
    j = [rng.uniform(0.94, 1.04) for _ in range(3)]
    # permute so the longest dimension stays roughly size_m
    sx, sy, sz = scale0 * j[0], scale0 * j[1], scale0 * j[2]
    me = make_proxy_mesh(base_hull, sx, sy, sz, 'rock_mesh')
    obj = bpy.data.objects.new('rock', me)
    sc.collection.objects.link(obj)
    obj.location = Vector(pos)
    q = Euler((rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau)), 'XYZ').to_quaternion()
    obj.rotation_mode = 'QUATERNION'
    obj.rotation_quaternion = q
    obj['kind_idx'] = kind_idx
    obj['scale_x'] = sx
    obj['scale_y'] = sy
    obj['scale_z'] = sz
    return {'obj': obj, 'kind': kind_idx, 'scale': (sx, sy, sz), 'friction': rng.uniform(0.82, 0.95)}


def configure_rocks(made):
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
        sx, sy, sz = r['scale']
        rb.collision_shape = 'CONVEX_HULL'
        rb.friction = r.get('friction', 0.88)
        rb.restitution = 0.0
        rb.linear_damping = 0.28
        rb.angular_damping = 0.55
        rb.use_margin = True
        rb.collision_margin = 0.003
        rb.mass = max(0.2, 0.42 * sx * sy * sz * 2000.0)
        obj.select_set(False)



def rock_axis_len(orig):
    me = orig.data
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for v in me.vertices:
        mn.x = min(mn.x, v.co.x); mn.y = min(mn.y, v.co.y); mn.z = min(mn.z, v.co.z)
        mx.x = max(mx.x, v.co.x); mx.y = max(mx.y, v.co.y); mx.z = max(mx.z, v.co.z)
    return max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z)


def advance(sc, n, label=''):
    t0 = time.time()
    for i in range(n):
        sc.frame_set(sc.frame_current + 1)
        if label and (i + 1) % 20 == 0:
            print('  frames %s %d/%d %.1fs' % (label, i + 1, n, time.time() - t0), flush=True)


def drop_wave(sc, form, kinds, hulls, axes, rng, specs, label):
    """specs: list of dicts with kind,size,r,z,angle; adds all and settles."""
    t0 = time.time()
    made = []
    for i, s in enumerate(specs):
        pos = (s['r'] * math.cos(s['angle']), s['r'] * math.sin(s['angle']), s['z'])
        made.append(add_rock(sc, s['kind'], kinds[s['kind']], hulls[s['kind']], s['size'], rng, pos, axes[s['kind']]))
    configure_rocks(made)
    bpy.context.view_layer.update()
    t_add = time.time() - t0
    t1 = time.time()
    advance(sc, 48)
    t_sim = time.time() - t1
    print('DROP %-8s %4d rocks add %.1fs sim %.1fs frame %d' % (label, len(specs), t_add, t_sim, sc.frame_current), flush=True)
    return made


def row_positions(rng, z0, max_size, kind_picker, nrows, layer_len, size_lo, size_hi,
                  radial_margin, z_jitter=0.02, lift=0.0, phase_jitter=0.10,
                  angle_gap=GAP_HALF + 0.045):
    """Rocks on evenly staggered rows across the form width at the start height."""
    out = []
    r_in, r_out = profile_radii(min(z0, H_WALL))
    span = r_out - r_in
    # rows share width; tune radial margin to the actual average size
    avg = (size_lo + size_hi) * 0.5
    margin = max(size_lo, size_hi) * 0.5 + 0.012
    usable = max(0.05, span - 2.0 * margin)
    for row in range(nrows):
        rr = (r_in + margin) + usable * (row / float(nrows - 1)) if nrows > 1 else R_MID
        # stagger each row's phase
        step = avg * layer_len
        count = max(4, int((math.tau - 2.0 * angle_gap) * rr / step))
        phase = rng.uniform(0.0, math.tau)
        for k in range(count):
            a = angle_gap + (k + 0.5 + 0.5 * (row % 2)) * (math.tau - 2.0 * angle_gap) / count
            a += phase * (1.0 / count) * 0.0  # keep gap clear; phases come from row offsets
            jitter_a = rng.uniform(-phase_jitter, phase_jitter) * (math.tau - 2.0 * angle_gap) / count
            aa = a + jitter_a
            if aa < angle_gap or aa > math.tau - angle_gap:
                continue
            size = rng.uniform(size_lo, size_hi)
            r = rr + rng.uniform(-0.025, 0.025)
            z = z0 + rng.uniform(-z_jitter, z_jitter) + lift
            out.append({'kind': kind_picker(rng), 'size': size, 'r': r, 'z': z, 'angle': aa})
    return out


def filler_specs(rng, count, z_lo, z_hi, angle_gap=GAP_HALF + 0.06):
    out = []
    for _ in range(count):
        z = rng.uniform(z_lo, z_hi)
        r_in, r_out = profile_radii(min(z, H_LIP))
        r = rng.uniform(r_in + 0.10, r_out - 0.10)
        a = rng.uniform(angle_gap, math.tau - angle_gap)
        out.append({'kind': rng.randrange(8), 'size': rng.uniform(0.11, 0.17), 'r': r, 'z': z, 'angle': a})
    return out


def pick_kind(rng):
    # boulders 0..5 mostly; the flat stones 6..7 often enough to mix shapes
    return rng.randrange(8)


def simulate(sc, kinds, hulls, axes):
    rng = random.Random(SEED)
    form = build_form(sc)
    waves = []
    waves.append(('base', row_positions(rng, 0.18, 0.43, pick_kind, 3, 0.98, 0.36, 0.43, 0.0), 30, False))
    waves.append(('fill1', filler_specs(rng, 65, 0.42, 0.50), 20, True))
    waves.append(('midA', row_positions(rng, 0.56, 0.36, pick_kind, 2, 0.96, 0.28, 0.36, 0.0), 30, False))
    waves.append(('midB', row_positions(rng, 0.88, 0.38, pick_kind, 1, 0.98, 0.30, 0.38, 0.0), 28, True))
    waves.append(('fill2', filler_specs(rng, 60, 0.92, 1.00), 20, True))
    waves.append(('fill3', filler_specs(rng, 50, 0.96, 1.04), 20, True))
    all_specs = []
    for label, specs, frames, raise_ in waves:
        all_specs += specs
    print('SPECS %d rocks' % len(all_specs), flush=True)
    made = []
    t0 = time.time()
    for s in all_specs:
        pos = (s['r'] * math.cos(s['angle']), s['r'] * math.sin(s['angle']), s['z'])
        made.append(add_rock(sc, s['kind'], kinds[s['kind']], hulls[s['kind']], s['size'], rng, pos, axes[s['kind']]))
    bpy.context.view_layer.update()
    print('ADD %d mesh rocks %.1fs' % (len(made), time.time() - t0), flush=True)
    cursor = 0
    settled = []
    for label, specs, frames, raise_ in waves:
        group = made[cursor:cursor + len(specs)]
        cursor += len(specs)
        if raise_:
            for r, sp in zip(group, specs):
                ob = r['obj']
                x = ob.location.x; y = ob.location.y
                top = 0.0
                for (sx, sy, sz) in settled:
                    if abs(sx - x) < 0.55 and abs(sy - y) < 0.55:
                        top = max(top, sz)
                z = max(sp['z'], top + sp['size'] * 0.5 * 0.92 + 0.03)
                rr = math.hypot(x, y)
                ang = math.atan2(y, x)
                ri, ro = profile_radii(min(z, H_LIP))
                lo = ri + sp['size'] * 0.55 + 0.02
                hi = ro - sp['size'] * 0.55 - 0.02
                if hi < lo:
                    rr = R_MID
                else:
                    rr = max(lo, min(hi, rr))
                ob.location.x = rr * math.cos(ang)
                ob.location.y = rr * math.sin(ang)
                ob.location.z = z
        configure_rocks(group)
        bpy.context.view_layer.update()
        pcs = [ob.matrix_world.translation for ob in (r['obj'] for r in group)]
        print('  %-5s %3d rocks z %.2f..%.2f' % (label, len(group), min(p.z for p in pcs), max(p.z for p in pcs)), flush=True)
        advance(sc, frames, label)
        for r in group:
            ob = r['obj']; mw = ob.matrix_world
            bb = [mw @ Vector(c) for c in ob.bound_box]
            settled.append((mw.translation.x, mw.translation.y, max(v.z for v in bb)))
    advance(sc, 24, 'rest')
    return form, made


def pose_flat(rot_b, origin_b, scale_b):
    """C M C^-1 with local scales, as [bx0,by0,bz0, bx1,..., ox,oy,oz]."""
    gs = (scale_b[0], scale_b[2], scale_b[1])   # Godot local x,y,z scales
    out = []
    for i in range(3):
        g = g_vec(rot_b.col[i])
        out += [round(g[0] * gs[i], 6), round(g[1] * gs[i], 6), round(g[2] * gs[i], 6)]
    o = g_vec(origin_b)
    out += [round(o[0], 5), round(o[1], 5), round(o[2], 5)]
    return out


def export_poses(rocks, kinds):
    """Returns (stones pose arrays, stats). Each pose: [kind, basis9, origin3]."""
    out = []
    stats = {'min_y': 1e9, 'max_y': -1e9, 'min_r': 1e9, 'max_r': -1e9}
    n_big = n_fill = 0
    for r in rocks:
        o = r['obj']
        mw = o.matrix_world
        rot = mw.to_3x3().normalized()
        flat = pose_flat(rot, mw.translation, r['scale'])
        o = r['obj']
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        rr = math.hypot(mw.translation.x, mw.translation.y)
        stats['min_y'] = min(stats['min_y'], min(v.z for v in bb))
        stats['max_y'] = max(stats['max_y'], max(v.z for v in bb))
        stats['min_r'] = min(stats['min_r'], rr)
        stats['max_r'] = max(stats['max_r'], rr)
        if max(r['scale']) < 0.19: n_fill += 1
        else: n_big += 1
        out.append([r['kind']] + flat)
    stats['big'] = n_big
    stats['fill'] = n_fill
    return out, stats


def emit_lod(kinds, lods, path):
    # binary: magic 'WLD1', uint16 count, then per kind: uint16 namelen, name,
    # uint32 tri_count, then tri_count * 3 * 8 float32 (pos xyz, normal xyz, uv xy).
    with open(path, 'wb') as f:
        f.write(b'WLD1')
        f.write(struct.pack('<H', len(kinds)))
        for name, me in zip(kinds, lods):
            me.calc_loop_triangles()
            tris = []
            normals = me.corner_normals
            uvl = me.uv_layers.active.data if me.uv_layers.active else None
            for tri in me.loop_triangles:
                vs = []
                for li in tri.loops:
                    vi = me.loops[li].vertex_index
                    v = me.vertices[vi].co
                    n = normals[li].normal if hasattr(normals[li], 'normal') else normals[li].vector
                    gv = (v.x, v.z, -v.y)
                    gn = (n.x, n.z, -n.y)
                    uv = uvl[li].uv if uvl is not None else None
                    vs.append(gv + gn + ((uv.x, 1.0 - uv.y) if uv is not None else (0.0, 0.0)))
                tris.append(vs)
            nb = name.encode('ascii')
            f.write(struct.pack('<H', len(nb)))
            f.write(nb)
            f.write(struct.pack('<I', len(tris)))
            for vs in tris:
                for v in vs:
                    f.write(struct.pack('<8f', *v))


def build_collapses(rocks, stones, rng):
    """Each of the 74 slots gets 3-5 upper stones and where they scatter."""
    # local Godot origin and centre height
    cen = []
    for i, st in enumerate(stones):
        ox, oy, oz = st[10], st[11], st[12]
        cen.append((math.atan2(oz, ox), oy, math.hypot(ox, oz), i))
    collapses = {}
    used = {}
    for slot in range(1, COLUMNS - 1):
        a = (slot + 0.5) * math.tau / COLUMNS
        cands = []
        for ang, y, rad, i in cen:
            diff = abs(wrap(ang - a))
            if diff < 0.135 and y > 0.22:
                # upper stones near the slot angle; higher is likelier
                score = diff * 5.0 + max(0.0, 0.74 - y) * 2.6 + max(0.0, rad - 8.1) * 1.2
                cands.append((score, i, diff, y))
        cands.sort()
        if len(cands) < 3:
            # wider net, lower stones if a sparse spot
            cands = []
            for ang, y, rad, i in cen:
                diff = abs(wrap(ang - a))
                if diff < 0.24 and y > 0.14:
                    score = diff * 4.0 + max(0.0, 0.7 - y) * 2.5
                    cands.append((score, i, diff, y))
            cands.sort()
        take = 3 + (slot % 3)  # 3, 4 or 5
        chosen = cands[:min(take, len(cands))]
        entries = []
        n = len(chosen)
        for k, (_, si, diff, y) in enumerate(chosen):
            st = stones[si]
            r = rocks[si]
            proxy = r['obj'].data
            # scatter on the outer foot, each its own spot
            spread = (k - (n - 1) * 0.5)
            ang = a + spread * 0.075 + rng.uniform(-0.018, 0.018)
            rad = R_OUT + 0.34 + (k % 3) * 0.20 + rng.uniform(-0.04, 0.10)
            rot = Euler((rng.uniform(-0.55, 0.55), rng.uniform(-0.55, 0.55), rng.uniform(0, math.tau)), 'XYZ').to_matrix()
            low = 1e9
            for v in proxy.vertices:
                low = min(low, (rot @ v.co).z)
            origin = Vector((rad * math.cos(ang), rad * math.sin(ang), 0.012 - low))
            flat = pose_flat(rot, origin, r['scale'])
            entries.append([si] + flat)
            used[si] = used.get(si, 0) + 1
        collapses[str(slot)] = entries
    return collapses, used


def emit_lod(kinds, lods, path):
    # binary: magic 'WLD1', uint16 count, then per kind: uint16 namelen, name,
    # uint32 tri_count, then tri_count * 3 * 8 float32 (pos xyz, normal xyz, uv xy).
    with open(path, 'wb') as f:
        f.write(b'WLD1')
        f.write(struct.pack('<H', len(kinds)))
        for name, orig in zip(kinds, lods):
            me = orig
            me.calc_loop_triangles()
            tris = []
            normals = me.corner_normals
            uvl = me.uv_layers.active.data if me.uv_layers.active else None
            for tri in me.loop_triangles:
                vs = []
                for li in tri.loops:
                    vi = me.loops[li].vertex_index
                    v = me.vertices[vi].co
                    n = normals[li].vector
                    # Godot local coords: C applied on Blender coords
                    gv = (v.x, v.z, -v.y)
                    gn = (n.x, n.z, -n.y)
                    uv = uvl[li].uv if uvl is not None else None
                    vs.append(gv + gn + ((uv.x, 1.0 - uv.y) if uv is not None else (0.0, 0.0)))
                tris.append(vs)
            nb = name.encode('ascii')
            f.write(struct.pack('<H', len(nb)))
            f.write(nb)
            f.write(struct.pack('<I', len(tris)))
            for vs in tris:
                for v in vs:
                    f.write(struct.pack('<8f', *v))
    return


def main():
    out_path, lod_path, stills_dir = args()
    clean_scene()
    sc = bpy.context.scene
    objs = import_rocks()
    kinds = KINDS
    axes = [rock_axis_len(objs[k]) for k in kinds]
    hulls = []
    lods = []
    for k, name in enumerate(kinds):
        hulls.append(hull_mesh(objs[name], 'hull_' + name))
        target = 300 if name.startswith('boulder') else 0
        if target > 0:
            lods.append(lod_mesh(objs[name], target))
        else:
            me = objs[name].data.copy()
            me.name = 'lod_' + name
            lods.append(me)
        # remove the imported visual objects so they do not collide
        bpy.data.objects.remove(objs[name], do_unlink=True)
    bpy.context.view_layer.objects.active = None
    # rigid body world
    bpy.ops.rigidbody.world_add()
    rbw = sc.rigidbody_world
    rbw.substeps_per_frame = 2
    rbw.solver_iterations = 5
    rbw.use_split_impulse = True
    t0 = time.time()
    form, rocks_all = simulate(sc, kinds, hulls, axes)
    print('SIM done %.1fs frame %d' % (time.time() - t0, sc.frame_current), flush=True)
    # Keep the settled wall up to the form's wall height: stones that piled
    # higher in the temporary chute are not part of the wall.
    rocks = []
    for r in rocks_all:
        ob = r['obj']
        bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        if max(v.z for v in bb) <= MAX_TOP_Z:
            rocks.append(r)
    print('KEEP %d of %d rocks (top z <= %.2f)' % (len(rocks), len(rocks_all), MAX_TOP_Z), flush=True)
    stones, stats = export_poses(rocks, kinds)
    print('STONES total %d big %d fill %d y %.3f..%.3f r %.3f..%.3f' %
          (len(stones), stats['big'], stats['fill'], stats['min_y'], stats['max_y'],
           stats['min_r'], stats['max_r']))
    # Height-band profile: widest radial extent of the stones at bands.
    bands = [(0.0, 0.15), (0.15, 0.30), (0.30, 0.45), (0.45, 0.60), (0.60, 0.80)]
    bstats = []
    for lo, hi in bands:
        rs = []
        for r in rocks:
            o = r['obj']
            bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
            zc = sum(v.z for v in bb) / 8.0
            if lo <= zc < hi:
                rs.append((min(math.hypot(v.x, v.y) for v in bb), max(math.hypot(v.x, v.y) for v in bb)))
        if rs:
            bstats.append((lo, hi, len(rs), round(min(x[0] for x in rs), 3), round(max(x[1] for x in rs), 3)))
        else:
            bstats.append((lo, hi, 0, 0, 0))
    print('BANDS', bstats)
    # collapse groups and spill poses
    c_rng = random.Random(SEED + 7)
    collapses, used = build_collapses(rocks, stones, c_rng)
    sizes = {}
    for slot, entries in collapses.items():
        sizes[len(entries)] = sizes.get(len(entries), 0) + 1
    print('COLLAPSE per slot sizes', sizes, 'unique stones', len(used),
          'max reuse', max(used.values()) if used else 0)
    data = {
        'version': 1,
        'ring': {'r_in': R_IN, 'r_out': R_OUT, 'top_width': TOP_W, 'height': H_WALL,
                 'columns': COLUMNS, 'gap_half': GAP_HALF},
        'kinds': kinds,
        'stones': stones,
        'collapses': collapses,
    }
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(data, f, separators=(',', ':'))
    os.makedirs(os.path.dirname(lod_path), exist_ok=True)
    emit_lod(kinds, lods, lod_path)
    print('WROTE %s (%d bytes), %s (%d bytes)' %
          (out_path, os.path.getsize(out_path), lod_path, os.path.getsize(lod_path)))


if __name__ == '__main__':
    main()
