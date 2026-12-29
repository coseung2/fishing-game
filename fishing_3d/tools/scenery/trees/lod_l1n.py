"""A middle-distance tree that looks like l0: 'l1n' = l0's own leaf sprays (same
buffers, same l0 atlas, on the real boughs) over l0's wood: trunk and boughs
decimated, fine branches kept longest first.
With --cards (from bake_l1s.py, broad_a only) the node is 'l1s' and wears
smaller clumps on their own atlas instead. Needs lod_cover.py beside it.

    blender -b --python lod_l1n.py -- <fishing_3d/assets/photoreal> [--trees pine_a,broad_a]
        [--tris 10000] [--thin .025] [--flat] [--cards <work>/broad_a_l1s.npz] [--dry]
--flat halves the leaf triangles of bent sprays (broad_a) and gives them to the wood.
"""
import argparse, os, shutil, sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lod_cover import GLB, components, cover, decimated, picture

ap = argparse.ArgumentParser()
ap.add_argument('root'); ap.add_argument('--trees', default='pine_a,broad_a'); ap.add_argument('--tris', type=int, default=10000)
ap.add_argument('--thin', type=float, default=.025); ap.add_argument('--flat', action='store_true'); ap.add_argument('--cards'); ap.add_argument('--dry', action='store_true')
A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
if A.cards: A.trees = 'broad_a'
bpy.ops.wm.read_factory_settings(use_empty=True)


def pieces(P, I):
    """Loose piece of every triangle; each piece's length and surface."""
    F = np.unique(np.round(P, 4), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); n = lab.max() + 1
    lo = np.full((n, 3), 1e9); hi = -lo
    for k in range(3): np.minimum.at(lo, lab, P[I[:, k]]); np.maximum.at(hi, lab, P[I[:, k]])
    area = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1) / 2
    return lab, np.linalg.norm(hi - lo, axis=1), np.bincount(lab, area, n)


def flat(g, p):
    """The same vertices, each three-station strip drawn end to end."""
    d, I = g.arrays(p); P = d['POSITION'].astype(float); U = d['TEXCOORD_0']
    lab = components(I, len(P)); out = []
    order = np.argsort(lab, kind='stable'); cut = np.searchsorted(lab[order], np.arange(lab.max() + 2))
    for c in range(lab.max() + 1):
        T = I[order[cut[c]:cut[c + 1]]]; v = np.unique(T)
        if len(v) != 6 or len(T) != 4: out.extend(T); continue
        by_u = v[np.argsort(U[v, 0], kind='stable')]
        a = by_u[:2][np.argsort(U[by_u[:2], 1])]; b = by_u[-2:][np.argsort(U[by_u[-2:], 1])]
        new = np.array([(a[0], b[0], a[1]), (a[1], b[0], b[1])])
        face = lambda t: np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])
        if face(new[0]) @ sum(face(t) for t in T) < 0: new = new[:, ::-1]     # the shader reads the winding
        out.extend(new)
    return {'attributes': p['attributes'], 'indices': g.add(np.array(out).reshape(-1), 'SCALAR', True), 'material': p['material']}


def build(tree):
    g = GLB('%s/trees/%s.glb' % (A.root, tree)); new_name = 'l1s' if A.cards else 'l1n'
    if g.node(new_name): return print('LOD %s already has %s' % (tree, new_name))
    name = lambda p: g.doc['materials'][p['material']]['name']
    prims = g.prims('l0')
    leaf = [p for p in prims if not name(p).startswith('bark')]; barks = [p for p in prims if name(p).startswith('bark')]
    tex = picture('%s/trees/%s_l0_color.webp' % (A.root, tree))
    height = max(g.arrays(p)[0]['POSITION'][:, 1].max() for p in leaf)

    # Leaves: l0's primitive as it is, or each bent strip as two triangles on the same vertices.
    leaves = list(leaf) if not A.flat or A.cards else [flat(g, p) for p in leaf]
    budget = max(A.tris - (0 if A.cards else sum(len(g.arrays(p)[1]) for p in leaves)), 2500)
    if A.cards: budget = max(A.tris - len(np.load(A.cards)['I']), 2500)

    # Wood: thick pieces are decimated; fine branches lose little and are kept longest first.
    split = []
    for p in barks:
        d, I = g.arrays(p); P = d['POSITION'].astype(float); U = d['TEXCOORD_0'].astype(float)
        lab, size, area = pieces(P, I)
        thick = (area / (2 * np.pi * size + 1e-9) >= A.thin)[lab]
        split.append((P, U, I[thick], I[~thick]))
    thick_all = sum(len(x[2]) for x in split); thin_all = sum(len(x[3]) for x in split)
    share = min(thick_all, budget * (.45 if thin_all else 1))
    parts, fine = [[] for _ in barks], []
    for i, (P, U, thick, thin) in enumerate(split):
        if len(thick): parts[i].append(decimated(P, U, thick, share * len(thick) / thick_all))
        if len(thin):
            V, N, Ut, J = decimated(P, U, thin, .6 * len(thin))
            lab, size, _ = pieces(V, J)
            fine += [(size[c], i, V, N, Ut, J[lab == c]) for c in range(len(size))]
    room = budget - sum(len(x[3]) for part in parts for x in part)
    fine.sort(key=lambda x: -x[0]); taken = 0; shortest = 0
    chosen = [[] for _ in barks]
    for L, i, V, N, Ut, J in fine:
        if len(J) > room: break
        room -= len(J); taken += 1; shortest = L; chosen[i].append(J)
    for i in range(len(barks)):
        if chosen[i]:
            V, N, Ut = next((x[2], x[3], x[4]) for x in fine if x[1] == i)
            used, J = np.unique(np.concatenate(chosen[i]), return_inverse=True)
            parts[i].append((V[used], N[used], Ut[used], J.reshape(-1, 3)))

    wood, wood_seen = [], []
    for p, part in zip(barks, parts):
        if not part: continue
        at = np.cumsum([0] + [len(x[0]) for x in part])
        V, N, U = (np.concatenate([x[k] for x in part]).astype(float) for k in range(3))
        J = np.concatenate([x[3] + n for x, n in zip(part, at)])
        if len(barks) > 1 and name(p) == 'bark0':     # as tents.py: no sails
            T = V[J]; edge = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1)
            J = J[np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1) / np.maximum(edge, 1e-9) <= .055]
        r = np.clip(np.hypot(V[:, 0], V[:, 2]) / 4, 0, 1); up = np.clip(V[:, 1] / height, 0, 1)
        C = np.column_stack([1 - .45 * np.clip(up * 1.6 - .3, 0, 1), r, 0 * r, 0 * r + 1])
        wood.append(g.primitive({'POSITION': V, 'NORMAL': N, 'TEXCOORD_0': U, 'COLOR_0': C}, J, p['material']))
        wood_seen.append((V, U, J, None))
    print('LOD %s wood: thick %d -> %d, fine branches kept %d of %d (shortest kept %.2f m)' % (
        tree, thick_all, int(share), taken, len(fine), shortest))

    def seen(ps):
        out = []
        for p in ps:
            d, I = g.arrays(p)
            out.append((d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I, None if name(p).startswith('bark') else tex))
        return out
    if A.cards:       # the new clumps, on their own atlas
        c = np.load(A.cards); atlas = A.cards[:-4] + '_color.webp'
        C = np.column_stack([c['C'], np.ones(len(c['C']))])
        J = c['I'].astype(np.int64)
        leaves = [g.primitive({'POSITION': c['P'], 'NORMAL': c['N'], 'TEXCOORD_0': c['U'], 'COLOR_0': C}, J, leaf[0]['material'])]
        leaves_seen = [(c['P'].astype(float), c['U'].astype(float), J, picture(atlas))]
    else:
        leaves_seen = seen(leaves)

    count = lambda ps: sum(len(g.arrays(p)[1]) for p in ps)
    box = np.array([g.doc['accessors'][leaf[0]['attributes']['POSITION']][k] for k in ('min', 'max')])
    ref = cover(seen(prims), box, 320); got = cover(leaves_seen + wood_seen, box, 320)
    l1 = g.prims('l1'); tex1 = picture('%s/trees/%s_l1_color.webp' % (A.root, tree))
    one = cover([(d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I, tex1) for d, I in map(g.arrays, l1)], box, 320)
    print('LOD %s %s: tris %d (leaf %d wood %d) | l0 %d l1 %d' % (
        tree, new_name, count(leaves) + count(wood), count(leaves), count(wood), count(prims), count(l1)))
    print('LOD   cover of l0: %s %.2f (worst view %.2f), l1 %.2f | rgb l0 %s %s %s l1 %s' % (
        new_name, got[0].sum() / ref[0].sum(), (got[0] / ref[0]).min(), one[0].sum() / ref[0].sum(),
        (ref[1] * 255).astype(int), new_name, (got[1] * 255).astype(int), (one[1] * 255).astype(int)))
    g.append(new_name, leaves + wood, 'l0')
    if not A.dry:
        g.save()
        if A.cards:
            for kind in ('color', 'normal'):
                shutil.copy(A.cards[:-4] + '_%s.webp' % kind, '%s/trees/%s_l1s_%s.webp' % (A.root, tree, kind))


for tree in A.trees.split(','): build(tree)
