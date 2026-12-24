extends SceneTree
## Godot 4.6.1 structural check, not a photoreal/RTX gate.
## --headless --path fishing_3d --audio-driver Dummy --script res://tools/scenery/fuji/ridges/validate.gd
const R := preload("res://assets/photoreal/fuji/ridges/FujiRidges.gd")
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error("FUJI_RIDGE_FAIL: "+message)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world = load("res://maps/FujiLake.gd").new()
	world.noise.seed=2236
	world.noise.frequency=.05
	var im := load(R.DIR+"kawaguchi_relief.png") as Image
	check(im != null and im.get_width()==R.N and im.get_height()==R.OFF.size() and im.get_format()==Image.FORMAT_RGBA8,"raw lossless terrain Image")
	if failed: world.free(); quit(1); return
	var begin:=Time.get_ticks_usec()
	var d:=R.shape(world,im)
	var pts:PackedVector3Array=d.points
	var nm:PackedVector3Array=d.normals
	var seam:=0.0
	var winding:=0
	var front_min:=999.0
	for i in R.N:
		var p:=pts[R.N+i]
		seam=maxf(seam,absf(float(world.height(p.x,p.z))-p.y))
	for j in R.OFF.size():
		for i in R.N:
			var i0:=j*R.N+i
			check(pts[i0].is_finite() and nm[i0].y>0.0 and absf(nm[i0].length()-1.0)<.005,"normal or height")
			check(maxf(absf(pts[i0].x),absf(pts[i0].z))>118.0,"overlap enters the authored area")
			if j==R.OFF.size()-1: continue
			var right:=j*R.N+(i+1)%R.N
			if (pts[i0+R.N]-pts[i0]).cross(pts[right]-pts[i0]).y>=0.: winding+=1
			if (pts[i0+R.N]-pts[right]).cross(pts[right+R.N]-pts[right]).y>=0.: winding+=1
	# Keep the low foreground bank and a separate shoulder in front of the
	# existing ~14-degree summit. These are survey/mesh angle checks, not
	# claims about final silhouettes once trees, water and weather are drawn.
	var profiles:=[]
	var more_than_one:=0
	for az:int in [-45,-30,-15,-6,0,15,30,45]:
		var col:=posmod(roundi(az*R.N/360.0),R.N)
		var angles:=[-90.0,-90.0,-90.0]
		for j in R.OFF.size():
			var p:=pts[j*R.N+col]
			var radial:=Vector2(p.x+3.0,p.z-12.5).length()
			var layer:=0 if radial<320 else (1 if radial<700 else 2)
			angles[layer]=maxf(angles[layer],rad_to_deg(atan2(p.y-2.62,radial)))
		if maxf(angles[1],angles[2])>angles[0]+.35: more_than_one+=1
		if az==-6: check(angles.max()<8,"foothills mask the real volcano")
		profiles.append("%d:[%.1f,%.1f,%.1f]" % [az,angles[0],angles[1],angles[2]])
	check(more_than_one>=4,"forested ridge has no separate depth layers")
	print("FUJI_RIDGE_PROFILE near<320m,middle<700m,distant degrees ",", ".join(profiles))
	var shape_us:=Time.get_ticks_usec()-begin
	check(seam<.011,"authored rim deviation %.4f" % seam)
	check(winding==0,"%d inverted or degenerate triangles" % winding)
	var host:=Node3D.new()
	var material:=ShaderMaterial.new()
	material.shader=R.SHADER
	R._land(host,d,material)
	check(host.get_child_count()==R.SECTORS,"sector count")
	var poses:=R._stand_poses(world,d)
	var counts:=R._groves(world,host,poses)
	var counts2:=0
	var land_tris:=0
	var tree_tris:=0
	var mirror_shapes:=0
	var digest:=PackedByteArray()
	for node in host.get_children():
		if node is MeshInstance3D:
			var lm: Mesh=node.mesh
			land_tris+=lm.surface_get_array_index_len(0)/3
		elif node is MultiMeshInstance3D:
			check((node.layers & 1)!=0,"tree missing from reflection layer")
			if node.layers & 1: mirror_shapes+=1
			var mm:MultiMesh=node.multimesh
			var tris:=0
			for s in mm.mesh.get_surface_count(): tris+=mm.mesh.surface_get_array_index_len(s)/3
			tree_tris+=tris*mm.instance_count
			counts2+=mm.instance_count
	# Dummy rendering cannot read back instance transforms on this engine.
	# Test the submitted transforms, not an identity supplied by Dummy.
	for key:String in poses:
		for pose:Transform3D in poses[key]:
			var pos:=pose.origin
			front_min=minf(front_min,Vector2(pos.x,pos.z).length())
			check(float(world.shore(pos.x,pos.z))>.5 and pos.y>=.40,"wet grove")
			digest.append_array(var_to_bytes(pos))
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(digest)
	check(land_tris==45056 and counts2>320 and counts2<1700 and tree_tris<650000,"geometry budget")
	var report:="%d land tris, %d trees, %d tree tris, %d terrain/%d mirror-visible grove batches, %.3fm rim deviation, min root radius %.2fm, shape %.1fms; %s roots %s" % [land_tris,counts2,tree_tris,R.SECTORS,mirror_shapes,seam,front_min,shape_us/1000.,JSON.stringify(counts),ctx.finish().hex_encode()]
	print("FUJI_RIDGE ", report)
	host.free()
	world.free()
	quit(1 if failed else 0)
