"""Redraw the markings of a fish whose picture was of another kind of fish.

python tools/fish/repaint.py seabass julmolgae ...

The pictures these were wrapped from showed a striped bass for the sea bass,
bars on the gudgeon, a leopard for the mandarin fish. Each function here keeps
the scales and the head of the skin and draws what the living fish wears
(identified photographs on iNaturalist, Korea and Japan, seen 2026-12-23).
Run it once on the skin it was written for: it reads the skin it writes, and
all of these are in the skins already (FISH_GUIDE.md tells how to go back). The
seeds are fixed. Rebuild the body with build_fish.py and "-" when a fin's
outline changed.
"""
import json
import re
import sys

import cv2
import numpy as np
from PIL import Image

import remouth
import skinmap

smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
wide = lambda a, sx, sy: cv2.GaussianBlur(a, (0, 0), sigmaX=max(sx, .01), sigmaY=max(sy, .01), borderType=cv2.BORDER_REPLICATE)
grey = lambda a: a @ np.array([.3, .59, .11], np.float32)


class Hide:
    """A skin, and where on the photograph each texel lies."""

    def __init__(self, name):
        self.name, self.spec, self.skin = name, skinmap.load(name), skinmap.skin_of(name)
        self.wrap = skinmap.Wrap(self.spec)
        h, w = self.skin.shape[:2]
        self.x, self.y = self.wrap.texels(h, w)
        self.round = np.empty((h, w), np.float32)  # photo pixels round the body from the back
        for n in range(w):
            self.round[:, n] = (np.arange(h) + .5) / h * self.wrap.around(float(self.x[0, n]))[0][-1]
        self.v = (np.arange(h, dtype=np.float32)[:, None] + .5) / h * np.ones((1, w), np.float32)
        edge = np.array(self.spec["jaw"]["edge"], float)
        self.behind = smooth(4, 40, np.interp(self.y, edge[:, 1], edge[:, 0]).astype(np.float32) - self.x)

    def noise(self, sx, sy, seed):
        """Soft unevenness, -1 to 1, in patches of sx by sy texels."""
        a = wide(np.random.default_rng(seed).standard_normal(self.x.shape).astype(np.float32), sx, sy)
        return np.clip(a / (a.std() * 2), -1, 1)

    def shingle(self, size, seed):
        """Rows of overlapping scales, -1 in the seams to 1 on the crowns."""
        x = self.x + self.noise(9, 9, seed) * size * .10
        y = self.round + self.noise(9, 9, seed + 1) * size * .10
        best = np.full(x.shape, -1.0, np.float32)
        row = np.floor(y / (size * .5))
        for step in (0, 1):  # A scale's free edge points to the tail and covers the next.
            r = row + step
            u = (x / size + .5 * (r % 2)) % 1.0
            w = (y / (size * .5) - r)
            rim = np.hypot((1 - u) * .82, w * .62)
            best = np.maximum(best, np.where(rim < .80, 1 - 2 * smooth(.50, .80, rim), -1))
        return best * (.8 + .2 * self.noise(5, 5, seed + 2))

    def wear(self, coat):
        share = self.behind[..., None]
        skinmap.save(self.name, self.skin * (1 - share) + coat * share)


class Sheet:
    """The fin sheet, in photo pixels."""

    def __init__(self, name, spec=None):
        self.path = skinmap.MODELS / f"{name}_fins.webp"
        spec = spec or skinmap.load(name)
        self.rgba = np.asarray(Image.open(self.path).convert("RGBA")).astype(np.float32) / 255
        points = [p for f in spec["fins"].values() for p in f["polygon"]]
        self.x0 = max(0, min(p[0] for p in points) - 24)
        self.y0 = max(0, min(p[1] for p in points + spec["top"] + spec["bottom"]) - 24)
        x1 = min(spec["photo_width"], spec["top"][-1][0] + 24)
        self.k = self.rgba.shape[1] / (x1 - self.x0)

    def clear(self, polygon, grow=3):
        hole = np.zeros(self.rgba.shape[:2], np.uint8)
        cv2.fillPoly(hole, [np.int32([[(x - self.x0) * self.k, (y - self.y0) * self.k] for x, y in polygon])], 1)
        self.rgba[cv2.dilate(hole, np.ones((grow, grow), np.uint8)) > 0, 3] = 0

    def fan(self, root, rim, rays, base, tip, clear=.45, spots=None, seed=1, solid=0.0):
        """A fin of branching rays from the root line to the rim. Colours 0..1;
        clear: how solid the membrane is between them (Skin.gdshader cuts away what
        is less than half there, so a clear fin is pale, not absent); solid: how far out the
        flesh of the root covers it; spots: (rows, darkness) of the pattern."""
        up = 4
        h, w = self.rgba.shape[:2]
        paint, hits = np.zeros((h * up, w * up, 4), np.float32), np.zeros((h * up, w * up), np.float32)
        s, t = np.meshgrid(np.linspace(0, 1, 1400), np.linspace(0, 1, 900))
        along = lambda line, f: np.stack([np.interp(f, np.linspace(0, 1, len(line)), np.array(line, float)[:, c]) for c in (0, 1)], -1)
        rim = np.array(rim, float)  # Round the corners the measuring left.
        dense = along(rim, np.linspace(0, 1, 400))
        for c in (0, 1):
            dense[1:-1, c] = wide(dense[:, c:c + 1].astype(np.float32), .01, 9)[1:-1, 0]
        at = along(root, s) * (1 - t[..., None]) + along(dense, s) * t[..., None]
        ray = np.abs(np.cos(np.pi * rays * s)) ** 14
        split = np.abs(np.cos(np.pi * rays * 2 * s)) ** 10
        ray = np.maximum(ray * (1 - .5 * smooth(.4, .8, t)), split * .8 * smooth(.35, .65, t))
        uneven = np.random.default_rng(seed).standard_normal((9, 9)).astype(np.float32)
        uneven = cv2.resize(uneven, (1400, 900), interpolation=cv2.INTER_CUBIC) * .05
        colour = np.array(base) * (1 - t[..., None]) + np.array(tip) * t[..., None]
        colour = colour * (1 - .30 * ray + uneven)[..., None]
        cover = np.clip(clear * (1 - .15 * t) + .3 * ray, 0, 1)
        if solid:
            flesh = smooth(solid, solid * .4, t)
            cover = cover * (1 - flesh) + flesh
        if spots:
            rows, dark = spots
            beat = np.cos(2 * np.pi * (rows * t + .18 * np.sin(s * 23 + seed)))
            dot = smooth(.35, .85, beat) * smooth(.15, .6, ray + .25) * smooth(.10, .22, t)
            colour = colour * (1 - dark * dot)[..., None]
            cover = np.maximum(cover, .85 * dot)
        cover = cover * smooth(1.0, .955, t)
        ij = np.clip(((at - [self.x0, self.y0]) * self.k * up).astype(int), 0, [w * up - 1, h * up - 1])
        flat = np.concatenate([colour, cover[..., None]], -1).reshape(-1, 4)
        key = ij[..., 1].ravel() * w * up + ij[..., 0].ravel()
        for c in range(4):
            paint[..., c] = np.bincount(key, flat[:, c], h * w * up * up).reshape(h * up, w * up)
        hits[:] = np.bincount(key, minlength=h * w * up * up).reshape(h * up, w * up)
        for r in (3, 5, 9):  # Close pinholes between the samples.
            gap = hits == 0
            near = cv2.blur(hits, (r, r))
            fill = gap & (near > 1e-6) if r == 3 else gap & (cv2.blur((hits > 0).astype(np.float32), (r, r)) > .55)
            paint[fill] = np.stack([cv2.blur(paint[..., c], (r, r)) for c in range(4)], -1)[fill] / near[fill, None]
            hits[fill] = 1
            paint[~gap] = paint[~gap] / hits[~gap, None]
            hits = (hits > 0).astype(np.float32)
        paint[..., :3] *= paint[..., 3:]
        small = cv2.resize(paint, (w, h), interpolation=cv2.INTER_AREA)
        a = small[..., 3:]
        rgb = np.where(a > .004, small[..., :3] / np.maximum(a, .004), 0)
        on = a[..., 0] > .004
        self.rgba[on] = np.concatenate([rgb, a], -1)[on]

    def tone(self, change):
        """Change the fins' colours, but not the eyes that share the sheet."""
        rgb = self.rgba[..., :3]
        eye = self.eye()[..., None]
        self.rgba[..., :3] = np.where(eye, rgb, np.clip(change(rgb), 0, 1))

    def eye(self):
        ex, ey = skinmap.load(self.path.stem[:-5])["eye"]["at"]
        y, x = np.mgrid[0:self.rgba.shape[0], 0:self.rgba.shape[1]]
        return np.hypot(x - (ex - self.x0) * self.k, y - (ey - self.y0) * self.k) < 48

    def save(self):
        rgb, a = self.rgba[..., :3].copy(), self.rgba[..., 3]
        known = (a > .02).astype(np.float32)
        for r in (2, 5, 12, 30):  # Colour runs on past the rim, so none of the sheet's dark rings it.
            near = wide(known, r, r)
            gap = (known == 0) & (near > 1e-3)
            rgb[gap] = (wide(rgb * known[..., None], r, r) / np.maximum(near, 1e-3)[..., None])[gap]
            known[gap] = 1
        out = np.concatenate([rgb, a[..., None]], -1)
        Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(self.path, quality=90, method=6, exact=True)


def respec(name, change):
    """Write changed fins or outlines back to the spec."""
    path = skinmap.HERE / f"{name}.json"
    spec = json.loads(path.read_text(encoding="utf-8"))
    change(spec)
    text = json.dumps(spec, ensure_ascii=False, indent=2)
    text = re.sub(r"\[\s+(-?[\d.]+),\s+(-?[\d.]+)\s+\]", r"[\1, \2]", text)
    text = re.sub(r"\[\s+((?:\[-?[\d.]+, -?[\d.]+\],?\s*)+)\]", lambda m: "[" + re.sub(r"\s*\n\s*", " ", m.group(1)).strip() + "]", text)
    path.write_text(text + "\n", encoding="utf-8", newline="")
    return spec


def seabass():
    """No stripes: a grey-green back running into plain silver."""
    hide = Hide("seabass")
    ground = wide(np.median(hide.skin[:, 60:980], axis=1, keepdims=True).repeat(1536, 1), .01, 60)
    long_ = wide(hide.skin, 60, 60)
    ground *= np.clip(grey(long_) / np.maximum(grey(wide(long_, 400, 1)), .05), .85, 1.15)[..., None]
    scales = hide.skin - wide(hide.skin, 3.5, 3.5)
    scales = np.clip(scales, -.10, .16) * .85
    # The stripes ran along rows of dark scales: take scales from between them.
    dark = smooth(.02, .10, grey(ground) - grey(wide(hide.skin, 3, 5)))
    plain = np.roll(scales, (0, 37), (0, 1))
    belly = np.concatenate([scales[430:600], scales[430:600][::-1]] * 3)[:768]
    scales = scales * (1 - dark[..., None]) + (belly * .8 + plain * .2) * dark[..., None]
    back = smooth(.42, .02, hide.v)[..., None]
    coat = ground * (1 - .30 * back) + np.array([.24, .29, .24], np.float32) * .30 * back + scales
    coat += np.array([.05, .055, .06], np.float32) * smooth(.30, .5, hide.v)[..., None]
    coat *= 1 + (.13 * hide.shingle(19, 3) + .05 * hide.noise(26, 10, 9))[..., None]
    hide.wear(coat)


def julmolgae():
    """Fine dark lines along the rows of scales, one broad band, no bars."""
    hide = Hide("julmolgae")
    soft = wide(hide.skin, 3, 3)
    scales = np.clip(hide.skin - soft, -.12, .16)
    # Along the fish over two bars' length: the bars go, the band stays.
    coat = np.stack([cv2.blur(soft[..., c], (263, 1), borderType=cv2.BORDER_REFLECT) for c in range(3)], -1)
    coat = coat * 1.12
    coat = coat * .8 + grey(coat)[..., None] * np.array([1.03, 1.0, .9], np.float32) * .2
    coat = coat * (1 + (.17 * hide.shingle(31, 6) + .06 * hide.noise(20, 9, 12))[..., None]) + scales
    x = np.arange(1536)
    band = np.array([np.argmin(wide(grey(coat), 20, 14)[300:470, n]) + 300 for n in x], float)
    band = np.polyval(np.polyfit(x[40:1100], band[40:1100], 3), np.clip(x, 0, 1200))
    ragged = hide.noise(9, 3, 4) * 3 + hide.noise(60, 20, 5) * 5
    for step, strength, thick in ((-185, .40, 6), (-138, .55, 7), (-92, .60, 7), (-48, .5, 6), (55, .55, 7), (98, .45, 6), (140, .30, 6)):
        spread = .55 + .45 * np.sin(np.pi * np.clip(x / 1300, .06, .94)) ** .7
        away = np.abs(hide.v * 768 - (band + step * spread)[None] + ragged)
        beads = .72 + .28 * np.cos(hide.x / 30 * 2 * np.pi)
        line = np.exp(-(away / thick) ** 2) * strength * beads * smooth(1.02, .86, hide.x / 1620)
        coat = coat * (1 - line[..., None]) + np.array([.12, .085, .05], np.float32) * line[..., None]
    hide.wear(coat)


def mandarin_fish():
    """Large dark rosettes, close-set, in a pale net."""
    hide = Hide("mandarin_fish")
    soft = wide(hide.skin, 3, 3)
    scales = np.clip(hide.skin - soft, -.10, .14)
    bright = np.percentile(soft[:, 40:1000], 78, axis=1).astype(np.float32)[:, None]
    ground = wide(bright.repeat(1536, 1), .01, 30) * np.array([1.0, 1.0, .98], np.float32)
    ground = ground * .72 + grey(ground)[..., None] * np.array([1.02, 1.0, .88], np.float32) * .28
    # Cells of a jittered brick wall, in photo pixels along and round the fish.
    rng = np.random.default_rng(11)
    px = hide.x + hide.noise(16, 16, 2) * 20 + hide.noise(5, 5, 32) * 6
    pr = hide.round + hide.noise(16, 16, 3) * 20 + hide.noise(5, 5, 33) * 6
    cell = 92.0
    seeds = []
    for row in range(-1, int(pr.max() / cell) + 3):
        for col in range(-1, int(px.max() / cell) + 3):
            seeds.append(((col + .5 * (row % 2) + rng.uniform(-.42, .42)) * cell, (row + rng.uniform(-.38, .38)) * cell * .92))
    away, who = _nearest_two(px, pr, np.array(seeds, np.float32))
    gap = away[..., 1] - away[..., 0]
    mood = rng.uniform(0, 1, len(seeds)).astype(np.float32)[who[..., 0]]
    # The net is thin over the back, broad low down, and broken here and there.
    slack = np.interp(hide.v, [0, .25, .6, .85], [-13, -5, 5, 16]) + hide.noise(26, 20, 40) * 11
    spot = smooth(7, 24, gap - slack + hide.noise(3.5, 3.5, 6) * 7)
    heart = smooth(34, 6, away[..., 0]) * .16 * smooth(-.2, .6, hide.noise(40, 40, 41))
    depth = np.interp(hide.v, [0, .10, .30, .62, .80, .90], [.92, .95, .88, .78, .40, .0]).astype(np.float32)
    # Saddles: here and there the rosettes run together over the back.
    saddle = smooth(.15, .6, hide.noise(70, 60, 8)) * smooth(.34, .12, hide.v)
    dark = np.maximum(spot, saddle * .85) * depth * (.80 + .20 * mood) * (1 - heart)
    ink = np.array([.17, .105, .055], np.float32) * (1 + .5 * mood[..., None])
    coat = ground * (1 - dark[..., None]) + ink * dark[..., None] + scales * (1 - .35 * dark[..., None])
    coat *= 1 + (.10 * hide.shingle(15, 50) + .08 * hide.noise(9, 9, 53))[..., None]
    head = _grown_spots(hide)
    share = hide.behind[..., None]
    skinmap.save(hide.name, head * (1 - share) + coat * share)


def _nearest_two(x, y, seeds):
    """Distances to the two nearest seeds, and which they are."""
    away, who = np.empty(x.shape + (2,), np.float32), np.empty(x.shape + (2,), np.int32)
    for row in range(x.shape[0]):
        d = np.hypot(x[row, :, None] - seeds[:, 0], y[row, :, None] - seeds[:, 1])
        near = np.argpartition(d, 1, axis=1)[:, :2]
        away[row], who[row] = np.take_along_axis(d, near, 1), near
    turned = away[..., 0] > away[..., 1]
    away[turned], who[turned] = away[turned][:, ::-1], who[turned][:, ::-1]
    return away, who


def _grown_spots(hide):
    """The head wears the flank's net too: its round spots grow till only the
    net is left between them. Eye, lips and the edges of the bones stay."""
    skin = hide.skin
    lum = grey(wide(skin, 2, 2))
    ground = wide(np.maximum(lum, wide(lum, 45, 45)), 30, 30)
    ex, ey = hide.spec["eye"]["at"]
    eye = np.hypot(hide.x - ex, hide.y - ey)
    lips = hide.wrap.to_mouth(hide.x, hide.y)
    spots = ((lum < ground * .66) & (eye > 62) & (lips > 34) & (hide.v < .66)).astype(np.uint8)
    spots = cv2.morphologyEx(spots, cv2.MORPH_OPEN, np.ones((7, 7), np.uint8))
    n, name, size, _ = cv2.connectedComponentsWithStats(spots)
    spots[np.isin(name, np.where(size[:, 4] < 130)[0])] = 0
    away, near = cv2.distanceTransformWithLabels(1 - spots, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_CCOMP)
    border = np.zeros(near.shape, np.uint8)
    border[:, 1:] |= (near[:, 1:] != near[:, :-1]).astype(np.uint8)
    border[1:] |= (near[1:] != near[:-1]).astype(np.uint8)
    line = cv2.distanceTransform(1 - border, cv2.DIST_L2, 5) + hide.noise(4, 4, 61) * 2.5
    grown = smooth(3.5, 8.5, line) * smooth(27, 17, away + hide.noise(6, 6, 62) * 5)
    grown *= smooth(58, 74, eye) * smooth(26, 46, lips) * np.interp(hide.v, [0, .5, .72], [1, .95, 0])
    dark = np.maximum(grown * .84, 0)[..., None].astype(np.float32)
    ink = np.array([.185, .115, .06], np.float32) * (.75 + .5 * lum / np.maximum(ground, .05))[..., None]
    return skin * (1 - dark) + np.minimum(skin, ink) * dark


def snakehead():
    """The breast fin was a black square of flank: a rounded, clear fan instead."""
    rim = [[1462, 330], [1420, 288], [1360, 276], [1305, 296], [1276, 340], [1278, 388], [1310, 424], [1365, 440], [1425, 430], [1464, 402]]
    old = skinmap.load("snakehead")
    sheet = Sheet("snakehead", old)
    sheet.clear(old["fins"]["pectoral"]["polygon"], 7)
    # Scraps of the pale backdrop between the fins.
    pale = (grey(sheet.rgba[..., :3]) > .42) & (np.ptp(sheet.rgba[..., :3], axis=2) < .12)
    keep = np.zeros(pale.shape, bool)
    x = np.arange(pale.shape[1]) / sheet.k + sheet.x0
    keep[:, x > 1100] = True
    pale = cv2.dilate((pale & ~keep).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    sheet.rgba[pale, 3] = 0
    spec = respec("snakehead", lambda s: s["fins"]["pectoral"].update(polygon=[[1482, 350]] + rim + [[1482, 394]]))
    sheet.fan([[1478, 356], [1478, 388]], rim, 17, [.40, .32, .20], [.36, .29, .19], .85, (3.5, .22), 3)
    sheet.tone(lambda c: c ** .80 * 1.10 + np.array([.045, .036, .018], np.float32) * smooth(.30, .02, grey(c))[..., None])
    sheet.save()
    hide = Hide("snakehead")  # The photograph was so dark that back and eye were lost.
    skinmap.save("snakehead", hide.skin ** .80 * 1.10 + np.array([.045, .036, .018], np.float32) * smooth(.30, .02, grey(hide.skin))[..., None])


def beodeulmaechi():
    """The tail root was a flat plate; the flank wanted its row of blotches."""
    old = skinmap.load("beodeulmaechi")
    sheet = Sheet("beodeulmaechi", old)
    sheet.clear(old["fins"]["caudal"]["polygon"], 9)
    rgb = sheet.rgba[..., :3]
    lit = grey(rgb)[..., None]
    sheet.rgba[..., :3] = (rgb * .75 + lit * .25) * np.where(lit > .5, .74, .92)
    sheet.rgba[..., 3] *= .92
    rim = [[330, 262], [180, 218], [60, 196], [20, 212], [44, 270], [90, 330], [128, 374], [100, 428], [64, 486], [84, 520], [170, 524], [320, 478]]
    breast = [[1500, 450], [1420, 446], [1320, 458], [1240, 498], [1212, 556], [1228, 616], [1288, 648], [1370, 622], [1450, 566], [1508, 502]]
    sheet.clear(old["fins"]["pectoral"]["polygon"], 9)
    sheet.fan([[1532, 460], [1532, 482]], breast, 14, [.47, .39, .26], [.52, .46, .35], .9, (5, .38), 8)
    respec("beodeulmaechi", lambda s: s["fins"]["pectoral"].update(polygon=[[1536, 456]] + breast + [[1536, 486]]))
    sheet.fan([[388, 276], [388, 464]], rim, 19, [.50, .42, .28], [.60, .55, .44], .85, (6, .55), 5, .12)
    sheet.save()
    hide = Hide("beodeulmaechi")
    skin = hide.skin
    lit = grey(skin)[..., None]
    skin = (skin * .66 + lit * np.array([1.04, .99, .88], np.float32) * .34) * .90
    hide.skin = skin  # The head loses its lime green with the rest.
    middle = hide.round / hide.round[-1] - .45 + hide.noise(20, 12, 3) * .012
    blots = np.zeros(hide.x.shape, np.float32)
    rng = np.random.default_rng(5)
    for n, at in enumerate(np.linspace(560, 1480, 8)):
        long_, high = rng.uniform(30, 44), rng.uniform(.050, .075)
        blots = np.maximum(blots, np.exp(-(((hide.x + hide.noise(12, 9, n + 20) * 12 - at) / long_) ** 2 + (middle / high) ** 2) ** 1.3))
    for n, at in enumerate(np.linspace(620, 1420, 5)):  # and fainter saddles above them
        blots = np.maximum(blots, .6 * np.exp(-(((hide.x - at) / 52) ** 2 + (hide.v / .22) ** 2) ** 1.5))
    last = int(np.searchsorted(hide.x[0], 480))  # Pale paste where the plate had been cut from:
    skin[:, :last] = skin[:, last:2 * last][:, ::-1]  # carry the flank on over it.
    coat = skin * (1 - .66 * blots[..., None]) + np.array([.10, .085, .07], np.float32) * .5 * blots[..., None]
    hide.wear(coat)


def crucian_carp():
    """A wet black head on a bronze fish: the photograph's shade, not its colour."""
    hide = Hide("crucian_carp")
    lit = hide.skin ** .66 * 1.04
    lit = lit * (1 - .22) + grey(lit)[..., None] * np.array([1.16, 1.0, .66], np.float32) * .22
    lit += np.array([.060, .046, .018], np.float32) * smooth(.45, .05, grey(lit))[..., None]
    share = (1 - .55 * hide.behind)[..., None]
    skinmap.save(hide.name, hide.skin * (1 - share) + lit * share)
    sheet = Sheet("crucian_carp")
    sheet.tone(lambda c: c ** .74 * .92 + np.array([.050, .038, .016], np.float32))
    sheet.save()


def shiri():
    """Less gold, and the dark band that runs under it from snout to tail."""
    hide = Hide("shiri")
    skin = hide.skin * .70 + grey(hide.skin)[..., None] * np.array([1.02, 1.0, .92], np.float32) * .30
    middle = np.interp(hide.x, [330, 700, 1100, 1500, 1620, 1720], [376, 418, 446, 466, 470, 474])
    away = np.abs(hide.y - middle + hide.noise(24, 5, 2) * 5 + hide.noise(5, 3, 3) * 2)
    band = smooth(23, 11, away) * smooth(1735, 1690, hide.x) * .72
    skinmap.save(hide.name, skin * (1 - band[..., None]) + np.array([.11, .10, .085], np.float32) * band[..., None])


def huinjul():
    """A blue ring was left where the picture's breast fin had been."""
    hide = Hide("huinjul")
    blue = ((hide.skin[..., 2] - hide.skin[..., 0] > .02) & (hide.x > 1330) & (hide.x < 1660) & (hide.y > 500) & (hide.y < 660)).astype(np.uint8)
    blue = cv2.dilate(blue, np.ones((13, 13), np.uint8))
    healed = np.roll(hide.skin, 330, axis=1)  # Scales from further back, at the same height.
    tone = wide(hide.skin * (1 - blue[..., None]), 40, 24) / np.maximum(wide(1 - blue.astype(np.float32), 40, 24), .02)[..., None]
    healed = tone + healed - wide(healed, 20, 20)
    ease = wide(blue.astype(np.float32), 6, 6)[..., None]
    skinmap.save(hide.name, hide.skin * (1 - ease) + healed * ease)


def rhodeus_uyekii():
    """The stripe on the tail is blue-green."""
    hide = Hide("rhodeus_uyekii")
    thick = np.interp(hide.x, [340, 620, 1080], [17, 14, 5])
    ragged = hide.noise(16, 4, 3) * 4 + hide.noise(4, 3, 4) * 2
    band = np.exp(-np.abs((hide.y - 460 + ragged) / thick) ** 1.6) * smooth(1080, 560, hide.x) * .66
    skinmap.save(hide.name, hide.skin * (1 - band[..., None]) + np.array([.07, .37, .40], np.float32) * (.6 + grey(hide.skin)[..., None]) * band[..., None])


def bluegill():
    """The throat was burnt white."""
    hide = Hide("bluegill")
    lit = grey(hide.skin)[..., None]
    skinmap.save(hide.name, hide.skin * np.where(lit > .62, (.62 + (lit - .62) * .38) / np.maximum(lit, .01), 1))


def pale_chub():
    """Fins burnt white, with a torn rim."""
    sheet = Sheet("pale_chub")
    _rim(sheet, 0, 3.0)
    sheet.tone(lambda c: c * (lambda lit: np.where(lit > .5, (.5 + (lit - .5) * .45) / np.maximum(lit, .01), 1))(grey(c)[..., None]))
    sheet.save()


def bingeo():
    """Fins of a pale fish, cut from a black backdrop: off with the black rim."""
    sheet = Sheet("bingeo")
    _rim(sheet, 5, 1.2)
    sheet.tone(lambda c: c ** .7 * .55 + np.array([.62, .61, .58], np.float32) * .38)
    sheet.save()


def nuchi():
    _barbel("nuchi")


def sarcocheilichthys_variegatus_wakiyae():
    _barbel("sarcocheilichthys_variegatus_wakiyae")


def _barbel(name):
    """Barbels take their colour from one dot on the fin sheet: these were white."""
    sheet = Sheet(name)
    y, x = np.mgrid[0:sheet.rgba.shape[0], 0:sheet.rgba.shape[1]]
    for strand in skinmap.load(name)["strands"]:
        cx, cy = strand["colour_at"]
        dot = np.hypot(x - (cx - sheet.x0) * sheet.k, y - (cy - sheet.y0) * sheet.k) < 9
        sheet.rgba[dot, :3] = sheet.rgba[dot, :3] * .35 + np.array([.42, .34, .25], np.float32) * .55
    sheet.save()


def _rim(sheet, shave, soften):
    """Take `shave` texels off every fin and smooth what is left of its rim. The eyes stay."""
    keep = sheet.rgba.copy()
    a = (keep[..., 3] > .5).astype(np.uint8)
    if shave:
        a = cv2.erode(a, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (shave * 2 + 1,) * 2))
    a = smooth(.35, .65, wide(a.astype(np.float32), soften, soften))
    sheet.rgba[..., 3] = np.minimum(keep[..., 3], a) if shave else a * np.maximum(keep[..., 3], .7)
    eye = sheet.eye()
    sheet.rgba[eye] = keep[eye]


def minnow():
    """Medaka: pale and half clear, a fine dark line, a long low anal fin."""
    # The living fish has a flat crown and a mouth that opens upward.
    remouth.move("minnow", [[1952, 226], [1968, 212], [1984, 201], [1998, 194]], None, {
        "top": [[1750, 122], [1850, 137], [1920, 152], [1960, 165], [1985, 177], [1998, 187]],
        "bottom": [[1800, 352], [1860, 318], [1920, 280], [1960, 247], [1985, 221], [1998, 203]]})
    old = skinmap.load("minnow")
    sheet = Sheet("minnow", old)
    for fin in old["fins"].values():
        sheet.clear(fin["polygon"], 9)
    fins = {  # root, rim, rays. The sheet keeps its place while something stays above y 24.
        "caudal": ([[350, 204], [350, 296]], [[330, 186], [240, 158], [130, 126], [40, 106], [12, 130], [24, 200], [30, 250], [24, 310], [12, 386], [44, 414], [140, 384], [240, 340], [330, 312]], 15),
        "dorsal": ([[760, 124], [560, 172]], [[748, 96], [706, 44], [650, 20], [590, 34], [540, 76], [516, 130], [538, 166]], 6),
        "anal": ([[1040, 390], [760, 354], [480, 308]], [[1024, 420], [930, 452], [820, 450], [700, 422], [600, 394], [510, 366], [456, 338], [462, 312]], 18),
        "pelvic": ([[1094, 394], [1064, 398]], [[1082, 414], [1030, 442], [975, 454], [950, 440], [970, 418], [1030, 402]], 6),
        "pectoral": ([[1592, 234], [1592, 256]], [[1560, 222], [1480, 206], [1400, 204], [1350, 218], [1345, 240], [1390, 262], [1480, 272], [1560, 268]], 10),
    }
    for seed, (root, rim, rays) in enumerate(fins.values()):
        sheet.fan(root, rim, rays, [.66, .62, .44], [.74, .74, .64], .82, None, seed)
    respec("minnow", lambda s: [s["fins"][tag].update(polygon=root + rim[::-1]) for tag, (root, rim, _) in fins.items()])
    sheet.save()
    hide = Hide("minnow")
    skin = hide.skin
    lit = grey(skin)[..., None]
    pale = lit * np.array([1.02, 1.0, .86], np.float32)
    skin = skin * .38 + pale * .62
    skin = skin * .80 + np.array([.62, .60, .47], np.float32) * .20
    hide.skin = skin
    line = np.exp(-((hide.v - .455 + hide.noise(30, 4, 2) * .004) / .008) ** 2) * smooth(1500, 1300, hide.x) * .6
    ridge = smooth(.055, .0, hide.v) * .5
    pepper = smooth(.55, .95, hide.noise(1.6, 1.6, 7)) * smooth(.45, .10, hide.v) * .35
    dark = np.maximum(np.maximum(line, ridge), pepper)[..., None]
    hide.wear(skin * (1 - dark) + np.array([.17, .15, .11], np.float32) * dark)


def _blank(name, boxes, near=40):
    """Where the measured outline took in bare backdrop (between head spines,
    under a forehead hump) the builder left its dark fill on the skin, and from
    the front it showed as black patches. Paint them from the skin around, and
    flatten the relief there. boxes are (u0, v0, u1, v1) shares of the skin; near is how far from the
    builder's dark a texel still counts as bare."""
    paths = {tag: skinmap.MODELS / f"{name}_{tag}.webp" for tag in ("body", "normal")}
    body = np.array(Image.open(paths["body"]).convert("RGB"))
    h, w = body.shape[:2]
    bare = np.linalg.norm(body.astype(np.float32) - np.array([33, 18, 15], np.float32), axis=2) < near
    mask = np.zeros((h, w), np.uint8)
    for u0, v0, u1, v1 in boxes:
        part = (slice(int(v0 * h), int(v1 * h)), slice(int(u0 * w), int(u1 * w)))
        mask[part] = bare[part]
    mask = cv2.dilate(mask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11)))
    Image.fromarray(cv2.inpaint(body, mask, 9, cv2.INPAINT_TELEA)).save(paths["body"], quality=88)
    normal = np.array(Image.open(paths["normal"]).convert("RGB")).astype(np.float32)
    soft = wide(cv2.resize(mask.astype(np.float32), normal.shape[1::-1]), 3, 3)[..., None]
    normal = normal * (1 - soft) + np.array([128, 128, 255], np.float32) * soft
    Image.fromarray(np.clip(normal + .5, 0, 255).astype(np.uint8)).save(paths["normal"], quality=88)


def hokdom():
    _blank("hokdom", [(.82, 0, .91, .24), (.935, .66, .992, .97)], near=110)


def sseombaengi():
    _blank("sseombaengi", [(.62, 0, .775, .23), (.775, 0, .825, .14), (.825, 0, .93, .23)])


if __name__ == "__main__":
    for name in sys.argv[1:]:
        globals()[name]()
        print("painted", name)
