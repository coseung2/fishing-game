"""Conservative, source-derived card prefetch candidates for Windows Forward+.

Only exact ordinary-load Texture2D recipes audited below; this is deliberately NOT
an inventory of every resource the map might load. Run `write` after hydrating
candidate textures; `check` also works on Git LFS pointers (the recorded header
receipt is bound to the LFS content OID, validated by the hydrated engine gate).
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct

ROOT = Path(__file__).resolve().parents[1] / 'fishing_3d'
OUTPUT = ROOT / 'maps/card_textures.json'
ASSET = 'res://assets/photoreal/'
CAP = 64 * 1024 * 1024
Q = r"['\"]([^'\"]+)['\"]"


def source(path):
    # Strip comments only outside quoted strings (including escaped quotes).
    return re.sub(r'''("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|\#[^\n]*''',
                  lambda m: m[1] or '', (ROOT / path.removeprefix('res://')).read_text(encoding='utf-8'))


def _require(text, *needles):
    for needle in needles:
        if needle not in text:
            raise ValueError(f'Unaudited loader recipe drift: {needle}')


def func(text, name):
    m = re.search(r'(?m)^(?:static )?func ' + re.escape(name) + r'\([^\n]*\n(?:[\t ].*\n|\n)*', text)
    if not m:
        raise ValueError(f'Cannot find audited function {name}')
    return m[0]


def members(text, name):
    m = re.search(r'(?ms)^const ' + name + r'\s*:?=\s*\{\s*\n(.*?)^\}', text)
    if not m:
        raise ValueError(f'Cannot derive {name}')
    return dict(re.findall(r"(?m)^\s*'([^']+)':\s*\{([^\n]*)\},\s*$", m[1]))


def literals(text):
    return [a or b for a,b in re.findall(r"'([^'\\]*(?:\\.[^'\\]*)*)'|\"([^\"\\]*(?:\\.[^\"\\]*)*)\"", text)]


def spec_value(spec, field, default=None):
    m = re.search(r"'" + re.escape(field) + r"'\s*:\s*" + Q, spec)
    return m[1] if m else default


def recipes():
    catalog = source('maps/MapCatalog.gd')
    maps = re.findall(r"\{'id':" + Q + r"[^\n]*?'script':" + Q, catalog)
    if not maps or len(maps) != len(set(k for k, _ in maps)):
        raise ValueError('Could not discover unique MapCatalog entries')
    fidelity = func(source('maps/Fidelity.gd'), 'scan')
    _require(fidelity, "load(p+'_diff.webp')", "load(p+'_nor.webp')", "load(p+'_arm.webp')")
    base = source('maps/MapBase.gd')
    _require(func(base, 'ground'), "Fidelity.scan(g.get('main',''))", "Fidelity.scan(g.get('alt',g.get('main','')))")
    _require(func(base, 'scan_ground'), 'Fidelity.scan(main_id)', 'Fidelity.scan(alt_id)')
    trees = source('maps/photoreal/ScanTrees.gd')
    bark = func(trees, '_bark'); mesh = func(trees, 'meshes')
    _require(bark, "load(DIR + id + '_color.webp')", "load(DIR + id + '_normal.webp')")
    _require(mesh, "var paints := ['l0', 'l1', 'l2', 'l3']", "paints.append_array([finer, finer, 'l1', 'l1'])", "load(DIR + '%s_%s_color.webp' % [id, paints[level]])", "load(DIR + '%s_%s_normal.webp' % [id, paints[level]])")
    _require(trees, "const FINER := {'broad': 'l1s', 'other': 'l0'}")
    kinds = members(trees, 'KINDS')
    cover = source('maps/photoreal/ScanCover.gd')
    _require(func(cover, '_texture'), "p.get('dir', DIR) + p.scan + '_' + kind + '.' + p.get('kept', 'webp')", 'return load(path) if ResourceLoader.exists(path) else null')
    _require(func(cover, '_material'), "_texture(p, 'color')", "_texture(p, 'normal')", "_texture(p, 'arm')", "if p.has('weed'):", "if p.has('stone'):")
    pieces = members(cover, 'PIECES')
    dress = source('maps/photoreal/ScanDress.gd')
    _require(func(dress, 'lay'), 'place.scan_ground(', 'GroundPatch.ready_for(main_id, alt_id)')
    _require(func(dress, 'wood'), 'Trees.plant(place, poses,')
    _require(func(dress, '_green'), 'Cover.skin(place, id)')
    green = [k for k in literals(func(dress, '_green')) if k in pieces]
    patch_source = func(source('maps/photoreal/GroundPatch.gd'), '_setup')
    _require(patch_source, "load(DIR + main_id + '_height.webp')", "load(DIR + alt_id + '_height.webp')")
    result = {}
    for map_id, script in maps:
        text = source(script)
        spec = json.loads((ROOT / f'maps/photoreal/{map_id}.json').read_text(encoding='utf-8'))
        if spec.get('place') != map_id:
            raise ValueError(f'Map identity mismatch {map_id}')
        out = {}
        def include(path, reason, required=True):
            if path not in out:
                if not (ROOT / path.removeprefix('res://')).is_file():
                    if required: raise ValueError(f'Missing audited texture {path} ({map_id})')
                    return
                out[path] = reason
        def triplet(scan_id, reason):
            if not re.fullmatch(r'[a-zA-Z0-9_]+', scan_id): raise ValueError(f'Unexpected scan ID: {scan_id}')
            # Fidelity.scan exits early when diffuse is absent.
            if not (ROOT / (ASSET+scan_id+'_diff.webp').removeprefix('res://')).is_file(): return
            for tail in ('diff','nor','arm'): include(ASSET+scan_id+'_'+tail+'.webp',reason)
        # Before ground() swaps to configured material, scan_ground() calls
        # Fidelity.scan for its explicit pair. Inherited Dress.lay does likewise.
        explicit = re.findall(r'(?:\bscan_ground|\bdress\.lay)\(\s*\d+\s*,\s*(?:[\d.]+\s*,\s*)?' + Q + r'\s*,\s*' + Q, text)
        for pair in explicit:
            for k in pair: triplet(k, script+':scan_ground/Dress.lay')
        if not explicit and not re.search(r'\bground\(', text):
            raise ValueError(f'No audited ground route {map_id}')
        g = spec['ground']
        for k in (g['main'],g.get('alt',g['main'])): triplet(k,'MapBase.ground:look.ground')
        has_dress = 'dress.lay(' in text
        if has_dress and explicit:
            # Shader-sampled static height textures, not generated DEM or ImageTexture.
            for k in explicit[0]: include(ASSET+k+'_height.webp','GroundPatch._setup via ScanDress.lay',required=False)
        # Literal ordinary direct Fidelity calls in the map's own builder script.
        # This may include conditional props; no unknown dynamic scan IDs guessed.
        for k in re.findall(r'Fidelity\.(?:scan|scan_material|wet_scan_material)\(\s*'+Q,text):
            triplet(k,script+':literal Fidelity.scan')
        # Some JSON materials are reached via explicit surface() or paint() in
        # this builder. Do not blindly include every unused paint key.
        for method, key in [('surface','surface'),('paint','paint')]:
            for k in re.findall(r'(?<![\w.])'+method+r'\(\s*'+Q,text):
                entry=spec.get(key,{}).get(k)
                if isinstance(entry,dict): entry=entry.get('scan')
                if isinstance(entry,str): triplet(entry,script+':'+method+' literal→look')
        # ScanDress's own wood is the common 6-kind route. For other maps,
        # derive only IDs explicitly present in the map-local ScanTrees route.
        tree_ids = list(kinds) if 'dress.wood(' in text else []
        if 'res://maps/photoreal/ScanTrees.gd' in text and '.plant(' in text:
            tree_ids += [k for k in literals(text) if k in kinds]
        for k in dict.fromkeys(tree_ids):
            material = kinds[k]
            bs=re.search(r"'bark':\s*\[(.*?)\]",material)
            if not bs: raise ValueError(f'No bark table for {k}')
            for id_ in dict.fromkeys(literals(bs[1])):
                for tail in ('color','normal'): include(ASSET+'trees/'+id_+'_'+tail+'.webp','ScanTrees._bark:'+k)
            if k.startswith(('pine','fir')):
                for tail in ('diff','nor'): include(ASSET+'knotted_pine_bark_'+tail+'.webp','ScanTrees.meshes:plate bark')
            for lvl in ['l0','l1','l2','l3']+(['l1s'] if k.startswith('broad') else []):
                for tail in ('color','normal'): include(ASSET+'trees/'+k+'_'+lvl+'_'+tail+'.webp','ScanTrees.meshes:'+k,required=lvl!='l1s')
        # Confirmed map-local helper entrypoints, explicitly narrow call edges
        # (not all preloads). New ambiguous/dynamic callers need an audit.
        cover_sources=[(script,text)]
        if 'BayouGround.apply(self,' in text and 'CypressGround.gd' in text:
            cover_sources.append(('CypressGround.gd',source('maps/photoreal/CypressGround.gd')))
        if 'Works.build(self)' in text and 'TidalWorks.gd' in text:
            cover_sources.append(('TidalWorks.gd',source('maps/photoreal/TidalWorks.gd')))
        cover_ids=green[:] if 'dress.cover()' in text else []
        for file,body in cover_sources:
            for a in re.findall(r'(?:const|var)\s+(\w+)[^\n]*?res://maps/photoreal/ScanCover\.gd',body):
                cover_ids += re.findall(r'\b'+re.escape(a)+r'\.(?:skin|spread|forms)\([^,\n]+,\s*'+Q,body)
                cover_ids += re.findall(r'\b'+re.escape(a)+r'\._material\(\s*'+Q,body)
        if has_dress and 'dress.cover()' in text: cover_ids.append('litter')
        for k in dict.fromkeys(cover_ids):
            p=pieces.get(k,''); scan=spec_value(p,'scan')
            if not scan: continue  # weeds have no direct textures; unknown excluded.
            for tail in ['color','normal']+(['arm'] if "'stone': true" in p else []):
                include(spec_value(p,'dir',ASSET+'understory/')+scan+'_'+tail+'.'+spec_value(p,'kept','webp'), 'ScanCover._material:'+k, required=False)
        # ScanHills material calls only at the explicitly configured ready hills.
        hills=spec.get('dress',{}).get('hills',[])
        if 'dress.wood(' in text and hills:
            name=hills[0]
            if all((ROOT / (ASSET+name+'_dem.'+x).removeprefix('res://')).is_file() for x in ('json','bin')):
                for k in re.findall(r'Fidelity\.scan\('+Q,func(source('maps/photoreal/ScanHills.gd'),'build')): triplet(k,'ScanHills.build:configured hills')
        result[map_id]=out
    return result


def import_meta(path):
    txt=(ROOT/(path.removeprefix('res://')+'.import')).read_text(encoding='utf-8')
    def setting(key):
        m=re.search(r'(?m)^'+re.escape(key)+r'=(.*)$',txt)
        return m[1].strip() if m else None
    if setting('importer')!='"texture"' or setting('type')!='"CompressedTexture2D"' or setting('source_file')!=json.dumps(path) or setting('process/size_limit')!='0':
        raise ValueError(f'Unaudited import format or resize: {path}')
    mode=setting('compress/mode')
    if mode not in ('0','1','2','3'): raise ValueError(f'Unsupported compression {mode}: {path}')
    # For this Windows S3TC/BPTC export, an explicit VRAM .s3tc.ctex route
    # guarantees a block-compressed LDR texture, worst 16 bytes per 4x4 block.
    preset=(ROOT/'export_presets.cfg').read_text()
    bc=mode=='2' and setting('path.s3tc') and '"vram_texture": true' in txt and 'texture_format/s3tc_bptc=true' in preset and 'texture_format/etc2_astc=false' in preset
    mip=setting('mipmaps/generate')=='true'
    if mip and setting('mipmaps/limit')!='-1': raise ValueError(f'Unexpected mip limit {path}')
    return {'import_sha256':hashlib.sha256(txt.encode()).hexdigest(),'mipmaps':mip,'allocation':'bc16' if bc else 'rgba8'}


def dimensions(raw):
    if raw.startswith(b'\x89PNG\r\n\x1a\n') and raw[12:16]==b'IHDR':
        if raw[24]>8: raise ValueError('Unsupported >8bit PNG')
        return struct.unpack('>II',raw[16:24])
    if raw[:4]!=b'RIFF' or raw[8:12]!=b'WEBP': raise ValueError('Not static WebP/PNG')
    pos=12
    while pos+8<=len(raw):
        tag=raw[pos:pos+4]; n=int.from_bytes(raw[pos+4:pos+8],'little'); d=raw[pos+8:pos+8+n]
        if tag==b'VP8X':
            if len(d)<10 or d[0]&2: raise ValueError('Animated/truncated WebP')
            return (int.from_bytes(d[4:7],'little')+1,int.from_bytes(d[7:10],'little')+1)
        if tag==b'VP8L' and len(d)>=5 and d[0]==0x2f:
            v=int.from_bytes(d[1:5],'little'); return ((v&0x3fff)+1,((v>>14)&0x3fff)+1)
        if tag==b'VP8 ' and len(d)>=10 and d[3:6]==b'\x9d\x01\x2a':
            return tuple(x&0x3fff for x in struct.unpack('<HH',d[6:10]))
        pos+=8+n+(n&1)
    raise ValueError('Missing WebP dimensions')


def gpu_bytes(w,h,mip,allocation):
    if not (0<w<=16384 and 0<h<=16384): raise ValueError(f'Invalid texture dimensions {w}x{h}')
    total=0
    while True:
        total += max(4*w*h if allocation=='rgba8' else 0, ((w+3)//4)*((h+3)//4)*16)
        if not mip or (w==1 and h==1): return total
        w=max(1,w//2); h=max(1,h//2)


def asset(path,previous):
    if not re.fullmatch(r'res://assets/photoreal/[A-Za-z0-9_./-]+\.(webp|png)',path) or '..' in path or '//' in path.removeprefix('res://'):
        raise ValueError(f'Noncanonical texture path: {path}')
    raw=(ROOT/path.removeprefix('res://')).read_bytes()
    pointer=re.fullmatch(rb'version https://git-lfs.github.com/spec/v1\r?\noid sha256:([0-9a-f]{64})\r?\nsize (\d+)\r?\n',raw)
    if pointer:
        sha=pointer[1].decode(); size=int(pointer[2]); receipt=previous.get(path,{})
        if receipt.get('sha256')!=sha or receipt.get('size')!=size:
            raise ValueError(f'Hydrate changed/new texture before regeneration: {path}')
        w,h=receipt['width'],receipt['height']
    else:
        sha=hashlib.sha256(raw).hexdigest(); size=len(raw); w,h=dimensions(raw)
    meta=import_meta(path)
    return {'sha256':sha,'size':size,'width':w,'height':h,**meta}


def loader_contract():
    # Bind audited load/ownership recipes (not unrelated gameplay source) to the
    # receipt. A future change needs regeneration and ownership review even if
    # it happens to leave the candidate filenames unchanged.
    calls={
        'maps/Fidelity.gd': ['scan','scan_material','wet_scan_material'],
        'maps/MapBase.gd': ['ground','scan_ground','_look_paint','surface'],
        'maps/photoreal/ScanTrees.gd': ['_bark','meshes','plant'],
        'maps/photoreal/ScanCover.gd': ['_texture','_material','forms','skin','_renew','_wear'],
        'maps/photoreal/ScanDress.gd': ['lay','wood','cover','_green'],
        'maps/photoreal/GroundPatch.gd': ['_setup'],
        'maps/photoreal/ScanHills.gd': ['build'],
    }
    return {path:hashlib.sha256('\n'.join(func(source(path),n) for n in names).encode()).hexdigest()
            for path,names in calls.items()}


def build(previous):
    found=recipes(); assets={}; maps={}
    for map_id, candidates in found.items():
        maps[map_id]=[]
        for p in candidates:
            if p not in assets: assets[p]=asset(p,previous)
            a=assets[p]; n=gpu_bytes(a['width'],a['height'],a['mipmaps'],a['allocation'])
            if n<=CAP: maps[map_id].append({'path':p,'gpu_bytes':n})
        if not maps[map_id]: raise ValueError(f'No candidates fit {map_id}')
    return {'version':1,'maps':maps,'assets':dict(sorted(assets.items())), 'loader_contract':loader_contract()}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode',choices=['list','write','check'])
    args=parser.parse_args()
    if args.mode=='list':
        print('\n'.join(sorted(set(p for d in recipes().values() for p in d)))); return
    previous=json.loads(OUTPUT.read_text(encoding='utf-8')) if OUTPUT.is_file() else {}
    current=build(previous.get('assets',{}))
    rendered=json.dumps(current,ensure_ascii=False,indent=2)+'\n'
    if args.mode=='write': OUTPUT.write_text(rendered,encoding='utf-8',newline='\n')
    elif current!=previous: raise SystemExit('Card texture manifest stale: hydrate candidates and run python ci/card_textures.py write')
    print(f'CARD_TEXTURE_MANIFEST maps={len(current["maps"])} assets={len(current["assets"])} PASS')


if __name__=='__main__': main()
