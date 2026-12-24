extends RefCounted
## Casimbu-only pool bed: keep every worn stone where it was, but
## partition by tile and proven below-water AABB for planar reflection culling.
const WaterBlocks := preload('res://maps/WaterBlocks.gd')
const WornStone := preload("res://maps/photoreal/WornStone.gd")
const TILE := 16.0
const MIRROR_CLEARANCE := -.06

static func add(world, poses:Array, tint:Color) -> void:
	if not world.scanned or world.stone_scan.is_empty() or not is_zero_approx(world.swell):
		world.boulders(poses,tint)
		return
	# The stones CasimbuRiffle.boulders would draw, in its order.
	var n:=6
	var kinds:Array=[]
	for k in n:kinds.append([])
	for i in poses.size():kinds[i%n].append(WornStone.lie(poses[i]))
	var skin:Material=WornStone.river(tint)
	for k in n:
		if kinds[k].is_empty():continue
		var mesh:Mesh=WornStone.of(k,true)
		var bounds:=mesh.get_aabb()
		var cells:Dictionary={}
		for xf:Transform3D in world.seated(kinds[k]):
			# Bed lies downstream of falls and its physical waterline is y=0.
			# A 6cm guard leaves waterline/marginal stones mirrored as before.
			var a:AABB=xf*bounds
			var layer:=4 if a.end.y<=MIRROR_CLEARANCE else 1
			var key:=Vector3i(floori(xf.origin.x/TILE),layer,floori(xf.origin.z/TILE))
			if not cells.has(key):cells[key]=[]
			cells[key].append(xf)
		for key:Vector3i in cells:
			var group:Array=cells[key]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=mesh
			mm.instance_count=group.size()
			var local_poses:Array=[]
			var box:=AABB()
			for i in group.size():
				var xf:Transform3D=group[i]
				local_poses.append(xf)
				mm.set_instance_transform(i,xf)
				var a:AABB=xf*bounds
				box=a if i==0 else box.merge(a)
			mm.custom_aabb=box.grow(.01)
			var node:=MultiMeshInstance3D.new()
			node.name="CasimbuBed_%d_%d_%d_%d"%[k,key.x,key.z,key.y]
			node.multimesh=mm
			node.material_override=skin
			node.layers=key.y
			# Retain the original main-view shadow setting; shadows of submerged
			# stones are visible through the shallow clear water.
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			WaterBlocks.laid(node,local_poses)
			node.set_meta("casimbu_bed",{"variant":k,"poses":local_poses,"source_cell":key})
			world.add_child(node)
