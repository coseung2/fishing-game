"""Scenery engine: build one place's photoreal look from its spec.

python -I tools/scenery/produce.py <place id> [--rebake] [--no-shots]

Reads maps/photoreal/<place id>.json (see tools/scenery/README.md) and:

1. downloads every Poly Haven texture it names (2K diffuse, GL normal and
   AO/roughness/metal) into ~/Sanbit-originals/photoreal, checks each MD5,
   converts them to WebP in assets/photoreal and records the sources and
   credits;
2. downloads the four tree models of its tree set into
   ~/Sanbit-originals/trees, bakes them in Blender and packs the set's
   atlases (skipped when the atlases exist, unless --rebake);
3. imports into Godot with mipmaps and VRAM compression on the new scans;
4. renders the place on Forward+ and on Compatibility and joins the two into
   review/<place id>.png (unless --no-shots);
5. runs the map catalog trial and the place's own trial if it has one.

Exit 0 only when every step passed. Paths are this checkout's; Godot and
Blender are found as below or through GODOT / BLENDER.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]           # fishing_3d
SCANS = ROOT / 'assets' / 'photoreal'
SPECS = ROOT / 'maps' / 'photoreal'
REVIEW = ROOT / 'tools' / 'scenery' / 'review'
ORIG = Path.home() / 'Sanbit-originals'
API = 'https://api.polyhaven.com'
UA = {'User-Agent': 'scenery-engine/1.0'}
GODOT = os.environ.get('GODOT') or str(Path.home() / 'AppData/Local/Microsoft/WinGet/Packages/'
    'GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.6.2-stable_win64_console.exe')
BLENDER = os.environ.get('BLENDER') or r'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
MAPS = ('diff', 'nor_gl', 'arm')
ID = re.compile(r'^[a-z0-9_]+$')


def say(*a):
    print('SCENERY', *a, flush=True)


def fetch_json(url):
    if not url.startswith(API + '/'):
        raise ValueError('unexpected host')
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.load(r)


def download(url, dest: Path, md5: str):
    if not url.startswith('https://dl.polyhaven.org/'):
        raise ValueError('unexpected host ' + url)
    if dest.exists() and hashlib.md5(dest.read_bytes()).hexdigest() == md5:
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + '.part')
    subprocess.run(['curl', '--proto', '=https', '-fsSL', '--retry', '2', '-o', str(tmp), url], check=True)
    if hashlib.md5(tmp.read_bytes()).hexdigest() != md5:
        tmp.unlink()
        raise ValueError('MD5 mismatch ' + url)
    tmp.replace(dest)


def scan_ids(spec):
    g = spec.get('ground', {})
    ids = [g.get('main'), g.get('alt'), spec.get('stone'), spec.get('rock')]
    ids += [p.get('scan') for p in spec.get('paint', {}).values() if isinstance(p, dict)]
    ids += list(spec.get('surface', {}).values())
    return sorted({i for i in ids if i})


def ensure_scan(sid):
    """2K Poly Haven texture -> assets/photoreal/<id>_{diff,nor,arm}.webp."""
    if all((SCANS / f'{sid}_{k}.webp').exists() for k in ('diff', 'nor', 'arm')):
        return False
    from PIL import Image
    files = fetch_json(f'{API}/files/{sid}')
    names = {'diff': 'Diffuse', 'nor_gl': 'nor_gl', 'arm': 'arm'}
    rows = []
    for key in MAPS:
        e = files[names[key]]['2k']['jpg']
        src = ORIG / 'photoreal' / Path(e['url']).name
        download(e['url'], src, e['md5'])
        out = SCANS / f"{sid}_{'nor' if key == 'nor_gl' else key}.webp"
        Image.open(src).convert('RGB').save(out, 'WEBP', quality=92 if key == 'nor_gl' else 88, method=6)
        rows.append(f'| {src.name} | {src.stat().st_size} | {hashlib.sha256(src.read_bytes()).hexdigest()} |')
    sources = SCANS / 'SOURCES.md'
    text = sources.read_text(encoding='utf8')
    marker = '\n## 나무 임포스터'
    head, tail = (text.split(marker, 1) + [''])[:2]
    head = head.rstrip('\n') + '\n' + '\n'.join(rows) + '\n'
    sources.write_text(head + (marker + tail if tail else ''), encoding='utf8')
    credit(f'https://polyhaven.com/a/{sid}')
    say('scan', sid)
    return True


def credit(line):
    p = ROOT / 'Credits.txt'
    t = p.read_text(encoding='utf8')
    if line not in t:
        p.write_text(t.rstrip('\r\n') + '\r\n' + line + '\r\n', encoding='utf8', newline='')


def ensure_trees(spec, rebake):
    trees = spec.get('trees')
    if not isinstance(trees, dict):
        return False
    name, models = trees['set'], trees['models']
    if len(models) != 4 or not ID.match(name):
        raise ValueError('trees needs a set name and exactly four model ids')
    if not rebake and (SCANS / f'trees_{name}_color.webp').exists():
        return False
    for mid in models:
        g = fetch_json(f'{API}/files/{mid}')['gltf']['1k']['gltf']
        download(g['url'], ORIG / 'trees' / mid / f'{mid}_1k.gltf', g['md5'])
        for rel, v in g['include'].items():
            download(v['url'], ORIG / 'trees' / mid / rel, v['md5'])
        credit(f'https://polyhaven.com/a/{mid}')
    out = ORIG / 'trees' / 'impostors'
    subprocess.run([BLENDER, '--background', '--factory-startup', '--python',
                    str(ROOT / 'tools/blender/bake_tree_impostors.py'), '--', str(ORIG / 'trees'), str(out), *models],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, '-I', str(ROOT / 'tools/blender/pack_tree_atlas.py'), str(out), str(SCANS), name, *models],
                   check=True)
    say('trees', name, *models)
    return True


def godot(*args, timeout=900):
    r = subprocess.run([GODOT, *args], cwd=ROOT, capture_output=True, text=True, errors='replace', timeout=timeout)
    return r.returncode, re.sub(r'\x1b\[[\d;]*m', '', r.stdout + r.stderr)


def import_scans():
    godot('--headless', '--import')
    changed = False
    for imp in SCANS.glob('*.webp.import'):
        t = imp.read_text(encoding='utf8')
        u = t.replace('compress/mode=0', 'compress/mode=2').replace('mipmaps/generate=false', 'mipmaps/generate=true')
        if imp.name.endswith(('_nor.webp.import', '_normal.webp.import')):
            u = u.replace('compress/normal_map=0', 'compress/normal_map=1')
        if u != t:
            imp.write_text(u, encoding='utf8')
            changed = True
    if changed:
        godot('--headless', '--import')


def shots(place):
    from PIL import Image, ImageDraw
    work = REVIEW / place
    work.mkdir(parents=True, exist_ok=True)
    hidden = ROOT / 'tools' / 'hidden.ps1'
    for method in ('forward_plus', 'gl_compatibility'):
        log = work / f'{method}.log'
        subprocess.run(['pwsh', '-NoProfile', '-File', str(hidden), '300', str(log), GODOT, '--path', str(ROOT),
                        '--rendering-method', method, '--audio-driver', 'Dummy', '--resolution', '1920x1080',
                        '--script', 'res://tests/PhotorealShot.gd', '++', str(work), place], check=True)
        errors = [l for l in log.read_text(encoding='utf8', errors='replace').splitlines() if 'ERROR' in l]
        if errors:
            raise RuntimeError(f'{method} errors: ' + ' | '.join(errors[:5]))
    views = sorted({p.name[len(place) + 1:-len('_forward_plus.png')] for p in work.glob(f'{place}_*_forward_plus.png')})
    W, H = 960, 540
    sheet = Image.new('RGB', (W * 2, H * len(views)), 'white')
    d = ImageDraw.Draw(sheet)
    for r, v in enumerate(views):
        for c, (m, label) in enumerate((('gl_compatibility', 'web'), ('forward_plus', 'photoreal'))):
            sheet.paste(Image.open(work / f'{place}_{v}_{m}.png').convert('RGB').resize((W, H)), (c * W, r * H))
            d.rectangle((c * W, r * H, c * W + 260, r * H + 22), fill='black')
            d.text((c * W + 6, r * H + 5), f'{place} {v} - {label}', fill='white')
    out = REVIEW / f'{place}.png'
    sheet.save(out)
    say('review', out)


def trials(place):
    names = ['MapCatalogTrial']
    own = ''.join(w.capitalize() for w in place.split('_')) + 'Trial'
    if (ROOT / 'tests' / f'{own}.gd').exists():
        names.append(own)
    for n in names:
        code, log = godot('--headless', '--audio-driver', 'Dummy', '--script', f'res://tests/{n}.gd', timeout=600)
        bad = [l for l in log.splitlines() if 'ERROR' in l or '_FAIL' in l]
        if code or bad:
            raise RuntimeError(f'{n} failed: ' + ' | '.join(bad[:5]))
        say('trial', n, 'ok')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('place')
    ap.add_argument('--rebake', action='store_true')
    ap.add_argument('--no-shots', action='store_true')
    a = ap.parse_args()
    if not ID.match(a.place):
        ap.error('bad place id')
    spec_path = SPECS / f'{a.place}.json'
    spec = json.loads(spec_path.read_text(encoding='utf8'))
    for sid in scan_ids(spec):
        if not ID.match(sid):
            raise ValueError('bad scan id ' + sid)
        ensure_scan(sid)
    ensure_trees(spec, a.rebake)
    import_scans()
    if not a.no_shots:
        shots(a.place)
    trials(a.place)
    say('done', a.place)


if __name__ == '__main__':
    main()
