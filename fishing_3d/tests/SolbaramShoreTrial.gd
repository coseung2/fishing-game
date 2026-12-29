extends "res://tools/CheckedTree.gd"
## CI: (?m)^SOLBARAM_STRAND [1-9]\d* checks / 0 fail;
## Numeric/contract coverage only; a render and blind visual review are independent.
const Place := preload("res://maps/EstuaryBreakwater.gd")
var checks := 0
var failures := 0

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<=8: printerr(detail)

func _initialize() -> void:
	var p := Place.new()
	p.noise.seed = 9003
	p.noise.frequency = .05
	p.scanned = true
	var largest_step := 0.0
	var seaward := 0.0
	var landward := 0.0
	for xi in range(-115, 123):
		if xi > -12 and xi < 66: continue
		var x := float(xi)
		var datum: float = p.zs(x) + p._east_shore(x)
		var prev := -INF
		for zi in range(-48,49):
			var dz := float(zi)*.25
			var d: float = p._bed_distance(x,datum+dz)
			check(d > prev,"closed channel at %s/%s" % [xi,zi])
			if absf(dz)>=10.0: check(is_equal_approx(d,dz),"out-of-zone deformation")
			prev=d
		var left := datum-8.0
		var right := datum+8.0
		for it in 22:
			var mid := (left+right)*.5
			if p._bed_distance(x,mid)>0.0: right=mid
			else: left=mid
		var z: float=(left+right)*.5
		var h0: float=p.height(x,z-.001)
		var h1: float=p.height(x,z+.001)
		largest_step=maxf(largest_step,absf(h1-h0))
		check(h0<=.001 and h1>=-.001 and absf(h1-h0)<.005,"water/terrain mismatch at %s: %s, %s" % [xi,h0,h1])
		check(float(p.shore(x,z-.01))<0 and float(p.shore(x,z+.01))>0,"classification mismatch at %s" % xi)
		seaward=maxf(seaward,datum-z)
		landward=maxf(landward,z-datum)
	check(seaward>1.8 and landward>1.8,"shoals and channels need real planform displacement")
	for x: float in [-12.,0.,18.,40.,49.,54.,63.]:
		var shore_z := p.zs(x)+p._east_shore(x)
		for dz: float in [-6.,-1.,1.,6.]:
			check(is_equal_approx(p._bed_distance(x,shore_z+dz),dz),"quay/stream changed: %s" % x)
	check(p.cast_blocked(Vector3(0,0,-30)),"jetty became castable")
	check(p.cast_blocked(Vector3(40,0,-17)),"east jetty became castable")
	check(not p.cast_blocked(Vector3(-30,0,10)),"offshore cast became blocked")
	check(float(p.shore(54.,55.))<0 and float(p.height(54.,55.))<0,"river mouth closed")
	# No flat ribbon: the centre (offset zero) follows the exact bed contour,
	# and every strip sample sits on the actual triangulated ground before the
	# opt-in Surf shader lifts it to the moving wave.
	p._ground_step=1.3
	p._ground_half=149.5
	for bounds:Vector2 in [Vector2(-124.,-12.),Vector2(66.,142.)]:
		var mesh:ArrayMesh=p._strand_foam_mesh(bounds.x,bounds.y)
		check(mesh.get_surface_count()==1,"surf mesh surface count")
		var arrays:=mesh.surface_get_arrays(0)
		var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var cols:=ceili((bounds.y-bounds.x)/.5)+1
		check(v.size()==cols*29 and uv.size()==v.size() and idx.size()==(cols-1)*28*6,"surf mesh topology")
		var good_indices:=true
		for ix:int in idx:
			if ix<0 or ix>=v.size(): good_indices=false
		check(good_indices,"surf mesh index out of bounds")
		var grounded:=true
		var follows:=true
		for i in cols:
			var root:Vector3=v[i*29+16]
			if absf(p._bed_distance(root.x,root.z))>.001: follows=false
			for j in 29:
				var at:Vector3=v[i*29+j]
				if absf(at.y-p.drawn_height(at.x,at.z))>.001: grounded=false
		check(follows,"surf centre diverges from the bed contour")
		check(grounded,"surf mesh not aligned to drawn terrain")
		check(uv[0].is_equal_approx(Vector2.ZERO) and uv[uv.size()-1].is_equal_approx(Vector2.ONE),"surf UV endpoints")
	# MapBase.make normally parents these; the numeric probe never builds a scene.
	for owned: Node in [p.mirror, p.reflection, p.sun]:
		if owned.get_parent() == null: p.add_child(owned)
	p.free()
	print("SOLBARAM_STRAND %d checks / %d fail; section jump (2mm) %.5f m; shoal %.3f m; channel %.3f m" % [checks,failures,largest_step,seaward,landward])
	quit(int(failures>0))
