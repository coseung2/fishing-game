"""Lifts a fin that the photograph shows wet and nearly black, so that its rays
can be seen against the body.

A spec names it under the fin: "tone": {"dark": [r, g, b], "light": [r, g, b]}.
build_fish.py applies it while building. For a fish whose photograph is not at
hand, this lifts the fin in its shipped texture instead, once:

    python tools/fish/fin_tone.py tools/fish/<name>.json      (numpy, Pillow)
"""
import json
import sys
from pathlib import Path

import numpy as np


def lift(rgb, area, tone):
    """rgb: H,W,3 in 0..1; area: H,W weight of the fin."""
    lum = rgb.mean(-1)
    seen = lum[area > .5]
    low, high = np.percentile(seen, 4), np.percentile(seen, 93)
    x = np.clip((lum - low) / max(high - low, 1e-3), 0, 1) ** .62
    dark, light = (np.array(tone[k], np.float32) for k in ("dark", "light"))
    made = dark + (light - dark) * x[..., None]
    # Wet glints stay as they were.
    made = np.maximum(made, rgb)
    return rgb + (made - rgb) * area[..., None]


def polygon(points, h, w):
    from PIL import Image, ImageDraw, ImageFilter
    im = Image.new("L", (w * 4, h * 4))
    ImageDraw.Draw(im).polygon([(x * 4, y * 4) for x, y in points], fill=255)
    return np.asarray(im.resize((w, h), Image.LANCZOS).filter(ImageFilter.MaxFilter(3))).astype(np.float32) / 255


def shipped(spec_path):
    from PIL import Image
    spec = json.loads(Path(spec_path).read_text(encoding="utf-8"))
    path = Path(__file__).resolve().parents[2] / f"catch/models/{spec['name']}_fins.webp"
    im = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32) / 255
    h, w = im.shape[:2]
    # The same crop of the photograph as build_fish.py makes.
    margin = 24
    points = [p for f in spec["fins"].values() for p in f["polygon"]]
    outline = spec["top"] + spec["bottom"]
    x0 = max(0, min(p[0] for p in points) - margin)
    y0 = max(0, min(p[1] for p in points + outline) - margin)
    x1 = min(spec["photo_width"], max(p[0] for p in outline) + margin)
    k = w / (x1 - x0)
    for fin in spec["fins"].values():
        if "tone" in fin:
            area = polygon([((x - x0) * k, (y - y0) * k) for x, y in fin["polygon"]], h, w)
            im[..., :3] = lift(im[..., :3], area, fin["tone"])
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).save(path, quality=92, method=6, exact=True)
    print(path.name, path.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    shipped(sys.argv[1])
