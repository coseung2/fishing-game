"""Bake map-local Rio Negro cross-bank crown envelopes, 3D trees and a daylight HDRI.
Only numpy/Pillow needed. See README for pinned input crops and their attribution.
"""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import random
import struct
import subprocess
import urllib.request

import numpy as np
from PIL import Image, ImageFilter

HERE=Path(__file__).resolve()
OUT=HERE.parents[4]/'assets/photoreal/amazon_blackwater/ridges'
CACHE=HERE.parents[5]/'builds/references/amazon_blackwater/studies'
BBOX=['-61.063154','-2.392615','-61.003154','-2.452615']
BASE='https://copernicus-dem-30m.s3.eu-central-1.amazonaws.com/'
TILE='Copernicus_DSM_COG_10_S03_00_W062_00_DEM'
DSM=BASE+TILE+'/'+TILE+'.tif'
WC='https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_S03W063_Map.tif'
SKY='kloofendal_48d_partly_cloudy_puresky_2k.hdr'
SKY_URL='https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/'+SKY
SKY_HASH='5244534e9cf5b606f2ff513aa00ddb161b0a4826ffd88a0d3bd03ac29247d198'
TYPES=('leaning_bank','forked_canopy','emergent_fan','pinnate')
NOMINAL=(15.,20.,25.,15.)
def sha(b): return hashlib.sha256(b).hexdigest()
def source(cache,fetch):
    for src,out in ((DSM,'ponta_dsm.tif'),(WC,'ponta_landcover.tif')):
        if fetch and not (cache/out).is_file():
            subprocess.run(['gdal_translate','-q','--config','GDAL_DISABLE_READDIR_ON_OPEN','EMPTY_DIR',
                '-projwin',*BBOX,'-co','COMPRESS=DEFLATE','/vsicurl/'+src,str(cache/out)],check=True)
    if fetch and not (cache/SKY).is_file():
        with urllib.request.urlopen(SKY_URL,timeout=80) as r: (cache/SKY).write_bytes(r.read())
    sky=(cache/SKY).read_bytes()
    if sha(sky)!=SKY_HASH: raise ValueError('Unrecognised pano; remeasure sun before changing the source')
    dem=np.asarray(Image.open(cache/'ponta_dsm.tif'),dtype='<f4')
    cls=np.asarray(Image.open(cache/'ponta_landcover.tif'),dtype='u1')
    if dem.shape!=(216,216) or cls.shape!=(720,720): raise ValueError('Wrong crop')
    if sha(dem.tobytes())!='02848979a50f17e5a8bcc49ec17c2d1416ddcf3635bbb47ed29c1bffa2fe90a8' or sha(cls.tobytes())!='fc2113d4666d88e68a63a27265395f06a234b522ed8065b6821444e8065f32df': raise ValueError('Decoded survey samples changed')
    return dem,cls,sky

def field(dem,cls):
    # Each cross-section follows the ESA water ribbon between the two large mid-
    # channel islands. Align its two edges with the game's existing riverbanks.
    # Horizontal distances here are an art fit, NOT map-scale survey coordinates.
    # R: canopy coverage, G: DSM canopy envelope ONLY, B: water coverage.
    tree=np.array(Image.fromarray(np.uint8(cls==10)*255).filter(ImageFilter.GaussianBlur(6.2)))/255
    water=np.array(Image.fromarray(np.uint8(cls==80)*255).filter(ImageFilter.GaussianBlur(5.0)))/255
    surface=np.asarray(Image.fromarray(dem).resize((720,720),Image.Resampling.BILINEAR))
    out=np.zeros((128,160,3),dtype=np.uint8)
    spans=[]
    for i,v in enumerate(np.linspace(.11,.56,160)):
        yy=int(v*719); mid=int((.410+.240*v)*719)
        # nearest true open-water centre; traverse to <55% open water.
        c=next((j for k in range(38) for j in [mid-k,mid+k] if .85<water[yy,j]),None)
        if c is None: raise ValueError('River mask disappeared')
        lo=hi=c
        while lo>1 and water[yy,lo]>.55: lo-=1
        while hi<718 and water[yy,hi]>.55: hi+=1
        if hi-lo<10: raise ValueError('Sampling a minor waterway accidentally')
        spans.append(hi-lo)
        for side,base in enumerate([lo,hi]):
            for j,d in enumerate(np.linspace(-1.,156.,64)):
                xx=int(np.clip(round(base+(-1 if side==0 else 1)*d),1,718))
                roi=np.s_[max(0,yy-3):min(720,yy+4),max(0,xx-3):min(720,xx+4)]
                crownh=np.clip((surface[roi]-13.)/32.,0,1).mean() # surface relative to survey water
                out[64*side+j,i]=np.rint(255*np.array([tree[roi].mean(),crownh,water[roi].mean()])).astype(np.uint8)
    f=io.BytesIO();Image.fromarray(out).save(f,'PNG',compress_level=9,optimize=False)
    return f.getvalue(),[min(spans),max(spans)]

def V(x,y,z): return np.array((x,y,z),dtype=np.float64)
UP=V(0,1,0)
def unit(v): return v/np.linalg.norm(v)
def frame(d):
    u=unit(np.cross(UP if abs(d[1])<.92 else V(0,0,1),d))
    return u,unit(np.cross(d,u))
class Mesh:
    def __init__(self): self.p=[];self.uv=[];self.col=[];self.tri=[];self.solids=[]
    def v(self,p,uv,leaf,light,salt):
        self.p.append(p);self.uv.append(uv);self.col.append([round(255*leaf),round(255*light),round(255*salt),255]);return len(self.p)-1
    def shell(self,rings,cap0,cap1):
        begin=len(self.tri);n=len(rings[0])
        for i in range(n):
            k=(i+1)%n
            self.tri.extend([(cap0,rings[0][k],rings[0][i]),(cap1,rings[-1][i],rings[-1][k])])
        for a,b in zip(rings,rings[1:]):
            for i in range(n):
                k=(i+1)%n;self.tri.extend([(a[i],a[k],b[k]),(a[i],b[k],b[i])])
        self.solids.append((begin,len(self.tri)))
    def wood(self,path,rs,n,r):
        direction=unit(path[-1]-path[0]);u,v=frame(direction);phi=r.random();salt=r.random();rings=[]
        for j,(p,radius) in enumerate(zip(path,rs)):
            ring=[]
            for i in range(n):
                a=math.tau*i/n+phi
                rr=radius*(1+.09*math.cos(a*3+phi))
                ring.append(self.v(p+rr*(math.cos(a)*u+math.sin(a)*v),(i/n,j*.71),0,.47+.44*j/(len(path)-1),salt))
            rings.append(ring)
        self.shell(rings,self.v(path[0],(.3,0.),0,.42,salt),self.v(path[-1],(.3,1.),0,.89,salt))
    def leaf(self,at,d,length,width,thick,droop,r,rich=False):
        # Solid keeled sprays. A sawtooth margin, offset longitudinal vein,
        # upper seam and hanging underside give air gaps and side silhouettes;
        # never alpha-tested cards or superposed planar petals.
        d=unit(d);side=unit(np.cross(UP,d));normal=unit(np.cross(d,side))
        salt=r.random();roll=r.uniform(-.48,.48);bias=r.uniform(-.23,.23)
        side,normal=side*math.cos(roll)+normal*math.sin(roll),normal*math.cos(roll)-side*math.sin(roll)
        rings=[]
        stations=[(.13,.46),(.36,.89),(.52,.71),(.69,1.),(.86,.41)] if rich else [(.23,.67),(.50,1.),(.77,.58)]
        for t,w in stations:
            p=at+d*(length*t)+side*(width*bias*math.sin(math.pi*t))+UP*(thick*.35*math.sin(math.pi*t)-droop*t*t)
            shape=((width*w,-thick*w*.16,.60),(-.08*width*w,thick*w,.90),(-width*w*.86,thick*w*.02,.76),(.06*width*w,-thick*w*.85,.46))
            rings.append([self.v(p+side*x+normal*y,(.11+t*.79,.08+.24*i),1,lit,salt) for i,(x,y,lit) in enumerate(shape)])
        self.shell(rings,self.v(at,(.04,.46),1,.53,salt),self.v(at+d*length-UP*droop,(.94,.47),1,.82,salt))
    def arrays(self):
        p=np.asarray(self.p,dtype='<f4');tri=np.asarray(self.tri,dtype='<u2')
        g=np.cross(p[tri[:,1]]-p[tri[:,0]],p[tri[:,2]]-p[tri[:,0]])
        if np.linalg.norm(g,axis=1).min()<1e-8: raise ValueError('Degenerate triangle')
        norm=np.zeros_like(p)
        for i in range(3): np.add.at(norm,tri[:,i],g)
        norm/=np.linalg.norm(norm,axis=1)[:,None]
        # Test EVERY shell separately; two inverted shells cannot cancel in a total.
        minimum=float('inf')
        for a,b in self.solids:
            faces=tri[a:b];local=p[faces].astype(float)-p[faces[0,0]].astype(float)
            volume=np.einsum('ij,ij->i',local[:,0],np.cross(local[:,1],local[:,2])).sum()/6.
            edges={}
            for face in faces.tolist():
                for v,w in zip(face,face[1:]+face[:1]):
                    key=min(v,w),max(v,w);n,sign=edges.get(key,(0,0));edges[key]=(n+1,sign+(1 if v<w else -1))
            if any(v!=(2,0) for v in edges.values()) or volume<=1e-6: raise ValueError(('Open shell/seam or inverted shell',volume))
            minimum=min(minimum,volume)
        # Area-weighting alone lets a long bark face dominate a tiny end cap,
        # and can invert smooth shading at the keel of a leaf. Limit incident
        # normals to a 67° cone about each visible face, weighted by corner
        # angle. Duplicate only glTF attribute seams; the audited positions
        # and closed triangles above are unmodified.
        face_n=g/np.linalg.norm(g,axis=1)[:,None]
        incident=[[] for _ in self.p]
        for ci in range(3):
            q=p[tri[:,ci]];e0=p[tri[:,(ci+1)%3]]-q;e1=p[tri[:,(ci+2)%3]]-q
            cs=np.einsum('ij,ij->i',e0,e1)/(np.linalg.norm(e0,axis=1)*np.linalg.norm(e1,axis=1))
            weights=np.arccos(np.clip(cs,-1,1))
            for row,(vert,angle) in enumerate(zip(tri[:,ci],weights)):incident[int(vert)].append((row,float(angle)))
        remap={};ids=[];normals=[];newi=[];uv=np.asarray(self.uv,dtype='<f4');col=np.asarray(self.col,dtype='u1')
        for row,face in enumerate(tri):
            for vert in face:
                neighbors=[(ix,w) for ix,w in incident[int(vert)] if np.dot(face_n[row],face_n[ix])>0.39]
                key=int(vert),tuple(j for j,_ in neighbors)
                if key not in remap:
                    n=unit(sum(face_n[ix]*w for ix,w in neighbors))
                    if np.dot(n,face_n[row])<.389:raise ValueError('Inverted shading normal')
                    remap[key]=len(ids);ids.append(vert);normals.append(n)
                newi.append(remap[key])
        ids=np.asarray(ids);return (p[ids],np.asarray(normals,dtype='<f4'),uv[ids],col[ids],np.asarray(newi,dtype='<u2')),minimum

def plant(k,rich):
    h=NOMINAL[k];m=Mesh();r=random.Random(615830+k*229);phase=r.uniform(0,math.tau)
    def radial(a,rise=0): return V(math.cos(a),rise,math.sin(a))
    lean=radial(phase)*h*[.22,.085,.065,.13][k]
    def point(t):return UP*t*h+lean*(t*t+.13*math.sin(3*t))
    rad=h*[.032,.035,.043,.010][k]
    trunk_s=[-.008,.025,.12,.42,.72,.87,.93]
    if k==3: trunk_s=[-.008,.16,.47,.74,.88]
    rr=[1.68,.96,.75,.58,.42,.25,.10] if k!=3 else [1.14,1.00,.89,.70,.55]
    m.wood([point(t) for t in trunk_s],[rad*v for v in rr],7 if rich else 5,r)
    if k==3:
        # Feather palm motif: recurved parent rachis with opposing, separately
        # volumetric pinnae. Not palm cards, and not a model of a named species.
        for i in range(8 if rich else 6):
            a=phase+i*2.40+r.uniform(-.2,.2);out=radial(a);across=radial(a+math.pi/2);base=point(.85+.035*(i%3))
            leng=h*r.uniform(.20,.39)
            def rach(t):return base+out*leng*t+UP*leng*(.68*math.sin(t*math.pi)-.32*t)
            m.wood([rach(t) for t in [0,.35,.7,1]],[.08,.057,.04,.012],4 if rich else 3,r)
            for j in range(5 if rich else 3):
                t=.12+j/(5 if rich else 3)*.84
                for sign in [-1,1]:
                    d=unit(out*(.48+.6*t)+across*(sign*.85)-UP*(.12+.56*t))
                    # Folded clusters rather than trying to resolve individual
                    # pinnae at 200m; actual frond lobes cut the open sky.
                    ln=leng*(.44*math.sin(t*math.pi)+.10)
                    m.leaf(rach(t+.013*(sign+1)),d,ln,ln*(.15 if rich else .21),ln*.069,ln*.26,r,False)
        return m
    n=([9,11,11][k] if rich else [7,8,8][k])
    for i in range(n):
        f=i/(n-1);ang=phase+i*2.39996+r.uniform(-.23,.23)
        out=radial(ang);tangent=radial(ang+math.pi/2)
        t0=[.34,.36,.49][k]+f*[.42,.43,.31][k]
        w=h*[.30,.33,.40][k]*(.78+.27*math.sin(f*math.pi))*(1.-.21*f)*r.uniform(.85,1.14)
        p=point(t0);mid=p+out*w*.47+UP*w*[.45,.70,.34][k]+tangent*w*.11
        tip=p+out*w+tangent*w*r.uniform(-.20,.20)+UP*w*([.66,.91,.47][k]+r.uniform(-.12,.14))
        m.wood([p,mid,tip] if rich else [p,tip],[rad*.36,rad*.22,rad*.065] if rich else [rad*.33,rad*.07],5 if rich else 4,r)
        for j,turn in enumerate(([-.83,.43,-.2] if rich else [-.63,.55])):
            freq=turn+r.uniform(-.14,.14);d=unit(out*math.cos(freq)+tangent*math.sin(freq)+UP*r.uniform(-.05,.35))
            origin=tip if j<2 else mid*.47+tip*.53
            ln=w*r.uniform(.54,.83);wd=ln*r.uniform(.29,.49);th=wd*r.uniform(.40,.67)
            # Each feather of the fan is a separate spray; gaps between
            # adjacent fans remain visible both from the river and in reflection.
            m.leaf(origin-d*ln*.41,d,ln*1.31,wd*1.20,th,ln*r.uniform(.12,.24),r,rich)
            if rich and j!=2:
                d2=unit(d+UP*.22+tangent*r.uniform(-.75,.75));m.leaf(origin+d*ln*.04- d2*ln*.10,d2,ln*.74,wd*.53,th*.69,ln*.10,r,False)
    for i in range(3 if rich else 2):
        a=phase+.25+i*2.44;d=unit(radial(a,.43));ln=h*(.135 if k<2 else .18)
        m.leaf(point(.88)-d*ln*.23,d,ln,ln*.41,ln*.205,ln*.12,r,rich)
    return m

def glb():
    blob=bytearray();views=[];access=[];meshes=[];nodes=[];report={}
    def write(a,t,ct,target,normalized=False):
        raw=a.tobytes();offset=len(blob);blob.extend(raw);blob.extend(bytes((-len(blob))%4))
        views.append(dict(buffer=0,byteOffset=offset,byteLength=len(raw),target=target))
        entry=dict(bufferView=len(views)-1,componentType=ct,count=len(a),type=t)
        if t=='VEC3':entry.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
        if normalized:entry['normalized']=True
        access.append(entry);return len(access)-1
    for k,typ in enumerate(TYPES):
        for rich,suf in [(True,'bank'),(False,'far')]:
            name=typ+'_'+suf;m=plant(k,rich);arr,minvol=m.arrays();v,n,uv,c,ix=arr
            attrs={key:write(a,t,ct,34962,norm) for key,a,t,ct,norm in (
                ('POSITION',v,'VEC3',5126,False),('NORMAL',n,'VEC3',5126,False),
                ('TEXCOORD_0',uv,'VEC2',5126,False),('COLOR_0',c,'VEC4',5121,True))}
            nodes.append(dict(name=name,mesh=len(meshes)));meshes.append(dict(name=name,primitives=[dict(attributes=attrs,indices=write(ix,'SCALAR',5123,34963),mode=4)]))
            report[name]=dict(triangles=len(ix)//3,solids=len(m.solids),min_m3=round(minvol,7),extent_xyz=np.ptp(v,axis=0).round(2).tolist())
    g=dict(asset=dict(version='2.0',generator='Igapo envelope morphology bake / 1'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=access)
    js=json.dumps(g,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
    return struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(blob))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(blob),b'BIN\0')+blob,report

def sky_centroid(data):
    # Never derive a solar direction from the many white tonemapped clouds.
    stream=io.BytesIO(data)
    while stream.readline().strip():pass
    sy,hh,sx,ww=stream.readline().split();h,w=int(hh),int(ww)
    if (sy,sx,h,w)!=(b'-Y',b'+X',1024,2048):raise ValueError('HDR dimensions')
    raw=np.empty((h//2,w,4),dtype='u1')
    for y in range(h//2):
        if stream.read(4)!=bytes([2,2,w>>8,w&255]):raise ValueError('RGBE scanline')
        for c in range(4):
            x=0
            while x<w:
                v=stream.read(1)[0];n=v-128 if v>128 else v
                if not n or x+n>w:raise ValueError('bad RLE')
                if v>128:raw[y,x:x+n,c]=stream.read(1)[0]
                else:raw[y,x:x+n,c]=np.frombuffer(stream.read(n),dtype='u1')
                x+=n
    rgb=np.ldexp(raw[:,:,:3].astype(float),raw[:,:,3:].astype('i2')-136);lum=rgb@np.asarray([.2126,.7152,.0722])
    ys,xs=np.where(lum>lum.max()*.5);weights=lum[ys,xs]
    x,y=[float(np.average(t+.5,weights=weights)) for t in (xs,ys)]
    if abs(x-1218.863186)>.008 or abs(y-239.613162)>.008:raise ValueError((x,y))
    return [x,y,90-y*180/h,x*360/w]

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--cache',type=Path,default=CACHE)
    p.add_argument('--output',type=Path,default=OUT);p.add_argument('--fetch',action='store_true');p.add_argument('--check',action='store_true')
    q=p.parse_args();q.cache.mkdir(parents=True,exist_ok=True)
    dem,cls,sky=source(q.cache,q.fetch);im,widths=field(dem,cls);geo,report=glb()
    print(json.dumps(dict(water_width_range_in_reference_cells=widths,solar_pixel_elevation_bearing=sky_centroid(sky),models=report)))
    for name,data in ((SKY,sky),('riparian_envelope.png',im),('igapo_forms.glb',geo)):
        path=q.output/name
        if q.check:
            if path.read_bytes()!=data:raise ValueError('Nonmatching rebake: '+name)
        else:
            path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
        print(name,len(data),sha(data))
if __name__=='__main__':main()
