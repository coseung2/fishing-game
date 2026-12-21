"""Python 3 + Bob v1.0: python tools/bob/build.py [--bob /path/to/bob]."""
import argparse
import json
import struct
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEST = HERE.parents[1] / 'assets/photoreal/reel'


def validate(path, report):
    parts = report['parts']
    if not report['ok'] or set(parts) != {'grip', 'cap'}:
        raise ValueError(f'{path}: expected grip and cap')
    for key, (low, high) in {'grip': (0, .032), 'cap': (.032, .034)}.items():
        part = parts[key]
        lo, hi = part['bbox_min'], part['bbox_max']
        if not (part['watertight'] and part['volume'] > 0 and part['faces'] <= 1024
                and abs(lo[2]-low) < 1e-6 and abs(hi[2]-high) < 1e-6
                and max(map(abs, lo[:2]+hi[:2])) <= .012001):
            raise ValueError(f'{path}: invalid {key}: {part}')
    data = path.read_bytes()
    magic, version, size, length, kind = struct.unpack_from('<4sIII4s', data)
    if (magic, version, size, kind) != (b'glTF', 2, len(data), b'JSON'):
        raise ValueError(f'{path}: malformed GLB')
    scene = json.loads(data[20:20+length])
    if {n['name'] for n in scene['nodes'] if 'mesh' in n} != set(parts):
        raise ValueError(f'{path}: incomplete export; use --scene')
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bob', default='bob')
    args = parser.parse_args()
    outputs = {}
    with tempfile.TemporaryDirectory() as folder:
        for source in sorted(HERE.glob('*.pipe')):
            path = Path(folder) / source.with_suffix('.glb').name
            cmd = [args.bob, 'eval', '--scene', '--json', '--out', path, source]
            outputs[path.name] = validate(path, json.loads(subprocess.check_output(cmd)))
    DEST.mkdir(parents=True, exist_ok=True)
    for name, data in outputs.items():
        (DEST / name).write_bytes(data)
        print(name, len(data))


if __name__ == '__main__':
    main()
