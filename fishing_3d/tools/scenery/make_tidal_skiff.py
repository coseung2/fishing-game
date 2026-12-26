#!/usr/bin/env python3
"""Generate an original West Sea working skiff, y up, bow toward -z, metres.
Run from any directory: python make_tidal_skiff.py [--project ...] [--out ...]
No Blender, network, game randomness, purchased source models or copied photographs.
Dependencies: Python 3.11+, NumPy + Pillow. Geometry, atlas and binary are deterministic.
"""
import argparse, hashlib, io, json, math, struct
from pathlib import Path
import numpy as np
from PIL import Image
P=Path(__file__).resolve()
project=P.parents[2]
pa=argparse.ArgumentParser();pa.add_argument('--project',type=Path,default=project);pa.add_argument('--out',type=Path);pa.add_argument('--report',type=Path)
args=pa.parse_args();project=args.project
out=args.out or project/'assets/photoreal/nature/tidal_wooden_skiff.glb'
V=lambda x:np.asarray(x,dtype=float)
def unit(x):
    n=np.linalg.norm(x);return x/max(n,1e-12)
def ease(t):return np.clip(t,0,1)**2*(3-2*np.clip(t,0,1))
def wid(t):
    # Shape-preserving cubic interpolation avoids a chine corner at each station.
    x=np.array([0,.13,.31,.47,.61,.76,.91,1]); y=np.array([.361,.54,.660,.680,.673,.610,.395,.168])
    d=np.diff(y)/np.diff(x); m=np.zeros_like(x);m[[0,-1]]=d[[0,-1]]
    for k in range(1,len(x)-1):
        if d[k-1]*d[k]>0:
            w1=2*(x[k+1]-x[k])+(x[k]-x[k-1]);w2=(x[k+1]-x[k])+2*(x[k]-x[k-1]);m[k]=(w1+w2)/(w1/d[k-1]+w2/d[k])
    i=np.clip(np.searchsorted(x,t,side='right')-1,0,6);h=x[i+1]-x[i];s=(t-x[i])/h
    return (2*s**3-3*s*s+1)*y[i]+(s**3-2*s*s+s)*h*m[i]+(-2*s**3+3*s*s)*y[i+1]+(s**3-s*s)*h*m[i+1]
def base(t):return .027+.050*(2*t-1)**2+.072*t**8
def sheer(t):return .435+.038*(2*t-1)**2+.064*t**5
def shell(t,v,side,dx=0):
    bw=wid(t); bilge=.575+.425*np.clip(v,0,1)**.79
    z=(2.272-.143*(1-v)**1.36)*(1-t) + (-2.271+.243*(1-v)**1.36)*t
    return np.array([side*(bw*bilge+dx),base(t)+(sheer(t)-base(t))*v,z])
def ring_rect(a,b,bevel=.17):
    k=min(a,b)*2*bevel
    return [(-a+k,-b),(a-k,-b),(a,-b+k),(a,b-k),(a-k,b),(-a+k,b),(-a,b-k),(-a,-b+k)]
# The atlas is 32 independent padded bands. 0..9 are the port/starboard outer laps.
H=2048;W=1536;rows_count=32
def surfuv(row,u,v,uspan=(0,1)):
    u=uspan[0]+(uspan[1]-uspan[0])*u
    return [(.004+u*.992),(row+.075+.85*np.clip(v,0,1))/rows_count]
class Boat:
    def __init__(self):self.verts=[];self.norms=[];self.uv=[];self.ix=[];self.part=[];self._cur=None
    def poly(self,p,n,uv):
        L=len(p)
        if L<3:return
        i=len(self.verts);self.verts.extend(p);self.norms.extend(n);self.uv.extend(uv)
        for k in range(1,L-1):self.ix.extend([i,i+k,i+k+1])
    def sweep(self,name,rings,faces,us=None,uspan=(0,1)):
        """Closed sweep; flat across the lip bevel, smooth along the grain. CCW outward."""
        R=np.array(rings); nn,k,_=R.shape; centers=R.mean(axis=1); U=np.asarray(us if us is not None else np.linspace(0,1,nn))
        before=len(self.ix)//3
        for j in range(k):
            h=(j+1)%k
            mid=(R[:,j]+R[:,h])*.5; edge=R[:,h]-R[:,j]; tang=np.gradient(mid,axis=0); N=np.cross(tang,edge)
            sign=1 if np.sum(N*(mid-centers))>0 else -1;N*=sign
            N/=np.maximum(np.linalg.norm(N,axis=1)[:,None],1e-12)
            row,v0,v1=faces[j] if isinstance(faces,list) else (faces,.04,.96)
            start=len(self.verts)
            for i in range(nn):
                self.verts.extend([R[i,j],R[i,h]]);self.norms.extend([N[i],N[i]])
                self.uv.extend([surfuv(row,U[i],v0,uspan),surfuv(row,U[i],v1,uspan)])
            for i in range(nn-1):
                a=start+i*2;b=a+2; c=b+1;d=a+1
                self.ix.extend([a,b,c,a,c,d] if sign==1 else [a,c,b,a,d,c])
        for i,d in [(0,-1),(nn-1,1)]:
            p=R[i].copy();N=unit(centers[max(1,i)]-centers[max(1,i)-1])*d
            if np.dot(np.sum(np.cross(p-centers[i],np.roll(p,-1,axis=0)-centers[i]),axis=0),N)<0:p=p[::-1]
            # Centre fan also works on collinear transitions between bevel and broad face.
            c=centers[i]; row=23
            for j in range(k):
                self.poly([c,p[j],p[(j+1)%k]], [N]*3,[surfuv(row,.5,.5),surfuv(row,.5+.36*math.cos(2*math.pi*j/k),.5+.36*math.sin(2*math.pi*j/k)),surfuv(row,.5+.36*math.cos(2*math.pi*(j+1)/k),.5+.36*math.sin(2*math.pi*(j+1)/k))])
        self.part.append({'name':name,'tris':len(self.ix)//3-before,'rings':nn,'section':k,'z_span':round(float(np.ptp(R[:,:,2])),4)})
    def timber(self,name,pts,width,height,row,up=(0,1,0),bevel=.17,span=(0,1),sides=8):
        P=np.array(pts);tt=np.gradient(P,axis=0); rings=[]
        sec=ring_rect(width*.5,height*.5,bevel) if sides==8 else [(math.cos(a)*width*.5,math.sin(a)*height*.5) for a in np.arange(sides)*math.tau/sides]
        for p,t in zip(P,tt):
            t=unit(t);Y=V(up); b=unit(np.cross(t,Y if abs(np.dot(t,Y))<.95 else V([1,0,0])));y=unit(np.cross(b,t))
            rings.append([p+b*xx+y*yy for xx,yy in sec])
        self.sweep(name,rings,row,uspan=span)
def generate(L):
    a=Boat(); n=[27,17,9][L];q=[39,22,11][L]
    for side in [-1,1]:
        for j in range(5):
            lo=j*.199;hi=(j+1)*.199; # 12–16 mm overlap including the buried feather edge.
            v0=max(0,lo-.040);v1=hi
            prof=[(v0+.006,-.019),(v0,-.012),(v0+.010,.015),(v0+.026,.018),(v1-.014,.0015),(v1,-.003),(v1-.002,-.018),(v1-.018,-.022)]
            irow=(5 if side>0 else 0)+j
            face=[(19,.18,.36),(20,.2,.55),(irow,0,.09),(irow,.09,1),(irow,1,.98),(21,.80,.4),(10+j,.97,.88),(10+j,.88,0)]
            t=np.linspace(0,1,n);R=[[shell(u,v,side,dx) for v,dx in prof] for u in t]
            a.sweep(f'continuous_{"port" if side<0 else "starboard"}_lap_{j+1}',R,face,t)
        # Worn gunwale: wood lost to the oar at specific stretches, not all around the rail.
        centers=[.21,.395,.424,.686,.840] if side>0 else [.29,.510,.545,.730]
        t=np.unique(np.round(np.r_[np.linspace(0,1,q),[k+d for k in centers for d in ([-.012,0,.012] if L==0 else [])]],6))
        rings=[]
        for u in t:
            loss=sum(np.exp(-((u-k)/.009)**2) for k in centers)*(.007 if L<2 else .004)
            sec=[(-.026,-.012),(.023,-.014),(.037,-.006),(.039-loss,.008),(.030-loss,.022-loss),(-.008,.025),(-.026,.017)]
            p=shell(u,.987,side)
            rings.append([p+V([side*x,y,0]) for x,y in sec])
        a.sweep(f'worn_gunwale_{side}',rings,[(20,.2,.45),(18,.2,.8),(18,.2,.8),(17,.44,.8),(17,.08,.94),(18,.16,.8),(20,.4,.7)],t)
        if L<2:
            pts=[shell(u,.71,side,.008) for u in np.linspace(.045,.96,[24,15][L])]
            a.timber('thin_fender_strake_'+str(side),pts,.033,.024,18,span=(.04,.92))
        for v in ([.64] if L<2 else []):
            a.timber('bench_riser_'+str(side),[shell(u,v,side,-.037) for u in np.linspace(.19,.81,[16,10][L])],.048,.046,20)
    # Bottom is five real, tapered fore-and-aft timbers; no open seam behind the lap.
    K=5 if L<2 else 3
    for k in range(K):
        t=np.linspace(0,1,[19,13,8][L]);r=[]
        for u in t:
            half=shell(u,0,1)[0]-.008;rise=base(u);z=shell(u,0,1)[2]
            left=-half+2*half*k/K;right=-half+2*half*(k+1)/K+.001
            p=.5*(right-left);mid=.5*(left+right)
            r.append([V([mid+xx,rise-.010+yy+.021*(abs(mid+xx)/(half+.001))**1.8,z]) for xx,yy in ring_rect(p,.020,.10)])
        a.sweep('bottom_timber_'+str(k),r,15+k%2,t,uspan=(.01,.97))
    # Each end is a short raked board surface; it is NOT a set of stations through the long shell.
    for end,fac in [(0,-1),(1,1)]:
        for j in range(3):
            r=[];s=np.linspace(-1,1,[7,5,3][L]);va=j/3;vb=(j+1)/3
            for f in s:
                qr=[]
                for v,dz in [(va+.014,-.016),(va,.003),(va+.012,.016),(vb-.012,.016),(vb,.005),(vb-.013,-.016)]:
                    p=shell(float(end),v,1);p[0]*=f*.997;p[2]-=fac*dz
                    qr.append(p)
                r.append(qr)
            a.sweep('raked_transom_%s_%s'%(end,j),r,22 if j==2 else 23,uspan=(.16,.83))
        p=shell(float(end),.982,1);hh=p[0]
        a.timber('end_cap_'+str(end),[V([xx,p[1]+.002,p[2]]) for xx in np.linspace(-hh-.01,hh+.01,5)],.041,.039,17,span=(.22,.57))
    # Floors and futtocks are a single U-shaped solid frame each, inside the lap.
    for k,u in enumerate(np.linspace(.085,.90,[9,7,4][L])):
        U=np.array([.937,.69,.41,.19,.065]) if L==0 else np.array([.90,.52,.18,.065])
        pts=[shell(u,v,-1,-.036)+V([0,.004,0]) for v in U]
        foot=shell(u,.055,1,-.041);pts.extend([V([foot[0]*f,base(u)+.032+.011*f*f,foot[2]]) for f in [-.79,-.32,.32,.79]])
        pts.extend([shell(u,v,1,-.036)+V([0,.004,0]) for v in U[::-1]])
        a.timber('bent_inside_frame_'+str(k),pts,.047,.043,19+k%3,up=(0,0,1),span=(.14,.87))
    # Three slender bottom boards over the centre frames; bilges/open rib bays stay visible.
    for k in range(3 if L<2 else 2):
        f=(-.16+k*.16) if L<2 else (-.095+k*.19)
        pts=[V([f*(.88+.12*math.sin(math.pi*u)),base(u)+.061+.001*(abs(f)/.16),shell(u,.05,1)[2]]) for u in np.linspace(.18,.80,[15,9,6][L])]
        a.timber('removable_footboard_'+str(k),pts,.134 if L<2 else .17,.027,24+k%3,span=(.07,.87))
    # Two utility thwarts: two parallel lengths partly abraded in the middle.
    for j,u in enumerate([.34,.69]):
        for s in [-1,1]:
            v=.674; h=shell(u,v,1)[1]; hh=shell(u,v,1,-.025)[0]; z=shell(u,v,1)[2]+s*.051
            pts=[V([f*hh,h+.018-.003*f*f,z+.002*math.sin(f*2.6+j)]) for f in np.linspace(-1,1,5)]
            a.timber('thwart_%d_half_%d'%(j,s),pts,.102,.039,24+j,span=(.10+.053*j,.77+.042*j))
    # Paired rounded thole pins in a true mortised-looking saddle; enough opening to accept a pole.
    for side in [-1,1]:
        u=.414;p=shell(u,.981,side,-.004);p[1]+=.016
        pts=[p+V([0,-.004*abs(x),x*.116]) for x in [-1,0,1]]
        a.timber('thole_saddle_'+str(side),pts,.070,.043,17,span=(.33,.60))
        for k,off in enumerate([-.060,.061]):
            ctr=p+V([0,.011,off]); ring=[]
            for y,rad,skew in [(-.022,.014,0),(.008,.019,0),(.034,.016,.001),(.067,.014,.003),(.073,.011,.003)]:
                ring.append([ctr+V([math.cos(ph)*rad+skew*side,y,math.sin(ph)*rad+(-skew if k==0 else skew)]) for ph in np.arange([8,6,5][L])*math.tau/[8,6,5][L]])
            a.sweep('hardwood_thole_%d_%d'%(side,k),ring,27)
    # Rounded longitudinal keel and knee blocks between end panels and sole.
    a.timber('grounded_flat_keel',[V([0,base(u)-.030,shell(u,0,1)[2]]) for u in np.linspace(.02,.97,[19,12,7][L])],.086,.035,16)
    if L<2:
        for end,uu in [(0,.06),(1,.94)]:
            pt=shell(end,.5,1); pb=shell(uu,.13,1)
            a.timber('end_knee_'+str(end),[[0,pt[1],pt[2]],[0,(pt[1]+pb[1])*.47,(pt[2]+pb[2])*.5],[0,pb[1],pb[2]]],.072,.062,20,span=(.2,.6))
    return a


# Bake a scan-based PBR atlas. Rough Wood is the uninterrupted lengthwise fibre source;
# no arbitrary image of a collection of boards gets projected across multiple strakes.
def noise(X,Y,fx,fy,seed):
    a=X*fx;b=Y*fy;i=np.floor(a);j=np.floor(b);u=ease(a-i);v=ease(b-j)
    def h(x,y):
        f=np.sin(x*127.1+y*311.7+seed*23.61)*43758.5453
        return f-np.floor(f)
    return (h(i,j)*(1-u)+h(i+1,j)*u)*(1-v)+(h(i,j+1)*(1-u)+h(i+1,j+1)*u)*v
def atlas():
    src=project/'assets/photoreal'
    def read(stem):return np.asarray(Image.open(src/(stem+'.webp')).convert('RGB'),dtype='uint8')
    diff=read('rough_wood_diff');nor=read('rough_wood_nor');arm=read('rough_wood_arm')
    peel=read('wood_peeling_paint_weathered_diff')
    outa=np.zeros((H,W,3),'uint8');outn=np.zeros_like(outa);outo=np.zeros_like(outa)
    band=H//rows_count
    Y,X=np.mgrid[:band,:W]
    U=np.clip((X/W-.004)/.992,0,1); Vv=np.clip((Y/band-.075)/.85,0,1)
    for row in range(rows_count):
        r=row+31;ox=(r*.381966)%1;oy=(r*.613006)%1
        sx=((ox-.070*Vv+.0019*np.sin(U*18+row))%1*(diff.shape[1]-1)).astype(int)
        sy=((oy+U*(2.24 if row<19 else 1.16))%1*(diff.shape[0]-1)).astype(int)
        wood=diff[sy,sx].astype(float);nn=nor[sy,sx].astype(float)/127.5-1;aa=arm[sy,sx].astype(float)/255
        pp=peel[((oy+Vv*.19)%1*peel.shape[0]).astype(int),((ox+U*1.38)%1*peel.shape[1]).astype(int)].astype(float)
        lum=wood@V([.27,.59,.14]); pl=pp@V([.32,.50,.18])
        wide=noise(U,Vv,7,1.7,r);mot=noise(U,Vv,31,5.6,r+1);spl=noise(U,Vv,108,11,r+7)
        ns=.44*wide+.34*mot+.22*spl
        desat=wood*.34+lum[...,None]*.66
        al=desat*V([.83,.81,.76])+V([28.,28.,25.])
        wet=np.zeros_like(lum);salt=np.zeros_like(lum);chip=np.zeros_like(lum);pa=np.zeros_like(lum)
        if row<10:
            j=row%5;side=row//5
            # Compute wet tide height in boat space; it fades fore and aft and is NOT
            # painted onto interior boards, benches or the top rim. A second broken salt edge.
            vv=np.maximum(0,j*.199-.040)+Vv*((j+1)*.199-np.maximum(0,j*.199-.040))
            yy=base(U)+(sheer(U)-base(U))*vv
            tide=.192+.014*np.sin(U*11+1.7*side)+.008*np.sin(U*31+side)+.013*(mot-.5)
            wet=ease((tide-yy+.022)/.051)*(.58+.29*wide)
            salt=np.exp(-((yy-tide-.008)/.009)**2)*ease((.71-ns)/.34)*(.68+.32*mot)
            retain=(.32,.40,.49,.61,.65)[j]
            # Former planking was a muted mineral blue-grey. Long torn islands remain;
            # sparse orange-brown grain shows through rather than a brand or a solid stripe.
            m=.50*ns+.18*np.clip((pl-32)/105,0,1)+.32*np.clip((lum-40)/105,0,1)
            pa=ease((retain-m)/.14)*(.63 if j>1 else .28)
            paint=V([91.,109.,105.])[None,None,:]*((.90+.18*ns+.055*(pl/110-1))[...,None])
            al=al*(1-pa[...,None])+paint*pa[...,None]
            al=al*(1-.37*wet[...,None])+V([0.,2.1,.1])*wet[...,None]+salt[...,None]*V([10.,10.,7.])
            al+=((row%5)*1.3-2.2)+4.4*(ns[...,None]-.5)
        else:
            bias={15:-13,16:-19,17:7,18:1,19:-15,20:-9,21:-1,22:-8,23:-8,24:8,25:6,26:3,27:-14}.get(row,0)
            al+=bias+5.5*(ns[...,None]-.5)
            if row in (17,24,25,26):
                # Burnished pale top where hands or feet polish the fibre, not clean white timber.
                wear=ease((.83-ns)/.51)*np.exp(-((Vv-.51)/.42)**2)
                al=al*(1-.14*wear[...,None])+V([148.,137.,114.])*.14*wear[...,None]
        # Baked glTF standard PBR (no opacity/emission), corrected tangent basis for
        # 90-degree grain rotation. Roughness, relief and AO vary independently of colour.
        nm=np.stack((nn[:,:,1]*.78,-nn[:,:,0]*.78,np.maximum(.1,nn[:,:,2])),axis=2)
        nm[:,:,:2]*=(1-.26*pa-.16*wet)[...,None];nm/=np.linalg.norm(nm,axis=2)[...,None]
        rr=np.clip(.46+.49*aa[:,:,1]-.21*wet-.045*pa+.025*(mot-.5),.38,.98)
        ao=np.clip(.48+.50*aa[:,:,0]-.065*wet,.36,1)
        loc=slice(row*band,(row+1)*band)
        outa[loc]=np.clip(al,0,255).astype('uint8');outn[loc]=np.rint((nm*.5+.5)*255).astype('uint8')
        outo[loc]=np.stack((ao*255,rr*255,np.zeros_like(rr)),axis=2).astype('uint8')
    images=[]
    for img,quality in [(outa,92),(outn,91),(outo,90)]:
        f=io.BytesIO();Image.fromarray(img).save(f,format='JPEG',quality=quality,subsampling=0,optimize=False);images.append(f.getvalue())
    return images
def pack(levels,pics):
    data=bytearray();views=[];acs=[];meshes=[];nodes=[{'name':'TidalWoodenSkiff','children':[1,2,3]}];report=[]
    def view(b,target=None):
        data.extend(b'\0'*((-len(data))%4));at=len(data);data.extend(b);v={'buffer':0,'byteOffset':at,'byteLength':len(b)}
        if target:v['target']=target
        views.append(v);return len(views)-1
    def arr(x,c,k,target,mn=False):
        x=np.array(x,dtype={5126:'<f4',5123:'<u2'}[c]); vi=view(x.tobytes(),target)
        d={'bufferView':vi,'componentType':c,'count':len(x),'type':k}
        if mn:d.update(min=x.min(axis=0).tolist(),max=x.max(axis=0).tolist())
        acs.append(d);return len(acs)-1
    for i,mod in enumerate(levels):
        verts=np.array(mod.verts);ix=np.array(mod.ix);lo=verts.min(0);hi=verts.max(0)
        scale=V([1.45,.56,4.6])/(hi-lo)
        verts=(verts-(lo+hi)*.5)*scale+V([0,.280,0])
        normals=np.array(mod.norms)/scale;normals/=np.linalg.norm(normals,axis=1)[:,None]
        assert len(verts)<65535 and len(ix)%3==0
        assert len(ix)//3<=(15000 if i==0 else (10500 if i==1 else 6500))
        # Frontface and closed volume checks per individual timber, welding the
        # duplicated chart vertices by position (glTF seams are intentional).
        pos=verts[ix.reshape(-1,3)];cr=np.cross(pos[:,1]-pos[:,0],pos[:,2]-pos[:,0])
        areas=np.linalg.norm(cr,axis=1)*.5;assert areas.min()>1e-12,(areas.min(),i,np.where(areas<1e-12)[0])
        part_report=[];st=0
        for part in mod.part:
            et=st+part['tris'];p=pos[st:et];c=cr[st:et]
            vol=float(np.sum((p[:,0]-p.mean(axis=(0,1)))*np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]))/6)
            tri=np.rint(p*1e7).astype(np.int64).reshape(-1,3)
            unique,ids=np.unique(tri,return_inverse=True,axis=0);ids=ids.reshape(-1,3)
            ends=np.vstack([ids[:,[0,1]],ids[:,[1,2]],ids[:,[2,0]]])
            undirected,counts=np.unique(np.sort(ends,axis=1),return_counts=True,axis=0)
            # Every ring and both end caps are closed. Negative size and backwards faces fail.
            orientation= np.bincount(np.unique(np.sort(ends,axis=1),axis=0,return_inverse=True)[1].reshape(-1),weights=np.where(ends[:,0]<ends[:,1],1,-1))
            assert np.all(counts==2) and np.all(orientation==0) and vol>0,(part['name'],i,vol,np.unique(counts).tolist(),float(abs(orientation).max()))
            part_report.append({**part,'volume_litres':round(vol*1000,6)})
            st=et
        va=arr(verts,5126,'VEC3',34962,True);na=arr(normals,5126,'VEC3',34962);uv=arr(mod.uv,5126,'VEC2',34962);ind=arr(ix,5123,'SCALAR',34963)
        meshes.append({'name':f'SkiffTier{i}','primitives':[{'attributes':{'POSITION':va,'NORMAL':na,'TEXCOORD_0':uv},'indices':ind,'material':0}]})
        nodes.append({'name':f'BoatLOD{i}','mesh':i})
        report.append(dict(lod=i,triangles=len(ix)//3,vertices=len(verts),solids=len(part_report),dimensions_x_y_z=[1.45,.56,4.6],zero_area_faces=0,open_edges=0,winding_conflicts=0,parts=part_report))
    images=[{'name':n,'mimeType':'image/jpeg','bufferView':view(p)} for n,p in zip(['weathered_timber_sRGB','fibre_normal','timber_AO_rough_metal'],pics)]
    mats=[{'name':'Weathered tidal workboat','doubleSided':False,'alphaMode':'OPAQUE','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':2},'metallicFactor':1,'roughnessFactor':1},'occlusionTexture':{'index':2,'strength':.88},'normalTexture':{'index':1,'scale':.86}}]
    info={'asset':{'version':'2.0','generator':'make_tidal_skiff.py; dimensioned original'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':nodes,'meshes':meshes,'materials':mats,'textures':[{'sampler':0,'source':i} for i in range(3)],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],'images':images,'buffers':[{'byteLength':len(data)}],'bufferViews':views,'accessors':acs}
    one=json.dumps(info,separators=(',',':')).encode();one+=b' '*((-len(one))%4);two=bytes(data)+b'\0'*((-len(data))%4)
    glb=b'glTF'+struct.pack('<II',2,12+8+len(one)+8+len(two))+struct.pack('<I4s',len(one),b'JSON')+one+struct.pack('<I4s',len(two),b'BIN\x00')+two
    return glb,report
def main():
    levels=[generate(i) for i in range(3)]
    print('mesh triangles',*[len(s.ix)//3 for s in levels],flush=True)
    glb,m=pack(levels,atlas());out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(glb)
    result={'asset':out.name,'bytes':len(glb),'sha256':hashlib.sha256(glb).hexdigest(),'scan_inputs':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in [project/'assets/photoreal'/n for n in ['rough_wood_diff.webp','rough_wood_nor.webp','rough_wood_arm.webp','wood_peeling_paint_weathered_diff.webp']]},'atlas_px':[W,H],'lods':m}
    if args.report:args.report.write_text(json.dumps(result,indent=1))
    print('asset',len(glb),'bytes',result['sha256'])
if __name__=='__main__':main()
