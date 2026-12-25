"""Blender background: blender -b -P bvh_check.py -- ASSET_DIRECTORY
Check exact serialized glTF faces for non-neighbour self intersection."""
import json, struct, sys
from pathlib import Path
import numpy as np
from mathutils.bvhtree import BVHTree
root=Path(sys.argv[sys.argv.index('--')+1]);files=sorted(root.glob('*.glb'))
if len(files)!=8:raise ValueError('8 GLBs required')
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
print('BVH 8/8 clear')
# Isolated soil datum. Check the real meshes' vertical interval on a 1cm
# lattice, plus dense visible vertex/centroid checks. A floating hose would
# have a positive lower crossing before reaching y=0. Contact is evaluated
# independently of the neutral ground fixture.
from mathutils import Vector
report=[]
for path in files:
    raw=path.read_bytes();jlen=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+jlen]);buf=raw[28+jlen:];pr=j['meshes'][0]['primitives'][0]
    p=arr(pr['attributes']['POSITION'],'<f4',3).reshape(-1,3);ix=arr(pr['indices'],'<u2',1).reshape(-1,3)
    w,ids=np.unique(p,axis=0,return_inverse=True);fi=ids[ix]
    bvh=BVHTree.FromPolygons(w.tolist(),fi.tolist(),all_triangles=True)
    tested=0;visible=0;floating=[];attached=0;deepest=-1;support=[];attached_top=[]
    # Vertical first/second surface at actual top-visible positions. Root
    # cross-section edges naturally approach the ground, so distinguish an
    # optional 2mm remesh/float tolerance from an actual pocket >2mm.
    probes=set((round(float(x),5),round(float(z),5)) for x in np.arange(w[:,0].min()+.003,w[:,0].max(),.01) for z in np.arange(w[:,2].min()+.003,w[:,2].max(),.01))
    probes.update((round(float(q[0]),5),round(float(q[2]),5)) for q in np.concatenate((w[w[:,1]>.006],w[fi].mean(axis=1))) if q[1]>.006)
    for x,z in sorted(probes):
        tested+=1
        top,_,_,_=bvh.ray_cast(Vector((x,.32,z)),Vector((0,-1,0)),.65)
        if top is None or top.y<=.002:continue
        visible+=1
        if (x+.42)**2+z*z<.40**2 and x<-.05: attached+=1
        lower,_,_,_=bvh.ray_cast(top-Vector((0,.00004,0)),Vector((0,-1,0)),.65)
        if lower is None:continue # exact tangent on projected silhouette
        deepest=max(deepest,lower.y)
        if lower.y>.002:
            if (x+.42)**2+z*z<.42**2:attached_top.append((x,z,lower.y,top.y))
            else:floating.append((x,z,lower.y,top.y))
        else:support.append((x,z))
    # A tiny natural rounded-side overhang is allowed only where it is
    # immediately joined to buried wood. No isolated unsupported component.
    from scipy.spatial import cKDTree
    gap=0 if not floating else float(np.max(cKDTree(support).query(np.array(floating)[:,:2])[0]))
    print('GROUND',path.name,'tested',tested,'visible',visible,'bole_overlap',attached,'float2mm',len(floating),'max_lower',deepest,'lateral_overhang_m',gap,'example',floating[:2])
    report.append(dict(file=path.name,probes=tested,visible=visible,bole_overlap=attached,lift_over_2mm=len(floating),max_lower=deepest,max_distance_to_embedded_m=gap,over_bole_inside=len(attached_top)))
    assert attached>100
    assert len(floating)/visible<.02 and gap<.035,(path.name,'unembedded area',len(floating),gap,floating[:5])
(root.parents[3]/'tools/scenery/cypress/ground_branch_roots/contact_checks.json').write_text(json.dumps(report,indent=2)+'\n')
