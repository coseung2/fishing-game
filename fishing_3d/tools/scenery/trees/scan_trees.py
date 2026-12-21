"""Photoscanned trees to game trees, step 1 of 2 (numpy + numba, no Blender).

Poly Haven's CC0 trees are millions of triangles because every needle and leaf
is geometry, but each tree is a few twig models placed hundreds of times. This
script finds those placements again, photographs each twig into an atlas
(colour + cut-out, normal) and writes small bent twig sprays on the scanned
tree's own branches. The skeleton, density and silhouette stay the scan's.

    python scan_trees.py <originals/trees> <work dir>

Step 2 (assemble.py, Blender) simplifies the scanned bark and writes the GLBs.
"""
import glob, json, os, sys
import numpy as np
from numba import njit
from PIL import Image
from sklearn.cluster import MiniBatchKMeans

SRC, OUT = sys.argv[1], sys.argv[2]
ONLY = sys.argv[3:]
os.makedirs(OUT, exist_ok=True)
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def load(tree):
    f = glob.glob(os.path.join(SRC, tree, '*.gltf'))[0]
    g = json.load(open(f))
    raw = np.memmap(os.path.join(SRC, tree, g['buffers'][0]['uri']), dtype=np.uint8, mode='r')

    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; n = NC[a['type']]
        r = np.frombuffer(raw, dtype=np.dtype(CT[a['componentType']]), count=a['count']*n,
                          offset=v.get('byteOffset', 0)+a.get('byteOffset', 0))
        return np.array(r.reshape(-1, n) if n > 1 else r)
    out = {}
    for node in g['nodes']:
        if 'mesh' not in node: continue
        parts = []
        for p in g['meshes'][node['mesh']]['primitives']:
            at = p['attributes']
            m = g['materials'][p['material']]
            pbr = m.get('pbrMetallicRoughness', {})
            tex = pbr.get('baseColorTexture')
            img = g['images'][g['textures'][tex['index']]['source']]['uri'] if tex else None
            parts.append(dict(mat=m['name'], P=acc(at['POSITION']).astype(np.float64), N=acc(at['NORMAL']),
                              U=acc(at['TEXCOORD_0']) if 'TEXCOORD_0' in at else None,
                              I=acc(p['indices']).reshape(-1, 3).astype(np.int64),
                              img=os.path.join(SRC, tree, img) if img else None))
        out[node['name']] = parts
    return out


def segment(U, W=10):
    """Splits a joined twig mesh into its repeated blocks by their UV sequence."""
    k = np.round(U*65535).astype(np.int64); h = k[:, 0]*70001+k[:, 1]; n = len(h)
    H = np.zeros(n-W+1, dtype=np.int64)
    for j in range(W): H = H*1000003+h[j:n-W+1+j]
    order = np.argsort(H, kind='stable'); Hs = H[order]
    tpl, blocks, i = {}, [], 0
    while i < n-W:
        s = H[i]
        if s not in tpl:
            a, b = np.searchsorted(Hs, s, 'left'), np.searchsorted(Hs, s, 'right')
            o = np.sort(order[a:b]); later = o[o > i]
            if len(later) == 0:
                L = 1
                while i+L < n-W and H[i+L] not in tpl and L < 20000: L += 1
            else:
                L = int(np.diff(o).min())
                for j in later[:60]:
                    m = min(L, n-j); d = np.flatnonzero(h[i:i+m] != h[j:j+m])
                    L = min(L, int(d[0]) if len(d) else m)
            tpl[s] = (len(tpl), max(L, 1))
        blocks.append((tpl[s][0], i)); i += tpl[s][1]
    return [L for _, L in sorted(tpl.values())], blocks


@njit(cache=True)
def raster(X, Y, Z, NX, NY, NZ, U, V, I, S, tex, col, nor, zb):
    th, tw = tex.shape[0], tex.shape[1]
    for t in range(I.shape[0]):
        a, b, c = I[t, 0], I[t, 1], I[t, 2]
        x0, y0, x1, y1, x2, y2 = X[a], Y[a], X[b], Y[b], X[c], Y[c]
        ar = (x1-x0)*(y2-y0)-(x2-x0)*(y1-y0)
        if abs(ar) < 1e-9: continue
        lo_x = max(0, int(np.floor(min(x0, x1, x2)))); hi_x = min(S-1, int(np.ceil(max(x0, x1, x2))))
        lo_y = max(0, int(np.floor(min(y0, y1, y2)))); hi_y = min(S-1, int(np.ceil(max(y0, y1, y2))))
        for py in range(lo_y, hi_y+1):
            for px in range(lo_x, hi_x+1):
                fx, fy = px+.5, py+.5
                w0 = ((x1-fx)*(y2-fy)-(x2-fx)*(y1-fy))/ar
                w1 = ((x2-fx)*(y0-fy)-(x0-fx)*(y2-fy))/ar
                w2 = 1.0-w0-w1
                if w0 < -.001 or w1 < -.001 or w2 < -.001: continue
                z = w0*Z[a]+w1*Z[b]+w2*Z[c]
                if z <= zb[py, px]: continue
                zb[py, px] = z
                u = w0*U[a]+w1*U[b]+w2*U[c]; v = w0*V[a]+w1*V[b]+w2*V[c]
                tx = int(u*tw) % tw; ty = int(v*th) % th
                for k in range(3): col[py, px, k] = tex[ty, tx, k]
                nx = w0*NX[a]+w1*NX[b]+w2*NX[c]; ny = w0*NY[a]+w1*NY[b]+w2*NY[c]; nz = w0*NZ[a]+w1*NZ[b]+w2*NZ[c]
                if nz < 0: nx, ny, nz = -nx, -ny, -nz
                l = (nx*nx+ny*ny+nz*nz)**.5+1e-9
                nor[py, px, 0] = nx/l; nor[py, px, 1] = ny/l; nor[py, px, 2] = nz/l


def photograph(parts, frame, centre, half, size, ss=3, deep=0.0):
    """Orthographic picture of parts along frame's third axis: RGBA and normal."""
    S = size*ss
    col = np.zeros((S, S, 3), np.float32); nor = np.zeros((S, S, 3), np.float32); zb = np.full((S, S), -1e9)
    for P, N, U, I, tex in parts:
        q = (P-centre)@frame.T; m = N@frame.T
        raster((q[:, 0]/half[0]*.5+.5)*S, (.5-q[:, 1]/half[1]*.5)*S, q[:, 2], m[:, 0], m[:, 1], m[:, 2],
               U[:, 0].astype(np.float64), U[:, 1].astype(np.float64), I, S, tex, col, nor, zb)
    hit = (zb > -1e8).astype(np.float32)
    # What lies deeper in the clump sits in its shade: baked in, that contrast
    # outlives the small mips a far tree is drawn from.
    if deep:
        z = zb[hit > 0]
        if len(z):
            lo, hi = np.percentile(z, 4), np.percentile(z, 96); k = np.clip((zb-lo)/(hi-lo+1e-6), 0, 1)
            col *= (1-deep+deep*1.25*k**.8)[..., None]
    def down(a): return a.reshape(size, ss, size, ss, -1).mean((1, 3))
    a = down(hit[..., None]); w = np.maximum(a, 1e-4)
    rgb, n = down(col)/w, down(nor)/w
    n /= np.linalg.norm(n, axis=2, keepdims=True)+1e-6
    return np.where(a > 0, rgb, 0), np.where(a > 0, n, 0), a[..., 0]


def bleed(rgb, a, steps=48):
    """Runs leaf colour out into the transparent texels so mips stay clean."""
    import cv2
    out, w = rgb*(a[..., None] > .02), (a > .02).astype(np.float32)
    acc, k = out.copy(), w.copy()
    for s in (2, 4, 8, 16, 32, 64):
        b = cv2.blur(out, (s*2+1, s*2+1)); bw = cv2.blur(w, (s*2+1, s*2+1))
        fill = (k < .5) & (bw > 1e-4)
        acc[fill] = b[fill]/bw[fill][:, None]; k[fill] = 1
    acc[k < .5] = out[w > 0].mean(0)
    return acc


def pca(P):
    c = P.mean(0); s = np.linalg.svd((P-c)[::max(1, len(P)//4000)], full_matrices=False)[2]
    if np.linalg.det(s) < 0: s[2] *= -1
    q = (P-c)@s.T
    lo, hi = np.percentile(q, .2, 0), np.percentile(q, 99.8, 0)
    return s, c+((lo+hi)/2)@s, (hi-lo)/2*1.04+1e-3


class Atlas:
    def __init__(self, cols, rows, tile):
        self.c, self.r, self.t, self.n = cols, rows, tile, 0
        self.col = np.zeros((rows*tile, cols*tile, 3), np.float32); self.nor = np.zeros_like(self.col)
        self.a = np.zeros((rows*tile, cols*tile), np.float32)

    def add(self, pic):
        i = self.n; self.n += 1; assert i < self.c*self.r
        x, y, t, pad = (i % self.c)*self.t, (i//self.c)*self.t, self.t, 4
        import cv2
        for dst, src in ((self.col, pic[0]), (self.nor, pic[1]), (self.a, pic[2])):
            dst[y+pad:y+t-pad, x+pad:x+t-pad] = cv2.resize(src.astype(np.float32), (t-2*pad, t-2*pad), interpolation=cv2.INTER_AREA)
        W, H = self.c*t, self.r*t
        return ((x+pad)/W, (y+pad)/H, (x+t-pad)/W, (y+t-pad)/H)

    def strip(self, row, colour, normal):
        """The last row carries the bark, lying along the trunk, so a far tree
        is one surface and one draw."""
        import cv2
        y, t, w = row*self.t, self.t, self.c*self.t; k = w//(t*2)
        for dst, src in ((self.col, colour), (self.nor, normal)):
            a = np.rot90(cv2.resize(src, (t, t*2), interpolation=cv2.INTER_AREA))
            dst[y:y+t] = np.tile(a, (1, k+1, 1))[:, :w]
        self.a[y:y+t] = 1

    def save(self, path):
        rgb = bleed(self.col, self.a); n = bleed(self.nor, self.a)
        n = n/(np.linalg.norm(n, axis=2, keepdims=True)+1e-6)
        out = np.dstack([rgb*255, self.a*255]).clip(0, 255).astype(np.uint8)
        Image.fromarray(out, 'RGBA').save(path+'_color.webp', quality=92, alpha_quality=95, exact=True)
        Image.fromarray(((n*.5+.5)*255).clip(0, 255).astype(np.uint8)).save(path+'_normal.webp', quality=94)


class Cards:
    """Twig sprays: each a pair of bent strips through the twig's own axis."""
    def __init__(self, crown, reach):
        self.P, self.N, self.T, self.U, self.C, self.I = [], [], [], [], [], []
        self.crown, self.reach, self.n = crown, reach, 0

    def strip(self, c, ax, ay, hx, hy, uv, rnd, bend, seg):
        n = np.cross(ax, ay); n /= np.linalg.norm(n)+1e-9
        out = c-self.crown; out[1] = max(out[1]*.55, 0); out = out/(np.linalg.norm(out)+1e-6)
        r = np.hypot(c[0]-self.crown[0], c[2]-self.crown[2])
        ao = np.clip(.42+.62*(r/max(self.reach(c[1]), .3)), .4, 1.0)
        for s in range(seg+1):
            f = s/seg
            drop = -bend*hx*(2*f-1)**2
            for e in (0, 1):
                p = c+ax*hx*(2*f-1)+ay*hy*(1-2*e)+n*drop
                nn = out*.72+n*np.sign(n@out+1e-6)*.28+np.array([0, .34, 0])
                self.P.append(p); self.N.append(nn/np.linalg.norm(nn)); self.T.append(ax/np.linalg.norm(ax))
                self.U.append((uv[0]+(uv[2]-uv[0])*f, uv[1]+(uv[3]-uv[1])*e))
                self.C.append((ao, min(1.0, r/4.0), rnd))
        for s in range(seg):
            b = self.n+s*2
            self.I += [(b, b+2, b+1), (b+1, b+2, b+3)]
        self.n += (seg+1)*2

    def arrays(self):
        return {k: np.array(getattr(self, k), np.float32 if k != 'I' else np.int32) for k in 'PNTUCI'}


def crown_shape(P):
    ys = P[:, 1]; axis = np.array([P[:, 0].mean(), ys.mean(), P[:, 2].mean()])
    r = np.hypot(P[:, 0]-axis[0], P[:, 2]-axis[2]); bins = np.linspace(ys.min(), ys.max()+1e-6, 14)
    k = np.digitize(ys, bins)-1; q = np.array([np.percentile(r[k == i], 92) if (k == i).sum() > 8 else np.nan for i in range(13)])
    q = np.where(np.isnan(q), np.nanmean(q), q); mid = (bins[1:]+bins[:-1])/2
    return axis, lambda y: float(np.interp(y, mid, q))


def pieces(P, I):
    """Per triangle, the size of the loose branch it belongs to."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    _, w = np.unique(np.round(P, 4), axis=0, return_inverse=True); w = w.ravel(); T = w[I]; n = w.max()+1
    e = np.concatenate([T[:, [0, 1]], T[:, [1, 2]]])
    _, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), directed=False)
    v = lab[w]; lo = np.full((lab.max()+1, 3), 1e9); hi = -lo
    np.minimum.at(lo, v, P); np.maximum.at(hi, v, P)
    return np.linalg.norm(hi-lo, axis=1)[v[I[:, 0]]].astype(np.float32)


def tex(path): return np.asarray(Image.open(path).convert('RGB'), np.float32)/255.


def clustered(name, foliage, count, exemplars, tile, cards, seg, rng, bend=.12, grow=1.08, bark=None):
    """Groups foliage into count clumps; exemplars of them are photographed from
    two sides and every clump wears the exemplar closest to its proportions."""
    tris = []
    for k, f in enumerate(foliage):
        c = f['P'][f['I']].mean(1); tris.append(np.column_stack([c, np.full(len(c), k), np.arange(len(c))]))
    tris = np.concatenate(tris)
    sub = tris[rng.choice(len(tris), min(len(tris), 60000), replace=False), :3]
    km = MiniBatchKMeans(count, random_state=7, n_init=3, batch_size=4096).fit(sub)
    lab = km.predict(tris[:, :3])
    order = np.argsort(lab, kind='stable'); tris, lab = tris[order], lab[order]
    cut = np.searchsorted(lab, np.arange(count+1))
    frames, weight = [], []
    for i in range(count):
        g = tris[cut[i]:cut[i+1], :3]
        frames.append(pca(g) if len(g) > 12 else None); weight.append(len(g))
    good = [i for i in np.argsort(weight)[::-1][:max(exemplars*3, 1)] if frames[i] is not None]
    pick = [good[j] for j in np.linspace(0, len(good)-1, exemplars).astype(int)]
    rows = int(np.ceil(exemplars*2/8)); at = Atlas(8, rows+(1 if bark else 0), tile); tiles = []
    if bark: at.strip(rows, *bark)
    for i in pick:
        fr, ce, ha = frames[i]; ha = ha*grow+.03; g = tris[cut[i]:cut[i+1]]
        parts = []
        for k, f in enumerate(foliage):
            sel = g[g[:, 3] == k][:, 4].astype(int)
            if len(sel): parts.append((f['P'], f['N'].astype(np.float64), f['U'], f['I'][sel], f['tex']))
        a = at.add(photograph(parts, fr, ce, ha[:2], tile, 2, .72))
        f2 = np.array([fr[0], fr[2], -fr[1]])
        b = at.add(photograph(parts, f2, ce, ha[[0, 2]], tile, 2, .72))
        tiles.append((ha, a, b))
    for i in range(count):
        if frames[i] is None: continue
        fr, ce, ha = frames[i]; ha = ha*grow+.03
        j = pick.index(i) if i in pick else int(np.argmin([np.abs(np.log(t[0]/ha)).sum()+rng.random()*.25 for t in tiles]))
        fl = 1 if i in pick else rng.choice([-1, 1]); rnd = rng.random()
        cards.strip(ce, fr[0]*fl, fr[1], ha[0], ha[1], tiles[j][1], rnd, bend, seg)
        cards.strip(ce, fr[0]*fl, fr[2], ha[0], ha[2], tiles[j][2], rnd, bend, seg)
    at.save(os.path.join(OUT, name))


def templated(name, foliage, cards, tile, rng):
    """Conifers: every scanned twig instance becomes one spray of its model."""
    f = foliage[0]; L, B = segment(f['U']); first = {}
    for b, i in B: first.setdefault(b, i)
    use = [b for b in range(len(L)) if L[b] > 60]
    at = Atlas(4, int(np.ceil(len(use)*2/4)), tile); info = {}
    top = f['I'].max(1)
    for b in use:
        i = first[b]; P = f['P'][i:i+L[b]]; fr, ce, ha = pca(P)
        sel = f['I'][(f['I'].min(1) >= i) & (top < i+L[b])]
        part = [(f['P'], f['N'].astype(np.float64), f['U'], sel, f['tex'])]
        a = at.add(photograph(part, fr, ce, ha[:2], tile, 3, .4)); f2 = np.array([fr[0], fr[2], -fr[1]])
        info[b] = (P, fr, ce, ha, a, at.add(photograph(part, f2, ce, ha[[0, 2]], tile, 3, .4)))
    worst, bent = 0, 0
    for b, i in B:
        if b not in info: continue
        P, fr, ce, ha, a, a2 = info[b]; Q = f['P'][i:i+L[b]]
        if len(Q) < L[b]: continue
        p, q = P-P.mean(0), Q-Q.mean(0); st = max(1, len(p)//400)
        u, s, vt = np.linalg.svd(p[::st].T@q[::st]); d = np.sign(np.linalg.det(u@vt)); u[:, -1] *= d; s[-1] *= d
        R = u@vt; k = s.sum()/(p[::st]**2).sum()
        off = float(np.abs(p[::st]@R*k-q[::st]).max()); rnd = rng.random()
        c = (ce-P.mean(0))@R*k+Q.mean(0); ax, ay, az = fr@R; h = ha*k
        if off > .12*np.ptp(q, axis=0).max():
            # A leader shoot bent along its branch: lay the spray on the shoot itself.
            f2, c, h = pca(Q); bent += 1
            ax, ay, az = [v*np.sign(v@w+1e-9) for v, w in zip(f2, (ax, ay, az))]
        else: worst = max(worst, off)
        cards.strip(c, ax, ay, h[0], h[1], a, rnd, .1, 1)
        cards.strip(c, ax, az, h[0], h[2], a2, rnd, .1, 1)
    at.save(os.path.join(OUT, name)); print('  twig fit error max %.3f m, models %d, sprays %d (%d bent)' % (worst, len(use), len(B), bent))


TREES = {  # id: (scan, node index, foliage materials, kind)
    'fir_a': ('fir_tree_01', 0, ['twig'], 'conifer'), 'fir_b': ('fir_tree_01', 1, ['twig'], 'conifer'),
    'pine_a': ('pine_sapling_medium', 0, ['twig'], 'conifer'), 'pine_b': ('pine_sapling_medium', 1, ['twig'], 'conifer'),
    'broad_a': ('tree_small_02', 0, ['leaves'], 'broad'), 'broad_b': ('island_tree_01', 0, ['leaves', 'branches'], 'broad'),
}
for id, (scan, idx, keys, kind) in TREES.items():
    if ONLY and id not in ONLY: continue
    parts = list(load(scan).values())[idx]; rng = np.random.default_rng(20261222)
    fol = [p for p in parts if any(k in p['mat'] for k in keys) and 'dead' not in p['mat']]
    bark = [p for p in parts if not any(p is q for q in fol)]
    base = np.concatenate([p['P'] for p in bark]); foot = np.array([0, base[:, 1].min(), 0])
    low = base[base[:, 1] < foot[1]+.4]; foot[0], foot[2] = low[:, 0].mean(), low[:, 2].mean()
    for p in parts: p['P'] = p['P']-foot
    for p in fol: p['tex'] = tex(p['img'])
    crown, reach = crown_shape(np.concatenate([p['P'][::7] for p in fol]))
    save = {}
    c0 = Cards(crown, reach)
    if kind == 'conifer': templated(id+'_l0', fol, c0, 512, rng)
    else: clustered(id+'_l0', fol, 760, 16, 512, c0, 2, rng)
    main = next((p for p in bark if 'trunk' in p['mat']), bark[0]); bt = (tex(main['img']), tex(main['img'].replace('_diff_', '_nor_gl_'))*2-1)
    c1 = Cards(crown, reach); clustered(id+'_l1', fol, 520 if kind == 'conifer' else 420, 24, 256, c1, 1, rng, bark=bt)
    c2 = Cards(crown, reach); clustered(id+'_l2', fol, 120 if kind == 'conifer' else 100, 20, 256, c2, 1, rng, .15, 1.06, bark=bt)
    # The hills' tree, for hundreds of metres off.
    c3 = Cards(crown, reach); clustered(id+'_l3', fol, 34, 12, 128, c3, 1, rng, .2, 1.1, bark=bt)
    for l, c in enumerate((c0, c1, c2, c3)):
        for k, v in c.arrays().items(): save['l%d_%s' % (l, k)] = v
    save['bark_names'] = np.array([p['mat'] for p in bark])
    for i, p in enumerate(bark):
        save['b%d_P' % i], save['b%d_N' % i], save['b%d_I' % i] = p['P'].astype(np.float32), p['N'], p['I'].astype(np.int32)
        save['b%d_E' % i] = pieces(p['P'], p['I'])
        save['b%d_U' % i] = p['U'] if p['U'] is not None else np.zeros((len(p['P']), 2), np.float32)
    save['bark_images'] = np.array([p['img'] or '' for p in bark])
    np.savez(os.path.join(OUT, id+'.npz'), **save)
    print(id, 'height %.1f' % base[:, 1].max(), 'foliage tris', [len(c.I) for c in (c0, c1, c2, c3)], 'bark tris', [(p['mat'], len(p['I'])) for p in bark], flush=True)
