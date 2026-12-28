extends SceneTree
## The swash at every place whose shore laps, each built whole, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/shore_swash_preview.gd [++ <output.png>]
## Every place whose maps/photoreal/<place id>.json gives its shore a swash
## and wet rim (a "kit", or a "shore" at a place without one;
## tools/scenery/README.md section 1) is built whole, as the game builds it
## (MapCatalog.create), one after another; the kit sheet
## (place_kit_preview.gd) lays only a kit place's ground and kit. For each,
## checks that the ground and the water got the shore's swash at the water
## node's height and the ground its wet rim, then
## finds the bank near the place's middle where the water's edge travels
## furthest (ShoreLap, on the drawn ground). Given a PNG, it also draws that
## bank close, as at the kit places: one row per place, on the left at the
## top of a lap, on the right as the water slides back, with the ground's wet
## film above it. Without one it draws nothing (3D off), as the CI gate runs
## it: whole places take minutes each to draw on a software renderer.
## Needs a window, so on a shared PC run it through tools/hidden.ps1. Prints
## SHORE_SWASH <place id> at=<x>,<z> rise=<cm>cm travel=<cm>cm per place
## (it fails when a material misses the shore's numbers or the edge moves
## less than 2 cm), SHORE_SWASH_TIME <place id> <ms> ms, and
## SHORE_SWASH <count> places OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
const ShoreLap := preload('res://tools/scenery/ShoreLap.gd')
const SURF := 'res://maps/Surf.gdshader'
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
	if args.size() > 1:
		printerr("Pass at most an output PNG.")
		quit(2)
		return
	var draw := args.size() == 1
	var ids := _shore_places()
	if ids.is_empty():
		printerr("shore_swash_preview: no place has a \"kit\" or a \"shore\" in maps/photoreal")
		quit(1)
		return
	root.size = CELL
	root.disable_3d = not draw
	var sheet := Image.create(CELL.x * 2, CELL.y * ids.size(), false, Image.FORMAT_RGBA8)
	var bad := 0
	for row in ids.size():
		var started := Time.get_ticks_msec()
		var shots: Array[Image] = []
		if not await _place(ids[row], shots, draw):
			bad += 1
		for k in shots.size():
			var shot: Image = shots[k]
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(k * CELL.x, row * CELL.y))
		print("SHORE_SWASH_TIME %s %d ms" % [ids[row], Time.get_ticks_msec() - started])
	var error := sheet.save_png(args[0]) if draw else OK
	if bad == 0 and error == OK:
		print("SHORE_SWASH %d places OK" % ids.size())
	quit(0 if bad == 0 and error == OK else 1)


## The ids of the places whose look has a "kit" or a "shore", sorted.
func _shore_places() -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at('res://maps/photoreal'):
		if not file.ends_with('.json'):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string('res://maps/photoreal/' + file))
		if parsed is Dictionary and (parsed.get('kit') is Dictionary or parsed.get('shore') is Dictionary):
			out.append(file.get_basename())
	out.sort()
	return out


## Builds one place and checks its shore; when drawing, draws its bank into
## `shots` at the top of a lap and on the slide back. Whether every check
## passed.
func _place(id: String, shots: Array[Image], draw: bool) -> bool:
	var world = MapCatalog.create(id)
	if world.place_id != id:
		printerr("shore_swash_preview: MapCatalog has no place ", id)
		world.free()
		return false
	root.add_child(world)
	# Without a sheet nothing is drawn: the place's own views (its water's
	# mirror) stop too, not only the window's 3D.
	if not draw:
		for view: SubViewport in world.find_children("*", "SubViewport", true, false):
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await process_frame
	# The sheet sets the place's clock itself and points the mirror at its
	# own camera, as the player does in the game (MapBase.reflect_lake).
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := _shore_set(world)
	var lap := {}
	if ok:
		var shore = ShoreLap.new()
		shore.index(world._land)
		lap = _bank(world, shore)
		if lap.is_empty():
			printerr("shore_swash_preview: no bank within 20 m of shallow water at ", id)
			ok = false
	if ok:
		print("SHORE_SWASH %s at=%.1f,%.1f rise=%.1fcm travel=%.1fcm" % [id, lap.at.x, lap.at.y, lap.rise * 100.0, lap.travel * 100.0])
		if lap.travel < .02:
			printerr("shore_swash_preview: the water's edge hardly moves at ", id)
			ok = false
	if ok and draw:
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
	root.remove_child(world)
	world.free()
	await process_frame
	return ok


## Whether the ground and the water carry the place's shore as
## MapBase._shore_ground() and weather() set it: the swash at the water
## node's height on both, on the place's clock, and the wet rim above it
## with every wet_* number the shore gives (none left to a map's own). The
## numbers are the kit's, or the "shore"'s at a place without a kit
## (MapBase._shore_spec).
func _shore_set(world) -> bool:
	var spec: Dictionary = world._shore_spec()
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
		'wet breakup': rim <= 0.0 or is_equal_approx(float(ground.get_shader_parameter('wet_breakup')),
			float(spec.get('wet_breakup', rim * .6))),
		'wet edge': not spec.has('wet_edge') or is_equal_approx(float(ground.get_shader_parameter('wet_edge')),
			float(spec.wet_edge)),
		'wet gloss': not spec.has('wet_gloss') or is_equal_approx(float(ground.get_shader_parameter('wet_gloss')),
			float(spec.wet_gloss)),
		'clock': world._swell_mats.has(ground) and world._swell_mats.has(water),
		'swash > 0': swash > 0.0,
	}
	for name: String in checks:
		if not checks[name]:
			printerr("shore_swash_preview: ", world.place_id, " misses its shore's ", name)
			ok = false
	# Solbaram uses real bed depth for the water contact and a curved,
	# terrain-following surf mesh for the white running wave.
	if world.place_id == 'estuary_breakwater':
		var contact := water.shader != null and water.shader.resource_path.ends_with('/WaterReal.gdshader')
		contact = contact and float(water.get_shader_parameter('swell')) > 0.0 and float(water.get_shader_parameter('shore_foam')) > 0.0
		contact = contact and float(water.get_shader_parameter('shallow_fade')) >= .15 and float(water.get_shader_parameter('edge_steep')) > 0.0
		contact = contact and float(ground.get_shader_parameter('strand_grade')) > 0.0 and world._swell_mats.has(water)
		if not contact:
			printerr('shore_swash_preview: estuary lost depth/bed-linked shore contact')
			ok = false
		elif ok:
			print('SHORE_CONTACT estuary_breakwater on terrain and swell')
	# All surf must follow the place's clock; Solbaram has two curved shores.
	var curved_count:=0
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		var surf := mesh.material_override as ShaderMaterial
		if surf == null or surf.shader == null or surf.shader.resource_path != SURF:
			continue
		if world.place_id == 'estuary_breakwater':
			if mesh.mesh is ArrayMesh and mesh.has_meta('curved_strand_surf') and is_equal_approx(float(surf.get_shader_parameter('shore_follow')),1.0) and mesh.layers==2:
				curved_count+=1
			else:
				printerr('shore_swash_preview: estuary regained a straight surf plane')
				ok = false
		if not is_equal_approx(float(surf.get_shader_parameter('on_swell')), 1.0) or not world._swell_mats.has(surf):
			printerr("shore_swash_preview: ", world.place_id, "'s surf does not follow the swell")
			ok = false
		else:
			print("SHORE_SURF %s on the swell" % world.place_id)
	if world.place_id == 'estuary_breakwater' and curved_count!=2:
		printerr('shore_swash_preview: expected two curved sand surf meshes')
		ok=false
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
