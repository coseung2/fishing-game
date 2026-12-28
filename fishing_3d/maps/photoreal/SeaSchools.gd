extends "res://maps/LakeLife.gd"
## What swims under the boat: horse mackerel and chub mackerel drawn to her
## shade and to the bait that goes over the side, a couple of metres down
## where the water still shows them. What is heard is the sea, the boat
## working at her anchor and, close to the reef head, gulls.

## Where a school hangs: [x, z, metres across, depth, how many].
var clouds: Array = []
var skin := 'jeongaengi'
var tint := Vector3(.30, .27, .22)
var long := .23
## The sea's own colour and how fast it takes a fish back (Shoal.gdshader).
var sea := Vector3(.0035, .017, .026)
## The skins, one for each of `clouds` in turn, and their lengths.
var skins := ['jeongaengi', 'godeungeo']
var longs := [.23, .30]
var _waters: Array[ShaderMaterial] = []
var _share := -1.0


func _find_edge() -> void: pass
func _bearing(p: Vector3) -> float: return p.x
func _inward(_p: Vector3) -> Vector3: return Vector3(0, 0, -1)
func _from_water(_p: Vector3) -> float: return 1.0e3 # No reeds to rustle here.
func _bank(a: float, off: float) -> Vector3: return Vector3(a, 0, off)


## The creak comes from the bow, where the anchor line pulls.
func _from(_kind: String) -> Vector3: return Vector3(0, 1.6, -7.4)


static func heard(_period_id: String, weather_id: String) -> PackedStringArray:
	return PackedStringArray(['빗소리', '너울', '삐걱이는 배'] if weather_id == 'rain' else ['너울', '삐걱이는 배', '갈매기'])


## Only the boat's own voices out here: no lake beds, insects or frogs.
func _set_sounds() -> void:
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 9.0
		v.attenuation_filter_cutoff_hz = 5200
		v.attenuation_filter_db = -16
		add_child(v)
		_voices.append(v)
	_next['dock_creak'] = rng.randf_range(2.0, 14.0)


func _sing(dt: float) -> void:
	if not world.audible: return
	_next['dock_creak'] = minf(float(_next.get('dock_creak', 20.0)), 42.0) - dt
	if _next['dock_creak'] > 0.0: return
	_next['dock_creak'] = rng.randf_range(9.0, 31.0)
	say('dock_creak', _from('pier'), -20.0)


## The catch's own model, body and fins, for a school seen from the side.
func _school(level_far: bool) -> ArrayMesh:
	var scene: Node = load('res://catch/models/' + skin + '.glb').instantiate()
	var mesh := ArrayMesh.new()
	for part in ['Body', 'Fins']:
		var node: MeshInstance3D = scene.find_child(part, true, false)
		if node == null: continue
		var from: Mesh = node.mesh
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, from.surface_get_arrays(0))
		importer.generate_lods(60.0, 60.0, [])
		var arrays := from.surface_get_arrays(0)
		var steps := importer.get_surface_lod_count(0)
		if steps > 0: arrays[Mesh.ARRAY_INDEX] = importer.get_surface_lod_indices(0, clampi(steps - (1 if level_far else 3), 0, steps - 1))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var m := ShaderMaterial.new()
		m.shader = load('res://maps/photoreal/Shoal.gdshader')
		m.set_shader_parameter('skin', load('res://catch/models/' + skin + ('_fins.webp' if part == 'Fins' else '_body.webp')))
		m.set_shader_parameter('fins', 1.0 if part == 'Fins' else 0.0)
		m.set_shader_parameter('tint', tint)
		m.set_shader_parameter('wag', .07)
		m.set_shader_parameter('cruise', .12)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	scene.free()
	return mesh


func _set_shoals() -> void:
	tint = Vector3.ONE
	var shapes := []
	for k in skins.size():
		skin = skins[k]
		shapes.append([_school(false), _school(true)] if decorative_shoals else [])
	for i in clouds.size():
		var c: Array = clouds[i]
		var path := PackedVector3Array()
		if decorative_shoals:
			for k in 48:
				var u := k * TAU / 48.0
				path.append(Vector3(c[0] + c[2] * cos(u), -c[3] - .35 * sin(u * 2.0), c[1] + c[2] * .62 * sin(u)))
		else: path.resize(48)
		_shoal(shapes[i % shapes.size()], path, c[4], longs[i % longs.size()], 1.3 + c[4] * .010, .55)
	if not decorative_shoals:
		# The depth/size scatter also advances the same local visual RNG on ON.
		for c: Array in clouds:
			for i in int(c[4]):
				rng.randf_range(.74, 1.16)
				rng.randf()
	for s in _shoals:
		# Not one flat sheet of the same fish: some deep under the others and
		# half lost, a few up near the light, young ones among the grown.
		for i: int in s.nodes[0].multimesh.instance_count:
			var place: Transform3D = s.nodes[0].multimesh.get_instance_transform(i)
			place = Transform3D(place.basis * rng.randf_range(.74, 1.16), place.origin + Vector3.UP * (-.05 - 1.4 * pow(rng.randf(), 1.4)))
			for node in s.nodes: node.multimesh.set_instance_transform(i, place)
		for node in s.nodes:
			for surface in node.multimesh.mesh.get_surface_count():
				var m: ShaderMaterial = node.multimesh.mesh.surface_get_material(surface)
				_waters.append(m)
				m.set_shader_parameter('haze', .50)
				m.set_shader_parameter('cruise', .16)
				m.set_shader_parameter('sheen', 0.0)
		s.nodes[0].visibility_range_end = 9.0
		s.nodes[-1].visibility_range_begin = 9.0
		s.nodes[-1].visibility_range_end = 30.0
	daylight(1.0)


func _set_skaters() -> void: pass
func _skate(_dt: float) -> void: pass
func _set_darters() -> void: pass
func _dart(_dt: float) -> void: pass
func _set_leaves() -> void: pass
func _set_deep() -> void: pass


func _process(dt: float) -> void:
	dt = minf(dt, .1)
	_clock += dt
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var eye := cam.global_position
		if _seen == Vector3.ZERO or eye.distance_to(_seen) > 6.0: _seen = eye
		_speed = lerpf(_speed, Vector2(eye.x - _seen.x, eye.z - _seen.z).length() / maxf(dt, .001), minf(1.0, dt * 6.0))
		_seen = eye
		_still = _still + dt if _speed < .25 else 0.0
	_sing(dt)
	if _shoals.is_empty(): return
	_swim(dt)


## The sea and its light by the hour, 1 at noon. Seen from above it is their
## backs one sees, no paler than the water; a flank that turns over shows.
func daylight(share: float) -> void:
	if is_equal_approx(share, _share): return
	_share = share
	for m: ShaderMaterial in _waters:
		m.set_shader_parameter('water', sea * share)
		m.set_shader_parameter('soft', Vector3(3.6, 1.3, 1.25) * share)
