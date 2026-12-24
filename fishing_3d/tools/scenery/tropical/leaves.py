#!/usr/bin/env python3
"""Photographs the Rio Negro's leaves: thick elliptic leaves of the flooded and
upland wood, the paired leaflets of Macrolobium, kapok's radiating leaflets, one
side of an acai frond, and leafy vines. Sizes in metres, after the sources in
docs/references/amazon_blackwater.md and casimbu_riffle.md. No photograph is used.

  python tools/scenery/tropical/leaves.py [--out DIR] [--sheet PNG]
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(HOME / 'tools/scenery/sprays'))
from sprays import Atlas, Plate, TAU, along, linear, mix, srgb, unit  # noqa: E402

OUT = HOME / 'assets/photoreal/tropical'
SEED = 601583
Z = np.array((0, 0, 1.))
NEAR = {'broad': (.86, .86), 'pinnate': (.70, .70), 'palmate': (.80, .80)}
FAR = (2.0, 2.0)
FROND = (.82, 3.70)  # one side of the frond: its rachis runs up the left edge
VINE = (.80, 2.40)
TWIG = linear((92, 80, 64))


def elliptic(t):
    """A thick entire leaf: widest a little past the middle, with a drip tip."""
    return max(.05, math.sin(math.pi * min(1., t ** .92)) ** .72 * (1 - .55 * max(0., (t - .80) / .20) ** .6))


def leaflet(t):
    return max(.06, math.sin(math.pi * min(1., t ** .8 * .97 + .02)) ** .6)


def lance(t):
    return max(.05, math.sin(math.pi * min(1., t ** .75)) ** .85)


def heart(t):
    return max(.05, (1 - t) ** .75 * min(1., .55 + 6 * t) * 1.12)


def branching(rng, p, wide, tall, count, reach=.44):
    """A leafy branch end's own twigs: (path, share of size)."""
    R = rng.uniform
    ph = R(0, TAU)
    spine = [np.array((.030 * (math.sin(i * .45 + ph) - math.sin(ph)), tall * .84 * i / 12, .02 * math.sin(i * .5))) for i in range(13)]
    p.twig(spine, .0085, .0028, TWIG)
    out = [spine]
    for i in range(count):
        t = .08 + .76 * (i + R(-.2, .2)) / count
        s = -1 if i % 2 else 1
        d = unit(np.array((s * R(.65, 1.), R(.35, .95), R(-.7, .7))))
        length = min(wide * reach / abs(d[0]), tall * .45) * (1 - .45 * t) * R(.7, 1.)
        a = along(spine, t)
        q = [a + d * length * k + np.array((0, -.10 * length * k * k, 0)) for k in (0, .35, .7, 1.)]
        p.twig(q, .0050, .0022, TWIG)
        out.append(q)
    return out


def broad_spray(rng, wide, tall, small):
    """Alternate leathery leaves, 8-18 cm, crowding toward the twig ends; now and
    then a flush of young ones, pale or red."""
    R = rng.uniform
    p = Plate()
    old, sunny = linear((38, 62, 34)), linear((88, 118, 52))
    fresh = [linear((132, 146, 70)), linear((122, 100, 62))]
    for path in branching(rng, p, wide, tall, 7):
        length = sum(np.linalg.norm(path[i + 1] - path[i]) for i in range(len(path) - 1))
        count = max(5, int(length / (.030 if small else .040)))
        flush = rng.random() < .06
        for k in range(count + 3):
            t = min(1., .10 + .90 * (k / count) ** .75)
            at = along(path, t)
            fwd = unit(along(path, t + .06) - along(path, t - .06))
            a = k * 2.4 + R(-.4, .4)
            side = unit(np.cross(fwd, Z))
            d = unit(fwd * R(.35, 1.) + (side * math.cos(a) + Z * math.sin(a) * .7) * R(.7, 1.) - np.array((0, R(0, .45), 0)))
            up = unit(Z + np.array((R(-.6, .6), R(-.1, .8), 0)))
            c = mix(old, sunny, np.clip(rng.random() ** 1.4, 0, 1))
            if flush and t > .75:
                c = mix(c, rng.choice(fresh), R(.4, .9))
            size = R(.078, .125) if small else R(.105, .180)
            p.blade(at + d * .008, d, up, size, size * R(.36, .48), elliptic, c, fold=R(.10, .45), curl=R(-.05, .30), rib=1.5, steps=13, gloss=.6)
    return p


def pinnate_spray(rng, wide, tall):
    """Macrolobium: feathery leaves of 14-22 pairs of 2-3 cm leaflets."""
    R = rng.uniform
    p = Plate()
    old, sunny = linear((48, 78, 38)), linear((108, 138, 60))
    for path in branching(rng, p, wide, tall, 8, .40):
        length = sum(np.linalg.norm(path[i + 1] - path[i]) for i in range(len(path) - 1))
        count = max(4, int(length / .034))
        for k in range(count + 2):
            t = min(1., .10 + .90 * k / count)
            at = along(path, t)
            fwd = unit(along(path, t + .06) - along(path, t - .06))
            side = unit(np.cross(fwd, Z)) * (-1 if k % 2 else 1)
            d = unit(side * R(.5, 1.) + fwd * R(.4, 1.) + Z * R(-.5, .5))
            up = unit(Z + np.array((R(-.6, .6), R(-.4, .6), 0)))
            r = unit(np.cross(d, up))
            up = unit(np.cross(r, d))
            long = R(.11, .19)
            n = rng.randint(13, 20)
            c = mix(old, sunny, np.clip(rng.gauss(.45, .28), 0, 1))
            rachis = [at + d * long * q - np.array((0, .25 * long * q * q, 0)) for q in (0, .33, .66, 1.)]
            p.twig(rachis, .0020, .0008, c * 1.2)
            for i in range(n):
                q = (i + .6) / n
                b = along(rachis, q)
                size = R(.021, .030) * min(1., .5 + 2.5 * q, .55 + 2 * (1 - q))
                for s in (-1, 1):
                    dd = unit(r * s + d * (.25 + .4 * q) + up * R(-.2, .3))
                    p.blade(b, dd, unit(up + r * R(-.2, .2)), size, size * .30, leaflet, c * R(.86, 1.14), fold=.12, curl=.1, steps=3)
    return p


def palmate_spray(rng, wide, tall):
    """Kapok: five to seven leaflets, 10-17 cm, on the end of a long stalk."""
    R = rng.uniform
    p = Plate()
    old, sunny = linear((46, 74, 38)), linear((98, 130, 60))
    for path in branching(rng, p, wide, tall, 7, .27):
        for k in range(8):
            t = min(1., .35 + .65 * k / 7)
            at = along(path, t)
            fwd = unit(along(path, t + .06) - along(path, t - .06))
            a = k * 2.4
            side = unit(np.cross(fwd, Z))
            d = unit(fwd * R(.5, 1.) + (side * math.cos(a) + Z * math.sin(a) * .7) * R(.7, 1.))
            hub = at + d * R(.07, .13)
            c = mix(old, sunny, rng.random())
            p.twig([at, hub], .0026, .0018, c * 1.1)
            up = unit(Z + np.array((R(-.5, .5), R(-.2, .7), 0)))
            r = unit(np.cross(d, up))
            size = R(.10, .165)
            for h in range(-3, 4):
                g = h * .55 + R(-.08, .08)
                dd = unit(d * math.cos(g) + r * math.sin(g) - up * .15)
                s = size * (1 - .13 * abs(h))
                p.blade(hub, dd, up, s, s * .21, lance, c * R(.88, 1.12), fold=.2, curl=R(.05, .3), rib=1.35, steps=9)
    return p


def frond_side(rng, wide, tall):
    """One side of an acai frond: 70-odd narrow leaflets hanging from the rachis."""
    R = rng.uniform
    p = Plate()
    old, sunny = linear((44, 76, 36)), linear((96, 132, 56))
    n = 74
    tone = R(.3, .6)
    for i in range(n):
        t = .05 + .945 * (i + R(-.2, .2)) / n
        h = math.sin(math.pi * min(1., .10 + .88 * t)) ** .5
        base = np.array((.012, tall * .90 * t, R(-.01, .01)))
        long = min(wide * .97, (.22 + .60 * h) * R(.92, 1.06))
        d = unit(np.array((1., .16 + .75 * t + R(-.05, .05), R(-.18, .18))))
        c = mix(old, sunny, np.clip(tone + R(-.22, .22), 0, 1))
        steps = 9
        side = unit(np.array((-d[1], d[0], 0)))
        w = (.018 + .017 * h) * R(.9, 1.1)
        mid = [base + d * long * k / steps - np.array((0, .16 * long * (k / steps) ** 2, 0)) for k in range(steps + 1)]
        torn = R(.55, .9) if rng.random() < .10 else 2.
        for k in range(steps):
            a, b = mid[k], mid[k + 1]
            wa, wb = (w * .5 * lance(max(.04, (k + e) / steps * .97)) for e in (0, 1))
            if k / steps > torn:
                break
            for s, tilt in ((1, .55), (-1, -.55)):
                p.poly([a, a + side * s * wa, b + side * s * wb, b], c * (1.06 if s > 0 else .90), Z + side * tilt, 1.)
            p.poly([a - side * .0011, b - side * .0011, b + side * .0011, a + side * .0011] + np.array((0, 0, 1e-4)), c * 1.45, Z, .6)
    p.twig([np.array((.006, 0, .03)), np.array((.006, tall * .45, .03)), np.array((.004, tall * .90, .03))], .024, .005, linear((112, 126, 66)))
    return p


def vine(rng, wide, tall):
    """A hanging curtain of climber: cords with heart-shaped and narrow leaves."""
    R = rng.uniform
    p = Plate()
    old, sunny = linear((40, 66, 34)), linear((98, 128, 58))
    for c0 in range(rng.randint(9, 12)):
        x = rng.gauss(0, .22) * wide
        long = tall * R(.35, .98)
        ph = R(0, TAU)
        steps = max(8, int(long / .07))
        z = R(-.08, .08)
        path = [np.array((np.clip(x + .035 * math.sin(k * .5 + ph) + .02 * math.sin(k * 1.3), -wide * .42, wide * .42), tall - .01 - long * k / steps, z)) for k in range(steps + 1)]
        p.twig(path, R(.004, .009), .002, TWIG * 1.1)
        size0 = R(.055, .12)
        tone = rng.random()
        broad = rng.random() < .4
        for k in range(1, steps + 1):
            for _ in range(rng.randint(1, 3)):
                a = along(path, (k - rng.random()) / steps)
                d = unit(np.array((R(-1, 1), R(-1.1, .1), R(-.5, .5))))
                size = size0 * R(.7, 1.2)
                c = mix(old, sunny, np.clip(tone * .5 + R(0, .5), 0, 1))
                p.blade(a + d * .02, d, unit(Z + np.array((R(-.5, .5), R(-.2, .6), 0))), size * (1. if broad else 1.3), size * (R(.62, .82) if broad else R(.38, .5)), heart if broad else elliptic, c, fold=.2, curl=R(0, .3), rib=1.35, steps=9)
    return p


def bough(rng, sprays, wide, tall, size):
    R = rng.uniform
    p = Plate()
    spine = [np.array((R(-.04, .04) * (i > 0), tall * .66 * i / 4, .04 * math.sin(i * 1.4))) for i in range(5)]
    p.twig(spine, .024, .006, TWIG)
    slots = [(along(spine, k), unit(np.array((R(-.3, .3), 1., R(-.2, .2))))) for k in (.2, .4, .6, .8, 1.)]
    for i in range(12):
        t = .02 + .88 * i / 12
        s = -1 if i % 2 else 1
        d = unit(np.array((s * R(.7, 1.), R(.30, .85), R(-.5, .5))))
        arm = (wide * .5 - size * .52) * (1 - .45 * t) * R(.7, 1.05)
        a = along(spine, t)
        b = a + d * max(.05, arm)
        p.twig([a, mix(a, b, .5), b], .012, .004, TWIG)
        for k in (.2, .6, 1.):
            slots.append((mix(a, b, k), unit(d * mix(.5, 1., k) + np.array((R(-.4, .4), R(.0, .6), 0)))))
    for at, d in slots:
        up = unit(Z + np.array((R(-.6, .6), R(-.6, .6), 0)))
        side = unit(np.cross(d, up))
        up = unit(np.cross(side, d))
        k = R(.52, .80)
        p.add(rng.choice(sprays), at + Z * R(-.25, .25), np.stack((side, d, up), 1) * k, R(.60, 1.26))
    return p


def main():
    a = argparse.ArgumentParser()
    a.add_argument('--out', type=Path, default=OUT)
    a.add_argument('--sheet', type=Path)
    args = a.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    record = {}
    sheets = []
    makers = {'broad': [lambda r, w, h, s=s: broad_spray(r, w, h, s) for s in (False, True, False, True)],
              'pinnate': [pinnate_spray] * 4, 'palmate': [palmate_spray] * 4}
    for id, make in makers.items():
        rng = random.Random(SEED + len(id))
        w, h = NEAR[id]
        px = 1024 if id == 'broad' else 512 if id == 'palmate' else 768
        near = Atlas(px * 2)
        sprays = [m(rng, w, h) for m in make]
        for i, s in enumerate(sprays):
            near.put(f'n{i}', (i % 2) * px, (i // 2) * px, s.photograph(px, px, -w / 2, 0, w, h, deep=.62))
        near.save(args.out / f'{id}_near')
        W, H = FAR
        far = Atlas(1024)
        for i in range(4):
            far.put(f'f{i}', (i % 2) * 512, (i // 2) * 512, bough(rng, sprays, W, H, h).photograph(512, 512, -W / 2, 0, W, H, deep=.72))
        far.save(args.out / f'{id}_far')
        record[id] = {'near': {'cells': near.cells, 'keep': near.keep(), 'fill': near.fill, 'metres': NEAR[id]},
                      'far': {'cells': far.cells, 'keep': far.keep(), 'fill': far.fill, 'metres': FAR}}
        sheets += [near, far]
        print(id, near.fill, far.fill, flush=True)
    rng = random.Random(SEED)
    frond = Atlas(2048)
    for i in range(4):
        frond.put(f's{i}', i * 512, 0, frond_side(rng, *FROND).photograph(512, 2048, 0, 0, *FROND, deep=.3))
    frond.save(args.out / 'frond')
    record['frond'] = {'near': {'cells': frond.cells, 'keep': frond.keep(), 'fill': frond.fill, 'metres': FROND}}
    hung = Atlas(1536)
    for i in range(3):
        hung.put(f'v{i}', i * 512, 0, vine(rng, *VINE).photograph(512, 1536, -VINE[0] / 2, 0, *VINE, deep=.6))
    hung.save(args.out / 'vine')
    record['vine'] = {'near': {'cells': hung.cells, 'keep': hung.keep(), 'fill': hung.fill, 'metres': VINE}}
    print('frond', frond.fill, 'vine', hung.fill)
    (args.out / 'sprays.json').write_text(json.dumps(record, indent=1) + '\n')
    if args.sheet:
        sheets += [frond, hung]
        out = Image.new('RGB', (1024 * 4, 1024 * 2), (150, 170, 190))
        for i, s in enumerate(sheets):
            im = Image.fromarray((np.dstack((srgb(s.col[..., :3] / np.maximum(s.col[..., 3:], 1e-6)), s.col[..., 3])) * 255).clip(0, 255).astype('u1'), 'RGBA').resize((1024, 1024))
            out.paste(im, (i % 4 * 1024, i // 4 * 1024), im)
        out.save(args.sheet)


if __name__ == '__main__':
    main()
