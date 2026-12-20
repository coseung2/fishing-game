"""Shared drawing kit for the UI art (icons and place cards).

Everything is drawn at 4x and scaled down, with gradient fills, a soft drop
shadow, a bevel lit from the upper left, a gloss and a fine grain, so the
icons read as small objects with depth rather than flat line drawings.
Pure Pillow; run with `python3 -I tools/ui/make_ui_art.py` from fishing_3d.
"""
from PIL import Image, ImageChops, ImageDraw, ImageFilter
import math
import random

S = 512  # working size of one icon


def hexc(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mask():
    return Image.new('L', (S, S), 0)


def canvas(size=S):
    return Image.new('RGBA', (size, size), (0, 0, 0, 0))


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def gradient(size, stops, angle=90):
    """Linear gradient image (RGBA). angle 90 = top to bottom."""
    w, h = size
    g = Image.new('RGBA', (w, h))
    px = g.load()
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    # project corners to find range
    proj = [x * ca + y * sa for x in (0, w) for y in (0, h)]
    lo, hi = min(proj), max(proj)
    for y in range(h):
        for x in range(w):
            t = ((x * ca + y * sa) - lo) / (hi - lo)
            px[x, y] = _stop(stops, t)
    return g


def _stop(stops, t):
    t = min(1.0, max(0.0, t))
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        if t <= t1:
            k = 0 if t1 == t0 else (t - t0) / (t1 - t0)
            return lerp(c0, c1, k)
    return stops[-1][1]


def radial(size, center, radius, stops):
    w, h = size
    g = Image.new('RGBA', (w, h))
    px = g.load()
    cx, cy = center
    for y in range(h):
        for x in range(w):
            t = math.hypot(x - cx, y - cy) / radius
            px[x, y] = _stop(stops, t)
    return g


_grad_cache = {}


def fast_gradient(stops, angle=90, size=(S, S)):
    key = (tuple(stops), angle, size)
    if key not in _grad_cache:
        small = gradient((64, 64), stops, angle)
        _grad_cache[key] = small.resize(size, Image.BICUBIC)
    return _grad_cache[key]


def fill(m, stops, angle=90, box=None):
    """A layer: gradient clipped to mask m. box limits the gradient span."""
    if box:
        x0, y0, x1, y1 = box
        g = fast_gradient(stops, angle, (x1 - x0, y1 - y0))
        layer = Image.new('RGBA', m.size, (0, 0, 0, 0))
        layer.paste(g, (x0, y0))
        # pad outside the box with the end colours
        full = Image.new('RGBA', m.size, stops[0][1] if angle in (90, 0) else stops[-1][1])
        full.paste(g, (x0, y0))
        layer = full
    else:
        layer = fast_gradient(stops, angle, m.size).copy()
    out = Image.new('RGBA', m.size, (0, 0, 0, 0))
    a = ImageChops.multiply(layer.getchannel('A'), m)
    layer.putalpha(a)
    out.alpha_composite(layer)
    return out


def solid(m, color):
    layer = Image.new('RGBA', m.size, color)
    layer.putalpha(ImageChops.multiply(m, Image.new('L', m.size, color[3])))
    return layer


def shadow(m, offset=(0, 14), blur=18, alpha=150):
    sh = Image.new('RGBA', m.size, (2, 10, 12, 0))
    a = m.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: v * alpha // 255)
    a = ImageChops.offset(a, offset[0], offset[1])
    sh.putalpha(a)
    return sh


def bevel(m, depth=10, light=120, dark=110):
    """Rim light from the upper left and shade at the lower right, inside m."""
    soft = m.filter(ImageFilter.GaussianBlur(depth))
    up = ImageChops.offset(soft, depth // 2, depth // 2)
    dn = ImageChops.offset(soft, -depth // 2, -depth // 2)
    hi = ImageChops.subtract(m, up)  # near top-left edges
    lo = ImageChops.subtract(m, dn)  # near bottom-right edges
    hi = ImageChops.multiply(hi.filter(ImageFilter.GaussianBlur(depth * .4)), m).point(lambda v: min(255, v * light // 100))
    lo = ImageChops.multiply(lo.filter(ImageFilter.GaussianBlur(depth * .4)), m).point(lambda v: min(255, v * dark // 100))
    out = Image.new('RGBA', m.size, (0, 0, 0, 0))
    w = Image.new('RGBA', m.size, (255, 252, 236, 0))
    w.putalpha(hi)
    d = Image.new('RGBA', m.size, (0, 8, 12, 0))
    d.putalpha(lo)
    out.alpha_composite(d)
    out.alpha_composite(w)
    return out


def inner_shadow(m, depth=14, alpha=120):
    inv = ImageChops.invert(m).filter(ImageFilter.GaussianBlur(depth))
    inv = ImageChops.offset(inv, 0, depth // 2)
    a = ImageChops.multiply(inv, m).point(lambda v: v * alpha // 255)
    out = Image.new('RGBA', m.size, (0, 6, 10, 0))
    out.putalpha(a)
    return out


def gloss(m, box, alpha=110):
    """A soft elliptical sheen in the upper part, clipped to m."""
    g = mask()
    ImageDraw.Draw(g).ellipse(box, fill=alpha)
    g = g.filter(ImageFilter.GaussianBlur(14))
    g = ImageChops.multiply(g, m)
    out = Image.new('RGBA', m.size, (255, 255, 248, 0))
    out.putalpha(g)
    return out


def grain(m, amount=14, seed=1):
    rnd = random.Random(seed)
    small = Image.new('L', (S // 2, S // 2))
    small.putdata([128 + int(rnd.gauss(0, amount)) for _ in range(small.width * small.height)])
    n = small.resize(m.size, Image.BICUBIC)
    lightn = n.point(lambda v: max(0, v - 128) * 2)
    darkn = n.point(lambda v: max(0, 128 - v) * 2)
    out = Image.new('RGBA', m.size, (0, 0, 0, 0))
    w = Image.new('RGBA', m.size, (255, 255, 255, 0))
    w.putalpha(ImageChops.multiply(lightn, m).point(lambda v: v // 3))
    d = Image.new('RGBA', m.size, (0, 0, 0, 0))
    d.putalpha(ImageChops.multiply(darkn, m).point(lambda v: v // 3))
    out.alpha_composite(d)
    out.alpha_composite(w)
    return out


def outline(m, width=6, color=(4, 16, 20, 200)):
    big = m.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ring = ImageChops.subtract(big, m)
    out = Image.new('RGBA', m.size, color[:3] + (0,))
    out.putalpha(ring.point(lambda v: v * color[3] // 255))
    return out


def solid_object(m, stops, angle=90, depth=12, gloss_box=None, line=True, seed=1, grain_amt=10):
    """Shadow-less body: outline, gradient, bevel, inner shade, gloss, grain."""
    out = canvas(m.size[0])
    if line:
        out.alpha_composite(outline(m, 5))
    out.alpha_composite(fill(m, stops, angle))
    out.alpha_composite(grain(m, grain_amt, seed))
    out.alpha_composite(bevel(m, depth))
    if gloss_box:
        out.alpha_composite(gloss(m, gloss_box))
    return out


def poly(points, size=S):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).polygon(points, fill=255)
    return m


def ellipse(box, size=S):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).ellipse(box, fill=255)
    return m


def rrect(box, r, size=S):
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m


def union(*ms):
    out = ms[0]
    for m in ms[1:]:
        out = ImageChops.lighter(out, m)
    return out


def minus(a, b):
    return ImageChops.subtract(a, b)


def finish(layers, size=128, shadow_of=None):
    img = canvas()
    if shadow_of is not None:
        img.alpha_composite(shadow(shadow_of))
    for l in layers:
        img.alpha_composite(l)
    return img.resize((size, size), Image.LANCZOS)
