extends SceneTree
## Same-frame A/A and caustics check of the photoreal water, in the game's own
## light and from a given eye, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --fixed-fps 60 --path . --script tools/scenery/water_ab_probe.gd ++ <place id> <output.png> [eye=<x>,<y>,<z>] [yaw=<deg>] [pitch=<deg>] [fov=<deg>] [size=<w>x<h>] [on=clock|time] [from=<s>] [to=<s>] [every=<frames>] [frames=<n>] [caustics=<strength>]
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
##   N: no water at all, so the pixels the water covers can be told.
## Nothing of the game is changed: the copies are drawn on render layers 11
## to 13, which nothing else in the game uses and the mirror (layer 1) does
## not see.
##
## Three clocks are kept apart. clock is the place's own (MapBase._clock, the
## swell_time the swell and the swash run on); time is the renderer's TIME,
## which the water's ripples, caustics and foam run on, read back from the
## GPU in the same frame; wall is the seconds since the engine started. With
## --fixed-fps every frame steps clock and time by the same 1/fps however
## long it takes to draw and read back, so no moment is skipped. on= picks
## the clock that from= and to= count on (clock unless given; defaults 0 and
## 20 s). Every `every` frames (1 unless given) and at most `frames` times
## (40 unless given) it prints
##   WATER_AB <place id> clock=<s> time=<s> wall=<s> shallow=<A>/<A2>/<C0>/<C1>
##   water=<A>/<A2>/<C0>/<C1> dry=<A>/<A2>/<C0>/<C1>
##   gap=<A>/<A2>/<C0>/<C1> aa=<mean>/<max> lift=<level> lit=<share>
## The regions are fixed once from the eye on a grid of pixels 8 apart:
## water where the ray meets the water's plane before the place's ground and
## the water changes the pixel (A against N; a pier or a reed in front keeps
## it out), shallow the part of that with the bed less than 0.6 m down, dry
## where the ray meets the ground above the water within 80 m. Each figure is
## the region's mean brightness in levels of 255 (Rec. 709 weights), and gap
## is water less dry, so a dip of the whole picture (the light) leaves gap
## where it was and a dip of the water alone moves it. aa is the mean and the
## largest difference of any grid pixel between A and A2; lift is how much
## brighter C1 is than C0 over the shallow region and lit the share of its
## pixels lifted by 4 levels or more. If the water goes dark in A and in C0
## the caustics are not the cause; if in A and not in C0 they are. The PNG
## has one row per line: A, A2, C0, C1 and N, then the region map (light
## blue shallow, blue water, sand dry). Prints once
## WATER_AB <place id> regions shallow=<n> water=<n> dry=<n> and ends with
## WATER_AB <place id> <lines> lines OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
## The angler's eye (Walker.gd): height above the spawn, downward tilt, view.
const EYE_HEIGHT := 1.59
const EYE_PITCH := -.11
const EYE_FOV := 68.0
## The copies' render layers (A2, C0, C1); the place's water is on layer 2.
const LAYERS := [11, 12, 13]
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
const KNOWN := ['eye', 'yaw', 'pitch', 'fov', 'size', 'on', 'from', 'to', 'every', 'frames', 'caustics']


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: Array[String] = []
	var options := {}
	for arg: String in OS.get_cmdline_user_args():
		if '=' in arg:
			options[arg.get_slice('=', 0)] = arg.get_slice('=', 1)
		else:
			args.append(arg)
	if args.size() != 2 or not _valid(options):
		printerr("Pass <place id> <output.png> and optionally eye=<x>,<y>,<z> yaw=<deg> pitch=<deg> fov=<deg> size=<w>x<h> on=clock|time from=<s> to=<s> every=<frames> frames=<n> caustics=<strength>")
		quit(2)
		return
	var id: String = args[0]
	var out: String = args[1]
	var by_time := str(options.get('on', 'clock')) == 'time'
	var from := float(options.get('from', '0'))
	var to := float(options.get('to', '20'))
	var every := int(options.get('every', '1'))
	var most := int(options.get('frames', '40'))
	var strength := float(options.get('caustics', '0.8'))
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
	var water := world.water as MeshInstance3D
	var mat := water.material_override as ShaderMaterial if water else null
	if mat == null or mat.shader == null or not mat.shader.resource_path.ends_with('WaterReal.gdshader'):
		printerr("water_ab_probe: ", id, " has no photoreal water")
		quit(1)
		return

	# The copies: the same mesh and place, each with its own material on its
	# own layer, on the place's clock like the water itself.
	for k in LAYERS.size():
		var copy := water.duplicate() as MeshInstance3D
		var m := mat.duplicate() as ShaderMaterial
		if k == 1:
			m.set_shader_parameter('caustics', 0.0)
		elif k == 2:
			m.set_shader_parameter('caustics', strength)
		copy.material_override = m
		copy.layers = 1 << (LAYERS[k] - 1)
		water.get_parent().add_child(copy)
		copy.global_transform = water.global_transform
		if world._swell_mats.has(mat):
			world._swell_mats.append(m)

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
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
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

	var cell := Vector2i(size.x / 6, size.y / 6)
	var rows: Array[Image] = []
	var lines := 0
	var frame := 0
	while lines < most:
		world.reflect_lake(eyes[0])
		await RenderingServer.frame_post_draw
		frame += 1
		var clock: float = world._clock
		var time := _time(clock_view)
		var now := time if by_time else clock
		if now > to:
			break
		if now < from or frame % every != 0:
			continue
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
			print("WATER_AB %s regions shallow=%d water=%d dry=%d" % [id, counts[SHALLOW_WATER], counts[WATER] + counts[SHALLOW_WATER], counts[DRY]])
			settled = true
		var shallow := PackedFloat32Array()
		var wet := PackedFloat32Array()
		var dry := PackedFloat32Array()
		var gap := PackedFloat32Array()
		for k in 4:
			var means := _means(shots[k], grid, cols)
			shallow.append(means.x)
			wet.append(means.y)
			dry.append(means.z)
			gap.append(means.y - means.z)
		var aa := _diff(shots[0], shots[1], size)
		var lift := _lift(shots[3], shots[2], grid, cols)
		print("WATER_AB %s clock=%.3f time=%.3f wall=%.2f shallow=%s water=%s dry=%s gap=%s aa=%.2f/%d lift=%.2f lit=%.3f" % [
			id, clock, time, Time.get_ticks_msec() / 1000.0, _four(shallow), _four(wet), _four(dry), _four(gap),
			aa.x, roundi(aa.y), lift.x, lift.y])
		var row := Image.create(cell.x * 6, cell.y, false, Image.FORMAT_RGBA8)
		for k in shots.size():
			shots[k].resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
			row.blit_rect(shots[k], Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * k, 0))
		var map := shown.duplicate() as Image
		map.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
		row.blit_rect(map, Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * 5, 0))
		rows.append(row)
		lines += 1
	if lines == 0:
		printerr("water_ab_probe: the ", 'time' if by_time else 'clock', " never reached ", from, " s before ", to, " s")
		quit(1)
		return
	var sheet := Image.create(cell.x * 6, cell.y * rows.size(), false, Image.FORMAT_RGBA8)
	for k in rows.size():
		sheet.blit_rect(rows[k], Rect2i(Vector2i.ZERO, rows[k].get_size()), Vector2i(0, cell.y * k))
	var error := sheet.save_png(out)
	if error != OK:
		printerr("water_ab_probe: could not save ", out, ": ", error_string(error))
		quit(1)
		return
	print("WATER_AB %s %d lines OK" % [id, lines])
	quit(0)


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
			'every', 'frames':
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


func _four(v: PackedFloat32Array) -> String:
	return "%.1f/%.1f/%.1f/%.1f" % [v[0], v[1], v[2], v[3]]
