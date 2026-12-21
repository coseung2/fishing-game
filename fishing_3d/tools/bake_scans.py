"""Build reduced vertex-colour field specimens from CC0 GLBs. python -I bake_scans.py CACHE [limit]"""
import numpy as np
from PIL import Image
from pathlib import Path
import json, io, hashlib, urllib.request, concurrent.futures, struct, sys, re
root=Path(__file__).resolve().parents[2]
cache=Path(sys.argv[1]); paths=json.loads((root/'docs/objaverse-paths.json').read_text())
base='https://huggingface.co/datasets/allenai/objaverse/resolve/main/'
folder=cache/'samples';folder.mkdir(exist_ok=True)

def convert(key):
    dest=folder/(key+'.bin')
    if dest.exists():return True
    try:
        assert re.fullmatch('glbs/[0-9-]+/'+key+'.glb',paths[key]) and re.fullmatch('[0-9a-f]{32}',key)
        src=cache/key/(key+'.glb')
        b=src.read_bytes() if src.exists() else urllib.request.urlopen(base+paths[key],timeout=65).read(320000000)
        magic,v,size,n,t=struct.unpack('<4sIIII',b[:20]);assert magic==b'glTF' and v==2 and size==len(b)
        j=json.loads(b[20:20+n]);data=memoryview(b)[28+n:];views=j['bufferViews']
        def view(idx):
            a=views[idx]; off=a.get('byteOffset',0);return data[off:off+a['byteLength']]
        def acc(idx,n):
            a=j['accessors'][idx];typ={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']];step=np.dtype(typ).itemsize
            return np.ndarray((a['count'],n),dtype=typ,buffer=view(a['bufferView']),offset=a.get('byteOffset',0),strides=(views[a['bufferView']].get('byteStride',step*n),step))
        textures={};pts=[];rgb=[];tri=[];off=0
        for mesh in j['meshes']:
            for part in mesh['primitives']:
                att=part['attributes'];vs=acc(att['POSITION'],3);ix=acc(part['indices'],1)
                if len(ix)<150 or 'TEXCOORD_0' not in att:continue
                mid=part['material']; mat=j['materials'][mid]['pbrMetallicRoughness']
                if 'baseColorTexture' not in mat:continue
                if mid not in textures:
                    img=j['images'][j['textures'][mat['baseColorTexture']['index']]['source']];im=Image.open(io.BytesIO(view(img['bufferView'])));im.thumbnail((1536,1536));textures[mid]=np.asarray(im.convert('RGB'))
                pic=textures[mid];h,w=pic.shape[:2];uv=acc(att['TEXCOORD_0'],2)%1
                rgb.append(pic[(uv[:,1]*(h-1)).astype(int),(uv[:,0]*(w-1)).astype(int)]);pts.append(vs);tri.append(ix.reshape(-1,3).astype(np.int32)+off);off+=len(vs)
        xyz=np.concatenate(pts);faces=np.concatenate(tri);colors=np.concatenate(rgb);xyz-=xyz.mean(0)
        axes=np.linalg.eigh(np.cov(xyz[::5].T))[1][:,::-1];xyz=(xyz@axes).astype('f');xyz-=(xyz.max(0)+xyz.min(0))*.5;xyz/=np.ptp(xyz[:,0]);assert np.isfinite(xyz).all()
        # Broader extremity points towards the snout. Orient the darker flank dorsally.
        if np.std(xyz[xyz[:,0]<-.32,2])>np.std(xyz[xyz[:,0]>.32,2]):xyz[:,0]*=-1
        if colors[xyz[:,1]>0].mean()>colors[xyz[:,1]<0].mean():xyz[:,1]*=-1
        for resolution in (135,100,72,52,38,26,18,12):
            cells=np.rint(xyz*resolution).astype(np.int32)@np.array([1,1024,1048576],dtype=np.int32)
            _,inverse=np.unique(cells,return_inverse=True);inverse=inverse.ravel();new=inverse[faces];a,b1,c=new.T;new=new[(a!=b1)&(a!=c)&(b1!=c)]
            if len(new)<17000:break
        count=np.bincount(inverse)
        def avg(arr):return np.stack([np.bincount(inverse,col)/count for col in arr.T],1)
        pos=avg(xyz).astype('<f4');col=avg(colors).astype('u1');assert 100<len(pos)<65535 and 100<len(new)<45000,(len(pos),len(new))
        dest.write_bytes(struct.pack('<II',len(pos),len(new))+pos.tobytes()+col.tobytes()+new.astype('<u2').tobytes());dest.with_suffix('.sha').write_text(hashlib.sha256(b).hexdigest());return True
    except Exception as e:print(key,type(e).__name__,str(e)[:80],flush=True);return False
if __name__=='__main__':
    ids=sorted(paths,key=lambda k:not (cache/k).exists())[:int(sys.argv[2]) if len(sys.argv)>2 else None]
    with concurrent.futures.ThreadPoolExecutor(3) as pool:print('verified scans',sum(pool.map(convert,ids)),len(ids))
