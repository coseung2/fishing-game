extends SceneTree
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
	# The same quarter-metre atlas still serves the armour, and now the beach
	# has a non-sentinel breaker zone at its actual bed contour on both sides.
	var old_surf:PackedByteArray=p._surf_map()
	var expanded:PackedByteArray=p._beach_surf_map()
	check(expanded.size()==Place.BEACH_SURF_W*Place.BEACH_SURF_D,"expanded surf size")
	var offset:=roundi((Place.SURF_X-Place.BEACH_SURF_X)/Place.SURF_STEP)
	var original_kept:=true
	for j in Place.SURF_D:
		for i in Place.SURF_W:
			var old_byte:int=old_surf[j*Place.SURF_W+i]
			if old_byte<255 or Place.SURF_X+(i+.5)*Place.SURF_STEP>=-6.0:
				if expanded[j*Place.BEACH_SURF_W+i+offset]!=old_byte: original_kept=false
	check(original_kept,"armour or quiet basin surf values changed")
	for x:float in [-78.0,83.0]:
		var i:=floori((x-Place.BEACH_SURF_X)/Place.SURF_STEP)
		var xc:float=Place.BEACH_SURF_X+(i+.5)*Place.SURF_STEP
		var lo:float=p.zs(xc)+p._east_shore(xc)-8.0
		var hi:float=lo+16.0
		for it in 22:
			var mid:float=(lo+hi)*.5
			if p._bed_distance(xc,mid)>0.0: hi=mid
			else: lo=mid
		var edge:float=(lo+hi)*.5
		var lap_j:=floori((edge-.60-Place.SURF_Z)/Place.SURF_STEP)
		var far_j:=floori((edge-12.0-Place.SURF_Z)/Place.SURF_STEP)
		check(expanded[lap_j*Place.BEACH_SURF_W+i]<40,"no breaker zone at real sand contour")
		check(expanded[far_j*Place.BEACH_SURF_W+i]==255,"beach froth reaches offshore")
	# MapBase.make normally parents these; the numeric probe never builds a scene.
	for owned: Node in [p.mirror, p.reflection, p.sun]:
		if owned.get_parent() == null: p.add_child(owned)
	p.free()
	print("SOLBARAM_STRAND %d checks / %d fail; section jump (2mm) %.5f m; shoal %.3f m; channel %.3f m" % [checks,failures,largest_step,seaward,landward])
	quit(int(failures>0))
