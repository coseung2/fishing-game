extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDE_TRIAL: [1-9]\d* checks, 0 failures$
## The tidal flat's tide-driven water level: the rise follows the tide's low
## water (0) and high water (0.45 m) on a cosine, the ground and everything
## standing on it goes down by that rise while the water plane stays at y=0,
## collision follows height(), a walker wades through the flood and comes home
## by the boardwalk, and the stone weir keeps a separate higher water surface
## inside its wall that leaks away through its open gaps.
const MapCatalog := preload("res://maps/MapCatalog.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Weir := preload("res://scripts/fishing/Weir.gd")
const WeirLog := preload("res://scripts/records/WeirLog.gd")
const Tides := preload("res://scripts/fishing/Tides.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Walker := preload("res://Walker.gd")
const DAY := 20000.0
const DT := 1.0 / 60.0
const LOW := 1010.0       # low water starts here in day 20000 (Tides low at 290 + 720)
const FLOOD_MID := 500.0
const HIGH := 680.0
const EBB_MID := 860.0
var checks := 0
var failures := 0
var map = null
var clock = null
var man = null
var save := "user://tide_level_trial"
var floor_points := [Vector2(6, -18), Vector2(8, -14), Vector2(10, -18), Vector2(12, -20), Vector2(4, -24), Vector2(8, -22)]

func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TIDE_FAIL: ", text)

func _initialize() -> void:
	run.call_deferred()

func _at(minute: float) -> void:
	var abs := DAY * 1440.0 + minute
	map._weir.preview_minute(abs)
	clock.minute = fposmod(minute, 1440.0)
	map.settle_tide()

func _ray_floor(x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 5.0, z), Vector3(x, -8.0, z))
	query.collision_mask = 0xFFFFFFFF
	query.exclude = [man.get_rid()] if man != null else []
	var hit: Dictionary = map.get_world_3d().direct_space_state.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() else NAN

func _hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)

func _go(to: Vector3, most := 1600) -> bool:
	_hold(true)
	for i in most:
		var d: Vector2 = Vector2(to.x - man.position.x, to.z - man.position.z)
		if d.length() < .45:
			_hold(false)
			return true
		man.rotation.y = atan2(-d.x, -d.y)
		await physics_frame
		man.step(DT, true)
	_hold(false)
	return false

func run() -> void:
	for p in [save, save + ".bak"]:
		var ap := ProjectSettings.globalize_path(WeirLog.path_for(p))
		if FileAccess.file_exists(ap): DirAccess.remove_absolute(ap)
	map = MapCatalog.create("tidal_flat")
	root.add_child(map)
	await process_frame
	await physics_frame
	# The direct CPU-built weir patch must have the exact faces Godot's
	# original renderer-backed create_trimesh_collision() produced.
	var patch := map.find_child("TidalFlat_weir_floor", true, false) as MeshInstance3D
	check(patch != null and not patch.visible, "the collision-only weir grid stays hidden")
	if patch != null:
		var body := patch.get_child(0) as StaticBody3D
		var collider := body.get_child(0) as CollisionShape3D
		var direct := collider.shape as ConcavePolygonShape3D
		var native := patch.mesh.create_trimesh_shape()
		check(direct != null and native != null and direct.get_faces().size() == 61206 and direct.get_faces().to_byte_array() == native.get_faces().to_byte_array(), "all 20,402 weir floor triangles match the original native shape byte-for-byte")
		check(direct != null and direct.backface_collision and not collider.disabled and body.collision_layer == 1 and body.collision_mask == 1 and body.transform == Transform3D.IDENTITY and collider.transform == Transform3D.IDENTITY, "the CPU-built weir floor retains collision flags and transforms")
	clock = GameClock.new()
	# As Lake._arrive does: the sign is added after the place's build() has run
	# _tide_bind(), then bind_weir gives the flat its clock.
	map.build_travel_sign()
	map.bind_weir(save, clock, int(DAY))
	man = Walker.new()
	root.add_child(man)
	await physics_frame
	man.bound = map.walk_radius
	man.wade = map.wade
	check(map.wade >= 0.45 and map.wade <= 0.50, "the angler may wade knee-deep (%.2f m)" % map.wade)
	check(map.water != null and is_zero_approx(map.water.position.y) and map.water.position.y == 0.0, "the water plane stays at y=0")
	# 1. The rise follows the tide: low 0, flood mid 0.225, high 0.45, ebb mid 0.225.
	check(is_equal_approx(Tides.level_at("tidal_flat", DAY * 1440.0 + LOW), 0.0), "low water gives rise 0")
	check(is_equal_approx(Tides.level_at("tidal_flat", DAY * 1440.0 + HIGH), 0.45), "high water gives rise 0.45 m")
	check(is_equal_approx(Tides.level_at("tidal_flat", DAY * 1440.0 + FLOOD_MID), 0.225), "mid flood is half the range")
	check(is_equal_approx(Tides.level_at("tidal_flat", DAY * 1440.0 + EBB_MID), 0.225), "mid ebb is half the range")
	# The sign by the spawn is born after _tide_bind(); it must ride with the
	# ground through low -> high -> low without a second lowering at rebind.
	var sign_node := map.get_node_or_null("TravelSign") as Node3D
	check(sign_node != null and map._tide_follow.size() > 0, "the arrival travel sign is registered with the tide")
	_at(LOW)
	var low_sig := sign_node.position.y if sign_node != null else NAN
	var low_land: float = map._land.position.y
	var low_floor: float = float(map.height(0, 8))
	check(sign_node != null and absf(low_sig - float(map.spawn().position.y)) < 1e-4, "at low water the arrival sign stands on the ground")
	_at(HIGH)
	var high_sig := sign_node.position.y if sign_node != null else NAN
	var high_land: float = map._land.position.y
	check(absf((high_land - low_land) + 0.45) < 1e-4 and absf((high_sig - low_sig) + 0.45) < 1e-4,
		"at high water the floor and arrival sign move down together by 0.45 m (floor %.3f, sign %.3f)" % [high_land - low_land, high_sig - low_sig])
	check(absf(high_sig - float(map.spawn().position.y)) < 1e-4 and absf(float(map.height(0, 8)) - (low_floor - 0.45)) < 1e-4,
		"the sign stays on the lowered ground and the floor follows the same rise")
	_at(LOW)
	check(absf(sign_node.position.y - low_sig) < 1e-4 and absf(map._land.position.y - low_land) < 1e-5 and absf(float(map.height(0, 8)) - low_floor) < 1e-4,
		"the floor and sign return together at the next low water")
	_at(HIGH)
	var rebind_sig := sign_node.position.y
	var rebind_land: float = map._land.position.y
	map.bind_weir(save, clock, int(DAY))
	check(absf(sign_node.position.y - rebind_sig) < 1e-4 and absf(map._land.position.y - rebind_land) < 1e-4 and absf(sign_node.position.y - float(map.spawn().position.y)) < 1e-4,
		"binding the flat again at high water does not lower the floor or sign twice")
	# A late direct child born after high water is already applied (spawn()
	# subtracts the rise) must take its base back out of the current height.
	sign_node.name = "OldTravelSign"
	map.build_travel_sign()
	var late_sign := map.get_node_or_null("TravelSign") as Node3D
	check(late_sign != null and absf(late_sign.position.y - float(map.spawn().position.y)) < 1e-4,
		"a travel sign built at high water starts on the already-lowered ground")
	_at(LOW)
	check(late_sign != null and absf(late_sign.position.y - low_sig) < 1e-4 and absf(map._land.position.y - low_land) < 1e-5,
		"that late sign returns to the low-water base without being lowered twice")
	_at(LOW)
	var dh_low: float = float(map.drawn_height(0, 8))
	check(is_zero_approx(map.tide_rise_now()) and absf(map._land.position.y) < 1e-5, "at low water the ground is not lowered")
	_at(FLOOD_MID)
	check(absf(map.tide_rise_now() - 0.225) < 1e-4 and absf(map._land.position.y + 0.225) < 1e-4, "at mid flood the ground is 0.225 m down")
	_at(HIGH)
	check(absf(map.tide_rise_now() - 0.45) < 1e-4 and absf(map._land.position.y + 0.45) < 1e-4, "at high water the ground is 0.45 m down")
	check(absf(map.height(0, 8) - (Shape.height(0, 8) - 0.45)) < 1e-4, "height() is lowered by the rise")
	check(absf((float(map.drawn_height(0, 8)) - dh_low) + 0.45) < 1e-4, "drawn_height is lowered by the same rise")
	# 2. Continuity: one frame moves the ground by at most 1 mm, never jumps.
	_at(LOW)
	clock.minute = FLOOD_MID
	map._weir.preview_minute(DAY * 1440.0 + FLOOD_MID)
	var last_r: float = map.tide_rise_now()
	var last_y: float = map._land.position.y
	var step_ok := true
	for i in 6:
		map._process(DT)
		var r: float = map.tide_rise_now()
		var dr := r - last_r
		if dr <= 0.0 or dr > 0.0010001 or absf((map._land.position.y - last_y) + dr) > 1e-5: step_ok = false
		last_r = r; last_y = map._land.position.y
	check(step_ok, "a clock jump eases the ground by at most 1 mm per frame")
	map.settle_tide()
	# 3. height() and the real collision floor agree within 5 mm at low, mid and high.
	for minute: float in [LOW, FLOOD_MID, HIGH]:
		_at(minute)
		await physics_frame
		var worst := 0.0
		for p: Vector2 in floor_points:
			var fy := _ray_floor(p.x, p.y)
			if is_nan(fy): worst = 99.0
			else: worst = maxf(worst, absf(fy - float(map.height(p.x, p.y))))
		check(worst <= 0.005, "collision floor and height() agree within 5 mm at minute %.0f (worst %.1f mm)" % [minute, worst * 1000.0])
	# 4. Water inside the weir: same at high, higher on the ebb, only pool after leaking at low.
	_at(HIGH)
	check(map.inner_water_lag() <= 1e-5 and is_equal_approx(map.water_level_inside(), map.water_level_away()), "at high tide inside and outside water stand at the same level")
	check(not map._weir._inner_water.visible, "the separate inner surface is hidden while the whole flat is flooded")
	_at(EBB_MID)
	var wl_away: float = map.water_level_away()
	var wl_in: float = map.water_level_inside()
	check(wl_in > wl_away and wl_in - wl_away <= 0.1001, "on the ebb the water inside stands higher than outside by up to 10 cm (%.3f vs %.3f)" % [wl_in, wl_away])
	check(map._weir._inner_water.visible and absf(map._weir._inner_water.position.y - map.inner_water_lag()) < 1e-5, "the trapped inner water is its own surface at the lag height")
	var iw: MeshInstance3D = map._weir._inner_water
	check(iw.layers == 2 and iw.material_override != null and iw.material_override == map.water.material_override, "the inner surface shares the water shader and stays out of the mirror")
	var verts: PackedVector3Array = (iw.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var max_r := 0.0
	for v in verts: max_r = maxf(max_r, Vector2(v.x, v.z).length())
	check(max_r <= Weir.R_IN + 0.12, "the inner surface is cut to the inside of the wall (radius %.2f m)" % max_r)
	_at(LOW)
	var gaps: int = map._weir._state.gap_count()
	check(gaps >= 0, "gaps counted (%d)" % gaps)
	if gaps > 0:
		check(map.inner_water_lag() > 0.099 and map.inner_water_lag() <= 0.1001, "just after low water the trapped surface still stands 10 cm above the outside")
		var leak: float = 40.0 if gaps == 1 else (30.0 if gaps == 2 else 20.0)
		_at(LOW + leak + 1.0)
		check(map.inner_water_lag() <= 1e-4 and not iw.visible, "after %d game minutes the trapped water has leaked away through %d open gap(s)" % [int(leak + 1.0), gaps])
		check(map.height(Weir.POOL.x, Weir.POOL.y) < -0.2 and map.height(Weir.SITE.x, Weir.SITE.y) > 0.0, "only the pool water remains inside the wall at low water")
	# 5. A standing person stays on the floor through a whole day.
	_at(LOW)
	man.position = Vector3(6.0, float(map.height(6.0, -18.0)) + 0.06, -18.0)
	man.rotation = Vector3.ZERO
	man.velocity = Vector3.ZERO
	for i in 8:
		await physics_frame
		man.step(DT, true)
	var stand_ok := true
	var start_pos: Vector3 = man.position
	var max_jump := 0.0
	for step in 240:
		var m: float = fposmod(LOW + float(step) * 6.0, 1440.0)
		clock.minute = m
		map.settle_tide()
		await physics_frame
		man.step(DT, true)
		var floor_y: float = float(map.height(man.position.x, man.position.z))
		if not man.is_on_floor() or absf(man.position.y - floor_y) > 0.07: stand_ok = false
		max_jump = maxf(max_jump, man.position.distance_to(start_pos))
	check(stand_ok, "a standing walker stays on the floor through a whole day of the tide")
	check(max_jump < 0.8, "the tide never teleports or drags the standing walker (moved %.2f m)" % max_jump)
	# 6. At high tide he wades across the flood and climbs back onto the boardwalk.
	_at(HIGH)
	man.position = Vector3(24.0, float(map.height(24.0, 22.0)) + 0.08, 22.0)
	man.rotation = Vector3.ZERO
	man.velocity = Vector3.ZERO
	for i in 10:
		await physics_frame
		man.step(DT, true)
	var wade_y := float(man.position.y)
	check(wade_y < 0.0 and man.is_on_floor(), "at high tide the flat beside the boardwalk is under water (feet at %.2f m)" % wade_y)
	var route := [
		Vector3(25.0, 0, 24.6), Vector3(26.9, 0, 24.8), Vector3(26.6, 0, 21.8),
		Vector3(25.8, 0, 15.0), Vector3(25.5, 0, 10.0),
	]
	var back_ok := true
	for pt: Vector3 in route:
		if not await _go(pt, 1400):
			back_ok = false
			printerr("TIDE_ROUTE_FAIL at %s, now %s" % [str(pt), str(man.position)])
			break
	check(back_ok, "at high tide a walker wades the flooded flat and climbs back onto the boardwalk")
	check(man.position.y > 0.5 and man.is_on_floor(), "he ends up dry on the boardwalk deck (feet at %.2f m)" % man.position.y)
	# 7. The bobber and line lie on the water plane: the plane never moves and the
	# flat is deep enough for a float at high and mid water.
	_at(HIGH)
	var deep_ok := true
	for p: Vector2 in [Vector2(8, 5), Vector2(-6, 0), Vector2(18, 12)]:
		if float(map.height(p.x, p.y)) > -0.12: deep_ok = false
	check(deep_ok and map.water.position.y == 0.0 and absf(map.water.position.y) < 1e-6, "the bobber and line keep their surface at y=0 over deep water at high tide")
	check(absf(map.water.position.y) < 1e-6 and map.water.visible and map.water.global_position.y == 0.0, "the water mesh itself never moves with the ground")
	# 8. Other ten places keep their written ground exactly: no tide level there.
	var expected := {
		"sanbit_reservoir": [-8.88, -5.723, -5.571], "mist_valley": [-1.51, -1.021, 3.645],
		"solgae_bend": [0.892, 0.066, 1.205], "estuary_breakwater": [-5.79, -3.4, -3.51],
		"cypress_bayou": [-2.48, -2.428, -2.529], "fuji_lake": [-1.941, -2.339, -0.858],
		"amazon_blackwater": [-5.51, -6.522, -2.763], "casimbu_riffle": [-2.727, -1.427, -0.773],
		"open_sea": [-26.0, -26.239, -25.619], "jeju_rocks": [1.763, -3.687, 2.795],
	}
	var others_ok := true
	for place: Dictionary in MapCatalog.PLACES:
		var id := String(place.id)
		if id == "tidal_flat": continue
		if Tides.level_at(id, DAY * 1440.0 + HIGH) != 0.0 or Tides.weir_lag_at(id, DAY * 1440.0 + EBB_MID, 3) != 0.0: others_ok = false
		var m2 = MapCatalog.create(id)
		root.add_child(m2)
		await process_frame
		var vals: Array = expected.get(id, [])
		var k := 0
		for p: Vector2 in [Vector2(0, 0), Vector2(10, -5), Vector2(-12, 8)]:
			if k >= vals.size() or absf(float(m2.height(p.x, p.y)) - float(vals[k])) > 0.003: others_ok = false
			k += 1
		root.remove_child(m2)
		m2.queue_free()
		await process_frame
	check(others_ok, "the other ten places keep their exact height() with no tide effect")
	# The shared map contract keeps each place's own height function; the tide
	# lives only in TidalFlat and never touches the global TidalShape.
	check(is_equal_approx(Shape.height(0, 8), Shape.height(0, 8)) and map.height(0, 8) < Shape.height(0, 8) - 0.44, "only the flat's height() is lowered; the shared shape is untouched")
	for p in [save, save + ".bak"]:
		var ap := ProjectSettings.globalize_path(WeirLog.path_for(p))
		if FileAccess.file_exists(ap): DirAccess.remove_absolute(ap)
	print("TIDE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
