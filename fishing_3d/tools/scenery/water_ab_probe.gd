extends SceneTree
## Same-frame A/A and caustics check of the photoreal water, in the game's own
## light and from the angler's own eye, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/water_ab_probe.gd ++ <place id> <output.png> [from=<s>] [to=<s>] [every=<frames>] [caustics=<strength>] [size=<w>x<h>] [frames=<n>]
## Builds the place whole, as the game builds it (MapCatalog.create, with its
## weather, sun, sky and the photoreal tier's air), and lets it run on its
## own clock as in the game. The eye stands where the angler arrives
## (spawn(): 1.59 m above it, looking along its yaw 0.11 rad down, 68 degree
## view, as Walker.gd and Lake._arrive set it), and the water's mirror follows
## it every frame as Lake.gd moves it. Four views of that one eye are drawn in
## the same frame, each seeing its own copy of the place's water and nothing
## else of the others:
##   A: the place's own water, as the game draws it;
##   A2: an identical copy of it, so A against A2 shows how much two draws of
##       the same water differ by themselves (the baseline any other
##       difference has to beat);
##   C0: the same water with the caustics off;
##   C1: the same water with the caustics at `caustics` (0.8 unless given).
## The views take the game window's anti-aliasing (MSAA 4x and SMAA, as
## MapBase.weather() sets it on the photoreal tier) and the window's size
## unless size= is given. Nothing of the game is changed: the copies are
## drawn on render layers 11 to 13, which nothing else in the game uses and
## the mirror (layer 1) does not see.
##
## From `from` to `to` seconds of the place's clock (MapBase._clock, the
## swell's and the swash's swell_time; defaults 0 and 20), every `every`
## frames (1 unless given) and at most `frames` times (40 unless given), it
## reads the four views back and prints a line:
##   WATER_AB <place id> clock=<s> engine=<s> a=<level> a2=<level>
##   c0=<level> c1=<level> aa=<level>/<level> lift=<level> lit=<share>
## clock is the place's clock and engine the seconds since the engine started
## (the shaders' TIME, which the water's ripples, caustics and foam run on);
## a, a2, c0 and c1 are each view's mean brightness in levels of 255 over its
## lower half, where the near water lies; aa is the mean and the largest
## difference of any pixel between A and A2; lift is the mean by which C1 is
## brighter than C0 and lit the share of pixels it lifts by 4 levels or more.
## A frame where the water goes dark shows as a dip in a: if c0 dips with it
## the caustics are not the cause, if a dips and c0 does not they are. The
## PNG has one row per line, the four views left to right, each at a quarter
## of its size. Ends with WATER_AB <place id> <lines> lines OK.
const MapCatalog := preload('res://maps/MapCatalog.gd')
## The angler's eye (Walker.gd): height above the spawn, downward tilt, view.
const EYE_HEIGHT := 1.59
const EYE_PITCH := -.11
const EYE_FOV := 68.0
## The copies' render layers (A2, C0, C1); the place's water is on layer 2.
const LAYERS := [11, 12, 13]
const NAMES := ['A', 'A2', 'C0', 'C1']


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
	var known := ['from', 'to', 'every', 'caustics', 'size', 'frames']
	var bad := args.size() != 2
	for key: String in options:
		var value := str(options[key])
		if not key in known:
			bad = true
		elif key == 'size':
			var wh := value.split('x')
			bad = bad or wh.size() != 2 or not wh[0].is_valid_int() or not wh[1].is_valid_int() or int(wh[0]) < 64 or int(wh[1]) < 64
		elif key in ['every', 'frames']:
			bad = bad or not value.is_valid_int() or int(value) < 1
		else:
			bad = bad or not value.is_valid_float()
	if bad:
		printerr("Pass <place id> <output.png> and optionally from=<s> to=<s> every=<frames> caustics=<strength> size=<w>x<h> frames=<n>")
		quit(2)
		return
	var id: String = args[0]
	var out: String = args[1]
	var from := float(options.get('from', '0'))
	var to := float(options.get('to', '20'))
	var every := int(options.get('every', '1'))
	var most := int(options.get('frames', '40'))
	var strength := float(options.get('caustics', '0.8'))
	var size := root.size
	if options.has('size'):
		var wh := str(options['size']).split('x')
		size = Vector2i(int(wh[0]), int(wh[1]))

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
	var mats: Array[ShaderMaterial] = [mat]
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
		mats.append(m)

	# The angler's eye, once per view, in views that share the game's world.
	var spawn: Dictionary = world.spawn()
	var at: Vector3 = spawn.position + Vector3(0, EYE_HEIGHT, 0)
	var turn := Vector3(EYE_PITCH, float(spawn.get('yaw', 0.0)), 0.0)
	var view_far = world.get('view_far')
	var all_but_water := 0xFFFFF & ~(water.layers | (1 << (LAYERS[0] - 1)) | (1 << (LAYERS[1] - 1)) | (1 << (LAYERS[2] - 1)))
	var views: Array[SubViewport] = []
	var eyes: Array[Camera3D] = []
	for k in 4:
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
		eye.fov = EYE_FOV
		eye.near = .035
		eye.far = 420.0 if view_far == null else maxf(420.0, float(view_far))
		eye.cull_mask = all_but_water | (water.layers if k == 0 else 1 << (LAYERS[k - 1] - 1))
		view.add_child(eye)
		eye.position = at
		eye.rotation = turn
		eye.current = true
		views.append(view)
		eyes.append(eye)
	# The game's own window shows nothing here; the four views draw it.
	root.disable_3d = true

	var cell := size / 2
	var rows: Array[Image] = []
	var lines := 0
	var frame := 0
	while lines < most:
		world.reflect_lake(eyes[0])
		await RenderingServer.frame_post_draw
		frame += 1
		var clock: float = world._clock
		if clock > to:
			break
		if clock < from or frame % every != 0:
			continue
		var shots: Array[Image] = []
		for view in views:
			var shot := view.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			shots.append(shot)
		var a := _level(shots[0])
		var diff := _diff(shots[0], shots[1])
		var lift := _lift(shots[3], shots[2])
		print("WATER_AB %s clock=%.2f engine=%.2f a=%.1f a2=%.1f c0=%.1f c1=%.1f aa=%.2f/%d lift=%.2f lit=%.3f" % [
			id, clock, Time.get_ticks_msec() / 1000.0, a, _level(shots[1]), _level(shots[2]), _level(shots[3]),
			diff.x, roundi(diff.y), lift.x, lift.y])
		var row := Image.create(cell.x * 4, cell.y, false, Image.FORMAT_RGBA8)
		for k in 4:
			shots[k].resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
			row.blit_rect(shots[k], Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * k, 0))
		rows.append(row)
		lines += 1
	if lines == 0:
		printerr("water_ab_probe: the place's clock never reached ", from, " s before ", to, " s")
		quit(1)
		return
	var sheet := Image.create(cell.x * 4, cell.y * rows.size(), false, Image.FORMAT_RGBA8)
	for k in rows.size():
		sheet.blit_rect(rows[k], Rect2i(Vector2i.ZERO, rows[k].get_size()), Vector2i(0, cell.y * k))
	var error := sheet.save_png(out)
	if error != OK:
		printerr("water_ab_probe: could not save ", out, ": ", error_string(error))
		quit(1)
		return
	print("WATER_AB %s %d lines OK" % [id, lines])
	quit(0)


## Mean brightness (Rec. 709 weights on the stored values) of the image's
## lower half, in levels of 255.
func _level(image: Image) -> float:
	var sum := 0.0
	var top := image.get_height() / 2
	for y in range(top, image.get_height()):
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			sum += c.r * .2126 + c.g * .7152 + c.b * .0722
	return sum * 255.0 / float(image.get_width() * (image.get_height() - top))


## The mean and the largest difference between two images, any channel, in
## levels of 255.
func _diff(a: Image, b: Image) -> Vector2:
	var sum := 0.0
	var most := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var d := a.get_pixel(x, y) - b.get_pixel(x, y)
			var m := maxf(absf(d.r), maxf(absf(d.g), absf(d.b))) * 255.0
			sum += m
			most = maxf(most, m)
	return Vector2(sum / float(a.get_width() * a.get_height()), most)


## How much brighter `on` is than `off`: the mean lift of the lower half in
## levels of 255, and the share of its pixels lifted by 4 levels or more.
func _lift(on: Image, off: Image) -> Vector2:
	var sum := 0.0
	var lit := 0
	var top := on.get_height() / 2
	for y in range(top, on.get_height()):
		for x in on.get_width():
			var d := on.get_pixel(x, y) - off.get_pixel(x, y)
			var up := maxf(d.r, maxf(d.g, d.b)) * 255.0
			sum += maxf(up, 0.0)
			if up >= 4.0:
				lit += 1
	var count := float(on.get_width() * (on.get_height() - top))
	return Vector2(sum / count, float(lit) / count)
