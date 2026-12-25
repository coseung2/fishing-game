"""Blender background: blender -b -P bvh_check.py -- ASSET_DIRECTORY
Check exact serialized glTF faces for non-neighbour self intersection."""
import json, struct, sys
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree
root=Path(sys.argv[sys.argv.index('--')+1]);files=sorted(root.glob('*.glb'))
if len(files)!=16:raise ValueError('16 GLBs required')
for path in files:
    raw=path.read_bytes();jlen=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+jlen]);buf=raw[28+jlen:];pr=j['meshes'][0]['primitives'][0]
    def arr(i,typ,cols):
        a=j['accessors'][i];b=j['bufferViews'][a['bufferView']]
        return np.frombuffer(buf,dtype=typ,count=a['count']*cols,offset=b.get('byteOffset',0)+a.get('byteOffset',0))
    p=arr(pr['attributes']['POSITION'],'<f4',3).reshape(-1,3);ix=arr(pr['indices'],'<u2',1).reshape(-1,3)
    w,ids=np.unique(p,axis=0,return_inverse=True); fi=ids[ix]; bvh=BVHTree.FromPolygons(w.tolist(),fi.tolist(),all_triangles=True)
    pairs=[(a,b) for a,b in bvh.overlap(bvh) if a<b and set(fi[a]).isdisjoint(fi[b])]
    print('BVH',path.name,'nonadjacent_hits',len(pairs))
    if pairs: raise ValueError(path.name+': self intersections '+str(pairs[:8]))
print('BVH 16/16 clear')
