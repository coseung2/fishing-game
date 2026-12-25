#!/usr/bin/env python3
"""Intersect the finished L0 wood with exact 1-m Godot terrain triangles from real seats.
Depths, exposure and spreads are world metres, not a horizontal studio reference.
Grid corners are independently checked against the engine's production drawn_height
at the exact same 254 placed transforms (36,830 ring samples).
"""
import argparse,json
from pathlib import Path
import numpy as np
from verify_oak import read,comp
def summary(vals):
    return dict(zip(('min','p10','median','p90','max'),np.round(np.quantile(vals,[0,.10,.5,.90,1]),6).tolist()))
def world(entry,pts):
    return np.asarray(entry['origin'])+np.asarray(pts)@np.asarray(entry['basis'])
def floor_at(entry,w):
    x=w[:,0];z=w[:,2];delta=w[:,[0,2]]-np.asarray(entry['h00']);base=np.floor(delta).astype(int);u,v=(delta-base).T
    ix,iz=base.T;g=np.asarray(entry['grid']);assert np.all(base>=0) and np.max(base)<6
    h00=g[ix,iz];h11=g[ix+1,iz+1];h10=g[ix+1,iz];h01=g[ix,iz+1]
    return h00+np.where(u>=v,u*(h10-h00)+v*(h11-h10),v*(h01-h00)+u*(h11-h01))
def select(d,var,report):
    path=d/f'water_oak_root{var}.glb';j,meshes=read(path);m=meshes[0][0];p=m['POSITION'];idx=comp(p,m['index'],np.argmin(p[:,1]));v=np.unique(p[np.unique(idx)],axis=0);r=np.linalg.norm(v[:,[0,2]],axis=1)
    toes=np.asarray(report['levels'][0]['toes']);expected=5+var
    assert len(toes)==expected
    # Only tube points beyond the bole (more than .66 m from the central axis),
    # and not the unrelated canopy. Associate vertices with each actual toe.
    pts=v[(r>.66)&(v[:,1]<1.36)];rq=np.linalg.norm(pts[:,[0,2]],axis=1);td=toes[:,[0,2]];td/=np.linalg.norm(td,axis=1)[:,None]
    assignment=np.argmax((pts[:,[0,2]]/rq[:,None])@td.T,axis=1)
    crownpts=[pts[assignment==i] for i in range(expected)]; assert all(len(x)>10 for x in crownpts)
    for toe in toes:assert np.min(np.linalg.norm(v-toe,axis=1))<1e-5
    assert np.max(toes[:,1])<-.169
    return toes,crownpts
def main():
    ap=argparse.ArgumentParser();ap.add_argument('assets',type=Path);ap.add_argument('bake',type=Path);ap.add_argument('terrain',type=Path);ap.add_argument('out',type=Path);a=ap.parse_args()
    terrain=json.loads(a.terrain.read_text());b=json.loads(a.bake.read_text());models=[select(a.assets,i,rep) for i,rep in enumerate(b['variants'])]
    assert len(terrain['poses'])==254 and terrain['max_residual_m']<.00012
    reach=[];burial=[];exposed_counts=[];exposed_fractions=[];heights=[];floor=[];centers=[];visrad=[];wtsp=[];counts=[0]*3;rootrows=[]
    for pose in terrain['poses']:
        v=int(pose['variant']);counts[v]+=1;toes,woods=models[v];o=np.asarray(pose['origin'])
        w=world(pose,toes);dist=np.linalg.norm((w-o)[:,[0,2]],axis=1);db=floor_at(pose,w)-w[:,1]
        assert np.min(db)>0,(pose,db);assert np.min(dist)>=1.-1e-5 and np.max(dist)<=1.60+1e-5,(dist,v)
        reach.extend(dist);burial.extend(db);center=float(floor_at(pose,o[None,:])[0]);centers.append((center-o[1])/pose['basis'][1][1])
        localmax=[];each=[]
        for arm in woods:
            wp=world(pose,arm);ground=floor_at(pose,wp); above=wp[:,1]-ground
            floor.append(float(np.min(ground)));heights.append(float(np.max(above)));localmax.append(float(np.max(above)))
            above_idx=above>.03
            vr=float(np.max(np.linalg.norm((wp[above_idx]-o)[:,[0,2]],axis=1))) if np.any(above_idx) else 0
            if vr:visrad.append(vr)
            each.append({'crest_above_terrain_m':round(float(np.max(above)),4),'visible_horizontal_radius_ge_3cm':round(vr,4)})
            wtsp.append(bool(np.any((wp[:,1]<=0)&(wp[:,1]>=ground))))
        visible=sum(i>.03 for i in localmax);exposed_counts.append(visible);exposed_fractions.append(visible/len(woods))
        rootrows.append({'origin':o.round(6).tolist(),'variant':v,'root_count':len(woods),'exposed':visible,'wood':each})
    # On steep uphill sides it is correct for some roots to be buried. Each
    # tree must retain at least one visibly raised lateral at its true grade.
    assert min(exposed_counts)>0
    out={'poses':len(terrain['poses']),'variant_counts':counts,'root_tips':len(reach),'tip_radius_from_tree_axis_world_m':summary(reach),'toe_burial_below_actual_terrain_world_m':summary(burial),'soil_world_datum_at_arm_min_m':summary(floor),'center_soil_local_m':summary(centers),'raised_laterals_per_tree':summary(exposed_counts),'raised_laterals_ge3cm':sum(exposed_counts),'fraction_raised':round(sum(exposed_counts)/len(reach),4),'visible_radius_world_m_where_ge3cm':summary(visrad),'crest_relative_to_actual_soil_m_all_roots':summary(heights),'roots_both_above_ground_and_below_water0':sum(wtsp),'waterline_caveat':'Inland oaks. Their soil lies above map water (+0); no claimed submerged presentation.','ring_heights_checked':terrain['gates'],'max_height_discrepancy_m':terrain['max_residual_m'],'per_pose':rootrows}
    a.out.write_text(json.dumps(out,indent=2)+'\n');print(json.dumps({k:v for k,v in out.items() if k!='per_pose'},indent=2))
if __name__=='__main__':main()
