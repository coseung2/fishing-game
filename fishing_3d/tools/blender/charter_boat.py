"""Build the 푸른여 charter boat in Blender and export it as GLB.

blender --background --factory-startup --python tools/blender/charter_boat.py -- <out.glb>

Coordinates: Blender X = Godot x, Blender Y = -Godot z (bow is +Y), Z = up.
The deck is at DECK above the water, as in maps/OpenSea.gd.
"""
import bpy, bmesh, math, sys
from mathutils import Vector

DECK, HALF_BEAM, BOW, STERN = 1.05, 2.25, 7.0, -7.3
out = sys.argv[sys.argv.index('--') + 1]

bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, rgb, rough=.5, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (*rgb, 1)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    return m

M = {k: mat(k, *v) for k, v in {
    'gelcoat': ((.92, .91, .88), .35), 'boot': ((.07, .2, .45), .35),
    'antifoul': ((.12, .07, .06), .8), 'deck': ((.62, .63, .61), .9),
    'glass': ((.02, .04, .06), .05, .2), 'steel': ((.75, .77, .78), .25, 1.0),
    'rubber': ((.03, .03, .03), .8), 'roof': ((.16, .33, .58), .45),
    'strake': ((.05, .05, .05), .6), 'trim': ((.85, .85, .82), .4)}.items()}

def obj(name, me, mats):
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for m in mats: o.data.materials.append(M[m])
    return o

def smooth(o, angle=35):
    o.data.shade_smooth_by_angle(angle=math.radians(angle)) if hasattr(o.data, 'shade_smooth_by_angle') else None
    for p in o.data.polygons: p.use_smooth = True
    mod = o.modifiers.new('ws', 'WEIGHTED_NORMAL'); mod.keep_sharp = True

def bevel(o, w=.03, seg=2):
    b = o.modifiers.new('bv', 'BEVEL'); b.width = w; b.segments = seg; b.limit_method = 'ANGLE'
    b.harden_normals = True

def box(name, center, size, m, w=.03):
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts: v.co = Vector((v.co.x*size[0], v.co.y*size[1], v.co.z*size[2])) + Vector(center)
    bm.to_mesh(me); bm.free()
    o = obj(name, me, [m]); bevel(o, w); smooth(o); return o

# ---- Hull: lofted sections, keel -> chine -> stripe -> knuckle -> sheer.
def beam(t):
    s = max(0, min(1, (t-.55)/.45)); s = s*s*(3-2*s)
    return (HALF_BEAM+.15)*(1-s**1.6)*(1-.04*(1-t))
def sheer(t):
    s = max(0, min(1, (t-.55)/.45)); s = s*s*(3-2*s)
    return DECK+.95+.75*s**1.8
def keel(t):
    s = max(0, min(1, (t-.75)/.25)); return .3+(.18-.3)*s*s*(3-2*s)

N = 48
y0, y1 = STERN+.25, BOW-1.3
rows = []
for i in range(N+1):
    t = i/N; y = y0+(y1-y0)*t; b = beam(t); k = keel(t); sh = sheer(t)
    f = max(0, min(1, (t-.6)/.4)); f = f*f*(3-2*f)
    chine = Vector((b*(.82+(.3-.82)*f), y, -.25+(-k*.4+.25)*f))
    knuck = Vector((b*.98, y, sh-.45))
    lerp = lambda z: chine.lerp(knuck, max(0, min(1, (z-chine.z)/(knuck.z-chine.z))))
    inner = max(0.0, b-.12)
    rows.append([Vector((0, y, -k)), chine, lerp(-.06), lerp(.3), knuck, Vector((b, y, sh)), Vector((inner, y, sh)), Vector((inner, y, DECK+.05))])
me = bpy.data.meshes.new('hull'); bm = bmesh.new()
grid = [[bm.verts.new(v) for v in r] for r in rows]
gridm = [[bm.verts.new(Vector((-v.x, v.y, v.z))) for v in r] for r in rows]
slot = [2, 2, 1, 0, 0, 0, 0]          # antifoul, boot stripe, white topsides, bulwark inside
names = ['gelcoat', 'boot', 'antifoul']
for g, flip in ((grid, False), (gridm, True)):
    for i in range(N):
        for j in range(len(rows[0])-1):
            q = [g[i][j], g[i+1][j], g[i+1][j+1], g[i][j+1]]
            f = bm.faces.new(q[::-1] if flip else q); f.material_index = slot[j]
# Transom.
for j in range(len(rows[0])-2):
    f = bm.faces.new([grid[0][j], grid[0][j+1], gridm[0][j+1], gridm[0][j]]); f.material_index = slot[j]
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.001)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me); bm.free()
hull = obj('hull', me, names); smooth(hull, 30)

# Deck plate following the hull inside the bulwarks.
me = bpy.data.meshes.new('deck'); bm = bmesh.new()
L = [bm.verts.new((-(max(0.0,beam(i/N*.93)-.13)), y0+(y1-y0)*i/N*.93, DECK+.05+max(0, sheer(i/N*.93)-DECK-.95)*.5)) for i in range(N+1)]
R = [bm.verts.new((max(0.0,beam(i/N*.93)-.13), y0+(y1-y0)*i/N*.93, DECK+.05+max(0, sheer(i/N*.93)-DECK-.95)*.5)) for i in range(N+1)]
for i in range(N): bm.faces.new([L[i], R[i], R[i+1], L[i+1]])
bm.to_mesh(me); bm.free(); obj('deck', me, ['deck'])

# Rubbing strake and bulwark cap as swept profiles along the sheer.
def sweep(name, offs, radius, m, tmax=.97):
    cu = bpy.data.curves.new(name, 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = radius; cu.bevel_resolution = 2; cu.resolution_u = 2
    sp = cu.splines.new('NURBS'); sp.order_u = 4; sp.use_endpoint_u = True; pts = []
    for i in list(range(41)) + list(range(39, -1, -1)):
        side = -1 if len(pts) < 41 else 1
        t = i/40*tmax; x = max(0.0, beam(t)+offs[0])
        pts.append((side*x, y0+(y1-y0)*t, sheer(t)+offs[1]))
    if True:
        sp.points.add(len(pts)-1)
        for p, c in zip(sp.points, pts): p.co = (*c, 1)
    o = bpy.data.objects.new(name, cu); bpy.context.collection.objects.link(o)
    o.data.materials.append(M[m]); return o
sweep('strake', (.03, -.48), .05, 'strake', 1.0)
sweep('cap', (-.06, .02), .06, 'trim', 1.0)
sweep('rail', (-.06, .6), .02, 'steel', .93)
# Stanchions.
for side in (-1, 1):
    for i in range(0, 13):
        t = i/12*.93
        bpy.ops.mesh.primitive_cylinder_add(radius=.022, depth=.58, location=(side*(beam(t)-.06), y0+(y1-y0)*t, sheer(t)+.31), vertices=10)
        o = bpy.context.object; o.data.materials.append(M['steel']); smooth(o)
# Transom rail.
cu = bpy.data.curves.new('aft', 'CURVE'); cu.dimensions = '3D'; cu.bevel_depth = .02
sp = cu.splines.new('POLY'); sp.points.add(1)
sp.points[0].co = (-beam(0)+.06, y0, sheer(0)+.6, 1); sp.points[1].co = (beam(0)-.06, y0, sheer(0)+.6, 1)
o = bpy.data.objects.new('aft', cu); bpy.context.collection.objects.link(o); o.data.materials.append(M['steel'])

# ---- Wheelhouse (Godot centre z 2.7 -> Blender y -2.7).
cy = -2.7
box('house', (0, cy, DECK+1.1), (2.9, 3.8, 2.2), 'gelcoat', .06)
box('roof', (0, cy+.1, DECK+2.27), (3.2, 4.3, .12), 'roof', .04)
# Raked windscreen block and panes.
ws = box('screen', (0, cy+1.95, DECK+1.75), (2.9, .1, .95), 'gelcoat', .03); ws.rotation_euler.x = -.28
for k in range(3):
    p = box('pane%d' % k, (-.95+k*.95, cy+2.0, DECK+1.78), (.82, .04, .72), 'glass', .02); p.rotation_euler.x = -.28
for side in (-1, 1):
    for k in range(2):
        box('win', (side*1.46, cy+.9-k*1.3, DECK+1.65), (.04, .95, .62), 'glass', .015)
box('door', (.5, cy-1.92, DECK+1.0), (.8, .05, 1.8), 'trim', .02)
box('doorwin', (.5, cy-1.95, DECK+1.35), (.55, .03, .5), 'glass', .01)
# Roof rail, radar, whips, mast and lights.
for side in (-1, 1):
    box('roofrail', (side*1.45, cy+.1, DECK+2.6), (.04, 3.9, .04), 'steel', .015)
bpy.ops.mesh.primitive_cylinder_add(radius=.34, depth=.3, location=(-.5, cy-.3, DECK+2.5), vertices=24)
o = bpy.context.object; o.data.materials.append(M['trim']); bevel(o, .05, 3); smooth(o)
for k in range(2):
    h = 2.4+k*.6
    bpy.ops.mesh.primitive_cone_add(radius1=.02, radius2=.008, depth=h, location=(.9+k*.25, cy-1.4, DECK+2.33+h/2), vertices=8)
    bpy.context.object.data.materials.append(M['trim'])
bpy.ops.mesh.primitive_cylinder_add(radius=.05, depth=2.2, location=(0, cy-.9, DECK+3.4), vertices=12)
bpy.context.object.data.materials.append(M['steel'])
# Fenders.
for side in (-1, 1):
    for gz in (-2.5, .5, 3.5, 6.0):
        t = (-gz-y0)/(y1-y0)
        bpy.ops.mesh.primitive_torus_add(major_radius=.28, minor_radius=.09, location=(side*(beam(t)+.12), -gz, sheer(t)-.75), rotation=(0, math.pi/2, 0))
        o = bpy.context.object; o.data.materials.append(M['rubber']); smooth(o)
# Bow pulpit.
bpy.ops.mesh.primitive_torus_add(major_radius=.94, minor_radius=.02, location=(0, y1-1.2, sheer(.88)+.55), major_segments=32, minor_segments=6)
o = bpy.context.object; o.scale = (1, 1.3, 1); o.data.materials.append(M['steel'])

# Convert curves, apply modifiers, join into one object per material use.
bpy.ops.object.select_all(action='SELECT')
for o in list(bpy.context.selected_objects):
    if o.type == 'CURVE':
        bpy.context.view_layer.objects.active = o; bpy.ops.object.convert(target='MESH')
bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active = hull
bpy.ops.object.convert(target='MESH')
bpy.ops.object.join()
b = bpy.context.object; b.name = 'charter_boat'
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.003, scale_to_bounds=False)
bpy.ops.object.mode_set(mode='OBJECT')
print('BOAT tris', sum(len(p.vertices)-2 for p in b.data.polygons))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_apply=True, export_yup=True)
print('BOAT_OK', out)
