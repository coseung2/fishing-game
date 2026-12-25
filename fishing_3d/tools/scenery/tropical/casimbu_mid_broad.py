#!/usr/bin/env python3
"""Original Casimbu mid-distance broadleaf spray generator.
No photo or external image inputs. Geometry dimensions metres, orthographic bake.
Dependencies: numpy and Pillow. Deterministic seed 682631.
"""
import argparse,json,math,random
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw

SEED=682631
SIDE=.58
CELL=512
SS=3
CUT=.4

def unit(a):
    a=np.array(a,dtype=float);return a/max(np.linalg.norm(a),1e-10)

def outline(t):
    return math.sin(math.pi*t)**.82*(1-.56*max(0,(t-.78)/.22)**.65)

def sample(path,t):
    t=min(1,max(0,t))*(len(path)-1);i=min(len(path)-2,int(t))
    return path[i]+(path[i+1]-path[i])*(t-i)

def mix(a,b,t): return np.array(a)*(1-t)+np.array(b)*t
def rgb(c): return tuple(np.round(np.clip(c,0,255)).astype(int))
def nt(n,through):
    n=unit(n)
    if n[2]<0:n=-n
    return rgb((128+127*n[0],128+127*n[1],255*through))

class Spray:
    def __init__(self):self.polys=[];self.leaves=[]
    def poly(self,pts,c,n,thru):
        p=np.array(pts);self.polys.append((float(p[:,2].mean()),p,rgb(c),nt(n,thru)))
    def tube(self,points,r0,r1,color):
        for i,(a,b) in enumerate(zip(points,points[1:])):
            d=unit(b-a);s=unit(np.cross(d,[0,0,1]));ra=mix(r0,r1,i/max(1,len(points)-1));rb=mix(r0,r1,(i+1)/max(1,len(points)-1))
            for sign,shade in [(-1,.78),(1,1.06)]:
                self.poly([a,a+s*sign*ra,b+s*sign*rb,b],np.array(color)*shade,[s[0]*sign*.58,s[1]*sign*.58,1],0.)
    def leaf(self,rng,at,way,length,width,c,roll,curl):
        d=unit(way);s=unit(np.cross(d,[0,0,1]));n=unit(np.cross(s,d))
        s=unit(s*math.cos(roll)+n*math.sin(roll));n=unit(np.cross(s,d))
        pet=length*rng.uniform(.10,.19);base=at+d*pet
        self.tube([at,base],.0015,.00055,mix(c,[104,118,69],.42))
        self.leaves.append(dict(length_m=length,width_m=width,petiole_m=pet,root=at.tolist()))
        ph=rng.uniform(0,math.tau);fold=rng.uniform(.19,.45)
        def pt(t,side):
            center=base+d*length*t+n*length*curl*t*t
            center+=s*length*.04*math.sin(math.pi*t)*math.sin(ph)
            w=width*.5*outline(t)*(1+.045*math.sin(ph+11*t+side))
            return center+s*(side*w)+n*abs(side)*w*fold
        rows=18
        for i in range(rows):
            a=i/rows;b=(i+1)/rows
            for sign in [-1.,1.]:
                p=[pt(a,0),pt(a,sign),pt(b,sign),pt(b,0)]
                normal=np.cross(p[2]-p[0],p[1]-p[0]);normal=unit(normal)
                hue=mix(c,[91,126,57],.10*math.sin(ph+7*a)**2)
                shade=.90+.10*math.sin(math.pi*(a+b)*.5)+.055*sign+.025*math.sin(i*1.8+ph)
                self.poly(p,hue*shade,normal,.83)
        # The midrib and 8–10 faint secondary veins follow its own folded lamina.
        lift=np.array([0,0,.0008])
        for i in range(rows-1):
            a=.025+.94*i/rows;b=.025+.94*(i+1)/rows
            r=.00065*(1-a)+.00016
            self.poly([pt(a,0)-s*r+lift,pt(b,0)-s*r+lift,pt(b,0)+s*r+lift,pt(a,0)+s*r+lift],mix(c,[126,145,80],.32),n,.70)
        for i in range(rng.randint(8,10)):
            t=.13+i*.078
            for sign in [-1,1]:
                p0=pt(t,0)+lift;p1=pt(min(.96,t+.07),sign*.42)+lift;p2=pt(min(.98,t+.14),sign*.91)+lift
                self.tube([p0,p1,p2],.00020,.00008,mix(c,[142,149,94],.30))
    def photograph(self):
        n=CELL*SS;col=Image.new("RGBA",(n,n));rel=Image.new("RGBA",(n,n));cd=ImageDraw.Draw(col);nd=ImageDraw.Draw(rel)
        # Project actual 3D facets, back to front. Subtle leaf-to-leaf occlusion.
        for z,p,c,normal in sorted(self.polys,key=lambda q:q[0]):
            xy=[((float(v[0])+SIDE*.5)/SIDE*n,(1-float(v[1])/SIDE)*n) for v in p]
            shade=.82+.18*min(1,max(0,(z+.08)/.16))
            cd.polygon(xy,fill=(*rgb(np.asarray(c)*shade),255));nd.polygon(xy,fill=(*normal,255))
        col=np.asarray(col.resize((CELL,CELL),Image.Resampling.BOX)).copy()
        rel=np.asarray(rel.resize((CELL,CELL),Image.Resampling.BOX)).copy()
        return col,rel

def make(index):
    r=random.Random(SEED+index*119);s=Spray();ph=r.uniform(-.4,.4)
    # Each cell: one dominant alternating twig and two smaller lateral shoots.
    # Root at bottom centre, all leaf blades sit within 6–14 cm.
    spine=[np.array([.024*(math.sin(ph+i*.31)-math.sin(ph)),.43*i/12,.013*math.sin(i*.65)]) for i in range(13)]
    s.tube(spine,.0043,.00085,[83,79,52])
    paths=[spine]
    for j,sign in enumerate([-1,1]):
        a=sample(spine,.25+j*.27);reach=.17+r.uniform(-.018,.025)
        end=a+np.array([sign*reach,.139+r.uniform(-.022,.027),r.uniform(-.045,.055)])
        q=[a+(end-a)*f+np.array([0,.015*math.sin(math.pi*f),-.016*math.sin(math.pi*f)]) for f in [0,.33,.67,1]]
        s.tube(q,.0025,.00065,[96,86,61]);paths.append(q)
    counts=[(8,4,4),(9,5,4),(10,5,5),(7,4,4)][index]
    for j,path in enumerate(paths):
        for k in range(counts[j]):
            t=.12+.82*(k+.30)/counts[j]
            at=sample(path,t)
            fwd=unit(sample(path,t+.045)-sample(path,t-.045))
            side=unit(np.cross(fwd,[0,0,1]));sign=1 if (k+j+index)%2 else -1
            # Out from the branch, tilted toward front/back, no palmate lobes.
            d=unit(fwd*r.uniform(.22,.70)+side*sign*r.uniform(.72,.98)+np.array([0,0,r.uniform(-.36,.39)]))
            length=r.uniform(.060,.140)
            # Keep all blades in frame, not clipped (resample direction toward center).
            bound=at+d*length*1.19
            if abs(bound[0])>SIDE*.46 or bound[1]>SIDE*.94:
                d=unit(d+np.array([-math.copysign(.65,bound[0]),-.28 if bound[1]>.54 else .10,0]))
            width=length*r.uniform(.30,.48)
            c=mix([42,67,36],[100,137,68],r.uniform(.15,.96))
            s.leaf(r,at,d,length,width,c,r.uniform(-.48,.48),r.uniform(-.17,.22))
    return s

def bleed(rgb,alpha):
    # Hidden pixels receive neighboring real foliage values, not black.
    c=rgb.astype(np.float32)*alpha[...,None];a=alpha.copy();levels=[(c,a)]
    while min(a.shape)>1:
        size=(max(1,a.shape[1]//2),max(1,a.shape[0]//2))
        c=np.stack([np.asarray(Image.fromarray(c[...,i]).resize(size,Image.Resampling.BOX)) for i in range(3)],axis=-1)
        a=np.asarray(Image.fromarray(a).resize(size,Image.Resampling.BOX))
        levels.append((c,a))
    c,a=levels[-1];out=c/np.maximum(a[...,None],1e-6)
    for c,a in reversed(levels[:-1]):
        size=(a.shape[1],a.shape[0])
        out=np.stack([np.asarray(Image.fromarray(out[...,i]).resize(size,Image.Resampling.BILINEAR)) for i in range(3)],axis=-1)
        k=np.clip(a*4,0,1)[...,None];out=out*(1-k)+c/np.maximum(a[...,None],1e-6)*k
    return np.clip(out,0,255).astype("uint8")

def main():
    ap=argparse.ArgumentParser();ap.add_argument("--out",type=Path,required=True);args=ap.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    c=np.zeros((CELL*2,CELL*2,4),np.uint8);n=np.zeros_like(c);cells={};stats={}
    for i in range(4):
        s=make(i);col,rel=s.photograph();margin=5
        for v in [col,rel]:v[:margin]=v[-margin:]=0;v[:,:margin]=v[:,-margin:]=0
        y=i//2*CELL;x=i%2*CELL;c[y:y+CELL,x:x+CELL]=col;n[y:y+CELL,x:x+CELL]=rel
        cells[f"m{i}"]=[x/(CELL*2),y/(CELL*2),.5,.5]
        alpha=col[...,3]/255.
        stats[f"m{i}"]={"leaf_count":len(s.leaves),"min_length_m":min(x["length_m"] for x in s.leaves),"max_length_m":max(x["length_m"] for x in s.leaves),"fill":float((alpha>CUT).mean()),"leaf_records":s.leaves}
    alpha=c[...,3].astype(np.float32)/255
    # Source alpha coverage compensation at the game's .4 cut.
    want=float((alpha>CUT).mean());keep=[];mips=[];a=alpha
    for level in range(8):
        ranked=np.sort(a.ravel())[::-1];at=ranked[min(len(ranked)-1,int(want*len(ranked)))]
        k=round(float(np.clip(CUT/max(float(at),1e-3),.6,4)),3);keep.append(k)
        mips.append(dict(level=level,raw=float((a>CUT).mean()),corrected=float((a*k>CUT).mean())))
        a=np.asarray(Image.fromarray(a).resize((max(1,a.shape[1]//2),max(1,a.shape[0]//2)),Image.Resampling.BOX))
    # Original atlas geometry and baked normals, plus premultiplied edge bleed.
    c[...,:3]=bleed(c[...,:3],alpha);n[...,:3]=bleed(n[...,:3],alpha)
    Image.fromarray(c,'RGBA').save(args.out/'casimbu_mid_color.webp',quality=92,alpha_quality=100,method=6,exact=True)
    Image.fromarray(n[...,:3],'RGB').save(args.out/'casimbu_mid_nt.webp',quality=92,method=6)
    page=dict(cells=cells,metres=[SIDE,SIDE],keep=keep,fill={k:v["fill"] for k,v in stats.items()},mips=mips,seed=SEED,stats=stats,source="Original procedural leaf geometry; no photographic inputs.")
    (args.out/'casimbu_mid.json').write_text(json.dumps(page,indent=1)+"\n")
    bg=Image.new('RGB',(1024,1024),(137,145,139));bg.paste(Image.fromarray(c,'RGBA'),(0,0),Image.fromarray(c,'RGBA'));bg.save(args.out/'atlas-preview.png')
    print(json.dumps({"alpha":want,"stats":{k:{x:v[x] for x in ["leaf_count","min_length_m","max_length_m","fill"]} for k,v in stats.items()},"mips":mips},indent=1))

if __name__=="__main__":main()
