#!/usr/bin/env python3
"""Photographs the bayou's leaves: bald cypress sprays needle by needle, water
oak twigs leaf by leaf and hanging Spanish moss strand by strand. Sizes in
metres, after UF/IFAS ST620 (Taxodium distichum) and the notes in
docs/references/cypress_bayou.md. No photograph is used.

  python tools/scenery/cypress/trees/leaves.py [--out DIR] [--sheet PNG]
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(HOME / 'tools/scenery/sprays'))
from sprays import Atlas, Plate, TAU, along, linear, mix, srgb, turn, unit  # noqa: E402

OUT = HOME / 'assets/photoreal/cypress/trees'
SEED = 184913
Z = np.array((0, 0, 1.))
# Width and height of the cards the photographs are made for.
NEAR = {'cypress': (.62, .62), 'oak': (.56, .56)}
FAR = {'cypress': (1.5, 1.5), 'oak': (1.4, 1.4)}
MOSS = (.46, 1.38)
TWIG = linear((104, 74, 54))
TWIG_OAK = linear((96, 84, 72))


def cypress_shoot(plate, rng, base, way, long, green):
    """One shed-together shoot, 6-14 cm: needles 7-13 mm in two flat ranks,
    with the daylight showing between them."""
    R = rng.uniform
    up = unit(Z + np.array((R(-.75, .75), R(-.75, .75), 0)))
    side = unit(np.cross(way, up))
    up = unit(np.cross(side, way))
    hang = R(.05, .55)
    bend = R(-.22, .22)
    path = [base + way * long * t - np.array((0, 1., 0)) * hang * long * t * t + side * bend * long * t * t for t in (0, .33, .66, 1.)]
    plate.twig(path, .0013, .0005, green * np.array((1.25, 1.02, .8)))
    n = int(long / .0030)
    lift = R(-.12, .22)
    for i in range(n):
        t = (i + .5) / n
        at = along(path, t)
        fwd = unit(along(path, t + .05) - along(path, t - .05))
        size = R(.0080, .0125) * min(1., .45 + 3.2 * t, .22 + 1.7 * (1 - t))
        for s in (-1, 1):
            lean = .42 + .5 * t + R(-.09, .09)
            d = unit(side * s + fwd * lean + up * (lift + R(-.12, .12)))
            plate.needle(at, d, unit(up - side * s * .42), size, .00140, green * (.86 + .28 * rng.random()) * mix(.94, 1.12, t))


def cypress_spray(rng, wide=.62, tall=.62):
    """The end of a branchlet: a thin twig, a few side twigs, shoots along all."""
    R = rng.uniform
    p = Plate()
    old, young = linear((72, 96, 48)), linear((122, 144, 78))
    ph = R(0, TAU)
    spine = [np.array((.018 * (math.sin(i * .42 + ph) - math.sin(ph)), tall * .93 * i / 12, .012 * math.sin(i * .5))) for i in range(13)]
    p.twig(spine, .0042, .0012, TWIG)
    twigs = [(spine, 1.)]
    n = rng.randint(9, 11)
    for i in range(n):
        t = .05 + .80 * (i + R(-.2, .2)) / n
        s = -1 if i % 2 else 1
        d = unit(np.array((s * R(.62, 1.), R(.55, 1.05), R(-.75, .75))))
        length = min(wide * .46 / abs(d[0]), tall * .46) * (1 - .55 * t) * R(.62, 1.)
        a = along(spine, t)
        q = [a + d * length * k + np.array((0, -.22 * length * k * k, 0)) for k in (0, .25, .5, .75, 1.)]
        p.twig(q, .0024, .0008, TWIG)
        twigs.append((q, .8))
    for path, size in twigs:
        length = sum(np.linalg.norm(path[i + 1] - path[i]) for i in range(len(path) - 1))
        count = max(6, int(length / .0125))
        own = rng.random()
        for k in range(count + 1):
            t = .05 + .95 * k / count
            at = along(path, t)
            fwd = unit(along(path, t + .06) - along(path, t - .06))
            side = unit(np.cross(fwd, Z)) * (-1 if k % 2 else 1)
            last = k == count
            d = fwd if last else unit(side * R(.50, .92) + fwd * R(.62, 1.05) + Z * R(-.5, .5))
            green = mix(old, young, np.clip(.30 + .32 * own + .30 * t + R(-.22, .22), 0, 1))
            cypress_shoot(p, rng, at + Z * R(-.02, .02), d, R(.060, .125) * size * (1.1 - .35 * t), green * R(.70, 1.2))
    return p


def spatula(t):
    """Water oak: narrow at the stalk, widest near the round tip, shallow lobes."""
    w = .16 + .84 * np.clip((t - .10) / .62, 0, 1) ** 1.7
    end = math.sqrt(max(0., 1 - max(0., (t - .76) / .24) ** 2))
    return w * end * (1 - .07 * math.cos(t * 19)) if t > .04 else .06


def oak_spray(rng, wide=.56, tall=.56):
    R = rng.uniform
    p = Plate()
    old, young = linear((58, 84, 38)), linear((104, 128, 58))
    ph = R(0, TAU)
    spine = [np.array((.020 * (math.sin(i * .5 + ph) - math.sin(ph)), tall * .86 * i / 12, .014 * math.sin(i * .45))) for i in range(13)]
    p.twig(spine, .0052, .0018, TWIG_OAK)
    twigs = [spine]
    n = rng.randint(6, 7)
    for i in range(n):
        t = .08 + .74 * i / n
        s = -1 if i % 2 else 1
        d = unit(np.array((s * R(.72, 1.), R(.45, .95), R(-.5, .5))))
        length = min(wide * .40 / abs(d[0]), tall * .40) * (1 - .45 * t) * R(.8, 1.)
        a = along(spine, t)
        q = [a, a + d * length * .5, a + d * length + np.array((0, .02, 0))]
        p.twig(q, .003, .0013, TWIG_OAK)
        twigs.append(q)
    for path in twigs:
        length = sum(np.linalg.norm(path[i + 1] - path[i]) for i in range(len(path) - 1))
        count = max(5, int(length / .0125))
        for k in range(count + 4):
            # The leaves crowd toward the ends of the twigs.
            t = min(1., .12 + .88 * (k / count) ** .8)
            at = along(path, t)
            fwd = unit(along(path, t + .06) - along(path, t - .06))
            a = k * 2.4 + R(-.3, .3)
            side = unit(np.cross(fwd, Z))
            d = unit(fwd * R(.35, .95) + (side * math.cos(a) + Z * math.sin(a) * .7) * R(.7, 1.))
            up = unit(Z + np.array((R(-.55, .55), R(-.2, .7), 0)))
            c = mix(old, young, np.clip(rng.random() * .75 + .25 * t * rng.random(), 0, 1))
            size = R(.040, .084) * (.75 if k > count else 1.)
            p.blade(at, d, up, size, size * R(.36, .46), spatula, c, fold=R(.1, .5), curl=R(-.05, .35), steps=15)
    return p


def bough(rng, sprays, wide, tall, size, layers, spread):
    """A whole leafy branch end for the distance: the same sprays set along a
    branching twig, photographed together."""
    R = rng.uniform
    p = Plate()
    spine = [np.array((R(-.03, .03) * (i > 0), tall * .70 * i / 4, .03 * math.sin(i * 1.4))) for i in range(5)]
    p.twig(spine, .016, .004, TWIG)
    slots = []
    for i in range(layers):
        t = .02 + .86 * i / layers
        s = -1 if i % 2 else 1
        d = unit(np.array((s * R(.7, 1.), R(.35, .85), R(-.4, .4))))
        arm = (wide * .5 - size * .55) * (1 - .55 * t) * R(.7, 1.05)
        a = along(spine, t)
        b = a + d * max(.05, arm)
        p.twig([a, mix(a, b, .5), b], .008, .003, TWIG)
        for k in (.12, .42, .72, 1.)[:4 if arm > size * .5 else 2]:
            slots.append((mix(a, b, k), unit(d * mix(.5, 1., k) + np.array((R(-.4, .4), R(.0, .6), 0)))))
    for k in (.3, .5, .7, .85, 1.):
        slots.append((along(spine, k), unit(np.array((R(-.3, .3), 1., R(-.2, .2))))))
    for at, d in slots:
        up = unit(Z + np.array((R(-spread, spread), R(-spread, spread), 0)))
        side = unit(np.cross(d, up))
        up = unit(np.cross(side, d))
        k = R(.52, .76)
        p.add(rng.choice(sprays), at + Z * R(-.16, .16), np.stack((side, d, up), 1) * k, R(.62, 1.24))
    return p


def moss_drape(rng, wide, tall):
    """Tillandsia usneoides cell: separate grey-green strands in loose clumps,
    kept inside the cell with transparent margins so a card never shows a cut
    edge. Each strand varies along its length and carries broken curls."""
    R = rng.uniform
    p = Plate()
    dull, pale = linear((72, 78, 62)), linear((108, 114, 94))
    locks = rng.randint(3, 4)
    centres = []
    xmax, xmin = .36 * wide, -.36 * wide
    top0 = tall - .055
    for lock in range(locks):
        cx = ((lock + .5) / locks - .5) * .58 * wide + R(-.02, .02) * wide
        centres.append(cx)
        spread = R(.045, .072) * wide
        reach = R(.58, .98)
        strands = rng.randint(11, 16)
        # Twisted crown over the limb, well inside the cell margin.
        for w in range(2):
            ya = top0 - w * .030
            wrap = []
            for k in range(13):
                t = k / 12.
                x0 = max(xmin, cx - .72 * spread)
                x1 = min(xmax, cx + .72 * spread)
                wrap.append(np.array((mix(x0, x1, t), ya - .019 * math.sin(t * math.pi * 3 + w * 1.2) + .005 * math.sin(t * 17 + w),
                                      .022 * math.sin(t * math.pi * 2 + w * 1.7))))
            p.twig(wrap, R(.0025, .0033), .0019, mix(dull, pale, R(.3, .65)) * R(.75, 1.15))
        for i in range(strands):
            x0 = cx + rng.gauss(0, spread)
            x0 = max(xmin, min(xmax, x0))
            long = tall * .88 * min(1., reach * R(.55, 1.0) + (R(0, .12) if rng.random() < .22 else 0.))
            lean = R(-.06, .06) * wide
            x1 = max(xmin, min(xmax, x0 + lean))
            ph, ph2 = R(0, TAU), R(0, TAU)
            z = R(-.045, .045)
            steps = max(8, int(long / .026))
            path = []
            for k in range(steps + 1):
                t = k / steps
                y = top0 - long * t
                taper = 1. - .28 * t
                x = x0 + (x1 - x0) * t ** 1.3 + (.010 * math.sin(t * 7.5 + ph) + .007 * math.sin(t * 15.0 + ph2)) * taper * min(1, t * 4)
                path.append(np.array((max(xmin, min(xmax, x)), y, z + .014 * math.sin(t * 6.3 + ph2) * taper)))
            c = mix(dull, pale, np.clip(rng.gauss(.42, .23) + z * 5, 0, 1))
            thick = R(.0016, .0025)
            # Piecewise strand tone: .6 to 1.3x along the same hanging lock.
            gate = [R(.60, 1.30) for _ in range(3)]
            gate[1] = max(.60, min(1.30, gate[0] * R(.78, 1.22)))
            gate[2] = max(.60, min(1.30, gate[1] * R(.78, 1.22)))
            for g in range(3):
                k0 = steps * g // 3
                k1 = steps * (g + 1) // 3
                if k1 > k0:
                    p.twig(path[k0:min(len(path), k1 + 1)], thick, thick * .62, c * gate[g])
            for k in range(1, steps + 1):
                a = along(path, (k - rng.random()) / steps)
                way = unit(np.array((R(-1.2, 1.2), R(-1.2, .15), R(-.40, .40))))
                leaf = R(.008, .020)
                bend = np.array((R(-.55, .55), -.5, 0)) * leaf
                q = [a, a + way * leaf * .5 + bend * .15, a + way * leaf * .92 + bend * .6]
                p.twig(q, .0015, .0008, c * R(.62, 1.30))
    # A few wandering strands bind neighbouring locks into a clump.
    for _ in range(max(1, locks)):
        l = rng.randrange(max(1, len(centres) - 1))
        xa, xb = centres[l], centres[min(l + 1, len(centres) - 1)]
        if xb < xa: xa, xb = xb, xa
        y0 = tall * R(.42, .86)
        drop = tall * R(.10, .26)
        x0, x1 = max(xmin, xa + R(-.03, .07) * wide), min(xmax, xb + R(-.07, .03) * wide)
        ph = R(0, TAU)
        pts = []
        steps = max(6, int((abs(x1 - x0) + drop) / .028))
        for k in range(steps + 1):
            t = k / steps
            x = max(xmin, min(xmax, mix(x0, x1, t) + .018 * wide * math.sin(t * math.pi * 2)))
            y = y0 - drop * t + .032 * math.sin(t * math.pi * 3 + ph)
            pts.append(np.array((x, max(.10, min(top0, y)), R(-.03, .03) + .012 * math.sin(t * 9 + ph))))
        p.twig(pts, R(.0013, .0020), .0013, mix(dull, pale, R(.3, .7)) * R(.75, 1.22))
    return p

def main():
    a = argparse.ArgumentParser()
    a.add_argument('--out', type=Path, default=OUT)
    a.add_argument('--sheet', type=Path)
    args = a.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    record = {}
    sheets = []
    for id, make in (('cypress', cypress_spray), ('oak', oak_spray)):
        rng = random.Random(SEED + len(id))
        w, h = NEAR[id]
        near = Atlas(2048)
        sprays = [make(rng, w, h) for _ in range(4)]
        for i, s in enumerate(sprays):
            near.put(f'n{i}', (i % 2) * 1024, (i // 2) * 1024, s.photograph(1024, 1024, -w / 2, 0, w, h, deep=.62))
        near.save(args.out / f'{id}_near')
        W, H = FAR[id]
        far = Atlas(1024)
        for i in range(4):
            b = bough(rng, sprays, W, H, h, 11, .55)
            far.put(f'f{i}', (i % 2) * 512, (i // 2) * 512, b.photograph(512, 512, -W / 2, 0, W, H, ss=4, deep=.7))
        far.save(args.out / f'{id}_far')
        record[id] = {'near': {'cells': near.cells, 'keep': near.keep(), 'fill': near.fill, 'metres': NEAR[id]},
                      'far': {'cells': far.cells, 'keep': far.keep(), 'fill': far.fill, 'metres': FAR[id]}}
        sheets += [near, far]
        print(id, near.fill, near.keep(), far.fill, far.keep(), flush=True)
    rng = random.Random(SEED)
    moss = Atlas(2048)
    for i in range(6):
        moss.put(f'm{i}', i * 341, 0, moss_drape(rng, *MOSS).photograph(341, 1024, -MOSS[0] / 2, 0, *MOSS))
    # Two rows would leave the lower half empty: a second hand of drapes.
    for i in range(6, 12):
        moss.put(f'm{i}', (i - 6) * 341, 1024, moss_drape(rng, *MOSS).photograph(341, 1024, -MOSS[0] / 2, 0, *MOSS))
    moss.save(args.out / 'moss')
    record['moss'] = {'near': {'cells': moss.cells, 'keep': moss.keep(), 'fill': moss.fill, 'metres': MOSS}}
    print('moss', moss.fill, moss.keep())
    (args.out / 'sprays.json').write_text(json.dumps(record, indent=1) + '\n')
    if args.sheet:
        out = Image.new('RGB', (1024 * 5, 1024), (150, 170, 190))
        for i, s in enumerate(sheets + [moss]):
            im = Image.fromarray((np.dstack((srgb(s.col[..., :3] / np.maximum(s.col[..., 3:], 1e-6)), s.col[..., 3])) * 255).clip(0, 255).astype('u1'), 'RGBA').resize((1024, 1024))
            out.paste(im, (i * 1024, 0), im)
        out.save(args.sheet)


if __name__ == '__main__':
    main()
