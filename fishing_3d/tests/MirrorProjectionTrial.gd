extends "res://tools/CheckedTree.gd"
## CI: Mirror projection: [1-9]\d* checks, 0 failures
## The water reads its mirror picture through the camera that drew it
## (maps/PlanarMirror.gd, maps/Mirror.gdshaderinc). For a picture drawn this
## frame that must be the very place reading it by the screen found; for a view
## turned since, the place the old view saw; and after a step, far things must
## stay where they were.
const PlanarMirror := preload('res://maps/PlanarMirror.gd')
const SCREEN := Vector2i(1280, 720)
const PICTURE := Vector2i(640, 360)
## A quarter of a screen pixel.
const NEAR := 2e-4
## The renderers that draw downward (Forward+) and upward (web).
const FLIPS: Array[float] = [-1.0, 1.0]
var checks := 0
var failures := 0


class Place extends Node3D:
	var reflection := SubViewport.new()
	var mirror := Camera3D.new()
	var water := MeshInstance3D.new()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20: printerr("MIRROR_PROJECTION_FAIL: ", what)


## Where reading by the screen looks for what stands at pixel `at`.
static func by_screen(at: Vector2, flip: float) -> Vector2:
	var u := at.x / SCREEN.x
	var v := at.y / SCREEN.y
	# `v` counts from the top, as SCREEN_UV does where flip is -1.
	return Vector2(u, 1.0 - v) if flip < 0.0 else Vector2(u, v)


## Whether this aim drew a picture: whether the water was told a new camera.
func drawn(picture: PlanarMirror, place: Place, cam: Camera3D, material: ShaderMaterial, resolution := PICTURE) -> bool:
	material.set_shader_parameter('mirror_vp', Projection())
	picture.aim(place, cam, resolution)
	var told: Projection = material.get_shader_parameter('mirror_vp')
	return told != Projection()


## A step taken since the picture: far things keep their place in the water,
## as does anything standing as far past it as the picture was told.
func walked(place: Place, cam: Camera3D, material: ShaderMaterial, rng: RandomNumberGenerator) -> void:
	var picture := PlanarMirror.new()
	var tried := 0
	for pose in 24:
		cam.fov = rng.randf_range(40.0, 75.0)
		var stood := Vector3(rng.randf_range(-30, 30), rng.randf_range(.8, 6.0), rng.randf_range(-30, 30))
		cam.global_position = stood
		cam.global_rotation = Vector3(rng.randf_range(-.6, -.1), rng.randf_range(-PI, PI), 0)
		picture.reach = 0.0
		picture.aim(place, cam, PICTURE)
		check(material.get_shader_parameter('mirror_nearness') == 0.0, "endlessly far unless told")
		var vp: Projection = material.get_shader_parameter('mirror_vp')
		var step := Vector3(rng.randf_range(-.25, .25), rng.randf_range(-.1, .1), rng.randf_range(-.25, .25))
		var eye := stood + step
		for i in 12:
			var pixel := Vector2(rng.randf_range(0, SCREEN.x), rng.randf_range(0, SCREEN.y))
			var ray := cam.project_ray_normal(pixel)
			if ray.y > -.03: continue
			# What the picture holds along this way, and the water point that
			# shows it to the eye after the step.
			var from := stood * Vector3(1, -1, 1)
			var way := ray * Vector3(1, -1, 1)
			for far_off: float in [20000.0, rng.randf_range(10.0, 80.0)]:
				var thing := from + way * ((stood.y / way.y) + far_off)
				var under := eye * Vector3(1, -1, 1)
				var on := under + (thing - under) * (eye.y / (thing.y - under.y))
				var reach := 0.0 if far_off > 1000.0 else thing.distance_to(on)
				var clip: Vector4 = vp * Vector4(thing.x, thing.y, thing.z, 1.0)
				var held := Vector2(.5, .5) + Vector2(.5, -.5) * Vector2(clip.x, clip.y) / clip.w
				var read := PlanarMirror.uv(vp, eye, on, -1.0, 1.0 / reach if reach > 0.0 else 0.0)
				check(read.distance_to(held) < NEAR, "stays put %.0f m off (pose %d)" % [far_off, pose])
				tried += 1
	check(tried > 100, "steps were tried (%d)" % tried)
	picture.reach = 50.0
	picture.due()
	picture.aim(place, cam, PICTURE)
	check(absf(float(material.get_shader_parameter('mirror_nearness')) - .02) < 1e-6, "the water is told how far")
	# Left as it was for the rest of the trial.
	material.set_shader_parameter('mirror_nearness', 0.0)


## With frames between, the picture is wider than the view: the water must
## find in it what the wide camera put there, and a turn short of the limit
## must still find every point of the water inside it.
func widened(place: Place, cam: Camera3D, material: ShaderMaterial, rng: RandomNumberGenerator) -> void:
	var picture := PlanarMirror.new()
	picture.every = PlanarMirror.GAME
	for pose in 24:
		cam.fov = rng.randf_range(40.0, 75.0)
		cam.global_position = Vector3(rng.randf_range(-30, 30), rng.randf_range(.8, 6.0), rng.randf_range(-30, 30))
		cam.global_rotation = Vector3(rng.randf_range(-.9, -.1), rng.randf_range(-PI, PI), 0)
		var eye := cam.global_position
		picture.due()
		picture.aim(place, cam, PICTURE)
		check(place.reflection.size == Vector2i((Vector2(PICTURE) * PlanarMirror.WIDEN).round()), "a larger picture")
		check(place.mirror.fov > cam.fov, "a wider picture")
		var narrow: float = material.get_shader_parameter('mirror_narrow')
		check(absf(narrow - 1.0 / PlanarMirror.WIDEN) < 1e-6, "the water knows the view's share")
		var vp: Projection = material.get_shader_parameter('mirror_vp')
		var wide := PlanarMirror.view_projection(place.mirror, place.mirror.fov, place.reflection.size)
		var turn := PlanarMirror.turn_limit(cam.fov) * .99
		for yaw in [-turn, 0.0, turn]:
			for pitch in [-turn, 0.0, turn]:
				if yaw != 0.0 and pitch != 0.0: continue
				var kept := cam.global_rotation
				cam.global_rotation = kept + Vector3(pitch, yaw, 0)
				for i in 12:
					# The screen's corners, then anywhere.
					var pixel := Vector2(SCREEN.x * (i % 2), SCREEN.y * ((i / 2) % 2)) if i < 4 \
						else Vector2(rng.randf_range(0, SCREEN.x), rng.randf_range(0, SCREEN.y))
					var ray := cam.project_ray_normal(pixel)
					if ray.y > -.03: continue
					var at := eye + ray * (eye.y / -ray.y)
					if at.distance_to(eye) > 120.0: continue
					var found := PlanarMirror.tex(PlanarMirror.uv(vp, eye, at, -1.0), narrow)
					check(found.distance_to(PlanarMirror.uv(wide, eye, at, -1.0)) < NEAR, "found where the wide camera drew it (pose %d)" % pose)
					check(found.x >= 0.0 and found.x <= 1.0 and found.y <= 1.0, "a turn short of the limit stays in the picture (pose %d, %s)" % [pose, found])
				cam.global_rotation = kept


## As the game draws it: a new picture on every other frame, at once after a
## big change, and what the water is told changes with the picture only.
func every_other_frame(place: Place, cam: Camera3D, material: ShaderMaterial) -> void:
	var picture := PlanarMirror.new()
	picture.every = PlanarMirror.GAME
	var mode := place.reflection.render_target_update_mode
	cam.fov = 60.0
	cam.global_position = Vector3(1, 2, 3)
	cam.global_rotation = Vector3(-.2, 0, 0)
	await process_frame
	check(drawn(picture, place, cam, material), "the first aim draws")
	await process_frame
	var stood := place.mirror.global_transform
	cam.global_rotation.y += .01
	cam.global_position.x += PlanarMirror.MOVE * .5
	check(not drawn(picture, place, cam, material), "a small turn waits for its frame")
	check(place.mirror.global_transform == stood, "the mirror camera waits with it")
	await process_frame
	check(drawn(picture, place, cam, material), "the second frame draws")
	for i in 6:
		await process_frame
		check(drawn(picture, place, cam, material) == (i % 2 == 1), "every other frame (%d)" % i)
	# Each of these comes right after a picture and does not wait.
	await process_frame
	cam.global_rotation.y += PlanarMirror.TURN * 2.0
	check(drawn(picture, place, cam, material), "a big turn draws at once")
	await process_frame
	cam.global_position.z += PlanarMirror.MOVE * 2.0
	check(drawn(picture, place, cam, material), "a big step draws at once")
	# The slower walk (Walker.gd), a frame of it at 60.
	for i in 4:
		await process_frame
		cam.global_position.z += 1.55 / 60.0
		check(drawn(picture, place, cam, material), "walking draws every frame (%d)" % i)
	await process_frame
	cam.fov += PlanarMirror.ZOOM * 2.0
	check(drawn(picture, place, cam, material), "a zoom draws at once")
	await process_frame
	var taller := PICTURE + Vector2i(0, 40)
	check(drawn(picture, place, cam, material, taller), "another picture size draws at once")
	await process_frame
	picture.due()
	check(drawn(picture, place, cam, material, taller), "due() draws at once")
	check(place.reflection.render_target_update_mode == mode, "the viewport's own setting is left alone")
	# Back to every frame: the picture must not stay as the last single draw
	# left it, even before the next aim.
	var rid := place.reflection.get_viewport_rid()
	await process_frame
	check(int(RenderingServer.viewport_get_update_mode(rid)) != int(mode), "drawn once at a time")
	picture.every = 1
	check(int(RenderingServer.viewport_get_update_mode(rid)) == int(mode), "every frame again")
	for i in 2:
		await process_frame
		check(drawn(picture, place, cam, material), "every aim draws again (%d)" % i)
		check(int(RenderingServer.viewport_get_update_mode(rid)) == int(mode), "and stays on (%d)" % i)


func run() -> void:
	var screen := SubViewport.new()
	screen.size = SCREEN
	root.add_child(screen)
	var cam := Camera3D.new()
	screen.add_child(cam)
	var place := Place.new()
	root.add_child(place)
	place.add_child(place.reflection)
	place.reflection.add_child(place.mirror)
	place.add_child(place.water)
	var material := ShaderMaterial.new()
	material.shader = load('res://Water.gdshader')
	place.water.material_override = material
	var picture := PlanarMirror.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var turned_apart := 0
	var turned := 0
	for pose in 24:
		cam.fov = rng.randf_range(40.0, 75.0)
		cam.global_position = Vector3(rng.randf_range(-30, 30), rng.randf_range(.8, 6.0), rng.randf_range(-30, 30))
		cam.global_rotation = Vector3(rng.randf_range(-.9, .05), rng.randf_range(-PI, PI), 0)
		var eye := cam.global_position
		picture.aim(place, cam, PICTURE)
		check(place.mirror.global_position.distance_to(eye * Vector3(1, -1, 1)) < 1e-4, "mirror stands under the eye")
		check((-place.mirror.global_basis.z).dot((-cam.global_basis.z).bounce(Vector3.UP)) > .9999, "mirror looks back up")
		check(place.reflection.size == PICTURE, "picture size")
		check(material.get_shader_parameter('mirror_given') == true, "the water is given the camera")
		var vp: Projection = material.get_shader_parameter('mirror_vp')
		var floor_points: Array[Vector3] = []
		var seen_at: Array[Vector2] = []
		for i in 40:
			var pixel := Vector2(rng.randf_range(0, SCREEN.x), rng.randf_range(0, SCREEN.y))
			var ray := cam.project_ray_normal(pixel)
			if ray.y > -.03: continue
			var on_plane := eye + ray * (eye.y / -ray.y)
			if on_plane.distance_to(eye) > 120.0: continue
			# The water as drawn, a little up or down with the swell.
			var high := rng.randf_range(-.2, .3)
			var at := eye + ray * ((eye.y - high) / -ray.y)
			for flip in FLIPS:
				check(PlanarMirror.uv(vp, eye, at, flip).distance_to(by_screen(pixel, flip)) < NEAR, "the drawn frame reads as before (pose %d)" % pose)
				# Flat water throws the view ray straight back up.
				check(PlanarMirror.way_uv(vp, ray * Vector3(1, -1, 1), flip).distance_to(by_screen(pixel, flip)) < NEAR, "a thrown ray reads as before (pose %d)" % pose)
			floor_points.append(on_plane)
			seen_at.append(pixel)
		# Any way off the water, as the sea's waves throw it.
		for i in 12:
			var way := Vector3(rng.randf_range(-1, 1), rng.randf_range(.02, 1), rng.randf_range(-1, 1)).normalized()
			var mirrored := way * Vector3(1, -1, 1)
			if (-cam.global_basis.z).dot(mirrored) < .2: continue
			var pixel := cam.unproject_position(eye + mirrored * 10.0)
			for flip in FLIPS:
				check(PlanarMirror.way_uv(vp, way, flip).distance_to(by_screen(pixel, flip)) < 5e-4, "a sea wave's ray (pose %d)" % pose)
		# The view turns before the next picture: the water still finds each
		# point where the picture holds it.
		cam.global_rotation += Vector3(rng.randf_range(-.05, .05), rng.randf_range(.05, .15), 0)
		for i in floor_points.size():
			if cam.is_position_behind(floor_points[i]): continue
			var read := PlanarMirror.uv(vp, cam.global_position, floor_points[i], -1.0)
			check(read.distance_to(by_screen(seen_at[i], -1.0)) < NEAR, "a turned view reads the old picture (pose %d)" % pose)
			turned += 1
			if read.distance_to(by_screen(cam.unproject_position(floor_points[i]), -1.0)) > .02: turned_apart += 1
	# Reading by the screen would have been far off: the trial can tell.
	check(turned > 100 and turned_apart > turned / 2, "turned views were tried (%d of %d apart)" % [turned_apart, turned])
	walked(place, cam, material, rng)
	await every_other_frame(place, cam, material)
	widened(place, cam, material, rng)
	place.free()
	screen.free()
	print("Mirror projection: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
