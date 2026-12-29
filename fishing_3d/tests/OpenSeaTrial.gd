extends "res://tools/CheckedTree.gd"
## CI: Open sea: 76 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/OpenSeaTrial.gd
## The boat is the only floor: the angler stands on its stern deck, the deck
## is walled by bulwarks, and the water all round is deep and open while the
## hull itself refuses a float. There is no shore anywhere. One real cast from
## the boat checks that open-sea bycatch and the line's water blocks run too.
const LAKE := preload("res://Lake.tscn")
const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('OPEN_SEA_FAIL: ', description)

func open_water(map, p: Vector3) -> bool:
	return map.height(p.x, p.z) <= -0.12 and not map.cast_blocked(p)

func run() -> void:
	var map = preload('res://maps/MapCatalog.gd').create('open_sea')
	root.add_child(map)
	await process_frame
	# Open, deep water every way round the boat.
	for a in 8:
		var dir := Vector3(sin(a * TAU / 8.0), 0, cos(a * TAU / 8.0))
		for r in [12.0, 30.0, 60.0]:
			var p: Vector3 = dir * r
			check(open_water(map, p), 'open at %s' % p)
			check(map.height(p.x, p.z) < -10.0, 'deep at %s' % p)
	# The hull refuses a float, bow to stern.
	for z in [map.BOW_Z, 0.0, map.STERN_Z]:
		check(map.cast_blocked(Vector3(0, 0, z)), 'hull refused at z %s' % z)
	# No shore anywhere: the spawn is on the deck, over the sea.
	var at: Vector3 = map.spawn().position
	check(map.shore(at.x, at.z) < 0.0 and map.shore(300, -300) < 0.0, 'no land')
	check(absf(at.x) < map.HALF_BEAM and at.z < map.STERN_Z and at.z > map.BOW_Z and at.y > map.DECK, 'spawn on the stern deck')
	# Facing aft, the cast goes out over open water.
	var ahead := Vector3(-sin(map.spawn().yaw), 0, -cos(map.spawn().yaw))
	check(open_water(map, at + ahead * 12.0), 'water ahead of the spawn is open')
	# The anchor line dives cleanly under the surface: no cut tip hanging above it.
	var boat := preload('res://maps/photoreal/CharterBoat.gd')
	var parts: Dictionary = boat.shape(true)
	var rope: PackedVector3Array = parts.rope[Mesh.ARRAY_VERTEX]
	var low := INF
	var low_z := 0.0
	var meets := false
	for q in rope:
		if q.y < low:
			low = q.y
			low_z = q.z
		if absf(q.y) < .06 and q.z < boat.BOW - 1.0:
			meets = true
	check(meets, 'the anchor line crosses the water surface in front of the bow')
	check(low < -0.9 and low_z < boat.BOW - 1.5, 'the anchor line ends well below the waterline (%.2f m at z %.2f)' % [low, low_z])
	# The stern anchor lamp is a real light of its own, dark by day and lit at night.
	var before: int = map._lights.size()
	map._stern_lamp(map._boat_visual)
	check(map._lights.size() == before + 1, 'the stern anchor lamp adds its own light')
	var lamp: OmniLight3D = map._lights[-1]
	check(lamp.position.distance_to(Vector3(-0.60, 2.40, 7.42)) < .001 and is_equal_approx(float(lamp.get_meta('full')), .19), 'the anchor lamp stands on the stern bulwark with a soft energy')
	check(absf(lamp.omni_range - 7.5) < .01 and absf(lamp.omni_attenuation - 1.70) < .01 and lamp.light_color.r > lamp.light_color.b, 'the anchor lamp casts a short warm pool')
	map._show_lamps(1.0)
	check(lamp.visible and is_equal_approx(lamp.light_energy, .19), 'the anchor lamp burns at night')
	map._show_lamps(0.0)
	check(not lamp.visible and lamp.light_energy == 0.0, 'the anchor lamp is dark by day')
	# The islands' warm side follows the sun (and the moon at night), not the hour of baking.
	map._islands()
	var sun_way := Basis.from_euler(map.sun.rotation).z
	check(map._isle_mat != null and (map._isle_mat.get_shader_parameter('sun_way') as Vector3).is_equal_approx(sun_way), 'the islands take the sun way of the hour they are made in')
	map.sun.rotation.y += 1.0
	map._process(0.0)
	sun_way = Basis.from_euler(map.sun.rotation).z
	check((map._isle_mat.get_shader_parameter('sun_way') as Vector3).is_equal_approx(sun_way), 'the islands turn their warm side with the sun and moon')
	# Islands keep a pale rock band below woods that clump and clear in patches.
	var offshore := preload('res://maps/photoreal/OffshoreRock.gd')
	var isle: Array = offshore.island(350.0, 80.0, 41, .30, 3)
	var verts: PackedVector3Array = isle[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = isle[Mesh.ARRAY_COLOR]
	var low_green := 0.0
	var low_n := 0
	var high_green := 0.0
	var high_n := 0
	var gmin := 1.0
	var gmax := 0.0
	for i in verts.size():
		var g := cols[i].r
		if verts[i].y < 4.0:
			low_green += g
			low_n += 1
		if verts[i].y > 25.0:
			high_green += g
			high_n += 1
		gmin = minf(gmin, g)
		gmax = maxf(gmax, g)
	check(low_n > 0 and high_n > 0 and low_green / float(low_n) < high_green / float(high_n) - .15, 'islands keep a bare rock band below their woods')
	check(gmax - gmin > .35, 'island woods break into irregular stands, not one flat cover')
	# The reef light stands on one round concrete base only 25 % wider than the
	# tower body, sunk into the rock: measure the rock surface at 32 points
	# round the base and hold the base bottom below the lowest of them by .5 m.
	check(absf(map.REEF_BASE_R - map.REEF_TOWER_R * 1.25) < .002, 'the reef light base is 25 % wider than the tower body')
	var reef: Array = offshore.reef(7021)
	var around := PackedVector2Array()
	for k in 32:
		var a := TAU * k / 32.0
		around.append(Vector2(map.REEF_BASE_AT.x + cos(a) * map.REEF_BASE_R, map.REEF_BASE_AT.z + sin(a) * map.REEF_BASE_R))
	var tops: PackedFloat32Array = offshore.surface_tops(reef, around)
	var lowest := INF
	var highest := -INF
	for k in 32:
		var h: float = map.ISLET.y + tops[k]
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	var base_top: float = map.ISLET.y + map.REEF_BASE_AT.y
	check(lowest > -900.0 and map.REEF_BASE_BOTTOM < lowest - 0.5, 'the reef light base bottom is inside the rock, over .5 m under its lowest point (%.2f m under)' % [lowest - map.REEF_BASE_BOTTOM])
	check(base_top - highest >= .4 and base_top - lowest <= 1.2, 'the reef light base shows .4-1.2 m above the rock all round (%.2f-%.2f m)' % [base_top - highest, base_top - lowest])
	map.queue_free()
	await process_frame
	await cast_on_boat()
	print('Open sea: %d checks, %d failures' % [checks, failures])
	quit(1 if failures else 0)

## One throw from the boat on the open sea: the line goes out over the water,
## a starfish clings in open_sea, the line and rig come back finite through the
## map's water blocks, and the bycatch is let go from the deck. Uses a scratch
## profile only, never a real save.
func cast_on_boat() -> void:
	var folder := OS.get_user_data_dir().path_join("open-sea-trial-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var lake = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	lake.haul.set_process(false)
	await process_frame
	var f = lake.f
	f.log_landed(5, 20.0)
	lake._landed_once = true
	check(lake.travel("open_sea") and lake.map_id == "open_sea", 'a fishing trip boards the boat on the open sea')
	await process_frame
	f.set_rig("bottom")
	lake.menu("play")
	f.cancel()
	f.bail_open = true
	f.click(true, lake.p, lake.w)
	f.tick(.7, lake.p)
	f.click(false, lake.p, lake.w)
	seed(5)
	for i in 600:
		if f.phase != "flight": break
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
	check(f.phase == "wait" and f.bob.is_finite() and open_water(lake.w, f.bob), 'one cast goes out over the open water from the boat')
	check(lake.w.get("blocks") != null, 'the boat prepares water blocks for the line')
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var one = null
	for k in 200:
		one = Bycatch.cling("open_sea", "bottom", "edge", rng)
		if one != null: break
	check(one != null and one.kind in ["amur_starfish", "bat_star"], 'an open-sea bycatch comes from the boat list')
	f.visitor = one
	if one != null: one.goes = 2.0
	f._visit_in = 0.0
	f.reel_up()
	check(f.phase == "retrieve" and f.clung != null and f.in_s >= 2.2 and f.in_s <= 10.0, 'the bycatch hangs on the line over the boat')
	var finite := true
	var steps := 0
	while lake.screen == "play" and f.phase == "retrieve" and steps < 700:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		lake.gear.update_gear(f, DT)
		lake.haul.follow(DT)
		steps += 1
		finite = finite and f.bob.is_finite()
		for q in lake.gear.hung_line: finite = finite and (q as Vector3).is_finite()
	check(finite and steps > 30, 'the line and bycatch come in without a bad point')
	check(lake.screen == "haul" and lake.haul.thing != null, 'the bycatch is brought up on the boat')
	if lake.screen == "haul":
		lake.haul._choose(0)
	check(lake.screen == "play", 'the bycatch is let go and the deck is back')
	f.cancel()
	lake.haul.clear()
	lake.free()
	await process_frame
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
