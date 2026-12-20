"""Draws the UI icons into ui/art/ (128 px PNG, drawn at 512 and scaled).

Run from fishing_3d:  python3 -I tools/ui/make_ui_art.py [out_dir]
The place cards come from make_place_cards.py beside it.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from art_kit import *  # noqa: E402,F401,F403
from PIL import Image, ImageChops, ImageDraw, ImageFilter  # noqa: E402

TEAL = hexc('34b39a')
AMBER = hexc('d68917')
DARK = hexc('07181d')
CREAM = hexc('fff4dd')


def stroke_mask(points, width):
    m = mask()
    d = ImageDraw.Draw(m)
    d.line(points, fill=255, width=width, joint='curve')
    r = width / 2
    for x, y in (points[0], points[-1]):
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return m


def bezier(p0, p1, p2, p3, n=60):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def tube(pts, r0, r1):
    m = mask()
    d = ImageDraw.Draw(m)
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        r = r0 + (r1 - r0) * (i / (n - 1))
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return m


def rotate_pts(pts, ang, c=(S / 2, S / 2)):
    ca, sa = math.cos(ang), math.sin(ang)
    return [(c[0] + (x - c[0]) * ca - (y - c[1]) * sa, c[1] + (x - c[0]) * sa + (y - c[1]) * ca) for x, y in pts]


def fish_mask(cx, cy, length, height, tail=True, facing=1):
    body = ellipse((cx - length / 2, cy - height / 2, cx + length / 2, cy + height / 2))
    if not tail:
        return body
    tx = cx - facing * length * .42
    t = poly([(tx, cy), (tx - facing * length * .32, cy - height * .55), (tx - facing * length * .26, cy),
              (tx - facing * length * .32, cy + height * .55)])
    return union(body, t)


# ---------------------------------------------------------------- icons

def icon_travel():
    panels = [
        [(70, 160), (190, 128), (190, 410), (70, 442)],
        [(190, 128), (322, 160), (322, 442), (190, 410)],
        [(322, 160), (442, 128), (442, 410), (322, 442)],
    ]
    shades = [
        [(0, hexc('f6ead0')), (1, hexc('d9c59c'))],
        [(0, hexc('e7d6b0')), (1, hexc('c4ab7c'))],
        [(0, hexc('f8eed6')), (1, hexc('dcc8a0'))],
    ]
    paper = union(*[poly(p) for p in panels])
    layers = [outline(paper, 6)]
    for p, st in zip(panels, shades):
        m = poly(p)
        layers.append(fill(m, st, 90))
    layers.append(grain(paper, 16, 3))
    # a river across the map and the dashed way to the pin
    river = ImageChops.multiply(stroke_mask(bezier((60, 330), (180, 250), (260, 420), (460, 300)), 34), paper)
    layers.append(fill(river, [(0, hexc('5fd0bb')), (1, hexc('1f8c7a'))], 0))
    layers.append(bevel(river, 6, 60, 60))
    route = mask()
    d = ImageDraw.Draw(route)
    pts = bezier((110, 400), (170, 300), (240, 330), (300, 262), 24)
    for i in range(0, len(pts) - 1, 2):
        d.line([pts[i], pts[i + 1]], fill=255, width=12)
    layers.append(solid(ImageChops.multiply(route, paper), hexc('b4561c', 230)))
    # folds: a darker crease and a lit one
    for x0, x1 in ((190, 190), (322, 322)):
        crease = mask()
        ImageDraw.Draw(crease).line([(x0, 128 if x0 == 190 else 160), (x1, 410 if x0 == 190 else 442)], fill=255, width=6)
        layers.append(solid(crease.filter(ImageFilter.GaussianBlur(3)), hexc('5a4628', 120)))
    # the pin and its shadow on the map
    pin_sh = ellipse((268, 252, 336, 278)).filter(ImageFilter.GaussianBlur(8))
    layers.append(solid(pin_sh, hexc('1c1408', 150)))
    head = ellipse((232, 44, 368, 180))
    point = poly([(246, 140), (354, 140), (300, 262)])
    pin = union(head, point)
    hole = ellipse((276, 88, 324, 136))
    layers.append(outline(pin, 6))
    layers.append(fill(pin, [(0, hexc('ffbe55')), (.55, hexc('e0861c')), (1, hexc('9c4f08'))], 100))
    layers.append(bevel(pin, 14, 140, 120))
    layers.append(gloss(pin, (250, 56, 330, 110), 150))
    layers.append(fill(hole, [(0, hexc('7a3d05')), (1, hexc('fff1d6'))], 90))
    layers.append(inner_shadow(hole, 8, 160))
    return finish(layers, shadow_of=union(paper, pin))


def icon_aquarium():
    glass = rrect((92, 134, 420, 418), 30)
    water = minus(glass, rrect((0, 0, S, 196), 0))
    layers = [outline(glass, 6)]
    layers.append(fill(glass, [(0, hexc('cfeee8', 120)), (1, hexc('a6d9d0', 150))], 90))
    layers.append(fill(water, [(0, hexc('5fd6c2', 235)), (.6, hexc('218f80', 245)), (1, hexc('0d4a46', 250))], 90))
    # caustic shimmer
    shimmer = mask()
    d = ImageDraw.Draw(shimmer)
    for i in range(7):
        y = 230 + i * 26
        d.arc((60 + i * 18, y - 30, 300 + i * 18, y + 30), 200, 330, fill=120, width=5)
    layers.append(solid(ImageChops.multiply(shimmer.filter(ImageFilter.GaussianBlur(2)), water), hexc('c9fff2', 110)))
    sand = ImageChops.multiply(ellipse((60, 360, 460, 520)), water)
    layers.append(fill(sand, [(0, hexc('f1d39a')), (1, hexc('b58b48'))], 90))
    layers.append(grain(sand, 30, 7))
    # weed
    for base, lean, h, col in ((150, -30, 170, '3f9a4a'), (178, 20, 130, '5bb35a'), (372, -18, 150, '3f9a4a')):
        weed = stroke_mask(bezier((base, 400), (base + lean, 400 - h * .4), (base - lean, 400 - h * .7), (base + lean * .6, 400 - h)), 16)
        layers.append(fill(ImageChops.multiply(weed, water), [(0, hexc(col)), (1, hexc('1f5a2c'))], 90))
    # the fish
    fish = fish_mask(286, 282, 150, 78)
    layers.append(outline(fish, 4, (40, 12, 0, 200)))
    layers.append(fill(fish, [(0, hexc('ffb347')), (.6, hexc('ee6a1f')), (1, hexc('a6380c'))], 90))
    layers.append(bevel(fish, 8, 120, 90))
    fin = poly([(270, 246), (300, 222), (318, 250)])
    layers.append(solid(fin, hexc('c4501a', 230)))
    eye = ellipse((322, 266, 342, 286))
    layers.append(solid(eye, hexc('fff8ea')))
    layers.append(solid(ellipse((328, 271, 340, 283)), hexc('10181a')))
    # bubbles
    for x, y, r in ((236, 236, 10), (226, 208, 7), (238, 186, 5)):
        b = ellipse((x - r, y - r, x + r, y + r))
        layers.append(solid(b, hexc('e8fffb', 120)))
        layers.append(solid(ellipse((x - r * .5, y - r * .6, x, y - r * .1)), hexc('ffffff', 230)))
    # surface line and glass streaks
    surf = mask()
    ImageDraw.Draw(surf).line([(96, 197), (416, 197)], fill=255, width=6)
    layers.append(solid(ImageChops.multiply(surf, glass), hexc('e9fffb', 220)))
    streak = poly([(130, 150), (168, 150), (120, 400), (96, 400)])
    layers.append(solid(ImageChops.multiply(streak.filter(ImageFilter.GaussianBlur(6)), glass), hexc('ffffff', 90)))
    layers.append(bevel(glass, 10, 90, 80))
    # rim and base
    rim = rrect((78, 112, 434, 146), 12)
    base = rrect((78, 404, 434, 446), 14)
    for part in (rim, base):
        layers.append(outline(part, 5))
        layers.append(fill(part, [(0, hexc('3d5a5c')), (.5, hexc('1e3436')), (1, hexc('0c1a1c'))], 90))
        layers.append(bevel(part, 8, 150, 100))
        layers.append(grain(part, 12, 5))
    return finish(layers, shadow_of=union(glass, rim, base))


def icon_book():
    pages = poly([(132, 92), (420, 92), (420, 436), (132, 436)])
    pages = union(rrect((136, 96, 430, 444), 18))
    cover = rrect((96, 70, 404, 424), 22)
    layers = [outline(union(pages, cover), 6)]
    layers.append(fill(pages, [(0, hexc('fbf3df')), (1, hexc('d7c7a3'))], 0))
    lines = mask()
    d = ImageDraw.Draw(lines)
    for i in range(14):
        d.line([(404, 110 + i * 24), (428, 110 + i * 24)], fill=255, width=3)
    for i in range(6):
        d.line([(130 + i * 46, 424), (130 + i * 46, 442)], fill=255, width=3)
    layers.append(solid(ImageChops.multiply(lines, minus(pages, cover)), hexc('a89466', 160)))
    layers.append(fill(cover, [(0, hexc('3cc4a9')), (.45, hexc('1f8f7b')), (1, hexc('0b4d44'))], 115))
    layers.append(grain(cover, 22, 11))
    spine = rrect((96, 70, 150, 424), 22)
    layers.append(fill(spine, [(0, hexc('0b4d44', 220)), (1, hexc('06302b', 230))], 0))
    band = mask()
    ImageDraw.Draw(band).rectangle((96, 120, 150, 132), fill=255)
    ImageDraw.Draw(band).rectangle((96, 360, 150, 372), fill=255)
    layers.append(fill(ImageChops.multiply(band, spine), [(0, hexc('ffd27a')), (1, hexc('b8721a'))], 90))
    layers.append(bevel(cover, 14, 120, 120))
    # embossed gold fish and frame
    frame = minus(rrect((178, 116, 376, 378), 16), rrect((188, 126, 366, 368), 10))
    fish = fish_mask(282, 250, 150, 74)
    eye = ellipse((318, 236, 334, 252))
    emblem = union(frame, minus(fish, eye))
    layers.append(solid(ImageChops.offset(emblem, 0, 4).filter(ImageFilter.GaussianBlur(3)), hexc('03221e', 170)))
    layers.append(fill(emblem, [(0, hexc('fff0b8')), (.5, hexc('e0a63c')), (1, hexc('8f5a12'))], 110))
    layers.append(bevel(emblem, 5, 150, 120))
    ribbon = poly([(330, 420), (362, 420), (362, 486), (346, 470), (330, 486)])
    layers.append(outline(ribbon, 4))
    layers.append(fill(ribbon, [(0, hexc('f0a23a')), (1, hexc('a85a0c'))], 90))
    layers.append(gloss(cover, (120, 76, 300, 170), 70))
    return finish(layers, shadow_of=union(pages, cover, ribbon))


def gear_mask(cx, cy, r_out, r_in, teeth, hole):
    m = ellipse((cx - r_in, cy - r_in, cx + r_in, cy + r_in))
    for i in range(teeth):
        a = i * 2 * math.pi / teeth
        w = 2 * math.pi / teeth * .26
        pts = []
        for aa, rr in ((a - w * 1.25, r_in - 6), (a - w * .8, r_out), (a + w * .8, r_out), (a + w * 1.25, r_in - 6)):
            pts.append((cx + rr * math.cos(aa), cy + rr * math.sin(aa)))
        m = union(m, poly(pts))
    return minus(m, ellipse((cx - hole, cy - hole, cx + hole, cy + hole)))


def icon_settings():
    g = gear_mask(256, 256, 196, 150, 9, 62)
    layers = [outline(g, 6)]
    layers.append(fill(g, [(0, hexc('eef4f0')), (.45, hexc('9fb3b0')), (1, hexc('46595a'))], 120))
    layers.append(grain(g, 10, 13))
    ring = minus(ellipse((256 - 112, 256 - 112, 256 + 112, 256 + 112)), ellipse((256 - 86, 256 - 86, 256 + 86, 256 + 86)))
    layers.append(fill(ring, [(0, hexc('5d7373', 160)), (1, hexc('f1fbf8', 160))], 120))
    layers.append(bevel(g, 14, 150, 140))
    hub = ImageChops.multiply(ellipse((256 - 86, 256 - 86, 256 + 86, 256 + 86)), g)
    layers.append(fill(hub, [(0, hexc('58d3bd')), (1, hexc('147567'))], 120))
    layers.append(bevel(hub, 8, 120, 100))
    hole = ellipse((256 - 62, 256 - 62, 256 + 62, 256 + 62))
    layers.append(inner_shadow(ImageChops.multiply(ellipse((256 - 70, 256 - 70, 256 + 70, 256 + 70)), g), 6, 120))
    layers.append(gloss(g, (110, 70, 330, 190), 120))
    _ = hole
    return finish(layers, shadow_of=g)


def bobber_layers(cx=256, top=40, bottom=474, scale=1.0):
    """The float (찌): a cork body, red cap and a lit antenna."""
    s = scale
    ant = rrect((cx - 9 * s, top, cx + 9 * s, top + 140 * s), 9 * s)
    tip = rrect((cx - 11 * s, top, cx + 11 * s, top + 46 * s), 11 * s)
    body = ellipse((cx - 92 * s, top + 120 * s, cx + 92 * s, top + 360 * s))
    cap = ImageChops.multiply(body, rrect((0, 0, S, int(top + 230 * s)), 0))
    stem = rrect((cx - 10 * s, top + 340 * s, cx + 10 * s, bottom), 8 * s)
    band = ImageChops.multiply(body, rrect((0, int(top + 222 * s), S, int(top + 238 * s)), 0))
    whole = union(ant, tip, body, stem)
    L = [outline(whole, 6)]
    L.append(fill(stem, [(0, hexc('3a3a32')), (1, hexc('15140f'))], 0))
    L.append(fill(ant, [(0, hexc('ffffff')), (1, hexc('c9c3b0'))], 0))
    L.append(fill(tip, [(0, hexc('ffe066')), (1, hexc('ff7a1a'))], 0))
    L.append(fill(body, [(0, hexc('fffaf0')), (.6, hexc('e9dfc8')), (1, hexc('a4977a'))], 0))
    L.append(fill(cap, [(0, hexc('ff6b5a')), (.5, hexc('e0322a')), (1, hexc('8e1410'))], 0))
    L.append(solid(band, hexc('11161a', 220)))
    L.append(bevel(body, 16, 140, 140))
    L.append(gloss(body, (cx - 70 * s, top + 140 * s, cx - 4 * s, top + 220 * s), 200))
    L.append(bevel(tip, 6, 130, 80))
    return L, whole


def icon_float():
    L, whole = bobber_layers()
    return finish(L, shadow_of=whole)


def icon_start():
    """The start button's mark: the float riding a ring of water."""
    ring = minus(ellipse((70, 330, 442, 470)), ellipse((112, 352, 400, 448)))
    ring2 = minus(ellipse((140, 360, 372, 440)), ellipse((166, 372, 346, 428)))
    L = [solid(ring.filter(ImageFilter.GaussianBlur(2)), hexc('e8fff8', 200)),
         solid(ring2.filter(ImageFilter.GaussianBlur(2)), hexc('e8fff8', 150))]
    B, whole = bobber_layers(256, 24, 420, .92)
    L += B
    return finish(L, shadow_of=whole)


def icon_worm():
    pts = bezier((84, 360), (150, 120), (330, 470), (430, 170), 90)
    body = tube(pts, 30, 22)
    L = [outline(body, 6)]
    L.append(fill(body, [(0, hexc('f3a29a')), (.5, hexc('cf6a62')), (1, hexc('7c2d2a'))], 100))
    rings = mask()
    d = ImageDraw.Draw(rings)
    for i in range(6, len(pts) - 6, 7):
        x, y = pts[i]
        x2, y2 = pts[i + 1]
        a = math.atan2(y2 - y, x2 - x) + math.pi / 2
        d.line([(x + 34 * math.cos(a), y + 34 * math.sin(a)), (x - 34 * math.cos(a), y - 34 * math.sin(a))], fill=255, width=5)
    L.append(solid(ImageChops.multiply(rings.filter(ImageFilter.GaussianBlur(1.5)), body), hexc('6d2421', 140)))
    clit = tube(pts[30:42], 33, 33)
    L.append(fill(ImageChops.multiply(clit, body), [(0, hexc('f7b8a8')), (1, hexc('d2847a'))], 90))
    L.append(bevel(body, 12, 150, 130))
    L.append(grain(body, 12, 17))
    spec = ImageChops.multiply(stroke_mask([(x - 8, y - 12) for x, y in pts[8:80]], 8), body)
    L.append(solid(spec.filter(ImageFilter.GaussianBlur(3)), hexc('fff2ee', 150)))
    return finish(L, shadow_of=body)


def icon_shrimp():
    pts = bezier((380, 150), (470, 330), (300, 470), (140, 360), 80)
    body = tube(pts, 64, 26)
    fan = poly([(150, 360), (70, 300), (96, 372), (66, 430), (150, 380)])
    head = ellipse((300, 96, 450, 230))
    shell = union(body, fan, head)
    L = [outline(shell, 6)]
    # feelers and legs behind
    feel = union(stroke_mask(bezier((410, 120), (380, 40), (250, 40), (150, 90)), 6), stroke_mask(bezier((420, 128), (430, 50), (340, 20), (250, 30)), 5))
    legs = mask()
    d = ImageDraw.Draw(legs)
    for i in range(5):
        x, y = pts[18 + i * 9]
        d.line([(x - 10, y + 10), (x - 46, y + 50)], fill=255, width=7)
    L.append(solid(union(feel, legs), hexc('a8441c', 230)))
    L.append(fill(shell, [(0, hexc('ffc08a')), (.5, hexc('f2763a')), (1, hexc('a33714'))], 110))
    seg = mask()
    d = ImageDraw.Draw(seg)
    for i in range(8, len(pts) - 6, 9):
        x, y = pts[i]
        x2, y2 = pts[i + 1]
        a = math.atan2(y2 - y, x2 - x) + math.pi / 2
        d.line([(x + 70 * math.cos(a), y + 70 * math.sin(a)), (x - 70 * math.cos(a), y - 70 * math.sin(a))], fill=255, width=6)
    L.append(solid(ImageChops.multiply(seg, body).filter(ImageFilter.GaussianBlur(1.5)), hexc('8a2a0c', 150)))
    L.append(bevel(shell, 14, 150, 120))
    L.append(grain(shell, 12, 19))
    L.append(gloss(shell, (330, 110, 420, 170), 160))
    L.append(solid(ellipse((396, 140, 422, 166)), hexc('1a0d08')))
    L.append(solid(ellipse((402, 144, 410, 152)), hexc('ffffff')))
    return finish(L, shadow_of=shell)


def icon_minnow():
    fish = fish_mask(276, 262, 300, 120)
    L = [outline(fish, 6)]
    L.append(fill(fish, [(0, hexc('7fa7a4')), (.42, hexc('dfeeea')), (.58, hexc('f6fbf8')), (1, hexc('9aa8a2'))], 90))
    stripe = ImageChops.multiply(stroke_mask([(150, 262), (410, 254)], 12), fish)
    L.append(solid(stripe.filter(ImageFilter.GaussianBlur(2)), hexc('2f6b6a', 170)))
    scale = mask()
    d = ImageDraw.Draw(scale)
    for x in range(170, 400, 22):
        for y in range(214, 310, 22):
            d.arc((x, y, x + 26, y + 26), 200, 340, fill=255, width=2)
    L.append(solid(ImageChops.multiply(scale, fish), hexc('5d8582', 90)))
    L.append(bevel(fish, 12, 150, 130))
    L.append(gloss(fish, (220, 206, 380, 246), 170))
    L.append(solid(ellipse((370, 240, 396, 266)), hexc('f6f0d0')))
    L.append(solid(ellipse((377, 246, 391, 260)), hexc('0e1414')))
    fin = poly([(250, 210), (300, 170), (320, 214)])
    L.insert(1, fill(fin, [(0, hexc('9fbcb8')), (1, hexc('557a78'))], 90))
    return finish(L, shadow_of=union(fish, fin))


def icon_lure():
    spoon = ellipse((96, 176, 404, 304))
    spoon = spoon.rotate(-24, resample=Image.BICUBIC, center=(250, 240))
    L = [outline(spoon, 6)]
    L.append(fill(spoon, [(0, hexc('fff6cf')), (.35, hexc('e8b23a')), (.7, hexc('9c5f0e')), (1, hexc('ffe7a0'))], 135))
    dots = mask()
    d = ImageDraw.Draw(dots)
    for i in range(4):
        x = 180 + i * 46
        d.polygon([(x, 160), (x + 22, 160), (x + 22 - 60, 360), (x - 60, 360)], fill=255)
    L.append(solid(ImageChops.multiply(dots, spoon), hexc('c0391f', 150)))
    eye = ellipse((150, 166, 182, 198))
    L.append(solid(ImageChops.multiply(eye, spoon), hexc('fff6d0')))
    L.append(solid(ImageChops.multiply(ellipse((160, 176, 176, 192)), spoon), hexc('1a1208')))
    L.append(bevel(spoon, 14, 170, 150))
    L.append(gloss(spoon, (150, 170, 280, 230), 190))
    ring = minus(ellipse((354, 302, 404, 352)), ellipse((366, 314, 392, 340)))
    hook = stroke_mask(bezier((380, 352), (384, 452), (300, 470), (290, 410)), 12)
    barb = poly([(282, 400), (304, 412), (282, 432)])
    metal = union(ring, hook, barb)
    L.append(outline(metal, 4))
    L.append(fill(metal, [(0, hexc('f4f8f8')), (1, hexc('5d6a6c'))], 120))
    L.append(bevel(metal, 6, 140, 120))
    return finish(L, shadow_of=union(spoon, metal))


def cloud_mask(cx, cy, w):
    k = w / 300
    parts = [ellipse((cx - 150 * k, cy - 10 * k, cx + 150 * k, cy + 90 * k)),
             ellipse((cx - 120 * k, cy - 60 * k, cx - 10 * k, cy + 50 * k)),
             ellipse((cx - 50 * k, cy - 110 * k, cx + 90 * k, cy + 30 * k)),
             ellipse((cx + 40 * k, cy - 60 * k, cx + 150 * k, cy + 50 * k))]
    return union(*parts)


def cloud_layers(m, dark=False):
    top, mid, bot = (('d6e2e6', 'a7b8be', '6b7d86') if dark else ('ffffff', 'e3eef2', 'a9c0c8'))
    return [outline(m, 5, (20, 40, 50, 150)), fill(m, [(0, hexc(top)), (.55, hexc(mid)), (1, hexc(bot))], 90),
            bevel(m, 16, 120, 120), grain(m, 8, 23)]


def sun_layers(cx, cy, r):
    rays = mask()
    d = ImageDraw.Draw(rays)
    for i in range(12):
        a = i * math.pi / 6
        w = .13
        d.polygon([(cx + (r + 8) * math.cos(a - w), cy + (r + 8) * math.sin(a - w)),
                   (cx + (r * 1.62) * math.cos(a), cy + (r * 1.62) * math.sin(a)),
                   (cx + (r + 8) * math.cos(a + w), cy + (r + 8) * math.sin(a + w))], fill=255)
    disc = ellipse((cx - r, cy - r, cx + r, cy + r))
    glow = ellipse((cx - r * 1.45, cy - r * 1.45, cx + r * 1.45, cy + r * 1.45)).filter(ImageFilter.GaussianBlur(r * .3))
    L = [solid(glow, hexc('ffcf5a', 110)), outline(rays, 4, (90, 40, 0, 120)),
         fill(rays, [(0, hexc('ffe38a')), (1, hexc('f08d1c'))], 90), outline(disc, 5, (90, 40, 0, 160)),
         fill(disc, [(0, hexc('fff3b0')), (.5, hexc('ffc23a')), (1, hexc('e3780e'))], 110),
         bevel(disc, 14, 150, 120), gloss(disc, (cx - r * .7, cy - r * .8, cx + r * .1, cy - r * .1), 150)]
    return L, union(rays, disc)


def icon_sun():
    L, m = sun_layers(256, 256, 120)
    return finish(L, shadow_of=m)


def icon_moon():
    disc = ellipse((96, 76, 416, 396))
    bite = ellipse((190, 40, 470, 330))
    moon = minus(disc, bite)
    glow = moon.filter(ImageFilter.GaussianBlur(28))
    L = [solid(glow, hexc('cfe6ff', 120)), outline(moon, 5, (10, 20, 40, 170)),
         fill(moon, [(0, hexc('fffbe8')), (.6, hexc('e5dcb8')), (1, hexc('9d9370'))], 120)]
    craters = mask()
    d = ImageDraw.Draw(craters)
    for x, y, r in ((170, 200, 24), (150, 290, 16), (222, 330, 20), (130, 240, 10)):
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    L.append(inner_shadow(ImageChops.multiply(craters, moon), 6, 170))
    L.append(bevel(moon, 14, 150, 120))
    L.append(grain(moon, 16, 29))
    stars = mask()
    d = ImageDraw.Draw(stars)
    for x, y, r in ((380, 380, 16), (440, 300, 10), (330, 440, 8)):
        d.polygon([(x, y - r * 2), (x + r * .5, y - r * .5), (x + r * 2, y), (x + r * .5, y + r * .5),
                   (x, y + r * 2), (x - r * .5, y + r * .5), (x - r * 2, y), (x - r * .5, y - r * .5)], fill=255)
    L.append(solid(stars, hexc('fff2c4')))
    return finish(L, shadow_of=moon)


def icon_cloud():
    sun, sm = sun_layers(330, 170, 84)
    c = cloud_mask(236, 300, 330)
    return finish(sun + cloud_layers(c), shadow_of=union(sm, c))


def icon_overcast():
    back = cloud_mask(310, 210, 260)
    front = cloud_mask(226, 300, 330)
    return finish(cloud_layers(back, True) + cloud_layers(front), shadow_of=union(back, front))


def icon_rain():
    c = cloud_mask(256, 210, 340)
    drops = mask()
    d = ImageDraw.Draw(drops)
    for x, y in ((160, 340), (250, 370), (340, 340), (205, 430), (295, 450)):
        d.polygon([(x, y - 34), (x + 18, y + 6), (x - 18, y + 6)], fill=255)
        d.ellipse((x - 18, y - 12, x + 18, y + 24), fill=255)
    L = [outline(drops, 4, (0, 30, 60, 170)), fill(drops, [(0, hexc('c8f1ff')), (1, hexc('2f8fd6'))], 90),
         bevel(drops, 6, 160, 100)] + cloud_layers(c, True)
    return finish(L, shadow_of=union(c, drops))


def icon_fog():
    c = cloud_mask(256, 200, 320)
    bands = mask()
    d = ImageDraw.Draw(bands)
    for i, (x0, x1) in enumerate(((90, 400), (140, 440), (70, 360))):
        y = 330 + i * 46
        d.rounded_rectangle((x0, y, x1, y + 24), 12, fill=255)
    L = cloud_layers(c, True) + [outline(bands, 4, (20, 40, 50, 120)),
                                fill(bands, [(0, hexc('f4f8f8', 235)), (1, hexc('a8b8bc', 235))], 0), bevel(bands, 6, 120, 90)]
    return finish(L, shadow_of=union(c, bands))


def icon_bag():
    """A woven creel with a leather strap."""
    body = rrect((96, 180, 416, 440), 46)
    lid = rrect((84, 150, 428, 214), 24)
    strap = minus(ellipse((150, 40, 362, 260)), ellipse((176, 66, 336, 234)))
    strap = ImageChops.multiply(strap, rrect((0, 0, S, 180), 0))
    L = [outline(union(body, lid, strap), 6)]
    L.append(fill(strap, [(0, hexc('a0673a')), (1, hexc('4f2a12'))], 90))
    L.append(bevel(strap, 6, 120, 100))
    L.append(fill(body, [(0, hexc('e3b97a')), (.6, hexc('b07f42')), (1, hexc('6b461c'))], 90))
    weave = mask()
    d = ImageDraw.Draw(weave)
    for y in range(210, 440, 24):
        for x in range(90, 430, 40):
            off = 20 if (y // 24) % 2 else 0
            d.rounded_rectangle((x + off, y, x + off + 30, y + 16), 8, fill=255)
    wv = ImageChops.multiply(weave, body)
    L.append(fill(wv, [(0, hexc('f3d39a')), (1, hexc('9e6c30'))], 90))
    L.append(bevel(wv, 4, 120, 140))
    L.append(fill(lid, [(0, hexc('d9a86a')), (1, hexc('7b5022'))], 90))
    L.append(bevel(lid, 10, 140, 120))
    L.append(grain(union(body, lid), 18, 31))
    buckle = rrect((228, 186, 284, 236), 8)
    L.append(outline(buckle, 4))
    L.append(fill(buckle, [(0, hexc('fff0b8')), (1, hexc('9b6614'))], 120))
    L.append(bevel(buckle, 5, 150, 100))
    return finish(L, shadow_of=union(body, lid, strap))


def icon_log():
    """The catch log: a spiral notebook with a pencil."""
    book = rrect((110, 70, 400, 440), 24)
    L = [outline(book, 6)]
    L.append(fill(book, [(0, hexc('f6b552')), (.5, hexc('d68917')), (1, hexc('8a520a'))], 115))
    L.append(grain(book, 20, 37))
    label = rrect((170, 140, 360, 230), 12)
    L.append(fill(label, [(0, hexc('fffaf0')), (1, hexc('e2d6bc'))], 90))
    lines = mask()
    d = ImageDraw.Draw(lines)
    for y in (166, 188, 210):
        d.line([(188, y), (340, y)], fill=255, width=5)
    L.append(solid(ImageChops.multiply(lines, label), hexc('8a7a5a', 170)))
    L.append(inner_shadow(label, 6, 110))
    L.append(bevel(book, 14, 130, 120))
    rings = mask()
    d = ImageDraw.Draw(rings)
    for y in range(100, 420, 40):
        d.rounded_rectangle((90, y, 140, y + 18), 9, fill=255)
    L.append(outline(rings, 3))
    L.append(fill(rings, [(0, hexc('f2f6f6')), (1, hexc('5c6a6c'))], 90))
    pencil = poly([(300, 470), (452, 318), (480, 346), (328, 498)])
    pencil = poly([(286, 448), (430, 304), (462, 336), (318, 480)])
    tipm = poly([(286, 448), (318, 480), (262, 500)])
    lead = poly([(262, 500), (276, 472), (290, 486)])
    L.append(outline(union(pencil, tipm), 5))
    L.append(fill(pencil, [(0, hexc('5fd0bb')), (1, hexc('146d60'))], 45))
    L.append(fill(tipm, [(0, hexc('f6dcb0')), (1, hexc('b88a52'))], 45))
    L.append(solid(lead, hexc('202020')))
    L.append(bevel(pencil, 6, 140, 110))
    return finish(L, shadow_of=union(book, pencil, tipm))


def speaker_mask():
    box = rrect((90, 196, 170, 316), 10)
    cone = poly([(150, 206), (262, 110), (262, 402), (150, 306)])
    return union(box, cone)


def icon_sound(on=True):
    sp = speaker_mask()
    L = [outline(sp, 6), fill(sp, [(0, hexc('f4f8f6')), (.5, hexc('b9c8c5')), (1, hexc('5d706d'))], 110),
         bevel(sp, 12, 150, 130), grain(sp, 10, 41)]
    if on:
        waves = mask()
        d = ImageDraw.Draw(waves)
        for r, wdt in ((70, 22), (126, 22), (182, 20)):
            d.arc((262 - r, 256 - r, 262 + r, 256 + r), -48, 48, fill=255, width=wdt)
        L += [outline(waves, 4), fill(waves, [(0, hexc('8ff0dc')), (1, hexc('1f8f7b'))], 0), bevel(waves, 6, 150, 100)]
        return finish(L, shadow_of=union(sp, waves))
    cross = union(stroke_mask([(310, 190), (430, 322)], 30), stroke_mask([(430, 190), (310, 322)], 30))
    L += [outline(cross, 5), fill(cross, [(0, hexc('ff8a76')), (1, hexc('b02a1a'))], 90), bevel(cross, 8, 150, 100)]
    return finish(L, shadow_of=union(sp, cross))


def icon_pause():
    bars = union(rrect((146, 110, 226, 402), 26), rrect((286, 110, 366, 402), 26))
    L = [outline(bars, 6), fill(bars, [(0, hexc('fffaf0')), (.6, hexc('e2d8c4')), (1, hexc('988c72'))], 100),
         bevel(bars, 14, 150, 130), grain(bars, 10, 43)]
    return finish(L, shadow_of=bars)


def mouse_icon(which):
    body = rrect((136, 60, 376, 452), 120)
    split = mask()
    d = ImageDraw.Draw(split)
    d.line([(256, 60), (256, 210)], fill=255, width=10)
    d.line([(136, 210), (376, 210)], fill=255, width=10)
    left = ImageChops.multiply(body, rrect((0, 0, 251, 205), 0))
    right = ImageChops.multiply(body, rrect((261, 0, S, 205), 0))
    L = [outline(body, 6), fill(body, [(0, hexc('fbfdfc')), (.6, hexc('d0dad8')), (1, hexc('7d8e8c'))], 110),
         grain(body, 8, 47)]
    lit = left if which == 'left' else right
    L.append(fill(lit, [(0, hexc('ffc062')), (.6, hexc('e08a1c')), (1, hexc('9a560a'))], 100))
    L.append(solid(ImageChops.multiply(split, body), hexc('39484a', 210)))
    L.append(bevel(body, 16, 150, 140))
    L.append(bevel(lit, 8, 140, 90))
    wheel = rrect((242, 100, 270, 168), 14)
    L.append(fill(wheel, [(0, hexc('6b7a7c')), (1, hexc('1d2a2c'))], 90))
    L.append(gloss(body, (170, 230, 250, 330), 90))
    return finish(L, shadow_of=body)


ICONS = {
    'travel': icon_travel, 'aquarium': icon_aquarium, 'book': icon_book, 'settings': icon_settings,
    'float': icon_float, 'start': icon_start, 'worm': icon_worm, 'shrimp': icon_shrimp, 'minnow': icon_minnow,
    'lure': icon_lure, 'sun': icon_sun, 'moon': icon_moon, 'cloud': icon_cloud, 'overcast': icon_overcast,
    'rain': icon_rain, 'fog': icon_fog, 'bag': icon_bag, 'log': icon_log,
    'sound_on': lambda: icon_sound(True), 'sound_off': lambda: icon_sound(False), 'pause': icon_pause,
    'mouse_left': lambda: mouse_icon('left'), 'mouse_right': lambda: mouse_icon('right'),
}

if __name__ == '__main__':
    out = Path(sys.argv[1] if len(sys.argv) > 1 else 'ui/art')
    out.mkdir(parents=True, exist_ok=True)
    only = sys.argv[2:] or list(ICONS)
    for name in only:
        ICONS[name]().save(out / f'icon_{name}.png', optimize=True)
        print('icon', name)
