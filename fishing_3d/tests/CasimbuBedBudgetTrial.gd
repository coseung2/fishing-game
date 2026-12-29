extends "res://tools/CheckedTree.gd"
## CI: (?m)^CASIMBU BED CHECKS (\d+)/\1$
const Bed=preload("res://maps/photoreal/CasimbuBedStones.gd")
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
	var w=load("res://maps/MapBase.gd").new()
	w.scanned=true
	w.stone_scan="dark_rock"
	Bed.add(w,poses,tint)
	var seat:Array=w.seated(poses.map(Bed.WornStone.lie))
	var laid:=0
	for node in w.get_children():
		if not node.has_meta("casimbu_bed"):continue
		var d:Dictionary=node.get_meta("casimbu_bed")
		var mesh:Mesh=node.multimesh.mesh
		check(mesh.surface_get_arrays(0)==Bed.WornStone.of(d.variant,true).surface_get_arrays(0),"the place's own stone")
		for p:Transform3D in d.poses:
			laid+=1
			var from:int=seat.find(p)
			check(from>=0 and from%6==d.variant,"every stone where it was asked for")
			var a:AABB=p*mesh.get_aabb()
			check(node.multimesh.custom_aabb.encloses(a),"conservative AABB")
			check(node.layers==(4 if a.end.y<=Bed.MIRROR_CLEARANCE else 1),"waterline layer")
	check(laid==poses.size(),"and none left out")
	# Skipping make() leaves its unparented light, viewport and camera to be freed here.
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
		check(tri(n.multimesh.mesh)<=220,"a pebble is cheap: %d"%tri(n.multimesh.mesh))
		for p:Transform3D in d.poses:
			var a:AABB=p*n.multimesh.mesh.get_aabb()
			check(n.multimesh.custom_aabb.encloses(a),"map tile AABB")
			check(n.layers==(4 if a.end.y<=Bed.MIRROR_CLEARANCE else 1),"map waterline")
			check(d.source_cell.x==floori(p.origin.x/Bed.TILE) and d.source_cell.z==floori(p.origin.z/Bed.TILE),"map tile")
	check(counts[1]+counts[4]==546 and counts[4]>counts[1],"most of the bed lies clear of the mirror: %s"%[counts])
	print("MAP bed counts ",counts," tiles ",tiles)
	world.free()
	print("CASIMBU BED CHECKS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
