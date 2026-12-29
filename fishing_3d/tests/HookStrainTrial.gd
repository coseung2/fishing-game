extends "res://tools/CheckedTree.gd"
## CI: Hook strain: 12 checks, 0 failures
## A fish too heavy for the leader its hook is tied on fights and then breaks
## off, in the ordinary fight in the real lake (CatchPressure, Angling._fray);
## on the right hook it comes in, and easing off gives a light rig a chance.
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/HookStrainTrial.gd
const RUNS := 6
const DT := 1.0 / 60.0
const Land := preload("res://tests/Land.gd")
var checks := 0
var failures := 0
var lake


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("STRAIN_FAIL: ", what)


func _initialize() -> void: run.call_deferred()


## Hooks a fish and fights it: held, the reel is never let go; eased, it is
## let go whenever the line grows tight. [landed, broken, seconds to a break]
func fight(id: String, cm: float, size: int, eased: bool) -> Array:
	var f = lake.f
	var landed := 0
	var broken := 0
	var took := []
	var warned := []
	var all := 0.0
	var pull := 0.0
	for i in RUNS:
		f.cancel()
		# Run every tackle/seed comparison from the same supported pier lip,
		# not wherever the previous angler walked when landing its catch.
		lake._stand({'position':Vector3(0,.585,23.35),'yaw':0.0})
		seed(100 + i)
		f.hook_size = size
		# Each fight on a new rig: a broken one is not cast again.
		for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
		f._spot_place = "sanbit_reservoir"
		f._cast_rig = "float"
		f.bail_open = false
		f.phase = "bite"
		f.index = f.catalog.find_custom(func(row): return row.species_id == id)
		f.start = lake.p.eye.global_position
		f.target = f.start - lake.p.basis.z * 15.0
		f.click(true, lake.p, lake.w)
		# Fix the length after the hook, and clear what the random roll set up
		# for a longer fish so the strike below resolves this exact fish.
		f.hooked_cm = cm
		f.tech.endurance = 0.0
		f.tech.remaining = 0.0
		f.state.erase('long_fight')
		f.state.erase('endurance_floor')
		f.struck.emit(f.initial)
		var time := 0.0
		var easing := false
		var first := -1.0
		while f.phase == "fight" and time < 450.0:
			var tight: float = f.state.tension
			# Easing lets the line go above 50 and takes it up again below 40.
			if eased: easing = tight > (40.0 if easing else 50.0)
			f.held = not easing
			f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
			time += DT
			if first < 0.0 and tight > .9 * f.line_limit(): first = time
			all += DT / RUNS
			pull += tight * DT / RUNS
		if f.phase == "land":
			# A heavy fish on a small hook is forced: no net, the rod lifts and parts the leader.
			var netted: bool = eased or size != 5
			if Land.finish(f, lake.p, lake.w, DT, 60.0, netted): landed += 1
			elif str(f.state.get("result", "")) in ["line_break", "leader_break"]:
				broken += 1
				took.append(time)
				warned.append(time - first)
		elif str(f.state.get("result", "")) == "line_break":
			broken += 1
			took.append(time)
			warned.append(time - first)
	took.sort()
	warned.sort()
	print("STRAIN %s %.0fcm hook %d %s: landed %d, broken %d of %d in %.0f s at %.0f%s" % [id, cm, size, "eased" if eased else "held",
		landed, broken, RUNS, all, pull / all, "" if took.is_empty() else ", after %.0f-%.0f s, %.1f s or more past nine tenths" % [took[0], took[-1], warned[0]]])
	return [landed, broken, 0.0 if took.is_empty() else took[0]]


func run() -> void:
	var folder := DirAccess.create_temp("hook-strain-XXXXXX")
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = folder.get_current_dir().path_join("save.json")
	lake.aquarium_save_path = folder.get_current_dir().path_join("decor.json")
	lake._shop_profile_dir = folder.get_current_dir()
	root.add_child(lake)
	await process_frame
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake.set_physics_process(false)
	lake._landed_once = true
	for call: Dictionary in lake.f.landed.get_connections(): lake.f.landed.disconnect(call.callable)

	var small := fight("bluegill", 17.0, 5, false)
	check(small[0] == RUNS, "a small fish comes in on the first hook")
	for giant: Array in [["mid_latitude_catfish", 58.0], ["northern_snakehead", 60.0]]:
		var held := fight(giant[0], giant[1], 5, false)
		check(held[1] >= RUNS - 1, "%s breaks the first hook's leader when forced" % giant[0])
		check(held[2] > 6.0, "%s fights before it breaks off: %.1f s" % [giant[0], held[2]])
		var right := fight(giant[0], giant[1], 9, false)
		check(right[0] >= RUNS - 2, "%s comes in on a hook made for it" % giant[0])
		var eased := fight(giant[0], giant[1], 5, true)
		check(eased[0] > held[0], "%s can be coaxed in on the first hook: %d" % [giant[0], eased[0]])
	fight("bluegill", 17.0, 12, false)
	check(lake.f.equipment.rows[lake.camp.hand][2] == 0.0, "a fish it is made for leaves the leader as it was")
	fight("mid_latitude_catfish", 90.0, 3, false)
	check(lake.f.equipment.rows[lake.camp.hand][2] == 1.0, "a broken leader has to be changed")
	await process_frame
	check(lake.message.text == lake.f.FRAYED, "the loss says the leader went, not the hook: " + lake.message.text)
	print("Hook strain: %d checks, %d failures" % [checks, failures])
	lake.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
