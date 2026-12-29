"""Far level (<n>_l2) for the ground cover, made from the l0 meshes in the game.

    blender -b --python lod_cover.py -- <fishing_3d/assets/photoreal> [--only shrub,grass] [--dry]

Leaf pieces: a few of l0's own blades/leaves/fronds (their real vertices and
UVs), one per clump, widened until they cover as much as l0. Stones and stumps:
l0 decimated as the other scripts do it. Existing meshes are not touched.
"""
import argparse, json, struct, sys
import bpy
import numpy as np

# file: (leaf texture or None for solid, l2 triangles, most a piece may lengthen)
PIECES = {
    'grass': ('grass_medium_02', 150, 1.0), 'meadow': ('grass_medium_02', 120, 1.0),
    'fern': ('fern_02', 120, 1.0), 'shrub': ('shrub_02', 150, 1.5), 'herb': ('shrub_03', 120, 1.5),
    'rock_moss_set_01': (None, 120, 0), 'rock_moss_set_02': (None, 120, 0),
    'namaqualand_boulder_04': (None, 120, 0), 'namaqualand_boulder_06': (None, 120, 0),
    'stump_a': (None, 150, 0), 'stump_b': (None, 150, 0),
}
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


class GLB:
    def __init__(self, path):
        raw = open(path, 'rb').read()
        assert raw[:4] == b'glTF', path + ': not a GLB (run git lfs pull)'
        n = struct.unpack_from('<I', raw, 12)[0]
        self.doc = json.loads(raw[20:20 + n])
        m = struct.unpack_from('<I', raw, 20 + n)[0]
        self.bin = bytearray(raw[28 + n:28 + n + m])
        self.path = path

    def read(self, i):
        a = self.doc['accessors'][i]; v = self.doc['bufferViews'][a['bufferView']]
        t = np.dtype(CT[a['componentType']]); k = NC[a['type']]
        r = np.ndarray((a['count'], k), t, bytes(self.bin), v.get('byteOffset', 0) + a.get('byteOffset', 0),
                       (v.get('byteStride') or t.itemsize * k, t.itemsize)).copy()
        return r.astype(np.float64) / np.iinfo(t).max if a.get('normalized') else r

    def add(self, arr, kind, index=False):
        arr = np.ascontiguousarray(arr, np.uint32 if index else np.float32)
        while len(self.bin) % 4: self.bin.append(0)
        self.doc['bufferViews'].append({'buffer': 0, 'byteOffset': len(self.bin), 'byteLength': arr.nbytes,
                                        'target': 34963 if index else 34962})
        self.bin += arr.tobytes()
        a = {'bufferView': len(self.doc['bufferViews']) - 1, 'componentType': 5125 if index else 5126,
             'count': arr.size if index else len(arr), 'type': kind}
        if kind == 'VEC3': a['min'], a['max'] = arr.min(0).tolist(), arr.max(0).tolist()
        self.doc['accessors'].append(a)
        return len(self.doc['accessors']) - 1

    def node(self, name):
        return next((n for n in self.doc['nodes'] if n.get('name') == name and 'mesh' in n), None)

    def prims(self, name):
        return self.doc['meshes'][self.node(name)['mesh']]['primitives']

    def arrays(self, p):
        d = {k: self.read(i) for k, i in p['attributes'].items()}
        return d, self.read(p['indices']).reshape(-1, 3).astype(np.int64)

    def primitive(self, data, I, material):
        return {'attributes': {k: self.add(v, 'VEC%d' % v.shape[1]) for k, v in data.items()},
                'indices': self.add(I.reshape(-1), 'SCALAR', True), 'material': material}

    def append(self, name, prims, like):
        self.doc['meshes'].append({'name': name, 'primitives': prims})
        node = {k: v for k, v in self.node(like).items() if k in ('translation', 'rotation', 'scale')}
        node.update(name=name, mesh=len(self.doc['meshes']) - 1)
        self.doc['nodes'].append(node)
        self.doc['scenes'][self.doc.get('scene', 0)]['nodes'].append(len(self.doc['nodes']) - 1)

    def save(self):
        while len(self.bin) % 4: self.bin.append(0)
        self.doc['buffers'][0]['byteLength'] = len(self.bin)
        j = json.dumps(self.doc, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
        with open(self.path, 'wb') as f:
            f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(self.bin)))
            f.write(struct.pack('<I4s', len(j), b'JSON') + j)
            f.write(struct.pack('<I4s', len(self.bin), b'BIN\0') + self.bin)


def components(F, n):
    """Which loose piece every triangle belongs to."""
    lab = np.arange(n)
    while True:
        old = lab.copy(); low = lab[F].min(1)
        for k in range(3): np.minimum.at(lab, F[:, k], low)
        for k in range(3): np.minimum.at(lab, old[F[:, k]], low)
        lab = lab[lab]
        if np.array_equal(lab, old): return np.unique(lab[F[:, 0]], return_inverse=True)[1].ravel()


def picture(path):
    assert open(path, 'rb').read(7) != b'version', path + ': LFS pointer (run git lfs pull)'
    im = bpy.data.images.load(path); w, h = im.size
    px = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[::-1]   # row 0 = v 0 of glTF


def cover(parts, box, res):
    """Covered pixels, seen from four sides and from above, and their mean colour.
    parts: (P, UV, I, texture or None for solid)."""
    count, rgb, seen = [], np.zeros(3), 0
    mid = (box[0] + box[1]) / 2; size = np.linalg.norm(box[1] - box[0]) * 1.5; S = int(res * 1.5)
    for az, el in ((0, 0), (.8, 0), (1.6, 0), (2.4, 0), (.4, .6)):
        r = np.array([np.cos(az), 0, -np.sin(az)]); f = np.array([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)])
        u = np.cross(f, r)
        zb = np.full((S, S), -np.inf); col = np.zeros((S, S, 3))
        for P, U, I, tex in parts:
            X = ((P - mid) @ r / size + .5) * S; Y = ((P - mid) @ u / size + .5) * S; Z = (P - mid) @ f
            for a, b, c in I:
                x0, x1, x2, y0, y1, y2 = X[a], X[b], X[c], Y[a], Y[b], Y[c]
                ar = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
                if abs(ar) < 1e-9: continue
                lx, hx = max(int(min(x0, x1, x2) + .5), 0), min(int(max(x0, x1, x2) + .5), S)
                ly, hy = max(int(min(y0, y1, y2) + .5), 0), min(int(max(y0, y1, y2) + .5), S)
                if lx >= hx or ly >= hy: continue
                gx, gy = np.meshgrid(np.arange(lx, hx) + .5, np.arange(ly, hy) + .5)
                w0 = ((x1 - gx) * (y2 - gy) - (x2 - gx) * (y1 - gy)) / ar
                w1 = ((x2 - gx) * (y0 - gy) - (x0 - gx) * (y2 - gy)) / ar
                w2 = 1 - w0 - w1
                hit = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
                if not hit.any(): continue
                w0, w1, w2 = w0[hit], w1[hit], w2[hit]
                px, py = gx[hit].astype(int), gy[hit].astype(int)
                z = w0 * Z[a] + w1 * Z[b] + w2 * Z[c]
                keep = z > zb[py, px]
                if tex is not None:
                    uv = w0[:, None] * U[a] + w1[:, None] * U[b] + w2[:, None] * U[c]
                    t = tex[(uv[:, 1] * tex.shape[0]).astype(int) % tex.shape[0], (uv[:, 0] * tex.shape[1]).astype(int) % tex.shape[1]]
                    keep &= t[:, 3] >= .4
                    col[py[keep], px[keep]] = t[keep, :3]
                zb[py[keep], px[keep]] = z[keep]
        on = zb > -np.inf; count.append(on.sum()); rgb += col[on].sum(0); seen += on.sum()
    return np.array(count, float), rgb / max(seen, 1)


def decimated(P, U, I, want):
    """Blender's collapse on the position-welded surface, UV seams kept."""
    _, first, w = np.unique(np.round(P, 4), axis=0, return_index=True, return_inverse=True)
    F = w.ravel()[I]; ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2]); F, I = F[ok], I[ok]
    me = bpy.data.meshes.new('d'); me.from_pydata(P[first].tolist(), [], F.tolist())
    me.uv_layers.new(name='UVMap').data.foreach_set('uv', U[I].astype(np.float32).ravel())
    o = bpy.data.objects.new('d', me); bpy.context.collection.objects.link(o)
    m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, want / len(F)); m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.modifier_apply(modifier='d')
    me = o.data; me.update()
    V = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
    N = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('normal', N); N = N.reshape(-1, 3)
    lv = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', lv)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    key, back = np.unique(np.column_stack([lv, np.round(uv, 5)]), axis=0, return_inverse=True)
    at = key[:, 0].astype(int)
    bpy.data.objects.remove(o)
    return V[at], N[at], key[:, 1:], back.ravel().reshape(-1, 3)


def clumps(C, weight, k):
    """Weighted k-means from a farthest-point start: the same answer every run."""
    pick = [int(weight.argmax())]; far = np.linalg.norm(C - C[pick[0]], axis=1)
    for _ in range(k - 1):
        pick.append(int(far.argmax())); far = np.minimum(far, np.linalg.norm(C - C[pick[-1]], axis=1))
    mid = C[pick].copy()
    for _ in range(20):
        lab = np.linalg.norm(C[:, None] - mid[None], axis=2).argmin(1)
        for i in range(k):
            if (lab == i).any(): mid[i] = np.average(C[lab == i], axis=0, weights=weight[lab == i])
    return lab, mid


def leaves(d, I, tex, want, stretch, stems, blade):
    """want triangles out of l0's own pieces, as much cover as l0 has."""
    P = d['POSITION'].astype(float); U = d['TEXCOORD_0'].astype(float)
    # Vertices split only for shading are one; a UV seam stays a cut.
    F = np.unique(np.column_stack([np.round(P, 4), np.round(U, 4)]), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); m = lab.max() + 1
    area = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1) / 2
    W = np.bincount(lab, area, m) + 1e-12
    C = np.column_stack([np.bincount(lab, area * P[I].mean(1)[:, a], m) / W for a in range(3)])
    span, long_axis = np.zeros(m), np.zeros((m, 3))
    for c in range(m):
        v = np.unique(I[lab == c]); q = P[v] - P[v].mean(0)
        long_axis[c] = np.linalg.svd(q, full_matrices=False)[2][0]; span[c] = np.ptp(q @ long_axis[c])
    # A shrub's long stems stay out; a blade or a frond is as long as it is.
    good = span < 2.5 * np.median(span) if stems else span > 0
    count = np.bincount(lab, minlength=m)
    # Each triangle's painted colour, to pick pieces that look like their clump.
    w = np.array([[4, 1, 1], [1, 4, 1], [1, 1, 4], [2, 2, 2]]) / 6
    at = np.einsum('sk,tkc->tsc', w, U[I]); t = tex[(at[..., 1] * tex.shape[0]).astype(int) % tex.shape[0],
                                                   (at[..., 0] * tex.shape[1]).astype(int) % tex.shape[1]]
    on = (t[..., 3] >= .4) * area[:, None]
    paint = np.column_stack([np.bincount(lab, (on * t[..., a]).sum(1), m) for a in range(3)])
    ink = np.bincount(lab, on.sum(1), m); paint /= ink[:, None] + 1e-12
    good &= ink > 0
    if blade:       # A blade is taken whole: simplified, its paint would slide.
        good &= (count >= 2) & (count <= 6)
        each = int(np.median(count[good]))
    else:
        each = int(np.clip(want // max(good.sum(), 1), 2, 6))      # triangles a piece
    k = int(min(want // each, good.sum()))
    while True:
        which, mid = clumps(C, W, k)
        chosen = []
        for i in range(k):
            mine = np.flatnonzero((which == i) & good)
            if not len(mine):
                mine = np.flatnonzero(good); mine = mine[[np.linalg.norm(C[mine] - mid[i], axis=1).argmin()]]
            of = which == i if (which == i).any() else good
            aim = (paint[of] * ink[of, None]).sum(0) / (ink[of].sum() + 1e-12)
            big = mine[W[mine] >= np.median(W[mine])]
            c = big[np.linalg.norm(paint[big] - aim, axis=1).argmin()]
            v, T = np.unique(I[lab == c], return_inverse=True); T = T.reshape(-1, 3)
            Q, Uq = P[v], U[v]
            if len(T) > each and not blade:
                Q, _, Uq, T = decimated(Q, Uq, T, each)
            if not len(T): continue
            whole = np.unique(I[which[lab] == i]) if (which == i).any() else v
            chosen.append((Q.astype(float), Uq.astype(float), T, mid[i], long_axis[c], whole))
        total = sum(len(c[2]) for c in chosen)
        if total <= 1.1 * want: break
        k = max(int(k * want / total), 1)       # pieces would not go that low
    at = np.cumsum([0] + [len(c[0]) for c in chosen])
    J = np.concatenate([c[2] + n for c, n in zip(chosen, at)]); Uf = np.concatenate([c[1] for c in chosen])
    lo, hi = P.min(0), P.max(0); centre = (lo + hi) / 2; box = np.array([lo, hi])

    def build(wide, spread):
        out = []
        for Q, _, _, to, axis, _ in chosen:
            q = Q - Q.mean(0); along = np.outer(q @ axis, axis)
            out.append(centre + (to - centre) * spread + along * min(wide, stretch) + (q - along) * wide)
        V = np.concatenate(out); V[:, 1] = np.maximum(V[:, 1], lo[1])
        return V
    ref = cover([(P, U, I, tex)], box, 160)
    spread = np.ones(3)
    for _ in range(3):
        a, b = .5, 12.0
        for _ in range(10):
            s = (a + b) / 2
            got = cover([(build(s, spread), Uf, J, tex)], box, 160)[0].sum()
            a, b = (s, b) if got < ref[0].sum() else (a, s)
        spread *= np.clip((hi - lo) / (np.ptp(build(s, spread), axis=0) + 1e-9), .75, 1.2)
    V = build(s, spread)
    data = {'POSITION': V}
    for key in ('NORMAL', 'COLOR_0'):
        if key not in d: continue
        v = np.array([d[key][c[5]].astype(float).mean(0) for c in chosen])
        if key == 'NORMAL': v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-9
        data[key] = np.repeat(v, np.diff(at), axis=0)
    data['TEXCOORD_0'] = Uf
    return data, J, 'width x%.1f' % s


def solid(d, I, want):
    P = d['POSITION'].astype(float)
    V, N, U, J = decimated(P, d['TEXCOORD_0'].astype(float), I, want)
    near = np.array([((P - v) ** 2).sum(1).argmin() for v in V])
    data = {k: v[near].astype(float) for k, v in d.items()}
    data.update(POSITION=V, NORMAL=N, TEXCOORD_0=U)
    return data, J, ''


def piece(root, name):
    g = GLB('%s/understory/%s.glb' % (root, name)); scan, want, stretch = PIECES[name]
    tex = picture('%s/understory/%s_color.webp' % (root, scan)) if scan else None
    n, added = 0, False
    while g.node('%d_l0' % n):
        if g.node('%d_l2' % n): print('LOD %s already has l2' % name); return False
        prim = g.prims('%d_l0' % n)[0]; d, I = g.arrays(prim)
        data, J, note = leaves(d, I, tex, want, stretch, name in ('shrub', 'herb'), name in ('grass', 'meadow')) if scan else solid(d, I, want)
        P = d['POSITION'].astype(float); box = np.array([P.min(0), P.max(0)])
        ref = cover([(P, d['TEXCOORD_0'], I, tex)], box, 160)
        got = cover([(data['POSITION'], data['TEXCOORD_0'], J, tex)], box, 160)
        d1, I1 = g.arrays(g.prims('%d_l1' % n)[0])
        one = cover([(d1['POSITION'], d1['TEXCOORD_0'], I1, tex)], box, 160)
        keep = len(J) < .8 * len(I1)
        print('LOD %s %d:%s tris l0 %d l1 %d l2 %d | cover of l0: l1 %.2f l2 %.2f (worst view %.2f) | rgb l0 %s l2 %s | %s' % (
            name, n, '' if keep else ' SKIPPED (no lighter than l1)', len(I), len(I1), len(J), one[0].sum() / ref[0].sum(), got[0].sum() / ref[0].sum(),
            (got[0] / ref[0]).min(), (ref[1] * 255).astype(int), (got[1] * 255).astype(int), note), flush=True)
        if keep: g.append('%d_l2' % n, [g.primitive(data, J, prim['material'])], '%d_l0' % n); added = True
        n += 1
    assert n, name + ': no 0_l0'
    return added and g


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('root'); ap.add_argument('--only', default=','.join(PIECES)); ap.add_argument('--dry', action='store_true')
    A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in A.only.split(','):
        g = piece(A.root, name)
        if g and not A.dry: g.save()
