# Isolated proof-of-shape render, not a game camera, performance run or RTX gate.
import bpy,sys,math
from pathlib import Path
from mathutils import Vector
P=Path(sys.argv[sys.argv.index('--')+1]);OUT=Path(sys.argv[-1]);OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete()
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=16;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=3;scene.render.resolution_x=640;scene.render.resolution_y=360;scene.render.resolution_percentage=100
scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.55,.60,.66,1);scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.5
def light(name,at,power,size):
 bpy.ops.object.light_add(type='AREA',location=at);o=bpy.context.object;o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
light('Soft low key',(-2.2,-3.1,3.3),390,2.3);light('Edge',(1.4,1.8,2.3),240,1.6)
bpy.ops.mesh.primitive_plane_add(size=200);ground=bpy.context.object;ground.name='neutral mud datum';gm=bpy.data.materials.new('neutral');gm.diffuse_color=(.115,.125,.106,1);ground.data.materials.append(gm)
bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type='ORTHO';scene.camera=cam
mat=bpy.data.materials.new('Existing 1.9m Caddo bark for comparison only');mat.use_nodes=True
nt=mat.node_tree;bs=nt.nodes.get('Principled BSDF')
for role,file in [('albedo','diff'),('normal','nor'),('orm','arm')]:
 im=bpy.data.images.load(str(P.parent/'trees'/('bark_'+file+'.webp')));tx=nt.nodes.new('ShaderNodeTexImage');tx.image=im
 if role=='albedo':nt.links.new(tx.outputs['Color'],bs.inputs['Base Color'])
 else:
  im.colorspace_settings.name='Non-Color'
  if role=='normal':
   nn=nt.nodes.new('ShaderNodeNormalMap');nn.inputs['Strength'].default_value=.85;nt.links.new(tx.outputs['Color'],nn.inputs['Color']);nt.links.new(nn.outputs['Normal'],bs.inputs['Normal'])
  else:
   sep=nt.nodes.new('ShaderNodeSeparateColor');nt.links.new(tx.outputs['Color'],sep.inputs['Color']);nt.links.new(sep.outputs['Green'],bs.inputs['Roughness'])
# Neutral, dimensioned bole fixture. It is not an authored gameplay tree.
# The root sole attaches to this mock bole's +X edge at x=0.
bpy.ops.mesh.primitive_cylinder_add(vertices=96,radius=.42,depth=2.8,location=(-.42,0,1.25))
bole=bpy.context.object;bole.name="0.84m bole gauge";bole.data.materials.append(mat)
for poly in bole.data.polygons: poly.use_smooth=len(poly.vertices)==4
for src in sorted(P.glob('*l0.glb')):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(src));new=set(bpy.context.scene.objects)-before; meshes=[o for o in new if o.type=='MESH'];o=meshes[0];o.data.materials.clear();o.data.materials.append(mat)
 for p in o.data.polygons:p.use_smooth=True
 bounds=[o.matrix_world@Vector(c) for c in o.bound_box];top=max(p.z for p in bounds);span=max(p.x for p in bounds)-min(p.x for p in bounds)
 center=Vector((.5*(span-.65),0,.08));cam.data.ortho_scale=span*1.37
 for i,ray in enumerate([Vector((.35,-.85,.32)),Vector((.20,-.35,.92))]):
  cam.location=center+ray.normalized()*3;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
  scene.render.filepath=str(OUT/(src.stem+('_side' if not i else '_top')+'.png'))
  bpy.ops.render.render(write_still=True)
 for ob in new:bpy.data.objects.remove(ob,do_unlink=True)
