extends SceneTree
const Island:=preload("res://assets/photoreal/fuji/ground/FujiIsland.gd")
func _initialize():run.call_deferred()
func run():
	var w=load("res://maps/FujiLake.gd").new()
	w.noise.seed=2236
	w.noise.frequency=.05
	w._ground_step=1.1
	w._ground_half=121.
	var old:Array=w._ground_shape(220,1.1,.55)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,old)
	w._land=MeshInstance3D.new()
	w._land.mesh=mesh
	var actual_before:=mesh.surface_get_arrays(0)
	w.add_child(w._land)
	var snaps:=PackedFloat64Array()
	for z in range(-20,21):
		for x in range(-20,21):
			var p:=Island.CENTER+Vector2(x,z)*.4
			snaps.append(w.drawn_height(p.x,p.y))
	var rng:=RandomNumberGenerator.new()
	rng.seed=3776
	var source:=[]
	for i in 26:
		var a:=rng.randf()*TAU
		var turn:=rng.randf()*TAU
		var size:=rng.randf_range(.6,1.4)
		source.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.3,.7,1.1)*size),Vector3(Island.CENTER.x+cos(a)*7.4,rng.randf_range(-.4,.3),Island.CENTER.y+sin(a)*7.4)))
	var poses:=Island.plan(w,source)
	var again:=Island.plan(w,source)
	var skin:=Island.skin(w,StandardMaterial3D.new())
	var fail:=0
	if poses!=again:fail+=1; printerr("nondeterministic")
	if poses.size()<20 or poses.size()>80:fail+=1;printerr("count")
	var maxr:=0.
	var max_base:=0.
	for row in poses:
		var t:Transform3D=row.pose
		var p:=Vector2(t.origin.x,t.origin.z)
		if Island.protected(p,row.span*.65):fail+=1
		var m:=Island._rock(row.variant)
		var arr:=m.surface_get_arrays(0)
		var low:=INF
		for v:Vector3 in arr[Mesh.ARRAY_VERTEX]:
			var world:=t*v
			maxr=maxf(maxr,Vector2(world.x,world.z).distance_to(Island.CENTER))
			low=minf(low,world.y)
		max_base=maxf(max_base,absf(low-row.support+.035))
	if maxr>9.0 or max_base>.001:fail+=1
	var vertices:PackedVector3Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var max_delta:=0.
	for v in vertices:
		max_delta=maxf(max_delta,absf(v.y-w.drawn_height(v.x,v.z)-.003))
	if max_delta>.0002 or w._land.mesh.surface_get_arrays(0)!=actual_before:fail+=1;printerr("surface")
	var forest:=0
	var path:=0
	var dry:=0
	var q:=0
	for z in range(-20,21):
		for x in range(-20,21):
			var p:=Island.CENTER+Vector2(x,z)*.4
			var h:float=w.drawn_height(p.x,p.y)
			if absf(h-snaps[q])>.00001:fail+=1
			q+=1
			if p.distance_to(Island.CENTER)>=7.2 or h<.03:continue
			dry+=1
			var c:=Island.dirt(p,h)
			if c.a>.5:forest+=1
			else:path+=1
	if forest<dry*.50 or path<20:fail+=1
	print("FUJI_ISLAND count=",poses.size()," max_r=",maxr," rock_burial_error=",max_base," patch_y_error=",max_delta," dry=",dry," forest=",forest," path=",path," failures=",fail)
	skin.free()
	w.free()
	quit(1 if fail else 0)
