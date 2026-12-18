"""Pack baked tree impostors into the photoreal tier's two atlases.

python -I tools/blender/pack_tree_atlas.py <impostor dir> <fishing_3d/assets/photoreal> [set id id id id]

Reads <id>_color.png and <id>_normal.png from bake_tree_impostors.py, in the
order of nature/trees.webp's slots, squeezes each 1168x2048 render to a
1024x2048 cell (the crown sheet is 0.57 wide, so the game stretches it back)
and writes trees_<set>_color.webp (RGBA) and trees_<set>_normal.webp; the set
is 'impostor' with TREES unless a set name and four ids are given.
Transparent pixels take the colour of the nearest leaves, so mipmaps do not
draw a dark rim round the crown; the normal atlas is flat there.
"""
import sys
from pathlib import Path

from PIL import Image, ImageFilter

TREES = ['pine_sapling_medium', 'island_tree_02', 'fir_tree_01', 'island_tree_01']
CELL = (1024, 2048)


def bleed(rgba: Image.Image, rounds: int = 24) -> Image.Image:
    """Spread opaque colours outward into the transparent area."""
    rgb = rgba.convert('RGB')
    mask = rgba.getchannel('A').point(lambda a: 255 if a > 8 else 0)
    filled = rgb.copy()
    known = mask.copy()
    for _ in range(rounds):
        weight = known.filter(ImageFilter.BoxBlur(2))
        # Average colour of the known neighbours: blur(colour*known)/blur(known).
        premul = Image.composite(filled, Image.new('RGB', filled.size), known).filter(ImageFilter.BoxBlur(2))
        px_p, px_w = premul.load(), weight.load()
        out = Image.new('RGB', filled.size)
        px_o, px_f, px_k = out.load(), filled.load(), known.load()
        w, h = filled.size
        for y in range(h):
            for x in range(w):
                if px_k[x, y]:
                    px_o[x, y] = px_f[x, y]
                else:
                    k = px_w[x, y]
                    if k:
                        c = px_p[x, y]
                        px_o[x, y] = tuple(min(255, v * 255 // k) for v in c)
        filled = out
        known = weight.point(lambda a: 255 if a else 0)
    return Image.merge('RGBA', (*filled.split(), rgba.getchannel('A')))


def main():
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    name, trees = (sys.argv[3], sys.argv[4:8]) if len(sys.argv) >= 8 else ('impostor', TREES)
    color = Image.new('RGBA', (CELL[0] * 4, CELL[1]))
    normal = Image.new('RGB', (CELL[0] * 4, CELL[1]), (128, 128, 255))
    for i, tree in enumerate(trees):
        c = Image.open(src / f'{tree}_color.png').convert('RGBA').resize(CELL, Image.LANCZOS)
        n = Image.open(src / f'{tree}_normal.png').convert('RGBA').resize(CELL, Image.LANCZOS)
        small = bleed(c.resize((CELL[0] // 4, CELL[1] // 4), Image.LANCZOS))
        back = small.resize(CELL, Image.BILINEAR).convert('RGB')
        seen = c.getchannel('A').point(lambda a: 255 if a else 0)
        cell = Image.composite(c.convert('RGB'), back, seen)
        cell.putalpha(c.getchannel('A'))
        color.paste(cell, (i * CELL[0], 0))
        flat = Image.new('RGB', CELL, (128, 128, 255))
        normal.paste(Image.composite(n.convert('RGB'), flat, n.getchannel('A')), (i * CELL[0], 0))
    color.save(dst / f'trees_{name}_color.webp', 'WEBP', quality=92, method=6, alpha_quality=100)
    normal.save(dst / f'trees_{name}_normal.webp', 'WEBP', quality=92, method=6)
    print('ATLAS', color.size, normal.size)


main()
