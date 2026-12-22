"""The angler's hands and sleeve cloth, from the CC0 originals to game files.

Originals in ~/Sanbit-originals/hands (addresses, bytes and SHA-256 in
assets/photoreal/hands/SOURCES.md): the rigged fingerless-glove hands and
textures of Godot XR Tools (DigitalN8m4r3, CC0) and Poly Haven's
rough_linen (CC0). The camouflage is worked out of the glove into plain
olive and charcoal cloth and the skin is brought down from orange.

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


def skin_and_cloth():
    c = np.asarray(Image.open(FROM / 'glove_caucasian_green_camo.png').convert('RGB')).astype(np.float32) / 255
    grey = c.mean(-1, keepdims=True)
    skin = np.clip((c[..., :1] - c[..., 2:3] - .16) / .14, 0, 1)
    # Flesh: less orange, a little darker, with its own shading kept.
    flesh = np.array([.68, .475, .375], np.float32) * np.clip(grey / .66, 0, 1.25) ** 1.1
    flesh = flesh * .8 + c * np.array([.74, .70, .72]) * .2
    # Cloth: the print's blots go, its fine weave stays. Where the print was,
    # the back of the hand is olive; the plain panels and palm are charcoal.
    fine = (c - blurred(c, 3)).mean(-1, keepdims=True)
    blots = blurred(np.abs(c - blurred(c, 9)) * 6 * (1 - blurred(skin.repeat(3, -1), 6)), 24).mean(-1, keepdims=True)
    cloth = blurred(np.where(blots > .10, 1.0, 0.0).repeat(3, -1), 2)[..., :1]
    base = np.array([.145, .150, .140]) * (1 - cloth) + np.array([.255, .265, .205]) * cloth
    out = base * (1 + np.clip(fine, -.1, .1) * 1.2) * (1 - skin) + flesh * skin
    Image.fromarray((np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)).save(TO / 'glove_diff.webp', quality=92, method=6)


if __name__ == '__main__':
    TO.mkdir(parents=True, exist_ok=True)
    glb('L')
    glb('R')
    skin_and_cloth()
    for a, b in [('glove_fingerless_normal.png', 'glove_nor'), ('glove_fingerless_occlusionRoughnessMetallic.png', 'glove_arm'),
                 ('rough_linen_diff_1k.jpg', 'sleeve_diff'), ('rough_linen_nor_gl_1k.jpg', 'sleeve_nor'), ('rough_linen_arm_1k.jpg', 'sleeve_arm')]:
        x = Image.open(FROM / a).convert('RGB')
        if b == 'sleeve_diff':  # The linen's own weave in the jacket's faded canvas brown.
            v = np.asarray(x.convert('L')).astype(np.float32)[..., None] / 255
            x = Image.fromarray((np.clip(v / v.mean() * [.335, .285, .205], 0, 1) * 255 + .5).astype(np.uint8))
        x.save(TO / f'{b}.webp', quality=92, method=6)
    for p in sorted(TO.glob('*.*')):
        if p.suffix in ('.glb', '.webp'):
            print(p.name, p.stat().st_size // 1024, 'KB')
