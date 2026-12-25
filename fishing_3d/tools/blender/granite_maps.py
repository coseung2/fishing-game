"""Resize the two boulder scans' maps to 1K WebP: python granite_maps.py <originals rocks dir> <out dir>"""
import sys
from PIL import Image
src, out = sys.argv[1:3]
for n in ('04', '06'):
    for kind, name in (('diff', 'diff'), ('nor_gl', 'nor'), ('arm', 'arm')):
        i = Image.open(f'{src}/namaqualand_boulder_{n}/textures/namaqualand_boulder_{n}_{kind}_2k.jpg').convert('RGB')
        i.resize((1024, 1024), Image.LANCZOS).save(f'{out}/boulder_{n}_{name}.webp', quality=90, method=6)
