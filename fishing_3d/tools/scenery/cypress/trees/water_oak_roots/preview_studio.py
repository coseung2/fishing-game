"""Offline neutral studio evidence, not the game camera, never used at runtime.
Usage: blender -b -t 3 --python studio.py -- PROJECT_ROOT CAPTURE_DIR
CAPTURE_DIR contains existing jolcham_{diff,nor,arm}.webp; not packaged.
"""
from pathlib import Path
import bpy, sys, math
import numpy as np
from mathutils import Vector
root,cap=map(Path,sys.argv[sys.argv.index('--')+1:]);sys.path.insert(0,str(root/'fishing_3d/tools/scenery/cypress/trees/water_oak_roots'))
from bake import read_glb
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False
scene.render.resolution_x=460;scene.render.resolution_y=440;scene.render.resolution_percentage=100
scene.render.film_transparent=False
world=bpy.data.worlds.new("Softbox");world.color=(.23,.23,.23);world.use_nodes=True
world.node_tree.nodes['Background'].inputs['Color'].default_value=(.23,.24,.27,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.7;scene.world=world
def aim(ob,what):ob.rotation_euler=(Vector(what)-ob.location).to_track_quat('-Z','Y').to_euler()
def light(pos,energy,siz):
    d=bpy.data.lights.new('Soft area','AREA');d.energy=energy;d.shape='DISK';d.size=siz;o=bpy.data.objects.new('Soft area',d);scene.collection.objects.link(o);o.location=pos;aim(o,(0,0,.38))
light((-3.7,-2.3,4.7),620,2.4);light((1.6,3.5,2.1),140,3.1)
bpy.ops.object.camera_add(location=(2.8,-4.2,2.15));cam=bpy.context.object;aim(cam,(.0,.0,1.07));cam.data.type='ORTHO';cam.data.ortho_scale=2.42;scene.camera=cam
bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,.774));ground=bpy.context.object;gm=bpy.data.materials.new('Neutral soil datum; not an in-game material');gm.diffuse_color=(.105,.088,.071,1);ground.data.materials.append(gm)
mat=bpy.data.materials.new('existing oak PBR scan (studio)');mat.use_nodes=True;nt=mat.node_tree;bs=nt.nodes.get('Principled BSDF')
def tex(suffix,nc=False):
    n=nt.nodes.new('ShaderNodeTexImage');n.image=bpy.data.images.load(str(cap/('jolcham_'+suffix+'.webp')))
    if nc:n.image.colorspace_settings.name='Non-Color'
    return n
nt.links.new(tex('diff').outputs['Color'],bs.inputs['Base Color'])
nr=nt.nodes.new('ShaderNodeNormalMap');nr.inputs['Strength'].default_value=.52;nt.links.new(tex('nor',True).outputs['Color'],nr.inputs['Color']);nt.links.new(nr.outputs['Normal'],bs.inputs['Normal'])
ch=nt.nodes.new('ShaderNodeSeparateColor');nt.links.new(tex('arm',True).outputs['Color'],ch.inputs['Color']);nt.links.new(ch.outputs['Green'],bs.inputs['Roughness'])
src=root/'fishing_3d/assets/photoreal/cypress/trees'
for name in ['water_oak']+['water_oak_root'+str(i) for i in range(3)]:
    j,aa=read_glb(src/(name+'.glb'));pr=j['meshes'][0]['primitives'][0];a=pr['attributes'];allp=aa[a['POSITION']];f=aa[pr['indices']].reshape(-1,3);f=f[(allp[f][:,:,1].min(axis=1)<4.45)];ids,ix=np.unique(f,return_inverse=True);ix=ix.reshape(-1,3);p=allp[ids];uv=aa[a['TEXCOORD_0']][ids];n=aa[a['NORMAL']][ids]
    to_b=lambda v:np.column_stack([v[:,0],-v[:,2],v[:,1]])
    me=bpy.data.meshes.new('Basal crop');me.from_pydata(to_b(p).tolist(),[],ix.tolist());me.update()
    u=me.uv_layers.new(name='Bark'); uvb=np.stack([uv[:,0],1-uv[:,1]],axis=1)
    for tri,ff in zip(me.polygons,ix):
        tri.use_smooth=True
        for li,vi in zip(tri.loop_indices,ff):u.data[li].uv=uvb[vi]
    me.normals_split_custom_set_from_vertices(to_b(n).tolist());ob=bpy.data.objects.new(name,me);scene.collection.objects.link(ob);ob.data.materials.append(mat)
    scene.render.filepath=str(cap/(name+'.png'));bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ob,do_unlink=True);bpy.data.meshes.remove(me)
