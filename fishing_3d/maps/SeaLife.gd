extends "res://maps/LakeLife.gd"
## What lives off a rocky shore: damselfish hanging in a cloud over the drop
## before the rocks, scattering when a float lands, and rings where fish break
## the surface. The place says where the clouds hang (clouds) and how its water
## lies (height, shore).

const Minnow := 'fry'
## Where a school hangs: [x, z, metres across, depth, how many].
var clouds: Array = []
var skin := 'jaridom'
var tint := Vector3(.30, .27, .22)
var long := .11


func _init() -> void:
	calls = []
	beds = ['reservoir_rain']


static func heard(_period_id: String, weather_id: String) -> PackedStringArray:
	return PackedStringArray(['빗소리', '파도', '갈매기'] if weather_id == 'rain' else ['파도', '갈매기'])


func _find_edge() -> void: pass
func _bearing(p: Vector3) -> float: return p.x
func _inward(_p: Vector3) -> Vector3: return Vector3(0, 0, -1)
func _from_water(_p: Vector3) -> float: return 1.0e3 # No reeds to rustle here.
func _bank(a: float, off: float) -> Vector3: return Vector3(a, 0, off)


## The catch's own model, body and fins, for a school seen from the rocks.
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
	var meshes := [_school(false), _school(true)] if decorative_shoals else []
	for c: Array in clouds:
		var path := PackedVector3Array()
		if decorative_shoals:
			for i in 40:
				var u := i * TAU / 40.0
				path.append(_swum(Vector3(c[0] + c[2] * cos(u), 0, c[1] + c[2] * .6 * sin(u)), c[3]))
		else: path.resize(40)
		_shoal(meshes, _clear_way(path, c[3]) if decorative_shoals else path, c[4], long, .75, .10)


func _set_skaters() -> void: pass
func _skate(_dt: float) -> void: pass
func _set_darters() -> void: pass
func _dart(_dt: float) -> void: pass
func _set_leaves() -> void: pass
func _set_deep() -> void: pass
