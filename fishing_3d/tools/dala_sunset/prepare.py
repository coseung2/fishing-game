#!/usr/bin/env python3
"""Prepare measured DSM, separate ODbL coastline and a non-walkable sightline.
Offline only. Inputs are verified against the frozen source snapshot. GDAL 3.10.3.
The local northern closure is specific to this directed way and AOI: fail on change.
"""
import argparse, hashlib, json, math
from pathlib import Path
import numpy as np
from osgeo import gdal, ogr, osr
gdal.UseExceptions(); ogr.UseExceptions()
DEM='babf0edcea1bb270ceb3f3fb45aa095676f7555f6e9856ddb09111ac0c0e3b19'
OSM='6af766cf25ad48d636c439f4867ea5a71f638b0d0fbbc3f2f1e8f8eaeebc5243'
E,N=445406,3847522
def check(path, sha):
    if hashlib.sha256(path.read_bytes()).hexdigest()!=sha: raise ValueError('unexpected source: '+str(path))
def point(x,y):
    p=ogr.Geometry(ogr.wkbPoint);p.AddPoint_2D(x,y);return p
def ref(code):
    r=osr.SpatialReference();r.ImportFromEPSG(code);r.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER);return r
def bilinear(a,x,y):
    i=np.floor(x).astype(int); j=np.floor(y).astype(int)
    assert np.all((i>=0)&(j>=0)&(i<a.shape[1]-1)&(j<a.shape[0]-1))
    u=x-i;v=y-j
    return (1-v)*((1-u)*a[j,i]+u*a[j,i+1])+v*((1-u)*a[j+1,i]+u*a[j+1,i+1])
def main():
    cli=argparse.ArgumentParser();cli.add_argument('tile',type=Path);cli.add_argument('snapshot',type=Path);cli.add_argument('out',type=Path)
    args=cli.parse_args();check(args.tile,DEM)
    osm=json.loads(args.snapshot.read_text())
    if 'coordinates_lon_lat' in osm:
        check(args.snapshot,'27323c2c80b543d2accc19ee4c29772ea5499dbf679291a4160e4f82a8a22c6b')
        w={'id':osm['way'],'tags':osm['tags'],'geometry':[{'lon':x,'lat':y} for x,y in osm['coordinates_lon_lat']]}
        osm={'elements':[w],'osm3s':{'timestamp_osm_base':osm['timestamp']}}
    else: check(args.snapshot,OSM)
    out=args.out;out.mkdir(exist_ok=False,parents=True)
    w,=osm['elements'];assert w['id']==22784245 and w['tags']['natural']=='coastline'
    geo=w['geometry']; active=[i for i,p in enumerate(geo) if p];assert active==list(range(active[0],active[-1]+1))
    fwd=osr.CoordinateTransformation(ref(4326),ref(32652))
    att=[(geo[i]['lon'],geo[i]['lat']) for i in active]
    pts=[(x-E,y-N) for x,y,h in fwd.TransformPoints(att)]
    assert pts[0][0]<-450 and pts[-1][0]>450
    line=ogr.Geometry(ogr.wkbLineString);ring=ogr.Geometry(ogr.wkbLinearRing)
    for p in pts: line.AddPoint_2D(*p);ring.AddPoint_2D(*p)
    # Synthetic closing edges wholly outside the AOI, NEVER used as coastline.
    top=max(y for x,y in pts)+1000
    for p in [(pts[-1][0],top),(pts[0][0],top),pts[0]]: ring.AddPoint_2D(*p)
    land=ogr.Geometry(ogr.wkbPolygon);land.AddGeometry(ring);assert land.IsValid() and land.GetArea()>0
    side=0
    for (x,y),(X,Y) in zip(pts,pts[1:]):
        mx,my=(x+X)/2,(y+Y)/2
        if max(abs(mx),abs(my))<450:
            d=math.hypot(X-x,Y-y);nx,ny=(y-Y)/d,(X-x)/d
            assert land.Contains(point(mx+nx*.25,my+ny*.25)) and not land.Contains(point(mx-nx*.25,my-ny*.25));side+=1
    assert side>0
    snap={'license':'ODbL-1.0','attribution':'© OpenStreetMap contributors','way':w['id'],'timestamp':osm['osm3s']['timestamp_osm_base'],'tags':w['tags'],'source_sha256':OSM,'coordinates_lon_lat':att}
    (out/'coast-source.json').write_text(json.dumps(snap,ensure_ascii=False,separators=(',',':'))+'\n')
    tile=gdal.Open(str(args.tile))
    assert tile.RasterXSize==tile.RasterYSize==3600 and tile.GetRasterBand(1).DataType==gdal.GDT_Float32
    def warp(bounds,n):
        return gdal.Warp('',tile,format='MEM',dstSRS='EPSG:32652',outputBounds=bounds,width=n,height=n,resampleAlg='bilinear',errorThreshold=0,outputType=gdal.GDT_Float32).ReadAsArray()
    raw=warp((E-455,N-455,E+455,N+455),91); assert np.isfinite(raw).all()
    np.savetxt(out/'dsm.tsv',raw,fmt='%.8f')
    dist=np.empty_like(raw)
    for j in range(91):
        for i in range(91):
            p=point(i*10-450,450-j*10);dist[j,i]=line.Distance(p)*(1 if land.Contains(p) else -1)
    np.savetxt(out/'shore.tsv',dist,fmt='%.8f')
    SE,SN,_=fwd.TransformPoint(128.40632,34.7682);sx,sz=SE-E,N-SN
    sp=point(sx,-sz);assert land.Contains(sp) and abs(line.Distance(sp)-14.0429)<.02
    # Long-range, non-playable angular silhouette only; native DEM at 30m sampling
    # (nearest visible 900m square boundary through 15 km) includes curvature.
    # Start at the actual playable boundary along each ray; no features invented.
    a=warp((SE-15255,SN-15255,SE+15255,SN+15255),1017)
    az=np.deg2rad(np.arange(720)*.5);dx=np.sin(az);dz=-np.cos(az)
    bx=np.where(dx>=0,450-sx,-450-sx);bz=np.where(dz>=0,450-sz,-450-sz)
    with np.errstate(divide='ignore'): edge=np.minimum(bx/dx,bz/dz)
    # Actual camera height uses the same nearshore elevation coupling / triangle as Rust/Godot.
    pos=np.maximum(raw,.10)*np.minimum(np.maximum(dist,0)/10,1)
    h=np.where(dist>=0,pos,-np.minimum(-dist*.15,18))
    fx=(sx+450)/10;fz=(sz+450)/10;i=int(fx);j=int(fz);u=fx-i;v=fz-j
    eye=float((1-u)*h[j,i]+(u-v)*h[j,i+1]+v*h[j+1,i+1] if u>=v else (1-v)*h[j,i]+(v-u)*h[j+1,i]+u*h[j+1,i+1])+1.59
    prof=[]
    for k in range(720):
        r=np.arange(edge[k]+1,15001,30);x=508+r*dx[k]/30;y=508+r*dz[k]/30
        hh=bilinear(a,x,y);ang=np.arctan2(hh-eye-r*r/(2*6371000),r);idx=int(np.argmax(ang))
        prof.append([round(float(np.rad2deg(ang[idx])),5),round(float(r[idx]),2)])
    (out/'horizon.json').write_text(json.dumps({'step_deg':.5,'eye_m':round(eye,5),'angle_deg_range_m':prof},separators=(',',':'))+'\n')
    print(f'258 OSM vertices; land-left bilateral tests={side}; land vertices={np.sum(dist>0)} water={np.sum(dist<0)}; spot local=({sx:.6f},{sz:.6f}) inland={line.Distance(sp):.4f}m eye={eye:.4f}m; DSM={raw.min():.3f}..{raw.max():.3f}m; horizon WSW={prof[480]}')
if __name__=='__main__':main()
