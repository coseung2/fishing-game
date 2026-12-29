#!/usr/bin/env python3
"""B3 CPU-only audit for merged main-view ScanTree families.

Source #415: 0ed13782e15e478fb80457c3736b56789187ad5c
This does not import Godot or execute the GPU. It proves the translation-only
world row contract, whole-family grouping, exclusive 27/60 selection, raw
record multisets, and conservative merged bounds. It is not a visual/p95 gate.

The fallback four-mesh 27/92 species deliberately remains untouched.
"""
import collections
import math
import random
import struct

RNG = random.Random(415)
BOUNDARIES = ((0.0,27.0),(27.0,60.0),(60.0,math.inf))
IDENTITY = ((1.,0.,0.),(0.,1.,0.),(0.,0.,1.))

def f32(x):
    return struct.unpack("<f",struct.pack("<f",x))[0]
def dot(a,b):
    return sum(x*y for x,y in zip(a,b))
def norm(a):
    return math.sqrt(dot(a,a))
def vec(scale):
    return tuple(RNG.uniform(-scale,scale) for _ in range(3))
def mat(a,x):
    return tuple(dot(row[:3],x)+row[3] for row in a)
def parse(raw):
    x=struct.unpack_from("<12f",raw)
    return x[:4],x[4:8],x[8:12]

def raw_record(basis,root,stride=12):
    data=struct.pack("<12f",*(x for i,row in enumerate(basis) for x in (*row,root[i])))
    return data+bytes(RNG.randrange(256) for _ in range((stride-12)*4))

def world_record(raw,tile):
    # Exact MultiMesh row-major basis bits and any extra payload remain intact.
    out=bytearray(raw)
    for axis,index in enumerate((3,7,11)):
        local=struct.unpack_from("<f",raw,index*4)[0]
        struct.pack_into("<f",out,index*4,f32(tile[axis]+local))
    return bytes(out)

def old_world_matrix(raw,tile):
    # Independently model the original GPU node translation * tile-local pose.
    # Existing main-tree node basis and world parent are identity. No arbitrary
    # matrix regrouping, which can change world-space wind/root hashes.
    old=parse(raw)
    result=[]
    for axis in range(3):
        result.extend((old[axis][0],old[axis][1],old[axis][2],
                       f32(f32(tile[axis])+old[axis][3])))
    return struct.pack("<12f",*result)

def complete_family(cell):
    # Production uses real Node/RID references, not names, counts or mesh
    # geometry similarity. This fixture models them as exact unique IDs.
    if not cell["identity_parent"] or not cell["translation_only"]:
        return False
    if cell["ranges"]!=BOUNDARIES or len(cell["levels"])!=3:
        return False
    if cell["stride"] not in (12,16,20):
        return False
    streams=cell["levels"]
    if not streams[0] or streams[0]!=streams[1] or streams[0]!=streams[2]:
        return False
    return len(cell["state"])==3 and all(s[0]==4 and s[1]=="OFF" for s in cell["state"])

def family_key(cell):
    # Full three tiers (mesh RID, effective material RIDs, render state) and
    # stride. Include actual original LOD threshold contract as a family key.
    # Keep level in destination key even if two tier mesh RIDs are identical.
    return cell["mesh"],cell["material"],cell["state"],cell["stride"],cell["ranges"]

def lod_index(root,eye):
    dsq=sum((a-b)**2 for a,b in zip(root,eye))
    matches=[i for i,(lo,hi) in enumerate(BOUNDARIES) if dsq>=lo*lo and dsq<hi*hi]
    assert len(matches)==1
    return matches[0]

def aabb_for_sphere(records,center,radius):
    lo=[math.inf]*3
    hi=[-math.inf]*3
    for raw in records:
        a=parse(raw)
        pos=mat(a,center)
        for j in range(3):
            extent=radius*norm(a[j][:3])
            lo[j]=min(lo[j],pos[j]-extent)
            hi[j]=max(hi[j],pos[j]+extent)
    # Device/Godot float-packed AABB endpoints must not round inward.
    pad=max(.001,2e-6*max(map(abs,lo+hi)))
    return tuple(f32(v-pad) for v in lo),tuple(f32(v+pad) for v in hi)

def sample_sphere(radius):
    direction=vec(1)
    length=norm(direction)
    return tuple(x*radius/max(length,1e-12) for x in direction)

def in_frustum_packed(raw,center,radius,planes):
    a=parse(raw);p=mat(a,center)
    for n,d in planes:
        support=radius*norm(tuple(sum(n[j]*a[j][i] for j in range(3)) for i in range(3)))
        sd=dot(n,p)-d
        eps=max(1e-4,1e-5*(abs(d)+dot(tuple(map(abs,n)),tuple(map(abs,p)))+support))
        if sd>support+eps:return False
    return True

def in_frustum_oracle(raw,center,radius,planes):
    a=parse(raw)
    for n,d in planes:
        local_dir=tuple(sum(a[j][i]*n[j] for j in range(3)) for i in range(3))
        length=norm(local_dir)
        point=tuple(x-y*radius/max(length,1e-12) for x,y in zip(center,local_dir))
        if dot(n,mat(a,point))>d+1e-10:return False
    return True

def fixture():
    cells=[]
    # Two real-like finer species, one identical geometry but distinct material
    # state variant. Cell count large; one source family per exact key.
    for k in range(3):
        for i in range(37):
            tile=tuple(f32(x) for x in (20*(i%7)-60, RNG.uniform(-4,6),20*(i//7)-40))
            stride=12 if k!=2 else 20
            rows=[]
            for _ in range(11+i%17):
                ang=RNG.uniform(-math.pi,math.pi)
                sx,sy,sz=(RNG.uniform(.45,2.5) for _ in range(3))
                b=((math.cos(ang)*sx,0.,math.sin(ang)*sz),(0.,sy,0.),
                   (-math.sin(ang)*sx,0.,math.cos(ang)*sz))
                rows.append(raw_record(b,vec(10),stride))
            rows.append(rows[0]) # intentional duplicate (multiset preservation)
            key=0 if k==2 else k
            cell={"mesh":tuple((key,level) for level in range(3)),
                  "material":tuple((k,level,"leaf","bark") for level in range(3)),
                  "state":tuple((4,"OFF","static",1.,False,0.,True) for _ in range(3)),
                  "ranges":BOUNDARIES,"stride":stride,"tile":tile,
                  "levels":[tuple(rows)]*3,"identity_parent":True,"translation_only":True}
            cells.append(cell)
    # Add one globally distant outlier to force a giant renderer AABB.
    far=cells[0].copy();far["tile"]=(1_000_000.,-150.,-800_000.)
    cells.append(far)
    # Complete but fallback species with old 27/92 must not be silently retiered.
    cells.append({**cells[0],"ranges":((0.,27.),(27.,92.),(92.,math.inf))})
    # Entire family stays source-visible if any level is missing or differs.
    cells.append({**cells[0],"levels":cells[0]["levels"][:2]})
    altered=list(cells[0]["levels"]);altered[2]=altered[2][:-1]
    cells.append({**cells[0],"levels":altered})
    # Guard nonidentity map/child transforms and shadow/non-main groups.
    cells.append({**cells[0],"translation_only":False})
    cells.append({**cells[0],"identity_parent":False})
    cells.append({**cells[0],"state":((1,"OFF"),)*3})
    cells.append({**cells[0],"state":((4,"SHADOWS_ONLY"),)*3})
    # Different render setting must not be merged into an otherwise same key.
    cells.append({**cells[0],"state":((4,"OFF","dynamic",2.,False,0.,True),)*3})
    return cells

def test_wind_bound():
    # From #415 TreeScan/TreeBark + Wind.gdshaderinc:
    # |ring|<=1.1, g<=1.55, |lean|<=3.265, |acrosscomponent|<=1.061.
    # The bound is a sum of horizontal + downward push^2 + bough + shiver.
    # Bark flare precedes wind and can add <=2.1*flare*hypot(absX,absZ) in mesh-local xz.
    for _ in range(10000):
        g=RNG.uniform(0,1.55);ring=RNG.uniform(-1.1,1.1);across=RNG.uniform(-1,1)
        gain=RNG.uniform(.62,1.45);gust=RNG.uniform(0,1)
        height=RNG.uniform(.1,30);bend=RNG.uniform(0,.1);stiff=5.
        lean=.14+g*(.85+.95*ring)+.17*ring
        cross=across*(.1+.62*g)
        actual=math.hypot(lean,cross)*gain*gust*height*bend/stiff
        upper=math.hypot(3.265,1.061)*1.45*gust*height*abs(bend)/stiff
        assert actual<=upper+1e-12
        flare=RNG.uniform(0,1);ridge=RNG.random();trunk=RNG.random();up=RNG.uniform(0,15)
        m=1.+flare*trunk*(math.exp(-up/.42)*.35+math.exp(-up/.15)*(.25+1.5*ridge))
        assert m<=1.+2.1*flare+1e-12

def main():
    cells=fixture()
    source_nodes=0;rejected=0;merged=collections.defaultdict(list)
    expected=collections.defaultdict(collections.Counter)
    raw_world_checks=0
    for cell in cells:
        if not complete_family(cell):
            rejected+=1
            continue
        source_nodes+=3
        key=family_key(cell)
        # World records only once per family, reused read-only by three LOD
        # outputs, with disjoint capacity/counter/command ranges.
        for old in cell["levels"][0]:
            rec=world_record(old,cell["tile"])
            assert rec[:48]==old_world_matrix(old,cell["tile"])
            assert rec[48:]==old[48:]
            for i in range(12):
                if i not in (3,7,11):
                    assert rec[i*4:i*4+4]==old[i*4:i*4+4]
            merged[key].append(rec)
            expected[key][rec]+=1
            raw_world_checks+=1
    assert rejected==7
    assert len(merged)==4 # exact material/state splits
    for key,rows in merged.items():assert collections.Counter(rows)==expected[key]
    dest_groups=len(merged)*3
    poses=0;lod_checks=0;frustum_checks=0;bounds_checks=0
    threshold_rows=[]
    for d in [0,26.999,27,27.001,59.999,60,60.001,1_000_000]:
        which=lod_index((d,0,0),(0,0,0));threshold_rows.append((d,which))
    assert threshold_rows[2][1]==1 and threshold_rows[5][1]==2
    for (key,rows) in merged.items():
        poses+=len(rows)
        # Example mesh-local sphere includes the separately verified wind and
        # bark flare envelope; actual radius must be recomputed per real tier.
        center=(.1,2.4,-.2);radius=6.75
        lo,hi=aabb_for_sphere(rows,center,radius)
        for raw in rows:
            # Independent extreme support point in each world direction and
            # random local sphere points must lie inside the packed float AABB.
            a=parse(raw)
            for axis in range(3):
                direction=a[axis][:3];l=norm(direction)
                for sign in (-1,1):
                    point=tuple(q+sign*r*radius/max(l,1e-12) for q,r in zip(center,direction))
                    w=mat(a,point)
                    assert all(lo[j]<=w[j]<=hi[j] for j in range(3))
                    bounds_checks+=1
            for _ in range(3):
                w=mat(a,tuple(x+y for x,y in zip(center,sample_sphere(radius))))
                assert all(lo[j]<=w[j]<=hi[j] for j in range(3))
                bounds_checks+=1
        for eye in [(0.,0.,0.),(27.,3.,60.),(-75.,2.,120.),(1_000_000.,-150.,-800_000.)]:
            packs=[[] for _ in range(3)]
            before=collections.Counter(rows)
            # Atomic append may reorder. Counts/raw multiset must not change.
            visit=rows[:];RNG.shuffle(visit)
            for rec in visit:
                root=tuple(row[3] for row in parse(rec));idx=lod_index(root,eye)
                packs[idx].append(rec)
                lod_checks+=1
            assert sum((collections.Counter(p) for p in packs),collections.Counter())==before
            # Main-only frustum (box planes here) with independent exact-support
            # oracle; no reflection/shadow mutation or membership.
            planes=[((1.,0.,0.),eye[0]+40),((-1.,0.,0.),40-eye[0]),
                ((0.,1.,0.),eye[1]+40),((0.,-1.,0.),40-eye[1]),
                ((0.,0.,1.),eye[2]+70),((0.,0.,-1.),70-eye[2])]
            for pack in packs:
                for raw in pack:
                    want=in_frustum_oracle(raw,center,radius,planes)
                    got=in_frustum_packed(raw,center,radius,planes)
                    assert not want or got
                    frustum_checks+=1
    test_wind_bound()
    print("B3_CPU_ORACLE source_cells",len(cells),"untouched",rejected,"source_main_nodes",source_nodes,"merged_dest_groups",dest_groups)
    print("B3_CPU_ORACLE unique_family_keys",len(merged),"canonical_records",poses,"bitwise_world",raw_world_checks,
          "lod_checks",lod_checks,"frustum_checks",frustum_checks,"giant_aabb_checks",bounds_checks,"wind_flare_checks",10000)
    print("B3_CPU_ORACLE thresholds",threshold_rows,"fallback27/92 untouched, duplicates preserved, no false negative")
    print("B3_CPU_ORACLE PASS CPU-only; exact stock renderer/p95 and alpha order visual gate still required")
if __name__=="__main__": main()
