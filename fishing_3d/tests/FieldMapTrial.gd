extends "res://tools/CheckedTree.gd"
## CI: FIELD_MAP_TRIAL [1-9]\d* checks, 0 failures
## Coordinates, grid codes, pins, when the small strip shows, and the map's
## keys, pan, zoom and layout in the 1280x720 base (1.5x at 1920x1080).

const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const FieldPins := preload("res://scripts/geo/FieldPins.gd")
const MapData := preload("res://scripts/geo/MapData.gd")
const CompassStrip := preload("res://ui/CompassStrip.gd")
const CatchLog := preload("res://scripts/records/CatchLog.gd")
const FieldMap := preload("res://ui/FieldMap.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")

var checks := 0
var failures := 0
var now := {"screen": "play", "phase": "idle", "helm_up": false, "at": Vector2.ZERO, "yaw": 0.0}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	printerr("FIELD_MAP_FAIL ", what)


func _key(code: Key, shift := false, alt := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.shift_pressed = shift
	e.alt_pressed = alt
	e.pressed = true
	return e


func _button(index: MouseButton, at: Vector2, pressed := true) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.position = at
	e.pressed = pressed
	return e


func _run() -> void:
	_geo()
	_grid()
	_pins()
	_compass_rule()
	await _screens()
	_keys()
	print("FIELD_MAP_TRIAL %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _geo() -> void:
	var local := GeoFrame.new({"map_id": "a"})
	_check(not local.is_real(), "no metadata is a local grid")
	_check(not GeoFrame.new({"crs": "utm52n", "origin_east_m": 1, "origin_north_m": 2}).is_real(), "no version, not real")
	_check(local.place_words(Vector2(3, -4)) == "153 : 154", "local words")
	var real := GeoFrame.new({"map_id": "r", "geo_version": "1", "water_body_id": "w", "crs": "utm52n",
		"origin_east_m": 300000.0, "origin_north_m": 4100000.0})
	var point := real.to_geo(Vector2(10, -20))
	_check(real.is_real() and point.east_m == 300010.0 and point.north_m == 4100020.0, "x is east, z is minus north")
	_check(point.map_id == "r" and point.water_body_id == "w" and point.geo_version == "1", "the record keeps its ids")
	_check(real.from_geo(point).distance_to(Vector2(10, -20)) < .01, "round trip")
	for pair: Array in [[0.0, 0.0], [PI * .5, 270.0], [PI, 180.0], [-PI * .5, 90.0]]:
		_check(absf(wrapf(GeoFrame.heading_deg(pair[0]) - pair[1], -180.0, 180.0)) < .01, "heading at %s" % pair[0])
	_check(absf(GeoFrame.relative_deg(Vector2.ZERO, 0.0, Vector2(5, 0)) - 90.0) < .01, "+x is on the right at yaw 0")
	_check(absf(GeoFrame.relative_deg(Vector2.ZERO, PI * .5, Vector2(-5, 0))) < .01, "-x is ahead turned left")
	_check(GeoFrame.relative_words(0.0) == "앞" and GeoFrame.relative_words(-35.0) == "왼쪽 35°" \
		and GeoFrame.relative_words(179.0) == "뒤", "direction words")


func _pins() -> void:
	var pins := FieldPins.new()
	_check(FieldPins.clean({"id": "x", "kind": "school", "at": Vector2.ZERO}).is_empty(), "no fish kinds")
	_check(FieldPins.clean({"id": "x", "kind": "rod", "at": Vector2.INF}).is_empty(), "no endless pin")
	_check(FieldPins.clean({"id": "x", "kind": "rod", "at": Vector2.ONE, "species": "carp"}).size() == 4, "extra keys dropped")
	pins.replace([{"id": "a", "kind": "lodge", "at": Vector2(1, 0)}, {"id": "b", "kind": "start", "at": Vector2(0, 1)}])
	_check(pins.step(1) == "a" and pins.step(1) == "b" and pins.step(1) == "" and pins.step(-1) == "b", "the round")
	pins.mark(Vector2(3, 3))
	pins.replace([{"id": "a", "kind": "lodge", "at": Vector2(1, 0)}])
	_check(pins.target == "mark" and pins.all().size() == 2, "the mark outlives a refresh")
	pins.leave()
	_check(pins.target == "" and pins.all().is_empty(), "leaving clears")
	var lake = load("res://Reservoir.gd").new()
	var spot: Array = lake.get_script().get_script_constant_map().POINTS[0]
	var without := pins.gather(lake).size()
	pins.note_cast(lake, Vector3(spot[0] + 30.0, 0, spot[1] + 30.0))
	_check(pins.gather(lake).size() == without, "a cast elsewhere reveals nothing")
	pins.note_cast(lake, Vector3(spot[0], 0, spot[1]))
	_check(pins.gather(lake).size() == without + 1, "a cast into a spot reveals it alone")
	# Never in the tree, so the nodes it holds in its members go one by one.
	for held: Dictionary in lake.get_property_list():
		if held.usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0: continue
		var node: Variant = lake.get(held.name)
		if node is Node and is_instance_valid(node) and node != lake and node.get_parent() == null: node.free()
	lake.free()


func _compass_rule() -> void:
	var pins := FieldPins.new()
	pins.replace([{"id": "a", "kind": "lodge", "at": Vector2(20, 0)}])
	_check(not CompassStrip.shows(now, pins), "off by default")
	var on_map := now.duplicate()
	on_map.screen = "map"
	_check(not CompassStrip.shows(on_map, pins), "the wide map says it all itself")
	pins.mark(Vector2(3, 3))
	pins.select("")
	_check(CompassStrip.shows(now, pins), "shown while a mark stands")
	pins.unmark()
	pins.select("a")
	_check(CompassStrip.shows(now, pins), "shown while a pin is chosen")
	for phase: String in ["charge", "flight", "wait", "bite", "retrieve", "fight", "land"]:
		var out := now.duplicate()
		out.phase = phase
		_check(not CompassStrip.shows(out, pins), "hidden in " + phase)
	for screen: String in ["pause", "bag", "intro"]:
		var away := now.duplicate()
		away.screen = screen
		_check(not CompassStrip.shows(away, pins), "hidden on " + screen)


func _grid() -> void:
	var local := GeoFrame.new()
	var code := local.grid_code(Vector2(-4.4, -12.0))
	_check(code == "xm4_y12" and CatchLog.is_word(code), "a code the catch log accepts: " + code)
	_check(GeoFrame.grid_words(code) == "146 : 162", "its letters")
	_check(local.grid_code_at(null, Vector3(-4.4, 9.0, -12.0)) == code, "from a world position")
	var real := GeoFrame.new({"geo_version": "1", "crs": "utm52n", "origin_east_m": 300000.0, "origin_north_m": 4100000.0})
	_check(real.grid_code(Vector2(10, -20)) == "e300010_n4100020", "a real place's code")
	_check(GeoFrame.grid_words("e300010_n4100020") == "E 300010 · N 4100020", "and its letters")
	_check(GeoFrame.grid_words("carp") == "" and GeoFrame.grid_words("x_y") == "", "not a code")


func _screens() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var pins := FieldPins.new()
	pins.replace([{"id": "a", "kind": "lodge", "at": Vector2(20, 0)}])
	var geo := GeoFrame.new()
	var compass := CompassStrip.new()
	view.add_child(compass)
	compass.setup(geo, pins, func() -> Dictionary: return now)
	var map := FieldMap.new()
	view.add_child(map)
	var slope := func(x: float, _z: float) -> float: return x * .1
	var picture: MapData = MapData.from_heights(slope, Rect2(-50, -50, 100, 100), 2.0, "trial slope")
	map.setup(geo, pins, picture, func() -> Dictionary: return now)
	await process_frame
	await process_frame
	_check(not compass.visible, "no strip without a pin")
	pins.select("a")
	await process_frame
	var strip := Rect2(compass.position, compass.size)
	_check(compass.visible and strip.is_equal_approx(Rect2(500, 16, 280, 36)), "strip 750..1170 x 24..78 at 1080p: %s" % strip)
	_check(not strip.intersects(Rect2(18, 16, 382, 58)) and not strip.intersects(Rect2(870, 16, 374, 54)),
		"clear of the conditions pill and the corner buttons")
	now.screen = "map"
	await process_frame
	_check(not compass.visible, "off the wide map")
	now.screen = "play"
	pins.select("")
	await process_frame
	_check(not map.visible and not map.handle_input(_key(KEY_ESCAPE)), "a shut map takes no Esc")
	map._input(_key(KEY_TAB))
	_check(not map.visible, "no opening without leave")
	map.can_open = func() -> bool: return now.phase == "idle"
	now.phase = "wait"
	map._input(_key(KEY_TAB))
	_check(not map.visible, "no opening with the float out")
	now.phase = "idle"
	map._input(_key(KEY_TAB, false, true))
	_check(not map.visible, "Alt+Tab is the system's")
	map._input(_key(KEY_TAB))
	_check(map.visible, "Tab opens")
	await process_frame
	var box := Rect2(map.canvas.position, map.canvas.size)
	_check(box.is_equal_approx(Rect2(48, 88, 880, 584)), "map 72..1392 x 132..1008 at 1080p: %s" % box)
	var middle := box.get_center()
	var before := map.scale_px()
	map.handle_input(_button(MOUSE_BUTTON_WHEEL_UP, middle))
	_check(map.zoom_step == 1 and is_equal_approx(map.scale_px(), before * 2.0), "wheel doubles")
	for i in 4:
		map.handle_input(_button(MOUSE_BUTTON_WHEEL_UP, middle))
	_check(map.zoom_step == 2, "no further than four times")
	var was := map.center
	map.handle_input(_button(MOUSE_BUTTON_LEFT, middle))
	var motion := InputEventMouseMotion.new()
	motion.position = middle + Vector2(40, 0)
	motion.relative = Vector2(40, 0)
	map.handle_input(motion)
	map.handle_input(_button(MOUSE_BUTTON_LEFT, middle + Vector2(40, 0), false))
	_check(map.center.x < was.x and pins.target == "", "a drag pans and picks nothing")
	map.handle_input(_key(KEY_SPACE))
	_check(map.center == now.at, "Space comes back to the player")
	map.zoom_to(0, box.size * .5)
	var on_pin := map.to_screen(Vector2(20, 0)) + box.position
	map.handle_input(_button(MOUSE_BUTTON_LEFT, on_pin))
	map.handle_input(_button(MOUSE_BUTTON_LEFT, on_pin, false))
	_check(pins.target == "a", "a click picks the pin")
	_check(map.target_label.text == "목표: 관리소\n20 m · 오른쪽 90°", "distance and way: " + map.target_label.text)
	var bare := map.to_screen(Vector2(-10, -10)) + box.position
	map.handle_input(_button(MOUSE_BUTTON_LEFT, bare))
	map.handle_input(_button(MOUSE_BUTTON_LEFT, bare, false))
	_check(pins.target == "mark" and pins.target_pin().at.distance_to(Vector2(-10, -10)) < .5, "a click on bare map marks")
	map.handle_input(_button(MOUSE_BUTTON_RIGHT, middle))
	_check(pins.target == "" and pins.all().size() == 1, "right click removes the mark")
	_check(not map.handle_input(_button(MOUSE_BUTTON_LEFT, Vector2(1180, 32))), "the close button keeps its click")
	_check(map.handle_input(_key(KEY_M)), "game keys do not act behind the map")
	var let_go := _key(KEY_Q)
	let_go.pressed = false
	_check(not map.handle_input(let_go), "a key let go still reaches the game")
	map.handle_input(_key(KEY_ESCAPE))
	_check(not map.visible, "Esc shuts")
	map._input(_key(KEY_TAB))
	map._input(_key(KEY_TAB))
	_check(not map.visible, "Tab shuts too")
	_check(not MapData.new().is_ready() and not MapData.new(picture.texture, picture.bounds, "").is_ready(),
		"a picture needs a source")
	view.free()


func _keys() -> void:
	# Passes before and after the key list gains its own two lines.
	var clash := false
	for group: Array in KeyGuide.GROUPS:
		for line: Array in group[1]:
			if (line[0].has("Tab") and line[1] != "지도") or (line[0].has("P") and line[1] != "다음 핀"):
				clash = true
	_check(not clash, "Tab and P mean nothing else in the key list")
	var lake := FileAccess.get_file_as_string("res://Lake.gd")
	_check(not lake.contains("KEY_TAB") and not lake.contains("KEY_P:"), "and Lake reads neither")
