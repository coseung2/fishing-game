"""Move a mouth that was painted in the wrong place, without the photograph.

python tools/fish/remouth.py <name> '[[corner_x, corner_y], ..., [snout_x, snout_y]]' ['[[x, y], ...]' ['{"top": [[x, y], ...], "bottom": [...]}']]

build_fish.py darkens the skin along the spec's "mouth". Where that line missed
the lips in the photograph the fish wore two mouths. This takes the old line off
the skin, writes the new one to the spec and draws it, thin: the photograph's
own lips show again. The second outline is a part to heal over with the skin
round it, such as the dark inside of a mouth photographed open ("null" for
none). The third gives the snout another outline: its points replace those of
the spec from the first one's x on. Run it once per
change; it reads the skin it writes.
"""
import json
import re
import sys

import cv2
import numpy as np

import skinmap


def wipe(spec, flat, fish, x0, y0, k):
    """Undo the painted line: work it backwards at its edges, heal its middle."""
    ys, xs = np.mgrid[0:flat.shape[0], 0:flat.shape[1]].astype(np.float32) / k
    gape = skinmap.Wrap(spec).to_mouth(xs + x0, ys + y0)
    lips = np.exp(-(gape / 13) ** 4) * spec.get("lip_strength", .45)
    dark = .85 * np.exp(-(gape / 3.6) ** 2)
    bare = (flat / (1 - dark)[..., None] - np.array(spec["lip_colour"]) * lips[..., None]) / (1 - lips)[..., None]
    bare = np.clip(np.where((gape < 20)[..., None], bare, flat), 0, 1).astype(np.float32)
    hole = ((gape < 5.5) | ~fish).astype(np.uint8)
    healed = cv2.inpaint((bare * 255).astype(np.uint8), hole, 4 * k, cv2.INPAINT_TELEA).astype(np.float32) / 255
    share = np.clip((8 - gape) / 3, 0, 1)[..., None]
    return np.where(fish[..., None], bare * (1 - share) + healed * share, healed)


def move(name, mouth, shut=None, outline=None):
    path = skinmap.HERE / f"{name}.json"
    text = path.read_text(encoding="utf-8")
    old, skin = json.loads(text), skinmap.skin_of(name)
    new = dict(old, mouth=mouth)
    for key, points in (outline or {}).items():
        new[key] = [p for p in old[key] if p[0] < points[0][0]] + points
    x0 = min(p[0] for p in old["mouth"] + mouth + sum((outline or {}).values(), [])) - 60
    wrap, k = skinmap.Wrap(new), 2.0
    y0, y1 = min(p[1] for p in old["top"]) - 10, max(p[1] for p in old["bottom"]) + 10
    flat, fish = skinmap.flat(old, skin, x0, wrap.nose, y0, y1, k)
    bare = wipe(old, flat, fish, x0, y0, k)
    if shut:
        hole = np.zeros(bare.shape[:2], np.uint8)
        cv2.fillPoly(hole, [np.int32([[(x - x0) * k, (y - y0) * k] for x, y in shut])], 1)
        healed = cv2.inpaint((np.clip(bare, 0, 1) * 255).astype(np.uint8), hole, 8, cv2.INPAINT_TELEA).astype(np.float32) / 255
        ease = cv2.GaussianBlur(hole.astype(np.float32), (0, 0), 2)[..., None]
        bare = bare * (1 - ease) + healed * ease
    h, w = skin.shape[:2]
    first = int(np.interp(x0 + 5, wrap.fine, wrap.along) * w)
    xs, ys = wrap.texels(h, w, first)
    fresh = skinmap.sample(bare, (xs - x0) * k, (ys - y0) * k)
    # The rows of back and belly are far finer than the photograph saw them.
    gape = wrap.to_mouth(xs, ys)
    fresh *= (1 - .62 * np.exp(-(gape / 2.6) ** 2))[..., None]
    ease = np.clip((xs - x0 - 5) / 30, 0, 1)[..., None]
    skin = skin.copy()
    skin[:, first:] = skin[:, first:] * (1 - ease) + fresh * ease
    skinmap.save(name, skin)
    for key in ["mouth", *(outline or {})]:
        text, count = re.subn(rf'"{key}"\s*:\s*\[(?:\s*\[[^\]]*\]\s*,?)+\s*\]', f'"{key}": ' + json.dumps(new[key]), text, count=1)
        assert count == 1, name
    path.write_text(text, encoding="utf-8", newline="")


if __name__ == "__main__":
    move(sys.argv[1], *map(json.loads, sys.argv[2:5]))
