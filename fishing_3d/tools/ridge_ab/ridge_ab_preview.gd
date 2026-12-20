extends SceneTree
## A/B of the hills across the lake below Mt Fuji at 후지 호숫가, on Forward+.
## godot --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --path . --script tools/ridge_ab/ridge_ab_preview.gd ++ <output folder>
## Builds the place whole, as the game builds it (MapCatalog.create, with its
## weather, sun, sky, water mirror and the photoreal tier's air), then draws
## the same cameras twice:
##   A: as the game draws it, the low hills in front of the mountain being
##      FujiLake._ready()'s third ridges() call (MapBase._ridges_lit: a strip
##      120x3 columns by 16 rows round (0, 0, -60), 230 m out, from -54 to
##      +54 degrees, 20 m high);
##   B: that one strip hidden and tools/ridge_ab/RidgeField.gd standing in
##      its place: the same arc, foot and skyline as a dense heightfield
##      with gullies, meshed in pieces with three levels of detail, painted
##      with the strip's own material.
## Nothing else changes between the two, and the place's clock is stopped
## (with --fixed-fps the renderer's clock moves the same 1/60 s a frame), so
## the difference is the ridge alone. Cameras: spawn (where the angler
## arrives: 1.59 m above spawn(), its yaw and pitch, 68 degrees, as
## Walker.gd and Lake._arrive set it), zoom (the same eye at the game's zoom
## of 39 degrees, aimed at the ridge under the mountain) and near (a review
## eye out on the lake 140 m from the ridge, 30 degrees, where the pieces
## show their finest level). Saves, per camera, ridge_A_<camera>_<method>.png,
## ridge_B_<camera>_<method>.png and ridge_AB_<camera>_<method>.png (A left,
## B right), and ridge_AB_<method>.png (every camera, A left, B right).
## Prints RIDGE_AB_A (the strip's columns, rows and triangles), RIDGE_AB_B
## (the grid, pieces and triangles per level), per camera
## RIDGE_AB_VIEW <camera> fov=<deg> lod0=<pieces> lod1=<pieces> lod2=<pieces>
## changed=<share of pixels that differ by more than 6 levels of 255>% (it
## fails when nothing changed) and RIDGE_AB <n> views OK.
## Desktop opt-in: the game never builds B, and this folder's .gdignore keeps
## both files out of the editor's file system, so no export (web or
## desktop) carries them or a UID for them: the web package is unchanged.
const MapCatalog := preload('res://maps/MapCatalog.gd')
const RidgeField := preload('res://tools/ridge_ab/RidgeField.gd')
const PLACE := 'fuji_lake'
const SIZE := Vector2i(1280, 720)
## The stretch, as FujiLake._ready() asks ridges() for it.
const CENTER := Vector3(0, 0, -60)
const RADIUS := 230.0
const FROM := -PI * .3
const TO := PI * .3
const TOP := 20.0
const STEPS := 120
const ROWS := 16
## Frames before the first shot of a camera (more for the very first, while
## the renderer readies its pipelines), and after the swap (the water's
## mirror follows a frame behind). The volumetric fog is drawn afresh each
## frame (no blending over frames), so a new camera needs no more.
const WARM := 4
const FIRST_WARM := 10
const SETTLE := 3
const EYE_HEIGHT := 1.59


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the output folder.")
		quit(2)
		return
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var method := RenderingServer.get_current_rendering_method()
	root.size = SIZE
	var world = MapCatalog.create(PLACE)
	root.add_child(world)
	await process_frame
	if not world.scanned:
		printerr("ridge_ab_preview: not the photoreal tier; run it with --rendering-method forward_plus")
		quit(1)
		return
	# The place's clock stops, so birds, boats and the swell hold still.
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for holder: WorldEnvironment in world.find_children("*", "WorldEnvironment", true, false):
		if holder.environment:
			holder.environment.volumetric_fog_temporal_reprojection_enabled = false
	var strip := _strip(world)
	if strip == null:
		printerr("ridge_ab_preview: no ridge strip round ", CENTER, " at ", PLACE)
		quit(1)
		return
	var cols := STEPS * 3 + 1
	print("RIDGE_AB_A cols=%d rows=%d tris=%d" % [cols, ROWS, (cols - 1) * (ROWS - 1) * 2])
	var started := Time.get_ticks_msec()
	var field = RidgeField.new(CENTER, RADIUS, FROM, TO, TOP, 13)
	field.build_field(RidgeField.crest_of(strip.mesh as ArrayMesh, cols, ROWS))
	var b: Node3D = field.build_meshes(world, strip.material_override)
	b.visible = false
	print("RIDGE_AB_B grid=%dx%d chunks=%d lod0=%d lod1=%d lod2=%d build=%dms" % [
		RidgeField.ALONG + 1, RidgeField.ACROSS + 1, RidgeField.CHUNKS,
		field.tris[0], field.tris[1], field.tris[2], Time.get_ticks_msec() - started])

	var spawn: Dictionary = world.spawn()
	var eye: Vector3 = spawn.position + Vector3(0, EYE_HEIGHT, 0)
	var view_far = world.get('view_far')
	var camera := Camera3D.new()
	camera.near = .035
	camera.far = 420.0 if view_far == null else maxf(420.0, float(view_far))
	world.add_child(camera)
	camera.current = true
	# Below the mountain on the ridge: the bearing from the centre to Fuji.
	var under := CENTER + Vector3(-40.0, 0, -312.0).normalized() * RADIUS
	var views := [
		{'name': 'spawn', 'fov': 68.0, 'eye': eye, 'turn': Vector3(float(spawn.get('pitch', -.11)), float(spawn.yaw), 0)},
		{'name': 'zoom', 'fov': 39.0, 'eye': eye, 'target': under + Vector3(0, 13.0, 0)},
		{'name': 'near', 'fov': 30.0, 'eye': Vector3(-15.0, 3.5, -150.0), 'target': under + Vector3(5.0, 9.0, -2.0)},
	]
	var sheet := Image.create(SIZE.x * 2, SIZE.y * views.size(), false, Image.FORMAT_RGBA8)
	var bad := 0
	for row in views.size():
		var view: Dictionary = views[row]
		var label: String = view.name
		var shot_started := Time.get_ticks_msec()
		camera.fov = view.fov
		if view.has('turn'):
			camera.position = view.eye
			camera.rotation = view.turn
		else:
			camera.look_at_from_position(view.eye, view.target, Vector3.UP)
		strip.visible = true
		b.visible = false
		var a_img: Image = await _shot(world, camera, FIRST_WARM if row == 0 else WARM)
		strip.visible = false
		b.visible = true
		var b_img: Image = await _shot(world, camera, SETTLE)
		var levels := [0, 0, 0]
		for piece: Node3D in field.pieces:
			levels[field.level_at(piece, camera.global_position)] += 1
		var changed := _changed(a_img, b_img)
		var pair := Image.create(SIZE.x * 2, SIZE.y, false, Image.FORMAT_RGBA8)
		pair.blit_rect(a_img, Rect2i(Vector2i.ZERO, SIZE), Vector2i.ZERO)
		pair.blit_rect(b_img, Rect2i(Vector2i.ZERO, SIZE), Vector2i(SIZE.x, 0))
		# A thin light line between the halves.
		pair.fill_rect(Rect2i(SIZE.x - 1, 0, 2, SIZE.y), Color(1, 1, 1, 1))
		sheet.blit_rect(pair, Rect2i(Vector2i.ZERO, pair.get_size()), Vector2i(0, row * SIZE.y))
		var saved := a_img.save_png(out.path_join('ridge_A_%s_%s.png' % [label, method]))
		if saved == OK:
			saved = b_img.save_png(out.path_join('ridge_B_%s_%s.png' % [label, method]))
		if saved == OK:
			saved = pair.save_png(out.path_join('ridge_AB_%s_%s.png' % [label, method]))
		print("RIDGE_AB_VIEW %s fov=%d lod0=%d lod1=%d lod2=%d changed=%.2f%%" % [
			label, roundi(camera.fov), levels[0], levels[1], levels[2], changed * 100.0])
		print("RIDGE_AB_TIME %s %d ms" % [label, Time.get_ticks_msec() - shot_started])
		if saved != OK or changed <= 0.0:
			printerr("ridge_ab_preview: ", label, " saved=", saved, " changed=", changed)
			bad += 1
	var error := sheet.save_png(out.path_join('ridge_AB_%s.png' % method))
	if bad == 0 and error == OK:
		print("RIDGE_AB %d views OK" % views.size())
	quit(0 if bad == 0 and error == OK else 1)


## FujiLake's third ridges() strip: the photoreal strip (Mountain.gdshader)
## whose first vertex stands at the front foot of the arc's start.
func _strip(world: Node3D) -> MeshInstance3D:
	var depth := TOP * 2.4
	var foot := CENTER + Vector3(sin(FROM), 0, -cos(FROM)) * (RADIUS - depth * .7)
	var count := (STEPS * 3 + 1) * ROWS
	for child in world.get_children():
		var o := child as MeshInstance3D
		if o == null or not (o.mesh is ArrayMesh) or not (o.material_override is ShaderMaterial):
			continue
		var shader: Shader = (o.material_override as ShaderMaterial).shader
		if shader == null or not shader.resource_path.ends_with('Mountain.gdshader'):
			continue
		var verts: PackedVector3Array = (o.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if verts.size() == count and Vector2(verts[0].x - foot.x, verts[0].z - foot.z).length() < .5:
			return o
	return null


## The window's picture after `frames` frames, the water's mirror following
## the camera as Lake.gd moves it.
func _shot(world, camera: Camera3D, frames: int) -> Image:
	for i in frames:
		world.reflect_lake(camera)
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image


## The share of pixels (every 4th each way) whose brightness differs by more
## than 6 levels of 255 between the two pictures.
func _changed(a: Image, b: Image) -> float:
	var seen := 0
	var moved := 0
	for y in range(0, SIZE.y, 4):
		for x in range(0, SIZE.x, 4):
			seen += 1
			if absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance()) > 6.0 / 255.0:
				moved += 1
	return float(moved) / maxi(seen, 1)
