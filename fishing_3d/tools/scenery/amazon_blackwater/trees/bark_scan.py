#!/usr/bin/env python3
"""Verify published CC0 originals before processing. Product has no network dependency."""
from pathlib import Path
import hashlib,io,json,zipfile,urllib.request,argparse
from PIL import Image
import numpy as np
HERE=Path(__file__).resolve().parent;DEFAULT=HERE.parents[3]/'assets/photoreal/amazon_blackwater/trees'
def fetch(url,h,cache):
 path=cache/h if cache else None
 if path and path.exists():b=path.read_bytes()
 else:
  b=urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'SceneryAssetBake/1'}),timeout=40).read()
  assert hashlib.sha256(b).hexdigest()==h,(url,h)
  if path:path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(b)
 assert hashlib.sha256(b).hexdigest()==h;return b
def im(b):return Image.open(io.BytesIO(b)).convert('RGB')
def run(out,cache):
 out.mkdir(parents=True,exist_ok=True)
 for rec in json.loads((HERE/'scan_manifest.json').read_text()):
  maps=rec['maps']
  if rec['id']=='Bark005':
   blob=fetch(rec['url'],rec['sha256'],cache);z=zipfile.ZipFile(io.BytesIO(blob));imgs={}
   for key,meta in maps.items():
    data=z.read(next(s for s in z.namelist() if s.endswith(key)));assert hashlib.sha256(data).hexdigest()==meta['sha256'];imgs[key.split('_')[-1].split('.')[0]]=im(data)
   diff=imgs['Color'];normal=imgs['NormalGL'];ao=np.asarray(imgs['AmbientOcclusion'])[:,:,0];ro=np.asarray(imgs['Roughness'])[:,:,0];arm=Image.fromarray(np.stack((ao,ro,np.zeros_like(ro)),axis=-1));stem='kapok_bark'
  else:
   tex={k:im(fetch(m['url'],m['sha256'],cache)) for k,m in maps.items()}
   diff,normal,arm=tex['Diffuse'],tex['nor_gl'],tex['arm'];stem='palm_bark'
  for slot,img in [('diff',diff),('nor',normal),('arm',arm)]:img.save(out/(stem+'_'+slot+'.webp'),lossless=True,method=6)
if __name__=='__main__':
 cli=argparse.ArgumentParser();cli.add_argument('--out',type=Path,default=DEFAULT);cli.add_argument('--originals',type=Path);a=cli.parse_args();run(a.out,a.originals)
