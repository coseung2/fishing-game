"""Run with python -I, passing an empty cache directory outside the game."""
import sys, pathlib, json, urllib.request, struct, re, concurrent.futures, hashlib
root=pathlib.Path(sys.argv[1]);root.mkdir(exist_ok=True)
base='https://huggingface.co/datasets/codepawl/world-fish-glb/'
commit=json.load(urllib.request.urlopen('https://huggingface.co/api/datasets/codepawl/world-fish-glb',timeout=25))['sha']
url=base+'resolve/'+commit+'/'
rows=[json.loads(line) for line in urllib.request.urlopen(url+'metadata.jsonl',timeout=25)]
assert len(rows)==121 and len({i['id'] for i in rows})==121

def fetch(i):
    key=i['id'];assert re.fullmatch('[a-z0-9_]+',key) and i['license']=='CC0-1.0'
    path=f'engine/{key}/{key}.glb';assert i['file_name']==path
    dest=root/key;dest.mkdir(exist_ok=True);out=dest/'source.glb'
    for retry in range(3):
        try:
            b=out.read_bytes() if out.exists() else urllib.request.urlopen(url+path,timeout=50).read(12000000)
            magic,ver,size,n,t=struct.unpack('<4sIIII',b[:20]);assert magic==b'glTF' and ver==2 and size==len(b)==i['engine_bytes']
            doc=json.loads(b[20:20+n]);assert not any('uri' in a for a in doc['images']+doc['buffers'])
            i.update(sha256=hashlib.sha256(b).hexdigest(),revision=commit)
            if not out.exists():out.write_bytes(b)
            return
        except Exception as e:
            if retry==2:print(key,type(e).__name__)
with concurrent.futures.ThreadPoolExecutor(5) as pool:list(pool.map(fetch,rows))
print('verified',sum('sha256' in x for x in rows));(root/'manifest.json').write_text(json.dumps(rows),encoding='utf8')
