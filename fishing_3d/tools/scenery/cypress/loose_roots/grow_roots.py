#!/usr/bin/env python3
"""Caddo at e661477d. Sealed, optional arches and knees. Python 3, numpy.
No RNG, repo model reads, terrain queries, branch/leaf edits, or new textures.
Y up, metres. Positive-CCW glTF; Godot flips the indices on import.
"""
import argparse, json, math, struct
from pathlib import Path
import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[3] / 'assets/photoreal/cypress/loose_roots'
BASE = 'e661477d86af2d7b22bcf16be06f7681623d0136'
TAU = math.tau
# Length / sweep control stations. Every stem enters the bank at both ends.
# Controls = fraction of chord, elevation m, lateral bend m, unloaded radius m.
ARCH = [
 ('low braid', .76, [(0,-.125,.002,0),(.085,-.083,.018,.045),(.20,.045,.037,.067),(.34,.105,.054,.080),(.53,.119,.020,.063),(.73,.087,-.034,.047),(.87,.021,-.047,.038),(.95,-.062,-.022,.025),(1,-.114,0,0)]),
 ('elbow', 1.04, [(0,-.17,0,0),(.070,-.074,-.018,.072),(.17,.071,-.044,.098),(.30,.183,-.070,.093),(.44,.213,-.059,.081),(.60,.162,.012,.072),(.74,.080,.093,.066),(.89,.019,.072,.044),(.97,-.088,.016,.022),(1,-.15,0,0)]),
 ('double rise', 1.37, [(0,-.18,0,0),(.086,-.091,.030,.062),(.19,.122,.092,.09),(.32,.245,.114,.092),(.48,.147,.073,.070),(.62,.115,.008,.063),(.74,.143,-.089,.067),(.84,.112,-.111,.057),(.95,-.067,-.072,.042),(1,-.161,-.015,0)]),
 ('leaning washout', 1.69, [(0,-.202,0,0),(.063,-.112,.048,.088),(.15,.053,.102,.137),(.26,.171,.071,.12),(.42,.291,-.051,.099),(.56,.323,-.174,.083),(.69,.277,-.219,.081),(.79,.085,-.172,.091),(.90,.009,-.073,.061),(.978,-.10,.014,.033),(1,-.175,.031,0)])]
# Knees span the local mud datum. Centre drift and noncircular diameters
# bend the *wood*. Crown topography is sculpted, not a painted grey cone tip.
# (fraction of axial walk, y as fraction of exposed height, magnitude of radius,
#  local x,z drift in m). The tilted cap heightfield creates native outer lobes.
KNEES = [
 ('crouched toe',.34,.187, [(0,-.50,0,-.015,.02),(.10,-.36,.85,-.017,.01),(.23,-.04,1.00,-.015,.00),(.43,.19,.90,.006,-.008),(.68,.57,.65,.032,-.023),(.80,.76,.53,.054,-.030),(.90,.91,.38,.066,-.027),(.97,.97,.16,.069,-.017),(1,1,0,.066,-.012)]),
 ('leaning spindle',.58,.162, [(0,-.35,0,-.014,0),(.08,-.23,.91,-.008,0),(.22,.04,1.00,0,0),(.41,.29,.72,-.026,.007),(.55,.48,.65,-.016,.035),(.70,.62,.55,.030,.048),(.86,.80,.38,.071,.052),(.94,.91,.29,.099,.051),(.977,.974,.13,.101,.048),(1,1,0,.10,.046)]),
 ('cleft knuckle',.69,.210,[(0,-.29,0,-.030,0),(.10,-.16,.87,-.028,.010),(.23,.04,1.0,-.031,.018),(.43,.27,.84,-.035,.018),(.56,.49,.73,-.015,.028),(.68,.65,.77,.015,.035),(.77,.775,.73,.038,.028),(.86,.85,.64,.052,.023),(.93,.91,.42,.054,.020),(.97,.91,.21,.05,.016),(1,.91,0,.049,.015)]),
 ('broken heel',.86,.205, [(0,-.26,0,-.04,0),(.09,-.14,.87,-.032,.008),(.20,.03,1.,-.025,.005),(.37,.22,.77,-.008,.023),(.52,.39,.67,.044,.056),(.65,.56,.54,.023,.081),(.76,.72,.44,-.030,.103),(.87,.846,.33,-.038,.14),(.94,.927,.30,-.008,.162),(.98,.984,.12,.016,.166),(1,1,0,.018,.163)])]

def unit(a):
    a=np.asarray(a,dtype=float)
    return a/max(np.linalg.norm(a),1.e-14)

def interp(t, tab):
    """Nonuniform shape-preserving cubic Hermite: zero slopes at extrema;
    use neighbouring weighted harmonic slopes, no oscillation near mudline."""
    tab=np.asarray(tab,dtype=float); x=tab[:,0]; v=tab[:,1:]; h=np.diff(x)
    d=np.diff(v,axis=0)/h[:,None]; m=np.empty_like(v)
    m[0]=d[0];m[-1]=d[-1]
    for j in range(1,len(x)-1):
        a,b=d[j-1],d[j]; m[j]=0; mask=a*b>0
        w1,w2=2*h[j]+h[j-1],h[j]+2*h[j-1]
        m[j,mask]=(w1+w2)/(w1/a[mask]+w2/b[mask])
    j=max(0,min(len(h)-1,np.searchsorted(x,t,side='right')-1))
    f=np.clip((t-x[j])/h[j],0,1)
    return ((2*f**3-3*f*f+1)*v[j] + (f**3-2*f*f+f)*h[j]*m[j]
            + (-2*f**3+3*f*f)*v[j+1]+(f**3-f*f)*h[j]*m[j+1])

def arch(i, n, rows):
    _,span,tab=ARCH[i]
    def cr(t):
        y,z,r=interp(t,tab)
        return np.array([(t-.5)*span,y,z]),r
    # Equal-arclength axial stations. Angle frame follows the root (no seam flip).
    dense=np.linspace(0,1,241); spine=np.array([cr(t)[0] for t in dense]); s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(spine,axis=0),axis=1))]
    # cos spacing puts extra rings where collars turn under the soil.
    lams=np.linspace(0,1,rows+2)[1:-1]; ts=np.interp(lams*s[-1],s,dense)
    rings=[]; u=None; phase=[.88,2.05,4.08,5.63][i]
    for t,lam in zip(ts,lams):
        c,rad=cr(t)
        tang=unit(cr(min(t+.001,1))[0]-cr(max(t-.001,0))[0])
        if u is None:u=unit([0,-1,0]-tang*np.dot(tang,[0,-1,0]))
        else:u=unit(u-tang*np.dot(tang,u))
        v=unit(np.cross(tang,u)); ring=[]
        for k in range(n):
            a=k*TAU/n; twist=(.22+ .085*i)*math.sin(t*4.+phase)+.38*t
            b=a+twist
            # 2 broad cambial ridges and one localised old-wound swelling.
            ribs=(1+.060*math.cos(2*b+.4*math.sin(3*t+phase))
                    +.084*math.cos(3*b+phase+.68*t)
                    +.041*math.sin(5*b+2.1*phase-.35*t)
                    +.035*max(0,math.cos(4*b+.68))**3)
            burl=.19*math.exp(-((t-(.29+.075*i))/.095)**2)*max(0.,math.cos(b-phase))**1.9
            # Not a hose: vertical and transverse radii vary independently.
            flattened=(.76+.07*math.sin(4*t+phase))
            p=c+rad*(ribs+burl)*(u*(flattened*math.cos(a))+v*((1.12+.06*math.sin(6*t-phase))*math.sin(a)))
            ring.append(p)
        rings.append((ring,s[-1]*lam))
    return cr(0)[0],rings,cr(1)[0],s[-1],n

def knee(i, n, rows):
    name,h,width,tab=KNEES[i]; phase=[.4,1.92,3.16,5.09][i]
    def data(t):
        yy,r,x,z=interp(t,tab)
        return np.array([x,yy*h,z]),r*width
    ts=np.linspace(0,1,rows+2)[1:-1]
    raw=[]; lo,_=data(0);hi,_=data(1)
    for t in ts:
        c,rad=data(t);ring=[]
        for k in range(n):
            a=-k*TAU/n+phase
            # Unequal trailing flutes merge into low, broad knuckles.
            spin=.20*math.sin(4.7*t+phase)+.34*t
            b=a+spin; foot=max(0,1.05-t*1.45)
            lobes=(1.+(.09+.078*foot)*math.cos(3*b+phase)
                +.065*math.cos(2*b+.79*phase+2*t)
                +(.031+.046*foot)*math.cos(5*b-1.8*t-.6*phase)
                +.025*math.sin(7*b+.88*phase)*(1-t))
            x=rad*lobes*math.cos(a)*[1.06,.84,1.17,.90][i]
            z=rad*lobes*math.sin(a)*[.82,.97,.79,.88][i]
            uneven=.040*h*math.sin(a+phase+t*1.8)*math.sin(t*math.pi)**1.2
            if i==2:
                # Twin knuckles: two separate surface maxima, not a sliced cone.
                # Compact crown heightfield on a smoothly closed circular cap.
                blend=max(0,min(1.,(t-.65)/.27));blend=blend**2*(3-2*blend)
                qx,qz=x/width,z/width
                bumps=(.205*math.exp(-((qx-.36)/.25)**2-((qz-.05)/.29)**2)
                      +.170*math.exp(-((qx+.38)/.26)**2-((qz+.09)/.26)**2)
                      -.060*math.exp(-(qx/.17)**2-(qz/.34)**2))
                uneven+=blend*h*bumps
            ring.append(c+[x,uneven,z])
        raw.append(ring)
    if i==2:
        hi[1]+=(.205*math.exp(-(.36/.25)**2-(.05/.29)**2)
               +.170*math.exp(-(.38/.26)**2-(.09/.26)**2)-.060)*h
    # Anchor exactly to measured above-datum heights at both LODs.
    factor=h/max([p[1] for row in raw for p in row]+[hi[1]])
    for row in raw:
        for p in row:
            if p[1]>0:p[1]*=factor
    if hi[1]>0:hi[1]*=factor
    # Longitudinal metric along the fluted surface, including the cupped or
    # descending upper dome. Never reverse UV direction over a cleft crown.
    travel=0.; last=np.tile(lo,(n,1)); rings=[]
    for row in raw:
        rr=np.array(row); travel+=float(np.mean(np.linalg.norm(rr-last,axis=1))); last=rr
        rings.append((row,travel))
    travel+=float(np.mean(np.linalg.norm(hi-last,axis=1)))
    return lo,rings,hi,travel,n

def mesh(kind,i,level):
    n,rows=(((20,28),(12,15)) if kind=='arch' else ((26,22),(12,13)))[level]
    start,rings,end,dist,n=(arch if kind=='arch' else knee)(i,n,rows)
    # Position weld graph with seam vertices split only for texcoords.
    geom=[start]; uv=[(.5,1.)]; face=[]; weld=[0]; count=1;rings_i=[]
    for row,travel in rings:
        ring=[]
        for k in range(n+1):
            ring.append(len(geom)); geom.append(row[k%n]);uv.append((k/n,1-travel/1.9));weld.append(count+k%n)
        rings_i.append(ring);count+=n
    tip=len(geom);geom.append(end);uv.append((.5,1-dist/1.9));weld.append(count)
    first,last=rings_i[0],rings_i[-1]
    for k in range(n):
        face.extend([(0,first[k+1],first[k]),(tip,last[k],last[k+1])])
    for a,b in zip(rings_i,rings_i[1:]):
        for k in range(n):
            face.extend([(a[k],a[k+1],b[k]),(a[k+1],b[k+1],b[k])])
    p=np.array(geom,dtype='<f4');uv=np.array(uv,dtype='<f4');wf=np.array(weld);f=np.array(face,dtype='<u2')
    # Angle-weight the normals across the seam using welded topology; otherwise
    # the bark ridge visible at grazing angles becomes an artificial mould line.
    a=p.astype(float)[f]; cr=np.cross(a[:,1]-a[:,0],a[:,2]-a[:,0]);mag=np.linalg.norm(cr,axis=1)
    assert mag.min()>1e-9
    nn=cr/mag[:,None]; wn=np.zeros((count+1,3))
    for j in range(3):
        v1=a[:,(j+1)%3]-a[:,j];v2=a[:,(j+2)%3]-a[:,j]
        th=np.arctan2(mag,np.einsum('ij,ij->i',v1,v2))
        np.add.at(wn,wf[f[:,j]],nn*th[:,None])
    normals=(wn/np.maximum(np.linalg.norm(wn,axis=1)[:,None],1e-12))[wf].astype('<f4')
    # Existing tree Bark uses vertex tint roughly .90-.92. Contact shading,
    # grain, pores, normals and roughness are actual existing maps, not tints.
    c=np.tile(np.array([230,229,223,255],dtype='u1'),(len(p),1))
    return p,normals,uv,c,f

def save_glb(path,kind,i,l,arrays):
    ns=path.stem;p,n,uv,c,f=arrays;buf=bytearray();vs=[];acc=[]
    def add(x,ct,ty,tg,**opt):
        buf.extend(b'\0'*(-len(buf)%4));vs.append({'buffer':0,'byteOffset':len(buf),'byteLength':x.nbytes,'target':tg});buf.extend(x.tobytes())
        acc.append(dict(bufferView=len(vs)-1,componentType=ct,type=ty,count=len(x),**opt));return len(acc)-1
    a={'POSITION':add(p,5126,'VEC3',34962,min=p.min(axis=0).tolist(),max=p.max(axis=0).tolist()),'NORMAL':add(n,5126,'VEC3',34962),'TEXCOORD_0':add(uv,5126,'VEC2',34962),'COLOR_0':add(c,5121,'VEC4',34962,normalized=True)}
    idx=add(f.ravel(),5123,'SCALAR',34963);buf.extend(b'\0'*(-len(buf)%4))
    scene={'asset':{'version':'2.0','generator':'Caddo loose roots 1.0'},'scene':0,'scenes':[{'name':ns,'nodes':[0]}],
        'nodes':[{'name':ns,'mesh':0}],'meshes':[{'name':ns,'primitives':[{'attributes':a,'indices':idx,'material':0}]}],
        'materials':[{'name':'Bark','pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':.87},'doubleSided':False}],
        'bufferViews':vs,'accessors':acc,'buffers':[{'byteLength':len(buf)}],'extras':{'base':BASE,'archetype':(ARCH if kind=='arch' else KNEES)[i][0],'lod':l,'datum':'y=0 at mud','metres':True}}
    js=json.dumps(scene,ensure_ascii=True,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,len(js)+len(buf)+28)+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,default=OUT);out=ap.parse_args().out
    out.mkdir(parents=True,exist_ok=True)
    for kind in ['arch','knee']:
        for i in range(4):
            for l in range(2):
                path=out/f'{kind}_{i+1:02d}_l{l}.glb';save_glb(path,kind,i,l,mesh(kind,i,l))
if __name__=='__main__':main()
