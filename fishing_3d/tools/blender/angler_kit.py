"""What an angler leaves standing on a breakwater, for the harbour: an ice box, a bait box with
its ladle, a rod case, a canvas stool, a vacuum flask and a towel for the rail.

blender --background --factory-startup --python tools/blender/angler_kit.py -- <out.glb> <out_wear.png> [preview.png]

Each piece is its own mesh with its foot at the origin (the towel: the middle of the rail).
Materials are only names: Godot dresses each one (HarbourAngler.gd). The wear map holds R how open
a place is to the sky (AO), G worn edges. No maker's marks.
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix, Euler, noise

args = sys.argv[sys.argv.index('--') + 1:]
OUT, WEAR = args[0], args[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import *
rng = random.Random(881)
PIECES = {}

def piece(name):
    """Join everything made since the last piece into one."""
    new = [o for o in bpy.data.objects if o.type == 'MESH' and o.name not in PIECES]
    bpy.ops.object.select_all(action='DESELECT')
    for o in new: o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    bpy.ops.object.convert(target='MESH')
    if len(new) > 1: bpy.ops.object.join()
    o = bpy.context.object; o.name = name; PIECES[name] = o

def cloth(name, f, nu, nv, thick, m):
    bm = bmesh.new(); g = [[bm.verts.new(f(i / nu, j / nv)) for j in range(nv + 1)] for i in range(nu + 1)]
    for i in range(nu):
        for j in range(nv): bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    o = add(name, bm, m, 180); s = o.modifiers.new('s', 'SOLIDIFY'); s.thickness = thick; s.offset = 0
    return o

# ---- Ice box, 28 litres: body, lid with a pressed panel, latch, hinge, folded handle, feet.
W, D = .47, .30
loft('body', [oval(0, 0, z, W * k, D * k, 40, 7) for z, k in ((.012, .86), (.018, .885), (.032, .90), (.15, .945), (.262, .985), (.268, 1.0), (.280, 1.0))], 'shell')
loft('gasket', [oval(0, 0, z, W * .985, D * .975, 40, 7) for z in (.279, .287)], 'seal')
loft('lid', [oval(0, 0, z, W * k, D * k2, 40, 7) for z, k, k2 in ((.286, 1.012, 1.02), (.291, 1.025, 1.04), (.318, 1.02, 1.032), (.331, 1.0, 1.0), (.336, .97, .955), (.336, .86, .80), (.332, .845, .775))], 'lid')
rbox('latch', (0, -D * .5 - .012, .272), (.085, .018, .075), 'lid', .005); rbox('latch_lip', (0, -D * .5 - .022, .240), (.07, .014, .012), 'lid', .003)
for x in (-.13, .13): rbox('hinge', (x, D * .5 + .008, .285), (.06, .014, .03), 'seal', .004)
for s in (-1, 1): rbox('pivot', (s * (W * .5 + .006), .0, .225), (.018, .05, .05), 'seal', .006)
tube('handle', [(-W * .5 - .012, 0, .225), (-W * .5 - .014, .07, .20), (-W * .5 - .010, D * .5 + .010, .172), (-W * .5 + .03, D * .5 + .026, .165), (0, D * .5 + .028, .163), (W * .5 - .03, D * .5 + .026, .165), (W * .5 + .010, D * .5 + .010, .172), (W * .5 + .014, .07, .20), (W * .5 + .012, 0, .225)], .0085, 'seal', 9)
for x in (-.17, .17):
    for y in (-.09, .09): rbox('foot', (x, y, .008), (.05, .03, .016), 'seal', .004)
tube('drain', [(-W * .46, -.07, .045), (-W * .5 - .008, -.07, .045)], .013, 'seal', 10)
piece('ice_box')

# ---- Bait box: a soft square tub, its rim, the mix heaped to one side, ladle in its sleeve.
def tub(z, k): return oval(0, 0, z, .37 * k, .26 * k, 32, 9)
rings = [tub(.004, .90), tub(.010, .95), tub(.05, .965), tub(.14, .985 + .01), tub(.235, 1.0), tub(.243, 1.045), tub(.262, 1.05), tub(.268, 1.02), tub(.262, .965), tub(.20, .945), tub(.07, .925), tub(.055, .90)]
for r in rings[2:5]:
    for v in r: v += Vector((v.x, v.y, 0)).normalized() * .006 * noise.noise(Vector((v.x * 9, v.y * 9, v.z * 14 + 3)))
loft('tub', rings, 'eva', True, True, 32)
def mix(u, v):
    x, y = (u - .5) * .335, (v - .5) * .228
    h = .125 + .055 * u + .016 * noise.fractal(Vector((x * 16, y * 16, 1)), 1, 2, 4) + .005 * noise.noise(Vector((x * 95, y * 95, 5)))
    return Vector((x, y, h))
bm = bmesh.new(); N = 26; g = [[bm.verts.new(mix(i / N, j / N)) for j in range(N + 1)] for i in range(N + 1)]
for i in range(N):
    for j in range(N): bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
add('mix', bm, 'bait', 60)
tube('strap', [(-.165, 0, .235), (-.205, .01, .20), (-.215, .03, .14), (-.205, .05, .08), (-.19, .055, .03)], .008, 'web', 6)
tube('sleeve', [(.205, .07, .03), (.205, .07, .21)], .017, 'eva', 10)
stick = [(.205, .07, .05), (.206, .068, .30), (.214, .060, .62), (.222, .052, .70)]
tube('stick', stick, .0055, 'stick', 7); tube('grip', [(.205, .07, .05), (.2055, .0695, .20)], .0105, 'eva', 9)
cup = []
for z, r in ((.0, .010), (.004, .018), (.020, .026), (.052, .029), (.054, .027), (.022, .023), (.008, .015)):
    cup.append([Vector((.222, .052, .70)) + Euler((.5, .25, 0)).to_matrix() @ Vector((math.cos(k * math.tau / 14) * r, math.sin(k * math.tau / 14) * r, z)) for k in range(14)])
loft('cup', cup, 'scoop', True, True, 50)
piece('bait_box')

# ---- Rod case, lying on its side: stiffened cloth over three rods, a zip, pocket and straps.
LEN = 1.38; rings = []
for i in range(47):
    t = i / 46; y = (t - .5) * LEN; end = min(1, math.sqrt(max(0, 1 - (1 - min(1, min(t, 1 - t) / .045)) ** 2)) * .82 + .18)
    w = (.185 + .030 * ss(.55, .95, t) + .012 * math.sin(t * 17)) * end; h = (.118 + .022 * ss(.5, .9, t) + .006 * math.sin(t * 23 + 1)) * end
    r = oval(0, y, 0, w, h, 28, 2.6); out = []
    for v in r:
        x, z = v.x, v.y - y
        z = max(z, -h * .40) + h * .40
        out.append(Vector((x + .004 * noise.noise(Vector((x * 20, y * 9, z * 20))), y, z + .005 * noise.noise(Vector((x * 14, y * 12, 7))) * (z > .02))))
    rings.append(out)
loft('case', rings, 'cloth', True, True, 60)
def over(x, y, lift):
    t = y / LEN + .5; w = .185 + .030 * ss(.55, .95, t) + .012 * math.sin(t * 17); h = .118 + .022 * ss(.5, .9, t) + .006 * math.sin(t * 23 + 1)
    q = max(0, 1 - abs(x / (w * .5)) ** 2.6) ** (1 / 2.6)
    return Vector((x, y, h * .5 * q + h * .40 + lift))
tube('zip', [over(.045, -.62 + k * .031, .001) for k in range(41)], .0032, 'seal', 5)
for y in (-.36, .30):
    band = [over(x, y, .0015) for x in [-.084 + .014 * k for k in range(13)]]
    loft('band', [[p + Vector((0, -.019, 0)), p + Vector((0, .019, 0)), p + Vector((0, .019, .003)), p + Vector((0, -.019, .003))] for p in band], 'web', True, True, 40)
def pocket(u, v):
    p = over(-.070 + .10 * u, -.14 + .30 * v, 0); q = min(1, 4 * min(u, 1 - u, v * 1.6, (1 - v) * 1.6)); p.z += .016 * ss(0, 1, q) + .002; return p
cloth('pocket', pocket, 10, 18, .002, 'cloth')
tube('carry', [over(-.02, -.33, .006), over(-.02, -.27, .03), over(-.035, -.16, .046), over(-.05, 0, .050), over(-.04, .16, .044), over(-.02, .24, .028), over(-.02, .29, .006)], .0075, 'web', 7)
tube('sling', [over(.02, .33, .004), Vector((.12, .40, .03)), Vector((.17, .30, .008)), Vector((.20, .08, .007)), Vector((.17, -.14, .008)), Vector((.145, -.30, .03)), over(.03, -.38, .004)], .006, 'web', 6)
piece('rod_case')

# ---- A folding canvas stool, its seat dished by years of sitting.
H = .43
for s in (-1, 1):
    for k, q in ((1, 0), (-1, .022)):
        x = s * (.165 - q); tube('leg', [(x, -k * .185, .012), (x, -k * .19, .02), (x, k * .165, H - .022), (x, k * .17, H - .008)], .0085, 'steel', 9)
        tube('shoe', [(x, -k * .186, .0), (x, -k * .182, .035)], .0125, 'seal', 9)
    tube('pin', [(s * .175, .0, H * .5), (s * .132, .0, H * .5)], .006, 'steel', 8)
for y in (-.172, .172): tube('bar', [(-.18, y, H - .008), (.18, y, H - .008)], .0085, 'steel', 9)
for y in (-.186, .186): tube('sill', [(-.165, y, .018), (.165, y, .018)], .007, 'steel', 8)
def seat(u, v):
    x = (u - .5) * .335; y = (v - .5) * .36; e = abs(2 * v - 1); sag = .052 * (1 - e ** 2.4) * (1 - .35 * (2 * u - 1) ** 2)
    return Vector((x * (1 - .05 * (1 - e * e)), y, H + .006 - sag + .0035 * math.sin(u * 31 + 3 * v) * (1 - e) - .012 * ss(.93, 1, e)))
cloth('seat', seat, 22, 26, .003, 'canvas')
for y in (-.172, .172): tube('hem', [(-.166, y, H - .006), (.166, y, H - .006)], .0125, 'canvas', 10)
piece('stool')

# ---- Vacuum flask.
def turned(name, prof, m, n=28, smooth=35): loft(name, [[Vector((math.cos(k * math.tau / n) * r, math.sin(k * math.tau / n) * r, z)) for k in range(n)] for r, z in prof], m, True, True, smooth)
turned('flask', [(.030, 0), (.036, .003), (.037, .010), (.037, .195), (.034, .206), (.030, .211)], 'flask')
turned('ring', [(.0315, .209), (.0325, .211), (.0325, .218), (.0315, .220)], 'seal')
turned('cup', [(.032, .219), (.0345, .222), (.0335, .268), (.031, .276), (.024, .279)], 'steel')
piece('flask')

# ---- A washed-out towel thrown over the rail (rail 24 mm in radius along y).
def towel(slide, bunch, seed):
    def f(u, v):
        s = (v - slide) * .68; r = .0275; w = (u - .5); y = w * .29 * bunch + .010 * noise.noise(Vector((v * 3, seed, 2)))
        d = max(0., abs(s) - r * math.pi / 2); k = math.copysign(1, s)
        fold = .015 * noise.noise(Vector((u * 5.5 + .9 * d, seed * 3.1 + k, d * 1.6))) + .007 * noise.noise(Vector((u * 13, seed + k * 4, d * 4))) + .006 * (1 - bunch) * math.sin(u * 26 + seed)
        if d <= 0: a = s / r; return Vector((math.sin(a) * (r + .004 * noise.noise(Vector((u * 9, a, seed)))), y, math.cos(a) * r + .004 * abs(noise.noise(Vector((u * 11, a, seed))))))
        belly = .016 * ss(.03, .2, d) - .010 * ss(.2, .45, d)
        return Vector((k * (r + max(-.004, fold * ss(0, .12, d) + belly)), y * (1 - .22 * ss(0, .3, d)) + (.03 * noise.noise(Vector((seed, k, d * 2.2)))) * ss(0, .3, d), -d - .022 * noise.noise(Vector((u * 2.2, seed * 2, k))) * ss(.1, .4, d)))
    return f
cloth('towel', towel(.42, 1.0, 3.7), 40, 50, .0038, 'towel')
piece('towel')
cloth('towel', towel(.30, .62, 11.2), 40, 50, .0038, 'towel')
piece('towel_bunched')

# ---- One sheet for all of them.
names = list(PIECES); spread = {}
for i, n in enumerate(names):
    o = PIECES[n]; at = o.data.attributes.new('piece', 'INT', 'FACE'); at.data.foreach_set('value', [i] * len(o.data.polygons)); o.location.x += i * 3; spread[i] = i * 3
bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = PIECES[names[0]]; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); bpy.ops.object.join(); allof = bpy.context.object
tris = sum(len(p.vertices) - 2 for p in allof.data.polygons)
img = bake_wear(allof, WEAR, 1024, .16, .005, .003)
done = []
for i, n in enumerate(names):
    bm = bmesh.new(); bm.from_mesh(allof.data); lay = bm.faces.layers.int['piece']
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[lay] != i], context='FACES'); bmesh.ops.translate(bm, verts=bm.verts, vec=(-spread[i], 0, 0))
    me = bpy.data.meshes.new(n); bm.to_mesh(me); bm.free()
    for m in allof.data.materials: me.materials.append(m)
    o = bpy.data.objects.new(n, me); bpy.context.collection.objects.link(o); done.append(o)
bpy.data.objects.remove(allof)
for o in done: o.name = names[done.index(o)]
print('KIT tris', tris, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in done}, [m.name for m in done[0].data.materials])
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
if len(args) > 2:
    sc = bpy.context.scene
    cols = {'shell': (.62, .63, .60), 'lid': (.06, .20, .38), 'seal': (.03, .03, .03), 'eva': (.04, .05, .06), 'bait': (.22, .12, .08), 'web': (.08, .08, .09), 'stick': (.05, .05, .05), 'scoop': (.5, .06, .03), 'cloth': (.05, .06, .07), 'steel': (.5, .5, .5), 'canvas': (.09, .14, .10), 'flask': (.05, .13, .10), 'towel': (.5, .47, .40)}
    for m in done[0].data.materials:
        T = m.node_tree; p = T.nodes.new('ShaderNodeBsdfPrincipled'); o = T.nodes.new('ShaderNodeOutputMaterial'); T.links.new(p.outputs[0], o.inputs[0]); p.inputs['Base Color'].default_value = (*cols[m.name], 1); p.inputs['Roughness'].default_value = .55
    for o, at in zip(done, ((-.55, .1, 0), (0, -.05, 0), (.15, .75, 0), (.62, .05, 0), (.32, -.22, 0), (.95, -.1, .5))): o.location = at
    wd = bpy.data.worlds.new('w'); sc.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.55, .65, .8, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3; sun.rotation_euler = (.7, .3, .6); bpy.context.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=8)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); bpy.context.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 40
    sc.cycles.samples = 32; sc.render.resolution_x, sc.render.resolution_y = 1400, 800
    cam.location = (.5, -2.2, 1.35); cam.rotation_euler = (Vector((.15, .15, .15)) - cam.location).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = args[2]; bpy.ops.render.render(write_still=True)
print('KIT_OK')
