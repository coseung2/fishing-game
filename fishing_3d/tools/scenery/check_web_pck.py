"""Fail if photoreal-only resources leaked into a web PCK.

python -I tools/scenery/check_web_pck.py <web export>/index.pck

Looks for imported photoreal scans, tree atlases and the nature kit's
textures and models (.ctex and .scn payload names) and for the contents of place look specs, the Forward+ crown and mountain
shaders, baked elevation grids and photographed skies.
Bare path strings (the UID cache, a load() literal in a script) carry no
data and are allowed.
"""
import hashlib
import re
import struct
import sys
from pathlib import Path

# Use the project's version/format-checked 4.6.1 PCK directory reader.
# Running with -I deliberately omits the script directory from sys.path.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from pck_inventory import PackError, import_links, read_pack

PHOTOREAL = Path(__file__).resolve().parents[2] / 'assets' / 'photoreal'


def imported(path, ext):
    res = 'res://' + path.relative_to(PHOTOREAL.parents[1]).as_posix()
    return f'imported/{path.name}-{hashlib.md5(res.encode()).hexdigest()}{ext}'.encode()


def jeju_inventory(path):
    """Check actual exported payloads, not path literals, UID caches or source WebP sizes."""
    faults = []
    with path.open('rb') as stream:
        pack = read_pack(stream)
        entries = {entry.path: entry for entry in pack.entries}
        links, _ = import_links(stream, pack)
        web_root = 'res://assets/materials/jeju/'
        desktop_root = 'res://assets/photoreal/jeju/'
        if any(name.startswith(desktop_root) or
               name.startswith('res://maps/photoreal/JejuBasaltPbr.tres') for name in entries):
            faults.append('Jeju desktop-only source or material in Web pack')
        local_payloads = {name for name in entries if name.startswith('res://.godot/imported/jeju_basalt_') and name.endswith('.ctex')}
        expected = set()
        total = 0
        for role in ('albedo', 'normal', 'aor'):
            source = f'{web_root}jeju_basalt_{role}_1k.webp'
            targets = {record['target'] for record in links if record['source'] == source and record['target_in_pack']}
            # Web must have one portable CTEX, not only a driver-specific variant.
            if len(targets) != 1:
                faults.append(f'{source}: expected one linked CTEX, got {len(targets)}')
                continue
            target = targets.pop()
            key = hashlib.md5(source.encode(), usedforsecurity=False).hexdigest()
            stem = f'res://.godot/imported/jeju_basalt_{role}_1k.webp-{key}'
            if target != stem + '.ctex':
                faults.append(f'{source}: expected a platform-independent CTEX, got {target}')
                continue
            entry = entries[target]
            stream.seek(entry.offset)
            header = stream.read(16)
            if entry.size <= 16 or len(header) != 16 or header[:4] != b'GST2' or struct.unpack_from('<II', header, 8) != (1024, 1024):
                faults.append(f'{target}: not a 1024x1024 Godot CompressedTexture2D')
            expected.add(target)
            total += entry.size
        extra = sorted(local_payloads - expected)
        if extra:
            faults.append(f'Jeju unrequested payload: {extra}')
        if 'res://maps/RockTriplanar.gdshader' not in entries:
            faults.append('missing shared RockTriplanar shader')
        mat = web_root + 'JejuBasaltWeb.tres'
        if mat not in entries and not any(link['source'] == mat and link['target_in_pack'] for link in links):
            faults.append('missing Jeju Web material or resource target')
    print('JEJU_WEB_PBR', len(expected), 'x 1K CTEX, payload', total, 'bytes; 2K',
          len([n for n in local_payloads if '_2k.' in n]))
    return faults


pck_path = Path(sys.argv[1])
data = pck_path.read_bytes()
bad = {
    'imported photoreal texture': rb'imported/[a-z0-9_]+_(?:diff|nor|arm|color|normal|detail)\.webp-[0-9a-f]{32}(?:\.(?:s3tc|etc2|bptc|astc))?\.ctex',
    'imported nature model': rb'imported/[a-z0-9_]+\.glb-[0-9a-f]{32}\.scn',
    'place look spec': rb'"trees":\s*\{"set"',
    'Forward+ crown shader': rb'ALPHA_ANTIALIASING_EDGE=\.3',
    'Forward+ mountain shader': rb'uniform bool ground_air',
    'elevation grid': rb'elevation-tiles-prod',
    'photographed sky': rb'sky_[a-z0-9_]+\.hdr-[0-9a-f]{32}',
}
try:
    found = jeju_inventory(pck_path)
except (PackError, OSError) as error:
    found = [str(error)]
for what, pat in bad.items():
    hits = set(m.group(0) for m in re.finditer(pat, data))
    if what == 'imported photoreal texture':
        # Godot names an import <file>-<md5 of its res:// path>; match the
        # photoreal folder's exact paths, not look-alike names elsewhere.
        own = {imported(p, '.ctex') for p in sorted(PHOTOREAL.glob('*.webp')) + sorted(PHOTOREAL.glob('nature/*.webp'))}
        hits = {h for h in hits if re.sub(rb'\.(?:s3tc|etc2|bptc|astc)\.ctex$', b'.ctex', h) in own}
    if what == 'imported nature model':
        own = {imported(p, '.scn') for p in PHOTOREAL.glob('nature/*.glb')}
        hits &= own
    if hits:
        found.append(f'{what}: {len(hits)} e.g. {sorted(hits)[0].decode()}')
print('WEB_PCK', Path(sys.argv[1]).stat().st_size, 'bytes')
for f in found:
    print('WEB_PCK_LEAK', f)
sys.exit(1 if found else 0)
