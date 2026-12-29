"""broad_a gains 'l0m' (between l0 and l1): l0's own leaf primitive (same
buffers, same l0 atlas) over l0's bark decimated as assemble.py does it.
Needs lod_cover.py beside it.

    blender -b --python lod_mid.py -- <fishing_3d/assets/photoreal> [--bark 4000] [--least .25] [--dry]
"""
import argparse, os, sys
import bpy
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lod_cover import GLB, components, cover, decimated, picture

ap = argparse.ArgumentParser()
ap.add_argument('root'); ap.add_argument('--bark', type=int, default=4000)
ap.add_argument('--least', type=float, default=.25); ap.add_argument('--dry', action='store_true')
A = ap.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
g = GLB(A.root + '/trees/broad_a.glb')
assert not g.node('l0m'), 'broad_a already has l0m'
prims = g.prims('l0')
name = lambda p: g.doc['materials'][p['material']]['name']
leaf = [p for p in prims if not name(p).startswith('bark')]; barks = [p for p in prims if name(p).startswith('bark')]
tex = picture(A.root + '/trees/broad_a_l0_color.webp')
height = max(g.arrays(p)[0]['POSITION'][:, 1].max() for p in leaf)
kept = []
for p in barks:       # loose twigs shorter than --least go
    d, I = g.arrays(p); P = d['POSITION'].astype(float)
    F = np.unique(np.round(P, 4), axis=0, return_inverse=True)[1].ravel()[I]
    lab = components(F, F.max() + 1); lo = np.full((lab.max() + 1, 3), 1e9); hi = -lo
    for k in range(3): np.minimum.at(lo, lab, P[I[:, k]]); np.maximum.at(hi, lab, P[I[:, k]])
    kept.append(I[np.linalg.norm(hi - lo, axis=1)[lab] >= A.least])
total = sum(map(len, kept)); new, parts = list(leaf), []
for p, I in zip(barks, kept):
    if not len(I): continue
    d, _ = g.arrays(p)
    V, N, U, J = decimated(d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I, A.bark * len(I) / total)
    if len(barks) > 1 and name(p) == 'bark0':     # as tents.py: no sails
        T = V[J]; edge = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1)
        J = J[np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1) / np.maximum(edge, 1e-9) <= .055]
    r = np.clip(np.hypot(V[:, 0], V[:, 2]) / 4, 0, 1); up = np.clip(V[:, 1] / height, 0, 1)
    C = np.column_stack([1 - .45 * np.clip(up * 1.6 - .3, 0, 1), r, 0 * r, 0 * r + 1])
    new.append(g.primitive({'POSITION': V, 'NORMAL': N, 'TEXCOORD_0': U, 'COLOR_0': C}, J, p['material']))
    parts.append((V, U, J, None))


def seen(ps):
    out = []
    for p in ps:
        d, I = g.arrays(p)
        out.append((d['POSITION'].astype(float), d['TEXCOORD_0'].astype(float), I, None if name(p).startswith('bark') else tex))
    return out


count = lambda ps: sum(len(g.arrays(p)[1]) for p in ps)
box = np.array([g.doc['accessors'][leaf[0]['attributes']['POSITION']][k] for k in ('min', 'max')])
ref = cover(seen(prims), box, 256); got = cover(seen(leaf) + parts, box, 256)
print('LOD broad_a: tris l0 %d l0m %d (leaf %d) l1 %d | cover of l0: l0m %.2f (worst view %.2f)' % (
    count(prims), count(new), count(leaf), count(g.prims('l1')), got[0].sum() / ref[0].sum(), (got[0] / ref[0]).min()))
g.append('l0m', new, 'l0')
if not A.dry: g.save()
