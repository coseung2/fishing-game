"""Fuji moss cushions + isolated fallen leaves; authored shells and real photographed pigment.
MOSS: path to the Poly Haven moss_01_diff_1k.png file; LEAF: existing fallen_color.webp.
Usage: python -B bake_contact_cover.py MOSS LEAF OUT.glb. Python, numpy, Pillow.
"""
import argparse,json,math,random,struct
from pathlib import Path
from hashlib import sha256
import numpy as np
from PIL import Image
from bake_susuki import Slices,unit,UP,heading,TAU
SEEDS=(3776219,3776237,3776241)
def linear(rgb):
    x=rgb/255
    return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def moss_fields(p):
    assert sha256(p.read_bytes()).hexdigest()=='0187a95ffa21593db65c9b420b8ae0d2e02db2df47ccf65c9138126fc73b772f'
    a=np.asarray(Image.open(p).convert('RGB'),dtype=float)
    # The photographed patch has empty black between individual shoots. No
    # cutout or billboard is exported: only real shoot pixels supply pigment.
    active=(a[:,:,1]>18)&(a[:,:,1]>.98*a[:,:,0])&(a[:,:,1]>1.18*a[:,:,2])
    pal=linear(a[active]); pal=pal[np.argsort(pal@np.array([.21,.72,.07]))]
    return pal[np.linspace(.035*len(pal),.955*len(pal),512).astype(int)]
def cushion(moss,k,lod,pal):
    r=random.Random(SEEDS[k]);m=Slices();density=(1.,.50,.22)[lod]
    for c in range(5+k%2):
        a=c*2.39996+.27;dist=(.018 if c==0 else r.uniform(.072,.17))
        o=heading(a)*dist;rad=r.uniform(.050,.095);aspect=r.uniform(.61,1.18);h=r.uniform(.032,.070)
        phase=r.random()*TAU; detail=random.Random(SEEDS[k]+c*53)
        def rise(t,an):
            return h*max(0.,1.-t*t)**.66*(.92+.14*math.sin(3*an+phase)*t+.09*math.cos(7*an-phase)*t)
        def off(t,an):
            wob=1.+.15*math.cos(3*an+phase)+.08*math.sin(7*an-phase)
            return np.array([math.cos(an)*rad*t*wob,0,math.sin(an)*rad*t*aspect*wob])
        n=(14,11,8)[lod];base=len(m.p)
        # Irregular dark cushion core, only glimpsed between leafy shoots.
        rings=[(-.008,.79),(.003,1.),(None,.81),(None,.43)]
        for y,t in rings:
            for i in range(n):
                an=i*TAU/n;p=o+off(t,an);p[1]=(rise(t,an) if y is None else y)
                m.p.append(p);m.uv.append((i/n,t));m.col.append((*pal[detail.randrange(30,100)]*.78,.11))
        for j in range(3):
            for i in range(n):
                a0=base+j*n+i;b=base+j*n+(i+1)%n;m.tris.extend(((a0,a0+n,b+n),(a0,b+n,b)))
        for j,yy in [(0,-.009),(3,h*.96)]:
            center=len(m.p);m.p.append(o+UP*yy);m.uv.append((.5,.5));m.col.append((*pal[73]*.79,.12))
            for i in range(n):
                a0=base+j*n+i;b=base+j*n+(i+1)%n;m.tris.append((a0,b,center) if j==0 else (b,a0,center))
        # Same anchors in every LOD. Leaves on the many diverging shoots
        # break both the crown silhouette and its interstitial self-shadow.
        for shoot in range(32):
            g=random.Random(SEEDS[k]*17+c*439+shoot*113); an=shoot*2.39996+g.uniform(-.19,.19);t=math.sqrt((shoot+.5)/32)*g.uniform(.96,1.09)
            start=o+off(t,an);start[1]=max(.001,rise(min(.999,t),an)-.002)
            hh=g.uniform(.019,.046); lean=heading(an+g.uniform(-.74,.74)); tip=start+lean*hh*(.18+.51*t)+UP*hh
            if (shoot*13)%32>=max(7,round(32*density)):continue
            basec=pal[g.randrange(40,200)]; topc=pal[g.randrange(230,482)]
            side=heading(an+math.pi/2)
            m.sweep([start,tip],[.0018,.0007],[.0015,.0006],side,3,basec,topc,.32)
            for leaf in range((8,5,3)[lod]):
                phase2=leaf*2.3999+an+g.uniform(-.26,.26);ratio=.20+.71*((leaf+.4)/(8,5,3)[lod])
                foot=start+(tip-start)*ratio
                area=g.uniform(.006,.014)*(1.0+.18*lod)
                axis=heading(phase2)*area+UP*area*g.uniform(.13,.59)
                m.grain(foot,foot+axis,g.uniform(.0017,.0031),heading(phase2+math.pi/2),basec,topc*g.uniform(.90,1.11))
        if c%2==0:
            # A few ochre capsules rise above the mat, not clusters of balls.
            b=o+UP*h;v=b+UP*r.uniform(.037,.066)+heading(phase)*.020
            m.sweep([b,(b+v)*.5,v],[.0010,.0009,.0007],[.0009,.0008,.0006],heading(phase+1.57),3,np.array([.075,.045,.016]),np.array([.19,.093,.024]),.70)
            m.grain(v,v+heading(phase)*.008+UP*.003,.0023,heading(phase+1.57),np.array([.115,.060,.019]),np.array([.20,.157,.052]))
    return m

def single(src,k,lod):
    m=Slices()
    # Kaede, less angular broadleaf, and weathered brown oak (6×3 scan atlas).
    col,row=[(0,0),(1,0),(3,0),(5,0),(2,1),(4,2)][k]
    tile=np.asarray(src.crop((col*256,row*256,(col+1)*256,(row+1)*256)),dtype=float)
    mask=tile[:,:,3]/255.-.50;N=(28,15)[lod];sz=[.124,.097,.105,.089,.093,.067][k];h=.009+.0018*(k%3);r=random.Random(7893+k)
    ids={};points=[];uvs=[];faces=[];colors=[]
    def add(x,y):
        id_=(round(x,7),round(y,7))
        if id_ not in ids:
            ids[id_]=len(points);xx=(x-.5)*sz;zz=(y-.54)*sz;roll=h*(abs((x-.5)*2)**1.75)*(.65+math.sin(y*5.+k*.74)*.42)+h*.72*max(0.,.48-y)**2*4
            points.append(np.array([xx,.0015+roll+.0023*(math.cos(y*5.4+k)+.4)*abs(x-.49),zz]))
            uvs.append(((col+x)/6.,(row+y)/3.));colors.append((.78+.18*max(0,1-abs(x-.49)*2),.32,.15+(k+1)*.11,1.))
        return ids[id_]
    def value(pt):
        x,y=pt
        return mask[min(255,round(y*255)),min(255,round(x*255))]
    def cut(tri):
        poly=[]
        for j,B in enumerate(tri):
            A=tri[j-1];da,db=value(A),value(B)
            if (da>0)!=(db>0):
                t=da/(da-db);poly.append((A[0]+(B[0]-A[0])*t,A[1]+(B[1]-A[1])*t))
            if db>0:poly.append(B)
        if len(poly)>2:
            a=[add(*v) for v in poly]
            for j in range(1,len(a)-1): faces.append((a[0],a[j],a[j+1]))
    for j in range(N):
        for i in range(N):
            a=(i/N,j/N);b=((i+1)/N,j/N);c=((i+1)/N,(j+1)/N);d=(i/N,(j+1)/N)
            cut([a,c,b]);cut([a,d,c])
    from collections import Counter
    ed=Counter((i,j) for t in faces for i,j in zip(t,(t[1],t[2],t[0])))
    size=len(points);m.p.extend(points+[v-UP*.0007 for v in points]);m.uv.extend(uvs+uvs);m.col.extend(colors+colors);m.tris.extend(faces);m.tris.extend((c+size,b+size,a+size) for a,b,c in faces)
    for a,b in ed:
        if (b,a) not in ed:m.tris.extend(((b,a,a+size),(b,a+size,b+size)))
    return m

def write(p,moss,leaves):
    pal=moss_fields(moss);leaf=Image.open(leaves).convert("RGBA"); assert leaf.size==(1536,768)
    blob=bytearray();acc=[];views=[];meshes=[];nodes=[]
    def add(a,typ,kind,target,bounds=False):
        while len(blob)%4:blob.append(0)
        v=dict(bufferView=len(views),componentType=kind,count=len(a),type=typ)
        if bounds:v.update(min=a.min(0).tolist(),max=a.max(0).tolist())
        if kind==5121:v['normalized']=True
        views.append(dict(buffer=0,byteOffset=len(blob),byteLength=a.nbytes,target=target));blob.extend(a.tobytes());acc.append(v);return len(acc)-1
    for id_,variants,levels in [('moss',3,3),('single',6,2)]:
        for k in range(variants):
            for l in range(levels):
                obj=cushion(None,k,l,pal) if id_=='moss' else single(leaf,k,l)
                pos,n,col,uv,f=obj.arrays()
                attr={key:add(a,t,c,34962,key=='POSITION') for key,a,t,c in [('POSITION',pos,'VEC3',5126),('NORMAL',n,'VEC3',5126),('COLOR_0',col,'VEC4',5121),('TEXCOORD_0',uv,'VEC2',5126)]}
                name=f'{id_}_{k}_l{l}';nodes.append(dict(name=name,mesh=len(meshes)));meshes.append(dict(name=name,primitives=[dict(attributes=attr,indices=add(f,'SCALAR',5123,34963),mode=4)]));print(name,len(f)//3,pos.min(0),pos.max(0))
    j=dict(asset=dict(version='2.0',generator='Fuji contact ground'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,buffers=[dict(byteLength=len(blob))],bufferViews=views,accessors=acc)
    data=bytearray(json.dumps(j,separators=(',',':')).encode())
    while len(data)%4:data.append(32)
    while len(blob)%4:blob.append(0)
    p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(data)+len(blob))+struct.pack('<I4s',len(data),b'JSON')+data+struct.pack('<I4s',len(blob),b'BIN\x00')+blob)
    print(p.name,p.stat().st_size,sha256(p.read_bytes()).hexdigest())
if __name__=='__main__':
    ap=argparse.ArgumentParser();ap.add_argument('moss',type=Path);ap.add_argument('leaves',type=Path);ap.add_argument('output',type=Path);a=ap.parse_args();write(a.output,a.moss,a.leaves)
