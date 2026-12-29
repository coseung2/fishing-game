"""Cheaper tree levels for the chosen species, in one run.

    python lod_trees.py <fishing_3d/assets/photoreal> <originals/trees> [--trees broad_b,fir_b]
        [--blender blender] [--work DIR] [--dry]

27-92 m: broadleaves get 'l1s' (smaller clumps re-baked from the original scan,
own atlas), conifers 'l1n' (l0's own sprays, l0 atlas). Wood is thinned to what
shows and sprays nobody can see at 45 m are taken out. 92 m on: 'l2s' (l1's clumps,
mostly on the crown outline, l1 atlas). l0-l3 stay; a node already there is skipped.
Sits beside scan_trees.py and lod_cover.py. The bake runs in this Python
(scan_trees.py's packages), the meshes in Blender.
"""
import argparse, os, shutil, subprocess, sys, tempfile, types
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ALL = ('fir_a', 'fir_b', 'pine_a', 'pine_b', 'broad_a', 'broad_b')
ROWS = {1: 7, 2: 6}
PPM = 1080 / (45 * 1.155)     # pixels to the metre at 45 m, 1080 lines, 60 degrees

ap = argparse.ArgumentParser()
ap.add_argument('root'); ap.add_argument('originals'); ap.add_argument('--trees', default=','.join(ALL))
ap.add_argument('--blender', default='blender'); ap.add_argument('--work', default=os.path.join(tempfile.gettempdir(), 'lod_trees'))
ap.add_argument('--clumps', type=int, default=1600, help='broadleaf l1s clumps to bake')
ap.add_argument('--tris', type=int, default=6500, help='goal for the middle mesh')
ap.add_argument('--wood', type=int, default=1500, help='least wood of the middle mesh')
ap.add_argument('--hide', type=int, default=8, help='a spray showing no more pixels than this (16 views) may go')
ap.add_argument('--cover', type=float, default=.95, help='l2s cover of l0 to reach (2 to 3 times l2)')
ap.add_argument('--dry', action='store_true'); ap.add_argument('--build', action='store_true', help=argparse.SUPPRESS)
A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
TREES = A.trees.split(',')
assert set(TREES) <= set(ALL), 'trees are ' + ', '.join(ALL)


def bake(trees):
    """Broadleaf l1s cards and atlases with scan_trees.py's own functions."""
    path = os.path.join(HERE, 'scan_trees.py')
    sys.argv = ['scan_trees', A.originals, A.work]
    mod = types.ModuleType('scan_functions'); sys.modules[mod.__name__] = mod   # numba looks its module up by name
    st = mod.__dict__
    exec(compile(open(path, encoding='utf8').read().split('\nfor id, (scan')[0], path, 'exec'), st)
    for tree in trees:
        scan, index, keys, _ = st['TREES'][tree]
        parts = list(st['load'](scan).values())[index]; rng = np.random.default_rng(20261222)
        fol = [p for p in parts if any(k in p['mat'] for k in keys) and 'dead' not in p['mat']]
        base = np.concatenate([p['P'] for p in parts if not any(p is q for q in fol)])
        foot = np.array([0, base[:, 1].min(), 0])
        low = base[base[:, 1] < foot[1] + .4]; foot[0], foot[2] = low[:, 0].mean(), low[:, 2].mean()
        for p in fol: p['P'] = p['P'] - foot; p['tex'] = st['tex'](p['img'])
        cards = st['Cards'](*st['crown_shape'](np.concatenate([p['P'][::7] for p in fol])))
        st['clustered'](tree + '_l1s', fol, A.clumps, 32, 256, cards, 1, rng, .12, 1.08)
        np.savez(os.path.join(A.work, tree + '_l1s.npz'), **cards.arrays())
        print('LOD %s baked: %d leaf triangles' % (tree, len(cards.I)), flush=True)


if not A.build:
    os.makedirs(A.work, exist_ok=True)
    args = sys.argv[1:]
    broad = [t for t in TREES if t.startswith('broad')]
    if broad: bake(broad)
    sys.exit(subprocess.call([A.blender, '-b', '--python', os.path.abspath(__file__), '--', *args, '--work', A.work, '--build']))


# ---- in Blender ----
import bpy
sys.path.insert(0, HERE)
from lod_cover import GLB, components, cover, decimated, picture
bpy.ops.wm.read_factory_settings(use_empty=True)


def take(d, I):
    used, J = np.unique(I, return_inverse=True)
    return {k: np.array(v[used], float) for k, v in d.items()}, J.reshape(-1, 3)


def seen(d, I, tex): return (d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I, tex)


def look(parts, box, n):
    """parts: (P, UV, I, texture or None, item of every triangle). Eight sides, level and
    from a little above, as at 45 m: pixels each of n items shows, and each view."""
    mid = (box[0] + box[1]) / 2; S = int(np.linalg.norm(box[1] - box[0]) * PPM * 1.1) + 2
    shows = np.zeros(n + 1); views = []
    for el in (-.1, .3):
        for az in np.arange(8) * np.pi / 4:
            r = np.array([np.cos(az), 0, -np.sin(az)]); f = np.array([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)])
            u = np.cross(f, r)
            zb = np.full((S, S), -np.inf); col = np.zeros((S, S, 3)); who = np.full((S, S), n)
            for P, U, I, tex, item in parts:
                X = (P - mid) @ r * PPM + S / 2; Y = (P - mid) @ u * PPM + S / 2; Z = (P - mid) @ f
                for t, (a, b, c) in enumerate(I):
                    x0, x1, x2, y0, y1, y2 = X[a], X[b], X[c], Y[a], Y[b], Y[c]
                    ar = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
                    if abs(ar) < 1e-9: continue
                    lx, hx = max(int(min(x0, x1, x2) + .5), 0), min(int(max(x0, x1, x2) + .5), S)
                    ly, hy = max(int(min(y0, y1, y2) + .5), 0), min(int(max(y0, y1, y2) + .5), S)
                    if lx >= hx or ly >= hy: continue
                    gx, gy = np.arange(lx, hx) + .5, np.arange(ly, hy)[:, None] + .5
                    w0 = ((x1 - gx) * (y2 - gy) - (x2 - gx) * (y1 - gy)) / ar
                    w1 = ((x2 - gx) * (y0 - gy) - (x0 - gx) * (y2 - gy)) / ar
                    w2 = 1 - w0 - w1
                    py, px = np.nonzero((w0 >= 0) & (w1 >= 0) & (w2 >= 0))
                    if not len(py): continue
                    w0, w1, w2 = w0[py, px], w1[py, px], w2[py, px]; py, px = py + ly, px + lx
                    z = w0 * Z[a] + w1 * Z[b] + w2 * Z[c]
                    keep = z > zb[py, px]
                    if tex is not None:
                        uv = w0[:, None] * U[a] + w1[:, None] * U[b] + w2[:, None] * U[c]
                        t4 = tex[(uv[:, 1] * tex.shape[0]).astype(int) % tex.shape[0], (uv[:, 0] * tex.shape[1]).astype(int) % tex.shape[1]]
                        keep &= t4[:, 3] >= .4
                        col[py[keep], px[keep]] = t4[keep, :3]
                    else:
                        col[py[keep], px[keep]] = (.3, .23, .17)
                    zb[py[keep], px[keep]] = z[keep]; who[py[keep], px[keep]] = item[t]
            shows += np.bincount(who.ravel(), minlength=n + 1)
            views.append((who < n, col))
    return shows[:n], views


def pieces(P, I):
    """Loose piece of every triangle; each piece's length and surface."""
    F = np.unique(np.round(P, 4), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); n = lab.max() + 1
    lo = np.full((n, 3), 1e9); hi = -lo
    for k in range(3): np.minimum.at(lo, lab, P[I[:, k]]); np.maximum.at(hi, lab, P[I[:, k]])
    area = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1) / 2
    return lab, np.linalg.norm(hi - lo, axis=1), np.bincount(lab, area, n)


def split_wood(g, barks, budget):
    """Trunk and boughs decimated to their share; every fine branch apart: (bark, V, N, U, J, length)."""
    split = []
    for p in barks:
        d, I = g.arrays(p); P = d['POSITION'].astype(float); U = d['TEXCOORD_0'].astype(float)
        lab, size, area = pieces(P, I)
        thick = (area / (2 * np.pi * size + 1e-9) >= .025)[lab]
        split.append((P, U, I[thick], I[~thick]))
    every = sum(len(x[2]) for x in split); share = min(every, budget * .5)
    trunk, fine = [], []
    for i, (P, U, thick, thin) in enumerate(split):
        if len(thick): trunk.append((i, *decimated(P, U, thick, share * len(thick) / every), 0))
        if len(thin):
            V, N, Ut, J = decimated(P, U, thin, .6 * len(thin))
            lab, size, _ = pieces(V, J)
            fine += [(i, V, N, Ut, J[lab == c], size[c]) for c in range(len(size))]
    return trunk, fine


def fill(trunk, fine, order, budget):
    room = budget - sum(len(x[4]) for x in trunk); out = list(trunk)
    for k in order:
        if len(fine[k][4]) <= room: out.append(fine[k]); room -= len(fine[k][4])
    return out


def wood_meshes(g, barks, chosen, height):
    """One (data, triangles, material) per bark surface."""
    out = []
    for i, p in enumerate(barks):
        mine = [x for x in chosen if x[0] == i]
        if not mine: continue
        V, N, U, J, n, group = [], [], [], [], 0, {}
        for _, v, nn, u, j, _ in mine:
            if id(v) not in group: group[id(v)] = n; V.append(v); N.append(nn); U.append(u); n += len(v)
            J.append(j + group[id(v)])
        V, N, U, J = np.concatenate(V), np.concatenate(N), np.concatenate(U), np.concatenate(J)
        if len(barks) > 1 and g.doc['materials'][p['material']]['name'] == 'bark0':     # as tents.py: no sails
            T = V[J]; edge = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1)
            J = J[np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1) / np.maximum(edge, 1e-9) <= .055]
        r = np.clip(np.hypot(V[:, 0], V[:, 2]) / 4, 0, 1); up = np.clip(V[:, 1] / height, 0, 1)
        C = np.column_stack([1 - .45 * np.clip(up * 1.6 - .3, 0, 1), r, 0 * r, 0 * r + 1])
        d, J = take({'POSITION': V, 'NORMAL': N, 'TEXCOORD_0': U, 'COLOR_0': C}, J)
        out.append((d, J, p['material']))
    return out


def middle(g, tree):
    broad = tree.startswith('broad'); new = 'l1s' if broad else 'l1n'
    if g.node(new): return print('LOD %s already has %s' % (tree, new))
    bark = lambda p: g.doc['materials'][p['material']]['name'].startswith('bark')
    l0 = g.prims('l0'); barks = [p for p in l0 if bark(p)]; leaf = [p for p in l0 if not bark(p)]
    assert len(leaf) == 1, 'l0: expected one leaf primitive'
    tex0 = picture('%s/trees/%s_l0_color.webp' % (A.root, tree))
    full = [seen(*g.arrays(p), None if bark(p) else tex0) for p in l0]
    points = np.concatenate([f[0][np.unique(f[2])] for f in full]); box = np.array([points.min(0), points.max(0)])
    if broad:
        c = np.load(os.path.join(A.work, tree + '_l1s.npz'))
        d = {'POSITION': c['P'], 'NORMAL': c['N'], 'TEXCOORD_0': c['U'], 'COLOR_0': np.column_stack([c['C'], np.ones(len(c['C']))])}
        I = c['I'].astype(np.int64); tex = picture(os.path.join(A.work, tree + '_l1s_color.webp'))
    else:
        d, I = g.arrays(leaf[0]); tex = tex0
    P = d['POSITION'].astype(float)
    strip = components(I, len(P)); ns = strip.max() + 1
    height = P[:, 1].max()
    leaves = (*seen(d, I, tex), strip)
    solid = lambda ws, item: [(*seen(w, J, None), np.full(len(J), item)) for w, J, _ in ws]

    # Before: every spray, wood up to 10,000 in all, longest branches first (the first sample).
    old = max(10000 - len(I), 2500); trunk, fine = split_wood(g, barks, old)
    before = wood_meshes(g, barks, fill(trunk, fine, np.argsort([-x[5] for x in fine]), old), height)
    _, ref = look([leaves] + solid(before, ns), box, ns + 1)

    budget = A.wood if broad else max(A.tris - len(I), A.wood)
    trunk, fine = split_wood(g, barks, budget)
    every = [(*seen({'POSITION': x[1], 'TEXCOORD_0': x[3]}, x[4], None), np.full(len(x[4]), ns + 1 + k)) for k, x in enumerate(fine)]
    firm = [(*seen({'POSITION': x[1], 'TEXCOORD_0': x[3]}, x[4], None), np.full(len(x[4]), ns)) for x in trunk]
    shows, _ = look([leaves] + firm + every, box, ns + 1 + len(fine))
    worth = shows[ns + 1:] / np.maximum([len(x[4]) for x in fine], 1)
    wood = wood_meshes(g, barks, fill(trunk, fine, [k for k in np.argsort(-worth) if worth[k] > 0], budget), height)
    wn = sum(len(J) for _, J, _ in wood)
    shows, _ = look([leaves] + solid(wood, ns), box, ns + 1)
    # The unseen go; over the goal, the least seen follow, none showing over 3 x the limit.
    # The limit starts at --hide and halves until the crown keeps its cover: a short
    # tree's sprays show few pixels each.
    v = shows[:ns]; size = np.bincount(strip, minlength=ns)
    covers = lambda k: cover([seen(*take(d, I[k]), tex)] + [seen(w, J, None) for w, J, _ in wood], box, 320)[0].sum()
    floor = min(.96 * cover(full, box, 320)[0].sum(), .985 * covers(np.ones(len(I), bool)))
    h = A.hide
    while True:
        drop = v <= h; over = size[~drop].sum() + wn - A.tris
        for s in np.argsort(v, kind='stable'):
            if over <= 0 or v[s] > 3 * h: break
            if not drop[s]: drop[s] = True; over -= size[s]
        kept = ~drop[strip]
        if h == 0 or covers(kept) >= floor: break
        h //= 2
    ld, lI = take(d, I[kept])
    _, got = look([(*seen(ld, lI, tex), np.zeros(len(lI), int))] + solid(wood, 0), box, 1)

    area = sum(m.sum() for m, _ in ref)
    shape = sum((m != n).sum() for (m, _), (n, _) in zip(ref, got)) / area
    tone = sum((m & n & (np.abs(c - e).mean(2) > .08)).sum() for (m, c), (n, e) in zip(ref, got)) / area
    l0c = cover(full, box, 320)
    now = cover([seen(ld, lI, tex)] + [seen(w, J, None) for w, J, _ in wood], box, 320)
    print('LOD %s %s: tris %d (leaf %d wood %d) | hidden sprays removed %d of %d (<= %d px) | before %d' % (
        tree, new, len(lI) + wn, len(lI), wn, drop.sum(), ns, v[drop].max() if drop.any() else 0, len(I) + sum(len(J) for _, J, _ in before)))
    print('LOD   vs before at 45 m: outline/holes %.1f%%, colour %.1f%% of crown pixels | cover of l0 %.2f (worst %.2f)' % (
        100 * shape, 100 * tone, now[0].sum() / l0c[0].sum(), (now[0] / l0c[0]).min()))
    prims = [g.primitive(ld, lI, leaf[0]['material'])] + [g.primitive(w, J, m) for w, J, m in wood]
    g.append(new, prims, 'l0')
    if broad and not A.dry:
        for kind in ('color', 'normal'):
            shutil.copy(os.path.join(A.work, '%s_l1s_%s.webp' % (tree, kind)), '%s/trees/%s_l1s_%s.webp' % (A.root, tree, kind))


def level(g, n):
    """A far mesh and its leaf and wood triangles: wood wears the atlas's bottom row (as tents.py)."""
    prims = g.prims('l%d' % n); assert len(prims) == 1, 'l%d: expected one primitive' % n
    d, I = g.arrays(prims[0])
    wood = (d['TEXCOORD_0'][I][..., 1] > 1 - 1 / ROWS[n]).all(1)
    return prims[0], d, I[~wood], I[wood]


def clumps(P, I):
    """Pairs the two crossed strips of each clump by their centres: clump per triangle and vertex, centres."""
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


def choose(c, n, inner=.2):
    """The outline first (nothing farther out in its direction); then inside clumps in the widest gaps."""
    lo, hi = c.min(0), c.max(0); q = (c - (lo + hi) / 2) / np.maximum((hi - lo) / 2, 1e-6)
    r = np.linalg.norm(q, axis=1); u = q / np.maximum(r, 1e-6)[:, None]
    near = (u @ u.T > .92) | np.eye(len(c), dtype=bool)
    order = np.argsort(-r / np.maximum(np.where(near, r[None], 0).max(1), 1e-6), kind='stable')
    n = min(n, len(c)); deep = int(round(n * inner))
    out = list(order[:n - deep]); left = order[n - deep:]
    d = np.full(len(c), np.inf)
    for i in out: d = np.minimum(d, np.linalg.norm(c - c[i], axis=1))
    inside = []
    for _ in range(deep):
        i = left[np.argmax(d[left])]; inside.append(i); d = np.minimum(d, np.linalg.norm(c - c[i], axis=1)); d[i] = -1
    return np.array(out, int), np.array(inside, int)


def far(g, tree):
    if g.node('l2s'): return print('LOD %s already has l2s' % tree)
    prim, d1, leaf, _ = level(g, 1)
    _, d2, leaf2, wood2 = level(g, 2)
    tex = {n: picture('%s/trees/%s_l%d_color.webp' % (A.root, tree, n)) for n in (0, 1, 2)}
    wood, J = take(d2, wood2)     # l2's wood, moved to the bark row of l1's atlas
    wood['TEXCOORD_0'][:, 1] = 1 - (1 - wood['TEXCOORD_0'][:, 1]) * ROWS[2] / ROWS[1]
    P = d1['POSITION'].astype(float)
    tri, vert, centre = clumps(P, leaf)
    box = np.array([P[np.unique(leaf)].min(0), P[np.unique(leaf)].max(0)])
    full = cover([seen(d, I, None if g.doc['materials'][p['material']]['name'].startswith('bark') else tex[0])
                  for p in g.prims('l0') for d, I in [g.arrays(p)]], box, 320)
    old = cover([seen(d2, leaf2, tex[2]), seen(d2, wood2, None)], box, 320)
    for times in (2, 2.5, 3):
        want = int((times * (len(leaf2) + len(wood2)) - len(wood2)) // (len(leaf) / len(centre)))
        out, inside = choose(centre, want)
        for grow in (1, 1.12, 1.25, 1.37, 1.5):
            Q = P.copy(); m = np.isin(vert, inside)
            Q[m] = centre[vert[m]] + (Q[m] - centre[vert[m]]) * grow
            leaves, I = take({**d1, 'POSITION': Q}, leaf[np.isin(tri, np.concatenate([out, inside]))])
            got = cover([seen(leaves, I, tex[1]), seen(wood, J, None)], box, 320)
            if got[0].sum() >= .97 * min(full[0].sum(), old[0].sum()): break
        if got[0].sum() >= (A.cover - .005) * full[0].sum(): break
    both = {k: np.concatenate([leaves[k], wood[k]]) for k in leaves}
    faces = np.concatenate([I, J + len(leaves['POSITION'])])
    print('LOD %s l2s: tris %d (leaf %d wood %d) = %.1fx l2 | clumps %d of l1 %d, inside x%.2f | cover of l0 %.2f (worst %.2f), l2 %.2f' % (
        tree, len(faces), len(I), len(J), len(faces) / (len(leaf2) + len(wood2)), len(out) + len(inside), len(centre), grow,
        got[0].sum() / full[0].sum(), (got[0] / full[0]).min(), old[0].sum() / full[0].sum()))
    g.append('l2s', [g.primitive(both, faces, prim['material'])], 'l1')


for tree in TREES:
    g = GLB('%s/trees/%s.glb' % (A.root, tree))
    had = len(g.doc['nodes'])
    far(g, tree); middle(g, tree)
    if len(g.doc['nodes']) > had and not A.dry: g.save()
    sys.stdout.flush()
