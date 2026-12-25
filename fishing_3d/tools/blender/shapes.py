"""Shapes and the wear bake shared by the props modelled in Blender (harbour_skiff.py, angler_kit.py)."""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix, Euler

MATS = {}

def mat(name):
    if name not in MATS: MATS[name] = bpy.data.materials.new(name)
    return MATS[name]

def add(name, bm, m, smooth=38, bevel=0.0, seg=2):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    for k in (m if isinstance(m, list) else [m]): me.materials.append(mat(k))
    if bevel:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(40)
    bpy.context.view_layer.objects.active = o
    for p in me.polygons: p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(smooth))
    if bevel:
        w = o.modifiers.new('w', 'WEIGHTED_NORMAL'); w.keep_sharp = True
    return o

def rbox(name, at, size, m, bevel=.012, seg=2, rot=(0, 0, 0)):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    M = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1))
    bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
    return add(name, bm, m, 38, bevel, seg)

def loft(name, rings, m, caps=True, closed=True, smooth=40):
    bm = bmesh.new(); vs = [[bm.verts.new(p) for p in r] for r in rings]; n = len(rings[0])
    for a, b in zip(vs, vs[1:]):
        for j in range(n if closed else n - 1):
            q = (j + 1) % n
            bm.faces.new((a[j], a[q], b[q], b[j]))
    if caps: bm.faces.new(vs[0]); bm.faces.new(vs[-1])
    return add(name, bm, m, smooth)

def tube(name, path, r, m, sides=8, closed=False):
    path = [Vector(p) for p in path]; rings = []; up = Vector((0, 0, 1))
    for i, p in enumerate(path):
        a = path[i - 1] if i or closed else p; b = path[(i + 1) % len(path)] if i < len(path) - 1 or closed else p
        d = (b - a).normalized()
        x = d.cross(up); x = x.normalized() if x.length > .05 else Vector((1, 0, 0)); y = x.cross(d).normalized()
        rings.append([p + x * math.cos(k * math.tau / sides) * r + y * math.sin(k * math.tau / sides) * r for k in range(sides)])
    if closed: rings.append(rings[0])
    return loft(name, rings, m, not closed)

def oval(cx, cy, z, w, d, n=24, e=3.2):
    out = []
    for k in range(n):
        a = k * math.tau / n; c, s = math.cos(a), math.sin(a)
        out.append(Vector((cx + w * .5 * math.copysign(abs(c) ** (2 / e), c), cy + d * .5 * math.copysign(abs(s) ** (2 / e), s), z)))
    return out

def ss(a, b, x):
    x = max(0, min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x)

def bake_wear(ob, path, size, reach, edge, margin=.0015):
    """Unwrap ob and bake R how open a place is to the sky within reach metres, G its worn edges of edge metres."""
    bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=margin, area_weight=.4)
    bpy.ops.object.mode_set(mode='OBJECT')
    img = bpy.data.images.new('wear', size, size, alpha=False, float_buffer=False); img.colorspace_settings.name = 'Non-Color'
    for m in ob.data.materials:
        m.use_nodes = True; T = m.node_tree; T.nodes.clear(); nn = T.nodes.new; ln = T.links.new
        ao = nn('ShaderNodeAmbientOcclusion'); ao.samples = 12; ao.inputs['Distance'].default_value = reach
        bev = nn('ShaderNodeBevel'); bev.samples = 8; bev.inputs['Radius'].default_value = edge
        geo = nn('ShaderNodeNewGeometry'); dot = nn('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'
        ln(bev.outputs['Normal'], dot.inputs[0]); ln(geo.outputs['Normal'], dot.inputs[1])
        mr = nn('ShaderNodeMapRange'); mr.inputs['From Min'].default_value = .995; mr.inputs['From Max'].default_value = .82; ln(dot.outputs['Value'], mr.inputs['Value'])
        com = nn('ShaderNodeCombineColor'); ln(ao.outputs['AO'], com.inputs[0]); ln(mr.outputs['Result'], com.inputs[1])
        em = nn('ShaderNodeEmission'); ln(com.outputs[0], em.inputs['Color']); o = nn('ShaderNodeOutputMaterial'); ln(em.outputs[0], o.inputs[0])
        tx = nn('ShaderNodeTexImage'); tx.image = img; T.nodes.active = tx
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24; sc.view_settings.view_transform = 'Standard'
    sc.render.bake.margin = 6
    bpy.ops.object.bake(type='EMIT'); img.filepath_raw = path; img.file_format = 'PNG'; img.save()
    for m in ob.data.materials: m.node_tree.nodes.clear()
    return img
