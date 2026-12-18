"""Find Poly Haven scans and tree models for a place's spec, with a preview sheet.

python -I tools/scenery/search.py textures rock moss wet   [--out sheet.png]
python -I tools/scenery/search.py models tree palm        [--out sheet.png]

Lists ids whose id, name, tags or categories contain every keyword, with
categories and (for models) triangle counts, and saves their thumbnails in
one labelled sheet (default tools/scenery/review/search.png) to look at
before choosing. Tree models over about 10 million triangles bake slowly.
"""
import json
import sys
import urllib.request
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw

API = 'https://api.polyhaven.com'
UA = {'User-Agent': 'scenery-engine/1.0'}


def main():
    args = sys.argv[1:]
    out = Path(__file__).resolve().parent / 'review' / 'search.png'
    if '--out' in args:
        i = args.index('--out')
        out = Path(args[i + 1])
        del args[i:i + 2]
    kind, words = args[0], [w.lower() for w in args[1:]]
    if kind not in ('textures', 'models'):
        sys.exit('first argument: textures or models')
    with urllib.request.urlopen(urllib.request.Request(f'{API}/assets?t={kind}', headers=UA), timeout=60) as r:
        assets = json.load(r)
    hits = []
    for aid, a in sorted(assets.items()):
        hay = ' '.join([aid, a.get('name', ''), *a.get('tags', []), *a.get('categories', [])]).lower()
        if all(w in hay for w in words):
            hits.append(aid)
            print(aid, '|', ','.join(a.get('categories', []))[:60], '| tris', a.get('polycount', '-'))
    hits = hits[:30]
    if not hits:
        return
    W = 200
    sheet = Image.new('RGB', (W * 6, (W + 16) * ((len(hits) + 5) // 6)), 'white')
    d = ImageDraw.Draw(sheet)
    for i, aid in enumerate(hits):
        with urllib.request.urlopen(urllib.request.Request(f'https://cdn.polyhaven.com/asset_img/thumbs/{aid}.png?width={W}&height={W}', headers=UA), timeout=60) as r:
            im = Image.open(BytesIO(r.read())).convert('RGB').resize((W, W))
        x, y = (i % 6) * W, (i // 6) * (W + 16)
        sheet.paste(im, (x, y))
        d.text((x + 3, y + W + 2), aid[:32], fill='black')
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print('SHEET', out)


main()
