#!/usr/bin/env python3
"""Inspects the shipped GLBs: closed, outward-wound wood, and leaf cover that
holds from one distance to the next. An engineering check, not a picture of the
game: that is judged on Forward+ captures.

  python tools/scenery/cypress/trees/check.py [--json OUT] [--pictures DIR]
"""
import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np

HOME = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(HOME / 'tools/scenery/sprays'))
from cover import cover, read, wood  # noqa: E402

ASSETS = HOME / 'assets/photoreal/cypress/trees'
SCALE = 30  # pixels a metre


def alpha(stem, metres):
    a = cv2.imread(str(ASSETS / f'{stem}_color.webp'), cv2.IMREAD_UNCHANGED)[..., 3].astype(np.float32) / 255
    cells = 2048 // 341 if stem == 'moss' else 2
    size = max(8, int(metres * SCALE * cells))
    return cv2.resize((a > .4).astype(np.float32), (size, int(size * a.shape[0] / a.shape[1])), interpolation=cv2.INTER_AREA)


def main():
    a = argparse.ArgumentParser()
    a.add_argument('--json', type=Path)
    a.add_argument('--pictures', type=Path)
    args = a.parse_args()
    book = json.loads((ASSETS / 'sprays.json').read_text())
    moss = alpha('moss', book['moss']['near']['metres'][0])
    bad = 0
    out = {}
    for id in ('bald_fluted', 'bald_fork', 'water_oak', 'knee'):
        path = ASSETS / f'{id}.glb'
        levels = read(path)
        solid = {k: wood(v[0]) for k, v in levels.items()}
        out[id] = {'wood': solid}
        for k, s in solid.items():
            if s['open_or_turned_edges'] or s['against_normals'] > .002 or s['volume_m3'] <= 0:
                bad += 1
                print('INVALID WOOD', id, k, s)
        if id == 'knee':
            continue
        kind = 'oak' if id == 'water_oak' else 'cypress'
        near, far = (alpha(f'{kind}_{p}', book[kind][p]['metres'][0]) for p in ('near', 'far'))
        if args.pictures:
            args.pictures.mkdir(parents=True, exist_ok=True)
        rows = cover(path, lambda lv: {'Foliage': near if lv in ('l0', 'l1') else far, 'Beard': moss},
                     picture=args.pictures / f'{id}.png' if args.pictures else None, scale=SCALE)
        out[id]['covered_m2'] = rows
        steps = [round(b / a - 1, 3) for a, b in zip(rows, rows[1:])]
        print(id, 'covers', rows, 'm2, steps', steps, 'wood', solid['l0'])
        if min(steps) < -.10 or max(steps) > .14:
            bad += 1
            print('COVER JUMPS', id, steps)
    if args.json:
        args.json.write_text(json.dumps(out, indent=1) + '\n')
    raise SystemExit(bad)


if __name__ == '__main__':
    main()
