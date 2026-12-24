extends SceneTree
const Base=preload("res://maps/MapBase.gd")
const Swallow=preload("res://maps/photoreal/CasimbuSwallow.gd")
var checks:=0
var failures:=0
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("SWALLOW_FAIL ",why)
func _initialize()->void:run.call_deferred()
func _make():
	var w=Base.new()
	w.motion_rng.seed=728114
	w._track.seed=98213
	# Actual original Casimbu life() call arguments and original high flocks.
	w.flock(Vector3(-.2,2.4,-2),13,7,.38,Color("20283c"),Color("f1f1ee"),9.)
	w.flock(Vector3(-10,24,-40),50,2,1.6,Color("c8262a"),Color("2a5bb0"),3.6)
	w.flock(Vector3(20,34,-10),70,4,1.2,Color("2a2a2a"),Color("101010"),4.6)
	return w
func geometry()->void:
	var m:=Swallow.mesh()
	var a:=m.surface_get_arrays(0)
	var p:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var edges:Dictionary={}
	var directions:Dictionary={}
	var bad:=0;var deg:=0;var opp:=0;var total:=0.
	for i in range(0,ix.size(),3):
		var x:=p[ix[i]];var y:=p[ix[i+1]];var z:=p[ix[i+2]]
		var n:=(z-x).cross(y-x)
		if n.length_squared()<1.e-15:deg+=1
		if n.dot(norm[ix[i]]+norm[ix[i+1]]+norm[ix[i+2]])<0.:opp+=1
		total+=x.dot(z.cross(y))/6.
		for e in [[x,y],[y,z],[z,x]]:
			var aa:=str(Vector3i((Vector3(e[0])*1e6).round()))
			var bb:=str(Vector3i((Vector3(e[1])*1e6).round()))
			var k:=aa+"|"+bb if aa<bb else bb+"|"+aa
			edges[k]=int(edges.get(k,0))+1
			directions[k]=int(directions.get(k,0))+(1 if aa<bb else -1)
	for k in edges:
		if edges[k]!=2 or directions[k]!=0:bad+=1
	var b:=m.get_aabb()
	var size:=b.size*.38
	ck(ix.size()/3==1488,"exact detailed bird tris")
	ck(size.z>=.14 and size.z<=.17 and size.x>=.28 and size.x<=.36,"real swallow length and wingspan")
	ck(total>0. and deg==0 and bad==0 and opp==0,"closed outward mesh, no degenerate or opposite faces")
	ck(var_to_bytes(a)==var_to_bytes(Swallow.mesh().surface_get_arrays(0)),"deterministic geometry")
	print("SWALLOW_GEOMETRY ",ix.size()/3," tris extent ",size," signed volume ",total," degenerate ",deg," edge ",bad," normals ",opp)
func run()->void:
	geometry()
	var old=_make()
	var new=_make()
	var low:MultiMeshInstance3D=new._flocks[0].node
	var old_node:MultiMeshInstance3D=old._flocks[0].node
	var mm:=low.multimesh
	var before_seed:int=new.motion_rng.state
	var before_node:=low.transform
	var before_aabb:=low.custom_aabb
	var before_buffer:=mm.buffer.duplicate()
	var high_hashes:Array=[]
	for i in [1,2]:high_hashes.append(var_to_bytes(new._flocks[i].node.multimesh.mesh.surface_get_arrays(0)))
	Swallow.replace(low)
	ck(new.motion_rng.state==before_seed,"replacement consumes no motion RNG")
	ck(low.transform==before_node and low.custom_aabb==before_aabb,"original flock node transform and cull bounds")
	ck(low.multimesh==mm and mm.instance_count==7 and mm.use_custom_data and mm.transform_format==MultiMesh.TRANSFORM_3D,"original MultiMesh, count, custom data enabled")
	if not before_buffer.is_empty():ck(mm.buffer==before_buffer,"actual renderer buffer retained")
	ck(low.material_override is ShaderMaterial and low.material_override.resource_name=="CasimbuWhiteBandedSwallow","dedicated opaque material")
	ck(old_node.multimesh.mesh.surface_get_array_len(0)!=mm.mesh.surface_get_array_len(0),"only first mesh changed")
	for i in [1,2]:ck(var_to_bytes(new._flocks[i].node.multimesh.mesh.surface_get_arrays(0))==high_hashes[i-1],"higher flock mesh unchanged")
	var actual_buffer_motion:=false
	for frame in range(601):
		var time:=float(frame)/60.
		old._fly(time);new._fly(time)
		for j in old._flocks.size():
			var a:Dictionary=old._flocks[j]
			var b:Dictionary=new._flocks[j]
			ck(a.birds==b.birds,"same original flight position/heading/flap/bank at frame %d flock %d"%[frame,j])
			if not a.node.multimesh.buffer.is_empty():
				ck(a.node.multimesh.buffer==b.node.multimesh.buffer,"same reported instance transform/custom-data buffer")
				# Dummy may return allocated but zero-filled data. Verify actual reported position.
				var buffer:PackedFloat32Array=a.node.multimesh.buffer
				if buffer.size()>=16 and Vector3(buffer[3],buffer[7],buffer[11]).distance_to(a.birds[0].last)<.0001 and a.birds[0].last.length()>.1:actual_buffer_motion=true
	ck(new.motion_rng.state==old.motion_rng.state,"motion RNG final same")
	print("SWALLOW_TRIAL checks=",checks," failures=",failures," buffer_allocated=",not before_buffer.is_empty()," buffer_motion_observed=",actual_buffer_motion)
	for w in [old,new]:
		for node in [w.sun,w.reflection,w.mirror]:
			if is_instance_valid(node) and node.get_parent()==null:node.free()
		w.free()
	quit(1 if failures else 0)
