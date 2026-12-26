#!/usr/bin/env python3
"""Deterministic original quay iron; all lengths metres, glTF Y-up, +Z waterward.
Run: python make_quay_iron.py --out <directory>. Dependencies numpy + Pillow."""
import argparse, hashlib, io, json, math, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
TAU=2*math.pi
def v(*a): return np.array(a,dtype=float)
def norm(a):
    a=np.asarray(a,dtype=float);return a/(np.linalg.norm(a,axis=-1,keepdims=True)+1e-30)
def ss(a,b,x):
    t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def gauss(s,m,k): return np.exp(-((s-m)/k)**2)
def join(parts):
    out=[]
    for p in parts:
        for q in np.asarray(p):
            if not out or np.linalg.norm(q-out[-1])>1e-7:out.append(q)
    return np.array(out)
def line(a,b,n=1):return np.linspace(a,b,n+1)
def arc(ax,ay,az,rx,ry,rz,t0,t1,n,mode='xy'):
    t=np.linspace(t0,t1,n+1)
    if mode=='xy':return np.stack([ax+rx*np.cos(t),ay+ry*np.sin(t),az+rz*np.cos(t)],axis=-1)
    return np.stack([np.zeros_like(t)+ax,ay+ry*np.sin(t),az+rz*np.cos(t)],axis=-1)
def path_lengths(p):
    d=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))];return d/d[-1]
def blend(a,b,t):return a+(b-a)*np.asarray(t)[...,None]
def pnoise(u,v,n,m,seed):
    # Periodic in both axes, so the forged and welded loops have no radial seam.
    g=np.random.default_rng(7566421+seed).random((m,n),dtype=np.float32); x=u*n;y=v*m
    i=np.floor(x).astype(int);j=np.floor(y).astype(int);a=x-i;b=y-j;a=a*a*(3.-2.*a);b=b*b*(3.-2.*b)
    return (g[j%m,i%n]*(1-a)+g[j%m,(i+1)%n]*a)*(1-b)+(g[(j+1)%m,i%n]*(1-a)+g[(j+1)%m,(i+1)%n]*a)*b
def patina(kind,index,u,w,asset):
    seed={'oval_eye':0,'pin_d':509,'quay_ladder':1091}[asset]+(index+19)*11+{'bow':13,'rail':51,'rung':73,'mount':59,'plate':41,'bolt':5,'weld':23}[kind]
    size={'bow':(18,3),'rail':(45,2),'rung':(12,2),'mount':(5,2),'plate':(6,4),'bolt':(4,3),'weld':(8,3)}[kind]
    def nf(k,i):return pnoise(u,w,max(2,int(size[0]*k)),max(2,int(size[1]*k)),seed+i)
    broad=nf(.45,0); med=nf(1.2,1); fine=nf(3.4,2); flake=nf(9.8,3); grit=nf(27.,4);adj=.49*broad+.26*med+.15*fine+.07*flake+.03*grit
    edge=1-np.minimum(np.sin(np.pi*u),np.sin(np.pi*w)); fringe=ss(.45,.95,edge)
    front=(1+np.cos(TAU*w))*.5; inside=(1+np.sin(TAU*w))*.5
    if kind=='bow':
        # Rope contact polishes 2 sectors of the actual inner lip, not every high edge.
        d1=np.minimum(u,1-u)
        zone=(gauss(u,.52 if asset=='oval_eye' else .69,.125)+.65*gauss(d1,0.,.075))
        polish=np.clip(zone*ss(.33,.98,inside+.13*(fine-.5))*(.68+.32*med),0,1)
        bias=.035+.035*(1-front);paint=.0;wet=.04;steel=v(72,74,73);o1=v(84,51,38);o2=v(151,83,46)
    elif kind=='rail':
        # U follows the continuous rail from immersed toe via the handgrip to the deck foot.
        top=ss(.51,.65,u)*(1-ss(.79,.98,u));low=1-ss(.05,.215,u)
        welds=gauss(u,.115,.045)+gauss(u,.35,.035)
        polish=np.clip(top*(.38+.62*front)*(.58+.42*med),0,.91)
        wet=.62*low; bias=.006+.08*low+.059*welds
        paint=ss(.47,.55,u)*(1-ss(.91,.99,u))*(1-.55*polish)
        steel=v(99,111,110);o1=v(87,53,38);o2=v(151,84,48)
    elif kind=='rung':
        left=.055+.085*(1+math.sin(index*1.71))
        right=.06+.080*(1+math.cos(index*1.21+.7))
        polish=(.62+.35*(.5+.5*math.cos(index*1.65)))*ss(.56,.97,front)*ss(left-.055,left+.16,u)*(1-ss(.91-right,1.-right+.06,u))*(.47+.53*med)
        wet=[.025,.045,.06,.13,.36,.54][index];bias=.016*math.sin(index*1.83)+.07*ss(.3,.99,2*np.abs(u-.5))+.048*(index>=4)
        paint=.0;steel=v(93,101,98);o1=v(78,51,41);o2=v(151,85,48)
    elif kind=='plate':
        # Thin tide-borne runs and bolt bleed; change flow between footplate and faceplate.
        drips=np.zeros_like(u)
        bx,by=(.15,.153) if asset=='oval_eye' else ((.097,.18) if asset=='pin_d' else (.19,.18))
        for x in [bx,1-bx]:
            for y in [by,1-by]:
                trail=.37 if x<.5 else .24
                drips+=gauss(u,x+.007*np.sin(w*15+x*21),.017+.017*(1-ss(y,y+trail,w)))*gauss(w,y+.075,trail)*ss(y-.024,y+.03,w)
        polish=ss(.86,1.0,edge)*.19;bias=-.044+.063*fringe+.146*np.clip(drips,0,1)
        paint=.0;wet=.05;steel=v(72,83,82);o1=v(85,52,38);o2=v(143,79,49)
    elif kind=='bolt':
        polish=(.045+.17*ss(.73,.98,edge))*(.42+.58*front);bias=.075+.025*(1-front)
        paint=.0;wet=.04;steel=v(88,96,94);o1=v(78,51,37);o2=v(124,74,45)
    else:
        polish=np.zeros_like(u)+.10;bias=.037 if kind=='mount' else .066
        paint=.0;wet=.04;steel=v(80,84,81);o1=v(83,48,34);o2=v(150,80,42)
    score=adj+bias-.235*polish
    rust=ss(.489,.584,score)
    bright=ss(.552,.72,score+.074*(flake-.5))
    base=blend(steel, v(183,152,75),paint)
    base=base*(.77+.37*med+.07*(grit-.5))[...,None]
    # Grey metal is cool zinc/iron, while the oxide is dielectric and granular.
    oxide=blend(o1,o2,bright*.81)*(.72+.43*fine+.12*(grit-.5))[...,None]
    col=blend(base,oxide,rust)
    transition=.39*np.exp(-((score-.514)/.045)**2)*(1-.5*polish)
    col=blend(col,v(91,79,68)*(.80+.35*fine)[...,None],transition)
    if kind=="rung" and index>=4:col=blend(col,v(62,72,58),(.11+.13*(index-4))*(.48+.52*fine))
    rub=polish*(1-.64*rust)
    col=blend(col,v(155,151,136),rub*.74)
    col*=np.asarray(1-.25*wet)[...,None]
    pits=ss(.70,.84,grit+.11*(fine-.5))*(.28+.72*rust)
    salt=ss(.78,.95,flake+.13*(grit-.5))*.16*(1-.6*rub)
    col=blend(col,v(184,174,148),salt)*(1-pits*.19)[...,None]
    rough=np.clip(.59+.28*rust+.08*(flake-.5)-.30*rub-.09*wet,.26,.95)
    metal=np.clip(.68*(1-rust)+.02+.20*rub-.42*np.asarray(paint)*(1-rust),.015,.92)
    # Author the fine pits in relief; tangent normals from the physical-scale height field.
    height=.26*med+.19*fine+.15*flake+.13*grit-.37*pits+.28*rust+.09*bright
    dy,dx=np.gradient(height)
    nx=-dx*2.8;ny=dy*2.8
    normal=norm(np.stack([nx,ny,np.ones_like(nx)],axis=-1))*.5+.5
    orm=np.stack([1-.16*pits-.05*rust,rough,metal],axis=-1)
    return [np.uint8(np.clip(a,0,255)) for a in [col,orm*255,normal*255]]
def rects(asset):
    # (x0,y0,x1,y1), normalized, with replicated texture gutters in final atlas.
    if asset=='quay_ladder':
        return {'rail0':(0,0,1,.145),'rail1':(0,.145,1,.29),
          **{'rung'+str(i):((i%2)*.5,.29+i//2*.096,(i%2+1)*.5,.29+(i//2+1)*.096) for i in range(6)},
          'mount':(0,.578,.5,.81),'plate':(.5,.578,1,1),'bolt':(0,.81,.28,1),'weld':(.28,.81,.5,1)}
    return {'bow':(0,0,1,.32),'mount':(0,.32,1,.53),'plate':(0,.53,.62,1),'bolt':(.62,.53,1,.83),'weld':(.62,.83,1,1)}
class Atlas:
    def __init__(self,asset,res):
        self.maps=[np.zeros((res,res,3),np.uint8) for i in range(3)];self.uv={}
        for k,(x,y,r,b) in rects(asset).items():
            a,t,e,f=[round(res*z) for z in (x,y,r,b)]; pad=max(2,round(res*.005));h=f-t-2*pad;l=e-a-2*pad
            u,w=np.meshgrid((np.arange(l)+.5)/l,(np.arange(h)+.5)/h)
            kind=k.rstrip('0123456789');idx=int(k[len(kind):] or 0)
            imgs=patina(kind,idx,u,w,asset)
            for m,im in zip(self.maps,imgs):
                m[t:f,a:e]=np.pad(im,((pad,pad),(pad,pad),(0,0)),mode='edge')
            self.uv[k]=[(a+pad+.5)/res,(t+pad+.5)/res,(l-1)/res,(h-1)/res]
    def map(self,k,uv):
        a,b,c,d=self.uv[k];return np.clip(uv,0,1)*[c,d]+[a,b]
    def bytes(self,i):
        im=Image.fromarray(self.maps[i]);buf=io.BytesIO()
        if i==0:im.save(buf,'JPEG',quality=87,subsampling=0,optimize=True)
        else:im.save(buf,'PNG',compress_level=9)
        return buf.getvalue()
class Mesh:
    def __init__(self,asset,lod):
        self.asset=asset;self.lod=lod;self.a=Atlas(asset,[768,384,192][lod]);self.v=[];self.n=[];self.uv=[];self.ix=[];self.groups=[]
    def put(self,p,n,uv,faces,k,name):
        p=np.array(p).reshape((-1,3)); n=norm(np.array(n).reshape((-1,3))); uv=np.asarray(uv).reshape((-1,2))
        if k=='bolt' and hasattr(self,'bolt_uv'):
            shift,turn=self.bolt_uv; uv=.5+shift+.66*((uv-.5)@turn)
        uv=self.a.map(k,uv);faces=np.array(faces,int).reshape((-1,3))
        cr=np.cross(p[faces[:,1]]-p[faces[:,0]],p[faces[:,2]]-p[faces[:,0]])
        rev=np.sum(cr*n[faces].sum(axis=1),axis=1)<0
        faces[rev]=faces[rev][:,[0,2,1]]
        assert np.min(np.linalg.norm(cr,axis=1))>1e-11, name
        self.groups.append((name,len(faces)));self.ix.extend((faces+len(self.v)).reshape(-1).tolist())
        self.v.extend(p);self.n.extend(n);self.uv.extend(uv)
    def grid(self,p,out,s,k,name,cs=False):
        p=np.array(p);out=np.array(out);p0=p if not cs else p[:-1]
        du=(np.roll(p0,-1,axis=0)-np.roll(p0,1,axis=0)) if cs else np.gradient(p0,axis=0)
        dv=np.roll(p0,-1,axis=1)-np.roll(p0,1,axis=1)
        ns=norm(np.cross(dv,du))
        if cs:ns=np.concatenate([ns,ns[:1]],axis=0)
        ns=np.where(np.sum(ns*out,axis=-1,keepdims=True)<0,-ns,ns)
        m,nq=p.shape[:2]; c=nq+1
        pp=np.concatenate([p,p[:,:1]],axis=1);nn=np.concatenate([ns,ns[:,:1]],axis=1)
        u,w=np.meshgrid(s,np.linspace(0,1,c),indexing='ij')
        ids=np.arange((m-1)*c).reshape(m-1,c)[:,:nq].reshape(-1)
        f=np.concatenate([np.stack([ids,ids+1,ids+c+1],axis=1),np.stack([ids,ids+c+1,ids+c],axis=1)])
        self.put(pp,nn,np.stack([u,w],axis=-1),f,k,name)
    def cap(self,ring,center,n,k,name):
        m=len(ring)
        uv=[[.5,.5]]+[[.5+.46*math.cos(i*TAU/m),.5+.46*math.sin(i*TAU/m)] for i in range(m)]
        self.put(np.vstack([center,ring]),np.tile(n,(m+1,1)),uv,[[0,1+i,1+(i+1)%m] for i in range(m)],k,name)
    def tube(self,path,r,ref,seg,k,name,closed=False,profile=None,caps=True):
        p=np.array(path);s=path_lengths(p);p0=p[:-1] if closed else p
        d=norm(np.roll(p0,-1,axis=0)-np.roll(p0,1,axis=0)) if closed else norm(np.gradient(p0,axis=0))
        if closed:d=np.vstack([d,d[:1]])
        b0=norm(ref-(d@ref)[:,None]*d);b1=norm(np.cross(d,b0))
        t=np.arange(seg)*TAU/seg;cos=np.cos(t)[None,:];sin=np.sin(t)[None,:]
        U=s[:,None];T=t[None,:]
        if profile: a,b=profile(U,T)
        else:a,b=r*cos,r*sin
        q=b0[:,None,:]*np.asarray(a)[...,None]+b1[:,None,:]*np.asarray(b)[...,None]
        self.grid(p[:,None,:]+q,q,s,k,name,closed)
        if not closed and caps:
            self.cap(p[0]+q[0],p[0],-d[0],k,name+'_cap1');self.cap(p[-1]+q[-1],p[-1],d[-1],k,name+'_cap2')
    def profile_ring(self,center,a,b,d,rows,k,name):
        # Revolved multi-stage fastener or collar; support rows are bevelled, not box/cylinder primitives.
        m=max(6,int(rows[0][2])); phase=rows[0][3] if len(rows[0])>3 else 0
        ang=phase+np.arange(m)*TAU/m;rad=np.cos(ang)[:,None]*a+np.sin(ang)[:,None]*b
        if m==6 and self.lod==0:
            old=rad
            rad=np.stack([old*.88+.12*np.roll(old,1,axis=0),old*.88+.12*np.roll(old,-1,axis=0)],axis=1).reshape(-1,3)
        p=[center+z*d+r*rad for z,r,*_ in rows];rr=np.array([rad for row in rows])
        self.grid(p,rr,np.linspace(0,1,len(p)),k,name)
        self.cap(p[0],center+rows[0][0]*d,-d,k,name+'0');self.cap(p[-1],center+rows[-1][0]*d,d,k,name+'1')
    def plate(self,c,a,b,d,sx,sy,end,radius,back,name):
        seg=[4,3,2][self.lod];p=[];out=[]
        for zd,sh in [(back,.006),(back+.004,0.),(end-.003,0.),(end,.004)]:
            pts=[]
            for ox,oy,st in [(1,1,0),(-1,1,math.pi/2),(-1,-1,math.pi),(1,-1,1.5*math.pi)]:
                for th in np.linspace(st,st+math.pi*.5,seg+1):
                    pt=(ox*(sx*.5-radius)+(radius-sh)*math.cos(th))*a+(oy*(sy*.5-radius)+(radius-sh)*math.sin(th))*b
                    pts.append(c+pt+d*zd)
            p.append(np.array(pts));out.append(np.array(pts)-c-zd*d)
        self.grid(p,out,np.linspace(0,1,4),'plate',name+' lip')
        for row,sg,zz in [(p[0],-1,back),(p[-1],1,end)]:
            center=c+d*zz;n=len(row)
            uv=np.c_[.5+(row-center)@a/sx,.5-(row-center)@b/sy]
            self.put(np.vstack([center,row]),np.tile(d*sg,(n+1,1)),np.vstack([[.5,.5],uv]),[[0,1+i,1+(i+1)%n] for i in range(n)],'plate',name+' face')
    def bolt(self,c,d,a,b,r,name):
        l=self.lod
        phi=float(c@v(281.,117.,273.)); flag=round(phi*83)%4
        turn=np.array([[0,-1],[1,0]]) if flag%2 else np.eye(2)
        self.bolt_uv=(.15*np.array([math.sin(phi),math.cos(2*phi+.4)]),turn*(1 if flag<2 else -1))
        if l==0:self.profile_ring(c,a,b,d,[(0,r*1.40,10),(.0023,r*1.52),(.0043,r*1.32)],'bolt',name+' washer')
        z=.0038 if l==0 else .0001
        if l==2:
            self.profile_ring(c,a,b,d,[(z,r*1.05,6,.22),(z+r*.63,r*1.02)],'bolt',name+' hex')
            return
        self.profile_ring(c,a,b,d,[(z,r*.91,6,.22),(z+.0017,r*1.08),(z+r*.62,r*1.07),(z+r*.79,r*.83)],'bolt',name+' hex')
    def weld(self,c,ra,a,b,r,name,n=None,offset=None):
        if self.lod!=0:return
        n=n or 14
        ts=np.linspace(0,TAU,n+1)
        p=[]
        for t in ts:
            pt=c+ra*(a*math.cos(t)+b*math.sin(t))
            if offset:pt+=offset(t)
            p.append(pt)
        direction=norm(np.cross(a,b))
        self.tube(p,r,direction,[5,4][self.lod],'weld',name,True,
          lambda s,t:(r*(1+.12*np.cos(20*TAU*s))*np.cos(t),r*(1+.12*np.cos(20*TAU*s))*np.sin(t)))
    def dump(self,out):
        p=np.array(self.v,dtype='<f4');n=np.array(self.n,dtype='<f4');t=np.array(self.uv,dtype='<f4');ix=np.array(self.ix,dtype='<u2' if len(p)<65536 else '<u4')
        assert np.isfinite(p).all() and np.isfinite(n).all() and np.min(np.linalg.norm(n,axis=1))>.999
        data=bytearray();views=[]
        def bv(arr,target=None):
            while len(data)%4:data.append(0)
            i=len(views);views.append({'buffer':0,'byteOffset':len(data),'byteLength':len(arr)})
            if target:views[-1]['target']=target
            data.extend(arr);return i
        views0=[bv(x.tobytes(),34963 if i==3 else 34962) for i,x in enumerate([p,n,t,ix])]
        imgs=[bv(self.a.bytes(i)) for i in range(3)]
        acc=[{'bufferView':i,'componentType':5126 if i!=3 else (5123 if ix.itemsize==2 else 5125),'count':len(z),'type':tt} for i,(z,tt) in enumerate([(p,'VEC3'),(n,'VEC3'),(t,'VEC2'),(ix,'SCALAR')])]
        acc[0].update(min=p.min(0).tolist(),max=p.max(0).tolist());acc[3].update(min=[int(ix.min())],max=[int(ix.max())])
        name=self.asset+'_'+['near','mid','far'][self.lod]
        j={'asset':{'version':'2.0','generator':'Dots2 Quay Iron / deterministic physically profiled mesh'},'scene':0,'scenes':[{'name':name,'nodes':[0]}],
          'nodes':[{'name':'Hardware','mesh':0}], 'meshes':[{'name':name,'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'TEXCOORD_0':2},'indices':3,'material':0}]}],
          'buffers':[{'byteLength':len(data)}],'bufferViews':views,'accessors':acc,
          'images':[{'bufferView':q,'name':nm,'mimeType':mt} for q,nm,mt in zip(imgs,['Iron_Base_sRGB','Iron_ORM_linear','Iron_Normal_linear'],['image/jpeg','image/png','image/png'])],
          'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],'textures':[{'sampler':0,'source':q} for q in range(3)],
          'materials':[{'name':'QuayIron_'+name,'pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':1},'metallicFactor':1.0,'roughnessFactor':1.0},'normalTexture':{'index':2,'scale':.46},'occlusionTexture':{'index':1,'strength':.74}}]}
        b=json.dumps(j,separators=(',',':'),ensure_ascii=True).encode();b+=b' '*((-len(b))%4);data.extend(b'\0'*((-len(data))%4))
        raw=struct.pack('<4sII',b'glTF',2,12+8+len(b)+8+len(data))+struct.pack('<I4s',len(b),b'JSON')+b+struct.pack('<I4s',len(data),b'BIN\0')+data
        path=out/(name+'.glb');path.write_bytes(raw)
        return {'name':name,'triangles':len(ix)//3,'vertices':len(p),'surfaces':1,'min':acc[0]['min'],'max':acc[0]['max'],'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),'geometry_parts':len(self.groups)}
X,Y,Z=v(1,0,0),v(0,1,0),v(0,0,1)
def ringobj(m,shape):
    L=m.lod
    if shape=='oval_eye':
        m.plate(v(0,0,0),X,Y,Z,.225,.253,.015,.038,-.021,'rounded forged anchor plate')
        for x in [-.078,.078]:
            for y in [-.088,.088]:m.bolt(v(x,y,.015),Z,X,Y,.012,'base anchor')
        # U-bolt, rooted in wall, with two separately forged shoulders. Lower strand carries the bow.
        y0=.010;R=.053; zc=.068
        p=join([line(v(0,y0-R,.004),v(0,y0-R,zc)),arc(0,y0,zc,0,R,R,-math.pi/2,math.pi/2,[18,13,8][L],'yz'),line(v(0,y0+R,zc),v(0,y0+R,.004))])
        m.tube(p,.016,X,[12,9,7][L],'mount','U staple')
        for y in [y0-R,y0+R]:
            m.profile_ring(v(0,y,0),X,Y,Z,[(.012,.026,[20,12,8][L]),(.017,.027),(.024,.022),(.026,.016)],'mount','forged shoulder')
            m.weld(v(0,y,.016),.025,X,Y,.0025,'forge weld')
        # Ring top crosses the lower leg 1 mm into tangency, close enough for localized flattening.
        n=[84,38,20][L];th=np.linspace(0,TAU,n+1);z=.050+.018*np.cos(th)
        p=np.c_[.164*np.sin(th)*(1-.045*np.cos(th))+.0022*np.sin(3*th)*(1-np.cos(th)), -.204+.197*np.cos(th)+.0018*np.sin(2*th), z+.0019*np.sin(3*th)]
        def section(s,t):
            scar=.028*np.sin(7*TAU*s+.2)*np.cos(3*t)+.019*np.cos(11*TAU*s-2*t)+.012*np.sin(19*TAU*s+.4)
            rub=.075*np.exp(-((s-.5)/.15)**2)*np.maximum(0.,np.sin(t))**3
            forge=.069*np.exp(-((s-.21)/.022)**2)*(.6+.4*np.cos(t-.55))
            dents=sum(dep*np.exp(-((s-at)/wid)**2)*np.exp(-(1-np.cos(t-phi))/ang) for at,phi,wid,ang,dep in [(.22,.10,.014,.32,.11),(.67,1.15,.019,.19,.12),(.83,6.05,.017,.22,.10),(.35,2.0,.013,.16,.07)])
            r=.022*(1+scar-rub+forge-dents)
            return r*np.cos(t)*.96,r*np.sin(t)
        m.tube(p,.022,Z,[14,9,7][L],'bow','closed drop oval forgeline',True,section)
    else:
        m.plate(v(0,0,0),X,Y,Z,.350,.197,.016,.034,-.021,'saddle casting plate')
        for x in [-.141,.141]:
            for y in [-.063,.063]:m.bolt(v(x,y,.016),Z,X,Y,.0115,'base anchor')
        # Two through-bored cast eyes. Both holes are open and the uninterrupted crossbar fits inside.
        ringrad=.0179;cy=0.;cz=.075
        for cx in [-.069,.069]:
            n=[24,16,10][L];ts=np.linspace(0,TAU,n,endpoint=False)
            # local shape lies in YZ. Project rear lobe into plate, retaining circular internal bore.
            def row(xd,r,foot,bevel=0):
                yy=cy+(r-bevel)*np.sin(ts)
                zz=cz+(r-bevel)*np.cos(ts)-foot*np.maximum(-np.cos(ts),0.)**2
                return np.c_[ts*0+cx+xd,yy,zz]
            h=.025;rin=.0209;rout=.037;foot=.026
            a=row(-h,rin,0);b=row(-h,rout,foot,.0025);c=row(-h+.003,rout,foot);d=row(h-.003,rout,foot);e=row(h,rout,foot,.0025);f=row(h,rin,0)
            k=0
            for aa,bb,desired in [(a,b,-X),(b,c,None),(c,d,None),(d,e,None),(e,f,X),(f,a,'inner')]:
                p=np.stack([aa,bb]);vect=p-v(cx,cy,cz)
                if isinstance(desired,np.ndarray):hint=np.tile(desired,(2,n,1))
                else:
                    vect[:,:,0]=0;hint=(-vect if isinstance(desired,str) else vect)
                sp=[0.,.125,.155,.56,.59,.73,1.]
                m.grid(p,hint,sp[k:k+2],'mount','open pintle eye '+str(k));k+=1
        # straight top pintle + rounded radii + weighted D-shaped bow.
        q=[]
        q.append(line(v(-.097,0,cz),v(.097,0,cz),[6,3,1][L]))
        q.append(arc(.097,-.042,cz,.042,.042,0,math.pi/2,0,[8,5,3][L]))
        q.append(line(v(.139,-.042,cz),v(.139,-.168,cz),[6,4,2][L]))
        q.append(arc(0,-.168,cz,.139,.142,0,0,-math.pi,[28,18,10][L]))
        q.append(line(v(-.139,-.168,cz),v(-.139,-.042,cz),[6,4,2][L]))
        q.append(arc(-.097,-.042,cz,.042,.042,0,math.pi,math.pi/2,[8,5,3][L]))
        p=join(q);p[:,2]=cz+p[:,1]*.073;p[:,1]-=.0028
        def sec(s,t):
            r=ringrad*(1+.028*np.sin(5*TAU*s+.5)*np.cos(2*t)+.011*np.sin(11*TAU*s+2*t))
            return r*np.cos(t),r*(1-.046*np.maximum(0,np.sin(t))**3)*np.sin(t)
        m.tube(p,ringrad,Z,[14,10,7][L],'bow','pinned D bow and top spindle',True,sec)
def ladder(m):
    L=m.lod;front=.240; rear=-.470; mid=.5*(front+rear);rr=.5*(front-rear);base=.396;rad=.0235
    for i,x in enumerate([-.246,.246]):
        p=join([line(v(x,-1.565,front),v(x,base,front),[12,7,3][L]),arc(x,base,mid,0,rr,rr,0,math.pi,[22,13,8][L],'yz'),line(v(x,base,rear),v(x,.007,rear),[5,4,2][L])])
        def sect(s,t):
            r=rad*(1+.022*np.sin(12*TAU*s+i)*np.cos(3*t)+.007*np.sin(23*TAU*s+2*t))
            return r*np.cos(t),r*np.sin(t)
        m.tube(p,rad,X,[11,8,6][L],'rail'+str(i),'continuous swept side rail',False,sect)
        m.plate(v(x,0,rear),X,-Z,Y,.151,.172,.012,.025,-.014,'deck shoe')
        for dx in [-.049,.049]:
            for dz in [-.060,.060]:m.bolt(v(x+dx,.012,rear+dz),Y,X,-Z,.0095,'deck anchors')
        m.weld(v(x,.014,rear),.024,X,Z,.0032,'weld shoe')
        for iy,y in enumerate([-.39,-1.19]):
            width=.104;h=.145
            m.plate(v(x,y,0),X,Y,Z,width,h,.012,.017,-.023,'wall bracket footing')
            for dy in [-.048,.048]:m.bolt(v(x,y+dy,.012),Z,X,Y,.0098,'wall bolts')
            # Standoff is a tapered curved flat-steel blade, not a primitive beam.
            p=join([line(v(x,y-.012,.010),v(x,y-.012,.047),[3,2,1][L]),line(v(x,y-.012,.047),v(x,y+.017,.185),[6,4,2][L]),line(v(x,y+.017,.185),v(x,y+.015,front-.010),[3,2,1][L])])
            def bracket(s,t):
                # rounded elliptical-square with chamfered shoulders
                a=np.cos(t);b=np.sin(t)
                return np.sign(a)*np.power(abs(a),.65)*(.019-.006*s),np.sign(b)*np.power(abs(b),.65)*(.019-.006*s)
            m.tube(p,.018,X,[10,8,6][L],'mount','forged standoff',False,bracket)
    for i in range(6):
        y=-.105-.273*i
        p=line(v(-.244,y,front),v(.244,y,front),[33,9,3][L])
        # Rolled flattened tread, lightly cambered; die-rolled ridges only on the upper half.
        def sec(s,t):
            ct=np.cos(t);st=np.sin(t);top=np.sign(ct)*np.power(abs(ct),.60)
            ridge=.0017*np.power(np.maximum(0,np.cos((s*10+.13)*TAU)),1.7)*np.maximum(0,ct)**2 if L==0 else 0.
            return (.0132*top+ridge),.024*np.sign(st)*np.power(abs(st),.74)
        p[:,1]-=.0015*np.sin(np.linspace(0,math.pi,len(p)))
        m.tube(p,.018,Y,[10,8,6][L],'rung'+str(i),'swaged fluted tread '+str(i),False,sec)
        for side in [-1,1]:
            # A real closed toe-weld following the rail/rung intersection surface.
            if L==0:
                a=np.linspace(0,TAU,14+1); yy=.0137*np.sign(np.cos(a))*abs(np.cos(a))**.6;zz=.0237*np.sign(np.sin(a))*abs(np.sin(a))**.74
                xe=side*(.246-np.sqrt(np.maximum(0.,rad*rad-zz*zz))+.0009)
                pts=np.c_[xe,y+yy,front+zz]
                m.tube(pts,.0025,X,4,'weld','coped fillet weld '+str(i),True)
def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,required=True);args=ap.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    summary=[]
    for name in ['oval_eye','pin_d','quay_ladder']:
        for lod in range(3):
            m=Mesh(name,lod)
            if name=='quay_ladder':ladder(m)
            else:ringobj(m,name)
            d=m.dump(args.out);summary.append(d);print(name,lod,d['triangles'],d['bytes'],flush=True)
    print(json.dumps(summary,indent=2))
if __name__=='__main__':main()
