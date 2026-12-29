"""Smaller leaf clumps for broad_a's middle distance, from the original scan, with
scan_trees.py's own functions (same packages; sits beside it).

    python bake_l1s.py <originals/trees> <work dir> [--clumps 1600] [--grow 1.08]

Writes broad_a_l1s.npz and broad_a_l1s_{color,normal}.webp into the work dir,
for lod_l1n.py --cards. l1 has 420 clumps, l0 760.
"""
import argparse, os, sys, types
import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument('originals'); ap.add_argument('work'); ap.add_argument('--clumps', type=int, default=1600); ap.add_argument('--grow', type=float, default=1.08)
A = ap.parse_args()
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'scan_trees.py')
sys.argv = ['scan_trees', A.originals, A.work]
mod = types.ModuleType('scan_functions'); sys.modules[mod.__name__] = mod   # numba looks its module up by name
st = mod.__dict__
# Everything above the tree table: the functions, without baking the six trees.
exec(compile(open(path, encoding='utf8').read().split('\nTREES = {')[0], path, 'exec'), st)

parts = list(st['load']('tree_small_02').values())[0]; rng = np.random.default_rng(20261222)
fol = [p for p in parts if 'leaves' in p['mat'] and 'dead' not in p['mat']]
base = np.concatenate([p['P'] for p in parts if not any(p is q for q in fol)])
foot = np.array([0, base[:, 1].min(), 0])
low = base[base[:, 1] < foot[1] + .4]; foot[0], foot[2] = low[:, 0].mean(), low[:, 2].mean()
for p in fol: p['P'] = p['P'] - foot; p['tex'] = st['tex'](p['img'])
crown, reach = st['crown_shape'](np.concatenate([p['P'][::7] for p in fol]))
cards = st['Cards'](crown, reach)
# 32 twig pictures at 256 px: about the leaf detail of l0's 512 px on clumps twice as long.
st['clustered']('broad_a_l1s', fol, A.clumps, 32, 256, cards, 1, rng, .12, A.grow)   # --grow up if cover is short of l0
np.savez(os.path.join(A.work, 'broad_a_l1s.npz'), **cards.arrays())
print('LOD broad_a l1s cards: %d leaf triangles' % len(cards.I))
