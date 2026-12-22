"""Lays captures beside the reference photos, and measures both the same way.

    python compare.py sheet <out.png> <picture> <picture> ...      two to a row, names under each
    python compare.py tone <picture> [x0,y0,x1,y1 as parts of 1] ...

tone prints the mean lightness, its 5th and 95th percentile and the mean
saturation of a region. Measure the same part (far wood, water, trail) of the
photos first: their range is the target, not a number from memory.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw

W = 960


def sheet(out, files):
    tiles = []
    for f in files:
        im = Image.open(f).convert('RGB'); im = im.resize((W, round(W * im.height / im.width)), Image.LANCZOS)
        tile = Image.new('RGB', (W, im.height + 26), (16, 16, 16)); tile.paste(im, (0, 0))
        ImageDraw.Draw(tile).text((8, im.height + 7), os.path.basename(f), fill=(230, 230, 230)); tiles.append(tile)
    rows = [tiles[i:i + 2] for i in range(0, len(tiles), 2)]
    page = Image.new('RGB', (W * 2 + 6, sum(max(t.height for t in r) + 6 for r in rows)), (16, 16, 16)); y = 0
    for r in rows:
        for i, t in enumerate(r): page.paste(t, (i * (W + 6), y))
        y += max(t.height for t in r) + 6
    page.save(out)


def tone(args):
    i = 0
    while i < len(args):
        f = args[i]; i += 1; box = (0, 0, 1, 1)
        if i < len(args) and args[i].count(',') == 3: box = tuple(map(float, args[i].split(','))); i += 1
        a = np.asarray(Image.open(f).convert('RGB')).astype(float); h, w = a.shape[:2]
        a = a[int(box[1] * h):int(box[3] * h), int(box[0] * w):int(box[2] * w)].reshape(-1, 3)
        l = a @ [.2126, .7152, .0722]; s = (a.max(1) - a.min(1)) / np.maximum(a.max(1), 1)
        print(f'{os.path.basename(f):32} L {l.mean():5.0f}  p5 {np.percentile(l, 5):4.0f}  p95 {np.percentile(l, 95):4.0f}  sat {s.mean():.2f}  rgb {a.mean(0).round()}')


sheet(sys.argv[2], sys.argv[3:]) if sys.argv[1] == 'sheet' else tone(sys.argv[2:])
