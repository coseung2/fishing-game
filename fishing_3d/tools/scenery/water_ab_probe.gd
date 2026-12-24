extends SceneTree
## Same-frame A/A and caustics check of the photoreal water, in the game's own
## light and from a given eye, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --fixed-fps 60 --path . --script tools/scenery/water_ab_probe.gd ++ <place id> <output.png> [eye=<x>,<y>,<z>] [yaw=<deg>] [pitch=<deg>] [fov=<deg>] [size=<w>x<h>] [on=clock|time] (spans=<from>-<to>,... | from=<s> to=<s>) [roi=<name>:<x0>,<y0>,<x1>,<y1> ...] [sheet=<frames>] [keep=<folder>] [keep_views=4|5] [skip=0|1] [frames=<n>] [caustics=<strength>] [gobo=<alpha>] [period=day|dawn|dusk|night] [weather=clear|overcast|rain|fog]
## Builds the place whole, as the game builds it (MapCatalog.create, with its
## weather, sun, sky and the photoreal tier's air), and lets it run as in the
## game. The eye is the one given (the camera's world position in metres, its
## yaw and pitch in degrees as Godot's rotation_degrees.y and .x, and its
## vertical view), or else where the angler arrives (spawn(): 1.59 m above
## it, its yaw and pitch, 68 degrees, as Walker.gd and Lake._arrive set it).
## The views are 1920x1080 unless size= says otherwise and take the game
## window's anti-aliasing (MSAA 4x and SMAA, as MapBase.weather() sets it on
## the photoreal tier). The water's mirror follows the eye every frame, as
## Lake.gd moves it. Five views of that eye are drawn in the same frame, each
## seeing its own copy of the place's water and nothing of the others:
##   A: the place's own water, as the game draws it;
##   A2: an identical copy of it, so A against A2 shows how much two draws of
##       the same water differ by themselves (the baseline any other
##       difference has to beat);
##   C0: the same water with the caustics off;
##   C1: the same water with the caustics at `caustics` (0.8 unless given);
## With gobo=<alpha>, C0/C1 instead differ only in gobo_alpha (0/value),
## retaining both original bed-caustic strengths and other water parameters.
##   N: no water at all, so the pixels the water covers can be told.
## The place's water itself moves to render layer 14 and the copies are on
## 11 to 13, layers nothing else in the game uses and the mirror (layer 1)
## does not see, so each view leaves out the others' water and nothing else:
## what the game keeps on layer 2 (fish, the float, the line, splashes) is in
## all five views, as in the game.
##
## Three clocks are kept apart. clock is the place's own (MapBase._clock, the
## swell_time the swell and the swash run on); time is the renderer's TIME,
## which the water's ripples, caustics and foam run on, read back from the
## GPU in the same frame; wall is the seconds since the engine started. With
## --fixed-fps every frame steps clock and time by the same 1/fps however
## long it takes to draw and read back, so no moment is skipped. on= picks
## the clock that the spans count on (clock unless given). spans= lists the
## stretches to look at, both ends included (from= and to= give one; one or
## the other must be given). The views are drawn every frame unless skip=1,
## which stops them outside the spans (the place runs on, so its clocks move
## as in the game, and the views start drawing AHEAD seconds before each
## span) for a shorter run. Every frame in the spans is looked at and
## printed, as
##   WATER_AB <place id> clock=<s> time=<s> wall=<s> shallow=<A>/<A2>/<C0>/<C1>
##   water=<A>/<A2>/<C0>/<C1> dry=<A>/<A2>/<C0>/<C1>
##   gap=<A>/<A2>/<C0>/<C1> aa=<mean>/<max> lift=<level> lit=<share>
##   [roi_<name>=<A>/<A2>/<C0>/<C1> roi_<name>_gap=<A>/<A2>/<C0>/<C1> ...]
## The regions are fixed once from the eye on a grid of pixels 8 apart:
## water where the ray meets the water's plane before the place's ground and
## the water changes the pixel (A against N; a pier or a reed in front keeps
## it out), shallow the part of that with the bed less than 0.6 m down, dry
## where the ray meets the ground above the water within 80 m. Each figure is
## the region's mean brightness in levels of 255 (Rec. 709 weights), and gap
## is water less the dry baseline: the box named dry when roi= gives one,
## else the dry region (it fails when it has neither). When the light of the
## whole picture changes, gap changes little (it shrinks or grows in step,
## both sides dimming together); when the water alone goes dark, gap moves. aa is the mean and the
## largest difference of any grid pixel between A and A2; lift is how much
## brighter C1 is than C0 over the shallow region and lit the share of its
## pixels lifted by 4 levels or more. If the water goes dark in A and in C0
## the caustics are not the cause; if in A and not in C0 they are.
## The regions found from the eye can miss a patch that goes dark (one the
## first frame drew no different from N, say), so roi= also takes fixed
## boxes, given as shares of the view (0 to 1, left, top, right, bottom),
## each measured whole every frame (every 4th pixel) and against the same
## dry baseline.
## Without keep=, the PNG has one row every `sheet` frames (every frame
## unless given): A, A2, C0, C1 and N, then the region map (light blue shallow, blue water,
## sand dry, red the boxes), at most ROWS to a file; with more than one span
## or file, they are numbered <output>_<span>_<part>.png, and each file
## saved prints WATER_AB <place id> png <file> span=<n> rows=<n>
## clock=<first>-<last> time=<first>-<last>, the moments of its first and
## last rows (top to bottom, one line each, in frame order). keep= saves
## every line's views whole instead, at the size drawn, in that folder (A2
## left out, since aa already measures it, unless keep_views=5):
## <place id>_s<span>_<line>_clock<s>_time<s>_<A|A2|C0|C1|N>.png, and prints
## WATER_AB <place id> keep <folder> files=<n> at the end; the shrunk PNG is
## then not made.
## Prints once WATER_AB <place id> start clock=<s> time=<s> wall=<s>
## (time less clock is the same all through, so a moment on one is found on
## the other), WATER_AB <place id> regions shallow=<n> water=<n> dry=<n>
## base=<roi_dry|dry> (the dry baseline), and
## WATER_AB <place id> roi <name> box=<x0>,<y0>,<x1>,<y1> water=<share> per
## box (the share of its grid pixels the regions call water). After each
## span WATER_AB <place id> span <on> <from>-<to> first=<s> last=<s>
## step=<largest s between printed lines> frames=<lines printed> OK, or
## SHORT when the printed lines do not reach both ends or skip more than two
## frames' time (then it fails), and it ends with
## WATER_AB <place id> <lines> lines OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
## The angler's eye (Walker.gd): height above the spawn, downward tilt, view.
const EYE_HEIGHT := 1.59
const EYE_PITCH := -.11
const EYE_FOV := 68.0
## The copies' render layers (A2, C0, C1), and the one the place's own water
## moves to (it is on layer 2 in the game, with the fish, the float and the
## splashes, which every view keeps).
const LAYERS := [11, 12, 13]
const OWN := 14
## How long before a span the views start drawing again.
const AHEAD := .1
## Pixels between the grid's samples, how deep the shallow region reaches,
## and how far a ray looks for water or ground.
const GRID := 8
const SHALLOW := .6
const REACH := 80.0
## Region codes on the grid.
const NONE := 0
const WATER := 1
const SHALLOW_WATER := 2
const DRY := 3
const KNOWN := ['eye', 'yaw', 'pitch', 'fov', 'size', 'on', 'spans', 'from', 'to', 'roi', 'sheet', 'keep', 'keep_views', 'skip', 'frames', 'caustics', 'gobo', 'period', 'weather']
## Rows to one PNG (a 1080p view's cells are 180 high; 16384 is the most).
const ROWS := 80
## The views' names, in the order they are drawn.
const VIEWS := ['A', 'A2', 'C0', 'C1', 'N']
## How far apart the box samples are, in pixels.
const BOX_STEP := 4


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: Array[String] = []
	var options := {}
	var boxes: Array = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with('roi='):
			boxes.append(arg.trim_prefix('roi='))
			options['roi'] = arg.trim_prefix('roi=')
		elif '=' in arg:
			options[arg.get_slice('=', 0)] = arg.get_slice('=', 1)
		else:
			args.append(arg)
	if args.size() != 2 or not _valid(options) or not _valid_boxes(boxes):
		printerr("Pass <place id> <output.png> and optionally eye=<x>,<y>,<z> yaw=<deg> pitch=<deg> fov=<deg> size=<w>x<h> on=clock|time spans=<from>-<to>,... from=<s> to=<s> roi=<name>:<x0>,<y0>,<x1>,<y1> sheet=<frames> keep=<folder> keep_views=4|5 skip=0|1 frames=<n> caustics=<strength> gobo=<alpha> period=<day|dawn|dusk|night> weather=<clear|overcast|rain|fog>")
		quit(2)
		return
	var id: String = args[0]
	var out: String = args[1]
	var by_time := str(options.get('on', 'clock')) == 'time'
	var spans: Array[Vector2] = []
	if options.has('spans'):
		for part: String in str(options['spans']).split(','):
			spans.append(Vector2(float(part.get_slice('-', 0)), float(part.get_slice('-', 1))))
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	elif options.has('from') and options.has('to'):
		spans.append(Vector2(float(options['from']), float(options['to'])))
		if spans[0].x > spans[0].y:
			printerr("water_ab_probe: from= is after to=")
			quit(2)
			return
	else:
		printerr("water_ab_probe: give spans=<from>-<to>,... or from=<s> to=<s>")
		quit(2)
		return
	var sheet_every := int(options.get('sheet', '1'))
	var keep := str(options.get('keep', ''))
	if not keep.is_empty() and DirAccess.make_dir_recursive_absolute(keep) != OK:
		printerr("water_ab_probe: could not make ", keep)
		quit(1)
		return
	var kept := 0
	var keep_a2 := str(options.get('keep_views', '4')) == '5'
	var skip := str(options.get('skip', '0')) == '1'
	var most := int(options.get('frames', '100000'))
	var test_gobo := options.has('gobo')
	var feature := 'gobo_alpha' if test_gobo else 'caustics'
	var strength := float(options.get('gobo', '0.16')) if test_gobo else float(options.get('caustics', '0.8'))
	var wh := str(options.get('size', '1920x1080')).split('x')
	var size := Vector2i(int(wh[0]), int(wh[1]))

	var world = MapCatalog.create(id)
	if world.place_id != id:
		printerr("water_ab_probe: MapCatalog has no place ", id)
		world.free()
		quit(1)
		return
	if not world.scanned:
		printerr("water_ab_probe: not the photoreal tier; run it with --rendering-method forward_plus")
		world.free()
		quit(1)
		return
	root.add_child(world)
	# Apply a fixed hour/weather before cloning shader materials. It is
	# taken immediately by WeatherLook on its first call.
	if (options.has('period') or options.has('weather')) and world.skies != null:
		world.skies.want(str(options.get('period', 'day')), str(options.get('weather', 'clear')))
	var water := world.water as MeshInstance3D
	var mat := water.material_override as ShaderMaterial if water else null
	if mat == null or mat.shader == null or not mat.shader.resource_path.ends_with('WaterReal.gdshader'):
		printerr("water_ab_probe: ", id, " has no photoreal water")
		quit(1)
		return

	if test_gobo:
		print("WATER_GOBO %s alpha=%s test=%f blur=%s sun=%s direction=%s" % [id, str(mat.get_shader_parameter('gobo_alpha')), strength, str(mat.get_shader_parameter('gobo_blur')), str(mat.get_shader_parameter('gobo_sun')), str(mat.get_shader_parameter('gobo_to_sun'))])
	# The copies: the same mesh and place, each with its own material on its
	# own layer, on the place's clock like the water itself.
	for k in LAYERS.size():
		var copy := water.duplicate() as MeshInstance3D
		var m := mat.duplicate() as ShaderMaterial
		if k == 1:
			m.set_shader_parameter(feature, 0.0)
		elif k == 2:
			m.set_shader_parameter(feature, strength)
		copy.material_override = m
		copy.layers = 1 << (LAYERS[k] - 1)
		water.get_parent().add_child(copy)
		copy.global_transform = water.global_transform
		if world._swell_mats.has(mat):
			world._swell_mats.append(m)
	# The place's own water on a layer of its own, so the copies' views can
	# leave it out and still keep layer 2.
	water.layers = 1 << (OWN - 1)

	# The eye, once per view, in views that share the game's world.
	var spawn: Dictionary = world.spawn()
	var at: Vector3 = spawn.position + Vector3(0, EYE_HEIGHT, 0)
	if options.has('eye'):
		var p := str(options['eye']).split(',')
		at = Vector3(float(p[0]), float(p[1]), float(p[2]))
	var turn := Vector3(float(spawn.get('pitch', EYE_PITCH)), float(spawn.get('yaw', 0.0)), 0.0)
	if options.has('pitch'):
		turn.x = deg_to_rad(float(options['pitch']))
	if options.has('yaw'):
		turn.y = deg_to_rad(float(options['yaw']))
	var fov := float(options.get('fov', str(EYE_FOV)))
	var view_far = world.get('view_far')
	var waters: int = water.layers
	for layer: int in LAYERS:
		waters |= 1 << (layer - 1)
	var masks: Array[int] = [water.layers, 1 << (LAYERS[0] - 1), 1 << (LAYERS[1] - 1), 1 << (LAYERS[2] - 1), 0]
	var views: Array[SubViewport] = []
	var eyes: Array[Camera3D] = []
	for k in masks.size():
		var view := SubViewport.new()
		view.size = size
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED if skip else SubViewport.UPDATE_ALWAYS
		view.msaa_3d = root.msaa_3d
		view.screen_space_aa = root.screen_space_aa
		view.use_taa = root.use_taa
		view.use_debanding = root.use_debanding
		view.scaling_3d_mode = root.scaling_3d_mode
		view.scaling_3d_scale = root.scaling_3d_scale
		root.add_child(view)
		var eye := Camera3D.new()
		eye.fov = fov
		eye.near = .035
		eye.far = 420.0 if view_far == null else maxf(420.0, float(view_far))
		eye.cull_mask = (0xFFFFF & ~waters) | masks[k]
		view.add_child(eye)
		eye.position = at
		eye.rotation = turn
		eye.current = true
		views.append(view)
		eyes.append(eye)
	var clock_view := _time_view()
	# The game's own window shows nothing here; the views draw it.
	root.disable_3d = true

	# The regions, from the eye, before any frame is read.
	var level: float = water.global_position.y
	var grid := _regions(world, eyes[0], size, level)
	var cols := size.x / GRID
	var shown := Image.create(cols, size.y / GRID, false, Image.FORMAT_RGBA8)
	var paint := [Color.BLACK, Color('2f6fd0'), Color('6fd0ff'), Color('c9a46a')]
	var settled := false
	var names: Array[String] = []
	var rects: Array[Rect2i] = []
	for box: String in boxes:
		var c := box.get_slice(':', 1).split(',')
		var a := Vector2i(roundi(float(c[0]) * size.x), roundi(float(c[1]) * size.y))
		var b := Vector2i(roundi(float(c[2]) * size.x), roundi(float(c[3]) * size.y))
		names.append(box.get_slice(':', 0))
		rects.append(Rect2i(a, b - a))

	# The dry baseline: the box named dry, when roi= gives one.
	var base := names.find('dry')
	var cell := Vector2i(size.x / 6, size.y / 6)
	# Per span, the PNG files' rows and the moments they show.
	var sheets: Array = []
	for k in spans.size():
		sheets.append([])
	# Per span: first and last moment seen, frames, largest step between them.
	var seen: Array = []
	for k in spans.size():
		seen.append({'first': -1.0, 'last': -1.0, 'frames': 0, 'step': 0.0})
	var edge := .0005
	var lines := 0
	var frame := 0
	var shown_start := false
	var good := true
	var span := -1
	# With skip=1 the views (and the place's mirror) wait until a little
	# before a span; a span that starts at once is drawn from the first frame.
	var drawing := not skip or spans[0].x - AHEAD - edge <= 0.0
	if not drawing:
		world.reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for view in views:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if drawing else SubViewport.UPDATE_DISABLED
	while frame < most:
		world.reflect_lake(eyes[0])
		await RenderingServer.frame_post_draw
		frame += 1
		var clock: float = world._clock
		var time := _time(clock_view)
		var now := time if by_time else clock
		if not shown_start:
			print("WATER_AB %s start clock=%.3f time=%.3f wall=%.2f" % [id, clock, time, Time.get_ticks_msec() / 1000.0])
			shown_start = true
		# Close the spans the frames have passed.
		while span + 1 < spans.size() and now > spans[span + 1].y + edge:
			span += 1
			good = _close(id, 'time' if by_time else 'clock', spans[span], seen[span]) and good
		if span + 1 >= spans.size():
			break
		# Draw the views only from a little before a span to its end; the
		# frame just read was drawn only if they were on before it.
		var near := not skip
		for k in range(span + 1, spans.size()):
			if now >= spans[k].x - AHEAD - edge and now <= spans[k].y + edge:
				near = true
				break
		var was_on := drawing
		if skip:
			var mode: SubViewport.UpdateMode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
			drawing = near
			for view in views:
				view.render_target_update_mode = mode
			world.reflection.render_target_update_mode = mode
		var inside := -1
		for k in range(span + 1, spans.size()):
			if now >= spans[k].x - edge and now <= spans[k].y + edge:
				inside = k
				break
		if inside < 0:
			continue
		if not was_on:
			# A span begun before the views were drawing (one that starts
			# within AHEAD of a later clock, say): its first frames are not
			# looked at, and the span reports SHORT.
			continue
		var mark: Dictionary = seen[inside]
		var shots: Array[Image] = []
		for view in views:
			var shot := view.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			shots.append(shot)
		# The water's own pixels: where the ray says water and the water
		# changes the pixel (a pier or a reed in front of it does not).
		if not settled:
			var counts := [0, 0, 0, 0]
			for j in grid.size():
				var px := Vector2i((j % cols) * GRID, (j / cols) * GRID)
				var code: int = grid[j]
				if (code == WATER or code == SHALLOW_WATER) and _gap(shots[0], shots[4], px) < 1.5:
					grid[j] = NONE
				shown.set_pixel(j % cols, j / cols, paint[grid[j]])
				counts[grid[j]] += 1
			print("WATER_AB %s regions shallow=%d water=%d dry=%d base=%s" % [id, counts[SHALLOW_WATER], counts[WATER] + counts[SHALLOW_WATER], counts[DRY],
				'roi_dry' if base >= 0 else 'dry'])
			if base < 0 and counts[DRY] == 0:
				printerr("water_ab_probe: no dry ground in view for the gap's baseline; give roi=dry:<x0>,<y0>,<x1>,<y1>")
				quit(1)
				return
			for k in rects.size():
				var r := rects[k]
				var wet_cells := 0
				var all_cells := 0
				for j in grid.size():
					var px := Vector2i((j % cols) * GRID, (j / cols) * GRID)
					if r.has_point(px):
						all_cells += 1
						if grid[j] == WATER or grid[j] == SHALLOW_WATER:
							wet_cells += 1
				print("WATER_AB %s roi %s box=%d,%d,%d,%d water=%.2f" % [id, names[k], r.position.x, r.position.y, r.end.x, r.end.y,
					float(wet_cells) / maxf(all_cells, 1)])
				_outline(shown, Rect2i(r.position / GRID, r.size / GRID))
			settled = true
		var shallow := PackedFloat32Array()
		var wet := PackedFloat32Array()
		var dry := PackedFloat32Array()
		var gap := PackedFloat32Array()
		var floor_of := PackedFloat32Array()
		for k in 4:
			var means := _means(shots[k], grid, cols)
			shallow.append(means.x)
			wet.append(means.y)
			dry.append(means.z)
			floor_of.append(_box(shots[k], rects[base]) if base >= 0 else means.z)
			gap.append(means.y - floor_of[k])
		var aa := _diff(shots[0], shots[1], size)
		var lift := _lift(shots[3], shots[2], grid, cols)
		var extra := ""
		if test_gobo:
			var rays := _gobo_diff(shots[3], shots[2], grid, cols)
			extra += " gobo_mean=%.3f gobo_peak=%.1f gobo_negative=%.1f gobo_dry_max=%.1f gobo_lit=%.3f gobo_changed=%.3f gobo_dark_frac=%.3f" % [rays[0], rays[1], rays[2], rays[3], rays[4], rays[5], rays[6]]
		for k in rects.size():
			var box := PackedFloat32Array()
			var box_gap := PackedFloat32Array()
			for v in 4:
				var m := _box(shots[v], rects[k])
				box.append(m)
				box_gap.append(m - floor_of[v])
			extra += " roi_%s=%s roi_%s_gap=%s" % [names[k], _four(box), names[k], _four(box_gap)]
		print("WATER_AB %s clock=%.3f time=%.3f wall=%.2f shallow=%s water=%s dry=%s gap=%s aa=%.2f/%d lift=%.2f lit=%.3f%s" % [
			id, clock, time, Time.get_ticks_msec() / 1000.0, _four(shallow), _four(wet), _four(dry), _four(gap),
			aa.x, roundi(aa.y), lift.x, lift.y, extra])
		lines += 1
		# The span is counted by the lines printed, not the frames drawn.
		if mark.frames > 0:
			mark.step = maxf(mark.step, now - mark.last)
		else:
			mark.first = now
		mark.last = now
		mark.frames += 1
		# The views whole, as drawn, before the sheet shrinks them.
		if not keep.is_empty():
			for k in shots.size():
				if VIEWS[k] == 'A2' and not keep_a2:
					continue
				var name := "%s_s%d_%04d_clock%.3f_time%.3f_%s.png" % [id, inside + 1, mark.frames, clock, time, VIEWS[k]]
				var error := shots[k].save_png(keep.path_join(name))
				if error != OK:
					printerr("water_ab_probe: could not save ", name, ": ", error_string(error))
					good = false
				else:
					kept += 1
		if not keep.is_empty() or int(mark.frames - 1) % sheet_every != 0:
			continue
		var parts: Array = sheets[inside]
		if parts.is_empty() or parts[-1].rows.size() >= ROWS:
			parts.append({'rows': [], 'clock': [], 'time': []})
		var part: Dictionary = parts[-1]
		part.clock.append(clock)
		part.time.append(time)
		var row := Image.create(cell.x * 6, cell.y, false, Image.FORMAT_RGBA8)
		for k in shots.size():
			shots[k].resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
			row.blit_rect(shots[k], Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * k, 0))
		var map := shown.duplicate() as Image
		map.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
		row.blit_rect(map, Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * 5, 0))
		part.rows.append(row)
	# Spans the frames never got past (the cap, or the last one).
	while span + 1 < spans.size():
		span += 1
		good = _close(id, 'time' if by_time else 'clock', spans[span], seen[span]) and good
	for k in spans.size():
		var parts: Array = sheets[k]
		for n in parts.size():
			var part: Dictionary = parts[n]
			var rows: Array = part.rows
			var sheet := Image.create(cell.x * 6, cell.y * rows.size(), false, Image.FORMAT_RGBA8)
			for r in rows.size():
				sheet.blit_rect(rows[r], Rect2i(Vector2i.ZERO, rows[r].get_size()), Vector2i(0, cell.y * r))
			var path := out
			if spans.size() > 1 or parts.size() > 1:
				path = "%s_%d_%d.%s" % [out.get_basename(), k + 1, n + 1, out.get_extension()]
			var error := sheet.save_png(path)
			if error != OK:
				printerr("water_ab_probe: could not save ", path, ": ", error_string(error))
				good = false
				continue
			print("WATER_AB %s png %s span=%d rows=%d clock=%.3f-%.3f time=%.3f-%.3f" % [id, path.get_file(), k + 1, rows.size(),
				part.clock[0], part.clock[-1], part.time[0], part.time[-1]])
	if not good or lines == 0:
		printerr("water_ab_probe: not every span was looked at whole")
		quit(1)
		return
	if not keep.is_empty():
		print("WATER_AB %s keep %s files=%d" % [id, keep.get_file(), kept])
	print("WATER_AB %s %d lines OK" % [id, lines])
	quit(0)


## Reports one span: the first and last moment its frames showed, how many,
## and the largest step between two of them; OK when they reach both ends
## and skip no more than two frames' time, SHORT otherwise.
func _close(id: String, on: String, span: Vector2, mark: Dictionary) -> bool:
	var step: float = mark.step if mark.frames > 1 else 1.0 / 60.0
	var reach := maxf(step, 1.0 / 60.0) + .002
	var whole: bool = mark.frames > 0 and mark.first - span.x <= reach and span.y - mark.last <= reach \
		and mark.step <= 2.0 / 60.0 + .002
	print("WATER_AB %s span %s %.3f-%.3f first=%.3f last=%.3f step=%.4f frames=%d %s" % [
		id, on, span.x, span.y, mark.first, mark.last, mark.step, mark.frames, 'OK' if whole else 'SHORT'])
	return whole


## Whether each roi= is <name>:<x0>,<y0>,<x1>,<y1>, shares of the view with
## the first corner above and left of the second, and named once.
func _valid_boxes(boxes: Array) -> bool:
	var named := {}
	for box: String in boxes:
		var name := box.get_slice(':', 0)
		var c := box.get_slice(':', 1).split(',')
		if name.is_empty() or not name.is_valid_ascii_identifier() or named.has(name) or c.size() != 4:
			return false
		for v: String in c:
			if not v.is_valid_float() or float(v) < 0.0 or float(v) > 1.0:
				return false
		if float(c[0]) >= float(c[2]) or float(c[1]) >= float(c[3]):
			return false
		named[name] = true
	return true


## Mean brightness of a box, every BOX_STEP pixels, in levels of 255.
func _box(image: Image, r: Rect2i) -> float:
	var sum := 0.0
	var count := 0
	for y in range(r.position.y, r.end.y, BOX_STEP):
		for x in range(r.position.x, r.end.x, BOX_STEP):
			var c := image.get_pixel(mini(x, image.get_width() - 1), mini(y, image.get_height() - 1))
			sum += (c.r * .2126 + c.g * .7152 + c.b * .0722) * 255.0
			count += 1
	return sum / maxf(count, 1)


## A red frame round a box on the region map.
func _outline(map: Image, r: Rect2i) -> void:
	var w := map.get_width()
	var h := map.get_height()
	for x in range(r.position.x, r.end.x + 1):
		for y: int in [r.position.y, r.end.y]:
			if x >= 0 and x < w and y >= 0 and y < h:
				map.set_pixel(x, y, Color.RED)
	for y in range(r.position.y, r.end.y + 1):
		for x: int in [r.position.x, r.end.x]:
			if x >= 0 and x < w and y >= 0 and y < h:
				map.set_pixel(x, y, Color.RED)


## Whether the options are known and well formed.
func _valid(options: Dictionary) -> bool:
	for key: String in options:
		var value := str(options[key])
		if not key in KNOWN:
			return false
		match key:
			'eye':
				var p := value.split(',')
				if p.size() != 3 or not (p[0].is_valid_float() and p[1].is_valid_float() and p[2].is_valid_float()):
					return false
			'size':
				var wh := value.split('x')
				if wh.size() != 2 or not wh[0].is_valid_int() or not wh[1].is_valid_int() or int(wh[0]) < 64 or int(wh[1]) < 64:
					return false
			'on':
				if not value in ['clock', 'time']:
					return false
			'spans':
				for part: String in value.split(','):
					var ab := part.split('-')
					if ab.size() != 2 or not ab[0].is_valid_float() or not ab[1].is_valid_float() or float(ab[0]) > float(ab[1]):
						return false
			'roi':
				pass
			'gobo':
				if not value.is_valid_float() or float(value) < 0.0 or float(value) > 0.5:
					return false
			'period':
				if not value in ['day', 'dawn', 'dusk', 'night']:
					return false
			'weather':
				if not value in ['clear', 'overcast', 'rain', 'fog']:
					return false
			'keep_views':
				if not value in ['4', '5']:
					return false
			'skip':
				if not value in ['0', '1']:
					return false
			'keep':
				if value.is_empty():
					return false
			'sheet', 'frames':
				if not value.is_valid_int() or int(value) < 1:
					return false
			_:
				if not value.is_valid_float():
					return false
	return true


## A small view whose pixels hold the renderer's TIME for the frame it is
## drawn in (whole seconds over 1024 and under it, and the fraction), in half
## floats, so it is read back with the other views.
func _time_view() -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(2, 2)
	view.use_hdr_2d = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tfloat s = floor(TIME);\n\tCOLOR = vec4(floor(s / 1024.0), mod(s, 1024.0), TIME - s, 1.0);\n}\n"
	var paint := ShaderMaterial.new()
	paint.shader = shader
	var rect := ColorRect.new()
	rect.size = Vector2(2, 2)
	rect.material = paint
	view.add_child(rect)
	root.add_child(view)
	return view


## The renderer's TIME in the frame last drawn.
func _time(view: SubViewport) -> float:
	var c := view.get_texture().get_image().get_pixel(0, 0)
	return roundf(c.r) * 1024.0 + roundf(c.g) + c.b


## The region of each grid pixel, by a ray from the eye through it: water (or
## shallow water) where it meets the water's plane first, over ground below
## it, dry where it meets the ground above the water within REACH.
func _regions(world, eye: Camera3D, size: Vector2i, level: float) -> PackedByteArray:
	var cols := size.x / GRID
	var lines := size.y / GRID
	var grid := PackedByteArray()
	grid.resize(cols * lines)
	for j in lines:
		for i in cols:
			var px := Vector2(i * GRID, j * GRID)
			var from := eye.project_ray_origin(px)
			var dir := eye.project_ray_normal(px)
			var code := NONE
			var t := 0.0
			var step := .1
			# Rays well above the horizon meet neither.
			while dir.y < .25 and t < REACH:
				var p := from + dir * t
				var ground := float(world.height(p.x, p.z))
				if p.y <= ground:
					code = DRY if ground > level else NONE
					break
				if p.y <= level:
					code = SHALLOW_WATER if level - ground < SHALLOW else WATER
					break
				t += step
				step = minf(step * 1.04, .5)
			grid[j * cols + i] = code
	return grid


## Largest channel difference at one pixel, in levels of 255.
func _gap(a: Image, b: Image, px: Vector2i) -> float:
	var d := a.get_pixelv(px) - b.get_pixelv(px)
	return maxf(absf(d.r), maxf(absf(d.g), absf(d.b))) * 255.0


## Mean brightness over the shallow, all-water and dry grid pixels.
func _means(image: Image, grid: PackedByteArray, cols: int) -> Vector3:
	var sums := [0.0, 0.0, 0.0, 0.0]
	var counts := [0, 0, 0, 0]
	for j in grid.size():
		var code: int = grid[j]
		if code == NONE:
			continue
		var c := image.get_pixel((j % cols) * GRID, (j / cols) * GRID)
		sums[code] += (c.r * .2126 + c.g * .7152 + c.b * .0722) * 255.0
		counts[code] += 1
	var shallow: float = sums[SHALLOW_WATER] / maxf(counts[SHALLOW_WATER], 1)
	var wet: float = (sums[WATER] + sums[SHALLOW_WATER]) / maxf(counts[WATER] + counts[SHALLOW_WATER], 1)
	var dry: float = sums[DRY] / maxf(counts[DRY], 1)
	return Vector3(shallow, wet, dry)


## The mean and the largest difference between two images over the grid.
func _diff(a: Image, b: Image, size: Vector2i) -> Vector2:
	var sum := 0.0
	var most := 0.0
	var count := 0
	for y in range(0, size.y, GRID):
		for x in range(0, size.x, GRID):
			var m := _gap(a, b, Vector2i(x, y))
			sum += m
			most = maxf(most, m)
			count += 1
	return Vector2(sum / float(count), most)


## How much brighter `on` is than `off` over the shallow grid pixels, and the
## share of them lifted by 4 levels or more.
func _lift(on: Image, off: Image, grid: PackedByteArray, cols: int) -> Vector2:
	var sum := 0.0
	var lit := 0
	var count := 0
	for j in grid.size():
		if grid[j] != SHALLOW_WATER:
			continue
		var px := Vector2i((j % cols) * GRID, (j / cols) * GRID)
		var d := on.get_pixelv(px) - off.get_pixelv(px)
		var up := maxf(d.r, maxf(d.g, d.b)) * 255.0
		sum += maxf(up, 0.0)
		if up >= 4.0:
			lit += 1
		count += 1
	return Vector2(sum / maxf(count, 1), float(lit) / maxf(count, 1))


## Signed C1 minus C0 over all visible water, not just the shallow region.
## Peak rise, greatest negative channel delta, maximum dry delta and share
## of water lifted by >= 2/255. Also report any >= 1/255 channel changed
## water occupancy and the fraction with a negative channel >= 2/255.
## Compare against same-frame A/A baseline; no visual approval in this probe.
func _gobo_diff(on: Image, off: Image, grid: PackedByteArray, cols: int) -> Array[float]:
	var sum := 0.0
	var count := 0
	var lit := 0
	var changed := 0
	var dark := 0
	var peak := 0.0
	var negative := 0.0
	var dry_max := 0.0
	for j in grid.size():
		var code: int = grid[j]
		if code == NONE: continue
		var px := Vector2i((j % cols) * GRID, (j / cols) * GRID)
		var d := (on.get_pixelv(px) - off.get_pixelv(px))
		if code == DRY:
			dry_max = maxf(dry_max, _gap(on, off, px))
			continue
		var y := (d.r * .2126 + d.g * .7152 + d.b * .0722) * 255.0
		sum += y
		var up := maxf(d.r, maxf(d.g, d.b)) * 255.0
		peak = maxf(peak, up)
		var down := -minf(d.r, minf(d.g, d.b)) * 255.0
		negative = maxf(negative, down)
		if maxf(up, down) >= .99: changed += 1
		if down >= 1.99: dark += 1
		if y >= 2.0: lit += 1
		count += 1
	return [sum / maxf(count, 1), peak, negative, dry_max, float(lit) / maxf(count, 1), float(changed) / maxf(count, 1), float(dark) / maxf(count, 1)]


func _four(v: PackedFloat32Array) -> String:
	return "%.1f/%.1f/%.1f/%.1f" % [v[0], v[1], v[2], v[3]]
