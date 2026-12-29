extends "res://tools/CheckedTree.gd"
## CI: (?m)^SEA_BOAT_TRIAL: [1-9]\d* checks, 0 failures$
## The helm of the open sea (Helm, OpenSea): throttle, inertia, the rudder
## that answers late, her turn, bow lift and heel; she turns at the origin
## while the sea shifts past her; she stops short of the islet, the buoy and
## the other boats and is held inside 1.5 km; the angler climbs to the upper
## helm with E, turns with the deck, and a cast out keeps its place in the
## sea; leaving the place and coming back puts her at her berth again.
## Numbers reached (knots, seconds, metres, degrees) are printed. No save
## file of a player is read; the trials run in a fresh user folder.

const LAKE := preload("res://Lake.tscn")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Helm := preload("res://scripts/fishing/Helm.gd")
const UpperHelm := preload("res://maps/photoreal/UpperHelm.gd")
const Boils := preload("res://scripts/fishing/Boils.gd")
const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
const DT := 1.0 / 60.0
const ISLET_POS := Vector2(-62.0, -95.0)
const BUOY_POS := Vector2(28.0, -38.0)
const FLEET_POS := Vector2(-46.0, -62.0)

var checks := 0
var failures := 0
var last_splash := Vector3.INF


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SEA_BOAT_FAIL: ", what)


func run() -> void:
	helm_numbers()
	await map_drive()
	await lake_checks()
	print("SEA_BOAT_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# --- The helm's own numbers -----------------------------------------------------

func helm_numbers() -> void:
	var h := Helm.new()
	# W pushes the lever to full ahead and she gathers way to her 14 knots.
	var to10 := -1.0
	var to14 := -1.0
	for i in 60 * 20:
		h.step(DT, 1.0, 0.0)
		var s := i * DT
		if to10 < 0.0 and h.speed_knots() >= 10.0: to10 = s
		if to14 < 0.0 and h.speed_knots() >= 13.9: to14 = s
	check(absf(h.throttle - 1.0) < 1e-6, "W pushes the lever to full ahead")
	check(h.speed_knots() > 13.9 and h.speed_knots() <= Helm.AHEAD_KN + .001, "full ahead is about 14 knots: %.2f" % h.speed_knots())
	check(to10 > 3.0 and to10 < 14.0 and to14 > to10 and to14 < 20.0, "she gathers way: 10 kn at %.1f s, 14 kn at %.1f s" % [to10, to14])
	check(h.bow_lift > .12 and h.bow_lift <= Helm.LIFT_MAX + 1e-5, "her bow lifts at full way: %.2f m" % h.bow_lift)
	# Inertia: the lever back to stop; she carries on and eases down.
	var from := h.pos
	while h.throttle > 0.0:
		h.step(DT, -1.0, 0.0)
	var on_lever_stop := h.pos.distance_to(from)
	var coast_kn := h.speed_knots()
	check(on_lever_stop > 3.0 and coast_kn > 8.0, "bringing the lever to stop she still carries way: %.1f kn, %.1f m on" % [coast_kn, on_lever_stop])
	var stop_s := 0.0
	while h.speed > .02 and stop_s < 30.0:
		h.step(DT, 0.0, 0.0)
		stop_s += DT
	var total_stop := h.pos.distance_to(from)
	check(h.speed <= .02 and stop_s > 1.5 and stop_s < 12.0, "and coasts to a stop in %.1f s" % stop_s)
	check(total_stop > 10.0 and total_stop < 45.0, "the whole stop runs %.1f m" % total_stop)
	check(h.bow_lift < .01, "and her bow comes down as she stops: %.3f m" % h.bow_lift)
	# S pushes her astern.
	for i in 60 * 12: h.step(DT, -1.0, 0.0)
	check(absf(h.throttle + 1.0) < 1e-6 and h.speed < 0.0, "S pushes her astern")
	check(absf(-h.speed_knots() - Helm.ASTERN_KN) < .15, "full astern is about %.1f knots: %.2f" % [Helm.ASTERN_KN, -h.speed_knots()])
	check(h.bow_lift < .01, "no bow lift going astern")
	print("SEA_BOAT helm: 10 kn in %.1f s, 14 kn in %.1f s, stop %.1f m in %.1f s, astern %.1f kn" % [to10, to14, total_stop, stop_s, -h.speed_knots()])

	# Turning: the rudder comes over late, the turn builds, the circle holds.
	var t := Helm.new()
	for i in 60 * 12: t.step(DT, 1.0, 0.0)
	var yaw0 := t.yaw
	t.step(DT, 0.0, 1.0)
	check(absf(t.rudder) < .05, "the rudder starts late: %.3f after one step" % t.rudder)
	check(absf(t.turn_rate) < .05, "and the turn starts later: %.3f rad/s after one step" % t.turn_rate)
	for i in 59: t.step(DT, 0.0, 1.0)
	check(t.rudder > .85, "the rudder comes over inside a second: %.2f" % t.rudder)
	check(t.yaw < yaw0 and t.turn_rate < 0.0, "D turns her to starboard (yaw falling)")
	check(absf(t.turn_rate) < absf(Helm.TURN_MAX) * .9, "the turn builds rather than jumps: %.3f rad/s after a second" % t.turn_rate)
	for i in 60 * 6: t.step(DT, 0.0, 1.0)
	var rate := absf(t.turn_rate)
	var radius := absf(t.speed / t.turn_rate)
	var quarter := deg_to_rad(90.0) / rate
	check(absf(radius - Helm.TURN_RADIUS) < 1.5, "full rudder at full way turns on a %.1f m radius" % radius)
	check(rate > .20 and rate <= Helm.TURN_MAX + 1e-5, "turn rate %.3f rad/s (%.1f deg/s)" % [rate, rad_to_deg(rate)])
	check(quarter > 3.0 and quarter < 9.0, "a quarter turn takes %.1f s" % quarter)
	check(absf(t.heel) > .02 and absf(t.heel) <= Helm.HEEL_MAX + 1e-5, "she leans into the turn, small: %.3f rad" % t.heel)
	var heel_turn := t.heel
	# Let the helm go: it centres slowly and the turn dies away.
	var r0 := t.rudder
	for i in 30: t.step(DT, 0.0, 0.0)
	check(t.rudder < r0 - .1 and t.rudder > .1, "let go, the helm centres slowly: %.2f after half a second" % t.rudder)
	for i in 60 * 4: t.step(DT, 0.0, 0.0)
	check(absf(t.rudder) < .01 and absf(t.turn_rate) < .01, "and is amidships in a few seconds: %.3f, %.3f" % [t.rudder, t.turn_rate])
	check(absf(t.heel) < .01, "her lean settles too: %.3f rad" % t.heel)
	print("SEA_BOAT turn: full way %.1f kn, %.1f deg/s, radius %.1f m, quarter turn %.1f s, heel %.3f rad, lift %.2f m" % [t.speed_knots(), rad_to_deg(rate), radius, quarter, heel_turn, t.bow_lift])


# --- The sea she drives through -------------------------------------------------

## Drives her from `from` straight at `target` at full throttle until stopped
## or `seconds` are up; gives her place and clearance.
func drive_at(map: Node3D, target: Vector2, from: Vector2, seconds: float) -> Dictionary:
	map.helm_reset(from, atan2(-(target.x - from.x), -(target.y - from.y)))
	map.helm.throttle = 1.0
	var peak := 0.0
	var t := 0.0
	while t < seconds:
		map.helm_step(DT, 0.0, 0.0)
		peak = maxf(peak, map.helm.speed_knots())
		t += DT
	return {'at': map.helm.pos, 'clear': map.helm.pos.distance_to(target), 'speed': map.helm.speed, 'peak': peak, 't': t}


func map_drive() -> void:
	var map: Node3D = MapCatalog.create("open_sea")
	root.add_child(map)
	await process_frame
	check(map.get("helm") is Helm and map.sea_parent() == map.get("sea_root"), "the open sea has a helm and its sea side")
	# The upper helm model stands on the roof under the boat's visual, and the
	# game's ladder, floor, eye and wheel are the kit's own anchors.
	var kit: Dictionary = UpperHelm.get_anchors(UpperHelm.ROOT_DEFAULT, map.DECK)
	check(map._upper_helm != null and map._upper_helm.get_parent() == map._boat_visual, "the upper helm hangs under the boat's visual")
	check(map._upper_helm.position.is_equal_approx(UpperHelm.ROOT_DEFAULT), "the upper helm stands on the wheelhouse roof")
	check(map.HELM_LADDER.is_equal_approx(kit.ladder_foot) and map.HELM_FLOOR.is_equal_approx(kit.stand) and map.HELM_EYE.is_equal_approx(kit.eye) and map.HELM_WHEEL.is_equal_approx(kit.wheel_pivot), "the helm's places come from UpperHelm.get_anchors")
	check(absf(map.HELM_LADDER.x + .94) < 1e-6 and absf(map.HELM_LADDER.z - 5.35) < 1e-6 and absf(map.HELM_LADDER.y - map.DECK) < 1e-6, "the ladder foot is on deck at x -0.94: %s" % str(map.HELM_LADDER))
	check(absf(map.helm_eye_height() - UpperHelm.EYE_HEIGHT) < 1e-6, "the eye stands %.2f m over the helm floor" % map.helm_eye_height())
	check(map.helm_stand_at().distance_to(Vector3(.10, map.DECK + 2.383, 2.87)) < .01, "the angler stands on the platform at the wheel: %s" % str(map.helm_stand_at()))
	check(map.helm_ladder_near(Vector3(-.94, map.DECK + .04, 5.35)) and not map.helm_ladder_near(Vector3(-.65, map.DECK + .04, 6.65)), "the ladder's reach is round the new ladder, not the travel sign")
	# The wheel, lever and dials follow the helm's state.
	var wheel: Node3D = map._upper_helm.get_node("Wheel")
	var lever: Node3D = map._upper_helm.get_node("ThrottleLever")
	var speed_needle: Node3D = map._upper_helm.get_node("SpeedGauge/Needle")
	var rpm_needle: Node3D = map._upper_helm.get_node("RPMGauge/Needle")
	var wheel_tilt: float = wheel.rotation.x
	check(map._upper_helm.has_node("SpeedGauge/TrollSpeedBand"), "the speed dial carries a colour band for the trolling window")
	map.helm_reset()
	map.helm.rudder = 1.0
	map.helm.throttle = 1.0
	map.helm.speed = Helm.AHEAD
	map.helm.rev = 1.0
	map._apply_boat()
	check(absf(wheel.rotation.z + map.WHEEL_TURN) < 1e-5 and absf(wheel.rotation.x - wheel_tilt) < 1e-6, "full starboard rudder turns the wheel: %.2f rad, base tilt kept" % wheel.rotation.z)
	check(absf(lever.rotation.x + map.LEVER_TURN) < 1e-5, "full ahead pushes the lever forward: %.2f rad" % lever.rotation.x)
	check(absf(speed_needle.rotation.z - deg_to_rad(-40.0)) < 1e-4, "14 knots reads full on the speed dial: %.1f deg" % rad_to_deg(speed_needle.rotation.z))
	check(absf(rpm_needle.rotation.z - deg_to_rad(-40.0)) < 1e-4, "full revs reads full on the RPM dial: %.1f deg" % rad_to_deg(rpm_needle.rotation.z))
	map.helm.rudder = -.5
	map.helm.throttle = -.5
	map.helm.speed = Helm.AHEAD * .5
	map.helm.rev = .5
	map._apply_boat()
	check(absf(wheel.rotation.z - map.WHEEL_TURN * .5) < 1e-5 and absf(lever.rotation.x - map.LEVER_TURN * .5) < 1e-5, "half port and half astern turn the wheel and lever the other way")
	check(absf(speed_needle.rotation.z - deg_to_rad(90.0)) < 1e-4 and absf(rpm_needle.rotation.z - deg_to_rad(90.0)) < 1e-4, "7 knots and half revs read half on the dials: %.1f deg" % rad_to_deg(speed_needle.rotation.z))
	map.helm.speed = -2.3
	map.helm.rev = 0.0
	map._apply_boat()
	check(absf(speed_needle.rotation.z - deg_to_rad(220.0)) < 1e-4 and absf(rpm_needle.rotation.z - deg_to_rad(220.0)) < 1e-4, "astern and stopped rest at the dials' zero")
	map.helm_reset()
	# Driving ahead turns the hull and moves the sea the other way.
	map.helm_reset()
	map.helm.throttle = 1.0
	for i in 60 * 8:
		map.helm_step(DT, 0.0, 1.0)
	check(map.helm.pos.length() > 12.0, "driving ahead carries her out into the sea: %.1f m" % map.helm.pos.length())
	check(map.sea_root.position.is_equal_approx(Vector3(-map.helm.pos.x, 0.0, -map.helm.pos.y)), "the sea shifts past her by her own place")
	check(is_equal_approx(map._boat_body.rotation.y, map.helm.yaw) and is_equal_approx(map._boat_visual.rotation.y, map.helm.yaw), "the boat's body and look turn with her helm")
	check(map.boat_at() == map.helm.pos and map.boat_forward().is_equal_approx(map.helm.forward()) and is_equal_approx(map.boat_speed(), map.helm.speed) and is_equal_approx(map.boat_knots(), map.helm.speed_knots()), "the wake reads her place, way and speed")
	check(map.sea_blocked(ISLET_POS.x, ISLET_POS.y) and map.sea_blocked(BUOY_POS.x, BUOY_POS.y) and map.sea_blocked(FLEET_POS.x, FLEET_POS.y) and not map.sea_blocked(200.0, 200.0), "the islet, the buoy and the other boats are taken water")
	check(map.cast_blocked(Vector3(ISLET_POS.x - map.helm.pos.x, 0.0, ISLET_POS.y - map.helm.pos.y)), "a cast is refused on the islet as the sea shows it")
	# The day's boils stand in the sea's own coordinates, wherever she has sailed.
	var before := var_to_str(Boils.plan(map, 7))
	map.helm_reset(Vector2(180.0, -40.0), 1.1)
	var after := var_to_str(Boils.plan(map, 7))
	check(before == after, "the day's boils are the same wherever the boat lies")
	check(map.sea_origin() == Vector2(180.0, -40.0) and map.sea_at(0.0, 0.0) == Vector2(180.0, -40.0), "the sea's coordinates include her place")

	# Obstacles: she slows of herself and stops short, never touching them.
	var islet := drive_at(map, ISLET_POS, ISLET_POS + Vector2(-120.0, 0.0), 90.0)
	check(islet.speed > -.02 and islet.speed < .08, "the islet stops her: %.3f m/s" % islet.speed)
	check(islet.clear > 17.0 + Helm.BOAT_R and islet.clear < 17.0 + Helm.BOAT_R + Helm.STOP_M + .8, "she stops %.1f m from the islet's middle (clear of her rock)" % islet.clear)
	check(islet.peak > 12.5, "she reaches %.1f kn before she starts to slow for it" % islet.peak)
	var buoy := drive_at(map, BUOY_POS, BUOY_POS + Vector2(120.0, 0.0), 90.0)
	check(buoy.speed > -.02 and buoy.speed < .08, "the buoy stops her: %.3f m/s" % buoy.speed)
	check(buoy.clear > 1.4 + Helm.BOAT_R and buoy.clear < 1.4 + Helm.BOAT_R + Helm.STOP_M + .8, "she stops %.1f m from the buoy" % buoy.clear)
	var fleet := drive_at(map, FLEET_POS, FLEET_POS + Vector2(0.0, 120.0), 90.0)
	check(fleet.speed > -.02 and fleet.speed < .08, "another boat stops her: %.3f m/s" % fleet.speed)
	check(fleet.clear > 6.5 * .92 + Helm.BOAT_R and fleet.clear < 6.5 * .92 + Helm.BOAT_R + Helm.STOP_M + .8, "she stops %.1f m from the other boat's middle" % fleet.clear)
	# Turning away from an obstacle lets her go on again.
	map.helm_reset(Vector2(-88.0, -95.0), PI * .5)
	map.helm.throttle = 1.0
	map.helm.speed = 4.0
	for i in 60 * 2:
		map.helm_step(DT, 0.0, -1.0)
	check(map.helm.speed > 1.0, "turned away from the islet she gathers way again: %.2f m/s" % map.helm.speed)
	print("SEA_BOAT stops: islet %.1f m clear (%.1f kn peak), buoy %.1f m, other boat %.1f m" % [islet.clear - 17.0, islet.peak, buoy.clear, fleet.clear])

	# The sea's edge: she is held inside 1.5 km of her berth, gently.
	map.helm_reset(Vector2.ZERO, 0.0)
	map.helm.throttle = 1.0
	var far := 0.0
	var edge_s := 0.0
	while edge_s < 420.0 and map.helm.pos.length() < 1499.5:
		map.helm_step(.25, 0.0, 0.0)
		far = maxf(far, map.helm.pos.length())
		edge_s += .25
	var at_edge: float = map.helm.pos.length()
	var edge_speed: float = map.helm.speed
	check(at_edge > 1485.0 and at_edge <= 1500.001, "she stops before the 1.5 km edge: %.1f m after %.0f s" % [at_edge, edge_s])
	check(absf(edge_speed) < .12, "her way out is cut to nothing there: %.3f m/s" % edge_speed)
	# Backing away is free.
	map.helm.throttle = -1.0
	for i in 40:
		map.helm_step(.25, 0.0, 0.0)
	check(map.helm.pos.length() < at_edge - 3.0, "she backs away from the edge: %.1f m" % map.helm.pos.length())
	print("SEA_BOAT edge: %.1f m at %.0f s, %.3f m/s there, back to %.1f m" % [at_edge, edge_s, edge_speed, map.helm.pos.length()])
	map.queue_free()
	await process_frame


# --- On the lake: climbing up, the deck turning, a line out, coming back -------

func push_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e, true)


func tap(code: Key) -> void:
	push_key(code, true)
	push_key(code, false)


func hold(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(root.size) * .5
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func tick(lake: Node) -> void:
	await physics_frame
	lake._physics_process(DT)


## The key labels (and any short word) shown in the helm's keycap panel now.
func helm_key_labels(lake: Node) -> Array:
	var out: Array = []
	for l: Node in lake.helm_keys.find_children("*", "Label", true, false): out.append(str(l.text))
	return out


func has_keys(labels: Array, keys: Array) -> bool:
	for k: String in keys:
		if not k in labels: return false
	return true


func lake_checks() -> void:
	var lake: Node = LAKE.instantiate()
	root.add_child(lake)
	await process_frame
	lake.set_physics_process(false)
	check(lake.travel("open_sea"), "the lake travels to the boat")
	var w: Node3D = lake.w
	check(w.get("helm") is Helm and lake.screen == "intro", "the boat waits at her berth on arrival")
	mouse(true)
	mouse(false)
	check(lake.screen == "play" and lake.f.phase == "idle", "play begins at her berth")

	# E at the foot of the ladder climbs to the upper helm and E climbs back.
	var p = lake.p
	lake.p.position = w.helm_ladder_at()
	lake.p.velocity = Vector3.ZERO
	check(w.helm_ladder_near(p.global_position), "the ladder foot is on deck where the angler stands")
	check(Vector2(w.helm_ladder_at().x, w.helm_ladder_at().z).length() < p.bound, "the ladder foot lies inside the angler's bound")
	check(not lake._near_travel_sign(), "the ladder foot is clear of the travel sign")
	check(absf(w.helm_ladder_at().x + .94) < 1e-5 and absf(w.helm_ladder_at().z - 5.35) < 1e-5, "the ladder foot is the kit's new ladder at x -0.94: %s" % str(w.helm_ladder_at()))
	# At the foot of the ladder one E keycap stands, as at any interaction.
	lake._show_helm_keys()
	check(lake.helm_keys.visible and helm_key_labels(lake) == ["E"], "an E keycap stands at the ladder's foot: %s" % str(helm_key_labels(lake)))
	check(not w.helm_ladder_near(Vector3(-.65, w.DECK + .04, 6.65)), "the travel sign is outside the ladder's reach")
	lake.p.position = Vector3(-.65, w.DECK + .04, 6.65)
	check(lake._near_travel_sign(), "the travel sign still answers E by itself")
	lake._show_helm_keys()
	check(not lake.helm_keys.visible, "no helm keycap stands at the travel sign")
	lake.p.position = w.helm_ladder_at()
	lake.p.velocity = Vector3.ZERO
	lake._show_helm_keys()
	tap(KEY_E)
	check(lake._helm_up, "E at the foot of the ladder climbs to the helm")
	check(p.global_position.distance_to(w.helm_stand_at()) < .05, "the angler stands at the helm's floor")
	check(p.eye.global_position.distance_to(w.helm_eye_at()) < .02, "the eye is at the helm's height: %.2f m" % p.eye.global_position.y)
	check(absf(angle_difference(p.rotation.y, w.helm.yaw)) < .01, "facing the bow at the helm")
	check(absf(w.HELM_EYE.y - w.HELM_FLOOR.y - UpperHelm.EYE_HEIGHT) < 1e-4 and w.HELM_WHEEL.z < w.HELM_EYE.z, "the helm's wheel stands ahead of the angler's eye")
	# At the helm: W/S, A/D and E keycaps (no Q while no line holds her), and
	# the key guide at the right lists the helm's keys and the full list has a
	# helm and trolling group.
	lake._show_helm_keys()
	var helm_labels := helm_key_labels(lake)
	check(lake.helm_keys.visible and has_keys(helm_labels, ["W", "S", "A", "D", "E"]) and not "Q" in helm_labels, "the helm shows W/S, A/D, E keycaps only: %s" % str(helm_labels))
	check(lake.chrome.guide.moment() == "helm", "the key guide is on its helm moment")
	var helm_guide: Array = lake.chrome.guide.now_lines().map(func(line: Array) -> Array: return line[0])
	check(["W", "S"] in helm_guide and ["A", "D"] in helm_guide and ["E"] in helm_guide, "the key guide lists the helm keys: %s" % str(helm_guide))
	var has_group := false
	for group: Array in lake.chrome.guide.GROUPS:
		if group[0] == "조타와 트롤링":
			var rows: Array = group[1]
			has_group = rows.any(func(r: Array) -> bool: return r[0] == ["W", "S"]) and rows.any(func(r: Array) -> bool: return r[0] == ["A", "D"]) and rows.any(func(r: Array) -> bool: return r[0] == ["Q"])
	check(has_group, "the key list has helm and trolling entries")

	# W/D drive her: throttle up, rudder over to starboard; the angler at the
	# helm is carried around the origin with the deck.
	var yaw0: float = w.helm.yaw
	var rot0: float = p.rotation.y
	var pos0: Vector3 = p.global_position
	hold(KEY_W, true)
	hold(KEY_D, true)
	for i in 120:
		await tick(lake)
	hold(KEY_W, false)
	hold(KEY_D, false)
	var dyaw: float = w.helm.yaw - yaw0
	check(w.helm.throttle > 0.9 and w.helm.speed > .5, "W pushes the throttle up at the helm: %.1f kn" % w.helm.speed_knots())
	check(dyaw < -.01 and w.helm.turn_rate < 0.0, "D turns her to starboard: %.1f deg" % rad_to_deg(dyaw))
	check(absf(angle_difference(p.rotation.y - rot0, dyaw)) < .02, "the angler faces turn with the boat: %.3f vs %.3f rad" % [angle_difference(p.rotation.y - rot0, 0.0), dyaw])
	check(p.global_position.distance_to(w.helm_stand_at()) < .08, "the angler stays on the helm's floor as she turns")
	check(p.global_position.y > w.DECK + 2.0 and p.global_position.y < w.DECK + 2.5, "standing on the upper helm: y %.2f" % p.global_position.y)
	var sea_want: Vector3 = Vector3(-w.helm.pos.x, 0.0, -w.helm.pos.y)
	check(is_equal_approx(w._boat_body.rotation.y, w.helm.yaw) and w.sea_root.position.is_equal_approx(sea_want), "the hull's body and the sea follow the helm")
	check(w.helm.pos.length() > .08 and w.helm.rev > .2, "she moves out and her engine turns over")
	check(w._engine != null and w._engine.pitch_scale > .9 and w._engine.volume_db > -60.0, "the engine's note follows her revs: pitch %.2f, %.0f dB" % [w._engine.pitch_scale, w._engine.volume_db])
	# The wheel, lever and dials moved with the keys she was driven by.
	var helm_wheel: Node3D = w._upper_helm.get_node("Wheel")
	var helm_lever: Node3D = w._upper_helm.get_node("ThrottleLever")
	var helm_speed: Node3D = w._upper_helm.get_node("SpeedGauge/Needle")
	var helm_rpm: Node3D = w._upper_helm.get_node("RPMGauge/Needle")
	check(helm_wheel.rotation.z < -.1 and helm_lever.rotation.x < -.1, "W and D turned the lever and the wheel: %.2f, %.2f rad" % [helm_lever.rotation.x, helm_wheel.rotation.z])
	check(helm_speed.rotation.z < deg_to_rad(200.0) and helm_rpm.rotation.z < deg_to_rad(200.0), "the speed and RPM needles rose with her way and revs: %.1f, %.1f deg" % [rad_to_deg(helm_speed.rotation.z), rad_to_deg(helm_rpm.rotation.z)])
	check(w._upper_helm.global_transform.basis.is_equal_approx(w._boat_visual.global_transform.basis), "the upper helm turns and leans with the boat")
	print("SEA_BOAT helm at sea: %.2f kn, %.1f deg in 2 s, engine pitch %.2f %.0f dB, wheel %.2f rad, lever %.2f rad, dials %.1f/%.1f deg" % [w.helm.speed_knots(), rad_to_deg(dyaw), w._engine.pitch_scale, w._engine.volume_db, helm_wheel.rotation.z, helm_lever.rotation.x, rad_to_deg(helm_speed.rotation.z), rad_to_deg(helm_rpm.rotation.z)])

	# E climbs down to the foot of the ladder on deck again.
	tap(KEY_E)
	check(not lake._helm_up, "E at the helm climbs down")
	check(p.global_position.distance_to(w.helm_ladder_at()) < .05, "back on the deck at the ladder's foot")
	for i in 4:
		await tick(lake)
	check(p.is_on_floor() and Vector2(p.position.x, p.position.z).length() <= p.bound, "deck floor and bound hold")

	# With no one at the helm she keeps her way: the angler on deck turns with
	# her (feet, heading, both inside her bound and on the deck floor).
	lake._stand(w.spawn())
	var deck_pos: Vector3 = p.global_position
	var deck_rot: float = p.rotation.y
	var deck_yaw: float = w.helm.yaw
	w.helm.rudder = 1.0
	w.helm.steer = 1.0
	w.helm.turn_rate = -.22
	w.helm.speed = 3.5
	w.helm.throttle = .5
	for i in 60:
		await tick(lake)
	var turn2: float = w.helm.yaw - deck_yaw
	check(turn2 < -.05, "she turns on with no one at the helm: %.1f deg" % rad_to_deg(turn2))
	var want_pos: Vector3 = Basis(Vector3.UP, turn2) * deck_pos
	check(p.global_position.distance_to(want_pos) < .35, "the angler on deck is carried round with her: %.2f m off" % p.global_position.distance_to(want_pos))
	check(absf(angle_difference(p.rotation.y - deck_rot, turn2)) < .05, "the angler on deck faces turn with her")
	check(p.is_on_floor() and Vector2(p.position.x, p.position.z).length() <= p.bound, "still on deck inside her bound: %.2f m" % Vector2(p.position.x, p.position.z).length())

	# A float cast out keeps its place in the sea when she drifts and turns;
	# its stance turns with the deck, and its splash falls at the float.
	w.helm_reset()
	w.helm.throttle = .5
	w.helm.speed = 2.5
	w.helm.rudder = 1.0
	w.helm.steer = 1.0
	w.helm.turn_rate = -.2
	lake._stand(w.spawn())
	lake.f.bail_open = true
	lake.f.rig = "float"
	lake.f.phase = "wait"
	lake.f.timer = -30.0
	lake.f.index = 0
	lake.f.story = null
	lake.f.start = p.eye.global_position
	lake.f.target = Vector3(3.0, 0.0, 14.5)
	lake.f.bob = lake.f.target
	lake.f.stance = p.position
	lake.f._spot_place = "open_sea"
	lake.f._cast_rig = "float"
	lake.f._cast_bait = "worm"
	lake.f.spot_conditions = {}
	var abs_target: Vector2 = Vector2(lake.f.target.x, lake.f.target.z) + w.helm.pos
	var stance0: Vector3 = lake.f.stance
	var deck_turn0: float = w.helm.yaw
	var deck_from: Vector3 = p.global_position
	for i in 60:
		await tick(lake)
	var turn3: float = w.helm.yaw - deck_turn0
	check(turn3 < -.05, "she drifts on and turns with the float out: %.1f deg" % rad_to_deg(turn3))
	check((Vector2(lake.f.target.x, lake.f.target.z) + w.helm.pos).distance_to(abs_target) < .02, "the float's mark stays where it fell in the sea")
	check(lake.f.bob.distance_to(lake.f.target) < .8, "the float rides at its mark: %.2f m off" % lake.f.bob.distance_to(lake.f.target))
	check(lake.f.stance.distance_to(Basis(Vector3.UP, turn3) * stance0) < .05, "the cast's stance turns with the deck")
	check(p.global_position.distance_to(Basis(Vector3.UP, turn3) * deck_from) < .5, "the angler with a cast out is carried with the deck")
	check(p.is_on_floor() and Vector2(p.position.x, p.position.z).length() <= p.bound, "and stays inside the bound")
	# A splash at the float is thrown at the float's place in the world.
	last_splash = Vector3.INF
	var splash_count := [0]
	var catcher := func(at: Vector3, _force: float) -> void:
		last_splash = at
		splash_count[0] += 1
	w.splashed.connect(catcher)
	lake._throw_water(Vector3(lake.f.bob.x, w.swell_at(lake.f.bob.x, lake.f.bob.z), lake.f.bob.z), "bite")
	check(splash_count[0] >= 1 and last_splash.distance_to(Vector3(lake.f.bob.x, w.swell_at(lake.f.bob.x, lake.f.bob.z), lake.f.bob.z)) < .02, "the splash falls at the float's place")

	# A rod laid on its stand with a float out: the stand turns with the deck,
	# its float stays in the sea, and the throttle does not answer until it is
	# gathered. (LaidCast keeps fishing by its own clock.)
	w.helm_reset()
	lake.f.cancel()
	lake.f.bail_open = true
	lake.f.phase = "wait"
	lake.f.timer = -25.0
	lake.f.target = Vector3(-2.5, 0.0, 13.0)
	lake.f.start = p.eye.global_position
	lake.f.bob = lake.f.target
	lake.f.stance = p.position
	lake.f.rig = "float"
	lake.f._cast_rig = "float"
	lake.f._cast_bait = "worm"
	lake.f._spot_place = "open_sea"
	lake.f.spot_conditions = {}
	var slot: int = lake.camp.hand
	lake.camp.press(slot)
	check(lake.camp.laid(slot) and lake.camp.hand == -1 and lake.camp.casts[slot] is LaidCast, "a float rod laid on its stand (LaidCast)")
	var cast = lake.camp.casts[slot]
	var stand: Node3D = lake.camp.stands[slot]
	var stand0: Vector3 = stand.global_position
	var laid_abs: Vector2 = Vector2(cast.target.x, cast.target.z) + w.helm.pos
	# Climbing to the helm with a float out is allowed; W does not move her.
	lake.p.position = w.helm_ladder_at()
	lake.p.velocity = Vector3.ZERO
	tap(KEY_E)
	check(lake._helm_up, "the helm can be climbed to with a line out")
	# A line out holds her: the helm's keycaps add Q (gather the rig).
	lake._show_helm_keys()
	var blocked_labels := helm_key_labels(lake)
	check(lake.helm_keys.visible and has_keys(blocked_labels, ["W", "S", "A", "D", "E", "Q"]) and "채비 거두기" in blocked_labels, "with a line out the helm shows the Q keycap too: %s" % str(blocked_labels))
	hold(KEY_W, true)
	for i in 30:
		await tick(lake)
	hold(KEY_W, false)
	check(w.helm.throttle < 1e-6 and absf(w.helm.speed) < .01, "with a float out the throttle does not answer: %.2f, %.3f" % [w.helm.throttle, w.helm.speed])
	# Now set her drifting and turning: the stand turns, the float stays in
	# the sea, and the laid rod's take throws water where its float lies.
	w.helm.rudder = 1.0
	w.helm.steer = 1.0
	w.helm.turn_rate = -.22
	w.helm.speed = 3.0
	var laid_yaw0: float = w.helm.yaw
	for i in 60:
		await tick(lake)
	var turn4: float = w.helm.yaw - laid_yaw0
	check(turn4 < -.05, "she drifts on with the laid rod out: %.1f deg" % rad_to_deg(turn4))
	check(stand.global_position.distance_to(Basis(Vector3.UP, turn4) * stand0) < .05, "the rod's stand turns with the deck")
	check((Vector2(cast.target.x, cast.target.z) + w.helm.pos).distance_to(laid_abs) < .02, "the laid float keeps its place in the sea")
	check((Vector2(cast.bob.x, cast.bob.z) + w.helm.pos).distance_to(laid_abs) < .5, "and so does the line on it")
	last_splash = Vector3.INF
	cast.phase = "wait"
	cast.timer = -.001
	await tick(lake)
	check(last_splash.x < INF and Vector2(last_splash.x, last_splash.z).distance_to(Vector2(cast.bob.x, cast.bob.z)) < .02, "the laid rod's bite splashes at its float")
	check((Vector2(last_splash.x, last_splash.z) + w.helm.pos).distance_to(laid_abs) < .5, "and that splash is where the float lies in the sea")
	w.splashed.disconnect(catcher)
	tap(KEY_E)
	check(not lake._helm_up, "E climbs down again")

	# Leaving the place gathers everything; coming back she lies at her berth.
	check(lake.camp.laid_count() == 1, "the laid rod is still out")
	var old_w := w
	var was_pos: Vector2 = w.helm.pos
	check(was_pos.distance_to(Vector2.ZERO) > .01 or absf(w.helm.yaw) > .01, "she had left her berth before leaving")
	check(lake.travel("sanbit_reservoir"), "the lake leaves for the reservoir")
	check(lake.camp.laid_count() == 0 and not lake._helm_up, "leaving gathers every rod and the helm")
	check(lake.travel("open_sea"), "and comes back to the boat")
	w = lake.w
	check(w != old_w and w.get("helm") is Helm, "a fresh world is built at the boat")
	check(w.helm.pos == Vector2.ZERO and w.helm.yaw == 0.0 and w.helm.speed == 0.0 and w.helm.throttle == 0.0, "she lies at her berth at rest again")
	check(w.sea_root.position == Vector3.ZERO and w._boat_body.rotation.y == 0.0 and w._boat_visual.rotation.y == 0.0, "the sea and the deck are at their berth too")
	check(lake.p.global_position.distance_to(w.spawn().position) < .05 and not lake._helm_up, "the angler arrives at the stern again")
	check(w.travel_sign_at.distance_to(Vector3(-.65, w.DECK + .04, 6.65)) < .05, "the travel sign is back on the stern deck")
	lake.queue_free()
	await process_frame
