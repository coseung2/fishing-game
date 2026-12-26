#!/usr/bin/env python3
"""Independent glTF inspection. Does not import the generator or trust its claimed winding.
Checks each closed anatomical shell, physical blade and placement range, including
16-bit attachment offsets used by the Forward+ shader. Rendering/RTX is a separate gate."""
from pathlib import Path
import argparse,json,struct,base64,zlib,hashlib
import numpy as np
HERE=Path(__file__).resolve().parent;DEFAULT=HERE.parents[3]/'assets/photoreal/amazon_blackwater/trees'
def volume(tri):
    # Centre before calculating: a 1e-6 m³ flattened needle can sit 8m from origin.
    t=tri-tri.mean(axis=(-3,-2),keepdims=True)
    return np.sum(t[...,0,:]*np.cross(t[...,1,:],t[...,2,:]),axis=(-2,-1))/6.

def intersections(batch):
    # All three directed edges of every face against every other face of that
    # SAME botanical unit. Proper interior only: shared vertices/edges are legal.
    t=batch/np.maximum(np.ptp(batch,axis=(1,2)).max(axis=1),1e-20)[:,None,None,None]
    start=t.reshape(len(t),-1,3)[:,:,None,:];end=np.roll(t,-1,axis=2).reshape(len(t),-1,3)[:,:,None,:]
    dr=end-start;a=t[:,None,:,0,:];v1=t[:,None,:,1,:]-a;v2=t[:,None,:,2,:]-a
    h=np.cross(dr,v2);det=np.sum(v1*h,axis=-1);non=np.abs(det)>1e-10
    denom=np.where(non,det,1.);ss=start-a;b1=np.sum(ss*h,axis=-1)/denom
    q=np.cross(ss,v1);b2=np.sum(dr*q,axis=-1)/denom;f=np.sum(v2*q,axis=-1)/denom
    eps=3e-7
    return np.sum(non&(f>eps)&(f<1.-eps)&(b1>eps)&(b2>eps)&(b1+b2<1.-eps),axis=(1,2))

def wood_components(pos,idx):
    # Connected via whole geometric edges (not coincident branch cap centres).
    _,keys=np.unique(pos,axis=0,return_inverse=True);ff=keys[idx];nt=len(ff)
    ee=np.sort(np.concatenate([ff[:,[0,1]],ff[:,[1,2]],ff[:,[2,0]]]),axis=1)
    order=np.lexsort((ee[:,1],ee[:,0])); assert np.array_equal(ee[order[::2]],ee[order[1::2]])
    par=list(range(nt))
    def root(i):
        while par[i]!=i:par[i]=par[par[i]];i=par[i]
        return i
    for i,j in zip(order[::2]%nt,order[1::2]%nt):
        a=root(i);b=root(j)
        if a!=b:par[b]=a
    labels=np.array([root(i) for i in range(nt)]);ix=np.argsort(labels);split=np.flatnonzero(np.diff(labels[ix]))+1
    vs=[float(volume(pos[idx[chunk]])) for chunk in np.split(ix,split)];return len(vs),sum(v<=0 for v in vs),min(vs)

def topology(p,f,n):
 welded,keys=np.unique(p,axis=0,return_inverse=True);ff=keys[f];edges=np.concatenate([ff[:,[0,1]],ff[:,[1,2]],ff[:,[2,0]]]);ee,ix,cnt=np.unique(np.sort(edges,axis=1),axis=0,return_inverse=True,return_counts=True)
 signed=np.bincount(ix,weights=np.sign(edges[:,1]-edges[:,0]),minlength=len(ee));norm=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
 ar=np.linalg.norm(norm,axis=1);dot=(norm*(n[f[:,0]]+n[f[:,1]]+n[f[:,2]])).sum(axis=1)
 return {'triangles':len(f),'welded_vertices':len(welded),'degenerate':int((ar<1e-12).sum()),'incidence_not_2':int((cnt!=2).sum()),'opposite_edge_error':int((signed!=0).sum()),'opposing_smoothed_faces':int((dot<(-1e-7*ar)).sum())}
def read(path):
 blob=path.read_bytes();n=struct.unpack_from('<I',blob,12)[0];g=json.loads(blob[20:20+n]);buf=blob[28+n:]
 def arr(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];n={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
  return np.frombuffer(buf,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']],offset=v.get('byteOffset',0)+a.get('byteOffset',0),count=a['count']*n).reshape(-1,n)
 assert [x['name'] for x in g['nodes']]==['l0','l1','l2','l3']
 assert all(not x.get('doubleSided',False) for x in g['materials'])
 return g,arr
def scale_limits(allposes):
 j=allposes;A=np.array
 def scales(tr,unit):
  m=A(tr,dtype=float)[:,:3,:]/unit;return np.linalg.norm(m,axis=2)
 return {'mata_crown':scales(j['forest_ordinary']+j['forest_emergent'],15.),'igapo_single':scales(j['igapo_crowns'],6.),'igapo_compound':scales(j['igapo_crowns'],6.),'kapok_crown':scales(j['kapok_crowns'],12.),'acai_frond':scales(j['palm_fronds'],1.)}
def check(path,scales):
 g,arr=read(path);report=[];source_spans={};previous=None
 for lv,mesh in enumerate(g['meshes']):
  row={'name':mesh['name'],'surfaces':[]}
  for prim in mesh['primitives']:
   a=prim['attributes'];p=arr(a['POSITION']).astype(float);norm=arr(a['NORMAL']).astype(float);f=arr(prim['indices']).reshape(-1,3).astype(int);assert np.isfinite(p).all() and (np.abs(np.linalg.norm(norm,axis=1)-1)<.003).all()
   summary=topology(p,f,norm);assert summary['degenerate']==summary['incidence_not_2']==summary['opposite_edge_error']==summary['opposing_smoothed_faces']==0,(path.name,lv,summary)
   if prim['material']==0:
    cnt,bad,mn=wood_components(p,f);summary.update(closed_components=cnt,nonpositive_components=bad,min_signed_m3=float('%.7g'%mn));assert bad==0,(path.name,lv,summary)
   else:
    u=arr(a['TEXCOORD_1']).astype(float);colors=arr(a['COLOR_0']).astype(float);d=np.column_stack((u[:,0:2],(colors[:,2]*256+colors[:,3])/65534*2-1))
    units=np.frombuffer(zlib.decompress(base64.b64decode(prim['extras']['botanical_units'])),dtype='<u4').reshape(-1,3);by_size={};ix=0;ii=0;ids=set();anchor_error=0.
    for tag,nv,nf in units.tolist():
     assert tag not in ids;ids.add(tag);ind=f[ii:ii+nf];assert ind.min()>=ix and ind.max()<ix+nv
     by_size.setdefault((nv,nf),[[],[]]);by_size[(nv,nf)][0].append((tag,ix));by_size[(nv,nf)][1].append(ind-ix)
     anchor_error=max(anchor_error,float(np.ptp(p[ix:ix+nv]-d[ix:ix+nv],axis=0).max()));ix+=nv;ii+=nf
    assert ix==len(p) and ii==len(f) and anchor_error<.00006
    assert previous is None or ids.issubset(previous),(path.name,lv,'non-nested botanical sampling');previous=ids
    # For the actual XZ-isotropic/Y-varying input, each direction's extent
    # is a convex function in scale. Four corners of the componentwise extent
    # cover all registered original transforms; rotations preserve length.
    ss=scales[path.stem];mn=ss.min(axis=0);mx=ss.max(axis=0)
    corners=np.unique(np.array([[a,b,a] for a in (mn[0],mx[0]) for b in (mn[1],mx[1])]+[[1.,1.,1.]]).round(8),axis=0)
    assert np.max(abs(ss[:,0]-ss[:,2]))<4e-5
    longest=0.;longratio=0.;broadratio=0.;worstvol=float('inf');inverted=0;crossings=0
    for (nv,nf),(units_k,indices) in by_size.items():
     idx=np.array([s for tag,s in units_k])[:,None]+np.arange(nv);tags=[t for t,s in units_k];ii=np.arange(len(idx))[:,None,None];tri_i=np.asarray(indices);raw=p[idx]
     # Anatomical root-tip axis and width, not world AABB of a tilted blade.
     tip=2 if lv==3 else nv-1;ax=raw[:,tip]-raw[:,0];ax/=np.linalg.norm(ax,axis=1)[:,None]
     # Transversal separation is max distance from long-axis: rotationally
     # invariant even for arching leaflet contours viewed edge-on.
     def metrics(xyz):
      q=xyz-xyz[:,0:1,:];long=np.einsum('nij,nj->ni',q,ax)
      perp=q-long[:,:,None]*ax[:,None,:]
      rad=np.linalg.norm(perp[:,:,None,:]-perp[:,None,:,:],axis=3).max(axis=(1,2))
      length=np.ptp(long,axis=1);return np.stack([length,rad],axis=1)
     if lv==0:
      for tag,hw in zip(tags,metrics(raw)):source_spans[tag]=hw
     ref=np.array([source_spans[tag] for tag in tags])
     for sc in corners:
      q=(raw-d[idx])*sc+d[idx];met=metrics(q);longratio=max(longratio,float(np.max(met[:,0]/ref[:,0])));broadratio=max(broadratio,float(np.max(met[:,1]/ref[:,1])));longest=max(longest,float(np.max(met[:,0])))
      triangles=q[ii,tri_i];vols=volume(triangles)
      inverted+=int((vols<=1e-15).sum());worstvol=min(worstvol,float(vols.min()))
      for j in range(0,len(units_k),40):crossings+=int((intersections(triangles[j:j+40])>0).sum())
    summary.update(real_individual_organs=len(ids),nonpositive_across_scale_checks=inverted,crossing_across_scale_checks=crossings,min_signed_m3=float('%.7g'%worstvol),max_encoded_anchor_error_m=round(anchor_error,8),length_ratio_to_same_L0=round(longratio,6),width_ratio_to_same_L0=round(broadratio,6),max_length_m=round(longest,5),original_placements_extrema=[mn.round(6).tolist(),mx.round(6).tolist()])
    assert inverted==crossings==0 and max(longratio,broadratio)<=1.5,(path.name,lv,summary)
   row['surfaces'].append(summary)
  report.append(row)
 return {'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'levels':report}
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--assets',type=Path,default=DEFAULT);a.add_argument('--poses',type=Path,required=True);a.add_argument('--json',type=Path);q=a.parse_args();sp=scale_limits(json.loads(q.poses.read_text()));out={}
 for f in sorted(q.assets.glob('*.glb')):
  out[f.stem]=check(f,sp);print(f.name,'4 LOD geometry passed',flush=True)
 if q.json:q.json.write_text(json.dumps(out,indent=2)+'\n')
