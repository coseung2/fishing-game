#!/usr/bin/env python3
"""Rebuild Caddo's 2K and 1K model textures from the original Poly Haven CC0 JPEGs.
The originals stay outside the repository. Pass --fetch to download deliberately."""
from pathlib import Path
from urllib.request import Request,urlopen
import argparse,hashlib,json
from PIL import Image
HOME=Path(__file__).resolve().parents[4]
BASE='https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/metasequoia_bark/'
SOURCES={'diff':('metasequoia_bark_diff_2k.jpg',3320249,'e9c79aad6365591488fa231894d90af936df8be570eb8d1e03faf818c4c3cb2f'),
         'nor':('metasequoia_bark_nor_gl_2k.jpg',4310872,'02e44247d612a55bb3f095df06a4eb97e65183f5a398cbc95dfcce1a035c8579'),
         'arm':('metasequoia_bark_arm_2k.jpg',2904756,'56819e6bc62c678b27e3049cfe9638cabfc8bcfc3e4762cc07b9947a6461679b')}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def convert(inp,out,fetch):
 out.mkdir(parents=True,exist_ok=True);report={}
 for key,(name,sz,digest) in SOURCES.items():
  path=inp/name
  if fetch and not path.is_file():
   inp.mkdir(parents=True,exist_ok=True)
   with urlopen(Request(BASE+name,headers={'User-Agent':'Caddo offline scenery bake'}),timeout=90) as src:path.write_bytes(src.read())
  assert path.stat().st_size==sz and sha(path)==digest, 'Unverified CC0 source: '+str(path)
  target=out/('bark_'+key+'.webp')
  with Image.open(path) as img:
   img=img.convert('RGB')
   # Keep the original 1.9 m scan both directions even when the production
   # JPG carries excess raster padding/resolution. GL tangent-space stays GL.
   img=img.resize((2048,2048),Image.Resampling.LANCZOS) if img.size!=(2048,2048) else img
   if key=='arm':img=img.resize((1024,1024),Image.Resampling.LANCZOS)
   img.save(target,quality=(90 if key=='diff' else 97 if key=='nor' else 94),method=6)
  report[key]={'source':BASE+name,'bytes':sz,'sha256':digest,'output':target.name,'output_bytes':target.stat().st_size,'output_sha256':sha(target)}
 (out/'scan.json').write_text(json.dumps({'name':'Metasequoia Bark','creator':'Charlotte Baglioni','license':'CC0-1.0','asset':'https://polyhaven.com/a/metasequoia_bark','physical_width_m':1.9,'note':'Related deciduous conifer bark; not a Taxodium field scan. Water-oak uses the game’s existing Jolcham Oak bark.','files':report},ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('sources',type=Path);a.add_argument('--out',type=Path,default=HOME/'assets/photoreal/cypress/trees');a.add_argument('--fetch',action='store_true');q=a.parse_args();convert(q.sources,q.out,q.fetch)
