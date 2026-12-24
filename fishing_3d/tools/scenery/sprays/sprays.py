#!/usr/bin/env python3
"""Leaf sprays for modelled trees: real leaves modelled one by one, photographed
straight on into a texture, and hung as small solid cards on a tree's own twigs.

  Plate   collects leaf and twig polygons in metres (x across, y along the twig,
          z toward the camera) and photographs them: colour with alpha, normal,
          and how much light comes through.
  Atlas   packs the photographs of one plant and writes the two textures.
  Cards   the cards of one tree at one distance: each a small folded, drooping
          sheet that starts on a twig, lit as part of the whole crown.

numpy, opencv-python and Pillow only. Every random number comes from a seed.
"""
import math

import cv2
import numpy as np
from PIL import Image

TAU = 2 * math.pi
UP = np.array((0., 1., 0.))
CUT = .4  # the shader's alpha cut (maps/photoreal/SprayLeaf.gdshader)


def linear(rgb):
    a = np.asarray(rgb, float) / 255.
    return np.where(a > .04045, ((a + .055) / 1.055) ** 2.4, a / 12.92)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a > .0031308, 1.055 * a ** (1 / 2.4) - .055, a * 12.92)


def unit(p):
    p = np.asarray(p, float)
    return p / max(1e-12, np.linalg.norm(p))


def mix(a, b, t):
    return a + (b - a) * t


def along(path, t):
    t = max(0., min(.9999999, t)) * (len(path) - 1)
    i = int(t)
    return mix(path[i], path[i + 1], t - i)


def turn(p, axis, angle):
    """p rotated about a unit axis."""
    c, s = math.cos(angle), math.sin(angle)
    return p * c + np.cross(axis, p) * s + axis * np.dot(axis, p) * (1 - c)


class Plate:
    def __init__(self):
        self.pts, self.col, self.nor, self.thru = [], [], [], []

    def poly(self, pts, colour, normal, through):
        n = unit(normal)
        self.pts.append(np.asarray(pts, float))
        self.col.append(np.asarray(colour, float))
        self.nor.append(-n if n[2] < 0 else n)
        self.thru.append(through)

    def add(self, other, at, basis, shade=1.):
        """Another plate's leaves, turned by a 3x3 basis (columns) and moved."""
        b = np.asarray(basis, float)
        for p, c, n, t in zip(other.pts, other.col, other.nor, other.thru):
            self.poly(p @ b.T + at, c * shade, b @ n, t)

    def twig(self, path, thick, thin, colour):
        path = np.asarray(path, float)
        for i in range(len(path) - 1):
            a, b = path[i], path[i + 1]
            side = unit(np.cross(b - a, (0, 0, 1.)))
            r0 = mix(thick, thin, i / (len(path) - 1)) * .5
            r1 = mix(thick, thin, (i + 1) / (len(path) - 1)) * .5
            # A lit and a shaded side make it round.
            for s, k in ((1, .84), (-1, 1.12)):
                self.poly([a, a + side * s * r0, b + side * s * r1, b], colour * k, (0, 0, 1.) + side * s * .8, 0.)

    def needle(self, base, way, up, long, wide, colour):
        """A flat linear leaf with a pointed tip, one bent polygon."""
        side = unit(np.cross(way, up)) * wide * .5
        tip = base + way * long
        self.poly([base - side * .55, base + way * long * .3 - side, base + way * long * .74 - side * .8, tip,
                   base + way * long * .74 + side * .8, base + way * long * .3 + side, base + side * .55], colour, up, 1.)

    def blade(self, base, way, up, long, wide, outline, colour, fold=.25, curl=.2, rib=1.25, steps=8, gloss=0.):
        """A broad leaf: two halves folded along the midrib, curling to its tip.
        outline(t) gives the half width, 0..1, from the stalk to the tip."""
        way = unit(way)
        side = unit(np.cross(way, up))
        up = unit(np.cross(side, way))
        mid, left, right = [], [], []
        for i in range(steps + 1):
            # Closer steps toward the tip, or a round end shows its corners.
            t = 1 - (1 - i / steps) ** 1.45
            c = base + way * long * t - up * curl * long * t * t
            w = outline(t) * wide * .5
            mid.append(c)
            left.append(c - side * w + up * fold * w)
            right.append(c + side * w + up * fold * w)
        for i in range(steps):
            slope = unit(mid[i + 1] - mid[i])
            for edge, s in ((left, -1), (right, 1)):
                n = np.cross(slope, edge[i + 1] - mid[i + 1] if np.linalg.norm(edge[i + 1] - mid[i + 1]) > 1e-7 else edge[i] - mid[i])
                n = unit(n if np.dot(n, up) > 0 else -n)
                # Side veins: each band between two of them bulges a little.
                bulge = (.5 - (i % 2)) * .20
                self.poly([mid[i], edge[i], edge[i + 1], mid[i + 1]], colour * (1 + .07 * (.5 - i % 2) + gloss * s * .10), n + slope * bulge, 1.)
        for i in range(steps - 1):
            r = side * wide * .018 * (1.2 - i / steps)
            self.poly([mid[i] - r + up * 1e-4, mid[i + 1] - r + up * 1e-4, mid[i + 1] + r + up * 1e-4, mid[i] + r + up * 1e-4], colour * rib, up, .6)

    def photograph(self, width, height, left, bottom, wide, tall, ss=3, deep=.42):
        """RGBA colour (linear), normal xyz and light-through, seen along -z.
        deep: how much darker the leaves at the back stand."""
        w, h = width * ss, height * ss
        col = np.zeros((h, w, 4), np.float32)
        nor = np.zeros((h, w, 4), np.float32)
        order = np.argsort([p[:, 2].mean() for p in self.pts])
        zs = np.array([p[:, 2].mean() for p in self.pts])
        lo, hi = np.quantile(zs, .02), np.quantile(zs, .98)
        for i in order:
            p = self.pts[i]
            xy = np.stack(((p[:, 0] - left) / wide * w, (1 - (p[:, 1] - bottom) / tall) * h), 1)
            q = np.round(xy * 16).astype(np.int32)
            k = 1 - deep * (1 - np.clip((zs[i] - lo) / max(1e-6, hi - lo), 0, 1))
            c, n = self.col[i] * k, self.nor[i]
            cv2.fillPoly(col, [q], (float(c[0]), float(c[1]), float(c[2]), 1.), cv2.LINE_8, 4)
            cv2.fillPoly(nor, [q], (float(n[0]), float(n[1]), float(n[2]), float(self.thru[i])), cv2.LINE_8, 4)
        col = cv2.resize(col, (width, height), interpolation=cv2.INTER_AREA)
        nor = cv2.resize(nor, (width, height), interpolation=cv2.INTER_AREA)
        return col, nor


def bleed(img, alpha):
    """Fills the empty texels with the leaves' own colours, so that far mips
    never mix in black."""
    levels = [(img * alpha[..., None], alpha)]
    while min(levels[-1][1].shape) > 1:
        c, a = levels[-1]
        s = (max(1, a.shape[1] // 2), max(1, a.shape[0] // 2))
        levels.append((cv2.resize(c, s, interpolation=cv2.INTER_AREA).reshape(s[1], s[0], -1), cv2.resize(a, s, interpolation=cv2.INTER_AREA)))
    c, a = levels[-1]
    out = c / np.maximum(a[..., None], 1e-6)
    for c, a in reversed(levels[:-1]):
        out = cv2.resize(out, (a.shape[1], a.shape[0]), interpolation=cv2.INTER_LINEAR).reshape(a.shape[0], a.shape[1], -1)
        k = np.clip(a * 4, 0, 1)[..., None]
        out = out * (1 - k) + c / np.maximum(a[..., None], 1e-6) * k
    return out


class Atlas:
    """Photographs side by side in one square texture. cells: name -> (u, v, du, dv),
    v counted down from the top as in glTF."""

    def __init__(self, size):
        self.size = size
        self.col = np.zeros((size, size, 4), np.float32)
        self.nor = np.zeros((size, size, 4), np.float32)
        self.cells = {}
        self.fill = {}

    def put(self, name, x, y, shot):
        col, nor = shot
        h, w = col.shape[:2]
        # A clear margin: neighbours must not bleed in through the mips.
        m = max(2, w // 128)
        col[:m] = col[-m:] = 0
        col[:, :m] = col[:, -m:] = 0
        self.col[y:y + h, x:x + w] = col
        self.nor[y:y + h, x:x + w] = nor
        s = float(self.size)
        self.cells[name] = (x / s, y / s, w / s, h / s)
        self.fill[name] = float((col[..., 3] > .5).mean())

    def keep(self):
        """The factor that keeps as much leaf over the alpha cut in each mip as
        in the full picture; thin needles would thin out to nothing without it."""
        a = self.col[..., 3].copy()
        want = (a > CUT).mean()
        out = []
        for _ in range(8):
            ranked = np.sort(a.ravel())[::-1]
            at = ranked[min(len(ranked) - 1, int(want * len(ranked)))]
            out.append(round(float(np.clip(CUT / max(at, 1e-3), .6, 4.)), 3))
            a = cv2.resize(a, (max(1, a.shape[1] // 2), max(1, a.shape[0] // 2)), interpolation=cv2.INTER_AREA)
        return out

    def save(self, stem):
        """<stem>_color.webp: sRGB with alpha. <stem>_nt.webp: normal x and y, and
        light-through in blue."""
        a = self.col[..., 3]
        rgb = bleed(self.col[..., :3] / np.maximum(a[..., None], 1e-6), a)
        nt = bleed(self.nor / np.maximum(a[..., None], 1e-6), a)
        n = nt[..., :3] / np.maximum(np.linalg.norm(nt[..., :3], axis=2, keepdims=True), 1e-6)
        im = np.dstack((srgb(rgb), a))
        Image.fromarray(np.round(im * 255).clip(0, 255).astype('u1'), 'RGBA').save(f'{stem}_color.webp', quality=90, alpha_quality=96, method=6, exact=True)
        packed = np.dstack((n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, nt[..., 3]))
        Image.fromarray(np.round(packed * 255).clip(0, 255).astype('u1'), 'RGB').save(f'{stem}_nt.webp', quality=90, method=6)


class Cards:
    """One mesh of leaf cards. Vertex colour: r how open to the sky, g how far it
    swings, b a number of its own, a how much of the colour is kept."""

    def __init__(self):
        self.p, self.n, self.uv, self.c, self.f = [], [], [], [], []
        self.mid, self.area, self.span = [], [], []

    def card(self, base, way, up, wide, long, cell, own, fold=.22, droop=.10, rows=2, swing=1., flip=False, tilt_n=None, narrow=1.):
        """A sheet from `base` along `way`; `up` is roughly its upper side. The
        two halves fold down from the middle and its tip hangs by `droop`."""
        way = unit(way)
        side = np.cross(way, up)
        if np.linalg.norm(side) < 1e-4:
            side = np.cross(way, (1., 0, 0))
        side = unit(side)
        up = unit(np.cross(side, way))
        first = len(self.p)
        u0, v0, du, dv = cell
        for j in range(rows + 1):
            t = j / rows
            c = base + way * long * t + np.array((0, -1., 0)) * droop * long * t * t
            for i, s in enumerate((-1., 0., 1.)):
                k = mix(1., narrow, t)
                self.p.append(c + side * s * wide * .5 * k - up * abs(s) * fold * wide * .5)
                self.n.append(up)
                us = .5 + .5 * s * (-1 if flip else 1) * k
                self.uv.append((u0 + du * us, v0 + dv * (1 - t)))
                self.c.append((1., swing * (.35 + .65 * t), .002 + own * .992, 1.))
        for j in range(rows):
            for i in range(2):
                a = first + j * 3 + i
                self.f += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
        self.span.append((first, len(self.p)))
        self.mid.append(base + way * long * .5 - UP * droop * long * .25)
        self.area.append(wide * long)

    def drape(self, top, side, face, wide, long, cell, own, curl=0., rows=3, flip=False):
        """A curtain hanging from `top`, spread along `side`, looking to `face`:
        gathered a little across, and bellied by `curl` on its way down."""
        first = len(self.p)
        u0, v0, du, dv = cell
        flat = np.array((side[0], 0, side[2]))
        side = unit(flat) if np.linalg.norm(flat) > .05 else np.array((1., 0, 0))
        for j in range(rows + 1):
            t = j / rows
            for i, s in enumerate((-1., 0., 1.)):
                self.p.append(top + side * s * wide * .5 - UP * long * t + face * wide * (.22 * (1 - abs(s)) + curl * math.sin(t * 2.6)))
                self.n.append(unit(face + side * s * .5))
                self.uv.append((u0 + du * (.5 + .5 * s * (-1 if flip else 1)), v0 + dv * t))
                self.c.append((1., t, .002 + own * .992, 1.))
        for j in range(rows):
            for i in range(2):
                a = first + j * 3 + i
                self.f += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
        self.span.append((first, len(self.p)))
        self.mid.append(top - UP * long * .5)
        self.area.append(wide * long)

    def finish(self, centre, radii, seen, out=.55, lift=.35, flat=.45):
        """Lights the crown as one volume. centre, radii: its ellipsoid; seen: an
        Openness built from the whole crown (all distances share one)."""
        if not self.p:
            return self
        self.p, self.n, self.uv = np.array(self.p), np.array(self.n), np.array(self.uv)
        self.c, self.f = np.array(self.c), np.array(self.f)
        o = (self.p - centre) / np.asarray(radii)
        o /= np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-6)
        card = np.where((self.n * (o + UP * .6)).sum(1, keepdims=True) < 0, -self.n, self.n)
        n = o * out + UP * lift + card * flat
        self.n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
        open_ = seen.at(np.array(self.mid))
        for (a, b), k in zip(self.span, open_):
            self.c[a:b, 0] = k
        return self


class Openness:
    """How much of the sky a place in the crown sees through the other leaves."""
    STEP = .4

    def __init__(self, mids, areas, thick=1.):
        self.low = mids.min(0) - 1.5
        dims = np.ceil((mids.max(0) + 1.5 - self.low) / self.STEP).astype(int) + 1
        grid = np.zeros(dims)
        ix = ((mids - self.low) / self.STEP).astype(int)
        np.add.at(grid, tuple(ix.T), np.asarray(areas) * thick / self.STEP ** 3)
        for axis in range(3):
            grid = (np.roll(grid, 1, axis) + 2 * grid + np.roll(grid, -1, axis)) / 4
        self.grid = grid
        rays = [(0, 1, 0)] + [(math.cos(a) * .7, .72, math.sin(a) * .7) for a in np.arange(6) * TAU / 6]
        rays += [(math.cos(a), .18, math.sin(a)) for a in (np.arange(6) + .5) * TAU / 6]
        self.rays = [unit(r) for r in rays]

    def at(self, p):
        total = np.zeros(len(p))
        for i, ray in enumerate(self.rays):
            lost = np.zeros(len(p))
            for k in range(1, 26):
                q = ((p + ray * self.STEP * k - self.low) / self.STEP).astype(int)
                ok = np.all((q >= 0) & (q < self.grid.shape), axis=1)
                lost[ok] += self.grid[tuple(q[ok].T)] * self.STEP
            total += np.exp(-lost * .5) * (1.3 if i < 7 else .8)
        return np.clip(total / (7 * 1.3 + 6 * .8), 0, 1)
