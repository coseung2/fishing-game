#!/usr/bin/env python3
"""Validate the delivered Y-up GLB; optional exact-pinned-generator baseline.

python3 validate_weathered_tetrapod.py weathered.glb --baseline reconstructed.glb
Uses only Python stdlib, no external loads. Blender topology and Godot import
are separately recorded in verification/.
"""
import argparse, hashlib, json, math, pathlib, struct, collections
P = argparse.ArgumentParser()
P.add_argument("glb", type=pathlib.Path)
P.add_argument("--baseline", type=pathlib.Path)
P.add_argument("--out", type=pathlib.Path)
args=P.parse_args()
DIRS=[(0,1,0),(.943,-.333,0),(-.471,-.333,.816),(-.471,-.333,-.816)]
DIRS=[tuple(x/math.sqrt(sum(y*y for y in d)) for x in d) for d in DIRS]
BUDGET={"near":6000,"mid":1800,"far":560}
def parse(path):
    raw=path.read_bytes();magic,version,length=struct.unpack_from("<4sII",raw)
    assert (magic,version,length)==(b"glTF",2,len(raw))
    off=12; chunks={}
    while off<len(raw):
        ln,kind=struct.unpack_from("<I4s",raw,off);off+=8
        chunks[kind]=raw[off:off+ln];off+=ln
    return raw,json.loads(chunks[b"JSON"]),chunks[b"BIN\0"]
def accessor(j,b,i):
    a=j["accessors"][i];view=j["bufferViews"][a["bufferView"]]
    code={5120:"b",5121:"B",5122:"h",5123:"H",5125:"I",5126:"f"}[a["componentType"]]
    width={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    fmt="<"+code*width;size=struct.calcsize(fmt)
    stride=view.get("byteStride",size);start=view.get("byteOffset",0)+a.get("byteOffset",0)
    data=[struct.unpack_from(fmt,b,start+stride*k) for k in range(a["count"])]
    if a.get("normalized"):
        m={5120:127,5121:255,5122:32767,5123:65535}[a["componentType"]]
        data=[tuple(max(-1.,x/m) for x in row) for row in data]
    return data
def metrics(path, strict):
    raw,j,b=parse(path);out={}
    assert len(j.get("materials",[]))<=3
    for node in j["nodes"]:
        if "mesh" not in node:continue
        name=node["name"];p=j["meshes"][node["mesh"]]["primitives"]
        if strict: assert len(p)==1,name
        v=[];colors=[];triangles=0;edges=collections.Counter()
        for prim in p:
            assert prim.get("mode",4)==4
            pos=accessor(j,b,prim["attributes"]["POSITION"]);base=len(v);v+=pos
            idx=[x[0]+base for x in accessor(j,b,prim["indices"])] if "indices" in prim else list(range(base,len(v)))
            assert len(idx)%3==0
            triangles+=len(idx)//3
            for i in range(0,len(idx),3):
                face=idx[i:i+3];assert len(set(face))==3,name
                for k in range(3):edges[tuple(sorted((face[k],face[(k+1)%3])))]+=1
            if "COLOR_0" in prim["attributes"]:colors+=accessor(j,b,prim["attributes"]["COLOR_0"])
        lo=[min(x[k] for x in v) for k in range(3)];hi=[max(x[k] for x in v) for k in range(3)]
        ext=[hi[k]-lo[k] for k in range(3)]
        tips=[max(sum(p[i]*d[i] for i in range(3)) for p in v) for d in DIRS]
        mincol=[min(x[i] for x in colors) for i in range(4)] if colors and len(colors[0])==4 else []
        maxcol=[max(x[i] for x in colors) for i in range(4)] if colors and len(colors[0])==4 else []
        e2=sum(n!=2 for n in edges.values())
        if strict:
            lod=name.rsplit("_",1)[-1];assert lod in BUDGET
            assert triangles<=BUDGET[lod] and triangles>0, name
            assert node.get("translation",[0,0,0])==[0,0,0],name
            assert node.get("rotation",[0,0,0,1])==[0,0,0,1],name
            assert node.get("scale",[1,1,1])==[1,1,1],name
            assert "matrix" not in node, name
            assert e2==0, (name,e2)
            assert len(colors)==len(v) and len(mincol)==4 and maxcol[3]-mincol[3]>.1, name
            assert mincol[1]<.85 and mincol[2]<.2,name
            assert all(1.105<=x<=1.135 for x in tips),name
        out[name]={"triangles":triangles,"vertices":len(v),"min":lo,"max":hi,"size":ext,
                   "four_support_tips_m":tips,"edges_not_shared_twice":e2,
                   "vertex_color_min":mincol,"vertex_color_max":maxcol,
                   "geometry_sha256":hashlib.sha256(b"".join(struct.pack("<fff",*q) for q in v)).hexdigest()}
    return {"file":path.name,"size_bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),
            "materials":len(j.get("materials",[])),"meshes":out}
report=metrics(args.glb,True);meshes=report["meshes"]
assert set(meshes)=={f"weathered_{v}_{lod}" for v in range(3) for lod in BUDGET},list(meshes)
assert len({meshes[f"weathered_{v}_near"]["geometry_sha256"] for v in range(3)})==3
if args.baseline:
    base=metrics(args.baseline,False);report["baseline_reconstructed"]=base
    comp={}
    for v in range(3):
        original=base["meshes"][f"tetrapod_{v}_near"]
        for lod in BUDGET:
            key=f"weathered_{v}_{lod}";m=meshes[key]
            maxdim=max(abs(a-b) for a,b in zip(original["size"],m["size"]))
            maxpct=max(abs(a-b)/a*100 for a,b in zip(original["size"],m["size"]))
            ext=max(abs(a-b) for a,b in zip(original["min"]+original["max"],m["min"]+m["max"]))
            max_tip=max(abs(a-b) for a,b in zip(original["four_support_tips_m"],m["four_support_tips_m"]))
            assert maxpct<2.0 and ext<.035 and max_tip<.025,(key,maxpct,ext,max_tip)
            comp[key]={"max_dimension_delta_mm":maxdim*1000,
                       "max_dimension_delta_percent":maxpct,
                       "max_extremity_delta_mm":ext*1000,
                       "max_support_tip_delta_mm":max_tip*1000}
    report["comparison_to_corresponding_rebuilt_near"]=comp
report["status"]="PASS"
if args.out:args.out.write_text(json.dumps(report,indent=2),encoding="utf-8")
print("GLB_OK",report["sha256"],len(meshes),"meshes",report["materials"],"embedded materials")
