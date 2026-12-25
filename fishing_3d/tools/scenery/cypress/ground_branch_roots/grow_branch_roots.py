#!/usr/bin/env python3
"""Blender 4.3.2 offline, NumPy/SciPy included. Ground-root shape data in Godot Y-up metres.
blender -b -t 2 --python-exit-code 1 -P grow_branch_roots.py -- [asset dir]
"""
import bpy,bmesh,sys,math,json,struct
from pathlib import Path
import numpy as np
from scipy.interpolate import PchipInterpolator
BASE='e661477d86af2d7b22bcf16be06f7681623d0136'
HERE=Path(__file__).resolve().parent
OUT=Path(sys.argv[sys.argv.index('--')+1]) if '--' in sys.argv else HERE.parents[3]/'assets/photoreal/cypress/ground_branch_roots'
# x,z, full width, dorsal y, ventral y. The initial heel sits inside the bole.
# End stations close below datum, with a .05m penultimate cross section.
SHAPES=[
('fan finger', [[(-.27,.00,.30,.115,-.17),(-.05,.015,.30,.129,-.175),(.22,.055,.25,.101,-.155),(.49,.19,.19,.084,-.13),(.75,.23,.153,.064,-.116),(1.02,.12,.13,.080,-.092),(1.30,.005,.11,.059,-.095),(1.55,-.035,.082,.049,-.09),(1.79,.02,.050,-.012,-.09),(1.88,.04,.0,-.08,-.08)],
[(.46,.18,.14,.065,-.13),(.66,.034,.122,.073,-.115),(.85,-.18,.095,.065,-.10),(1.08,-.36,.071,.035,-.09),(1.26,-.45,.05,-.018,-.095),(1.34,-.47,0,-.075,-.075)]]),
('forked elbow', [[(-.28,.00,.335,.142,-.2),(-.045,-.025,.32,.137,-.175),(.26,-.13,.28,.123,-.165),(.57,-.30,.22,.102,-.14),(.90,-.28,.168,.063,-.125),(1.17,-.14,.135,.09,-.104),(1.49,.06,.109,.07,-.095),(1.78,.08,.08,.053,-.085),(2.04,-.09,.05,-.02,-.085),(2.13,-.14,0,-.078,-.078)],
[(.39,-.20,.18,.079,-.15),(.65,-.06,.153,.095,-.135),(.87,.19,.127,.072,-.11),(1.08,.43,.098,.044,-.097),(1.28,.56,.07,.041,-.088),(1.47,.62,.05,-.03,-.095),(1.54,.63,0,-.078,-.078)],
[(1.16,-.15,.104,.060,-.10),(1.36,-.33,.09,.071,-.11),(1.60,-.52,.074,.048,-.09),(1.84,-.61,.05,-.024,-.09),(1.91,-.62,0,-.083,-.083)]]),
('sine runner', [[(-.29,0,.28,.111,-.172),(-.05,.045,.275,.112,-.16),(.28,.24,.221,.091,-.136),(.61,.365,.183,.091,-.129),(.93,.28,.168,.125,-.134),(1.26,.05,.145,.078,-.105),(1.61,-.21,.117,.074,-.094),(1.91,-.31,.091,.056,-.103),(2.16,-.27,.069,.039,-.08),(2.39,-.13,.05,-.025,-.09),(2.48,-.08,0,-.076,-.076)],
[(.76,.33,.136,.081,-.11),(.97,.46,.123,.08,-.111),(1.20,.63,.097,.066,-.103),(1.44,.72,.071,.042,-.085),(1.67,.67,.05,-.023,-.092),(1.76,.63,0,-.077,-.077)]]),
('three willow toes', [[(-.26,0,.32,.137,-.181),(-.02,.045,.31,.130,-.168),(.28,.14,.25,.10,-.145),(.61,.09,.211,.082,-.143),(.87,-.12,.165,.076,-.116),(1.15,-.34,.151,.097,-.116),(1.46,-.40,.125,.08,-.107),(1.77,-.25,.10,.074,-.1),(2.07,-.01,.084,.048,-.095),(2.36,.10,.05,-.02,-.09),(2.46,.08,0,-.074,-.074)],
[(.49,.13,.169,.074,-.143),(.71,.28,.141,.09,-.128),(.93,.50,.107,.072,-.11),(1.20,.59,.086,.05,-.097),(1.41,.55,.05,-.027,-.09),(1.50,.52,0,-.075,-.075)],
[(1.09,-.30,.116,.066,-.114),(1.31,-.52,.105,.071,-.116),(1.61,-.71,.086,.051,-.097),(1.91,-.69,.05,-.026,-.09),(2.00,-.65,0,-.077,-.077)]])
]
def make_path(ctrl):
    a=np.array(ctrl,float);s=np.r_[0.,np.cumsum(np.linalg.norm(np.diff(a[:,:2],axis=0),axis=1))]
    interp=PchipInterpolator(s,a,axis=0)
    t=np.linspace(0,s[-1],max(30,math.ceil(s[-1]/.018)))
    return interp,t,interp(t)
def tube(path,phase):
    interp,t,rows=path
    v=[];f=[];nr=28
    for k,(x,z,w,top,bottom) in enumerate(rows):
        # Keep final cap a point; all other stations include true elliptical volume.
        if k==len(rows)-1:
            v.append((x,z,(top+bottom)*.5));break
        tangent=interp.derivative()(t[k])[:2];tangent/=np.linalg.norm(tangent); lat=np.array([-tangent[1],tangent[0]])
        for j in range(nr):
            a=math.tau*j/nr; b=a+phase+.18*math.sin(6*t[k])
            rib=1+.07*math.cos(2*b+.52*t[k])+.055*math.cos(3*b-1.1*t[k])+.032*math.sin(5*b+phase)
            # Radius shrinks through the actual soil rather than getting trimmed.
            side=w*.5*math.sin(a)*rib; xx,zz=np.array([x,z])+lat*side
            yy=(top+bottom)*.5+(top-bottom)*.5*math.cos(a)*(1+.036*math.sin(b*3+5*t[k]))
            v.append((xx,zz,yy))
    start=len(v); x,z,w,top,bottom=rows[0];v.append((x,z,(top+bottom)*.5))
    end=start-1
    for j in range(nr):
        jj=(j+1)%nr
        f.append((start,j,jj))
        f.append((end,(len(rows)-2)*nr+jj,(len(rows)-2)*nr+j))
        for k in range(len(rows)-2):
            a=k*nr; q=a+nr
            f.extend([(a+j,q+j,a+jj),(a+jj,q+j,q+jj)])
    mesh=bpy.data.meshes.new('cambium');mesh.from_pydata(v,[],f);mesh.update()
    ob=bpy.data.objects.new('cambium',mesh);bpy.context.collection.objects.link(ob)
    bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
    return ob
def apply(ob,mod):
    bpy.context.view_layer.objects.active=ob; bpy.ops.object.modifier_apply(modifier=mod.name)
def cleanup(ob):
    bm=bmesh.new();bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(ob.data);bm.free();ob.data.update()
def surface(paths,phase):
    bpy.ops.object.select_all(action='DESELECT');obs=[]
    for j,path in enumerate(paths):
        ob=tube(path,phase+j*.82);ob.select_set(True);obs.append(ob)
    bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join();ob=obs[0]
    # OpenVDB union welds actual wood volumes; overlaps become internal, not
    # separate hidden tubes. The small voxels preserve root tips and flutes.
    ob.data.remesh_voxel_size=.0075;ob.data.remesh_voxel_adaptivity=0
    bpy.ops.object.voxel_remesh()
    sm=ob.modifiers.new('Softer branch unions','SMOOTH');sm.factor=.72;sm.iterations=4;apply(ob,sm)
    cleanup(ob)
    return ob
def path_projection(q,paths):
    # Polyline segment projection, allows axial continuation past an end for
    # coherent bark coordinates on buried cap. Branch starts share main root V.
    cand=[]
    for j,(_,ts,rows) in enumerate(paths):
        a=rows[:-1,:2];d=rows[1:,:2]-a
        f=np.sum((q[:2]-a)*d,axis=1)/np.sum(d*d,axis=1)
        f=np.clip(f,0,1);proj=a+d*f[:,None]
        ix=np.argmin(np.sum((q[:2]-proj)**2,axis=1)); ff=f[ix]; seg=d[ix];r=rows[ix]*(1-ff)+rows[ix+1]*ff
        along=seg/np.linalg.norm(seg); side=np.dot(q[:2]-proj[ix],[-along[1],along[0]])
        s=ts[ix]*(1-ff)+ts[ix+1]*ff
        if ix==0 and ff==0:s+=np.dot(q[:2]-proj[ix],along)
        if ix==len(ts)-2 and ff==1:s+=np.dot(q[:2]-proj[ix],along)
        # Width-aware ownership, avoids far-reaching thin branch stealing
        # broad heel UVs. Surface sampling at a junction is per-face.
        score=np.linalg.norm(q[:2]-proj[ix])/max(r[2],.028)
        center=(r[3]+r[4])*.5; vert=max((r[3]-r[4])*.5,.010)
        u=.5+math.atan2(side/max(r[2]*.5,.012),(q[2]-center)/vert)/math.tau
        cand.append((score,u,s))
    return cand
def save(ob,name,paths,meta):
    # Blender internal Z up with Y north; output canonical right-handed
    # Godot Y-up via (x,z,-y). Rotation preserves signed volume.
    mesh=ob.data; mesh.calc_loop_triangles()
    p=np.array([tuple(v.co) for v in mesh.vertices],dtype=float)
    n=np.array([tuple(v.normal) for v in mesh.vertices],dtype=float)
    tris=np.array([tuple(t.vertices) for t in mesh.loop_triangles],dtype=int)
    offsets=[0.]+[path_projection(r[2][0],paths[:1])[0][2] for r in paths[1:]]
    samples=[path_projection(q,paths) for q in p]
    pos=[];nor=[];uv=[];idx=[];weld={}
    for face in tris:
        center=p[face].mean(axis=0)
        j=int(np.argmin([a[0] for a in path_projection(center,paths)]))
        us=np.array([samples[i][j][1] for i in face]);ss=np.array([samples[i][j][2]+offsets[j] for i in face])
        if np.ptp(us)>.50:us[us<.5]+=1.
        coords=np.c_[us,1.-ss/1.9].astype('<f4')
        area=np.linalg.det(coords[1:]-coords[:1])
        if abs(area)<1e-8:
            # End-cap chart fallback for wholly buried end only. An intrinsic
            # micro-chart avoids degenerate tangent frames on decimated faces.
            a=p[face];du=a[1]-a[0];du/=np.linalg.norm(du);dv=a[2]-a[0]-du*np.dot(a[2]-a[0],du);dv/=np.linalg.norm(dv)
            coords=np.c_[ (a-a[0])@du,(a-a[0])@dv]/1.9+coords[0]
        row=[]
        for i,coord in zip(face,coords):
            key=(int(i),float(coord[0]),float(coord[1]))
            if key not in weld:
                weld[key]=len(pos);pos.append(p[i,[0,2,1]]*[1,1,-1]);nor.append(n[i,[0,2,1]]*[1,1,-1]);uv.append(coord)
            row.append(weld[key])
        idx.append(row)
    p=np.array(pos,dtype='<f4');n=np.array(nor,dtype='<f4');uv=np.array(uv,dtype='<f4');ix=np.array(idx,dtype='<u2');c=np.tile(np.array([230,229,223,255],dtype='u1'),(len(p),1))
    buf=bytearray();bv=[];acc=[]
    def add(x,ct,ty,tg,**opt):
        buf.extend(b'\0'*(-len(buf)%4));bv.append({'buffer':0,'byteOffset':len(buf),'byteLength':x.nbytes,'target':tg});buf.extend(x.tobytes())
        acc.append(dict(bufferView=len(bv)-1,componentType=ct,type=ty,count=len(x),**opt));return len(acc)-1
    attrs={'POSITION':add(p,5126,'VEC3',34962,min=p.min(axis=0).tolist(),max=p.max(axis=0).tolist()),'NORMAL':add(n,5126,'VEC3',34962),'TEXCOORD_0':add(uv,5126,'VEC2',34962),'COLOR_0':add(c,5121,'VEC4',34962,normalized=True)}
    oi=add(ix.ravel(),5123,'SCALAR',34963);buf.extend(b'\0'*(-len(buf)%4))
    extras={'base':BASE,'datum':'ground y=0, anchor at bole edge; +X outward, shoulder to -X','metres':True,**meta}
    gltf=dict(asset={'version':'2.0','generator':'Caddo ground-emergent branching roots 1.0'},scene=0,scenes=[{'nodes':[0]}],nodes=[{'name':name,'mesh':0}],meshes=[{'name':name,'primitives':[{'attributes':attrs,'indices':oi,'material':0}]}],materials=[{'name':'Bark','pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':.87},'doubleSided':False}],bufferViews=bv,accessors=acc,buffers=[{'byteLength':len(buf)}],extras=extras)
    js=json.dumps(gltf,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    (OUT/(name+'.glb')).write_bytes(struct.pack('<4sII',b'glTF',2,len(js)+len(buf)+28)+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
    print('ROOT',name,'triangles',len(ix),'bounds',p.min(axis=0),p.max(axis=0),flush=True)
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    for i,(name,ctrls) in enumerate(SHAPES):
        paths=[make_path(c) for c in ctrls];src=surface(paths,.7+i*.92)
        for lod,target in enumerate((1350,430)):
            ob=src.copy();ob.data=src.data.copy();bpy.context.collection.objects.link(ob)
            bpy.context.view_layer.objects.active=ob
            dec=ob.modifiers.new('Branch-aware LOD','DECIMATE');dec.ratio=min(1,target/len(ob.data.polygons));dec.use_collapse_triangulate=True;apply(ob,dec);cleanup(ob)
            # If triangulating created extra faces, repeat strictly to budget.
            if len(ob.data.polygons)>target:
                dec=ob.modifiers.new('Strict triangle ceiling','DECIMATE');dec.ratio=(target-4)/len(ob.data.polygons);dec.use_collapse_triangulate=True;apply(ob,dec);cleanup(ob)
            assert len(ob.data.polygons)<=target
            for poly in ob.data.polygons:poly.use_smooth=True
            save(ob,f'branch_{i+1:02d}_l{lod}',paths,{'variant':name,'splits':len(paths)-1,'lod':lod,'control_stations_xzy':ctrls})
            bpy.data.objects.remove(ob,do_unlink=True)
        bpy.data.objects.remove(src,do_unlink=True)
if __name__=='__main__':main()
