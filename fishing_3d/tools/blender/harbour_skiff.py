"""A 1 to 2 tonne east-coast inshore boat (FRP, outboard, standing console), for the harbour.

blender --background --factory-startup --python tools/blender/harbour_skiff.py -- <out.glb> <out_wear.png> [preview.png]

After the open boats in the project's harbour reference (docs/references/estuary_breakwater.md, E):
sky-blue inside, a string of yellow floats round the gunwale, a tilted outboard, a narrow
console under a roof that reaches forward. No maker's marks.
Blender X = Godot x, Blender Y = -Godot z (bow is +Y), Z = up, the still waterline at z = 0.
Materials are only names: Godot dresses each one (HarbourSkiff.gd). The wear map holds
R how open a place is to the sky (AO), G worn edges, B unused.
"""
import bpy, bmesh, math, random, sys
from mathutils import Vector, Matrix, Euler

args = sys.argv[sys.argv.index('--') + 1:]
OUT, WEAR = args[0], args[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(4107)
L, B, DECK = 9.0, 1.32, .34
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

# ---- The hull: one skin from the keel out, over the capping and down inside.
def half(t): return B * (.90 + .10 * ss(0, .35, t)) * (1 - .965 * max(0, (t - .46) / .54) ** 2.5)
def sheer(t): return .76 + .66 * ss(.40, 1.05, t) ** 1.25
def along(t, z): return -L / 2 + L * t + .62 * ss(.72, 1, t) * max(0, min(1.25, (z + .3) / 1.3)) - .30 * ss(.72, 1, t)

N = 60
def section(t):
    b, sh = half(t), sheer(t); keel = -.36 + .50 * ss(.74, 1, t); cz = -.02 + .50 * ss(.50, 1, t); cx = b * (.86 - .34 * ss(.5, 1, t))
    kx, kz = b, sh - .23
    pts = [(0, keel), (cx * .5, keel + (cz - keel) * .56), (cx, cz), (cx + .045 * min(1, b), cz + .004), (cx + .030 * min(1, b), cz + .040)]
    for u in (.30, .62, .90): pts.append((cx + (kx - cx) * (u ** 1.25) + .02, cz + .04 + (kz - cz - .04) * u))
    pts += [(kx + .035, kz + .015), (kx + .038, kz + .150), (kx + .070, sh - .050), (kx + .072, sh - .006), (kx + .058, sh + .006), (kx - .085, sh + .006), (kx - .100, sh - .010), (kx - .098, sh - .060), (kx - .070, sh - .075)]
    # Inside, the wall keeps a skin's thickness from the outside, however fine the bow.
    outer = pts[1:9]; foot = min(max(DECK, cz + .10), sh - .12)
    def within(z):
        for (xa, za), (xb, zb) in zip(outer, outer[1:]):
            if za <= z <= zb and zb > za: return xa + (xb - xa) * (z - za) / (zb - za)
        return outer[-1][0]
    for u in (.35, .7, .97):
        z = sh - .075 + (foot - sh + .075) * u; pts.append((min(kx - .070 - .05 * u, within(z) - .055), z))
    pts.append((min(kx - .20, within(foot) - .12), foot))
    return [Vector((max(x, 0.0), along(t, z), z)) for x, z in pts]
def inner(t, z):
    """Half the room between the inside walls at height z."""
    a = section(t)[-5:]
    for p, q in zip(a, a[1:]):
        if q.z <= z <= p.z and p.z > q.z: return q.x + (p.x - q.x) * (z - q.z) / (p.z - q.z)
    return a[-2].x if z < a[-1].z else a[0].x
bm = bmesh.new(); rows = [section(i / N) for i in range(N + 1)]; n = len(rows[0])
R = [[bm.verts.new(p) for p in r] for r in rows]; Q = [[bm.verts.new((-p.x, p.y, p.z)) for p in r] for r in rows]
slot = lambda j: 0 if j < 10 else (1 if j < 15 else 2)
for G in (R, Q):
    for i in range(N):
        for j in range(n - 1):
            f = bm.faces.new((G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1])); f.material_index = slot(j)
for j in range(12): # transom outside, its capping, and inside
    f = bm.faces.new((R[0][j], R[0][j + 1], Q[0][j + 1], Q[0][j])); f.material_index = 0
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0015)
bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.0008)
add('hull', bm, ['hull', 'cap', 'inside'], 34)
w0 = half(0); sh0 = sheer(0)
rbox('transom', (0, -L / 2 + .075, (DECK + sh0) / 2 - .02), (2 * w0 - .16, .12, sh0 - DECK + .04), 'inside', .015)
rbox('transom_cap', (0, -L / 2 + .055, sh0 + .004), (2 * w0 + .13, .17, .045), 'cap', .012)

# ---- The deck, the raised bow, hatches, thwarts and moulded ribs.
def strip(name, t0, t1, z, m, k=30):
    bm = bmesh.new(); prev = None
    for i in range(k + 1):
        t = t0 + (t1 - t0) * i / k; zz = z(t); x = max(.004, inner(t, zz) + .02)
        a, b = bm.verts.new((-x, along(t, zz), zz)), bm.verts.new((x, along(t, zz), zz))
        if prev: bm.faces.new((prev[0], prev[1], b, a))
        prev = (a, b)
    return add(name, bm, m)
strip('deck', .004, .735, lambda t: DECK, 'inside')
strip('foredeck', .715, .985, lambda t: sheer(t) - .115, 'inside', 20)
tf = .715; zf = sheer(tf) - .115; yf = along(tf, zf)
loft('fore_bulk', [[Vector((x * (inner(tf, z) + .02), yy, z)) for x, z in [(-1, zf - .01), (-1, (zf + DECK) / 2), (-1, DECK - .01), (1, DECK - .01), (1, (zf + DECK) / 2), (1, zf - .01)]] for yy in (yf - .005, yf + .045)], 'inside')
rbox('fore_nose', (0, yf - .01, zf - .012), (2 * inner(tf, zf), .09, .055), 'inside', .018)
rbox('locker_lid', (0, yf + .56, sheer(.77) - .095), (.95, .62, .05), 'inside', .018)
rbox('locker_door', (0, yf - .012, DECK + .23), (.70, .025, .30), 'inside', .010)
for y, w, d in ((1.10, 1.42, .86), (.02, 1.42, .92)):
    rbox('coaming', (0, y, DECK + .045), (w + .10, d + .10, .09), 'inside', .016)
    rbox('gap', (0, y, DECK + .094), (w + .02, d + .02, .012), 'seal', .003, 1)
    for s in (-1, 1):
        rbox('lid', (s * w * .252, y, DECK + .118), (w * .49, d - .02, .045), 'inside', .014)
        tube('lift', [(s * w * .252 - .07, y - d * .33, DECK + .143), (s * w * .252 - .07, y - d * .33, DECK + .170), (s * w * .252 + .07, y - d * .33, DECK + .170), (s * w * .252 + .07, y - d * .33, DECK + .143)], .007, 'steel', 6)
rbox('thwart', (0, -2.75, DECK + .16), (2 * half(.19) - .18, .42, .30), 'inside', .022)
rbox('well', (0, -3.62, DECK + .10), (2 * half(.09) - .18, .10, .22), 'inside', .018)
for s in (-1, 1):
    for i in range(7):
        t = .07 + i * .077; b, sh = half(t), sheer(t)
        rbox('rib', (s * (inner(t, .55) - .005), along(t, .5), (DECK + sh - .07) / 2), (.055, .085, sh - .07 - DECK), 'inside', .016, 2, (0, s * .10, 0))
    path = [(s * (inner(t, DECK) - .01), along(t, .4), DECK + .012) for t in [i / 24 * .70 + .01 for i in range(25)]]
    tube('cove', path, .022, 'inside', 6)

# ---- The console: a moulded pedestal, a windowed top, a roof reaching forward.
cy, w, d = -1.38, .94, .80
low = [(DECK, 1.06, 1.05), (DECK + .035, 1.06, 1.05), (DECK + .06, 1.0, 1.0), (DECK + .12, .985, .985), (DECK + .56, .965, .93), (DECK + .93, .955, .86)]
loft('pedestal', [oval(0, cy, z, w * a, d * b, 28, 7) for z, a, b in low], 'console')
top = [(DECK + .93, .90, .74, .00), (DECK + .97, .90, .74, .0), (DECK + 1.40, .88, .71, .045), (DECK + 1.80, .86, .70, .10)]
loft('hood', [oval(0, cy - .02 + o, z, a, b, 28, 7) for z, a, b, o in top], 'console')
loft('ledge', [oval(0, cy, z, a, b, 28, 7) for z, a, b in ((DECK + .90, .955, .80), (DECK + .915, .985, .83), (DECK + .945, .985, .83), (DECK + .96, .93, .77))], 'console')
def window(at, wide, high, rot):
    M = Matrix.Translation(at) @ Euler(rot).to_matrix().to_4x4()
    def ring(ww, hh, y, e=6): return [M @ Vector((p.x, y, p.y)) for p in oval(0, 0, 0, ww, hh, 24, e)]
    loft('gasket', [ring(wide + .055, high + .055, -.004), ring(wide + .050, high + .050, .013), ring(wide + .010, high + .010, .014), ring(wide, high, .002)], 'seal', False)
    loft('pane', [ring(wide + .004, high + .004, .0015), ring(wide * .5, high * .5, .0018)], 'glass', True)
lean = math.atan2(.10, .85)
window((0, cy + .428, DECK + 1.40), .66, .60, (-lean, 0, 0))
for s in (-1, 1): window((s * .4545, cy + .03, DECK + 1.41), .46, .56, (0, -s * .024, -s * math.pi / 2))
# Aft side: the dark well the helmsman works in, wheel, dials, throttle.
rbox('helm_well', (0, cy - .350, DECK + 1.42), (.66, .10, .66), 'seal', .03)
rbox('dash', (0, cy - .425, DECK + 1.02), (.78, .22, .12), 'console', .03, 3, (.42, 0, 0))
for k in range(3): loft('dial', [[Vector((-.24 + k * .24, cy - .52, DECK + 1.04)) + Vector((math.cos(a) * r, -h, math.sin(a) * r)) for a in [q * math.tau / 14 for q in range(14)]] for r, h in ((.052, 0), (.052, .016), (.040, .018), (.036, .010))], 'seal')
hub = Vector((-.10, cy - .60, DECK + .80)); tilt = Euler((.40, 0, 0)).to_matrix()
tube('wheel', [hub + tilt @ Vector((math.cos(a) * .19, 0, math.sin(a) * .19)) for a in [q * math.tau / 28 for q in range(28)]], .014, 'seal', 8, True)
for q in range(5): tube('spoke', [hub, hub + tilt @ Vector((math.cos(q * math.tau / 5) * .185, 0, math.sin(q * math.tau / 5) * .185))], .008, 'steel', 6)
tube('column', [hub, hub + tilt @ Vector((0, .20, 0))], .026, 'steel', 10)
rbox('plotter', (-.16, cy - .40, DECK + 1.17), (.25, .07, .17), 'console', .014, 2, (.30, 0, 0)); rbox('screen', (-.16, cy - .437, DECK + 1.172), (.20, .008, .125), 'glass', .004, 1, (.30, 0, 0))
rbox('radio', (.20, cy - .405, DECK + 1.60), (.20, .06, .075), 'steel', .008); tube('radio_cord', [(.29, cy - .43, DECK + 1.59), (.33, cy - .46, DECK + 1.44), (.27, cy - .45, DECK + 1.34), (.24, cy - .44, DECK + 1.46)], .006, 'seal', 5)
for s in (-1, 1): tube('grab', [(s * .478, cy - .30, DECK + 1.10), (s * .515, cy - .30, DECK + 1.14), (s * .505, cy - .28, DECK + 1.66), (s * .462, cy - .28, DECK + 1.70)], .011, 'steel', 7)
rbox('rag', (.33, cy - .43, DECK + 1.105), (.16, .13, .022), 'rope', .008, 2, (.42, .10, .3))
rbox('throttle', (.30, cy - .47, DECK + .86), (.09, .14, .17), 'seal', .02)
tube('lever', [(.30, cy - .53, DECK + .92), (.30, cy - .60, DECK + 1.08)], .011, 'steel', 8)
def roof_ring(u, k):
    y = cy - .62 + 2.05 * u; wide = 1.22 * (1 - .16 * ss(.55, 1, u)) * (.93 + .07 * ss(0, .1, u)); lift = .14 * ss(.5, 1, u) ** 1.5
    z = DECK + 1.83 + lift; h = .075
    ring = []
    for j in range(11):
        x = -1 + 2 * j / 10; ring.append(Vector((x * wide / 2, y, z + h + .035 * (1 - x * x) - .03 * abs(x) ** 8)))
    for j in range(11):
        x = 1 - 2 * j / 10; ring.append(Vector((x * (wide / 2 - .012), y, z + .008 * abs(x) ** 8)))
    if k:
        c = sum(ring, Vector()) / len(ring); ring = [c + (p - c) * .93 + Vector((0, k * .022, 0)) for p in ring]
    return ring
us = [i / 18 for i in range(19)]
loft('roof', [roof_ring(0, -1)] + [roof_ring(u, 0) for u in us] + [roof_ring(1, 1)], 'console', True, True, 50)
for s in (-1, 1): tube('strut', [(s * .36, cy + .43, DECK + 1.20), (s * .38, cy + .86, DECK + 1.86)], .017, 'steel', 8)
rz = DECK + 1.93
loft('drum', [[Vector((-.20 + math.cos(a) * r, cy - .26 + math.sin(a) * r, rz + h)) for a in [q * math.tau / 24 for q in range(24)]] for r, h in ((.19, -.02), (.19, .03), (.165, .04), (.165, .60), (.158, .64), (.120, .675), (.03, .69))], 'console')
loft('beacon', [[Vector((.30 + math.cos(a) * r, cy - .32 + math.sin(a) * r, rz + h)) for a in [q * math.tau / 14 for q in range(14)]] for r, h in ((.05, -.02), (.05, .30), (.062, .30), (.062, .33), (.055, .43), (.03, .46))], ['beacon'])
tube('whip', [(.44, cy - .45, rz - .03), (.45, cy - .47, rz + 1.1), (.47, cy - .50, rz + 2.4)], .009, 'console', 6)
bar = DECK + 2.12
tube('lampbar', [(-.50, cy + 1.02, bar - .12), (-.50, cy + 1.02, bar + .05), (.50, cy + 1.02, bar + .05), (.50, cy + 1.02, bar - .12)], .014, 'steel', 8)
for s in (-1, 1): loft('lamp', [[Vector((s * .32 + math.cos(a) * r, cy + 1.02 + y, bar + .06 + math.sin(a) * r)) for a in [q * math.tau / 16 for q in range(16)]] for r, y in ((.03, -.11), (.07, -.05), (.082, .02), (.074, .03), (.068, .015))], 'console')

# ---- The outboard, tilted out of the water on its bracket.
M = Matrix.Translation((0, -L / 2 + .02, sh0 + .13)) @ Euler((.98, 0, 0)).to_matrix().to_4x4()
def motor(name, rows, m, n=26, e=3.0, smooth=50): return loft(name, [[M @ p for p in oval(0, yy, z, ww, dd, n, e)] for z, ww, dd, yy in rows], m, True, True, smooth)
motor('cowl', [(.10, .36, .60, -.26), (.13, .41, .69, -.27), (.24, .43, .74, -.28), (.40, .43, .75, -.28), (.56, .41, .71, -.265), (.68, .365, .62, -.24), (.76, .28, .47, -.21), (.80, .15, .25, -.185)], 'motor')
motor('seam', [(.075, .385, .64, -.265), (.080, .395, .65, -.265), (.100, .395, .65, -.265), (.105, .385, .64, -.265)], 'seal')
motor('pan', [(-.16, .20, .34, -.22), (-.08, .30, .50, -.245), (.0, .36, .59, -.26), (.078, .375, .62, -.262)], 'motor')
motor('mid', [(-.72, .10, .30, -.22), (-.60, .12, .33, -.22), (-.30, .16, .33, -.22), (-.14, .20, .35, -.22)], 'motor', 20, 2.6)
motor('plate', [(-.735, .27, .60, -.30), (-.728, .29, .63, -.30), (-.716, .29, .63, -.30), (-.710, .27, .60, -.30)], 'motor', 20, 2.4)
motor('leg', [(-1.02, .035, .17, -.20), (-.98, .055, .24, -.20), (-.86, .075, .28, -.21), (-.73, .095, .30, -.22)], 'motor', 18, 2.2)
motor('skeg', [(-1.24, .012, .09, -.24), (-1.10, .020, .20, -.20), (-1.0, .03, .22, -.20)], 'motor', 12, 2.2)
loft('gearcase', [[M @ Vector((math.cos(a) * r, y, -1.0 + math.sin(a) * r)) for a in [q * math.tau / 18 for q in range(18)]] for r, y in ((.008, .06), (.035, .03), (.058, -.06), (.062, -.22), (.055, -.36), (.045, -.40))], 'motor')
for q in range(3):
    a0 = q * math.tau / 3; rows = []
    for i in range(6):
        u = i / 5; r = .045 + .125 * u; wide = .085 * math.sin(math.pi * (.22 + .66 * u)) + .01; tw = .95 - .45 * u; ring = []
        for c, th in ((-1, 0), (-.3, .006), (1, 0), (-.3, -.006)):
            ring.append(M @ Vector((math.cos(a0) * r - math.sin(a0) * c * wide * math.cos(tw), -.46 + c * wide * math.sin(tw) + th, -1.0 + math.sin(a0) * r + math.cos(a0) * c * wide * math.cos(tw))))
        rows.append(ring)
    loft('blade', rows, 'steel')
loft('prophub', [[M @ Vector((math.cos(a) * r, y, -1.0 + math.sin(a) * r)) for a in [q * math.tau / 14 for q in range(14)]] for r, y in ((.045, -.40), (.048, -.42), (.045, -.52), (.02, -.55))], 'steel')
for s in (-1, 1): rbox('clamp', (s * .13, -L / 2 - .01, sh0 - .03), (.05, .20, .34), 'motor', .014)
rbox('clamp_bar', (0, -L / 2 - .09, sh0 + .03), (.34, .08, .12), 'motor', .02)
tube('cable', [(.10, -L / 2 + .10, sh0 + .22), (.22, -L / 2 + .42, sh0 + .10), (.30, -L / 2 + .74, DECK + .20), (.36, -L / 2 + 1.05, DECK + .05)], .022, 'seal', 8)

# ---- The gunwale's string of floats, rails, bitts, ropes, anchor.
def ellipsoid(name, at, r, long, rot, m, seg=11, ring=7):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ rot @ Matrix.Diagonal((r, r, long, 1)), verts=bm.verts)
    return add(name, bm, m, 80)
for s in (-1, 1):
    y = -L / 2 + .06; cord = []
    while y < 2.75:
        t = (y + L / 2) / L; sag = .012 * math.sin(y * 9.1 + s) + rng.uniform(-.012, .012); step = rng.uniform(.198, .222); fat = rng.choice((.92, .97, 1, 1, 1.04, 1.12)); swing = rng.gauss(0, .10); sag -= abs(rng.gauss(0, .012))
        p = Vector((s * (half(t) + .128), y, sheer(t) - .085 + sag)); q = Vector((s * (half(t + step / L) + .128), y + step, sheer(t + step / L) - .085))
        if rng.random() > .05: ellipsoid('float', p, .076 * fat, .100 * rng.uniform(.93, 1.02), (q - p).to_track_quat('Z', 'Y').to_matrix().to_4x4() @ Euler((swing, rng.gauss(0, .08), 0)).to_matrix().to_4x4(), 'float')
        cord.append(p); y += step + (rng.uniform(.03, .16) if rng.random() < .10 else 0)
    cord.append(cord[-1] + Vector((-s * .10, .22, .10))); tube('float_cord', cord, .010, 'rope', 5)
    for x in (.98, .76, .54): ellipsoid('float', (s * x, -L / 2 - .115, sh0 - .085 + rng.uniform(-.01, .01)), .076, .100, Euler((0, math.pi / 2, 0)).to_matrix().to_4x4(), 'float')
    ts = [.015 + .40 * i / 16 for i in range(17)]
    rail = [Vector((s * (half(t) - .02), along(t, sheer(t)), sheer(t) + .30)) for t in ts]
    rail.append(Vector((s * (half(.44) - .02), along(.44, .8), sheer(.44) + .02)))
    corner = [Vector((s * .52, -L / 2 + .05, sh0 + .02)), Vector((s * .52, -L / 2 + .05, sh0 + .27)), Vector((s * .56, -L / 2 + .05, sh0 + .30))]
    tube('rail', corner + rail, .0175, 'steel', 8)
    for i in (0, 4, 8, 12): tube('post', [rail[i] - Vector((0, 0, .29)), rail[i]], .015, 'steel', 7)
    for t in (.30, .66):
        c = Vector((s * (half(t) - .02), along(t, .8), sheer(t) + .008))
        tube('cleat', [c + Vector((0, -.13, .055)), c + Vector((0, -.05, .042)), c + Vector((0, .05, .042)), c + Vector((0, .13, .055))], .014, 'steel', 8)
        for q in (-.045, .045): tube('cleat_foot', [c + Vector((0, q, 0)), c + Vector((0, q, .042))], .013, 'steel', 7)
tb = .925; zb = sheer(tb) - .115; yb = along(tb, zb)
rbox('bitt', (0, yb - .22, zb + .13), (.10, .10, .30), 'cap', .014); tube('bitt_pin', [(-.16, yb - .22, zb + .20), (.16, yb - .22, zb + .20)], .016, 'steel', 8)
ztip = sheer(.985); ytip = along(.985, ztip)
for s in (-1, 1): rbox('fairlead', (s * .085, ytip - .02, ztip + .05), (.018, .26, .12), 'steel', .006)
tube('roller', [(-.08, ytip + .06, ztip + .06), (.08, ytip + .06, ztip + .06)], .034, 'seal', 12)
def coil(at, r, turns, m, thick=.013):
    k = int(turns * 16); pts = []
    for i in range(k + 1):
        a = i * math.tau / 16; u = i / k; rr = r * (1 - .18 * math.sin(a * .37 + 1) - .22 * abs(math.sin(u * 7)))
        pts.append(Vector(at) + Vector((math.cos(a) * rr, math.sin(a) * rr * (.86 + .1 * math.sin(a * .21)), thick + .055 * u * abs(math.sin(a * .5 + 1)) + .035 * u)))
    pts += [Vector(at) + Vector((r * 1.25, r * .3, thick)), Vector(at) + Vector((r * 1.9, -r * .2, thick))]
    tube('coil', pts, thick, m, 5)
coil((.12, yf + 1.10, sheer(.83) - .115), .19, 5, 'rope'); coil((-.62, -3.12, DECK), .20, 6, 'rope', .012); coil((.66, -.95, DECK), .16, 4, 'rope', .010)
base = Vector((-.38, yf + .36, sheer(.745) - .09))
tube('shank', [base + Vector((0, 0, .03)), base + Vector((.06, .62, .05))], .014, 'steel', 7)
for q in range(4):
    a = q * math.pi / 2 + .5; dv = Vector((math.cos(a), 0, math.sin(a)))
    tube('fluke', [base + Vector((0, 0, .06)), base + dv * .10 + Vector((0, .02, .08)), base + dv * .17 + Vector((0, .13, .09)), base + dv * .18 + Vector((0, .20, .09))], .010, 'steel', 6)

# ---- One mesh, unwrapped, with its shelter and its worn edges baked.
bpy.ops.object.select_all(action='SELECT'); bpy.context.view_layer.objects.active = bpy.data.objects['hull']
bpy.ops.object.convert(target='MESH'); bpy.ops.object.join(); boat = bpy.context.object; boat.name = 'harbour_skiff'
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.0015, area_weight=.4)
bpy.ops.object.mode_set(mode='OBJECT')
tris = sum(len(p.vertices) - 2 for p in boat.data.polygons)
img = bpy.data.images.new('wear', 2048, 2048, alpha=False, float_buffer=False); img.colorspace_settings.name = 'Non-Color'
for m in boat.data.materials:
    m.use_nodes = True; T = m.node_tree; T.nodes.clear(); nn = T.nodes.new; ln = T.links.new
    ao = nn('ShaderNodeAmbientOcclusion'); ao.samples = 12; ao.inputs['Distance'].default_value = .55
    bev = nn('ShaderNodeBevel'); bev.samples = 8; bev.inputs['Radius'].default_value = .014
    geo = nn('ShaderNodeNewGeometry'); dot = nn('ShaderNodeVectorMath'); dot.operation = 'DOT_PRODUCT'
    ln(bev.outputs['Normal'], dot.inputs[0]); ln(geo.outputs['Normal'], dot.inputs[1])
    mr = nn('ShaderNodeMapRange'); mr.inputs['From Min'].default_value = .995; mr.inputs['From Max'].default_value = .82; ln(dot.outputs['Value'], mr.inputs['Value'])
    com = nn('ShaderNodeCombineColor'); ln(ao.outputs['AO'], com.inputs[0]); ln(mr.outputs['Result'], com.inputs[1])
    em = nn('ShaderNodeEmission'); ln(com.outputs[0], em.inputs['Color']); o = nn('ShaderNodeOutputMaterial'); ln(em.outputs[0], o.inputs[0])
    tx = nn('ShaderNodeTexImage'); tx.image = img; T.nodes.active = tx
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24; sc.view_settings.view_transform = 'Standard'
sc.render.bake.margin = 6
bpy.ops.object.bake(type='EMIT'); img.filepath_raw = WEAR; img.file_format = 'PNG'; img.save()
print('SKIFF tris', tris, 'materials', [m.name for m in boat.data.materials], 'size', [round(v, 2) for v in boat.dimensions])
for m in boat.data.materials: m.node_tree.nodes.clear()
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_apply=True, export_yup=True, export_tangents=False)
if len(args) > 2:
    cols = {'hull': (.62, .62, .59), 'cap': (.30, .09, .06), 'inside': (.05, .25, .55), 'console': (.62, .63, .60), 'seal': (.02, .02, .02), 'glass': (.02, .03, .04), 'steel': (.4, .4, .4), 'motor': (.32, .36, .42), 'float': (.62, .33, .03), 'rope': (.45, .42, .33), 'beacon': (.6, .03, .02)}
    for m in boat.data.materials:
        T = m.node_tree; p = T.nodes.new('ShaderNodeBsdfPrincipled'); o = T.nodes.new('ShaderNodeOutputMaterial'); T.links.new(p.outputs[0], o.inputs[0])
        t = T.nodes.new('ShaderNodeTexImage'); t.image = img; sp = T.nodes.new('ShaderNodeSeparateColor'); T.links.new(t.outputs[0], sp.inputs[0])
        mx = T.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*[c * .25 for c in cols[m.name]], 1); mx.inputs[7].default_value = (*cols[m.name], 1); T.links.new(sp.outputs[0], mx.inputs[0]); T.links.new(mx.outputs[2], p.inputs['Base Color']); p.inputs['Roughness'].default_value = .45
    wd = bpy.data.worlds.new('w'); sc.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.55, .65, .8, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3; sun.rotation_euler = (.7, .3, .6); bpy.context.collection.objects.link(sun)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); bpy.context.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 38
    sc.cycles.samples = 24; sc.render.resolution_x, sc.render.resolution_y = 960, 620
    for i, (p, a) in enumerate((((7.2, -7.6, 3.6), (0, -.3, .6)), ((-6.8, 7.6, 2.4), (0, .2, .7)), ((2.4, -4.9, 2.7), (-.1, -1.2, .9)))):
        cam.location = p; cam.rotation_euler = (Vector(a) - Vector(p)).to_track_quat('-Z', 'Y').to_euler(); sc.render.filepath = args[2].replace('.png', '_%d.png' % i); bpy.ops.render.render(write_still=True)
print('SKIFF_OK')
