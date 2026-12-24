extends SceneTree
const Bed=preload("res://maps/photoreal/CasimbuBedStones.gd")
class CaptureWorld extends "res://maps/MapBase.gd":
	func batch(geo,poses,mat):
		var node=super.batch(geo,poses,mat)
		node.set_meta("original_poses",poses.duplicate())
		return node
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func tri(m:Mesh)->int:
	var a:=m.surface_get_arrays(0)
	return int(a[Mesh.ARRAY_INDEX].size()/3)
func run():
	var tint:=Color("a89c86")
	var poses:Array=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=90015
	for i in 120:
		var p:=Vector3(rng.randf_range(-27,27),rng.randf_range(-1,.5),rng.randf_range(-18,95))
		var s:=rng.randf_range(.1,.45)
		poses.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.3,.5,1)*s),p))
	for variety in [3,7]:
		var w:=CaptureWorld.new()
		w.scanned=true
		w.stone_scan="dark_rock"
		w.look={"rock_variety":variety}
		w.boulders(poses,tint)
		var original:Array=w.get_children().duplicate()
		Bed.add(w,poses,tint)
		var counts:=[]
		for k in variety:counts.append(0)
		for node in w.get_children():
			if not node.has_meta("casimbu_bed"):continue
			var d:Dictionary=node.get_meta("casimbu_bed")
			var k:int=d.variant
			var ref:MultiMeshInstance3D=original[k]
			var mesh:Mesh=node.multimesh.mesh
			check(mesh.surface_get_arrays(0)==ref.multimesh.mesh.surface_get_arrays(0),"exact mesh arrays")
			check(node.material_override==ref.material_override,"exact material object")
			check(node.cast_shadow==ref.cast_shadow,"shadow retained")
			for p:Transform3D in d.poses:
				counts[k]+=1
				check(ref.get_meta("original_poses").has(p),"original exact pose")
				var a:AABB=p*mesh.get_aabb()
				check(node.multimesh.custom_aabb.encloses(a),"conservative AABB")
				check(node.layers==(4 if a.end.y<=Bed.MIRROR_CLEARANCE else 1),"waterline layer")
		for k in variety:check(counts[k]==original[k].multimesh.instance_count,"exact variant pose count")
		# CaptureWorld skips make(), so its unparented default light/viewport/camera
		# must be explicitly released (the full map owns them as children).
		w.sun.free()
		w.mirror.free()
		w.reflection.free()
		w.free()
	var world=load("res://maps/MapCatalog.gd").create("casimbu_riffle")
	world.scanned=true
	world.make()
	var counts:={1:0,4:0}
	var tiles:=0
	for n in world.get_children():
		if not n.has_meta("casimbu_bed"):continue
		tiles+=1
		var d:Dictionary=n.get_meta("casimbu_bed")
		counts[n.layers]+=n.multimesh.instance_count
		check(n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"map shadows")
		check(tri(n.multimesh.mesh)==1088,"map triangles")
		for p:Transform3D in d.poses:
			var a:AABB=p*n.multimesh.mesh.get_aabb()
			check(n.multimesh.custom_aabb.encloses(a),"map tile AABB")
			check(n.layers==(4 if a.end.y<=Bed.MIRROR_CLEARANCE else 1),"map waterline")
			check(d.source_cell.x==floori(p.origin.x/Bed.TILE) and d.source_cell.z==floori(p.origin.z/Bed.TILE),"map tile")
	check(counts[1]==231 and counts[4]==315,"exact baseline partition 231/315")
	print("MAP bed counts ",counts," tiles ",tiles," triangles ",(counts[1]+counts[4])*1088," mirror eligible ",counts[1]*1088)
	world.free()
	print("CASIMBU BED CHECKS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
