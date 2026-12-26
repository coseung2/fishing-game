extends SceneTree
## Public map-data contract only: the shared fishing rules own behavior.
const Catalog=preload("res://maps/MapCatalog.gd")
var failures:=0
var checks:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr(msg)
func _initialize()->void: run.call_deferred()
func run()->void:
	for scanned in [false,true]:
		var w=Catalog.create("amazon_blackwater")
		w.scanned=scanned
		w.enable_private_construction_rng()
		w.make()
		var before=w._construction_rng.state
		var motion=w.motion_rng.state
		var d:Dictionary=w.fishing_features()
		check(d.kind=="igapo_cover" and d.cover.size()==70,"cover count")
		for i in 70:
			var t:Vector3=w._trunks[i]
			var c:Dictionary=d.cover[i]
			check(c.center==Vector3(t.x,0,t.z),"cover center")
			check(is_equal_approx(c.trunk_radius,t.y) and is_equal_approx(c.cast_clearance,t.y+.6),"radius")
			check(is_equal_approx(c.bed_depth,maxf(0.,-w.height(t.x,t.z))) and w.cast_blocked(c.center),"existing cast")
		for lane:Dictionary in d.casting_lanes:
			check(is_equal_approx(lane.stance.y,w.drawn_height(lane.stance.x,lane.stance.z)),"stance height")
			check(is_equal_approx(lane.depth,maxf(0.,-w.height(lane.target.x,lane.target.z))) and lane.cast_blocked==w.cast_blocked(lane.target),"target data")
			if scanned: check(lane.depth>.12 and not lane.cast_blocked,"scanned usable target")
		check(w.on_dock(d.leader_prep.x,d.leader_prep.z) and w.on_dock(d.canoe_approach.x,d.canoe_approach.z),"deck use")
		check(not w.on_dock(d.canoe_mooring.x,d.canoe_mooring.z) and w.cast_blocked(d.canoe_mooring),"mooring is not stance")
		check(w._construction_rng.state==before and w.motion_rng.state==motion,"read-only RNG")
		w.free()
	print("AMAZON_FEATURE_TRIAL: ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
