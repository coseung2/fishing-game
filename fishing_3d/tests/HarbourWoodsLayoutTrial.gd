extends "res://tools/CheckedTree.gd"
## CI: (?m)^HARBOUR_WOODS_LAYOUT_TRIAL: [1-9]\d* checks, 0 failures$
## Pure production scatter, immutable cache data, guard and RNG contract.
## Full-map readback is separately verified with the official baked input.
const Maps=preload("res://maps/MapCatalog.gd")
const Baked=preload("res://maps/Baked.gd")
const HarbourMap=preload("res://maps/EstuaryBreakwater.gd")
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",why)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var w=Maps.create("estuary_breakwater")
	w.scanned=true
	w.noise.seed=9003
	w.noise.frequency=.05
	w._lots.append(Rect2(-8,78,6,9))
	var stamp:String=w._woods_stamp()
	var rng:=RandomNumberGenerator.new()
	rng.seed=9021
	var fresh:Dictionary=w._woods_layout(rng)
	fresh.stamp=stamp
	var seed:=rng.state
	var shingle:Dictionary={'stamp':stamp,'seed':seed,'rows':w._woods_pebbles(rng),'rng':rng.state}
	check(HarbourMap._woods_layout_valid(fresh,stamp),"fresh tree layout accepted")
	check(HarbourMap._woods_shingle_valid(shingle,stamp,seed),"fresh shingle accepted")
	var tree_count:=0
	for poses in fresh.poses.values():tree_count+=poses.size()
	check(tree_count>1000,"nonempty actual tree scatter")
	check(shingle.rows[0].size()+shingle.rows[1].size()>1000,"nonempty shingle scatter")
	var copied:Dictionary=bytes_to_var(var_to_bytes(fresh))
	var stones:Dictionary=bytes_to_var(var_to_bytes(shingle))
	check(var_to_bytes(copied)==var_to_bytes(fresh),"tree round-trip exact")
	check(var_to_bytes(stones)==var_to_bytes(shingle),"shingle round-trip exact")
	var replay:=RandomNumberGenerator.new()
	replay.seed=9021
	replay.state=copied.rng
	check(replay.state==seed,"tree hit restores stream")
	check(var_to_bytes(w._woods_pebbles(replay))==var_to_bytes(stones.rows),"tree-hit/shingle-miss exact")
	check(replay.state==stones.rng,"shingle RNG exact")
	var poses_copy:Dictionary=copied.poses.duplicate(true)
	poses_copy.pine_a.clear()
	check(not copied.poses.pine_a.is_empty(),"cache data unaffected by mutable use")
	check(not HarbourMap._woods_layout_valid(null,stamp),"missing tree rejected")
	check(not HarbourMap._woods_layout_valid({"stamp":stamp},stamp),"shallow malformed tree rejected")
	check(not HarbourMap._woods_shingle_valid(null,stamp,seed),"missing shingle rejected")
	check(not HarbourMap._woods_shingle_valid({"stamp":stamp,"seed":seed},stamp,seed),"shallow malformed shingle rejected")
	check(not HarbourMap._woods_shingle_valid(stones,stamp,seed+1),"wrong RNG seed rejected")
	w._lots.append(Rect2(-10,80,8,11))
	var changed:String=w._woods_stamp()
	check(changed!=stamp and not HarbourMap._woods_layout_valid(copied,changed),"lot change rejects tree layout")
	check(not HarbourMap._woods_shingle_valid(stones,changed,seed),"lot change rejects shingle")
	w._lots.pop_back()
	w.noise.frequency=.07
	check(w._woods_stamp()!=stamp,"noise change invalidates")
	# This scoped fixture never calls weather(), which owns these in a normal build.
	for n:Node in [w.mirror,w.reflection,w.sun]:
		if n.get_parent()==null:n.free()
	w.free()
	print("HARBOUR_WOODS_LAYOUT_TRIAL: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
