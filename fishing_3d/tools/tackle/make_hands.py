"""The angler's hands and sleeve cloth, from the CC0 originals to game files.

Originals in ~/Sanbit-originals/hands (addresses, bytes and SHA-256 in
assets/photoreal/hands/SOURCES.md): the rigged fingerless-glove hands and
textures of Godot XR Tools (DigitalN8m4r3, CC0), and Poly Haven's worn denim
and herringbone wool (CC0). The camouflage is worked out of the glove and wool
laid on in its place, and the skin is brought down from orange. The sleeve is
a strip of the denim as wide as the arm is round, its own worn patches and
sewn seam kept, dyed to an old brown work jacket, with a stitched hem.

    python tools/tackle/make_hands.py      (numpy, Pillow)
"""
import base64
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

FROM = Path.home() / 'Sanbit-originals/hands'
TO = Path(__file__).resolve().parents[2] / 'assets/photoreal/hands'


def glb(side):
    g = json.loads((FROM / f'Hand_Glove_{side}.gltf').read_text(encoding='utf-8'))
    body = base64.b64decode(g['buffers'][0].pop('uri').split(',', 1)[1])
    body += b'\0' * (-len(body) % 4)
    g['buffers'][0]['byteLength'] = len(body)
    for key in ('materials', 'images', 'textures', 'samplers'):
        g.pop(key, None)
    for mesh in g['meshes']:
        for part in mesh['primitives']:
            part.pop('material', None)
    head = json.dumps(g, separators=(',', ':')).encode()
    head += b' ' * (-len(head) % 4)
    out = struct.pack('<III', 0x46546C67, 2, 28 + len(head) + len(body))
    out += struct.pack('<II', len(head), 0x4E4F534A) + head + struct.pack('<II', len(body), 0x004E4942) + body
    (TO / f'glove_{side.lower()}.glb').write_bytes(out)


def blurred(x, r):
    flat = Image.fromarray((np.clip(x, 0, 1) * 255 + .5).astype(np.uint8))
    return np.asarray(flat.filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255


SIZE = 2048


def noise(cells, seed, octaves=1):
    """Smooth noise, -1..1, `cells` across the sheet."""
    rng = np.random.default_rng(seed)
    out, much = np.zeros((SIZE, SIZE), np.float32), 0.0
    for k in range(octaves):
        n = min(SIZE, cells * 2 ** k)
        x = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC)
        out += (np.asarray(x).astype(np.float32) / 127.5 - 1) * .5 ** k
        much += .5 ** k
    return out / much


def skin_and_cloth():
    big = lambda name: np.asarray(Image.open(FROM / name).convert('RGB').resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32)
    c = big('glove_caucasian_green_camo.png') / 255
    grey = c.mean(-1, keepdims=True)
    # Red over green tells skin from wool in the shade of a finger as well.
    skin = np.clip(((c[..., :1] - c[..., 1:2]) / (c[..., :1] + .04) - .07) / .06, 0, 1)
    # The print has browns of its own, but none as light as flesh.
    skin *= np.clip((c[..., :1] - .44) / .08, 0, 1)
    skin = np.clip(blurred(skin.repeat(3, -1), 5)[..., :1] * 2.4 - .7, 0, 1)
    # Flesh: weathered, less pink, with its own shading kept; blood shows in
    # patches, tan in others, and the fine lines are darker.
    lay = big('glove_fingerless_normal.png') / 127.5 - 1
    pores = noise(1024, 3, 2)
    lines = noise(560, 9, 2)
    creased = np.clip(np.abs(lines) * 3.2, 0, 1)
    bend = np.clip(blurred(np.abs(lay[..., :2]).max(-1)[..., None].repeat(3, -1), 3)[..., :1] * 1.6, 0, 1)
    flesh = np.array([.555, .415, .325], np.float32) * np.clip(grey / .66, 0, 1.25) ** 1.35
    blood = np.clip(noise(26, 5, 3) * .9 + .35, 0, 1)[..., None]
    flesh = flesh * (1 + blood * np.array([.05, -.045, -.05])) * (1 + noise(60, 8, 2)[..., None] * .07)
    flesh *= (.94 + .06 * creased[..., None]) * (1 + pores[..., None] * .055) * (1 - bend * np.array([.10, .20, .24]))
    # Cloth: the print's blots go, its fine weave stays. Where the print was,
    # the back of the hand is olive; the plain panels and palm are charcoal.
    fine = (c - blurred(c, 6)).mean(-1, keepdims=True)
    blots = blurred(np.abs(c - blurred(c, 18)) * 6 * (1 - blurred(skin.repeat(3, -1), 12)), 48).mean(-1, keepdims=True)
    cloth = blurred(np.where(blots > .10, 1.0, 0.0).repeat(3, -1), 4)[..., :1]
    base = np.array([.145, .150, .140]) * (1 - cloth) + np.array([.225, .232, .180]) * cloth
    wool = np.asarray(Image.open(FROM / 'poly_wool_herringbone_diff_1k.jpg').convert('L').resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32)[..., None] / 255
    # Wear: the knit is felted and paler where it rubs, darker with sweat.
    worn = 1 + noise(14, 21, 4)[..., None] * .22
    out = base * 1.12 * worn * (wool / wool.mean()) ** 1.7 * (1 + np.clip(fine, -.1, .1) * 1.2) * (1 - skin) + flesh * skin
    Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)).save(TO / 'glove_diff.webp', quality=88, method=6)
    knit = np.asarray(Image.open(FROM / 'poly_wool_herringbone_nor_gl_1k.jpg').convert('RGB').resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32) / 127.5 - 1
    height = pores * .16 + creased * .34
    dy, dx = np.gradient(height)
    grain = np.stack([-dx, dy], -1) * 1.15
    # The glove is drawn at a low normal scale for its folds, so wool goes in strong.
    lay[..., :2] = lay[..., :2] * (.45 + .10 * skin) + knit[..., :2] * 1.5 * (1 - skin) + np.clip(grain, -.28, .28) * skin
    lay[..., 2] = np.sqrt(np.clip(1 - (lay[..., :2] ** 2).sum(-1), .05, 1))
    Image.fromarray(((np.clip(lay, -1, 1) + 1) * 127.5 + .5).astype(np.uint8)).save(TO / 'glove_nor.webp', quality=88, method=6)
    # Skin is a little greasy, drier in its lines; the wool is dull.
    arm = big('glove_fingerless_occlusionRoughnessMetallic.png') / 255
    rough = (.56 - .10 * pores * .5 - .08 * creased)[..., None]
    arm[..., 1:2] = arm[..., 1:2] * (1 - skin) + rough * skin
    Image.fromarray((np.clip(arm, 0, 1) * 255 + .5).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS).save(TO / 'glove_arm.webp', quality=92, method=6)
    Image.fromarray((skin[..., 0] * 255 + .5).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(TO / 'glove_skin.webp', quality=90, method=6)


# The strip of denim (of 1 m) round and along the arm, and where the hem ends.
STRIP = (.235, .10, .595, .79)
LONG_M = .678
HEM_M = (.0350, .0395)


def sleeve():
    def strip(kind, mode='RGB'):
        x = Image.open(FROM / f'denim_fabric_{kind}_2k.jpg').convert(mode)
        w, h = x.size
        x = x.crop([round(a * b) for a, b in zip(STRIP, (w, h, w, h))]).resize((1024, 2048), Image.LANCZOS)
        return np.asarray(x).astype(np.float32) / 255
    v = strip('diff', 'L')
    v = np.clip((v - np.percentile(v, 1)) / (np.percentile(v, 99.5) - np.percentile(v, 1)), 0, 1)[..., None]
    v = .48 + (v - .5) * .66  # Softer than denim: washed duck, not sackcloth.
    # Old brown duck: umber where the dye held, pale straw where it wore off.
    lo, mid, hi = np.array([.105, .080, .058]), np.array([.325, .258, .188]), np.array([.640, .565, .455])
    c = np.where(v < .5, lo + (mid - lo) * v * 2, mid + (hi - mid) * (v * 2 - 1))
    n = strip('nor_gl') * 2 - 1
    y = (np.arange(2048) + .5) / 2048 * LONG_M
    x = (np.arange(1024) + .5) / 1024
    for row in HEM_M:  # Two rows of waxed thread, three stitches to the centimetre.
        d = (y[:, None] - row) / .0007
        dash = np.clip(3.2 - np.abs(((x * 108) % 1 - .5) * 8), 0, 1)[None]
        thread = (np.exp(-d ** 2) * dash)[..., None]
        pull = np.exp(-(d / 3.2) ** 2)[..., None]
        c = c * (1 - .42 * pull) * (1 - thread) + np.array([.80, .66, .42]) * thread
        n[..., 1:2] -= pull * np.sign(d)[..., None] * .35
    edge = np.clip(1 - np.abs(y - .0215) / .004, 0, 1)[:, None, None]
    c = c * (1 - .5 * edge) + hi * .5 * edge  # The fold of the hem is rubbed pale.
    save = lambda a, name: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(TO / name, quality=92, method=6)
    save(c, 'sleeve_diff.webp')
    n[..., 2] = np.sqrt(np.clip(1 - (n[..., :2] ** 2).sum(-1), .05, 1))
    save((n + 1) / 2, 'sleeve_nor.webp')
    save(strip('arm'), 'sleeve_arm.webp')


if __name__ == '__main__':
    TO.mkdir(parents=True, exist_ok=True)
    glb('L')
    glb('R')
    skin_and_cloth()
    sleeve()
    for p in sorted(TO.glob('*.*')):
        if p.suffix in ('.glb', '.webp'):
            print(p.name, p.stat().st_size // 1024, 'KB')
