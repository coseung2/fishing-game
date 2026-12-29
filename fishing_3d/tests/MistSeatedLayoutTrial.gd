extends "res://tools/CheckedTree.gd"
## CI: (?m)^MIST_SEATED_LAYOUT: [1-9]\d* checks, 0 failures$
## Isolated cache-hit/miss contracts. The actual Mist plant/terrain regression
## trials exercise geometric seating; this checks that replay never recooks
## a recorded list, retains action order and restores the cumulative report.
const Seat := preload("res://maps/photoreal/mist/MistPlantSeat.gd")
const Baked := preload("res://maps/Baked.gd")
var checks := 0
var failures := 0
class World extends Node3D:
	var bake := Baked.new()
	var clear_calls := 0
	var rng := RandomNumberGenerator.new()
	func keep(part: String, make: Callable) -> Variant:
		return bake.keep(part, make)
	func clear_of_ledges(poses: Array, hard: float) -> Array:
		clear_calls += 1
		return poses.filter(func(t: Transform3D) -> bool: return t.origin.x >= 0.0 and (hard == 0.0 or t.origin.z != 7.0))
func check(ok: bool, why: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("MIST_SEATED_FAIL ",why)
func _initialize():
	run.call_deferred()
func pose(x:float,y:float,z:float)->Transform3D:
	return Transform3D(Basis(Vector3.UP,0.37).scaled(Vector3(0.8,1.4,1.1)),Vector3(x,y,z))
func run():
	var live:=World.new()
	live.rng.seed=12345
	var rng:=live.rng.state
	var input:Array=[pose(0,2,7),pose(-1,2,5),pose(2,2,9)]
	var other:Array=[pose(19,4,3),pose(-3,1,2)]
	var report:Dictionary={"scanned":12,"moved":2,"unresolved":1,"max_before":0.2,"max_after":0.03,"max_move":0.22}
	live.set_meta("mist_plant_seat_report",report.duplicate(true))
	Baked.recording=true
	var first:=Seat.layout(live,"grass",input,0.0)
	var second:=Seat.layout(live,"grass",other,0.0)
	var hard:=Seat.layout(live,"branch",input,0.45)
	Baked.recording=false
	check(first==[input[0],input[2]],"live first filtered poses preserve order")
	check(second==[other[0]],"same id second invocation distinct")
	check(hard==[input[2]],"hard path preserves original filtering")
	check(live.clear_calls==3 and live.rng.state==rng,"live filtering does not draw RNG")
	check(live.bake.parts.has("mist_seated_cover_grass_0") and live.bake.parts.has("mist_seated_cover_grass_1"),"stable per-call keys")
	var raw:=var_to_bytes(live.bake.parts)
	var replay:=World.new()
	replay.bake.parts=bytes_to_var(raw)
	replay.rng.seed=12345
	check(Seat.layout(replay,"grass",input,0.0)==first,"recorded first list exact")
	check(Seat.layout(replay,"grass",other,0.0)==second,"recorded second list exact")
	check(Seat.layout(replay,"branch",input,0.45)==hard,"recorded hard list exact")
	check(replay.clear_calls==0 and replay.rng.state==rng,"hits skip filters without RNG advancement")
	check(replay.get_meta("mist_plant_seat_report",{})==report,"cumulative report restored on hit")
	check(var_to_bytes(replay.bake.parts)==raw,"replay did not mutate stored parts")
	var missing:=World.new()
	missing.bake.parts=bytes_to_var(raw)
	missing.bake.parts.erase("mist_seated_cover_grass_0")
	check(Seat.layout(missing,"grass",input,0.0)==first and missing.clear_calls==1,"missing record uses live path")

	var beds:Dictionary={"fern":[input[0]],"shrub":[input[1]],"grass":[input[2]],"herb":other}
	var made_calls:=[0]
	var make:=func()->Dictionary:
		made_calls[0]+=1
		return beds.duplicate(true)
	var slopes:=World.new()
	slopes.set_meta("mist_plant_seat_report",report.duplicate(true))
	Baked.recording=true
	var final_beds:=Seat.slope_layouts(slopes,make)
	Baked.recording=false
	check(final_beds==beds and made_calls[0]==1,"first slope recipe retained exact lists")
	check(slopes.bake.parts.size()==1 and slopes.bake.parts.has("mist_seated_slopes_0"),"only final slope lists stored")
	var replay_slopes:=World.new()
	replay_slopes.bake.parts=bytes_to_var(var_to_bytes(slopes.bake.parts))
	check(Seat.slope_layouts(replay_slopes,make)==final_beds and made_calls[0]==1,"slope hit avoids regenerating raw beds")
	check(replay_slopes.get_meta("mist_plant_seat_report",{})==report,"slope cumulative report restored")
	live.free();replay.free();missing.free();slopes.free();replay_slopes.free()
	print("MIST_SEATED_LAYOUT: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
