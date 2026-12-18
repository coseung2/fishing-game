"""Pack baked basalt rock maps into assets/photoreal as WebP.

python -I tools/blender/pack_basalt_rocks.py <staging dir> [<assets/photoreal>]

<staging dir> holds the PNGs and basalt_boulders.glb written by
bake_basalt_rocks.py. Each rock's <name>_ao.png and <name>_rough.png are
packed into <name>_arm.webp (R occlusion, G roughness, B metal 0), and
<name>_diff.webp / <name>_nor.webp keep their maps. The GLB is copied next
to them. WebP settings match tools/scenery/produce.py's scans (method 6,
normal maps at quality 92), so produce.py's import step handles them.
"""
import shutil
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
NAMES = ['boulder_0', 'boulder_1', 'boulder_2', 'boulder_3', 'boulder_4', 'boulder_5',
         'stone_0', 'stone_1']


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit('usage: pack_basalt_rocks.py <staging dir> [<out dir>]')
    src = Path(args[0])
    out = Path(args[1]) if len(args) > 1 else ROOT / 'assets' / 'photoreal'
    out.mkdir(parents=True, exist_ok=True)
    for n in NAMES:
        diff = Image.open(src / f'{n}_diff.png').convert('RGB')
        diff.save(out / f'{n}_diff.webp', 'WEBP', quality=88, method=6)
        nor = Image.open(src / f'{n}_nor.png').convert('RGB')
        nor.save(out / f'{n}_nor.webp', 'WEBP', quality=92, method=6)
        ao = Image.open(src / f'{n}_ao.png').convert('L')
        rough = Image.open(src / f'{n}_rough.png').convert('L')
        arm = Image.merge('RGB', (ao, rough, Image.new('L', ao.size, 0)))
        arm.save(out / f'{n}_arm.webp', 'WEBP', quality=85, method=6)
        print('PACKED', n, diff.size)
    shutil.copyfile(src / 'basalt_boulders.glb', out / 'basalt_boulders.glb')
    print('PACKED basalt_boulders.glb')


if __name__ == '__main__':
    main()
