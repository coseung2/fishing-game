"""Fail if photoreal-only resources leaked into a web PCK.

python -I tools/scenery/check_web_pck.py <web export>/index.pck

Looks for imported photoreal scans and tree atlases (.ctex payload names)
and for the contents of place look specs, the Forward+ crown and mountain
shaders, baked elevation grids and photographed skies.
Bare path strings (the UID cache, a load() literal in a script) carry no
data and are allowed.
"""
import hashlib
import re
import sys
from pathlib import Path

data = Path(sys.argv[1]).read_bytes()
bad = {
    'imported photoreal texture': rb'imported/[a-z0-9_]+_(?:diff|nor|arm|color|normal)\.webp-[0-9a-f]{32}(?:\.(?:s3tc|etc2|bptc|astc))?\.ctex',
    'place look spec': rb'"trees":\s*\{"set"',
    'Forward+ crown shader': rb'ALPHA_ANTIALIASING_EDGE=\.3',
    'Forward+ mountain shader': rb'uniform bool ground_air',
    'elevation grid': rb'elevation-tiles-prod',
    'photographed sky': rb'sky_[a-z0-9_]+\.hdr-[0-9a-f]{32}',
}
found = []
for what, pat in bad.items():
    hits = set(m.group(0) for m in re.finditer(pat, data))
    if what == 'imported photoreal texture':
        # Godot names an import <file>-<md5 of its res:// path>; match the
        # photoreal folder's exact paths, not look-alike names elsewhere.
        own = {f'imported/{p.name}-{hashlib.md5(f"res://assets/photoreal/{p.name}".encode()).hexdigest()}.ctex'.encode()
               for p in (Path(__file__).resolve().parents[2] / 'assets' / 'photoreal').glob('*.webp')}
        hits = {h for h in hits if re.sub(rb'\.(?:s3tc|etc2|bptc|astc)\.ctex$', b'.ctex', h) in own}
    if hits:
        found.append(f'{what}: {len(hits)} e.g. {sorted(hits)[0].decode()}')
print('WEB_PCK', Path(sys.argv[1]).stat().st_size, 'bytes')
for f in found:
    print('WEB_PCK_LEAK', f)
sys.exit(1 if found else 0)
