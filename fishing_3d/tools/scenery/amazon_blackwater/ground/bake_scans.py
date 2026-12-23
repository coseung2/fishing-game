"""Rio Negro dry-season ground. python -B bake_scans.py ORIGINALS OUT -- see README.
Reads the publisher's measured displacement, not grayscale luminance or integrated normals.
Originals are stored as ORIGINALS/<Poly Haven ID>/<filename>; source lock is sources.json.
"""
from pathlib import Path
import argparse, hashlib, json, subprocess
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter

SOURCE=json.loads(Path(__file__).with_name('sources.json').read_text())
def source_dir(raw):
    paths={}
    for name,info in SOURCE.items():
        for s in info['files']:
            p=raw/name/s['file']; b=p.read_bytes()
            if len(b)!=s['bytes'] or hashlib.sha256(b).hexdigest()!=s['sha256']: raise ValueError('Unexpected scan: '+str(p))
            paths[name,s['role']]=p
    return paths
def height(path):
    # Most PNG readers silently convert 16-bit RGB/grey-alpha to 8-bit.
    b=path.read_bytes(); assert b[24]==16
    w,h=Image.open(path).size
    channel=subprocess.check_output(['convert',str(path),'-channel','R','-separate','+channel','-depth','16','-endian','LSB','gray:-'])
    return np.frombuffer(channel,dtype='<u2').reshape(h,w).astype('f4')/65535.
def norm(a,low=.8,high=99.2):
    lo,hi=np.percentile(a,[low,high]);return np.clip((a-lo)/(hi-lo),0,1)
def scaled(h,ny,nx,tiles=1):
    y=(np.arange(ny,dtype='f4')+.5)*(h.shape[0]*tiles/ny)-.5
    x=(np.arange(nx,dtype='f4')+.5)*(h.shape[1]*tiles/nx)-.5
    return map_coordinates(h,np.broadcast_arrays(y[:,None],x[None,:]),mode='grid-wrap',order=1)
def export(im,p,lossless=True,quality=92):
    im.save(p,'WEBP',lossless=lossless,method=5,quality=quality)
def bake(raw,out):
    out.mkdir(parents=True,exist_ok=True);files=source_dir(raw);paths=[]
    dune=norm(height(files['aerial_beach_01','Displacement']))
    fine=norm(height(files['damp_beach_sand','Displacement']))
    mud=norm(height(files['mud_forest','Displacement']))
    # 30m photographed tidal shape (not an ocean-wave animation) and fifteen
    # repeats of a real 2m compact-grain field. The crop is periodic at 30m.
    wide=scaled(gaussian_filter(dune,1.3,mode='wrap'),2048,2048)
    sand=np.clip(.035+.785*wide+.155*scaled(fine,2048,2048,15),0,1)
    for name,field in [('sand_height',sand),('mud_height',mud)]:
        p=out/(name+'.webp');export(Image.fromarray(np.rint(field*255).astype('u1')),p);paths.append(p)
    # The full 30m scan supplies the subdued broad grain sorting underneath a
    # second, independent near field. Never tile the 30m colour at 2m.
    p=out/'sand_macro.webp'; im=Image.open(files['aerial_beach_01','Diffuse']).convert('RGB').resize((512,512),Image.Resampling.LANCZOS)
    export(im,p,False,92);paths.append(p)
    for id,prefix in [('damp_beach_sand','fine'),('dry_riverbed_rock','face')]:
        for role,name in [('Diffuse','color'),('nor_gl','normal'),('arm','arm')]:
            p=out/(prefix+'_'+name+'.webp')
            im=Image.open(files[id,role]).convert('RGB')
            assert im.size==(2048,2048)
            export(im,p,role!='Diffuse',91);paths.append(p)
    for p in paths: print(p.name,p.stat().st_size,hashlib.sha256(p.read_bytes()).hexdigest(),flush=True)
if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('raw',type=Path);ap.add_argument('out',type=Path);a=ap.parse_args();bake(a.raw,a.out)
