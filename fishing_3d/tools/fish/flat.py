"""Lay a finished skin back out as the side photograph, with a measuring grid.

python tools/fish/flat.py <name> <out.png> [from_x to_x]

The grid is in the pixels of tools/fish/<name>.json. Lips are green, the gill
edge red, its hinge blue. Give from_x and to_x to look at one part.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw

import skinmap


def view(name, x0=None, x1=None, width=900, clean=False, lines=True):
    spec, skin = skinmap.load(name), skinmap.skin_of(name)
    wrap = skinmap.Wrap(spec)
    x0, x1 = wrap.tail if x0 is None else x0, wrap.nose if x1 is None else x1
    xs = np.linspace(x0, min(x1, wrap.nose), 60)
    y0, y1 = wrap.at("top", xs).min() - 15, wrap.at("bottom", xs).max() + 15
    k = width / (x1 - x0)
    out, fish = skinmap.flat(spec, skin, x0, x1, y0, y1, k)
    if clean:
        from remouth import wipe
        out = wipe(spec, out, fish, x0, y0, k)
    out[~fish] = .43
    image = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))
    draw = ImageDraw.Draw(image)
    to = lambda p: ((p[0] - x0) * k, (p[1] - y0) * k)
    step = 50 if x1 - x0 > 320 else 20
    for x in range(int(x0 // step + 1) * step, int(x1), step):
        draw.line([to((x, y0)), to((x, y1))], fill=(170, 190, 190))
        draw.text((to((x, y0))[0] + 2, 0), str(x), fill="yellow")
    for y in range(int(y0 // step + 1) * step, int(y1), step):
        draw.line([to((x0, y)), to((x1, y))], fill=(170, 190, 190))
        draw.text((2, to((x0, y))[1]), str(y), fill="yellow")
    if lines:
        draw.line([to(p) for p in spec["mouth"]], fill=(60, 255, 60), width=2)
        jaw = spec.get("jaw")
        if jaw:
            draw.line([to(p) for p in jaw["edge"]], fill=(255, 40, 40), width=2)
            draw.line([to(p) for p in jaw.get("cut", spec["mouth"])], fill=(255, 180, 0), width=1)
            draw.line([to((jaw["hinge"], y0)), to((jaw["hinge"], y1))], fill=(60, 90, 255), width=2)
    return image


if __name__ == "__main__":
    view(sys.argv[1], *map(float, sys.argv[3:5])).save(sys.argv[2])
