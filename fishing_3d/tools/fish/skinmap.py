"""Between a finished skin (<name>_body.webp) and the side photograph's pixels.

build_fish.py wraps the photograph round the body. When the photograph is gone,
this lays the skin flat again in the same pixels as tools/fish/<name>.json, so
a mouth can be moved or a marking redrawn, and wraps it back. The arithmetic is
build_fish.py's: change both together.
"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
MODELS = HERE.parents[1] / "catch" / "models"
ANGLES = np.linspace(0, math.pi, 400)


def load(name):
    return json.loads((HERE / f"{name}.json").read_text(encoding="utf-8"))


def skin_of(name, tag="body"):
    return np.asarray(Image.open(MODELS / f"{name}_{tag}.webp").convert("RGB")).astype(np.float32) / 255


def blur(a, r):
    for axis in (0, 1, 0, 1):
        pad = [(0, 0)] * a.ndim
        pad[axis] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
        n = a.shape[axis]
        a = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * r + 1)
    return a


class Wrap:
    def __init__(self, spec):
        self.spec = spec
        self.at = lambda key, x: np.interp(x, *np.array(spec[key], float).T)
        self.tail, self.nose = spec["top"][0][0], spec["top"][-1][0]
        self.fine = np.linspace(self.tail, self.nose, 4000)
        deep = np.hypot(self.at("half_width", self.fine), (self.at("bottom", self.fine) - self.at("top", self.fine)) / 2)
        along = np.concatenate([[0], np.cumsum(np.hypot(np.diff(self.fine), np.diff(deep)))])
        self.along = along / along[-1]

    def to_mouth(self, px, py):
        best = np.full(np.broadcast(px, py).shape, 1e9)
        for (ax, ay), (bx, by) in zip(self.spec["mouth"], self.spec["mouth"][1:]):
            f = np.clip(((px - ax) * (bx - ax) + (py - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
            best = np.minimum(best, np.hypot(px - ax - f * (bx - ax), py - ay - f * (by - ay)))
        return best

    def around(self, px):
        hi, lo = self.at("top", px), self.at("bottom", px)
        t = np.cos(ANGLES)
        reach = self.at("half_width", px) * np.sin(ANGLES) ** .92 * (1 - .16 * np.clip(t, 0, 1) ** 2)
        py = (hi + lo) / 2 - t * (lo - hi) / 2
        gap = self.to_mouth(np.full(py.shape, float(px)), py)
        relief = 5 * np.exp(-((gap - 8) / 5) ** 2) - 7 * np.exp(-(gap / 4) ** 2)
        reach = np.maximum(0, reach + relief * np.clip(reach / 12, 0, 1))
        return np.concatenate([[0], np.cumsum(np.hypot(np.diff(py), np.diff(reach)))]), py

    def texels(self, height, width, first=0):
        """Photo x and y of every texel from column `first` on."""
        xs = np.interp((np.arange(first, width) + .5) / width, self.along, self.fine)
        ys = np.empty((height, len(xs)), np.float32)
        for n, px in enumerate(xs):
            arc, py = self.around(px)
            ys[:, n] = np.interp((np.arange(height) + .5) / height * arc[-1], arc, py)
        return np.broadcast_to(xs.astype(np.float32), ys.shape), ys


def sample(a, x, y):
    """Read an image between its pixels."""
    h, w = a.shape[:2]
    x, y = np.clip(x, 0, w - 1.001), np.clip(y, 0, h - 1.001)
    i, j = x.astype(int), y.astype(int)
    f, g = (x - i)[..., None], (y - j)[..., None]
    return (a[j, i] * (1 - f) + a[j, i + 1] * f) * (1 - g) + (a[j + 1, i] * (1 - f) + a[j + 1, i + 1] * f) * g


def flat(spec, skin, x0, x1, y0, y1, k=1.0):
    """The photograph from x0, y0 to x1, y1, at k pixels to one of its own; and where the fish is."""
    wrap = Wrap(spec)
    xs, ys = np.arange(x0, x1, 1 / k), np.arange(y0, y1, 1 / k)
    out = np.zeros((len(ys), len(xs), 3), np.float32)
    fish = np.zeros(out.shape[:2], bool)
    h, w = skin.shape[:2]
    for n, px in enumerate(xs):
        if not wrap.tail <= px <= wrap.nose:
            continue
        arc, py = wrap.around(px)
        on = (ys >= py[0]) & (ys <= py[-1])
        row = np.interp(ys[on], py, arc) / arc[-1] * h - .5
        out[on, n] = sample(skin, np.full(row.shape, np.interp(px, wrap.fine, wrap.along) * w - .5), row)
        fish[on, n] = True
    return out, fish


def save(name, skin):
    """Write the skin and the relief that goes with it (build_fish.py's)."""
    skin = np.clip(skin, 0, 1)
    image = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8))
    image(skin).save(MODELS / f"{name}_body.webp", quality=90, method=6)
    grey = skin @ np.array([.3, .59, .11], np.float32)
    relief = blur(grey, 1) - blur(grey, 10)
    normal = np.dstack([-np.gradient(relief, axis=1) * 6, np.gradient(relief, axis=0) * 6, np.ones_like(relief)])
    normal /= np.linalg.norm(normal, axis=2)[..., None]
    size = Image.open(MODELS / f"{name}_normal.webp").size
    image(normal * .5 + .5).resize(size, Image.LANCZOS).save(MODELS / f"{name}_normal.webp", quality=90, method=6)
