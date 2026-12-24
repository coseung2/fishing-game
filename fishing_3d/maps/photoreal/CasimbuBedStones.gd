extends RefCounted
## Casimbu-only pool bed: preserve every scanned RockKit pose/material, but
## partition by tile and proven below-water AABB for planar reflection culling.
const Rock := preload("res://maps/RockKit.gd")
const TILE := 16.0
const MIRROR_CLEARANCE := -.06

static func add(world, poses:Array, tint:Color) -> void:
	if not world.scanned or world.stone_scan.is_empty() or not is_zero_approx(world.swell):
		world.boulders(poses,tint)
		return
	# Replicate MapBase.boulders' deterministic shape and seating rules
	# exactly. No random sampling, gameplay or collision changes.
	var n:int=clampi(int(world.look.get("rock_variety",3)),1,12)
	var kinds:Array=[]
	for k in n:kinds.append([])
	for i in poses.size():
		var xf:Transform3D=poses[i]
		if n>3:
			var h:=fposmod(sin(xf.origin.x*12.9898+xf.origin.z*78.233)*43758.5453,1.0)
			var h2:=fposmod(sin(xf.origin.z*39.346+xf.origin.x*11.135)*24634.6345,1.0)
			var b:=xf.basis.rotated(Vector3.UP,(h-.5)*TAU).rotated(Vector3.RIGHT,(fposmod(h*7.13,1.0)-.5)*.32)
			xf=Transform3D(b.scaled(Vector3.ONE*(.84+.32*h2)),xf.origin)
		kinds[i%n].append(xf)
	var skin:Material=world.stone(tint)
	for k in n:
		if kinds[k].is_empty():continue
		var jag:float=.22 if n<=3 else .2+.03*(k%3)
		var bench:float=.18 if n<=3 else .15+.04*(k%4)
		var mesh:Mesh=Rock.rock(900+k,jag,bench,4,true)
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
			node.set_meta("casimbu_bed",{"variant":k,"poses":local_poses,"source_cell":key})
			world.add_child(node)
