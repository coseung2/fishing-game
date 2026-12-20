"""Paints one small landscape card per place into ui/art/place_<id>.webp.

They are the thumbnails of the travel cards: a painted view of each place
(its water, its shore and its light), not a screenshot, so they need no
renderer. Run from fishing_3d:  python3 -I tools/ui/make_place_cards.py [out]
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 800, 480
OUT_W, OUT_H = 400, 200
CROP_TOP = 50  # 2:1 window of the painted 5:3 scene
CORNER = 16


def hexf(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32) / 255


class Card:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.img = np.zeros((H, W, 3), np.float32)
        self.ys = np.arange(H, dtype=np.float32)[:, None]
        self.xs = np.arange(W, dtype=np.float32)[None, :]
        self.horizon = H * .55
        self.sky_top = self.sky_low = None

    # ---- noise
    def noise1(self, n, octaves=5, rough=.5, scale=1.0):
        x = np.linspace(0, scale, n)
        out = np.zeros(n)
        amp, freq = 1.0, 1.0
        for _ in range(octaves):
            phase = self.rng.uniform(0, 100)
            pts = self.rng.uniform(-1, 1, int(freq * 8) + 3)
            xi = (x * freq * 8 + phase) % (len(pts) - 2)
            i = xi.astype(int)
            t = xi - i
            t = t * t * (3 - 2 * t)
            out += amp * (pts[i] * (1 - t) + pts[i + 1] * t)
            amp *= rough
            freq *= 2
        return out

    def noise2(self, scale=60, amp=1.0):
        small = self.rng.uniform(-1, 1, (H // scale + 2, W // scale + 2))
        im = Image.fromarray(((small + 1) * 127.5).astype(np.uint8)).resize((W + scale, H + scale), Image.BICUBIC)
        return (np.asarray(im, np.float32)[:H, :W] / 127.5 - 1) * amp

    # ---- layers
    def sky(self, top, mid, low, horizon=None):
        if horizon is not None:
            self.horizon = horizon
        t = np.clip(self.ys / self.horizon, 0, 1)[..., None]
        a, b, c = hexf(top), hexf(mid), hexf(low)
        col = np.where(t < .6, a + (b - a) * (t / .6), b + (c - b) * ((t - .6) / .4))
        self.img[:] = np.broadcast_to(col, (H, W, 3))
        self.sky_top, self.sky_low = a, c

    def glow(self, cx, cy, r, color, strength=1.0):
        d = np.sqrt((self.xs - cx) ** 2 + (self.ys - cy) ** 2) / r
        k = np.clip(1 - d, 0, 1) ** 2 * strength
        self.img += k[..., None] * hexf(color)

    def disc(self, cx, cy, r, color, soft=2):
        d = np.sqrt((self.xs - cx) ** 2 + (self.ys - cy) ** 2)
        k = np.clip((r - d) / soft, 0, 1)
        self.blend(k, hexf(color))

    def blend(self, alpha, color):
        a = alpha[..., None] if alpha.ndim == 2 else alpha
        self.img = self.img * (1 - a) + color * a

    def clouds(self, y0, y1, color, amount=.5, scale=90):
        n = self.noise2(scale, 1.0) + .5 * self.noise2(scale // 3, 1.0)
        band = np.clip((self.ys - y0) / (y1 - y0), 0, 1)
        band = np.sin(band * math.pi)
        k = np.clip((n - .2) * 1.6, 0, 1) * band * amount
        self.blend(k, hexf(color))

    def ridge(self, base, amp, color, haze=0.0, rough=.55, octaves=6, top_color=None, scale=1.0, shape=None):
        h = self.noise1(W, octaves, rough, scale)
        if shape is not None:
            h = h * .25 + shape
        line = base - amp * h
        fillm = (self.ys >= line[None, :]).astype(np.float32)
        edge = np.clip((self.ys - line[None, :]) / 1.5, 0, 1)
        c = hexf(color)
        col = np.broadcast_to(c, (H, W, 3)).copy()
        if top_color is not None:
            t = np.clip((self.ys - line[None, :]) / max(amp * .9, 1), 0, 1)[..., None]
            col = hexf(top_color) * (1 - t) + c * t
        if haze:
            hz = self.sky_low
            col = col * (1 - haze) + hz * haze
        tex = self.noise2(8, .04)[..., None]
        col = col + tex
        self.img = self.img * (1 - edge[..., None]) + col * edge[..., None]
        return line

    def water(self, top, deep, reflect=.45, start=None, ripple=.06, shine=None):
        y0 = self.horizon if start is None else start
        mirror = self.img.copy()
        t = np.clip((self.ys - y0) / (H - y0), 0, 1)
        base = hexf(top) * (1 - t[..., None]) + hexf(deep) * t[..., None]
        # reflection of what is above the line, flipped and smeared
        idx = np.clip((2 * y0 - self.ys).astype(int), 0, H - 1)[:, 0]
        refl = mirror[idx, :, :]
        refl = np.asarray(Image.fromarray((np.clip(refl, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(3)), np.float32) / 255
        k = reflect * (1 - t * .7)
        col = base * (1 - k[..., None]) + refl * k[..., None]
        # ripples: horizontal streaks that thicken towards the viewer
        small = self.rng.uniform(-1, 1, (H // 3 + 2, W // 46 + 2))
        rip = np.asarray(Image.fromarray(((small + 1) * 127.5).astype(np.uint8)).resize((W, H), Image.BICUBIC), np.float32) / 255
        streak = np.clip((rip - .5) * 1.8 + .5, 0, 1)
        col += (streak[..., None] - .5) * ripple * (0.4 + t[..., None])
        if shine is not None:
            cx, w, color = shine
            band = np.exp(-((self.xs - cx) / w) ** 2) * (1 - t) ** .6
            sp = np.clip(streak * 2.2 - 1.25, 0, 1) * band
            col += sp[..., None] * hexf(color) * .9
        mask = (self.ys >= y0).astype(np.float32)
        self.img = self.img * (1 - mask[..., None]) + col * mask[..., None]

    def mist(self, y, thick, color, amount=.6):
        n = self.noise2(110, .5) + .5
        k = np.exp(-((self.ys - y) / thick) ** 2) * amount * np.clip(n, 0, 1)
        self.blend(k, hexf(color))

    def shape(self, draw_fn, color, blur=0, alpha=1.0, shade=None):
        m = Image.new('L', (W, H), 0)
        draw_fn(ImageDraw.Draw(m))
        if blur:
            m = m.filter(ImageFilter.GaussianBlur(blur))
        k = np.asarray(m, np.float32) / 255 * alpha
        c = np.broadcast_to(hexf(color), (H, W, 3)).copy()
        if shade is not None:
            top, bottom, y0, y1 = shade
            t = np.clip((self.ys - y0) / (y1 - y0), 0, 1)[..., None]
            c = hexf(top) * (1 - t) + hexf(bottom) * t
        c = c + self.noise2(5, .035)[..., None]
        self.blend(k, c)
        return k

    def finish(self):
        # vignette, a touch of bloom and grain
        d = np.sqrt(((self.xs - W / 2) / (W * .62)) ** 2 + ((self.ys - H * .46) / (H * .72)) ** 2)
        self.img *= (1 - np.clip(d - .55, 0, 1) * .55)[..., None]
        im = Image.fromarray((np.clip(self.img, 0, 1) * 255).astype(np.uint8))
        bright = im.point(lambda v: max(0, v - 190) * 3).filter(ImageFilter.GaussianBlur(14))
        arr = np.asarray(im, np.float32) / 255 + np.asarray(bright, np.float32) / 255 * .35
        arr += self.rng.normal(0, .012, (H, W, 1))
        out = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
        out = out.crop((0, CROP_TOP, W, CROP_TOP + W // 2)).resize((OUT_W, OUT_H), Image.LANCZOS).convert('RGBA')
        # rounded corners in the alpha, so a plain TextureRect shows a soft card
        big = Image.new('L', (OUT_W * 4, OUT_H * 4), 0)
        ImageDraw.Draw(big).rounded_rectangle((0, 0, OUT_W * 4 - 1, OUT_H * 4 - 1), CORNER * 4, fill=255)
        out.putalpha(big.resize((OUT_W, OUT_H), Image.LANCZOS))
        return out


def trees(c, ys, x0, x1, step, h0, h1, color, kind='round', seed=0):
    rng = np.random.default_rng(seed)

    def draw(d):
        x = x0
        while x < x1:
            base = ys[int(min(W - 1, max(0, x)))] if hasattr(ys, '__len__') else ys
            h = rng.uniform(h0, h1)
            w = h * rng.uniform(.38, .55)
            if kind == 'pine':
                for k in range(4):
                    yy = base - h * (k / 4)
                    ww = w * (1 - k / 4.5)
                    d.polygon([(x - ww, yy), (x + ww, yy), (x, yy - h * .45)], fill=255)
            elif kind == 'cypress':
                d.polygon([(x - w * .18, base), (x + w * .18, base), (x + w * .08, base - h * .6), (x - w * .08, base - h * .6)], fill=255)
                d.polygon([(x - w * .5, base + 4), (x + w * .5, base + 4), (x + w * .18, base - h * .15), (x - w * .18, base - h * .15)], fill=255)
                for k in range(4):
                    yy = base - h * (.55 + k * .12)
                    d.ellipse((x - w * (.9 - k * .15), yy - h * .1, x + w * (.9 - k * .15), yy + h * .08), fill=255)
            elif kind == 'palm':
                d.line([(x, base), (x + w * .3, base - h)], fill=255, width=4)
                for a in range(7):
                    ang = a * math.pi / 3.5 + .2
                    d.line([(x + w * .3, base - h), (x + w * .3 + math.cos(ang) * w, base - h + math.sin(ang) * w * .5 + w * .25)], fill=255, width=5)
            else:
                d.ellipse((x - w, base - h, x + w, base + h * .1), fill=255)
                d.ellipse((x - w * .7, base - h * 1.15, x + w * .7, base - h * .4), fill=255)
            x += step * rng.uniform(.6, 1.3)
    return draw


def reeds(c, y, x0, x1, n, h, color, seed=0):
    rng = np.random.default_rng(seed)

    def draw(d):
        for _ in range(n):
            x = rng.uniform(x0, x1)
            hh = h * rng.uniform(.5, 1.1)
            lean = rng.uniform(-14, 14)
            yb = y + rng.uniform(-6, 10)
            d.line([(x, yb), (x + lean, yb - hh)], fill=255, width=int(rng.integers(2, 4)))
            if rng.random() < .3:
                d.ellipse((x + lean - 3, yb - hh - 14, x + lean + 3, yb - hh + 4), fill=255)
    c.shape(draw, color)


def sanbit_reservoir():
    c = Card(11)
    c.sky('7fb3c9', 'cfe3dd', 'f6dcb4', 250)
    c.glow(560, 210, 320, 'ffd9a0', .55)
    c.disc(560, 214, 26, 'fff3d6', 3)
    c.clouds(40, 180, 'ffffff', .35)
    l1 = c.ridge(232, 70, '6f8f8a', .55, scale=.8)
    l2 = c.ridge(246, 46, '3e6a52', .25, top_color='5b8a62')
    c.shape(trees(c, l2, 0, 330, 16, 26, 44, '2f5a3e', 'pine', 3), '2c5238')
    c.mist(242, 10, 'e8efe6', .45)
    c.water('a9c7c0', '2f5f5a', .55, 250, .05, (560, 70, 'fff0cc'))
    # the wooden deck and its posts
    c.shape(lambda d: d.polygon([(470, 380), (800, 340), (800, 392), (500, 430)], fill=255), '7a5634', shade=('9a7148', '4b311c', 340, 430))
    c.shape(lambda d: [d.rectangle((520 + i * 60, 420 - i * 7, 530 + i * 60, 480), fill=255) for i in range(5)], '3a2716')
    reeds(c, 330, 0, 260, 90, 70, '445d33', 5)
    return c.finish()


def mist_valley():
    c = Card(12)
    c.sky('9fb6bf', 'd4dfe0', 'e9eeea', 230)
    c.ridge(180, 120, 'a3b5b4', .6, scale=.6)
    l = c.ridge(236, 140, '4f6e5e', .3, top_color='6e8c74', scale=.9)
    c.shape(trees(c, l, 0, 800, 14, 30, 50, '2d4a3a', 'pine', 7), '2e4b3a', alpha=.9)
    c.mist(200, 26, 'f1f4f2', .8)
    c.mist(250, 18, 'f1f4f2', .7)
    c.water('a7c2c0', '3b5e5a', .35, 262, .09)
    c.shape(lambda d: [d.ellipse((x, y, x + w, y + w * .55), fill=255) for x, y, w in
                       ((40, 380, 140), (200, 420, 110), (560, 360, 120), (660, 410, 160), (380, 450, 90))],
            '5c625c', shade=('8a8f86', '2e322e', 360, 480))
    c.mist(330, 12, 'ffffff', .35)
    return c.finish()


def solgae_bend():
    c = Card(13)
    c.sky('6aa6cf', 'bcd9e6', 'eaf0e6', 230)
    c.clouds(30, 170, 'ffffff', .45)
    c.ridge(210, 90, '7f9a8c', .5, scale=.7)
    cliff = c.ridge(250, 120, '8a7a68', .1, rough=.7, top_color='5d7d4e',
                    shape=np.clip(np.linspace(1.2, -.4, W), 0, 1.2))
    c.shape(trees(c, cliff, 0, 330, 22, 20, 36, '2e4f33', 'pine', 9), '2e4f33')
    c.water('8fbfc2', '24555a', .5, 262, .06, (500, 110, 'ffffff'))
    c.shape(lambda d: d.polygon([(330, 480), (520, 330), (800, 318), (800, 480)], fill=255), 'b8a98c', shade=('d8cbb0', '7c6c55', 318, 480))
    c.shape(lambda d: [d.ellipse((x, y, x + 10, y + 6), fill=255) for x, y in
                       zip(np.random.default_rng(4).uniform(420, 800, 260), np.random.default_rng(5).uniform(340, 480, 260))], '6b6152', alpha=.7)
    return c.finish()


def estuary_breakwater():
    c = Card(14)
    c.sky('4f8fc4', 'a8cfe4', 'eaf2f0', 230)
    c.clouds(20, 160, 'ffffff', .55)
    c.ridge(228, 30, '8aa1a8', .6, scale=.5)
    c.water('7fb5c6', '1c4f66', .35, 232, .09, (300, 120, 'ffffff'))
    # the breakwater and its tetrapods
    c.shape(lambda d: d.polygon([(330, 300), (800, 246), (800, 300), (330, 336)], fill=255), 'b9b6ad', shade=('d8d5cc', '86837a', 246, 336))
    rng = np.random.default_rng(8)

    def pods(d):
        for i in range(30):
            x = 320 + i * 17 + rng.uniform(-4, 4)
            y = 332 - (x - 330) * .1 + rng.uniform(-2, 8)
            r = rng.uniform(12, 18)
            for a in range(3):
                ang = a * 2.1 + rng.uniform(0, 1)
                d.line([(x, y), (x + math.cos(ang) * r, y + math.sin(ang) * r)], fill=255, width=9)
    c.shape(pods, '9d9a92', shade=('c9c6bd', '6e6b64', 300, 360))
    # lighthouse
    c.shape(lambda d: d.polygon([(700, 254), (730, 254), (724, 150), (706, 150)], fill=255), 'd9483a', shade=('f06454', '8e2219', 150, 254))
    c.shape(lambda d: d.rectangle((700, 136, 730, 152), fill=255), 'f4f1ea')
    c.shape(lambda d: [d.rectangle((704, 180 + k * 30, 726, 190 + k * 30), fill=255) for k in range(2)], 'f4f1ea')
    c.shape(lambda d: d.ellipse((380, 400, 500, 430), fill=255), 'ffffff', blur=6, alpha=.35)
    return c.finish()


def cypress_bayou():
    c = Card(15)
    c.sky('7e8f7a', 'c9c7a2', 'efdcae', 250)
    c.glow(260, 220, 300, 'ffd99a', .5)
    c.ridge(240, 40, '6c7a5c', .55)
    c.shape(trees(c, 252, 380, 800, 60, 120, 190, '2e3a28', 'cypress', 21), '2b3726')
    c.shape(trees(c, 256, 0, 200, 70, 90, 150, '3a4732', 'cypress', 22), '384530', alpha=.85)
    # hanging moss
    rng = np.random.default_rng(23)
    c.shape(lambda d: [d.line([(x, y), (x + rng.uniform(-4, 4), y + rng.uniform(20, 46))], fill=255, width=2)
                       for x, y in zip(rng.uniform(400, 800, 120), rng.uniform(80, 200, 120))], '8f9a78', alpha=.8)
    c.water('6d7a55', '1c2617', .6, 256, .04, (260, 90, 'ffe2a8'))
    c.shape(lambda d: [d.ellipse((x, y, x + 34, y + 10), fill=255) for x, y in
                       zip(rng.uniform(0, 800, 40), rng.uniform(300, 470, 40))], '5f7a3a', alpha=.8)
    c.mist(258, 12, 'e9e4c6', .4)
    return c.finish()


def fuji_lake():
    c = Card(16)
    c.sky('5a8fc9', 'b5d2e8', 'f1e8d8', 260)
    c.clouds(40, 140, 'ffffff', .3)
    x = np.arange(W, dtype=np.float32)
    rise = np.clip(1 - np.abs(x - 410) / 360, 0, 1) ** 1.35
    line = 250 - 186 * rise + c.noise1(W, 4, .5) * 3
    k = np.clip((c.ys - line[None, :]) / 1.5, 0, 1)
    t = np.clip((c.ys - line[None, :]) / 160, 0, 1)[..., None]
    body = c.sky_low * .35 + (hexf('5d6f92') * (1 - t) + hexf('3d4d66') * t) * .65 + c.noise2(6, .03)[..., None]
    c.img = c.img * (1 - k[..., None]) + body * k[..., None]
    jag = 112 + c.noise1(W, 5, .6) * 16 + np.abs(np.sin(x * .09)) * 14
    snow = k * np.clip((jag[None, :] - c.ys) / 2, 0, 1)
    sc = hexf('f6fbff') * (1 - np.clip((c.ys - 64) / 60, 0, 1)[..., None] * .25)
    shade = np.where(c.xs > 410, .82, 1.0)[..., None]
    c.blend(snow, sc * shade)
    c.ridge(256, 26, '35553c', .2, top_color='4c7048')
    c.mist(240, 14, 'ffffff', .35)
    c.water('9fc1d6', '27506a', .6, 262, .05)
    reeds(c, 470, 0, 300, 120, 120, '6c6a3a', 31)
    reeds(c, 480, 600, 800, 60, 90, '6c6a3a', 32)
    return c.finish()


def amazon_blackwater():
    c = Card(17)
    c.sky('9aa8a0', 'd6d4c2', 'eadfc4', 238)
    c.glow(620, 190, 260, 'fff0c8', .45)
    jungle = c.ridge(244, 90, '24402a', .15, rough=.7, top_color='3d6a3b', octaves=7)
    c.shape(trees(c, jungle, 0, 800, 26, 40, 70, '1f3a24', 'round', 41), '23412a', alpha=.9)
    c.shape(trees(c, jungle, 60, 760, 120, 70, 110, '23412a', 'palm', 42), '1c3320')
    c.mist(236, 20, 'eef0e4', .55)
    c.water('5a3a20', '140b05', .55, 250, .05, (620, 90, 'ffe9c0'))
    c.shape(lambda d: d.polygon([(0, 480), (0, 380), (160, 400), (260, 480)], fill=255), '2c2418', shade=('4c3c26', '14100a', 380, 480))
    return c.finish()


def casimbu_riffle():
    c = Card(18)
    c.sky('5ea4d6', 'b9dcec', 'eef3e6', 222)
    c.clouds(30, 150, 'ffffff', .4)
    f = c.ridge(230, 80, '2f5a2f', .15, rough=.7, top_color='4f8a3e', octaves=7)
    c.shape(trees(c, f, 0, 800, 90, 60, 100, '2a4c2a', 'palm', 51), '284a28')
    c.water('9ad6c8', '3c8a7c', .3, 240, .1)
    rng = np.random.default_rng(52)
    c.shape(lambda d: [d.ellipse((x, y, x + w, y + w * .5), fill=255) for x, y, w in
                       zip(rng.uniform(-20, 800, 90), rng.uniform(300, 480, 90), rng.uniform(18, 60, 90))],
            'b8a27c', shade=('d6c49e', '7a6a4c', 300, 480), alpha=.75)
    c.shape(lambda d: [d.arc((x, y, x + 90, y + 20), 190, 350, fill=255, width=3) for x, y in
                       zip(rng.uniform(0, 760, 50), rng.uniform(260, 470, 50))], 'ffffff', alpha=.65)
    return c.finish()


def tidal_flat():
    c = Card(19)
    c.sky('3e3f6e', 'd9787a', 'ffc27a', 262)
    c.glow(420, 250, 340, 'ffb060', .7)
    c.disc(420, 254, 34, 'fff0c0', 3)
    c.clouds(60, 200, 'ff9f86', .4, 120)
    c.ridge(262, 18, '5a3f52', .45)
    c.water('d98a70', '4a2a30', .65, 266, .03, (420, 60, 'ffe0a0'))
    rng = np.random.default_rng(61)

    def mud(d):
        d.polygon([(0, 330), (220, 300), (330, 340), (180, 400), (0, 420)], fill=255)
        d.polygon([(500, 320), (800, 300), (800, 480), (380, 480), (600, 380)], fill=255)
        d.polygon([(0, 440), (200, 430), (300, 480), (0, 480)], fill=255)
    c.shape(mud, '5b4234', shade=('8a6250', '2f211a', 300, 480))
    c.shape(lambda d: [d.line([(x, y), (x + rng.uniform(20, 60), y + rng.uniform(-3, 3))], fill=255, width=2)
                       for x, y in zip(rng.uniform(0, 800, 160), rng.uniform(320, 480, 160))], 'f3a678', alpha=.45)
    return c.finish()


def open_sea():
    c = Card(20)
    c.sky('2f74b8', '8fc2e6', 'e6f2f4', 226)
    c.clouds(20, 170, 'ffffff', .55)
    c.ridge(224, 16, '6f8ea4', .55, scale=.4)
    c.water('3f8cb4', '0b3550', .25, 228, .12, (560, 140, 'ffffff'))
    # the boat's bow and rail in the foreground
    c.shape(lambda d: d.polygon([(0, 480), (0, 380), (260, 410), (430, 480)], fill=255), 'e9ece8', shade=('ffffff', 'a3aaa8', 380, 480))
    c.shape(lambda d: d.line([(0, 352), (300, 392), (420, 470)], fill=255, width=7), 'c9cfcc')
    c.shape(lambda d: [d.line([(x, 352 + x * .13), (x, 398 + x * .1)], fill=255, width=5) for x in range(30, 300, 60)], 'b7bdba')
    c.shape(lambda d: d.polygon([(0, 480), (0, 452), (330, 466), (360, 480)], fill=255), '2f6a8c')
    return c.finish()


def jeju_rocks():
    c = Card(21)
    c.sky('3b86c8', '9cccea', 'e8f3f3', 232)
    c.clouds(20, 150, 'ffffff', .5)
    c.ridge(230, 22, '7a99a8', .55, scale=.5)
    c.water('4fa6c4', '0e4a66', .3, 236, .1, (420, 120, 'ffffff'))
    rng = np.random.default_rng(71)

    def rocks(d):
        d.polygon([(0, 480), (0, 300), (60, 270), (150, 290), (230, 330), (300, 400), (360, 480)], fill=255)
        d.polygon([(520, 480), (580, 380), (660, 330), (760, 312), (800, 320), (800, 480)], fill=255)
        d.polygon([(400, 300), (430, 260), (470, 256), (500, 290), (510, 312), (396, 316)], fill=255)
    c.shape(rocks, '1d2224', shade=('3e4548', '0c0f10', 256, 480))
    c.shape(lambda d: [d.ellipse((x, y, x + w, y + w * .7), fill=255) for x, y, w in
                       zip(rng.uniform(0, 800, 220), rng.uniform(270, 480, 220), rng.uniform(3, 9, 220))], '0a0c0d', alpha=.5)
    # foam where the swell meets the basalt
    c.shape(lambda d: [d.arc((x - 60, y - 10, x + 60, y + 14), 180, 360, fill=255, width=5) for x, y in
                       ((320, 412), (360, 446), (560, 400), (520, 446), (450, 318), (380, 318))], 'ffffff', blur=2, alpha=.85)
    return c.finish()


PLACES = {
    'sanbit_reservoir': sanbit_reservoir, 'mist_valley': mist_valley, 'solgae_bend': solgae_bend,
    'estuary_breakwater': estuary_breakwater, 'cypress_bayou': cypress_bayou, 'fuji_lake': fuji_lake,
    'amazon_blackwater': amazon_blackwater, 'casimbu_riffle': casimbu_riffle, 'tidal_flat': tidal_flat,
    'open_sea': open_sea, 'jeju_rocks': jeju_rocks,
}

if __name__ == '__main__':
    out = Path(sys.argv[1] if len(sys.argv) > 1 else 'ui/art')
    out.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or list(PLACES):
        PLACES[name]().save(out / f'place_{name}.webp', quality=86, method=6)
        print('place', name)
