#!/usr/bin/env python3
"""Numerical validation independent of the Rust writer and Godot loader.
Measure exact-vector vs generated waterline discrepancy; no "sub-10m DEM" claim.
"""
from pathlib import Path
import hashlib,json,math,struct,sys
import numpy as np
from osgeo import osr
p=Path(sys.argv[1]);read=lambda f:json.loads((p/f).read_text())
m=read('manifest.json');vec=read('coast-source.json')
a=np.array(read('height.json'),dtype='<f4').reshape(91,91)
s=np.array(read('shore.json'),dtype='<f4').reshape(91,91)
for id,g in [('height',a),('shore',s)]:
    assert hashlib.sha256(g.tobytes()).hexdigest()==m[id+'_f32le_sha256']
assert np.isfinite(a).all() and np.isfinite(s).all()
assert np.array_equal(a>0,s>0) and np.sum(s>0)==5913 and np.sum(s<0)==2368
def ref(n):
    r=osr.SpatialReference();r.ImportFromEPSG(n);r.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER);return r
xy=osr.CoordinateTransformation(ref(4326),ref(32652))
spot=m['spot'];e,n,_=xy.TransformPoint(spot['lon'],spot['lat'])
assert math.hypot(e-m['e0']-spot['x'],m['n0']-n-spot['z'])<.000002
pts=np.array([(x-m['e0'],m['n0']-y) for x,y,_ in xy.TransformPoints(vec['coordinates_lon_lat'])])
def tri(g,x,z):
    xx=(x+450)/10; zz=(z+450)/10;i=min(int(xx),89);j=min(int(zz),89);u=xx-i;v=zz-j
    return ((1-u)*g[j,i]+(u-v)*g[j,i+1]+v*g[j+1,i+1] if u>=v else
            (1-v)*g[j,i]+(v-u)*g[j+1,i]+u*g[j+1,i+1])
# Sample *drawn* zero-height line for every crossing in actual game triangle layout.
# Calculate shortest distance to exact OSM segments, never to the artificial closure.
start=pts[:-1];delta=np.diff(pts,axis=0);inv=1/(delta*delta).sum(axis=1)
err=[]
for j in range(90):
 for i in range(90):
  for off in [((0,0),(1,0),(1,1)),((0,0),(1,1),(0,1))]:
   q=[np.array([(i+x)*10-450,(j+z)*10-450]) for x,z in off]
   y=[float(a[j+z,i+x]) for x,z in off];cross=[]
   for k in range(3):
    l=(k+1)%3
    if (y[k]>0)!=(y[l]>0):cross.append(q[k]+(q[l]-q[k])*(y[k]/(y[k]-y[l])))
   if len(cross)==2:
    for t in [0,.5,1]:
     v=cross[0]*(1-t)+cross[1]*t;d=v-start;part=np.clip((d*delta).sum(axis=1)*inv,0,1)
     err.append(float(np.linalg.norm(d-part[:,None]*delta,axis=1).min()))
assert len(err)>300
ground=tri(a,spot['x'],spot['z']);dist=tri(s,spot['x'],spot['z'])
assert abs(ground-2.52650)<.001 and abs(dist-14.0429)<.001
h=read('horizon.json');assert len(h['angle_deg_range_m'])==720 and abs(h['eye_m']-ground-1.59)<.001
assert max(err)<10
print('3D geometry: %d waterline samples vs OSM; normalized triangle mesh positional discrepancy metres p50=%.3f p95=%.3f max=%.3f' %(len(err),*np.percentile(err,[50,95]),max(err)))
print('No absolute coast accuracy claim; PGS/datum unknown. Dsm/OSM mixed-coast mismatch is not a tide correction.')
print('UTM point (%.5f,%.5f); ground %.5fm; eye %.5fm; signed shore %.5fm; extent 900m; DEM profile bearing 240° %s' %(e,n,ground,ground+1.59,dist,h['angle_deg_range_m'][480]))
