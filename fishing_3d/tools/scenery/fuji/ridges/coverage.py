"""Geometry/alpha ROI approximation of opposite-bank terrain only, not screenshot.
Input from CoverageExport.gd; overlays both source/current stand and 3-layer
augmentation on actual catchment depth. No near scene occluders, wind, pruning,
weather, mip alpha-to-coverage, actual GPU or reflection UI. 640x360 fixed cameras.
"""
import argparse, ctypes as C, json, pathlib, subprocess, tempfile
import numpy as np
from PIL import Image, ImageDraw

W,H,TS=640,360,512
def projected(tris,pose):
    p=np.asarray(pose,np.float32)
    q=(tris[:,:,:3]-p[3])@p[:3].T
    z=-q[:,:,2]; iz=np.divide(1,z,out=np.zeros_like(z),where=z>1.)
    f=H*.5/np.tan(np.deg2rad(35.))
    ans=np.empty(tris.shape,np.float32)
    ans[:,:,0]=W*.5+q[:,:,0]*f*iz
    ans[:,:,1]=H*.5-q[:,:,1]*f*iz
    ans[:,:,2]=iz;ans[:,:,3:]=tris[:,:,3:];return ans
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("data",type=pathlib.Path)
    ap.add_argument("--project",type=pathlib.Path,default=pathlib.Path("."))
    ap.add_argument("--output",type=pathlib.Path,required=True)
    a=ap.parse_args(); d=json.loads(a.data.read_text())
    a.output.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        so=pathlib.Path(tmp)/"raster.so"
        subprocess.run(["g++","-std=c++17","-O3","-shared","-fPIC",str(pathlib.Path(__file__).with_name("coverage_raster.cpp")),"-o",str(so)],check=True)
        raster=C.CDLL(str(so)).raster
        raster.argtypes=[C.c_int,C.c_int,C.c_int]+[C.c_void_p]*4+[C.c_int]+[C.c_void_p]*5+[C.c_int]
        raw=np.asarray(d["terrain"],np.float32)
        idx=np.asarray(d["terrain_idx"],np.int32).reshape(-1,3)
        terrain=np.zeros((len(idx),3,5),np.float32);terrain[:,:,:3]=raw[idx,:3]
        midpoint=raw[idx].mean(axis=1)
        # Opposite bank land between first dry shore and 35m inland; not
        # sky/summit/water. First terrain depth determines visible denominator.
        tlabel=((midpoint[:,2]<-90)&(midpoint[:,1]>.45)&(midpoint[:,3]>=0)&(midpoint[:,3]<=35)).astype(np.int32)
        tmats=np.full(len(idx),-1,np.int32)
        maps=[]; meshes={}
        for k,m in d["meshes"].items():
            name,lod=k.split(":")
            path=a.project/"assets/photoreal/trees"/f"{name}_l{lod}_color.webp"
            tex=np.asarray(Image.open(path).convert("RGBA").getchannel("A").resize((TS,TS),Image.Resampling.BILINEAR),np.uint8)
            matid=len(maps);maps.append(tex);parts=[]
            for s in m["surfaces"]:
                parts.append((np.asarray(s["v"],np.float32)[np.asarray(s["i"],np.int32).reshape(-1,3)],-1 if s["bark"] else matid))
            meshes[k]=(parts,m["height"])
        alpha=np.ascontiguousarray(maps,np.uint8)
        def trees(rows):
            vv=[];mm=[];ll=[]
            for row in rows:
                parts,h=meshes[row["mesh"]]
                p=np.asarray(row["pose"],np.float32)
                for tri,mat in parts:
                    out=tri.copy()
                    out[:,:,:3]=tri[:,:,:3]@p[:3]/h+p[3]
                    vv.append(out);mm.append(np.full(len(tri),mat,np.int32));ll.append(np.full(len(tri),2+row["layer"],np.int32))
            return np.concatenate(vv),np.concatenate(ll),np.concatenate(mm)
        before=trees(d["base"]);after_extra=trees(d["added"])
        report={}
        classes={}
        for layer in [1,2,3]:
            rows=[q for q in d["added"] if q["layer"]==layer]
            hh=[np.linalg.norm(q["pose"][1]) for q in rows]
            ss=[q["shore"] for q in rows]
            classes[str(layer)]={"count":len(rows),"height_minmax":[round(min(hh),4),round(max(hh),4)],"shore_minmax":[round(min(ss),4),round(max(ss),4)],"shore_median":round(float(np.median(ss)),4)}
        print("LAYER_RANGES",classes)
        def call(v,l,m,dep,vis,layer,td,mask,phase):
            v=np.ascontiguousarray(v);l=np.ascontiguousarray(l);m=np.ascontiguousarray(m)
            raster(W,H,len(v),v.ctypes.data,l.ctypes.data,m.ctypes.data,alpha.ctypes.data,TS,dep.ctypes.data,vis.ctypes.data,layer.ctypes.data,td.ctypes.data,mask.ctypes.data,phase)
        for name,cam in d["views"].items():
            td=np.zeros((H,W),np.float32);mask=np.zeros((H,W),np.uint8);bits=np.zeros_like(mask)
            call(projected(terrain,cam),tlabel,tmats,td,mask,bits,td,mask,0)
            roi=mask==1;total=int(roi.sum())
            dep=td.copy();vis=mask.copy();bits[:]=0
            call(projected(before[0],cam),before[1],before[2],dep,vis,bits,td,mask,1)
            old=int((roi & (vis>=2)).sum())
            pre=np.full((H,W,3),24,np.uint8)
            pre[roi]=[184,110,62]
            pre[roi & (vis>=2)]=[43,120,64]
            Image.fromarray(pre).save(a.output/f"{name}_before_geometry_roi.png")
            call(projected(after_extra[0],cam),after_extra[1],after_extra[2],dep,vis,bits,td,mask,1)
            new=int((roi & (vis>=2)).sum())
            layer_counts=[int((roi & ((bits & (1<<i))!=0)).sum()) for i in [1,2,3]]
            two=int((roi & (np.unpackbits((bits>>1)[...,None],axis=2).sum(axis=2)>=2)).sum())
            result={"roi":total,"before":old,"after":new,"before_pct":round(old*100/total,2) if total else None,"after_pct":round(new*100/total,2) if total else None,"three_layer_projection_pixels":layer_counts,"two_or_more_added_layers":two}
            result["thirds_pct"]=[]
            for l,r in [(0,W//3),(W//3,2*W//3+1),(2*W//3+1,W)]:
                n=int(roi[:,l:r].sum())
                b=int((roi[:,l:r] & (vis[:,l:r]>=2)).sum())
                result["thirds_pct"].append(round(100*b/n,2) if n else None)
            report[name]=result
            # Color-coded evidence, not a fake screenshot; grey non-ROI,
            # orange exposed terrain, green covered by existing tree, cyan/
            # violet/yellow new depth layers.
            rgb=np.full((H,W,3),24,np.uint8)
            rgb[roi]=[184,110,62]
            for label,color in [(2,[43,120,64]),(3,[45,203,191]),(4,[172,103,220]),(5,[255,216,85])]:rgb[roi & (vis==label)]=color
            Image.fromarray(rgb).save(a.output/f"{name}_geometry_roi.png")
            print(name,result)
        order=[k for k in ["spawn_front","spawn_left","spawn_right","ridge_reflection","bridge_approach","jetty_shallows","maple_root","pine_root","stone_lantern"] if report[k]["roi"]]
        sheet=Image.new("RGB",(1280,65+((len(order)+1)//2)*200),(16,16,18))
        draw=ImageDraw.Draw(sheet)
        draw.text((16,10),"FUJI | CPU geometry + alpha depth masks | 640x360 | not RTX",fill="white")
        draw.text((16,31),"orange = exposed bank; green = existing trees; cyan / purple / yellow = added depth strata",fill="white")
        for n,k in enumerate(order):
            x=(n%2)*640;y=65+(n//2)*200
            sheet.paste(Image.open(a.output/f"{k}_before_geometry_roi.png").resize((320,180)),(x,y))
            sheet.paste(Image.open(a.output/f"{k}_geometry_roi.png").resize((320,180)),(x+320,y))
            v=report[k]
            draw.text((x+8,y+181),f"{k}  {v['before_pct']}% -> {v['after_pct']}% (L / R)",fill="white")
        sheet.save(a.output/"comparison_sheet.png")
        (a.output/"coverage.json").write_text(json.dumps({"layers":d["layers"],"low_roots":d.get("low_count",0),"layer_ranges":classes,"base_roots":len(d["base"]),"extra_roots":len(d["added"]),"base_tris":len(before[0]),"extra_tris":len(after_extra[0]),"views":report},indent=2))
if __name__=="__main__":main()
