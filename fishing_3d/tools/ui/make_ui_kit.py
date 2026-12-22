"""The screens' real materials and objects, cut out for the game.

The pictures were generated with MOSS-Image-SFT (Apache 2.0) and its 4-step
turbo LoRA (v2.0) in ComfyUI: 4 steps, cfg 1, euler/simple, prompts and seeds
in kit_prompts.json. The originals stay in ~/Sanbit-originals/ui (p_*.png
panels, i_*.png objects, g_*.png white HUD symbols on black). This cuts them from their key colour, takes the
key's cast off the edges, tones and scales them, and lays a soft shadow under
the panels: ui/kit/*.webp (nine-slice, margins in ui/Kit.gd) and
ui/art/icon_*.png.

    python tools/ui/make_ui_kit.py [name ...]     (numpy, Pillow)
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
FROM = Path.home() / 'Sanbit-originals/ui'
SPEC = json.loads((HERE / 'kit_prompts.json').read_text(encoding='utf-8'))
ICON = 192
# width, height, shadow padding, brightness, saturation, contrast
PANELS = {
    'board': (1100, 760, 26, .74, .80, .92),
    'plank': (900, 92, 12, .72, .80, .95),
    'paper': (900, 660, 10, .97, .9, 1.0),
    'slip': (720, 96, 6, .97, .9, 1.0),
    'hide': (620, 800, 18, 1.18, .95, 1.0),
    'leather': (300, 84, 8, .60, .66, 1.0),
    'wood': (300, 76, 8, .62, .74, 1.0),
    'tin': (420, 48, 8, .62, .62, 1.0),
    'key': (52, 52, 3, 1.0, 1.0, 1.0),
    'disc': (120, 120, 6, .8, .8, 1.0),
}


def cut(path, magenta=False):
    """The object without its key colour, as RGBA floats, trimmed."""
    c = np.asarray(Image.open(path).convert('RGB')).astype(np.float32) / 255
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    over = np.minimum(r, b) - g if magenta else g - np.maximum(r, b)
    back = np.percentile(np.concatenate([over[0], over[-1], over[:, 0], over[:, -1]]), 40)
    alpha = np.clip(1 - (over / back - .10) / .62, 0, 1)
    # What is left of the key on the edges and in glass.
    spill = np.maximum(over, 0)
    if magenta:
        r, b = r - spill, b - spill
    else:
        g = g - spill
    out = np.stack([r, g, b, alpha], -1)
    # The key's own shade, not the object: drop faint veils far from it.
    solid = Image.fromarray((np.where(alpha > .6, 255, 0)).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))
    out[..., 3] *= np.asarray(solid) / 255
    ys, xs = np.where(out[..., 3] > .5)
    return out[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def picture(x):
    x = x.copy()
    x[..., :3] *= x[..., 3:]  # Scaled premultiplied, so edges keep their colour.
    return [Image.fromarray(x[..., k]) for k in range(4)]


def scaled(x, size):
    parts = [np.asarray(p.resize(size, Image.LANCZOS)) for p in picture(x)]
    y = np.stack(parts, -1)
    y[..., :3] /= np.maximum(y[..., 3:], 1e-3)
    return np.clip(y, 0, 1)


# White paper from the generator, warmed to the big sheet's cream.
WARM = {'slip': (1.0, .955, .85)}
# Brown wood: the green screen's cast lingers on the cut edges as olive.
BROWN = {'wood', 'plank', 'board'}


def tone(x, light, colour, contrast):
    grey = x[..., :3].mean(-1, keepdims=True)
    c = (grey + (x[..., :3] - grey) * colour) * light
    middle = np.median(c[x[..., 3] > .9], 0)
    x[..., :3] = np.clip(middle + (c - middle) * contrast, 0, 1)
    return x


def panel(name):
    w, h, pad, light, colour, contrast = PANELS[name]
    x = tone(scaled(cut(FROM / f'p_{name}.png'), (w, h)), light, colour, contrast)
    x[..., :3] *= WARM.get(name, 1.0)
    if name in BROWN:
        x[..., 1] = np.minimum(x[..., 1], x[..., 0] * .70)
        x[..., 2] = np.maximum(x[..., 2], x[..., 0] * .38)
    out = np.zeros((h + pad * 2, w + pad * 2, 4), np.float32)
    lid = np.zeros(out.shape[:2], np.float32)
    drop = max(1, pad // 4)
    lid[pad + drop:pad + drop + h, pad:pad + w] = x[..., 3]
    lid = np.asarray(Image.fromarray((lid * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(pad * .33))) / 255 * .55
    a = np.zeros_like(lid)
    a[pad:pad + h, pad:pad + w] = x[..., 3]
    rgb = np.zeros((*lid.shape, 3), np.float32)
    rgb[pad:pad + h, pad:pad + w] = x[..., :3]
    out[..., 3] = a + lid * (1 - a)
    out[..., :3] = rgb * (a / np.maximum(out[..., 3], 1e-3))[..., None]
    path = ROOT / f'ui/kit/{name}.webp'
    path.parent.mkdir(exist_ok=True)
    Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)).save(path, quality=92, method=6, exact=True)
    return path


def icon(name):
    x = cut(FROM / f'i_{name}.png', name in SPEC['magenta'])
    h, w = x.shape[:2]
    k = (ICON - 14) / max(h, w)
    small = scaled(x, (max(1, round(w * k)), max(1, round(h * k))))
    out = np.zeros((ICON, ICON, 4), np.float32)
    t, l = (ICON - small.shape[0]) // 2, (ICON - small.shape[1]) // 2
    out[t:t + small.shape[0], l:l + small.shape[1]] = small
    path = ROOT / f'ui/art/icon_{name}.png'
    Image.fromarray((out * 255 + .5).astype(np.uint8)).save(path, optimize=True)
    return path


def glyph(name):
    """A white symbol: the picture's brightness is its shape, on a soft shade."""
    lit = Image.open(FROM / f'g_{name}.png').convert('L')
    lit = lit.crop(lit.point(lambda v: 255 if v > 90 else 0).getbbox())
    k = (ICON - 20) / max(lit.size)
    lit = lit.resize((round(lit.width * k), round(lit.height * k)), Image.LANCZOS)
    page = Image.new('L', (ICON, ICON))
    page.paste(lit, ((ICON - lit.width) // 2, (ICON - lit.height) // 2))
    a = np.clip(np.asarray(page) / 255 * 1.2 - .1, 0, 1)
    shade = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))) / 255 * .6
    alpha = a + shade * (1 - a)
    rgb = np.repeat((a / np.maximum(alpha, 1e-3))[..., None], 3, -1)
    path = ROOT / f'ui/art/icon_{name}.png'
    Image.fromarray((np.dstack([rgb, alpha]) * 255 + .5).astype(np.uint8)).save(path, optimize=True)
    return path


if __name__ == '__main__':
    for name in sys.argv[1:] or [*PANELS, *SPEC['icons'], *SPEC['glyphs']]:
        path = panel(name) if name in PANELS else glyph(name) if name in SPEC['glyphs'] else icon(name)
        print(f'{path.name:22s} {path.stat().st_size // 1024} KB')
