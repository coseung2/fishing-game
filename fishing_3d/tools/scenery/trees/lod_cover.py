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
        out = {'attributes': {k: self.add(v, 'VEC%d' % v.shape[1]) for k, v in data.items()},
               'indices': self.add(I.reshape(-1), 'SCALAR', True)}
        return out if material is None else {**out, 'material': material}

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


# A piece may stray this far (0-255) from its clump's mean colour, and be this much
# redder than the whole plant; FLOOR is the least cover any one view may keep.
OFF, RED, FLOOR = 28, 8, .86


def painted(U, I, tex):
    """Per triangle: colour summed over its opaque sample points, and their number."""
    w = np.array([(i, j, 4 - i - j) for i in range(5) for j in range(5 - i)]); w = (w + .2) / 4.6
    uv = np.einsum('sk,tkc->tsc', w, U[I])
    t = tex[(uv[..., 1] * tex.shape[0]).astype(int) % tex.shape[0], (uv[..., 0] * tex.shape[1]).astype(int) % tex.shape[1]]
    on = t[..., 3] >= .4
    return (t[..., :3] * on[..., None]).sum(1), on.sum(1)


def doubled_area(P, I):
    return np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1)


def leaves(d, I, tex, want, stretch, stems, blade):
    """want triangles out of l0's own pieces, as much cover as l0 has."""
    P = d['POSITION'].astype(float); U = d['TEXCOORD_0'].astype(float)
    # Vertices split only for shading are one; a UV seam stays a cut.
    F = np.unique(np.column_stack([np.round(P, 4), np.round(U, 4)]), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); m = lab.max() + 1
    area = doubled_area(P, I) / 2
    W = np.bincount(lab, area, m) + 1e-12
    C = np.column_stack([np.bincount(lab, area * P[I].mean(1)[:, a], m) / W for a in range(3)])
    span, long_axis = np.zeros(m), np.zeros((m, 3))
    for c in range(m):
        v = np.unique(I[lab == c]); q = P[v] - P[v].mean(0)
        long_axis[c] = np.linalg.svd(q, full_matrices=False)[2][0]; span[c] = np.ptp(q @ long_axis[c])
    # A shrub's long stems stay out; a blade or a frond is as long as it is.
    good = span < 2.5 * np.median(span) if stems else span > 0
    count = np.bincount(lab, minlength=m)
    rgb, n = painted(U, I, tex)
    total_rgb = np.column_stack([np.bincount(lab, area * rgb[:, a], m) for a in range(3)])
    ink = np.bincount(lab, area * n, m); paint = total_rgb / (ink[:, None] + 1e-12)
    plant = total_rgb.sum(0) / (ink.sum() + 1e-12)
    good &= ink > 0
    if blade:       # A blade is taken whole: simplified, its paint would slide.
        good &= (count >= 2) & (count <= 6)
        base_each = int(np.median(count[good]))
    lo, hi = P.min(0), P.max(0); centre = (lo + hi) / 2; box = np.array([lo, hi])
    ref = cover([(P, U, I, tex)], box, 160)

    def drawn(c, each, aim, slack):
        """Piece c as it would be drawn, if its paint still belongs to the clump."""
        v, T = np.unique(I[lab == c], return_inverse=True); T = T.reshape(-1, 3)
        forms = []
        if blade or len(T) <= each:
            forms.append((P[v], U[v], T))
        else:
            Q, _, Uq, J = decimated(P[v], U[v], T, each)
            forms.append((Q.astype(float), Uq.astype(float), J))
            if len(T) <= 8: forms.append((P[v], U[v], T))       # whole: paint cannot slide
        for Q, Uq, J in forms:
            if not len(J): continue
            col, k = painted(Uq, J, tex); a = doubled_area(Q, J)
            if not (a * k).sum(): continue
            col = (col * a[:, None]).sum(0) / (a * k).sum()
            off = np.linalg.norm(col - aim) * 255
            red = ((col[0] - col[1]) - (plant[0] - plant[1])) * 255
            if off <= OFF * slack and red <= RED * slack: return Q, Uq, J, off, red

    def pick(tris, slack):
        each = base_each if blade else int(np.clip(tris // max(good.sum(), 1), 2, 6))
        k = int(min(tris // each, good.sum()))
        while True:
            which, mid = clumps(C, W, k)
            chosen, skipped, shown = [], 0, np.zeros(4)
            for i in range(k):
                mine = np.flatnonzero((which == i) & good)
                of = which == i if (which == i).any() else good
                aim = total_rgb[of].sum(0) / (ink[of].sum() + 1e-12)
                big = mine[W[mine] >= np.median(W[mine])] if len(mine) else mine
                near = np.flatnonzero(good); near = near[np.argsort(np.linalg.norm(C[near] - mid[i], axis=1))][:12]
                order = []
                for some in (big, np.setdiff1d(mine, big)):
                    order += list(some[np.argsort(np.linalg.norm(paint[some] - aim, axis=1))])[:20]
                for c in order + list(near):
                    got = drawn(c, each, aim, slack)
                    if got: break
                else:
                    skipped += 1; continue          # nothing of the right colour: widen nothing
                Q, Uq, J, off, red = got
                axis = long_axis[c]
                if blade:   # Face blades every way round, or one view sees them all edge on.
                    face = np.cross(Q[J[:, 1]] - Q[J[:, 0]], Q[J[:, 2]] - Q[J[:, 0]])
                    face = (face * np.sign(face @ face[0] + 1e-12)[:, None]).sum(0)
                    # Turn it to the side that the four level views have least of.
                    tries = np.arange(12) * np.pi / 12
                    gain = shown + doubled_area(Q, J).sum() * np.abs(np.sin(np.add.outer(tries, [0, .8, 1.6, 2.4])))
                    best = max(range(12), key=lambda t: (gain[t].min(), gain[t].sum()))
                    shown = gain[best]
                    turn = (tries[best] - np.arctan2(face[2], face[0]) + np.pi / 2) % np.pi - np.pi / 2
                    R = np.array([[np.cos(turn), 0, -np.sin(turn)], [0, 1, 0], [np.sin(turn), 0, np.cos(turn)]])
                    Q = (Q - Q.mean(0)) @ R.T + Q.mean(0); axis = R @ axis
                whole = np.unique(I[which[lab] == i]) if (which == i).any() else np.unique(I[lab == c])
                chosen.append((Q, Uq, J, mid[i], axis, whole, off, red))
            total = sum(len(c[2]) for c in chosen)
            if total <= 1.1 * tris or k == 1: return chosen, skipped, k
            k = max(int(k * tris / total), 1)       # pieces would not go that low

    def fit(chosen):
        at = np.cumsum([0] + [len(c[0]) for c in chosen])
        J = np.concatenate([c[2] + n for c, n in zip(chosen, at)]); Uf = np.concatenate([c[1] for c in chosen])

        def build(wide, spread):
            out = []
            for Q, _, _, to, axis, *_ in chosen:
                q = Q - Q.mean(0); along = np.outer(q @ axis, axis)
                out.append(centre + (to - centre) * spread + along * min(wide, stretch) + (q - along) * wide)
            V = np.concatenate(out); V[:, 1] = np.maximum(V[:, 1], lo[1])
            return V
        spread = np.ones(3)
        for _ in range(3):
            a, b = .5, 12.0
            for _ in range(10):
                s = (a + b) / 2
                got = cover([(build(s, spread), Uf, J, tex)], box, 160)[0]
                a, b = (s, b) if got.sum() < ref[0].sum() or (got / ref[0]).min() < FLOOR else (a, s)
            spread *= np.clip((hi - lo) / (np.ptp(build(s, spread), axis=0) + 1e-9), .75, 1.2)
        V = build(s, spread)
        got = cover([(V, Uf, J, tex)], box, 160)[0]
        worst, total = (got / ref[0]).min(), got.sum() / ref[0].sum()
        return (worst >= FLOOR, -abs(total - 1) if worst >= FLOOR else worst), V, J, Uf, at, s

    best = None
    for boost in (1, 1.3, 1.7, 2.2, 3):     # more pieces until every view holds up
        slack = 1
        while True:
            chosen, skipped, k = pick(int(want * boost), slack)
            if len(chosen) >= max(k // 2, 1) or slack > 8: break
            slack *= 1.5
        assert chosen, 'no piece passes the colour limit'
        score, V, J, Uf, at, s = fit(chosen)
        if best is None or score > best[0]: best = (score, V, J, Uf, at, s, chosen, skipped, slack)
        if score[0] and score[1] > -.1: break   # every view holds and the whole is close
    _, V, J, Uf, at, s, chosen, skipped, slack = best
    data = {'POSITION': V}
    for key in ('NORMAL', 'COLOR_0'):
        if key not in d: continue
        v = np.array([d[key][c[5]].astype(float).mean(0) for c in chosen])
        if key == 'NORMAL': v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-9
        data[key] = np.repeat(v, np.diff(at), axis=0)
    data['TEXCOORD_0'] = Uf
    off = [c[6] for c in chosen]
    note = 'width x%.1f | clump colour off max %d, redder max %+d, skipped %d, slack %.2f\n    off per clump: %s' % (
        s, max(off), max(c[7] for c in chosen), skipped, slack, ' '.join('%.0f' % o for o in off))
    return data, J, note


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
        # A stone that came out with a hole in its outline keeps its middle mesh.
        keep = len(J) < .8 * len(I1) and (got[0] / ref[0]).min() >= .85
        print('LOD %s %d:%s tris l0 %d l1 %d l2 %d | cover of l0: l1 %.2f l2 %.2f (worst view %.2f) | rgb l0 %s l2 %s | %s' % (
            name, n, '' if keep else ' SKIPPED (no lighter than l1, or outline lost)', len(I), len(I1), len(J), one[0].sum() / ref[0].sum(), got[0].sum() / ref[0].sum(),
            (got[0] / ref[0]).min(), (ref[1] * 255).astype(int), (got[1] * 255).astype(int), note), flush=True)
        if keep: g.append('%d_l2' % n, [g.primitive(data, J, prim.get('material'))], '%d_l0' % n); added = True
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
