extends SceneTree
## Jeju's Forward+ reflection partition, not a scenery or performance test.
## A file shared with Web can contain the guarded branch, but Web never calls it.
const PLACE := 'jeju_rocks'

## Record the real CPU submission to MultiMesh, not dummy-renderer readback.
## On headless Godot the latter can return identity for every instance.
class BasaltWitness extends 'res://maps/JejuRocks.gd':
	var originals:={}
	var draws:={}
	var _active:=''
	func _basalt_boulder_batch(label:String,geo:Mesh,poses:Array,mat:Material)->void:
		originals[label]=[geo,poses.duplicate(),mat]
		draws[label]=[]
		_active=label
		super._basalt_boulder_batch(label,geo,poses,mat)
		_active=''
	func batch(geo,poses,mat):
		var node:MultiMeshInstance3D=super.batch(geo,poses,mat)
		if not _active.is_empty(): draws[_active].append([node,poses.duplicate()])
		return node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.disable_3d=true
	var world:=BasaltWitness.new()
	world.enable_private_construction_rng()
	world.place_id=PLACE
	world.name='Place_'+PLACE
	root.add_child(world)
	for view:SubViewport in world.find_children('*','SubViewport',true,false):
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	await process_frame
	var ok:=world.scanned and _layer_partition(world)
	if not ok: printerr('JEJU_BASALT_MIRROR: transforms, dry margin or render masks did not match')
	quit(0 if ok else 1)


## Every seeded transform must be submitted exactly once with its old mesh
## and material; independently intersect the actual triangles with the wave
## envelope to check the layer partition, including all three near the water.
func _layer_partition(world:BasaltWitness)->bool:
	if not world.water is MeshInstance3D or not world.water.material_override is ShaderMaterial: return false
	var water:MeshInstance3D=world.water
	var water_mat:ShaderMaterial=water.material_override
	var swell_amount:float=water_mat.get_shader_parameter('swell')
	var swash_amount=water_mat.get_shader_parameter('swash')
	var floor:=world._basalt_mirror_floor()
	var live_floor:float=water.global_position.y-swell_amount*1.35-(float(swash_amount) if swash_amount!=null else 0.0)
	var mask:int=world.mirror.cull_mask
	var same:=world.originals.size()==18 and world.draws.size()==18
	var isolated:=mask==1 and is_equal_approx(swell_amount,.2) and is_equal_approx(floor,live_floor-.03)
	var buried:=0
	var mirrored:=0
	var kept_near:=0
	var known_wedge:=false
	var max_buried:=-INF
	for group in world.originals:
		var mesh:Mesh=world.originals[group][0]
		var remaining:Array=world.originals[group][1].duplicate()
		var mat:Material=world.originals[group][2]
		var faces:=mesh.get_faces()
		for draw in world.draws[group]:
			var node:MultiMeshInstance3D=draw[0]
			var poses:Array=draw[1]
			if node.multimesh==null: return false
			same=same and mesh==node.multimesh.mesh and mat==node.material_override and poses.size()==node.multimesh.instance_count
			var in_mirror:=bool(node.layers&mask)
			isolated=isolated and node.layers==(mask if in_mirror else water.layers)
			for xf:Transform3D in poses:
				var index:=remaining.find(xf)
				if index<0: same=false
				else: remaining.remove_at(index)
				var at:=node.global_transform*xf
				var top:=-INF
				for v in faces: top=maxf(top,(at*v).y)
				isolated=isolated and in_mirror==(top>=floor)
				if in_mirror:
					mirrored+=1
					if top<water.global_position.y: kept_near+=1
				else:
					buried+=1
					max_buried=maxf(max_buried,top)
					if group=='Shore2' and Vector2(at.origin.x,at.origin.z).distance_to(Vector2(32.683,3.9461))<.001:
						known_wedge=true
		same=same and remaining.is_empty()
	print('JEJU_BASALT_MIRROR %s main_only=%d mirrored=%d total=%d kept_near=%d floor=%.3f max_buried=%.3f same=%s isolated=%s witness=%s' % [PLACE,buried,mirrored,buried+mirrored,kept_near,floor,max_buried,str(same),str(isolated),str(known_wedge)])
	return buried>0 and mirrored>0 and kept_near>0 and same and isolated and known_wedge
