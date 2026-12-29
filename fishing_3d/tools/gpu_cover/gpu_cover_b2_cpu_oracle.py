#!/usr/bin/env python3
"""B2 CPU-only oracle. No Godot imports/GPU calls. Tests packed worklist, group
offsets, raw bytes, command template update and camera/LOD contracts.
The shader's actual SPIR-V/GPU buffer execution is a separate integration gate.
"""
import collections
import math
import random
import struct

SEED = 975840
RNG = random.Random(SEED)
GROUP = struct.Struct("<8I20f")
WORK = struct.Struct("<2I")
VIEWS = struct.Struct("<52f")
assert GROUP.size == 112 and WORK.size == 8 and VIEWS.size == 208

def dot(a, b):
    return sum(x*y for x, y in zip(a, b))

def norm(a):
    return math.sqrt(dot(a,a))

def add(a,b):
    return tuple(x+y for x,y in zip(a,b))

def mul(a,s):
    return tuple(x*s for x in a)

def mat(a,x):
    return tuple(dot(row[:3],x)+row[3] for row in a)

def transpose_mul(a,n):
    return tuple(sum(n[j]*a[j][i] for j in range(3)) for i in range(3))

def vec(span=1.0):
    return tuple(RNG.uniform(-span,span) for _ in range(3))

def row_pose(rows,stride):
    raw=struct.pack("<12f",*(x for row in rows for x in row))
    # Keep arbitrary user custom/color bits, even unusual float representations.
    return raw+bytes(RNG.getrandbits(8) for _ in range((stride-12)*4))

def pose(raw):
    p=struct.unpack_from("<12f",raw)
    return (p[0:4],p[4:8],p[8:12])

def world_boxes(centers):
    ps=[]
    for cx,cy,cz in centers:
        ps+=((1.,0.,0.,cx+30.),(-1.,0.,0.,-cx+30.),
             (0.,1.,0.,cy+40.),(0.,-1.,0.,-cy+40.),
             (0.,0.,1.,cz+65.),(0.,0.,-1.,-cz+65.))
    return tuple(ps)

def route(root_world,eye,lod):
    if lod[2] <= .5:
        return True
    delta=tuple(a-b for a,b in zip(root_world,eye))
    d2=dot(delta,delta)
    lo,hi=lod[:2]
    return d2>=lo*lo and (hi<=0 or d2<hi*hi)

def unpack_group(buf,index):
    g=GROUP.unpack_from(buf,index*GROUP.size)
    return g[:4],g[4:8],(g[8:12],g[12:16],g[16:20]),g[20:24],g[24:28]

def local_planes(world,tile):
    origin=tuple(row[3] for row in tile)
    return [(transpose_mul(tile,p[:3]),p[3]-dot(p[:3],origin)) for p in world]

def compact_visibility(raw,tile,sphere,lod,group_mask,view_mask,eye,planes_tile):
    a=pose(raw)
    root_world=mat(tile,tuple(row[3] for row in a))
    if not route(root_world,eye,lod):
        return False
    mask=group_mask&view_mask&3
    if not mask:
        return True
    center=mat(a,sphere[:3])
    radius=sphere[3]
    for v in (0,1):
        if not (mask&(1<<v)):
            continue
        rejected=False
        for n,d in planes_tile[v*6:v*6+6]:
            extent=radius*norm(transpose_mul(a,n))
            sd=dot(n,center)-d
            eps=max(1e-4,1e-5*(abs(d)+dot(tuple(map(abs,n)),tuple(map(abs,center)))+extent))
            if sd>extent+eps:
                rejected=True
                break
        if not rejected:
            return True
    return False

# Independent support-point oracle in world space. For a plane, extremize
# within the author mesh sphere along A^T * tile^T * n, transform the resulting
# local point all the way to world, and compare its signed plane distance.
def oracle_visibility(raw,tile,sphere,lod,mask,view_mask,eye,world):
    a=pose(raw)
    root_world=mat(tile,tuple(row[3] for row in a))
    if not route(root_world,eye,lod):
        return False
    mask=mask&view_mask&3
    if not mask:
        return True
    for v in (0,1):
        if not (mask&(1<<v)):
            continue
        good=True
        for p in world[v*6:v*6+6]:
            n,d=p[:3],p[3]
            toward=transpose_mul(a,transpose_mul(tile,n))
            l=norm(toward)
            point=add(sphere[:3],mul(toward,-sphere[3]/l if l else 0.0))
            if dot(p[:3],mat(tile,mat(a,point))) > d+1e-8:
                good=False
                break
        if good:
            return True
    return False

def create():
    source=bytearray()
    groups=bytearray()
    work=[]
    dst_bytes=0
    command=bytearray()
    families=[]
    # Many unrelated arrangements, including empty and partially filled chunks.
    def group(rows,stride,tile,sphere,mask,lod,source_word=None):
        nonlocal dst_bytes
        if source_word is None:
            source_word=len(source)//4
            source.extend(b"".join(rows))
        surfaces=RNG.randrange(1,9)
        command_word=len(command)//4
        for s in range(surfaces):
            command.extend(struct.pack("<5I",31+s*7,0,s*3,0,0))
        idx=len(groups)//GROUP.size
        groups.extend(GROUP.pack(source_word,dst_bytes//4,len(rows),stride,
            command_word,surfaces,mask,len(rows),
            *(x for row in tile for x in row),*sphere,*lod))
        dst_bytes+=len(rows)*stride*4
        work.extend((idx,k) for k in range(0,len(rows),64))
        return idx,source_word
    for count in [0,1,2,63,64,65,127,128,129,511]+[RNG.randrange(1,350) for _ in range(55)]:
        stride=RNG.choice([12,16,20])
        tile=tuple((*vec(2),RNG.uniform(-100,100)) for _ in range(3))
        rows=[row_pose(tuple((*vec(3),RNG.uniform(-150,150)) for _ in range(3)),stride) for _ in range(count)]
        if count>1: rows[-1]=rows[0] # multiset equality, not mere set equality
        group(rows,stride,tile,(*vec(.5),RNG.uniform(.1,8)),RNG.choice([1,2,3]),(0,0,0,0))
    # Same immutable source range, distinct output ranges and commands, exact
    # half-open LOD family. Identity tile ensures exact thresholds are included.
    tile=((1.,0.,0.,0.),(0.,1.,0.,0.),(0.,0.,1.,0.))
    roots=[0.,26.99,27.,27.01,91.99,92.,92.01,199.]
    rows=[row_pose(((1.,0.,0.,x),(0.,1.,0.,0.),(0.,0.,1.,0.)),12) for x in roots]
    for _ in range(300):
        x,y,z=vec(110)
        rows.append(row_pose(((1.,0.,0.,x),(0.,1.,0.,y),(0.,0.,1.,z)),12))
    source_word=None
    for lod in ((0,27,1,0),(27,92,1,0),(92,0,1,0)):
        idx,source_word=group(rows,12,tile,(0,0,0,0.5),1,lod,source_word)
        families.append(idx)
    assert len(groups)%112==0
    return bytes(source),bytes(groups),work,bytes(command),dst_bytes,families

def emulate(src,groups,work,cmd0,dst_size,world,eye,view_mask):
    n=len(groups)//GROUP.size
    counts=[0]*n
    compact=bytearray(b"\x77"*dst_size)
    cmds=bytearray(cmd0)
    order=list(work)
    RNG.shuffle(order) # arbitrary workgroup execution order
    for idx,first in order:
        ranges,draw,tile,sphere,lod=unpack_group(groups,idx)
        soff,doff,count,stride=ranges
        _,_,batchmask,cap=draw
        planes_tile=local_planes(world,tile)
        selected=[]
        lanes=list(range(64))
        RNG.shuffle(lanes) # arbitrary shared atomic reservation order
        for lane in lanes:
            i=first+lane
            if i>=count: continue
            raw=src[(soff+i*stride)*4:(soff+(i+1)*stride)*4]
            if compact_visibility(raw,tile,sphere,lod,batchmask,view_mask,eye,planes_tile):
                selected.append(raw)
        start=counts[idx]
        counts[idx]+=len(selected)
        for j,raw in enumerate(selected):
            if start+j<cap:
                off=(doff+(start+j)*stride)*4
                compact[off:off+stride*4]=raw
    for idx in range(n):
        _,draw,_,_,_=unpack_group(groups,idx)
        offset,surfaces,_,cap=draw
        for s in range(surfaces):
            struct.pack_into("<I",cmds,(offset+s*5+1)*4,min(counts[idx],cap))
    return counts,compact,cmds

def main():
    src,groups,work,cmd0,dst_size,families=create()
    n=len(groups)//GROUP.size
    # Source groups can alias for immutable complete LOD family; disjoint
    # destination ranges and command templates are mandatory.
    destination_spans=[];command_spans=[];expected_work=[]
    for idx in range(n):
        rr,draw,tile,sphere,lod=unpack_group(groups,idx)
        soff,doff,count,stride=rr
        coff,surfaces,_,cap=draw
        assert stride in (12,16,20) and cap==count
        assert (soff+count*stride)*4<=len(src)
        destination_spans.append((doff,doff+cap*stride))
        command_spans.append((coff,coff+5*surfaces))
        expected_work.extend((idx,k) for k in range(0,count,64))
    assert expected_work==work
    assert all(a[1]<=b[0] for a,b in zip(destination_spans,destination_spans[1:]))
    assert all(a[1]<=b[0] for a,b in zip(command_spans,command_spans[1:]))
    references=0;conservative_extra=0;surfaces_checked=0;total_selected=[]
    for eye,world,mask in [
        ((0,0,0),world_boxes(((10,0,0),(-70,0,40))),3),
        ((20,0,10),world_boxes(((-30,0,25),(100,0,0))),1),
        ((0,0,0),world_boxes(((1000,0,0),(1000,0,0))),2),
        ((0,0,0),world_boxes(((0,0,0),(0,0,0))),0),
    ]:
        counts,compact,cmds=emulate(src,groups,work,cmd0,dst_size,world,eye,mask)
        total_selected.append(sum(counts))
        for idx in range(n):
            rr,draw,tile,sphere,lod=unpack_group(groups,idx)
            soff,doff,count,stride=rr
            coff,surfaces,bmask,cap=draw
            poses=[src[(soff+i*stride)*4:(soff+(i+1)*stride)*4] for i in range(count)]
            expected=[x for x in poses if oracle_visibility(x,tile,sphere,lod,bmask,mask,eye,world)]
            actual=[bytes(compact[(doff+i*stride)*4:(doff+(i+1)*stride)*4]) for i in range(counts[idx])]
            # Margin may conservatively retain a near-boundary extra; never
            # reject actual visibility. Exact raw bits, including duplicates.
            ac=collections.Counter(actual)
            ec=collections.Counter(expected)
            assert not ec-ac,(idx,mask)
            assert not ac-collections.Counter(poses),(idx,mask)
            references+=count
            conservative_extra+=len(actual)-len(expected)
            for s in range(surfaces):
                before=struct.unpack_from("<5I",cmd0,(coff+s*5)*4)
                after=struct.unpack_from("<5I",cmds,(coff+s*5)*4)
                assert after[1]==counts[idx] and before[:1]+before[2:]==after[:1]+after[2:]
                surfaces_checked+=1
        # A no-camera mask deliberately disables frustum culling but not LOD;
        # all source poses appear in exactly one of the complete LOD groups.
        if mask==0:
            assert sum(counts[i] for i in families)==unpack_group(groups,families[0])[0][2]
    route_rows=[]
    for x in [0.,26.99,27.,27.01,91.99,92.,92.01,1e6]:
        hit=[i for i,lod in enumerate(((0,27,1,0),(27,92,1,0),(92,0,1,0))) if route((x,0,0),(0,0,0),lod)]
        assert len(hit)==1
        route_rows.append((x,hit[0]))
    assert route_rows[2][1]==1 and route_rows[5][1]==2
    print("B2_CPU_ORACLE seed",SEED,"groups",n,"chunks",len(work),"source_bytes",len(src),"compact_bytes",dst_size,"command_bytes",len(cmd0))
    print("B2_CPU_ORACLE pose_view_checks",references,"false_negative=0 conservative_extra",conservative_extra,"surface_command_checks",surfaces_checked)
    print("B2_CPU_ORACLE selected_by_frame",total_selected,"routes",route_rows)
    print("B2_CPU_ORACLE PASS (CPU proxy only; GPU integration gate still required)")
if __name__=="__main__":
    main()
