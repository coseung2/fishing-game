extends SceneTree
## The nature kit where a place sets it, on Forward+.
## godot --rendering-method forward_plus --audio-driver Dummy --path . --script tools/scenery/place_kit_preview.gd ++ [<place id>] <output.png>
## Builds only the place's photoreal ground and its kit layer
## (MapBase.waterside_kit: reeds, cover, boulders, deadwood and trees, by the
## "kit" rows in maps/photoreal/<place id>.json), not the whole place, so it
## draws in seconds even on a software renderer, under a plain sky and sun.
## The water is the photoreal water (maps/photoreal/WaterReal.gdshader) in the
## place's own colours, with a mirror for each view, so the sheet shows what
## the water reflects, the bed through the shallows, the foam where the water
## thins and the ground's wet rim above it. Top: a long reach of bank seen
## from the water. Middle: two stretches of bank seen from a boat. Bottom:
## the same patch of shallow water by the bank, close up, with the place's
## caustics on the left and with none on the right, so the light net on the
## bed can be told from the waves. Last row: the swash, where that cut's line
## meets the bank, seen close: on the left at the top of a lap, on the right
## as the water slides back, with the ground's wet film above it. The place
## defaults to 산빛 저수지.
## Needs a window, so on a shared PC run it through tools/hidden.ps1. Prints
## PLACE_PREVIEW_SHALLOW <place id> at=<x>,<z> depth=<m> light=<scene light>
## lit=<share of pixels> peak=<levels> (what the bottom cut's water takes for
## the scene's light, as WaterReal works it out from the mirror, then the share
## of its pixels the caustics lift by 4 levels of 255 or more and the most
## they lift one; it fails when that share is under 2% or the most under 6)
## and then PLACE_PREVIEW_SWASH <place id> at=<x>,<z> rise=<cm>cm
## travel=<cm>cm (how far the water's level and its edge along that line move
## between the last row's two moments, by MapBase.swash_at and the place's
## ground; it fails when the edge moves less than 2 cm) and
## PLACE_PREVIEW <place id> cover=<instances> pieces=<nodes> OK.
const SIZE := Vector2i(2000, 2000)
## The last row's right cut: this far into the water's slide back from the
## top of a lap (0 the top, 1 the lap's end).
const SWASH_BACK := .7
## The sun the sheet is lit by (see _light).
const SUN_ROTATION := Vector3(-32, -62, 0)
const SUN_ENERGY := 1.1
const WATER := 'res://maps/photoreal/WaterReal.gdshader'
## The water's keys MapBase.weather() passes to it, which `air` may override.
const WATER_KEYS := ['deep', 'shallow', 'reflect_far', 'reflect_near', 'flow', 'swell', 'murk', 'clarity', 'shore_fade', 'shore_foam', 'wave_strength']
## Each place: its script, construction seed, wind, its water's settings as
## the place passes them to MapBase.weather() (colours, murk, foam; the
## place's photoreal `air` is laid over them at run time) and [eye, target]
## for the three views, in the place's metres.
const PLACES := {
	'sanbit_reservoir': {
		'script': 'res://Reservoir.gd', 'seed': 45678, 'wind': [Vector2(.72, .68), .4],
		'water': {'deep': Vector3(.028, .08, .085), 'shallow': Vector3(.055, .105, .09), 'reflect_far': Vector3(.66, .70, .72), 'reflect_near': Vector3(.38, .43, .45), 'murk': .9, 'clarity': .8, 'shore_fade': 1.1, 'shore_foam': .22},
		'views': [
			[Vector3(0.0, 2.4, 24.0), Vector3(0.0, 2.0, -40.0)],
			[Vector3(-18.0, 1.6, -8.0), Vector3(-38.0, 2.6, -18.0)],
			[Vector3(16.0, 1.6, -12.0), Vector3(34.0, 2.6, -26.0)],
		],
	},
	'solgae_bend': {
		'script': 'res://maps/SolgaeBend.gd', 'seed': 147070311, 'wind': [Vector2(-.6, .8), .35],
		'water': {'deep': Vector3(.06, .12, .09), 'shallow': Vector3(.11, .17, .12), 'reflect_far': Vector3(.84, .86, .80), 'reflect_near': Vector3(.74, .80, .72), 'murk': 1.1},
		'views': [
			[Vector3(0.0, 2.4, 20.0), Vector3(-6.0, 2.0, -50.0)],
			[Vector3(-8.0, 1.6, -6.0), Vector3(-34.0, 2.6, -10.0)],
			[Vector3(10.0, 1.6, -20.0), Vector3(34.0, 2.6, -30.0)],
		],
	},
	'mist_valley': {
		'script': 'res://maps/MistValley.gd', 'seed': 70421, 'wind': [Vector2(.25, 1.0), .5],
		'water': {'deep': Vector3(.04, .12, .10), 'shallow': Vector3(.07, .17, .13), 'reflect_far': Vector3(.78, .88, .86), 'reflect_near': Vector3(.82, .92, .88), 'flow': Vector2(0, .25), 'murk': 1.4},
		'views': [
			[Vector3(14.2, 2.6, -4.0), Vector3(4.0, 2.0, 45.0)],
			[Vector3(4.8, 1.6, 10.0), Vector3(-14.0, 2.6, 16.0)],
			[Vector3(6.4, 1.6, 55.0), Vector3(24.0, 2.6, 62.0)],
		],
	},
	'fuji_lake': {
		'script': 'res://maps/FujiLake.gd', 'seed': 3776, 'wind': [Vector2(.4, .9), .3],
		'water': {'deep': Vector3(.05, .15, .24), 'shallow': Vector3(.1, .22, .24), 'reflect_far': Vector3(.85, .92, 1.0), 'reflect_near': Vector3(.7, .8, .88), 'murk': .5},
		'views': [
			[Vector3(-30.0, 2.8, -30.0), Vector3(-105.0, 4.0, -70.0)],
			[Vector3(-60.0, 1.6, -70.0), Vector3(-96.0, 3.0, -80.0)],
			[Vector3(66.0, 1.6, -56.0), Vector3(100.0, 3.0, -48.0)],
		],
	},
}


## Every view's water material, for _clock().
var _waters: Array[ShaderMaterial] = []
## The drawn ground's triangles, by the 1 m cell each one touches, so the
## swash is measured on the mesh the shaders draw on (the cells of a place's
## ground smooth a step in its height() into a slope).
var _tris := {}
var _tri_points := PackedVector3Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2 or (args.size() == 2 and not PLACES.has(args[0])):
		printerr("Pass [place id] and an output PNG; places: ", PLACES.keys())
		quit(2)
		return
	var id: String = args[0] if args.size() == 2 else 'sanbit_reservoir'
	var out: String = args[-1]
	var setup: Dictionary = PLACES[id]
	root.size = SIZE
	var stage := Node3D.new()
	root.add_child(stage)
	var place = load(setup['script']).new()
	place.place_id = id
	# Outside the tree _enter_tree() never runs, so read the place's look
	# (its ground scans and tints and its kit rows) the way the game does.
	place._enter_tree()
	# The water as the game draws it here: the place's own settings, then the
	# photoreal tier's `air` over them, as MapBase.weather() merges it.
	var water: Dictionary = setup['water'].duplicate()
	var air = place.look.get('air', {})
	if air is Dictionary:
		for key: String in WATER_KEYS:
			if air.has(key):
				water[key] = place._shader_value(air[key])
	if place.look.get('kit') is Dictionary:
		water['caustics'] = float(place.look.kit.get('caustics', 0.0))
		water['sunlight'] = SUN_ENERGY
		water['swash'] = float(place.look.kit.get('swash', 0.0))
	if not place.scanned:
		push_warning("place_kit_preview: not the photoreal tier, so the place's air and kit are missing; run it with --rendering-method forward_plus")
	place._seed_construction(setup['seed'])
	place.set_wind(setup['wind'][0], setup['wind'][1])
	place.terrain()
	# The game sets the mirror's clip once the water exists (MapBase.weather,
	# which this sheet skips); the sheet's water lies at y 0.
	if place._land and place._land.material_override is ShaderMaterial:
		(place._land.material_override as ShaderMaterial).set_shader_parameter('mirror_level', 0.0)
	var ground: int = place.get_child_count()
	var views: Array = setup['views'].duplicate()
	_index_ground(place._land)
	_lap_time('ground')
	var close := _shallow(place, views)
	if close.is_empty():
		printerr("place_kit_preview: no water 0.12 to 0.6 m deep along the bank views of ", id)
		quit(1)
		return
	views.append([close[0], close[1]])
	views.append([close[0], close[1]])
	place.waterside_kit()
	var lap := _swash(place, close)
	if lap.is_empty():
		printerr("place_kit_preview: no bank within 20 m past the close cut of ", id)
		quit(1)
		return
	views.append([lap.eye, lap.target])
	views.append([lap.eye, lap.target])
	var land: ShaderMaterial = place._land.material_override if place._land and place._land.material_override is ShaderMaterial else null
	var cover := 0
	var pieces := 0
	var k := 0
	for child: Node in place.get_children():
		place.remove_child(child)
		stage.add_child(child)
		if k >= ground:
			if child is MultiMeshInstance3D:
				cover += (child as MultiMeshInstance3D).multimesh.instance_count
			elif child is Node3D and not child is StaticBody3D:
				pieces += 1
		k += 1
	# MapBase makes its sun, reflection viewport and mirror camera up front and
	# only parents them when the whole place is built, so free them here too.
	for own: Node in [place.mirror, place.reflection, place.sun]:
		if own.get_parent() == null:
			own.free()
	place.free()
	_light(stage)
	_lap_time('kit')
	var shots: Array[SubViewport] = []
	var row := SIZE.y / 4
	var plain := water.duplicate()
	plain['caustics'] = 0.0
	var mirrors: Array[SubViewport] = []
	for i in views.size():
		var size := Vector2i(SIZE.x, row) if i == 0 else Vector2i(SIZE.x / 2, row)
		shots.append(_view(size, views[i][0], views[i][1], 50.0 if i == 0 else 60.0))
		mirrors.append(_water(stage, plain if i == 4 else water, shots[i], i + 2))
	# Every cut at the top of the swash's lap, then the last one again once the
	# water has slid back: the place's clock (swell_time) on the ground and on
	# each view's water, as MapBase sets it every frame in the game.
	_clock(land, lap.high)
	# Each phase draws only the cuts it keeps: software rendering in CI takes
	# minutes over all seven views and their mirrors.
	_draw_only(shots, mirrors, range(shots.size() - 1))
	for i in 8:
		await RenderingServer.frame_post_draw
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	var images: Array[Image] = []
	for i in shots.size() - 1:
		images.append(shots[i].get_texture().get_image())
	_lap_time('high')
	_clock(land, lap.back)
	_draw_only(shots, mirrors, [shots.size() - 1])
	for i in 4:
		await RenderingServer.frame_post_draw
	await create_timer(.3).timeout
	await RenderingServer.frame_post_draw
	images.append(shots[-1].get_texture().get_image())
	_lap_time('back')
	var sheet := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var at := [Vector2i.ZERO, Vector2i(0, row), Vector2i(SIZE.x / 2, row), Vector2i(0, row * 2), Vector2i(SIZE.x / 2, row * 2), Vector2i(0, row * 3), Vector2i(SIZE.x / 2, row * 3)]
	for i in images.size():
		var shot := images[i]
		shot.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, shots[i].size), at[i])
	var error := sheet.save_png(out)
	var shows := _caustic_check(id, close, mirrors[3], images[3], images[4])
	print("PLACE_PREVIEW_SWASH %s at=%.1f,%.1f rise=%.1fcm travel=%.1fcm" % [id, lap.at.x, lap.at.y, lap.rise * 100.0, lap.travel * 100.0])
	var moves: bool = lap.travel >= .02
	if not moves:
		printerr("place_kit_preview: the water's edge hardly moves in the last row of ", id)
	print("PLACE_PREVIEW %s cover=%d pieces=%d %s" % [id, cover, pieces, error_string(error)])
	quit(0 if error == OK and cover > 0 and pieces > 0 and shows and moves else 1)


## The swash pair (the last row): of sixteen lines from the close cut's
## target, starting with its own line carried on, the one whose bank lets the
## edge travel furthest (a wall or a steep rock barely shows the lap), where
## it first meets ground at the water's rest level, seen from 2.5 m back and
## 1.2 m up; the top of the first lap there in the first two
## (MapBase.swash_at) and SWASH_BACK of the way through its slide back; how far
## the level falls between the two and how far the edge moves along the line.
## Empty when no bank turns up within 20 m on any of them.
func _swash(place, close: Array) -> Dictionary:
	var from := Vector2(close[1].x, close[1].z)
	var ahead := (from - Vector2(close[0].x, close[0].z)).normalized()
	var best := {}
	for turn in 16:
		var lap := _swash_along(place, from, ahead.rotated(TAU * turn / 16.0))
		if not lap.is_empty() and (best.is_empty() or lap.travel > best.travel):
			best = lap
	return best


func _swash_along(place, from: Vector2, dir: Vector2) -> Dictionary:
	var rest := _edge(place, from, dir, 0.0)
	if rest < 0.0:
		return {}
	var p := from + dir * rest
	var high := 0.0
	var top := -INF
	for k in 200:
		var h: float = place.swash_at(p.x, p.y, k * .05)
		if h > top:
			top = h
			high = k * .05
	var wave: Vector4 = place.SWASH_WAVE
	var back := high + SWASH_BACK * (1.0 - wave.w) * wave.x
	var low: float = place.swash_at(p.x, p.y, back)
	var d_top := _edge(place, from, dir, top)
	var d_low := _edge(place, from, dir, low)
	var out := p - dir * 2.5
	var eye := Vector3(out.x, maxf(float(place.height(out.x, out.y)), 0.0) + 1.2, out.y)
	return {'eye': eye, 'target': Vector3(p.x, 0.0, p.y), 'high': high, 'back': back, 'at': p,
		'rise': top - low, 'travel': d_top - d_low if d_top >= 0.0 and d_low >= 0.0 else -1.0}


## How far along a line from a point in the water the drawn ground first
## rises to a height, in metres, or -1 when it does not within 20 m.
func _edge(place, from: Vector2, dir: Vector2, level: float) -> float:
	var last := _ground_y(place, from)
	for k in range(1, 801):
		var q := from + dir * (k * .025)
		var y := _ground_y(place, q)
		if y >= level:
			return (k - 1) * .025 + .025 * clampf((level - last) / maxf(y - last, .000001), 0.0, 1.0)
		last = y
	return -1.0


## Index the drawn ground's triangles by cell (place._land, the mesh that
## MapBase.ground() or scan_ground() built).
func _index_ground(land: MeshInstance3D) -> void:
	if land == null or land.mesh == null:
		return
	for surface in land.mesh.get_surface_count():
		var arrays := land.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if order.is_empty():
			order.resize(points.size())
			for i in points.size():
				order[i] = i
		for t in range(0, order.size() - 2, 3):
			var first := _tri_points.size()
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for c in 3:
				var p: Vector3 = land.transform * points[order[t + c]]
				_tri_points.append(p)
				lo = lo.min(Vector2(p.x, p.z))
				hi = hi.max(Vector2(p.x, p.z))
			for cx in range(floori(lo.x), floori(hi.x) + 1):
				for cz in range(floori(lo.y), floori(hi.y) + 1):
					var key := Vector2i(cx, cz)
					if not _tris.has(key):
						_tris[key] = []
					(_tris[key] as Array).append(first)


## The drawn ground's height at a point; height() where no triangle covers it.
func _ground_y(place, q: Vector2) -> float:
	var cell: Array = _tris.get(Vector2i(floori(q.x), floori(q.y)), [])
	for first: int in cell:
		var a := _tri_points[first]
		var b := _tri_points[first + 1]
		var c := _tri_points[first + 2]
		var v0 := Vector2(b.x - a.x, b.z - a.z)
		var v1 := Vector2(c.x - a.x, c.z - a.z)
		var v2 := Vector2(q.x - a.x, q.y - a.z)
		var det := v0.x * v1.y - v1.x * v0.y
		if absf(det) < .000001:
			continue
		var u := (v2.x * v1.y - v1.x * v2.y) / det
		var w := (v0.x * v2.y - v2.x * v0.y) / det
		if u >= -.0001 and w >= -.0001 and u + w <= 1.0001:
			return a.y + u * (b.y - a.y) + w * (c.y - a.y)
	return float(place.height(q.x, q.y))


## Draw the views at these indices and their mirrors, and stop the rest
## (their last frame stays in their textures).
func _draw_only(shots: Array[SubViewport], mirrors: Array[SubViewport], keep: Array) -> void:
	for i in shots.size():
		var mode := SubViewport.UPDATE_ALWAYS if keep.has(i) else SubViewport.UPDATE_DISABLED
		shots[i].render_target_update_mode = mode
		mirrors[i].render_target_update_mode = mode


## How long each step took, so a run that grows slow shows where.
func _lap_time(step: String) -> void:
	print("PLACE_PREVIEW_TIME %s %d ms" % [step, Time.get_ticks_msec()])


## The place's clock (swell_time) on the ground and every view's water.
func _clock(land: ShaderMaterial, t: float) -> void:
	if land:
		land.set_shader_parameter('swell_time', t)
	for mat: ShaderMaterial in _waters:
		mat.set_shader_parameter('swell_time', t)


## The close shallow cut: along each view in turn, the one that looks most
## nearly away from the sun first (so the bank ahead and the bed are lit, as
## caustics need), the first water 0.12 to 0.6 m deep in the place's ground,
## seen from 3 m farther out and 1.5 m above the water or the ground. Returns
## [eye, target, the bed's height there], or [] when no view crosses any.
func _shallow(place, views: Array) -> Array:
	var light := Basis.from_euler(SUN_ROTATION * PI / 180.0) * Vector3.FORWARD
	var away := Vector2(light.x, light.z).normalized()
	var order := views.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool:
		return Vector2(a[1].x - a[0].x, a[1].z - a[0].z).normalized().dot(away) > Vector2(b[1].x - b[0].x, b[1].z - b[0].z).normalized().dot(away))
	for v: Array in order:
		var from := Vector2(v[0].x, v[0].z)
		var dir := (Vector2(v[1].x, v[1].z) - from).normalized()
		for k in 320:
			var p := from + dir * (k * .25)
			var bed := float(place.height(p.x, p.y))
			if bed > -.6 and bed < -.12:
				var back := p - dir * 3.0
				var eye := Vector3(back.x, maxf(float(place.height(back.x, back.y)), 0.0) + 1.5, back.y)
				return [eye, Vector3(p.x, bed, p.y) + Vector3(dir.x, 0.0, dir.y) * .8, bed]
	return []


## Prints PLACE_PREVIEW_SHALLOW for the bottom row and returns whether the
## caustics show there: at least 2% of its pixels lifted by 4 levels of 255
## or more, and one by 6 or more.
func _caustic_check(id: String, close: Array, mirror: SubViewport, a: Image, b: Image) -> bool:
	# scene_light as WaterReal.gdshader takes it from the mirror's average.
	var image := mirror.get_texture().get_image()
	var avg := Color(0, 0, 0)
	for uv: Vector2 in [Vector2(.25, .3), Vector2(.75, .3), Vector2(.25, .7), Vector2(.75, .7)]:
		avg += image.get_pixelv(Vector2i(uv * Vector2(image.get_size() - Vector2i.ONE))) * .25
	var lin := avg.srgb_to_linear()
	var light := clampf((lin.r * .2126 + lin.g * .7152 + lin.b * .0722) * 1.6 + .05, .05, 1.2)
	var lit := 0
	var peak := 0
	for y in a.get_height():
		for x in a.get_width():
			var d := a.get_pixel(x, y) - b.get_pixel(x, y)
			var up := roundi(maxf(d.r, maxf(d.g, d.b)) * 255.0)
			peak = maxi(peak, up)
			if up >= 4:
				lit += 1
	var share := float(lit) / float(a.get_width() * a.get_height())
	print("PLACE_PREVIEW_SHALLOW %s at=%.1f,%.1f depth=%.2f light=%.2f lit=%.3f peak=%d" % [id, close[1].x, close[1].z, -close[2], light, share, peak])
	if share < .02 or peak < 6:
		printerr("place_kit_preview: the caustics hardly show in the bottom row of ", id)
		return false
	return true


## Sky and an evening sun raised a little so the bank is lit.
func _light(stage: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = SUN_ROTATION
	sun.light_color = Color("ffe4cc")
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	stage.add_child(sun)


## Still water at y 0 for one view: its own plane on its own render layer,
## seen only by that view's camera, with a mirror camera under the water
## rendering that view's reflection the way MapBase.reflect_lake does for the
## game's camera. Returns the mirror's viewport.
func _water(stage: Node3D, settings: Dictionary, view: SubViewport, layer: int) -> SubViewport:
	var camera: Camera3D = view.get_child(0)
	var image := SubViewport.new()
	image.size = view.size / 2
	image.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(image)
	var mirror := Camera3D.new()
	mirror.fov = camera.fov
	mirror.far = camera.far
	mirror.cull_mask = 1
	image.add_child(mirror)
	var direction := (-camera.global_basis.z).bounce(Vector3.UP)
	var point := camera.global_position * Vector3(1, -1, 1)
	mirror.look_at_from_position(point, point + direction, Vector3.UP)
	mirror.current = true
	var mat := ShaderMaterial.new()
	mat.shader = load(WATER)
	_waters.append(mat)
	for key: String in settings:
		mat.set_shader_parameter(key, settings[key])
	mat.set_shader_parameter('surface', image.get_texture())
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(320, 320)
	water.mesh = plane
	water.material_override = mat
	water.layers = 1 << (layer - 1)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(water)
	camera.cull_mask = 1 | water.layers
	return image


func _view(size: Vector2i, eye: Vector3, target: Vector3, fov: float) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var camera := Camera3D.new()
	camera.fov = fov
	camera.far = 400.0
	view.add_child(camera)
	camera.look_at_from_position(eye, target)
	camera.current = true
	return view
