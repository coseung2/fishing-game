"""Lighter leaves for the two far distances, picked from strips a tree already has.

  'l1p' 27-60 m: the same strips as 'l1f', pruned as seen from 36 m
  'l1f' 60-92 m: from 'l1s' (broadleaf) or 'l1n' (conifer), made by lod_trees.py
  'l2f' 160-235 m: from 'l2s', over l3's wood, strips at most 1.1x; aims at 1.3 x l2's triangles
  'l3s' hills:   from 'l2', over l3's wood; up to 2 x l3's triangles (not used in the game)

Seen from 16 sides with the game's alpha cut at that distance, strips are taken out
one by one, first those that hide under or over others, while the cover of l0 stays
at --cover. What is left lies in as few layers as that cover allows.

    blender -b --python lod_far.py -- <fishing_3d/assets/photoreal> [--trees broad_a,fir_b]
        [--steps l1p,l1f,l2f] [--cover N] [--tris N] [--wood N] [--dry]
Beside lod_cover.py. No originals needed. l1f wears its source's atlas, l2f l1's, l3s l2's.
"""
import argparse, heapq, os, sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lod_cover import GLB, components, decimated, picture

ALL = ('fir_a', 'fir_b', 'pine_a', 'pine_b', 'broad_a', 'broad_b')
AWAY = {'l1p': 36.0, 'l1f': 72.0, 'l2f': 200.0, 'l3s': 280.0}
# cover of l0, most triangles (l1p, l1f), wood (l1p, l1f): --cover, --tris, --wood override
OWN = {'l1p': (.97, 6500, 1500), 'l1f': (.95, 3000, 500), 'l2f': (.94, 0, 0), 'l3s': (.95, 0, 0)}
ROWS = {'l2': 6, 'l3': 4, 'l2s': 7}
ap = argparse.ArgumentParser()
ap.add_argument('root'); ap.add_argument('--trees', default=','.join(ALL)); ap.add_argument('--steps', default='l1p,l1f,l2f')
ap.add_argument('--cover', type=float); ap.add_argument('--tris', type=int, help='most triangles of l1p and l1f')
ap.add_argument('--wood', type=int, help='wood of l1p and l1f')
ap.add_argument('--dry', action='store_true'); A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
bpy.ops.wm.read_factory_settings(use_empty=True)


def mips(tex):
    """The atlas's alpha at every mip."""
    a = tex[..., 3].astype(np.float32); out = [a]
    while min(a.shape) > 1:
        h, w = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2
        a = (a[0:h:2, 0:w:2] + a[1:h:2, 0:w:2] + a[0:h:2, 1:w:2] + a[1:h:2, 1:w:2]) / 4; out.append(a)
    return out


class Eyes:
    """Sixteen views of one tree at one distance (1080 lines, 60 degrees)."""
    def __init__(self, box, away):
        self.ppm = 1080 / (away * 1.155); self.mid = (box[0] + box[1]) / 2
        self.S = int(np.linalg.norm(box[1] - box[0]) * self.ppm * 1.1) + 4
        self.views = []
        for el in (-.05, .25):
            for az in np.arange(8) * np.pi / 4 + .2:
                r = np.array([np.cos(az), 0, -np.sin(az)]); f = np.array([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)])
                self.views.append((r, np.cross(f, r)))
        self.n = len(self.views) * self.S * self.S

    def pixels(self, P, U, I, alpha):
        """For every triangle, the pixels it fills (numbered across all views). alpha None: solid."""
        out = [[] for _ in I]
        for v, (r, u) in enumerate(self.views):
            X = (P - self.mid) @ r * self.ppm + self.S / 2; Y = (P - self.mid) @ u * self.ppm + self.S / 2
            for t, (a, b, c) in enumerate(I):
                x0, x1, x2, y0, y1, y2 = X[a], X[b], X[c], Y[a], Y[b], Y[c]
                ar = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
                if abs(ar) < 1e-9: continue
                lx, hx = max(int(min(x0, x1, x2) + .5), 0), min(int(max(x0, x1, x2) + .5), self.S)
                ly, hy = max(int(min(y0, y1, y2) + .5), 0), min(int(max(y0, y1, y2) + .5), self.S)
                if lx >= hx or ly >= hy: continue
                gx, gy = np.arange(lx, hx) + .5, np.arange(ly, hy)[:, None] + .5
                w0 = ((x1 - gx) * (y2 - gy) - (x2 - gx) * (y1 - gy)) / ar
                w1 = ((x2 - gx) * (y0 - gy) - (x0 - gx) * (y2 - gy)) / ar
                w2 = 1 - w0 - w1
                py, px = np.nonzero((w0 >= 0) & (w1 >= 0) & (w2 >= 0))
                if not len(py): continue
                if alpha is not None:
                    w0, w1, w2 = w0[py, px], w1[py, px], w2[py, px]
                    # TreeScan.gdshader: a mip 0.3 coarser, alpha lifted with distance, cut at 0.4.
                    h, w = alpha[0].shape
                    du1, dv1, du2, dv2 = (U[b, 0] - U[a, 0]) * w, (U[b, 1] - U[a, 1]) * h, (U[c, 0] - U[a, 0]) * w, (U[c, 1] - U[a, 1]) * h
                    lod = .5 * np.log2(max(abs(du1 * dv2 - du2 * dv1) / abs(ar), 1))
                    m = alpha[min(int(lod + .8), len(alpha) - 1)]
                    uv = w0[:, None] * U[a] + w1[:, None] * U[b] + w2[:, None] * U[c]
                    hit = m[(uv[:, 1] * m.shape[0]).astype(int) % m.shape[0], (uv[:, 0] * m.shape[1]).astype(int) % m.shape[1]] * (1 + max(lod - .8, 0) * .2) >= .4
                    py, px = py[hit], px[hit]
                out[t].append(v * self.S * self.S + (py + ly) * self.S + px + lx)
        return [np.concatenate(o) if o else np.zeros(0, np.int64) for o in out]

    def per_view(self, mask): return mask.reshape(len(self.views), -1).sum(1)


def by_strip(P, I, tri_pixels):
    """Joins the triangles' pixels into one set per strip."""
    lab = components(I, len(P)); ns = lab.max() + 1
    sets = [[] for _ in range(ns)]
    for t, s in enumerate(lab): sets[s].append(tri_pixels[t])
    return lab, [np.unique(np.concatenate(x)) for x in sets]


def prune(sets, covered, inside, floor, view):
    """From all strips, takes out those that leave the least bare for what they lay over
    others, while every view still covers floor[view] pixels."""
    count = covered.astype(np.int32)
    for p in sets: count[p] += 1
    have = np.bincount(np.flatnonzero(count) // view, minlength=len(floor))
    def alone(s):
        p = sets[s]; one = p[count[p] == 1]
        return inside[one].sum() / len(p), one
    heap = [(alone(s)[0], s) for s in range(len(sets)) if len(sets[s])]; heapq.heapify(heap)
    kept = {s for _, s in heap}
    while heap:
        _, s = heapq.heappop(heap)
        share, one = alone(s)
        if heap and share > heap[0][0] + 1e-9: heapq.heappush(heap, (share, s)); continue
        bare = np.bincount(one // view, minlength=len(floor))
        if ((have - bare >= floor) | (bare == 0)).all(): count[sets[s]] -= 1; kept.remove(s); have = have - bare
    return sorted(kept)


def take(d, I):
    used, J = np.unique(I, return_inverse=True)
    return {k: np.array(v[used], float) for k, v in d.items()}, J.reshape(-1, 3)


def layers(eyes, sets, taken):
    count = np.zeros(eyes.n, np.int32)
    for s in taken: count[sets[s]] += 1
    lit = eyes.per_view(count > 0); deep = count.reshape(len(eyes.views), -1).sum(1) / np.maximum(lit, 1)
    return deep.mean(), deep.max()


def scaled(P, I, lab, k):
    """Every strip scaled by k about its own middle."""
    vert = np.zeros(len(P), int); vert[I] = lab[:, None]
    c = np.zeros((lab.max() + 1, 3)); np.add.at(c, vert, P); c /= np.maximum(np.bincount(vert, minlength=len(c)), 1)[:, None]
    return c[vert] + (P - c[vert]) * k


def pieces(P, I):
    """Loose piece of every triangle; each piece's length and surface."""
    F = np.unique(np.round(P, 4), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); n = lab.max() + 1
    lo = np.full((n, 3), 1e9); hi = -lo
    for k in range(3): np.minimum.at(lo, lab, P[I[:, k]]); np.maximum.at(hi, lab, P[I[:, k]])
    area = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1) / 2
    return lab, np.linalg.norm(hi - lo, axis=1), np.bincount(lab, area, n)


def wood_of(g, prims, budget):
    """A lighter copy of the wood: trunk and boughs decimated, then the longest branches."""
    out, split = [], []
    for p in prims:
        d, I = g.arrays(p); P = d['POSITION'].astype(float)
        lab, size, area = pieces(P, I)
        thick = (area / (2 * np.pi * size + 1e-9) >= .025)[lab]
        split.append((d, I, thick, lab, size))
    every = sum(int(x[2].sum()) for x in split)
    fine = sorted(((x[4][c], i, c) for i, x in enumerate(split) for c in np.unique(x[3][~x[2]])), reverse=True)
    room = budget - min(every, budget * 6 // 10); chosen = [[] for _ in prims]
    for _, i, c in fine:
        n = int((split[i][3] == c).sum())
        if n <= room: chosen[i].append(c); room -= n
    for i, p in enumerate(prims):
        d, I, thick, lab, _ = split[i]
        parts = []
        if thick.any():
            parts.append(decimated(d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I[thick], budget * .6 * thick.sum() / every))
        if chosen[i]:
            t, J = take(d, I[np.isin(lab, chosen[i])])
            parts.append((t['POSITION'], t['NORMAL'], t['TEXCOORD_0'], J))
        if not parts: continue
        at = np.cumsum([0] + [len(x[0]) for x in parts])
        V, N, U = (np.concatenate([x[k] for x in parts]).astype(float) for k in range(3))
        J = np.concatenate([x[3] + n for x, n in zip(parts, at)])
        r = np.clip(np.hypot(V[:, 0], V[:, 2]) / 4, 0, 1); up = np.clip(V[:, 1] / V[:, 1].max(), 0, 1)
        C = np.column_stack([1 - .45 * np.clip(up * 1.6 - .3, 0, 1), r, 0 * r, 0 * r + 1])
        out.append(({'POSITION': V, 'NORMAL': N, 'TEXCOORD_0': U, 'COLOR_0': C}, J, p['material']))
    return out


def build(tree, g, step):
    if g.node(step): return print('LOD %s already has %s' % (tree, step))
    bark = lambda p: g.doc['materials'][p['material']]['name'].startswith('bark')
    source = ('l1s' if tree.startswith('broad') else 'l1n') if step in ('l1p', 'l1f') else {'l2f': 'l2s', 'l3s': 'l2'}[step]
    cover, tris, wood_tris = (o if v is None else v for v, o in zip((A.cover, A.tris, A.wood), OWN[step]))
    if not g.node(source): return print('LOD %s %s: needs %s first (lod_trees.py)' % (tree, step, source))
    atlas = {'l1n': 'l0', 'l2s': 'l1'}.get(source, source)
    tex = picture('%s/trees/%s_%s_color.webp' % (A.root, tree, atlas)); alpha = mips(tex)
    if step in ('l1p', 'l1f'):
        leaf = next(p for p in g.prims(source) if not bark(p))
        d, I = g.arrays(leaf)
        wood = wood_of(g, [p for p in g.prims(source) if bark(p)], wood_tris)
        most_tris = tris
    else:       # far meshes keep wood and leaves in one primitive; wood wears the bottom row
        leaf = g.prims(source)[0]; d, I = g.arrays(leaf)
        I = I[~(d['TEXCOORD_0'][I][..., 1] > 1 - 1 / ROWS[source]).all(1)]
        d3, I3 = g.arrays(g.prims('l3')[0])
        w, J = take(d3, I3[(d3['TEXCOORD_0'][I3][..., 1] > 1 - 1 / ROWS['l3']).all(1)])
        w['TEXCOORD_0'][:, 1] = 1 - (1 - w['TEXCOORD_0'][:, 1]) * ROWS['l3'] / ROWS[source]     # l3's bark row to the source's
        wood = [(w, J, leaf['material'])]
        # l2f is held to 1.3 x the l2 it takes the place of, l3s to 2 x l3.
        most_tris = 2 * len(I3) if step == 'l3s' else int(1.3 * g.doc['accessors'][g.prims('l2')[0]['indices']]['count'] // 3)
    d, I = take(d, I)
    l0 = g.prims('l0'); full = [(g.arrays(p), bark(p)) for p in l0]
    points = np.concatenate([a[0]['POSITION'][np.unique(a[1])] for a, _ in full]); box = np.array([points.min(0), points.max(0)])
    eyes = Eyes(box, AWAY[step])
    alpha0 = mips(picture('%s/trees/%s_l0_color.webp' % (A.root, tree)))
    truth = np.zeros(eyes.n, bool)
    for (a, J), is_bark in full:
        for p in eyes.pixels(a['POSITION'].astype(float), a['TEXCOORD_0'].astype(float), J, None if is_bark else alpha0): truth[p] = True
    solid = np.zeros(eyes.n, bool)
    for w, J, _ in wood:
        for p in eyes.pixels(w['POSITION'].astype(float), w['TEXCOORD_0'].astype(float), J, None): solid[p] = True
    wn = sum(len(J) for _, J, _ in wood)
    P = d['POSITION'].astype(float); U = d['TEXCOORD_0'].astype(float)
    want = cover * eyes.per_view(truth)
    lab = components(I, len(P))
    most = max((most_tris - wn) // 2, 1)     # 2 triangles a strip
    # l1f: strips their own size, enlarged only if they cannot cover enough otherwise.
    # l2f: likewise, but never over 1.1x, and the cover comes before the triangle goal.
    # l3s: the smallest l2 strips that still cover within the budget, for a finer outline.
    best = None
    for k in {'l2f': (1, 1.05, 1.1), 'l3s': (.5, .6, .7, .8, .9, 1, 1.15, 1.3, 1.5)}.get(step, (1, 1.1, 1.2, 1.3, 1.45, 1.6)):
        Q = scaled(P, I, lab, k) if k != 1 else P
        _, sets = by_strip(Q, I, eyes.pixels(Q, U, I, alpha))
        full_set = solid.copy()
        for p in sets: full_set[p] = True
        if full_set.sum() < want.sum(): continue
        taken = prune(sets, solid, truth, want, eyes.S * eyes.S)
        if step == 'l2f':
            deep = layers(eyes, sets, taken)[0]; score = (len(taken) > most or deep > 2.2, deep)
            if best is None or score < best[0]: best = (score, k, Q, sets, taken)
            if not score[0]: break
        elif len(taken) <= most: break
    else:     # out of reach: all strips, or the budget's worth of the largest
        if best is None: taken = prune(sets, solid, truth, want, eyes.S * eyes.S)
    if best is not None: _, k, Q, sets, taken = best
    if len(taken) > most and step != 'l2f': taken = sorted(sorted(taken, key=lambda s: -len(sets[s]))[:most])
    keep = np.isin(lab, taken)
    ld, lI = take({**d, 'POSITION': Q}, I[keep])
    got = solid.copy()
    for s in taken: got[sets[s]] = True
    ratio = eyes.per_view(got) / np.maximum(eyes.per_view(truth), 1)
    before = layers(eyes, sets, range(len(sets)))
    mean, worst = layers(eyes, sets, taken)
    print('LOD %s %s: tris %d (leaf %d wood %d) | strips %d of %d, x%.2f | cover of l0 %.2f (worst %.2f) | leaf layers %.1f (worst %.1f), all strips %.1f' % (
        tree, step, len(lI) + wn, len(lI), wn, len(taken), len(sets), k, got.sum() / truth.sum(), ratio.min(), mean, worst, before[0]))
    if step == 'l2f':     # beside the l2 it replaces, seen the same way
        a, J = g.arrays(g.prims('l2')[0]); at = a['POSITION'].astype(float); uv = a['TEXCOORD_0'].astype(float)
        bare = (uv[J][..., 1] > 1 - 1 / ROWS['l2']).all(1)
        _, was = by_strip(at, J[~bare], eyes.pixels(at, uv, J[~bare], mips(picture('%s/trees/%s_l2_color.webp' % (A.root, tree)))))
        seen = np.zeros(eyes.n, bool)
        for q in eyes.pixels(at, uv, J[bare], None) + was: seen[q] = True
        old = layers(eyes, was, range(len(was)))[0]
        print('LOD %s l2f goals: %.2f x l2 tris (<= 1.3 %s), leaf layers %.1f (<= 2.2 %s) | l2 now: tris %d, cover of l0 %.2f, layers %.1f' % (
            tree, (len(lI) + wn) / len(J), 'met' if len(lI) + wn <= most_tris else 'MISSED', mean, 'met' if mean <= 2.2 else 'MISSED',
            len(J), seen.sum() / truth.sum(), old))
    if step in ('l1p', 'l1f'):
        prims = [g.primitive(ld, lI, leaf['material'])] + [g.primitive(w, J, m) for w, J, m in wood]
    else:       # one primitive, as l2 and l3 are
        both = {key: np.concatenate([ld[key], wood[0][0][key]]) for key in ld}
        prims = [g.primitive(both, np.concatenate([lI, wood[0][1] + len(ld['POSITION'])]), leaf['material'])]
    g.append(step, prims, 'l0')


for tree in A.trees.split(','):
    g = GLB('%s/trees/%s.glb' % (A.root, tree))
    had = len(g.doc['nodes'])
    for step in A.steps.split(','): build(tree, g, step)
    if len(g.doc['nodes']) > had and not A.dry: g.save()
    sys.stdout.flush()
