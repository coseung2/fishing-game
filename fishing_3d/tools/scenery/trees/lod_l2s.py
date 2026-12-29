"""Beyond 92 m: 'l2s' = l1's own small leaf clumps (same l1 atlas, no new pictures),
most of them on the crown outline and a few inside, over l2's wood. For pine_a
and broad_a in place of l2's big clumps. Needs lod_cover.py beside it.

    blender -b --python lod_l2s.py -- <fishing_3d/assets/photoreal> [--trees pine_a,broad_a]
        [--times 2.0] [--inner .2] [--grow 1.5] [--dry]
--times: triangles as a multiple of l2. --inner: share of the clumps kept inside.
--grow: the most an inside clump may be enlarged to close holes (1 = never).
"""
import argparse, os, sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lod_cover import GLB, components, cover, picture

ap = argparse.ArgumentParser()
ap.add_argument('root'); ap.add_argument('--trees', default='pine_a,broad_a'); ap.add_argument('--times', type=float, default=2.0)
ap.add_argument('--inner', type=float, default=.2); ap.add_argument('--grow', type=float, default=1.5); ap.add_argument('--dry', action='store_true')
A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
ROWS = {1: 7, 2: 6}


def far(g, level):
    """A far mesh and its leaf and wood triangles: wood wears the atlas's bottom row (as tents.py)."""
    prims = g.prims('l%d' % level); assert len(prims) == 1, 'l%d: expected one primitive' % level
    d, I = g.arrays(prims[0])
    wood = (d['TEXCOORD_0'][I][..., 1] > 1 - 1 / ROWS[level]).all(1)
    return prims[0], d, I[~wood], I[wood]


def take(d, I):
    used, J = np.unique(I, return_inverse=True)
    return {k: np.array(v[used], float) for k, v in d.items()}, J.reshape(-1, 3)


def clumps(P, I):
    """Pairs the two crossed strips of each clump by their centres: a vertex label per clump."""
    lab = components(I, len(P)); n = lab.max() + 1
    c = np.zeros((n, 3)); np.add.at(c, lab, P[I].mean(1)); c /= np.bincount(lab, minlength=n)[:, None]
    gap = np.linalg.norm(c[:, None] - c[None], axis=2); np.fill_diagonal(gap, np.inf)
    mate = np.full(n, -1); k = 0
    for i in range(n):
        if mate[i] >= 0: continue
        free = np.where(mate < 0, gap[i], np.inf); j = int(np.argmin(free))
        mate[i] = k
        if np.isfinite(free[j]): mate[j] = k
        k += 1
    tri = mate[lab]; vert = np.zeros(len(P), int); vert[I] = tri[:, None]
    centre = np.zeros((k, 3)); np.add.at(centre, tri, P[I].mean(1)); centre /= np.bincount(tri, minlength=k)[:, None]
    return tri, vert, centre


def outerness(c):
    """1 for a clump with nothing farther out in its direction from the crown's middle."""
    lo, hi = c.min(0), c.max(0); q = (c - (lo + hi) / 2) / np.maximum((hi - lo) / 2, 1e-6)
    r = np.linalg.norm(q, axis=1); u = q / np.maximum(r, 1e-6)[:, None]
    near = (u @ u.T > .92) | np.eye(len(c), dtype=bool)
    return r / np.maximum(np.where(near, r[None], 0).max(1), 1e-6)


def choose(c, n, inner):
    """The outline first; then the inside clumps that fill the widest gaps."""
    order = np.argsort(-outerness(c), kind='stable'); n = min(n, len(c)); deep = int(round(n * inner))
    out = list(order[:n - deep]); left = order[n - deep:]
    d = np.full(len(c), np.inf)
    for i in out: d = np.minimum(d, np.linalg.norm(c - c[i], axis=1))
    inside = []
    for _ in range(deep):
        i = left[np.argmax(d[left])]; inside.append(i); d = np.minimum(d, np.linalg.norm(c - c[i], axis=1)); d[i] = -1
    return np.array(out, int), np.array(inside, int)


def build(tree):
    g = GLB('%s/trees/%s.glb' % (A.root, tree))
    if g.node('l2s'): return print('LOD %s already has l2s' % tree)
    prim, d1, leaf, _ = far(g, 1)
    _, d2, leaf2, wood2 = far(g, 2)
    tex = {l: picture('%s/trees/%s_l%d_color.webp' % (A.root, tree, l)) for l in (0, 1, 2)}

    wood, J = take(d2, wood2)     # l2's wood, moved to the bark row of l1's atlas
    wood['TEXCOORD_0'][:, 1] = 1 - (1 - wood['TEXCOORD_0'][:, 1]) * ROWS[2] / ROWS[1]

    P = d1['POSITION'].astype(float)
    tri, vert, centre = clumps(d1['POSITION'].astype(float), leaf)
    per = len(leaf) / len(centre)
    want = int((A.times * (len(leaf2) + len(wood2)) - len(wood2)) // per)
    out, inside = choose(centre, want, A.inner)

    def build_leaves(grow):
        kept = np.isin(tri, np.concatenate([out, inside]))
        Q = P.copy(); m = np.isin(vert, inside)
        Q[m] = centre[vert[m]] + (Q[m] - centre[vert[m]]) * grow
        return take({**d1, 'POSITION': Q}, leaf[kept])

    def seen(data, I, t): return (data['POSITION'].astype(float), data['TEXCOORD_0'].astype(float), I, t)
    box = np.array([P[np.unique(leaf)].min(0), P[np.unique(leaf)].max(0)])
    l0 = []
    for p in g.prims('l0'):
        d, I = g.arrays(p)
        l0.append(seen(d, I, None if g.doc['materials'][p['material']]['name'].startswith('bark') else tex[0]))
    full = cover(l0, box, 320)
    old = cover([seen(d2, leaf2, tex[2]), seen(d2, wood2, None)], box, 320)
    mid = cover([seen(*g.arrays(prim), tex[1])], box, 320)
    target = .97 * min(full[0].sum(), old[0].sum())
    for grow in [x for x in (1, 1.12, 1.25, 1.37, 1.5, 1.75, 2) if x <= A.grow] or [1]:
        leaves, I = build_leaves(grow)
        got = cover([seen(leaves, I, tex[1]), seen(wood, J, None)], box, 320)
        if got[0].sum() >= target: break

    both = {k: np.concatenate([leaves[k], wood[k]]) for k in leaves}
    faces = np.concatenate([I, J + len(leaves['POSITION'])])
    print('LOD %s l2s: tris %d (leaf %d wood %d) | l2 %d | clumps %d = outline %d + inside %d (inside x%.2f) of l1 %d' % (
        tree, len(faces), len(I), len(J), len(leaf2) + len(wood2), len(out) + len(inside), len(out), len(inside), grow, len(centre)))
    of = lambda c: (c[0].sum() / full[0].sum(), (c[0] / full[0]).min())
    print('LOD   cover of l0: l2s %.2f (worst %.2f), l2 %.2f (worst %.2f), l1 %.2f | rgb l0 %s l2s %s l2 %s' % (
        of(got) + of(old) + (of(mid)[0], (full[1] * 255).astype(int), (got[1] * 255).astype(int), (old[1] * 255).astype(int))))
    g.append('l2s', [g.primitive(both, faces, prim['material'])], 'l1')
    if not A.dry: g.save()


for tree in A.trees.split(','): build(tree)
