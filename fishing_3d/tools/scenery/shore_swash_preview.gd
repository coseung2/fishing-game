extends SceneTree
## The swash at the places without a waterside kit, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/shore_swash_preview.gd ++ <output.png>
## Every place whose maps/photoreal/<place id>.json has a "shore" (the swash
## and wet rim that a kit gives the kit places; tools/scenery/README.md
## section 1) is built whole, as the game builds it (MapCatalog.create), one
## after another. For each, checks that the ground and the water got the
## shore's swash at the water node's height and the ground its wet rim, then
## finds the bank near the place's middle where the water's edge travels
## furthest (ShoreLap, on the drawn ground) and draws it close, as at the kit
## places: one row per place, on the left at the top of a lap, on the right
## as the water slides back, with the ground's wet film above it.
## Needs a window, so on a shared PC run it through tools/hidden.ps1. Prints
## SHORE_SWASH <place id> at=<x>,<z> rise=<cm>cm travel=<cm>cm per place
## (it fails when a material misses the shore's numbers or the edge moves
## less than 2 cm), SHORE_SWASH_TIME <place id> <ms> ms, and
## SHORE_SWASH <count> places OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShoreLap := preload('res://tools/scenery/ShoreLap.gd')
const CELL := Vector2i(800, 400)
## Shallow water near a bank to start the search from, and how many such
## points (at least SPACING apart, nearest the place's middle first) to try.
const SHALLOW := Vector2(-.6, -.12)
const TRIES := 6
const SPACING := 6.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an output PNG.")
		quit(2)
		return
	var ids := _shore_places()
	if ids.is_empty():
		printerr("shore_swash_preview: no place has a \"shore\" in maps/photoreal")
		quit(1)
		return
	root.size = CELL
	var sheet := Image.create(CELL.x * 2, CELL.y * ids.size(), false, Image.FORMAT_RGBA8)
	var bad := 0
	for row in ids.size():
		var started := Time.get_ticks_msec()
		var shots := await _place(ids[row])
		if shots.size() != 2:
			bad += 1
		for k in shots.size():
			var shot: Image = shots[k]
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(k * CELL.x, row * CELL.y))
		print("SHORE_SWASH_TIME %s %d ms" % [ids[row], Time.get_ticks_msec() - started])
	var error := sheet.save_png(args[0])
	if bad == 0 and error == OK:
		print("SHORE_SWASH %d places OK" % ids.size())
	quit(0 if bad == 0 and error == OK else 1)


## The ids of the places whose look has a "shore", sorted.
func _shore_places() -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at('res://maps/photoreal'):
		if not file.ends_with('.json'):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string('res://maps/photoreal/' + file))
		if parsed is Dictionary and parsed.get('shore') is Dictionary:
			out.append(file.get_basename())
	out.sort()
	return out


## Builds one place, checks its shore and returns its two shots (empty when
## a check fails before them, one when the edge hardly moves).
func _place(id: String) -> Array[Image]:
	var shots: Array[Image] = []
	var world = MapCatalog.create(id)
	if world.place_id != id:
		printerr("shore_swash_preview: MapCatalog has no place ", id)
		world.free()
		return shots
	root.add_child(world)
	await process_frame
	# The sheet sets the place's clock itself and points the mirror at its
	# own camera, as the player does in the game (MapBase.reflect_lake).
	world.process_mode = Node.PROCESS_MODE_DISABLED
	if not _shore_set(world):
		world.free()
		return shots
	var shore = ShoreLap.new()
	shore.index(world._land)
	var lap := _bank(world, shore)
	if lap.is_empty():
		printerr("shore_swash_preview: no bank within 20 m of shallow water at ", id)
		world.free()
		return shots
	var camera := Camera3D.new()
	camera.fov = 60.0
	world.add_child(camera)
	camera.look_at_from_position(lap.eye, lap.target)
	camera.current = true
	world.reflect_lake(camera)
	for t: float in [lap.high, lap.back]:
		for m: ShaderMaterial in world._swell_mats:
			m.set_shader_parameter('swell_time', t)
		for i in 6:
			await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	print("SHORE_SWASH %s at=%.1f,%.1f rise=%.1fcm travel=%.1fcm" % [id, lap.at.x, lap.at.y, lap.rise * 100.0, lap.travel * 100.0])
	if lap.travel < .02:
		printerr("shore_swash_preview: the water's edge hardly moves at ", id)
		shots.resize(1)
	root.remove_child(world)
	world.free()
	await process_frame
	return shots


## Whether the ground and the water carry the place's shore as
## MapBase._shore_ground() and weather() set it: the swash at the water
## node's height on both, on the place's clock, and the wet rim above it.
func _shore_set(world) -> bool:
	var spec: Dictionary = world.look.get('shore', {})
	var ok := true
	if not world.scanned:
		printerr("shore_swash_preview: not the photoreal tier; run it with --rendering-method forward_plus")
		return false
	var ground: ShaderMaterial = world._land.material_override if world._land and world._land.material_override is ShaderMaterial else null
	var water: ShaderMaterial = world.water.material_override if world.water is MeshInstance3D and world.water.material_override is ShaderMaterial else null
	if ground == null or water == null:
		printerr("shore_swash_preview: ", world.place_id, " has no shader ground or water")
		return false
	var rest: float = world.water.position.y
	var swash := float(spec.get('swash', 0.0))
	var rim := float(spec.get('wet_rim', 0.0))
	var checks := {
		'ground swash': is_equal_approx(float(ground.get_shader_parameter('swash')), swash),
		'ground swash_rest': is_equal_approx(float(ground.get_shader_parameter('swash_rest')), rest),
		'water swash': is_equal_approx(float(water.get_shader_parameter('swash')), swash),
		'wet rim': rim <= 0.0 or is_equal_approx(float(ground.get_shader_parameter('wet_level')), rest + rim),
		'clock': world._swell_mats.has(ground) and world._swell_mats.has(water),
		'swash > 0': swash > 0.0,
	}
	for name: String in checks:
		if not checks[name]:
			printerr("shore_swash_preview: ", world.place_id, " misses its shore's ", name)
			ok = false
	return ok


## The bank to draw: from up to TRIES points of shallow water nearest the
## place's middle, the one whose bank lets the edge travel furthest.
func _bank(world, shore) -> Dictionary:
	var starts: Array[Vector2] = []
	var points: Array[Vector2] = []
	for x in range(-60, 61, 2):
		for z in range(-60, 61, 2):
			var p := Vector2(x, z)
			var y: float = shore.ground_y(world, p)
			if y > SHALLOW.x and y < SHALLOW.y:
				points.append(p)
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
	for p in points:
		if starts.size() >= TRIES:
			break
		var near := false
		for s in starts:
			near = near or s.distance_to(p) < SPACING
		if not near:
			starts.append(p)
	var best := {}
	for s in starts:
		var lap: Dictionary = shore.best(world, s, Vector2.RIGHT)
		if not lap.is_empty() and (best.is_empty() or lap.travel > best.travel):
			best = lap
	return best
