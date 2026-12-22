"""The keeper's log cabin at 산빛 저수지, built the way one is built.

    blender -b --python make_lodge.py -- <fishing_3d>

lodge.glb  metres, origin on the yard under the middle of the floor. Game X is
Blender X, game Z is Blender -Y. The outer wall faces stand at x +-3.5 and
z +-3.0, as the map's collision does; the door's face is x = -3.5.

Round logs laid in courses with saddle-notched corners, a log gable that stops
under the roof, split shakes one by one over boards and rafters, bevelled
window casings with sashes, curtains and a dark room behind, a stove pipe, and
split firewood against the wall. The vertex colour holds each piece's own tint
and the shade in the joints. Materials are named for Reservoir.gd to dress.
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector, noise

ROOT = sys.argv[sys.argv.index('--') + 1]
OUT = os.path.join(ROOT, 'assets/photoreal/lodge')
R = random.Random(20261222)

LOG, COURSE = .134, .236          # radius, height of a course
FLOOR, PLATE = .10, 2.72          # above the yard (y .57)
WX, WZ = 3.5 - LOG, 3.0 - LOG     # wall centre lines
PITCH = math.radians(28.5)
EAVE, RAKE = 4.15, 3.78           # roof half width in plan, half length
EAVE_Y = 2.60                     # underside of the roof boards at the eave
RIDGE = EAVE_Y + EAVE * math.tan(PITCH)
WINDOWS = [(-1.62, 1.62, 1.20, 1.02), (1.62, 1.62, 1.20, 1.02)]   # along x, middle height, width, height
DOOR = (0.0, 1.02, 2.22)          # along z, half width, height above the yard
parts = []


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Piece:
    """One mesh being filled: positions in game axes, UV in metres, a tint."""
    def __init__(self, material):
        self.bm = bmesh.new(); self.uv = self.bm.loops.layers.uv.new('UVMap')
        self.col = self.bm.loops.layers.float_color.new('Color'); self.material = material
        self.core = None      # a point inside the solid being built: its faces look away from it

    def v(self, x, y, z): return self.bm.verts.new((x, -z, y))

    def face(self, verts, uvs, cols, smooth=True):
        try: f = self.bm.faces.new(verts)
        except ValueError: return
        f.smooth = smooth
        for l, u, c in zip(f.loops, uvs, cols):
            l[self.uv].uv = u[::-1] if self.material == 'paint' else u   # that scan's grain runs along U
            l[self.col] = (*c, 1.0) if len(c) == 3 else c
        if self.core is not None:
            f.normal_update(); x, y, z = self.core
            if f.normal.dot(f.calc_center_median() - Vector((x, -z, y))) < 0: f.normal_flip()

    def done(self, name):
        me = bpy.data.meshes.new(name); self.bm.to_mesh(me); self.bm.free()
        me.materials.append(mat(self.material))
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); parts.append(o)
        return o


def shade(c, k): return tuple(max(0.0, min(1.0, a * k)) for a in c)


def tint(spread=.16, warm=.05):
    k = 1.0 - R.random() * spread; w = R.uniform(-warm, warm)
    return (k * (1 + w), k, k * (1 - w))


def log(p, along, cut, a, b, at, radius=LOG, sides=14, taper=0.0, own=None, joint=1.0, low=0.0):
    """A peeled log from a to b along +x ('x') or +z ('z') at (cross, y)."""
    cross, y = at; own = own or tint(.30, .06)
    n = max(2, int((b - a) / .45)); u0, v0 = R.random() * 4, R.random() * 4
    seed = Vector((R.random() * 99, R.random() * 99, 0)); rows = []
    for i in range(n + 1):
        t = a + (b - a) * i / n
        bow = noise.noise(seed + Vector((t * .45, 0, 0))) * .014; lift = noise.noise(seed + Vector((0, t * .5, 3))) * .010
        row = []
        for k in range(sides):
            w = k * math.tau / sides
            r = radius * (1 + taper * (i / n - .5)) * (1 + .045 * noise.noise(seed + Vector((t * 1.3, math.cos(w) * 1.1, math.sin(w) * 1.1))))
            c, h = cross + bow + math.cos(w) * r, y + lift + math.sin(w) * r
            row.append((p.v(t, h, c) if along == 'x' else p.v(c, h, t), w, r))
        rows.append((t, row))
    def colour(w, t):
        s = abs(math.sin(w)); k = 1 - joint * .55 * max(0.0, (s - .55) / .45) ** 1.4
        damp = max(0.0, 1 - (y - low) / .55) * .22 if low is not None else 0
        return shade(own, 1.08 * k * (1 - damp) * (.94 + .12 * noise.noise(seed + Vector((t * .8, w, 7)))))
    for (t0, r0), (t1, r1) in zip(rows, rows[1:]):
        p.core = ((t0 + t1) / 2, y, cross) if along == 'x' else (cross, y, (t0 + t1) / 2)
        for k in range(sides):
            j = (k + 1) % sides; w0 = k * math.tau / sides; w1 = (k + 1) * math.tau / sides
            q = [r0[k][0], r0[j][0], r1[j][0], r1[k][0]]
            uv = [(w0 * radius + u0, t0 + v0), (w1 * radius + u0, t0 + v0), (w1 * radius + u0, t1 + v0), (w0 * radius + u0, t1 + v0)]
            p.face(q, uv, [colour(w0, t0), colour(w1, t0), colour(w1, t1), colour(w0, t1)])
    # Sawn ends: growth rings darkening to the weathered rim, and a drying check.
    cut.core = ((a + b) / 2, y, cross) if along == 'x' else (cross, y, (a + b) / 2)
    for (t, row), sign in ((rows[0], -1), (rows[-1], 1)):
        rings = [.0, .30, .52, .70, .86, 1.0]; crack = R.random() * math.tau; prev = None
        hub = cut.v(t, y, cross) if along == 'x' else cut.v(cross, y, t)
        for ri, f in enumerate(rings[1:], 1):
            ring = []
            for k in range(sides):
                w = k * math.tau / sides; r = row[k][2] * f
                off = -.004 * sign if f == 1.0 else 0
                ring.append((cut.v(t + off, y + math.sin(w) * r, cross + math.cos(w) * r) if along == 'x' else cut.v(cross + math.cos(w) * r, y + math.sin(w) * r, t + off), w, r))
            def ringed(w, f=f, ri=ri):
                split = max(0.0, 1 - abs((w - crack + math.pi) % math.tau - math.pi) / .16) * .5 * f
                return shade(own, (1.12 if ri % 2 else .90) * (1 - .34 * f ** 4) * (1 - split))
            for k in range(sides):
                j = (k + 1) % sides
                uv = lambda e: (e[2] * math.cos(e[1]) + u0, e[2] * math.sin(e[1]) + v0)
                if prev is None: cut.face([hub, ring[k][0], ring[j][0]], [(u0, v0), uv(ring[k]), uv(ring[j])], [shade(own, .8), ringed(ring[k][1]), ringed(ring[j][1])], False)
                else: cut.face([prev[k][0], ring[k][0], ring[j][0], prev[j][0]], [uv(prev[k]), uv(ring[k]), uv(ring[j]), uv(prev[j])], [ringed(prev[k][1]), ringed(ring[k][1]), ringed(ring[j][1]), ringed(prev[j][1])], False)
            prev = ring


def board(p, size, at, own=None, grain=0, bevel=.006, turn=None, fade=None):
    """A sawn board: size (x, y, z), worn edges, UV along its grain axis."""
    own = own or tint(); sx, sy, sz = (s / 2 for s in size); b = min(bevel, sx * .8, sy * .8, sz * .8)
    u0, v0 = R.random() * 5, R.random() * 5; at = Vector(at); p.core = tuple(at)
    def put(x, y, z):
        q = Vector((x, y, z))
        if turn is not None: q = turn @ q
        q += at
        return p.v(*q)
    corner = {}
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                corner[x, y, z] = [put(x * sx, y * (sy - b), z * (sz - b)), put(x * (sx - b), y * sy, z * (sz - b)), put(x * (sx - b), y * (sy - b), z * sz)]
    size2 = (sx, sy, sz)
    def quad(keys, axis, k=1.0):
        vs = [corner[c][a] for c, a in keys]; uvs, cols = [], []
        for c, a in keys:
            m = [c[i] * size2[i] for i in range(3)]; cross = [i for i in range(3) if i != grain]
            across = m[cross[0]] if axis != cross[0] else m[cross[1]]
            along = m[grain] if axis != grain else m[cross[1]]
            uvs.append((across + u0, along + v0))
            cols.append(shade(own, k * (fade(at + (turn @ Vector(m) if turn is not None else Vector(m))) if fade else 1.0)))
        p.face(vs, uvs, cols, False)
    for a in range(3):
        o = [i for i in range(3) if i != a]
        for s in (-1, 1):
            loop = []
            for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                c = [0, 0, 0]; c[a] = s; c[o[0]] = i; c[o[1]] = j; loop.append((tuple(c), a))
            quad(loop, a)
        # The worn edge along axis a, between the faces of the other two.
        for i in (-1, 1):
            for j in (-1, 1):
                c0 = [0, 0, 0]; c0[o[0]] = i; c0[o[1]] = j; c1 = c0[:]; c0[a] = -1; c1[a] = 1
                quad([(tuple(c0), o[0]), (tuple(c1), o[0]), (tuple(c1), o[1]), (tuple(c0), o[1])], o[0], 1.12)
    for c, vs in corner.items(): p.face(vs, [(u0, v0)] * 3, [shade(own, 1.1)] * 3, False)


def shake(p, size, at, own, turn):
    """One split shake: top, foot and two sides; nobody sees the rest."""
    sx, sy, sz = (s / 2 for s in size); u0, v0 = R.random() * 5, R.random() * 5; at = Vector(at); p.core = tuple(at); side = 1 if (turn @ Vector((1, 0, 0))).y < 0 else -1
    def at_(x, y, z): return p.v(*(turn @ Vector((x * sx, y * sy, z * sz)) + at))
    skew = R.uniform(-.06, .06)
    top = [at_(-1, 1, -1), at_(1 + skew, 1, -1), at_(1 - skew, 1, 1), at_(-1, 1, 1)]; low = [at_(-1, -1, -1), at_(1 + skew, -1, -1), at_(1 - skew, -1, 1), at_(-1, -1, 1)]
    uv = [(u0, v0), (u0, v0 + size[0]), (u0 + size[2], v0 + size[0]), (u0 + size[2], v0)]
    # Weathered pale at the foot, dark where the next course covers it.
    ends = [.62, 1.06] if side > 0 else [1.06, .62]
    p.face(top, uv, [shade(own, ends[0]), shade(own, ends[1]), shade(own, ends[1]), shade(own, ends[0])], False)
    f = (1, 2) if side > 0 else (3, 0)
    p.face([top[f[0]], top[f[1]], low[f[1]], low[f[0]]], [(u0, v0), (u0 + size[2], v0), (u0 + size[2], v0 + .03), (u0, v0 + .03)], [shade(own, .8)] * 2 + [shade(own, .45)] * 2, False)
    for a, b in ((0, 1), (2, 3)): p.face([top[a], top[b], low[b], low[a]], [(u0, v0), (u0, v0 + size[0]), (u0 + .03, v0 + size[0]), (u0 + .03, v0)], [shade(own, .6)] * 2 + [shade(own, .35)] * 2, False)


def roof_y(x): return EAVE_Y + (EAVE - abs(x)) * math.tan(PITCH)


def walls():
    logs, cut = Piece('log'), Piece('cut')
    out = .27                        # how far the ends run past the corner
    y0 = FLOOR + .02
    for i in range(12):
        y = y0 + LOG * .55 + i * COURSE
        if y > PLATE + .1: break
        # Long walls (along x) at both z, with the windows left out.
        for side in (-1, 1):
            spans = [(-3.5 - out + R.uniform(-.03, .03), 3.5 + out + R.uniform(-.03, .03))]
            for wx, wy, w, h in WINDOWS:
                if abs(y - wy) < h / 2 + LOG * .35:
                    a, b = spans.pop(); spans += [(a, wx - w / 2 - .03), (wx + w / 2 + .03, b)]
            for a, b in spans: log(logs, 'x', cut, a, b, (side * WZ, y), taper=R.uniform(-.08, .08))
        # Cross walls (along z) sit half a course higher, notched over them.
        y += COURSE / 2
        if y > PLATE: continue
        for side in (-1, 1):
            a, b = -3.0 - out + R.uniform(-.03, .03), 3.0 + out + R.uniform(-.03, .03)
            spans = [(a, b)]
            if side < 0 and y < DOOR[2] + LOG * .3: spans = [(a, -DOOR[1] - .02), (DOOR[1] + .02, b)]
            for a, b in spans: log(logs, 'z', cut, a, b, (side * WX, y), taper=R.uniform(-.08, .08))
    # Half logs close the gap over the long walls' first course on the cross walls.
    for side in (-1, 1):
        for a, b in ([(-3.2, -DOOR[1] - .02), (DOOR[1] + .02, 3.2)] if side < 0 else [(-3.2, 3.2)]):
            log(logs, 'z', cut, a, b, (side * WX, y0 + .02), radius=LOG * .92)
    # The gables: shorter and shorter logs, stopping under the roof.
    i = 0
    while True:
        y = y0 + LOG * .55 + (11 + i) * COURSE; half = EAVE - (y + LOG + .03 - EAVE_Y) / math.tan(PITCH)
        if half < .35: break
        for side in (-1, 1): log(logs, 'x', cut, -min(half, 3.72), min(half, 3.72), (side * WZ, y))
        i += 1
    # Purlins and the ridge pole run out past the gables under the boards.
    for x in (0.0, -1.55, 1.55, -3.05, 3.05):
        r = .105 if x else .125
        log(logs, 'z', cut, -RAKE + .09, RAKE - .09, (x, roof_y(x) - r / math.cos(PITCH) - .012), radius=r, joint=.45, low=None)
    logs.done('logs'); cut.done('ends')


def roof():
    wood, shakes = Piece('timber'), Piece('shake')
    length = EAVE / math.cos(PITCH)
    for side in (-1, 1):
        lean = Matrix.Rotation(-side * PITCH, 3, 'Z')
        down = lean @ Vector((side, 0, 0)); up = lean @ Vector((0, 1, 0)); top = Vector((0, RIDGE, 0))
        # Boards underneath, running along the ridge.
        n = 20
        for i in range(n):
            w = length / n
            c = top + down * (w * (i + .5)) + up * .012
            board(wood, (w - .005, .022, RAKE * 2 - .02), c, tint(.35), 2, .002, lean)
        # Rafter tails under the eave.
        for i in range(12):
            z = -RAKE + .28 + i * (RAKE * 2 - .56) / 11
            c = top + down * (length - .42) - up * .075
            board(wood, (.80, .125, .066), c + Vector((0, 0, z)), tint(.3), 0, .006, lean)
        # Shakes, one by one, each course lapping the last by two thirds.
        expose, long = .178, .50
        courses = int((length + .05) / expose) + 1
        for j in range(courses):
            foot = length + .055 - j * expose
            z = -RAKE - .035
            while z < RAKE + .02:
                w = R.uniform(.085, .20); w = min(w, RAKE + .035 - z)
                if w < .03: break
                thick = R.uniform(.013, .024); reach = min(long, foot + .01); kick = R.uniform(-.018, .018)
                # Lies on the two courses below it, its foot raised by them.
                tilt = Matrix.Rotation(-side * (PITCH - math.atan2(.030, expose * 2.2)), 3, 'Z') @ Matrix.Rotation(R.uniform(-.012, .012), 3, 'Y')
                c = top + down * (foot + kick - reach / 2) + up * (.047 + R.uniform(-.002, .004)) + Vector((0, 0, z + w / 2))
                patch = noise.noise(Vector((foot * .5 + side * 9, z * .55, 2))) + .35 * noise.noise(Vector((foot * 2.1, z * 2.3 + side * 5, 8)))
                moss = max(0.0, min(1.0, (patch - .08) * 2.2)) * R.uniform(.4, 1.0) * (.5 + .5 * foot / length)
                own = tint(.42, .05); green = (.52, .66, .30)
                own = tuple(a * (1 - moss) + g * moss * .8 for a, g in zip(own, green))
                shake(shakes, (reach, thick, w - .005), c, own, tilt)
                z += w
        # Barge boards on the gables and a board along the eave.
        for end in (-1, 1):
            c = top + down * (length / 2) - up * .055 + Vector((0, 0, end * (RAKE + .012)))
            board(wood, (length + .02, .165, .030), c, tint(.2), 0, .005, lean)
        c = top + down * (length + .012) - up * .03
        board(wood, (.024, .10, RAKE * 2), c, tint(.2), 2, .004, lean)
        # Two boards cap the ridge.
        n = 5
        for i in range(n):
            w = RAKE * 2 / n
            c = top + down * .085 + up * (.092 + .004 * (i % 2)) + Vector((0, 0, -RAKE + w * (i + .5)))
            board(wood, (.20, .022, w + .05), c, tint(.35), 2, .004, lean)
    wood.done('roof_wood'); shakes.done('shakes')


def windows():
    paint, glass, cloth, room, lamp = Piece('paint'), Piece('glass'), Piece('cloth'), Piece('room'), Piece('lamp')
    for side in (-1, 1):
        face = side * 3.0
        for wx, wy, w, h in WINDOWS:
            def b(size, x, y, z, grain, k=.12): board(paint, size, (wx + x, wy + y, face + side * z), tint(k, .03), grain, .006)
            # Lining, casing, a sill that throws the rain clear and a drip board.
            for s in (-1, 1):
                b((.036, h + .02, .30), s * (w / 2 - .012), 0, -.115, 1); b((.105, h + .10, .034), s * (w / 2 + .045), 0, .045, 1)
            b((w, .036, .30), 0, h / 2 - .012, -.115, 0)
            b((w + .26, .125, .036), 0, h / 2 + .055, .046, 0); b((w + .32, .026, .085), 0, h / 2 + .128, .066, 0)
            b((w + .24, .048, .40), 0, -h / 2 - .012, -.045, 0); b((w + .10, .085, .028), 0, -h / 2 - .078, .040, 0)
            # Two sashes of four panes.
            for s in (-1, 1):
                sw = w / 2 - .035; cx = s * (sw / 2 + .006)
                for e in (-1, 1):
                    b((.046, h - .05, .040), cx + e * (sw / 2 - .023), 0, -.060, 1); b((sw - .09, .050, .040), cx, e * (h / 2 - .052), -.060, 0)
                b((.020, h - .12, .026), cx, 0, -.060, 1); b((sw - .09, .020, .026), cx, .02, -.060, 0)
                q = [glass.v(wx + cx + a * (sw / 2 - .03), wy + c * (h / 2 - .05), face - side * .064) for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                glass.face(q, [(0, 1), (1, 1), (1, 0), (0, 0)], [(1, 1, 1)] * 4, False)
            # Linen curtains: pleats fall from the rod, are gathered in a tie at
            # the side and spill out again below it.
            for s in (-1, 1):
                cols, rows, tie, drop = 72, 40, .60, h + .03
                phase = R.uniform(0, 6); loose = R.uniform(.9, 1.1); grid = []
                for j in range(rows + 1):
                    v = j / rows
                    if v < tie: reach = .115 + (.30 * w * loose - .115) * (1 - (v / tie) ** 2.6)
                    else: reach = .115 + .105 * loose * (1 - math.exp(-(v - tie) / .13))
                    squeeze = math.exp(-((v - tie) / .10) ** 2)
                    row = []
                    for i in range(cols + 1):
                        u = i / cols
                        # Rounded pleats, no two alike, wandering a little as they fall.
                        turn = u * 7.0 + .10 * math.sin(v * 4 + u * 9 + phase) + .16 * math.sin(u * 5 + phase)
                        wave = math.cos(turn * math.tau); wave = math.copysign(abs(wave) ** .8, wave)
                        deep = (.017 + .006 * math.sin(u * 11 + phase)) * (.75 + .5 * v) * (1 - .45 * squeeze)
                        belly = .020 * math.sin(math.pi * min(1, v / tie)) if v < tie else .012 * (v - tie)
                        # Weight hangs the inner edge lower than the outer.
                        sag = .035 * u * u * (math.sin(math.pi * min(1, v / tie)) if v < tie else 0) + .010 * math.sin(turn * math.tau + 1) * v
                        x = s * (w / 2 - .016 - reach * u)
                        z = .155 + wave * deep + belly * u
                        fold = .5 + .5 * -wave
                        row.append((cloth.v(wx + x, wy + h / 2 - .035 - v * drop - sag, face - side * z), u, v, fold, squeeze))
                    grid.append(row)
                for r0, r1 in zip(grid, grid[1:]):
                    for i in range(cols):
                        e = [r0[i], r0[i + 1], r1[i + 1], r1[i]]
                        cloth.face([k[0] for k in e], [(k[1] * .62, k[2] * drop) for k in e],
                                   [shade((1, .97, .90), .46 + .54 * k[3] ** .8 - .14 * k[4]) for k in e])
                # The tie, a band of the same cloth.
                band = []
                for k in range(25):
                    a = k / 24 * math.pi; x = s * (w / 2 - .012 - .125 * (1 - math.cos(a)) / 2)
                    z = .155 - .040 * math.sin(a)
                    y = wy + h / 2 - .035 - tie * drop + .012 * math.cos(a) - .018 * math.sin(a)
                    band.append([cloth.v(wx + x, y + d, face - side * z) for d in (.017, .006, -.006, -.017)])
                for a, b in zip(band, band[1:]):
                    for m in range(3): cloth.face([a[m], b[m], b[m + 1], a[m + 1]], [(0, 0), (.02, 0), (.02, .01), (0, .01)], [(.62, .56, .47)] * 4)
            log(paint, 'x', paint, wx - w / 2, wx + w / 2, (face - side * .155, wy + h / 2 - .028), radius=.010, sides=8, own=(.5, .5, .5), joint=0, low=None)
            paint.core = None
    # What the panes look into: a dim boarded room and a lamp on a shelf.
    x, z, y0, y1 = 3.18, 2.55, FLOOR, 2.62
    box = [((-x, y0, -z), (x, y0, -z), (x, y1, -z), (-x, y1, -z)), ((-x, y0, z), (x, y0, z), (x, y1, z), (-x, y1, z)),
        ((-x, y0, -z), (x, y0, -z), (x, y0, z), (-x, y0, z)), ((-x, y1, -z), (x, y1, -z), (x, y1, z), (-x, y1, z)),
        ((-x, y0, -z), (-x, y0, z), (-x, y1, z), (-x, y1, -z)), ((x, y0, -z), (x, y0, z), (x, y1, z), (x, y1, -z))]
    for q in box[2:]:
        room.face([room.v(*c) for c in q], [(0, 0), (1, 0), (1, 1), (0, 1)], [(.6, .6, .6)] * 4, False)
    # A partition down the middle, so no window looks out of the one behind it.
    room.face([room.v(*c) for c in ((-x, y0, 0), (x, y0, 0), (x, y1, 0), (-x, y1, 0))], [(0, 0), (6, 0), (6, 2.5), (0, 2.5)], [(1, 1, 1)] * 4, False)
    for side in (-1, 1):
        for wx in (-1.35, 1.75):
            for i in range(12):
                a0, a1 = i * math.tau / 12, (i + 1) * math.tau / 12
                pts = [(.075, 0), (.10, -.17)]
                q = [lamp.v(wx + math.cos(a) * r, 1.98 + dy, side * .45 + math.sin(a) * r) for a, (r, dy) in ((a0, pts[0]), (a1, pts[0]), (a1, pts[1]), (a0, pts[1]))]
                lamp.face(q, [(0, 0)] * 4, [(1, 1, 1)] * 4)
    for p, n in ((paint, 'casings'), (glass, 'panes'), (cloth, 'curtains'), (room, 'room'), (lamp, 'lamps')): p.done(n)


def doorway():
    wood, paint = Piece('timber'), Piece('paint')
    for s in (-1, 1):
        board(paint, (.32, DOOR[2] - .02, .085), (-3.39, DOOR[2] / 2 + .05, s * (DOOR[1] - .045)), tint(.1, .02), 1)
        board(paint, (.036, DOOR[2] + .10, .125), (-3.548, DOOR[2] / 2 + .09, s * (DOOR[1] + .035)), tint(.1, .02), 1)
    board(paint, (.32, .085, DOOR[1] * 2), (-3.39, DOOR[2] + .06, 0), tint(.1, .02), 2)
    board(paint, (.040, .15, DOOR[1] * 2 + .34), (-3.55, DOOR[2] + .115, 0), tint(.1, .02), 2)
    board(wood, (.40, .07, DOOR[1] * 2 + .04), (-3.42, .065, 0), tint(.2), 2, .012)
    wood.done('sill'); paint.done('jambs')


def pipe():
    iron = Piece('iron'); x, z, base = 1.9, 1.1, roof_y(1.9) - .1
    def ring(y, r, own, n=24): return [(iron.v(x + math.cos(k * math.tau / n) * r, y, z + math.sin(k * math.tau / n) * r), k / n, y, own) for k in range(n)]
    prof = [(base, .30, .7), (base + .16, .30, .7), (base + .30, .125, .8), (base + .32, .098, .9), (base + 1.0, .098, .9), (base + 1.0, .108, 1), (base + 1.05, .108, 1), (base + 1.05, .098, .9),
        (base + 1.42, .098, .6), (base + 1.42, .085, .25), (base + 1.2, .085, .1)]
    cap = [(base + 1.49, .20, .8), (base + 1.50, .205, .9), (base + 1.60, .02, .8), (base + 1.60, .001, .8)]
    iron.core = (x, base + .8, z)
    for shape in (prof, cap):
        rows = [ring(y, r, (k, k, k)) for y, r, k in shape]
        for a, b in zip(rows, rows[1:]):
            for i in range(24):
                j = (i + 1) % 24; q = [a[i], a[j], b[j], b[i]]
                iron.face([e[0] for e in q], [((i + (o in (1, 2))) / 24 * .62, e[2]) for o, e in enumerate(q)], [e[3] for e in q])
    for k in range(3):
        a = k * math.tau / 3
        board(iron, (.012, .12, .022), (x + math.cos(a) * .10, base + 1.45, z + math.sin(a) * .10), (.7, .7, .7), 1, .001)
    iron.done('pipe')


def firewood():
    """Split rounds stacked between two posts by the door."""
    bark, cut, wood = Piece('bark'), Piece('cut'), Piece('timber')
    z0, z1, x0 = -2.86, -1.42, -3.72
    for z in (z0 - .05, z1 + .05): board(wood, (.07, 1.12, .07), (x0 - .02, .53, z), tint(.2), 1, .008)
    for dx in (-.13, .13): board(wood, (.07, .07, z1 - z0 + .2), (x0 + dx, .05, (z0 + z1) / 2), tint(.3), 2, .01)
    rows = 9; y = .145
    for r in range(rows):
        z = z0 + R.uniform(.0, .05); tall = .108
        while z < z1 - .05:
            w = R.uniform(.10, .165)
            if z + w > z1 + .03: break
            half = R.uniform(.155, .185); x = x0 + R.uniform(-.018, .018); own = tint(.32, .08); u0, v0 = R.random() * 4, R.random() * 4
            # A wedge: one round bark back, two split faces.
            turn = R.choice((0, math.pi)) + R.uniform(-.35, .35); rad = w * .60
            prof = [(math.cos(turn + a) * rad, math.sin(turn + a) * rad * .92, True) for a in [(-1.15 + 2.3 * k / 8) for k in range(9)]] + [(-math.cos(turn) * rad * .52, -math.sin(turn) * rad * .5, False)]
            cz, cy = z + w / 2, y + tall * .42 + R.uniform(-.004, .006)
            bark.core = cut.core = (x, cy + math.sin(turn) * rad * .2, cz + math.cos(turn) * rad * .2)
            for i in range(len(prof)):
                j = (i + 1) % len(prof); a, b = prof[i], prof[j]; p = bark if a[2] and b[2] else cut
                q = [p.v(x + s * half, cy + e[1], cz + e[0]) for s, e in ((-1, a), (1, a), (1, b), (-1, b))]
                l = math.hypot(a[0] - b[0], a[1] - b[1]); k = 1.0
                p.face(q, [(u0 + i * .05, v0), (u0 + i * .05, v0 + half * 2), (u0 + i * .05 + l, v0 + half * 2), (u0 + i * .05 + l, v0)], [shade(own, k)] * 4, p is bark)
            for s in (-1, 1):
                hub = cut.v(x + s * half, cy, cz); ring = [cut.v(x + s * half, cy + e[1], cz + e[0]) for e in prof]
                for i in range(len(prof)):
                    j = (i + 1) % len(prof)
                    cut.face([hub, ring[i], ring[j]], [(u0, v0), (u0 + prof[i][0], v0 + prof[i][1]), (u0 + prof[j][0], v0 + prof[j][1])], [shade(own, 1.25), shade(own, .95), shade(own, .95)], False)
            z += w * .97
        y += tall
    bark.done('billets'); cut.done('splits'); wood.done('rack')


bpy.ops.wm.read_factory_settings(use_empty=True)
walls(); roof(); windows(); doorway(); pipe(); firewood()
# One mesh, one surface per material.
bpy.ops.object.select_all(action='DESELECT')
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
o = bpy.context.view_layer.objects.active; o.name = o.data.name = 'lodge'
o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
os.makedirs(OUT, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'lodge.glb'), export_format='GLB', export_yup=True, export_animations=False,
                          export_skins=False, export_vertex_color='ACTIVE', export_tangents=False)
print('LODGE', len(o.data.polygons), 'faces', sum(len(p.vertices) - 2 for p in o.data.polygons), 'triangles', [m.name for m in o.data.materials],
      'ridge %.2f' % RIDGE, os.path.getsize(os.path.join(OUT, 'lodge.glb')) // 1024, 'KB')
