#!/usr/bin/env python3
"""True solid Scots-pine foliage for the Sanbit pilot, from pinned #190 anchors.

Use the exact ThreeNative 0.1.28 Arbor skeleton before it makes alpha cards.
The original GLB is checked against all four upstream position/index channels.
Woody geometry and its authored relief are reused in Godot. Each new ray,
bundle and twig is an original closed, spatial mesh attached to a guide.
"""
import argparse,hashlib,json,math,struct,zipfile
from pathlib import Path
from collections import Counter,defaultdict
import numpy as np

SOURCE_SHA="4abeaa2472159a97765d49f94663ce43998bd5ca5b64644e6d36fd1b4bb320f8"
VERSION=2
Seed=20261221
FROOT=np.array([-.002725,0.,.001169])
FSTEM=np.array([.852820,12.,.320960])

def source_guides(path, guides):
    raw=path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=SOURCE_SHA:
        raise SystemExit("Require the exact merged #190 pine source")
    audit=json.loads(guides.read_text()); summary=audit['summary']
    if (summary['package_version'],summary['arbor_version'],summary['source_preset_id'],summary['seed'],
        summary['bundle_sha256'])!=("0.1.28","1.0.0","scotspine",1, "3ca652f2c3753d5a531a759a95b7988a50c84ddc909a9a55067c289aa25c3fab"):
        raise ValueError("Use the original version-locked Scots pine seed-1 guides")
    ln=struct.unpack_from('<I',raw,12)[0]; j=json.loads(raw[20:20+ln]); off=28+ln
    def get(ind):
        a=j['accessors'][ind];v=j['bufferViews'][a['bufferView']]
        fmt={5126:'<f4',5125:'<u4'}[a['componentType']]
        dim={'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]
        return np.frombuffer(raw,fmt,a['count']*dim,off+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,dim)
    wood,old=j['meshes'][0]['primitives']
    for label,part in zip(("bark","original_leaf"),(wood,old)):
        for kind,index in [('positions',part['attributes']['POSITION']),('indices',part['indices'])]:
            assert hashlib.sha256(get(index).tobytes()).hexdigest()==summary[label+"_"+kind+"_sha256"]
    old_roots=get(old['attributes']['POSITION']).reshape(-1,6,3)[:,:2].astype(float).mean(1)
    glyphs=audit['glyphs']
    root=np.asarray([g["root"] for g in glyphs]); aim=np.asarray([g["aim"] for g in glyphs])
    across=np.asarray([g["cross_axis"] for g in glyphs]); length=np.asarray([g["length"] for g in glyphs])
    layer=np.asarray([g["layer"] for g in glyphs])
    assert len(root)==3639 and len(audit['branches'])==366
    assert np.max(np.linalg.norm(old_roots-root,axis=1))<1e-6
    return root,aim,across,length,layer,len(get(wood['indices']))//3,summary

def unit(v):
    n=float(np.linalg.norm(v))
    if n<1e-10: return np.array([0.,1.,0.])
    return v/n

def frame(u):
    s=np.array([0.,1.,0.]) if abs(u[1])<.94 else np.array([1.,0.,0.])
    a=unit(np.cross(u,s))
    return a,np.cross(u,a)

class Solids:
    def __init__(self):
        self.positions=[];self.colors=[];self.tri=[];self.solid_stats=[];self.kinds=Counter()
    def lobe(self, base, forwards, length, wide, tall, fixture, col, sides, rings, kind, needle=True):
        # Poles and true transverse rings; never quads facing a camera. A
        # small deterministic asymmetry keeps the spray from reading as beads.
        u=unit(forwards);a,b=frame(u)
        twist,swell,tail,rim=fixture
        center=base+u*length*.45
        p=[np.asarray(base,dtype=np.float64)]
        for r,num in rings:
            advance=base+u*length*r
            advance=advance + a*wide*(.13*swell*r*r)
            for index in range(sides):
                ang=2*math.pi*index/sides+twist+r*.35*tail
                frac=num*(1.0+.11*math.cos(3*ang+rim))
                p.append(advance+(a*math.cos(ang)*wide+b*math.sin(ang)*tall)*frac)
        p.append(base+u*length+a*wide*(.14*swell))
        faces=[]
        for k in range(sides):
            m=(k+1)%sides
            faces.append([0,1+k,1+m])
            for ring in range(len(rings)-1):
                i0=1+ring*sides+k;i1=1+ring*sides+m
                i2=i0+sides;i3=i1+sides
                faces.extend([[i0,i2,i1],[i1,i2,i3]])
            last=1+(len(rings)-1)*sides
            faces.append([len(p)-1,last+m,last+k])
        pp=np.array(p)
        ff=np.array(faces,dtype=np.int32)
        # The ordered rings already share each undirected edge. Orient the
        # closed shell consistently, then store clockwise Godot triangles.
        vv=pp[ff]
        n=np.cross(vv[:,1]-vv[:,0],vv[:,2]-vv[:,0])
        if float(np.sum(n*(vv.mean(1)-center)))<0:
            ff=ff[:,[0,2,1]]
        vv=pp[ff]-center
        signed=float(np.sum(vv[:,0]*np.cross(vv[:,1],vv[:,2]))/6)
        edges=Counter(tuple(sorted((int(q[i]),int(q[(i+1)%3])))) for q in ff for i in range(3))
        assert signed>1e-10 and all(r==2 for r in edges.values()) and np.all(np.ptp(pp,axis=0)>1e-4)
        start=len(self.positions)
        self.positions.extend(pp)
        # Vertex variation is tiny and local; surfaces share the proven muted
        # needle palette rather than any raster foliage.
        for q in range(len(pp)):
            k=.89+.21*q/max(1,len(pp)-1)
            self.colors.append((*np.clip(np.rint(np.array(col)*k*255),0,255).astype(int),255 if needle else 0))
        self.tri.extend(ff[:,[0,2,1]]+start)
        self.solid_stats.append((kind,signed,float(np.ptp((pp-base)@a)),float(np.ptp((pp-base)@b))))
        self.kinds[kind]+=1
    def needle(self, base, aim, length, width, roll, color):
        """A closed non-planar triangular tuft filament, four faces."""
        u=unit(aim);a,b=frame(u)
        theta=roll+np.arange(3)*math.tau/3
        ring=base+(width*(np.cos(theta)[:,None]*a+np.sin(theta)[:,None]*b*.82))
        tip=base+u*length+a*width*.43
        pos=np.vstack((ring,tip))
        faces=np.array([(0,1,2),(0,3,1),(1,3,2),(2,3,0)])
        z=pos[faces]-base
        volume=float(np.sum(z[:,0]*np.cross(z[:,1],z[:,2]))/6)
        if volume<0: faces=faces[:,[0,2,1]]
        assert abs(volume)>1e-10 and min(np.ptp(pos,axis=0))>1e-4
        origin=len(self.positions)
        self.positions.extend(pos)
        for i in range(4):
            self.colors.append((*np.clip(np.rint(np.array(color)*(.87+i*.08)*255),0,255).astype(int),255))
        self.tri.extend(faces[:,[0,2,1]]+origin)
        self.solid_stats.append(("solid needle fan",abs(volume),float(np.ptp((pos-base)@a)),float(np.ptp((pos-base)@b))))
        self.kinds["solid needle fan"]+=1

    def data(self):
        p=np.asarray(self.positions,dtype='<f4')
        idx=np.asarray(self.tri,dtype='<u4')
        col=np.asarray(self.colors,dtype=np.uint8)
        xyz=p[idx]
        n=np.cross(xyz[:,2]-xyz[:,0],xyz[:,1]-xyz[:,0])
        assert np.min(np.linalg.norm(n,axis=1))>1e-9
        normals=np.zeros_like(p)
        for k in range(3): np.add.at(normals,idx[:,k],n)
        normals=normals/np.maximum(1e-15,np.linalg.norm(normals,axis=1)[:,None])
        # Compact signed normal vectors; no cards/textures, UVs or alpha.
        normals=np.rint(np.clip(normals,-1,1)*32767).astype('<i2')
        return struct.pack('<8sIII',b'SBPINE3\0',VERSION,len(p),len(idx)*3)+p.tobytes()+normals.tobytes()+col.tobytes()+idx.tobytes()
    def meta(self):
        xyz=np.asarray(self.positions)
        s=np.array([[r[1],r[2],r[3]] for r in self.solid_stats])
        return {'vertices':len(xyz),'triangles':len(self.tri),'closed_shells':len(s),
                'kinds':dict(self.kinds),'bounds_min':xyz.min(0).round(7).tolist(),'bounds_max':xyz.max(0).round(7).tolist(),
                'min_component_signed_volume_source_m3':float(s[:,0].min()),'min_axis_span_u_v_source_m':[float(s[:,1].min()),float(s[:,2].min())],
                'shell_watertight_by_index_edges':True,'camera_facing_meshes':0,'alpha_coverage_files':0}

def build(base,directions,axes,guide_length,layer, grid=.51, bulk=1., scatter=1., open_shoulder=.14,density=1.0):
    g=np.floor(base/np.array([grid,.88*grid,grid])+np.array([.17,.04,.29])).astype(np.int32)
    cells=defaultdict(list)
    for i,cell in enumerate(g): cells[tuple(cell)].append(i)
    ids=[]
    for _,group in sorted(cells.items()):
        center=base[group].mean(0)
        # Source terminal sprays (layer 0) get a slight preference, not a
        # replacement of the lower side sprays with evenly placed clumps.
        delta=np.sum((base[group]-center)**2,axis=1)+.018*layer[group]
        ids.append((group[int(np.argmin(delta))],len(group)))
    near,mid=Solids(),Solids()
    twig=np.array([.061,.027,.010])
    prevailing=unit(np.array([.83,0.,-.56])); exposed=0
    for i, support in ids:
        r=np.random.default_rng(Seed+i*5+7)
        root=base[i]; axis=unit(directions[i]); side=unit(axes[i]-axis*np.dot(axes[i],axis))
        across=np.cross(axis,side); length=float(guide_length[i])
        # Arbor draws a bare twig and three pitched tufts on a card. In this
        # offline port they are rooted in space: one leader at 44%, just one
        # or two irregular, independently rolled secondary tufts below it,
        # with a 3D fan of narrow closed needles at each tip.
        slope=np.clip((root[1]-10.7)/2.9,0,1)*np.clip((16.5-root[1])/2.0,0,1)
        outward=unit(root*np.array([1.,0.,1.]))
        pocket=slope*np.clip((np.dot(outward, prevailing)-.37)/.49,0,1)
        exposed+=int(pocket>.12)
        # Original Sanbit style: a restrained opening in one exposed upper
        # shoulder. This changes only some secondaries past their pinned root.
        # It isn't a trim of the whole crown, ambient grade or shared tree.
        center=root+axis*length*.44
        for mesh in (near,mid):
            mesh.lobe(root,axis,length*.465,.017*length,.014*length,
                (.1,.08,.04,.12),twig,3,[(.19,1.)],"new rooted bare twig",False)
        bud=[(center,axis,1.0)]
        if r.random()<.82:
            point=root+length*(axis*.30-side*.15*(1.-open_shoulder*pocket)+across*r.uniform(-.08,.11))
            bud.append((point,unit(axis*.77-side*.53+across*r.uniform(-.36,.4)),.72))
        if r.random()<.72:
            point=root+length*(axis*.26+side*.15*(1.-open_shoulder*pocket)+across*r.uniform(-.11,.12))
            bud.append((point,unit(axis*.80+side*.52+across*r.uniform(-.45,.45)),.73))
        shade=r.random()
        # Near/mid share the tuned dark-olive input and directional response.
        # This palette keeps the selective b290 needle look, not a scene tint.
        pigment=np.array([.0328,.0476,.0191])*(.74+.48*shade)*np.array([.94+.12*shade,1.,1.05-.14*shade])
        for b,(point,out,size) in enumerate(bud):
            if b>0 and pocket>0:
                out=unit(out+prevailing*(open_shoulder*.85*pocket))
                size*=1.-open_shoulder*pocket
            fan_x,fan_y=frame(out)
            turn=r.uniform(0,math.tau)
            if b>0:
                start=root+axis*length*.12
                stem=point-start
                near.lobe(start,stem,np.linalg.norm(stem)*1.04,.0105*length,.0096*length,
                    (.63,.14,-.28,.4),twig,3,[(.22,1.)],"new rooted bare twig",False)
            # The offline source painted 3x34 infinitesimal strokes around
            # a true tip. Bundle them into uneven fascicles of actual long,
            # four-faced needles, instead of counting a painted or filled
            # broad leaf as one "needle". Both tiers share the outer rays.
            thin= np.clip(.86+.055*math.sqrt(support),.86,1.13)
            mid_n=int((4+min(4,math.sqrt(support))) * density+.5)
            add_n=int((5+min(6,support*.70)+(.95 if b==0 else 0.)) * density+.5)
            rays=[]
            for k in range(mid_n+add_n):
                q=turn+k*2.3997+r.uniform(-.22,.22)
                perimeter=fan_x*math.cos(q)+fan_y*math.sin(q)
                # A tip has clustered rays and a very small longitudinal start
                # range. Crown density is set by ray count, not a larger slab.
                lean=.37+1.04*(.12+.88*r.random())**.83
                aim=unit(out*math.cos(lean)+perimeter*math.sin(lean))
                span=length*scatter*(.32+.22*r.random())*size*thin
                firmer=k<mid_n
                width=span*bulk*((.071+.035*r.random()) if firmer else (.029+.027*r.random()))
                start=point+out*(r.uniform(-.08,.04)*length)+perimeter*(r.uniform(.003,.04)*length)
                shade=pigment*(.74+.46*r.random())
                rays.append((start,aim,span,width,q,shade,lean))
            sectors=4 if b==0 else 3
            around=[[] for _ in range(sectors)]
            for i_ray, ray in enumerate(rays):
                q01=((ray[4]-turn)/math.tau)%1.0
                around[min(sectors-1,int(q01*sectors))].append(i_ray)
            keep=set()
            for sect in around:
                if not sect: continue
                # Preserve the furthest original projected needle in each
                # sector; combine only the closest interior blades.
                largest=max(sect,key=lambda j:rays[j][2]*(.74+.26*math.sin(rays[j][6])))
                start,aim,span,width,q,shade,_=rays[largest]
                other=[rays[j] for j in sect if j!=largest and (aim@rays[j][1])>.90 and rays[j][2]<span*.96]
                cross_area=width**2+.30*sum(o[3]**2 for o in other)
                width=min(max(width,.035*span)*1.36,.114*span,math.sqrt(cross_area)+.014*span)
                mid.needle(start,aim,span,width,q,shade)
                near.needle(start,aim,span,width,q,shade)
                keep.add(largest)
            # Only a handful of divergent tips need to remain as individual
            # rays to read as lit needles, not the occluded mass in the tuft.
            # The roots and the silhouette supports above came from both LODs.
            detail=5 if (b==0 and support>=4) else (4 if b==0 else 3)
            for _ in range(detail):
                omitted=[j for j in range(len(rays)) if j not in keep]
                if not omitted: break
                chosen=max(omitted,key=lambda j:
                    rays[j][2]*(.8+.25*math.sin(rays[j][6]))+
                    .24*min((1.-float(rays[j][1]@rays[k][1])) for k in keep))
                start,aim,span,width,q,shade,_=rays[chosen]
                near.needle(start,aim,span,width,q,shade)
                keep.add(chosen)
    return near,mid,len(ids),exposed


def main():
    p=argparse.ArgumentParser()
    p.add_argument('source',type=Path);p.add_argument('out',type=Path)
    p.add_argument('--grid',type=float,default=.51);p.add_argument('--bulk',type=float,default=1.);p.add_argument('--scatter',type=float,default=1.)
    p.add_argument('--report',type=Path)
    p.add_argument('--guides',type=Path,required=True)
    p.add_argument('--open-shoulder',type=float,default=.14,choices=(0.,.14))
    p.add_argument('--density',type=float,default=1.0)
    args=p.parse_args()
    roots,aim,across,lens,layer,bark,arbor=source_guides(args.source,args.guides)
    near,far,n,exposed=build(roots,aim,across,lens,layer,args.grid,args.bulk,args.scatter,args.open_shoulder,args.density)
    args.out.parent.mkdir(parents=True,exist_ok=True)
    pack={'near.mesh':near.data(),'far.mesh':far.data()}
    with zipfile.ZipFile(args.out,'w') as z:
        for name,raw in pack.items():
            info=zipfile.ZipInfo(name,(1980,1,1,0,0,0))
            info.create_system=0
            info.compress_type=zipfile.ZIP_DEFLATED
            z.writestr(info,raw,compresslevel=9)
    with zipfile.ZipFile(args.out) as z: assert z.testzip() is None
    receipt={'source':'Existing #190 Scots pine seed 1, exact Arbor 1.0.0 branch/spray skeleton from official lockfile package. Original procedural bark stays. No source leaf raster/card surface in newly generated meshes.',
        'source_sha256':SOURCE_SHA,'asset_sha256':hashlib.sha256(args.out.read_bytes()).hexdigest(),
        'upstream_audit':arbor,'zip_bytes':args.out.stat().st_size,'seed':Seed,'grid':args.grid,'budget':'closed directional bundles near and mid: outer same-source support + divergent true close tips','density':args.density,'bulk':args.bulk,'scatter':args.scatter,
        'number_of_selected_original_twig_anchors':n,'wind_open_shoulder':{'amplitude':args.open_shoulder,'model_direction':[.83,0.,-.56],'wind_exposed_guides':exposed if args.open_shoulder else 0,'shape':'side twigs only; immutable source/placement roots'},'baseline_bark_triangles_each_unchanged':bark,
        'near':near.meta(),'far':far.meta()}
    for k in ['near','far']: receipt[k]['total_with_bark']=receipt[k]['triangles']+bark
    print(json.dumps(receipt,indent=2))
    if args.report: args.report.write_text(json.dumps(receipt,indent=2)+'\n')
if __name__=='__main__':main()
