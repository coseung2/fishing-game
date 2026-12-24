#!/usr/bin/env python3
"""Original procedural Spanish moss atlas + real grown bough anchors.
UF/IFAS EP485, EP107 and Florida Museum Flora (2025), Tillandsia usneoides:
pendant grey-green interconnected threads, fine scaled ~1.6 mm leaves.
No third-party textures/photos. Seed 17612025. Run separately from leaf bake.
"""
import json,math,random
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw
# Only the unmodified skeleton prefix is needed. Avoid importing the
# unrelated OpenCV photographic-bake dependency on generation hosts.
import ast
source=Path(__file__).with_name('grow.py')
tree=ast.parse(source.read_text(),filename=str(source))
prefix=[]
for node in tree.body:
    if isinstance(node,ast.ClassDef) and node.name=='Surface':break
    if isinstance(node,ast.ImportFrom) and node.module=='sprays':continue
    prefix.append(node)
scope={'__file__':str(source),'__name__':__name__}
exec(compile(ast.Module(body=prefix,type_ignores=[]),str(source),'exec'),scope)
skeleton,on,unit,SEEDS,Y,OUT=[scope[k] for k in ('skeleton','on','unit','SEEDS','Y','OUT')]
SEED=17612025
W,H=512,1024
rng=random.Random(SEED)
color=Image.new('RGBA',(2048,2048),(123,132,112,0))
relief=Image.new('RGB',(2048,2048),(128,128,180))
cells={}
for n in range(8):
    # SS=2: individual apparent thread widths 1–2mm across 0.56m,
    # narrow leaves, staggered forked tips and looped cross-connections.
    s=2; w,h=W*s,H*s
    a=Image.new('RGBA',(w,h),(123,132,112,0)); d=ImageDraw.Draw(a)
    q=Image.new('RGB',(w,h),(128,128,180)); nr=ImageDraw.Draw(q)
    lanes=5+n%3
    for lane in range(lanes):
        x0=(.25+.50*(lane+.5)/lanes)*w+rng.uniform(-.025,.025)*w
        for j in range(rng.randint(15,24)):
            x=x0+rng.gauss(0,.035*w); x=max(.16*w,min(.84*w,x))
            top=rng.uniform(.018,.11)*h; length=rng.uniform(.30,.85)*h
            if j%6==0:length=rng.uniform(.77,.88)*h
            length=min(length,.96*h-top)
            drift=rng.uniform(-.08,.08)*w; phase=rng.uniform(0,6.28)
            rgb=(rng.randint(112,143),rng.randint(121,151),rng.randint(102,129))
            pts=[]
            for k in range(50):
                t=k/49.; xx=x+drift*t+rng.uniform(-.003,.003)*w+(.015*math.sin(phase+t*15)+.009*math.sin(phase*2+t*31))*w*(.5+.5*t)
                xx=max(.12*w,min(.88*w,xx)); yy=top+t*length
                pts.append((xx,yy))
            for k in range(49):
                t=k/49
                width=max(1,round(s*rng.uniform(1.05,2.1)*(1-.35*t)))
                d.line(pts[k:k+2],fill=(*rgb,255),width=width)
                nr.line(pts[k:k+2],fill=(rng.randint(100,155),rng.randint(117,145),rng.randint(165,222)),width=width)
                if k%3==0:
                    xx,yy=pts[k]; sign=-1 if rng.random()<.5 else 1
                    tip=(max(.10*w,min(.90*w,xx+sign*rng.uniform(.009,.025)*w)),min(.97*h,yy+rng.uniform(.004,.012)*h))
                    d.line([(xx,yy),tip],fill=(*rgb,235),width=max(1,width-1))
                    nr.line([(xx,yy),tip],fill=(142,138,220),width=max(1,width-1))
            # Split free tip and intermittent tangled links, never frame edges.
            for k in (12,29,43):
                xx,yy=pts[k]; tip=(max(.10*w,min(.90*w,xx+rng.uniform(-.055,.055)*w)),min(.97*h,yy+rng.uniform(.035,.075)*h))
                mid=((xx+tip[0])/2+rng.uniform(-.012,.012)*w,(yy+tip[1])/2)
                d.line([(xx,yy),mid,tip],fill=(*rgb,240),width=s)
                nr.line([(xx,yy),mid,tip],fill=(138,125,195),width=s)
    x,y=(n%4)*W,(n//4)*H
    color.paste(a.resize((W,H),Image.Resampling.LANCZOS),(x,y))
    relief.paste(q.resize((W,H),Image.Resampling.LANCZOS),(x,y))
    cells[f'm{n}']=[x/2048,y/2048,.25,.5]
# RGB dilation through transparent margins prevents dark fringe on mip filtering.
arr=np.array(color); ar=arr[...,3]; rgb=arr[...,:3]; rgb[ar==0]=[123,132,112]; color=Image.fromarray(arr)
color.save(OUT/'moss_curtain_color.webp',lossless=True,method=5,exact=True)
relief.save(OUT/'moss_curtain_nt.webp',quality=88,method=5)
keep=[]; alpha=ar.astype(float)/255; want=float((alpha>.4).mean())
for lv in range(8):
    kth=np.sort(alpha.ravel())[-max(1,int(want*alpha.size))]
    keep.append(round(float(np.clip(.4/max(kth,.001),.7,8)),4))
    if alpha.shape[0]>1:alpha=alpha.reshape(alpha.shape[0]//2,2,alpha.shape[1]//2,2).mean((1,3))
book=json.loads((OUT/'sprays.json').read_text())
book['moss_curtain']={'near':{'cells':cells,'metres':[.56,1.38],'keep':keep,
'fill':{k:float((ar[int(v[1]*2048):int((v[1]+v[3])*2048),int(v[0]*2048):int((v[0]+v[2])*2048)]>102).mean()) for k,v in cells.items()}}}
poses={}
for name in SEEDS:
    t,oak=skeleton(name); r=random.Random(SEED+SEEDS[name])
    eligible=[b for b in t.wood if b.order==2 and abs(unit(b.q[-1]-b.q[0])[1])<.62 and max(b.r)>.035]
    r.shuffle(eligible)
    lo=max(1,math.ceil(len(eligible)*.40)); hi=min(len(eligible),max(lo,min(9,int(len(eligible)*.55))))
    nb=min(hi,max(lo,r.randint(lo,hi)))
    chosen=eligible[:nb]
    counts=[5]*nb
    remain=max(0,min(r.randint(32,48),nb*9)-sum(counts))
    while remain>0:
        cand=[i for i,c in enumerate(counts) if c<9]
        if not cand: break
        counts[r.choice(cand)]+=1; remain-=1
    groups=[]
    ci=0
    for bi,b in enumerate(chosen):
        run=max(float(np.sum(np.linalg.norm(np.diff(b.q,axis=0),axis=1))),.6)
        n=counts[bi]
        step=min(r.uniform(.25,.60),max(.25,run*.80/n))
        t=r.uniform(.08,.20)
        axis=unit(b.q[-1]-b.q[0])
        for j in range(n):
            if t>.93: break
            p=on(b.q,min(t,.93)); rad=float(on(b.r,min(t,.93)))
            if rad<.015 or rad>.070:
                t+=step*r.uniform(.85,1.15)/run; continue
            down=unit(-Y+axis*np.dot(Y,axis)); down=unit(down - axis*np.dot(down,axis)) if abs(np.dot(down,axis))>.99 else down
            top=p+down*rad*.70
            groups.append({'host':b.id,'t':round(min(t,.93),6),'top':np.round(top,6).tolist(),'centre':np.round(p,6).tolist(),'radius':round(rad,6),'axis':np.round(axis,6).tolist(),
              'length':round(r.triangular(.5,2.2,1.3),4),'width':round(r.uniform(.22,.42),4),'angle':round(r.uniform(0,6.28),4),'own':round((ci*.61803399+.113)%1.,6),'seed':r.randrange(1,1000000)})
            ci+=1
            t+=step*r.uniform(.85,1.15)/run
    poses[name]={'eligible':len(eligible),'chosen':len(chosen),'groups':groups}
book['moss_curtain']['hosts']=poses
# Atomic replacement only: source tree is a hardlinked checkout.
tmp=OUT/'sprays.json.new'; tmp.write_text(json.dumps(book,indent=1)+'\n');tmp.replace(OUT/'sprays.json')
print('moss curtain',book['moss_curtain']['near'],{k:(v['eligible'],v['chosen']) for k,v in poses.items()})
