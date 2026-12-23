"""One side profile -> editable draft, isolated Blender/Godot candidate and QA."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess

import cv2
import numpy as np
from PIL import Image, ImageOps

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PRESETS = ('minnow', 'common_carp', 'seabass', 'rainbow_trout')


def read(path):
    return path.read_text(encoding='utf-8')


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, allow_nan=False) + '\n', encoding='utf-8')


def profile(photo, flip):
    with Image.open(photo) as im:
        image = ImageOps.exif_transpose(im).convert('RGBA')
    if flip:
        image = ImageOps.mirror(image)
    a = np.array(image)
    if a[:, :, 3].min() == 255:
        # A single flat background only. Do not guess a silhouette in scenery.
        edge = np.vstack((a[0], a[-1], a[:, 0], a[:, -1]))[:, :3]
        bg = np.median(edge, axis=0)
        if np.percentile(np.linalg.norm(edge-bg, axis=1), 80) > 28:
            raise ValueError('Use a transparent cutout or a flat background')
        a[:, :, 3] = np.clip((np.linalg.norm(a[:, :, :3]-bg, axis=2)-10)*12, 0, 255)
    _, labels, stats, _ = cv2.connectedComponentsWithStats((a[:, :, 3] > 72).astype('uint8'))
    ids = sorted(range(1, len(stats)), key=lambda i: -int(stats[i, 4]))
    if not ids or (len(ids)>1 and stats[ids[1], 4] > .15*stats[ids[0], 4]):
        raise ValueError('Expected one connected fish')
    x, y, w, h, area = stats[ids[0]]
    if w < 400 or not 1.5 < w/h < 18 or not .12 < area/(w*h) < .95:
        raise ValueError('Check side view, resolution and background')
    a[(labels != 0) & (labels != ids[0]), 3] = 0
    return cv2.resize(a[y:y+h, x:x+w], (2000, round(2000*h/w)), interpolation=cv2.INTER_LINEAR)


def estimate(a, preset):
    own = HERE / 'presets' / (preset+'.json')  # A body kept for this after the game's own fish moved on.
    spec = json.loads(read(own if own.exists() else HERE / (preset+'.json')))
    spec.pop('jaw', None)  # Where the gill cover ends is measured on each fish, never guessed (FISH_GUIDE.md).
    with Image.open(ROOT / spec['sources'][0]['file']) as ref:
        scale = len(a) / (2000*ref.height/ref.width)
    def point(p):
        return [p[0], round(p[1]*scale)]
    for key in ['top', 'bottom', 'mouth']:
        spec[key] = list(map(point, spec[key]))
    spec['plain_skin'] = point(spec['plain_skin'])
    for fin in [*spec['fins'].values(), *spec['clone']]:
        fin['polygon'] = list(map(point, fin['polygon']))
        for key in ('hinge', 'offset'):
            if key in fin:
                fin[key] = point(fin[key])
    for strand in spec['strands']:
        strand['line'] = list(map(point, strand['line']))
        strand['colour_at'] = point(strand['colour_at'])
    # Follow the nearest silhouette edge only within a band around the anatomical prior.
    mask = a[:, :, 3] > 110
    for key, side in [('top', 1), ('bottom', -1)]:
        for p in spec[key][1:-1]:
            x, y = p
            columns = mask[:, x-4:x+5][::side]
            edge = np.median(columns.argmax(axis=0))
            if side < 0:
                edge = len(a)-1-edge
            if abs(edge-y) < .055*len(a):
                p[1] = round(.7*edge+.3*y)
    spec['half_width'] = list(map(point, spec['half_width']))
    eye = spec['eye']
    x, y = point(eye['at'])
    r = eye['radius'] = round(eye['radius']*min(1.3, max(.75, scale)))
    gray = cv2.cvtColor(a, cv2.COLOR_RGBA2GRAY)
    gray[~mask] = 255
    dark = cv2.blur(gray, (r, r)).astype(float)
    yy, xx = np.ogrid[:len(a), :2000]
    score = dark + 42*((xx-x)**2+(yy-y)**2)/(r*r)
    cy, cx = np.unravel_index(score.argmin(), score.shape)
    eye['at'] = [int(cx), int(cy)]
    return spec


def prepare(a, spec, strength, out):
    if spec['photo_width'] != 2000 or spec.get('crop') or spec['flip'] or not spec['cutout']:
        raise ValueError('Measurements must refer to the normalized cutout')
    overlay = a[:, :, :3].copy()
    x = np.arange(2000)
    edges = []
    for key in ['top', 'bottom']:
        px, py = np.array(spec[key]).T
        if not (np.all(np.diff(px)>0) and min(px)>=0 and max(px)<2000 and min(py)>=0 and max(py)<len(a)):
            raise ValueError('Invalid outline: '+key)
        edges.append(np.interp(x, px, py))
        cv2.polylines(overlay, [np.int32(spec[key])], False, (40,255,150), 3)
    if np.any(edges[1] <= edges[0]) or any(spec['top'][i][0]!=spec['bottom'][i][0] for i in (0,-1)):
        raise ValueError('Crossing or mismatched contours')
    y = np.arange(len(a))[:,None]
    body = ((x>spec['top'][0][0]) & (x<spec['scales_end']) & (y>edges[0]) & (y<edges[1]) & (a[:,:,3]>150)).astype('uint8')
    for fin in spec['fins'].values():
        poly = np.int32(fin['polygon'])
        cv2.polylines(overlay, [poly], True, (255,160,32), 3)
        cv2.fillPoly(body, [poly], 0)
    ex, ey = spec['eye']['at']
    cv2.circle(overlay, (ex,ey), spec['eye']['radius'], (255,40,100), 3)
    cv2.polylines(overlay, [np.int32(spec['mouth'])], False, (80,160,255), 3)
    Image.fromarray(overlay).save(out/'overlay.png')
    if not (0 <= ex < 2000 and 0 <= ey < len(a) and a[ey,ex,3]>100 and body.any()):
        raise ValueError('Eye outside fish or missing body; check overlay.png')
    rgb = a[:,:,:3].astype('float32')
    lum = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    # Soften glints, not dark scales. Feather inward to protect the fins and head.
    feather = np.minimum(cv2.distanceTransform(body, cv2.DIST_L2, 3)/15, 1.)
    reduction = strength * feather * np.maximum(lum-175, 0)**2 / 100
    a[:,:,:3] = np.rint(rgb*(1-reduction/np.maximum(lum,1))[:,:,None]).astype('uint8')
    Image.fromarray(a).save(out/'prepared.png')
    return {k: float(np.mean(v[body>0] > 235)) for k,v in [('bright_before',lum),('bright_after',lum-reduction)]}


def run(cmd, log):
    with log.open('wb') as stream:
        proc = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, timeout=180)
    if proc.returncode or b'ERROR:' in log.read_bytes():
        raise RuntimeError(f'Check {log}')


RUNTIME_TARGET_BYTES = 1_000_000
RUNTIME_MAX_BYTES = 1_500_000


def size_exception_reason(value):
    reason = value.strip()
    if not reason or len(reason) > 240 or not reason.isprintable():
        raise argparse.ArgumentTypeError('Use one printable line of 1–240 characters')
    return reason


def runtime_budget(size, reason=None):
    if size <= RUNTIME_TARGET_BYTES:
        status = 'within_target'
    elif size > RUNTIME_MAX_BYTES:
        status = 'hold_over_hard_cap'
    elif reason:
        status = 'exception_candidate'
    else:
        status = 'hold_reason_required'
    budget = {
        'bytes': size, 'target_bytes': RUNTIME_TARGET_BYTES,
        'hard_cap_bytes': RUNTIME_MAX_BYTES, 'status': status,
        'over_target_bytes': max(0, size - RUNTIME_TARGET_BYTES),
    }
    if status == 'exception_candidate':
        budget['reason'] = reason
    return budget


def build(args, out, row, report):
    name = row['model']
    assets = out/'assets'
    run([args.blender, '-b', '--factory-startup', '-Y', '--python-exit-code', '1', '-P', HERE/'build_fish.py', '--', out/'measurements.json', out/'prepared.png', assets], out/'blender.log')
    glb = (assets/(name+'.glb')).read_bytes()
    magic, version, size, count, kind = struct.unpack_from('<4sIII4s', glb)
    if (magic, version, size, kind) != (b'glTF', 2, len(glb), b'JSON'):
        raise ValueError('Invalid GLB header')
    data = json.loads(glb[20:20+count])
    for group, required in [('nodes', {'Body','Eyes','Fins','lip'}), ('animations', {'Swim','Hover'})]:
        missing = required - {item.get('name') for item in data[group]}
        if missing:
            raise ValueError(f'Missing {group}: {missing}')
    if not data.get('skins'):
        raise ValueError('Missing skeleton')
    sandbox = out/'stage'
    dest = sandbox/'catch/models'
    dest.mkdir(parents=True)
    report['bytes'] = len(glb)
    shutil.copy(assets/(name+'.glb'), dest)
    for tag in ['body', 'normal', 'fins']:
        path = assets/f'{name}_{tag}.webp'
        with Image.open(path) as im:
            im.load()
            if im.convert('L').getextrema()[0] == im.convert('L').getextrema()[1]:
                raise ValueError('Flat texture: '+tag)
        report['bytes'] += path.stat().st_size
        shutil.copy(path, dest)
    budget = runtime_budget(report['bytes'], args.size_exception_reason)
    report['runtime_budget'] = budget
    if budget['status'] == 'exception_candidate':
        report['warnings'].append('over 1 MB: manual visual and map load review required; no registration proposal')
    elif budget['status'] == 'hold_reason_required':
        report['warnings'].append('over 1 MB: per-species detail preservation reason required')
    elif budget['status'] == 'hold_over_hard_cap':
        report['warnings'].append('over 1.5 MB hard cap; do not register')
    for rel in ['Specimen.gd','Skin.gdshader','scripts/data/SanbitCatchProfile.gd','scripts/data/Individual.gd','scripts/data/SizeClass.gd','scripts/fishing/FishFace.gd','tools/fish/preview.gd','tests/FishModelTrial.gd']:
        (sandbox/rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT/rel, sandbox/rel)
    (sandbox/'project.godot').write_text('config_version=5\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding='utf-8')
    save(sandbox/'catalog.json', [row])
    for step in (1,2):
        run([args.godot,'--headless','--path',sandbox,'--import'],out/f'import{step}.log')
        for imp in dest.glob('*.webp.import'):
            if step == 1:
                imp.write_text(read(imp).replace('mipmaps/generate=false','mipmaps/generate=true'), encoding='utf-8')
            elif 'mipmaps/generate=true' not in read(imp):
                raise ValueError('Missing mipmaps: '+imp.name)
    run([args.godot, '--headless', '--audio-driver', 'Dummy', '--path', sandbox,
         '--script', 'tests/FishModelTrial.gd'], out/'model.log')
    result = re.search(r'Fish models: 1 species, (\d+) checks, 0 failures', read(out/'model.log'))
    if not result:
        raise RuntimeError('Model trial did not finish successfully')
    report['model_checks'] = int(result[1])
    log = out/'preview.log'
    cmd = [args.godot,'--audio-driver','Dummy','--path',sandbox,'--script','tools/fish/preview.gd','++','0',out/'preview.png']
    if os.name == 'nt':
        cmd = ['pwsh','-File',ROOT/'tools/hidden.ps1','60',log,*cmd]
        run(cmd,out/'hidden.log')
    else:
        run(cmd,log)
    if b'ERROR:' in log.read_bytes() or b'PREVIEW ' not in log.read_bytes():
        raise RuntimeError(f'Check {log}')
    with Image.open(out/'preview.png') as sheet:
        for i, n in enumerate([5,4,5]):
            for j in range(n):
                tile = sheet.crop((400*j,333*i,400*j+400,333*i+333)).convert('L')
                if tile.getextrema()[1]-tile.getextrema()[0]<10:
                    raise ValueError(f'Blank preview cell {i},{j}')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('photo',type=Path)
    p.add_argument('out',type=Path)
    p.add_argument('--name',required=True)
    p.add_argument('--preset',choices=PRESETS,required=True)
    p.add_argument('--flip',action='store_true')
    p.add_argument('--strength',type=float,default=.65)
    p.add_argument('--measurements',type=Path)
    p.add_argument('--row',type=Path,help='Reviewed catalog row, including species-specific weight and looks')
    p.add_argument('--source',type=Path,help='Source attribution JSON object')
    p.add_argument('--size-exception-reason',type=size_exception_reason,
                   help='One species-specific reason to keep visible detail above 1 MB, up to 1.5 MB; unused at or below 1 MB')
    p.add_argument('--draft',action='store_true')
    p.add_argument('--blender',default='blender')
    p.add_argument('--godot',default='godot')
    args = p.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT) or not re.fullmatch('[a-z][a-z0-9_]{0,47}',args.name) or not 0<=args.strength<=1:
        p.error('Use a new external directory, a lowercase slug and strength 0..1')
    out.mkdir(parents=True,exist_ok=False)
    a = profile(args.photo,args.flip)
    Image.fromarray(a).save(out/'normalized.png')
    spec = json.loads(read(args.measurements)) if args.measurements else estimate(a,args.preset)
    spec['name'] = args.name
    spec['sources'] = [json.loads(read(args.source))] if args.source else [{'file':args.photo.name,'license':'UNVERIFIED'}]
    save(out/'measurements.json',spec)
    report = {'preset':args.preset,'sha256':hashlib.sha256(args.photo.read_bytes()).hexdigest(),'strength':args.strength,'flip':args.flip,'warnings':[]}
    if 'jaw' not in spec: report['warnings'].append('no jaw yet: measure the gill edge and mouth, then rebuild')
    report.update(prepare(a,spec,args.strength,out))
    if report['bright_before']>.05:
        report['warnings'].append('strong highlights: compare original and prepared')
    if not args.source:
        report['warnings'].append('source/license not verified')
    if not args.row:
        report['warnings'].append('preview uses preset biology; replace before registration')
    catalog = json.loads(read(ROOT/'catalog.json'))
    row = json.loads(read(args.row)) if args.row else next(r for r in catalog if r['model']==args.preset)
    if not args.row:
        row.update(name=args.name,species_id=args.name)
    row['model'] = args.name
    if row.get('young_model'):
        raise ValueError('Separate young model requires manual integration')
    if args.row:
        for key in ('species_id', 'name', 'nominal_cm', 'grams_per_cm3', 'looks', 'vary'):
            if key not in row:
                raise ValueError('Missing row field: '+key)
        if any(r['species_id']==row['species_id'] or r['model']==args.name for r in catalog):
            raise ValueError('Existing species ID or model; never replace a saved slot')
    save(out/'row.json',row)
    report['status'] = 'draft'
    save(out/'qa.json',report)
    if not args.draft:
        build(args,out,row,report)
        budget_status = report['runtime_budget']['status']
        report['status'] = 'size_hold' if budget_status.startswith('hold_') else 'needs_visual_review'
        if args.row and args.source and budget_status == 'within_target':
            source = spec['sources'][0]
            if not all(source.get(k) for k in ['author','url','license','use']):
                raise ValueError('Incomplete attribution')
            save(out/'catalog.proposed.json', [*catalog, row])
            (out/'credits.proposed.txt').write_text(' · '.join([row['name'],source['author'],
                source['url'],source['license'],source['use'],'cropped, tone-adjusted and mapped to 3D']), encoding='utf-8')
        save(out/'qa.json',report)
    print(json.dumps(report,ensure_ascii=False))


if __name__ == '__main__':
    main()
