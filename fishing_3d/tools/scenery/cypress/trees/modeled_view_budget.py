"""Independent reproduction of the pinned StandBudget Godot candidate bounds; not frame timing.
Input: ModeledStandTrial --bounds dump + repository's locked camera JSON. No game runtime writes.
"""
import argparse, json, math
from pathlib import Path

def dot(a,b):
    return sum(x*y for x,y in zip(a,b))
def cross(a,b):
    x,y,z=a; X,Y,Z=b
    return [y*Z-z*Y,z*X-x*Z,x*Y-y*X]
def sub(a,b):
    return [x-y for x,y in zip(a,b)]
def addmul(a,sa,b,sb):
    return [x*sa+y*sb for x,y in zip(a,b)]
def evaluate(views, batches):
    result={}
    for label,(at,rot) in views.items():
        counts={'main':0,'mirror':0,'shadow_72m':0,'main_draws':0,'mirror_draws':0}
        for mirror in [False,True]:
            pitch,yaw=map(math.radians,rot[:2])
            f=[-math.sin(yaw)*math.cos(pitch),math.sin(pitch)*(-1 if mirror else 1),-math.cos(yaw)*math.cos(pitch)]
            r=[math.cos(yaw),0,-math.sin(yaw)];u=cross(r,f)
            vf=math.tan(math.radians(35));hf=vf*16/9
            planes=[f,addmul(f,hf,r,1),addmul(f,hf,r,-1),addmul(f,vf,u,1),addmul(f,vf,u,-1)]
            eye=at[:];eye[1]*= -1 if mirror else 1
            for c,e,tri,start,end,layer,role,surfaces in batches:
                d=sub(c,eye);dist=math.sqrt(dot(d,d))
                if role=='shade':
                    if not mirror and dist<end and math.sqrt(sum(max(abs(q)-pad,0)**2 for q,pad in zip(d,e)))<=72:
                        counts['shadow_72m']+=tri
                    continue
                if mirror and not (layer&1):continue
                if dist<start or (end>0 and dist>end):continue
                if any(dot(p,d)+sum(abs(k)*v for k,v in zip(p,e))<0 for p in planes):continue
                key='mirror' if mirror else 'main'
                counts[key]+=tri;counts[key+'_draws']+=surfaces
        result[label]=counts
    return result
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('view_json',type=Path);parser.add_argument('bounds',type=Path);parser.add_argument('result',type=Path)
    a=parser.parse_args();v=evaluate(json.loads(a.view_json.read_text()),json.loads(a.bounds.read_text()))
    a.result.write_text(json.dumps({'method':'CPU conservative submission from actual Godot mm bounds and ranges; not timing or screen-tested visibility','views':v,'max':{k:max(x[k] for x in v.values()) for k in next(iter(v.values()))}},indent=2)+'\n')
