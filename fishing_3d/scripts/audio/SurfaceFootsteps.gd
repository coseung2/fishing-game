extends AudioStreamPlayer
## Listener-local soles. The M switch owns playback; these sounds never draw
## from the reservoir, bait or catch RNG. No recorded or downloaded samples.

const RATE := 22050
const FRAMES := 3969 # 180 ms, shorter than a running step.
const PITCH := [0.974, 1.036, 0.956, 1.013, 0.988, 1.051]

var enabled := false
var _clips := {}
var _progress := 0.35
var _beat := 0
var _path_mesh: MeshInstance3D
var _path_source: ArrayMesh
var _vertices: PackedVector3Array
var _colors: PackedColorArray
var _indices: PackedInt32Array


func bind_terrain(world: Node3D) -> void:
	# A visual gravel ribbon lies 6 mm above the yard, not a collision box.
	# Read the exact painted triangles once; never change movement geometry.
	_path_mesh = null
	_path_source = null
	_vertices = PackedVector3Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()
	var path := world.get_node_or_null("HeroApproach/WeatheredGravel") as MeshInstance3D
	if path != null:
		var mesh := path.mesh as ArrayMesh
		if mesh != null and mesh.get_surface_count() == 1 \
				and mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES:
			var data := mesh.surface_get_arrays(0)
			if _valid_gravel_surface(data):
				_vertices = data[Mesh.ARRAY_VERTEX]
				_colors = data[Mesh.ARRAY_COLOR]
				_indices = data[Mesh.ARRAY_INDEX]
				_path_source = mesh
				_path_mesh = path
				return
	# Only warn on binding, not on each step. The soil collider still works.
	push_warning("Footsteps: WeatheredGravel is missing or invalid; using the ground surface.")


static func _valid_gravel_surface(data: Array) -> bool:
	if (data.size() != Mesh.ARRAY_MAX
			or not (data[Mesh.ARRAY_VERTEX] is PackedVector3Array)
			or not (data[Mesh.ARRAY_COLOR] is PackedColorArray)
			or not (data[Mesh.ARRAY_INDEX] is PackedInt32Array)):
		return false
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if vertices.size() < 3 or colors.size() != vertices.size() \
			or indices.size() < 3 or indices.size() % 3 != 0:
		return false
	for i in vertices.size():
		if not vertices[i].is_finite() or not is_finite(colors[i].a):
			return false
	for vertex in indices:
		if vertex < 0 or vertex >= vertices.size():
			return false
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var area := (b - a).cross(c - a).y
		if not is_finite(area) or is_zero_approx(area):
			return false
	return true


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		hush()
	elif _clips.is_empty():
		for kind in [&"wood", &"gravel", &"soil"]:
			_clips[kind] = _sole(kind)


func hush() -> void:
	_progress = 0.35
	if playing:
		stop()


func travel(actor: CharacterBody3D, before: Vector3, intent: Vector3,
		was_grounded: bool, dt: float) -> void:
	# Called after move_and_slide AND all shoreline/stance rollbacks. Per-tick
	# deltas exclude e.g. reset-to-dock; don't count a slope slip or wall push.
	var offset := actor.position - before
	var metres := Vector2(offset.x, offset.z).length()
	var speed := metres / dt if dt > 0.0 else 0.0
	if not was_grounded or not actor.is_on_floor() or speed < 0.16 or speed > 6.5 \
			or intent.dot(offset) <= metres * 0.08:
		hush()
		return
	_progress += metres / lerpf(0.78, 1.50, clampf((speed - 1.55) / 4.25, 0.0, 1.0))
	if _progress < 1.0:
		return
	_progress -= 1.0
	var kind := _underfoot(actor)
	if not _clips.has(kind):
		return
	stream = _clips[kind]
	pitch_scale = PITCH[_beat]
	_beat = (_beat + 1) % PITCH.size()
	volume_db = lerpf(-15.0, -9.0, clampf(speed / 5.8, 0.0, 1.0))
	play()


func _underfoot(actor: CharacterBody3D) -> StringName:
	# One ray per heel strike, not per frame. Only tagged walkable surfaces:
	# no inferred plank tone from touching a pole, roof, wall or counter.
	var foot := actor.global_position
	var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.16,
		foot - Vector3.UP * 0.2, actor.collision_mask)
	query.exclude = [actor.get_rid()]
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < cos(actor.floor_max_angle):
		return &""
	var kind: StringName = hit.collider.get_meta(&"footstep_surface", &"")
	if kind == &"soil" and _on_gravel(hit.position):
		return &"gravel"
	return kind


func _on_gravel(at: Vector3) -> bool:
	if not is_instance_valid(_path_mesh) or _path_mesh.mesh != _path_source or not _path_mesh.is_visible_in_tree():
		return false
	var p := _path_mesh.to_local(at)
	if not _path_mesh.get_aabb().grow(0.025).has_point(p):
		return false
	# Fade to earth on the feathered ends and shoulders, not an XZ rectangle.
	for i in range(0, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i + 1]
		var c := _indices[i + 2]
		p.y = _vertices[a].y
		var w := Geometry3D.get_triangle_barycentric_coords(p, _vertices[a], _vertices[b], _vertices[c])
		if minf(w.x, minf(w.y, w.z)) >= -0.0001:
			return w.dot(Vector3(_colors[a].a, _colors[b].a, _colors[c].a)) >= 0.35
	return false


static func _sole(kind: StringName) -> AudioStreamWAV:
	# Original heel + later toe. Wood rings, gravel crackles in brief bright
	# clusters, and soft earth absorbs most of the high-frequency scrape.
	var pcm := PackedByteArray()
	pcm.resize(FRAMES * 2)
	var state := 3901
	var low := 0.0
	var grit := 0.0
	for i in FRAMES:
		state = (state * 16807) % 2147483647
		var noise := state / 1073741824.0 - 1.0
		low = lerpf(low, noise, 0.135)
		grit = 1.0 if state % 131 == 0 else grit * 0.967
		var t := float(i) / RATE
		var heel := exp(-t * 28.0)
		var toe_time := maxf(0.0, t - 0.053)
		var toe := minf(1.0, toe_time * 220.0) * exp(-toe_time * 33.0)
		var wave := 0.0
		match kind:
			&"wood":
				wave = heel * (0.54 * sin(TAU * 164.0 * t) + 0.26 * sin(TAU * 371.0 * t) + 0.17 * noise)
				wave += toe * (0.28 * sin(TAU * 117.0 * toe_time) + 0.36 * low)
			&"gravel":
				wave = heel * (0.27 * sin(TAU * 103.0 * t) + 0.32 * low)
				wave += (heel + 0.9 * toe) * (noise - low) * (0.22 + 0.6 * grit)
			&"soil":
				wave = heel * 0.41 * sin(TAU * 87.0 * t) + low * (0.79 * heel + 0.72 * toe)
		var envelope := minf(1.0, t * 500.0) * minf(1.0, (FRAMES - i - 1) / 220.0)
		pcm.encode_s16(i * 2, roundi(clampf(wave * envelope, -1.0, 1.0) * 30000.0))
	var clip := AudioStreamWAV.new()
	clip.resource_name = String(kind)
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	return clip
