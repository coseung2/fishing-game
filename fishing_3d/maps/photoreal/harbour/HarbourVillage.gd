extends RefCounted
## Solbaram: static hill-village kit. Use this ONLY for _village_scan rows 1..4.
## The quay's storefronts, cooperative, auction hall, lot RNG and gardens stay
## in EstuaryBreakwater.gd. This is a placement proposal, not a map replacement:
## see tools/scenery/harbour_village/INTEGRATION.md for the minimal call site.
##
## Batches combine imported, indexed triangle meshes by finish, NOT by house.
## No runtime visibility overlap or per-house draw submission. Row 1 uses the
## near geometry; rows 2..4 use the low geometry. This is static staging, not a
## camera-distance LOD system. Check actual play camera and Windows Forward+.

const Harbour := preload("res://maps/photoreal/Harbour.gd")
const GlassShader := preload("res://maps/photoreal/harbour/HarbourBuildingGlass.gdshader")
const ROOT := "res://assets/photoreal/harbour_village/"
const FINISH_SHADER := "res://maps/photoreal/harbour/HarbourVillageFinish.gdshader"
const HOUSE_IDS := ["tile_courtyard", "tin_lean_to", "stair_slab", "corner_balcony", "tank_roof"]
const MODULE_IDS := ["stone_retaining", "cast_retaining", "alley_steps"]
const HOUSE_SIZE := {
	"tile_courtyard": Vector2(8.4, 6.6),
	"tin_lean_to": Vector2(7.0, 6.2),
	"stair_slab": Vector2(8.8, 6.8),
	"corner_balcony": Vector2(9.3, 7.1),
	"tank_roof": Vector2(9.8, 7.4),
}
const WALL_COLORS := ["ece4d0", "b9cdc2", "d9b98a", "a9bccb", "a39f95"]
const RETAIN_WIDTH := 4.0
const RETAIN_HEIGHT := 1.35
const RETAIN_DEPTH := 0.70
const STEP_WIDTH := 1.4
const STEP_LENGTH := 4.08
const STEP_RISE := 1.80


class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	# Preserve indexed geometry and linear vertex colours. The inverse transpose
	# is needed: lot width/depth and retaining height scale independently.
	func append(arrays: Array, pose: Transform3D) -> void:
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ts: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var cs := PackedColorArray()
		if arrays[Mesh.ARRAY_COLOR] != null:
			cs = arrays[Mesh.ARRAY_COLOR]
		var ix := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			ix = arrays[Mesh.ARRAY_INDEX]
		var first := vertices.size()
		var count := vs.size()
		var normal_matrix := pose.basis.inverse().transposed()
		vertices.resize(first + count)
		normals.resize(first + count)
		uvs.resize(first + count)
		colors.resize(first + count)
		for i in count:
			vertices[first + i] = pose * vs[i]
			normals[first + i] = (normal_matrix * ns[i]).normalized()
			uvs[first + i] = ts[i]
			colors[first + i] = cs[i] if cs.size() == count else Color.WHITE
		var offset := indices.size()
		if ix.is_empty():
			indices.resize(offset + count)
			for i in count:
				indices[offset + i] = first + i
		else:
			indices.resize(offset + ix.size())
			for i in ix.size():
				indices[offset + i] = first + ix[i]

	func as_mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


var _assets: Dictionary = {}
var _batches: Dictionary = {}
var _material_cache: Dictionary = {}
var _finish_shader: Shader
var _ready := false
var _finished := false
var _house_count := 0
var _module_count := 0
var _near_count := 0
var _far_count := 0


## Validate all files BEFORE changing any placement. A false result lets the
## caller retain the complete baseline layout. No partially imported village.
func prepare() -> bool:
	if _ready:
		return true
	if not ResourceLoader.exists(FINISH_SHADER):
		push_warning("HarbourVillage: finish shader is missing; using baseline village")
		return false
	_finish_shader = load(FINISH_SHADER) as Shader
	if _finish_shader == null:
		return false
	for id: String in HOUSE_IDS + MODULE_IDS:
		for lod: String in ["near", "far"]:
			if not _load_asset(id, lod):
				push_warning("HarbourVillage: missing/invalid %s_%s; using baseline village" % [id, lod])
				_assets.clear()
				return false
	_ready = true
	return true


func _load_asset(id: String, lod: String) -> bool:
	var key := id + "_" + lod
	var path := ROOT + key + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var root := scene.instantiate()
	var slices: Array[Dictionary] = []
	var ok := _collect(root, Transform3D.IDENTITY, slices)
	root.free()
	if not ok or slices.is_empty():
		return false
	var bounds := AABB()
	var first := true
	var tags: Dictionary = {}
	var triangles := 0
	for slice: Dictionary in slices:
		var arrays: Array = slice["arrays"]
		var pose: Transform3D = slice["pose"]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in vs:
			var p: Vector3 = pose * v
			if first:
				bounds = AABB(p, Vector3.ZERO)
				first = false
			else:
				bounds = bounds.expand(p)
		tags[slice["tag"]] = true
		var ix := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			ix = arrays[Mesh.ARRAY_INDEX]
		triangles += floori(float(vs.size() if ix.is_empty() else ix.size()) / 3.0)
	if triangles == 0 or triangles > (15000 if lod == "near" else 2000) or tags.size() > 4:
		return false
	if HOUSE_SIZE.has(id):
		if not tags.has("wall") or not tags.has("roof") or not tags.has("joinery") or not tags.has("glass"):
			return false
		var nominal: Vector2 = HOUSE_SIZE[id]
		if not is_equal_approx(bounds.position.y, 0.0) and absf(bounds.position.y) > .15:
			return false
		if absf(bounds.size.x - nominal.x) > .20 or absf(bounds.size.z - nominal.y) > .20:
			return false
	_assets[key] = {"slices": slices, "height": bounds.end.y, "bounds": bounds, "triangles": triangles}
	return true


func _collect(node: Node, parent_pose: Transform3D, result: Array[Dictionary]) -> bool:
	var pose := parent_pose
	if node is Node3D:
		pose = parent_pose * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			return false
		for surface in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			var material := mesh.surface_get_material(surface)
			var tag := material.resource_name.to_lower() if material != null else ""
			if not tag in ["wall", "roof", "joinery", "glass"]:
				tag = mesh.surface_get_name(surface).to_lower()
			if not tag in ["wall", "roof", "joinery", "glass"]:
				push_warning("HarbourVillage: unrecognised surface finish '%s'" % tag)
				return false
			var arrays := mesh.surface_get_arrays(surface)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if vs.is_empty() or arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_TEX_UV] == null:
				return false
			if arrays[Mesh.ARRAY_NORMAL].size() != vs.size() or arrays[Mesh.ARRAY_TEX_UV].size() != vs.size():
				return false
			var ix := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] != null:
				ix = arrays[Mesh.ARRAY_INDEX]
			if (vs.size() if ix.is_empty() else ix.size()) % 3 != 0:
				return false
			result.append({"tag": tag, "arrays": arrays, "pose": pose})
	for child in node.get_children():
		if not _collect(child, pose, result):
			return false
	return true


func _bucket(key: String) -> Batch:
	if not _batches.has(key):
		_batches[key] = Batch.new()
	return _batches[key] as Batch


func _append(id: String, lod: String, pose: Transform3D, serial: int) -> void:
	var entry: Dictionary = _assets[id + "_" + lod]
	for slice: Dictionary in entry["slices"]:
		var tag: String = slice["tag"]
		var key := ("wall_%d" % posmod(serial, WALL_COLORS.size())) if tag == "wall" else tag
		var child_pose: Transform3D = slice["pose"]
		_bucket(key).append(slice["arrays"], pose * child_pose)


static func _variant(row: int, serial: int, gable: bool, storeys: int) -> String:
	# Do not consume the map's layout RNG. Vary old roof types and flat homes,
	# keeping one-storey houses low farther uphill; 3-storey draws get the
	# stepped rooftop-room type rather than a third full-width box.
	if gable or storeys <= 1:
		return HOUSE_IDS[posmod(serial + row, 2)]
	if storeys >= 3:
		return "tank_roof"
	return HOUSE_IDS[2 + posmod(serial + row * 2, 3)]


static func _lod(row: int) -> String:
	return "near" if row == 1 else "far"


## A flat, cut-and-retained hillside pad. Baseline _village_scan measures
## height at the downhill facade; beyond z=54 the rear is ~0.43 m/m higher.
## Leave the lot rectangle unchanged, but prevent a low house sinking into
## uphill ground. The actual land is untouched; the terrace hides the slope.
func pad_position(world, at: Vector3, w: float, d: float) -> Vector3:
	if not _ready:
		return at
	var y := at.y
	for dx: float in [-w * .46, 0.0, w * .46]:
		for dz: float in [-d * .48, 0.0, d * .48]:
			y = maxf(y, float(world.height(at.x + dx, at.z + dz)) - .035)
	return Vector3(at.x, y, at.z)


## Return the selected asset's roof height, for a collision box proposal.
func house_height(row: int, serial: int, gable: bool, storeys: int) -> float:
	if not _ready or row <= 0:
		return storeys * 3.0 + 1.0
	return float(_assets[_variant(row, serial, gable, storeys) + "_" + _lod(row)]["height"])


func add_house(pose: Transform3D, size: Vector2, row: int, serial: int, gable: bool, storeys: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var id := _variant(row, serial, gable, storeys)
	var lod := _lod(row)
	var nominal: Vector2 = HOUSE_SIZE[id]
	var basis := pose.basis * Basis.from_scale(Vector3(size.x / nominal.x, 1.0, size.y / nominal.y))
	_append(id, lod, Transform3D(basis, pose.origin), serial)
	_house_count += 1
	if lod == "near":
		_near_count += 1
	else:
		_far_count += 1
	return true


func _retaining(id: String, lod: String, center: Vector3, yaw: float, span: float, tall: float, serial: int) -> void:
	if tall < .12 or span < .15:
		return
	# A tall hillside wall is courses, not giant vertically stretched rocks.
	# Courses overlap very slightly to avoid a light gap where modules meet.
	var columns := maxi(1, roundi(span / RETAIN_WIDTH))
	var levels := maxi(1, ceili(tall / 1.7))
	var width := span / columns
	var rise := tall / levels
	var rotation := Basis(Vector3.UP, yaw)
	for j in columns:
		for k in levels:
			var dx := -span * .5 + width * (j + .5)
			var p := center + rotation * Vector3(dx, 0.0, 0.0) + Vector3.UP * (rise * k)
			var scale := Vector3(width / RETAIN_WIDTH, (rise + (.014 if k < levels - 1 else 0.0)) / RETAIN_HEIGHT, 1.0)
			_append(id, lod, Transform3D(rotation * Basis.from_scale(scale), p), serial)
			_module_count += 1


func _yard_top(at: Vector3, w: float, front: float, rear: float) -> void:
	# One continuous textured apron above the natural slope. House base is
	# 2cm above it. This is a real top surface, no placeholder boxes.
	var x0 := at.x - w * .5 - .43
	var x1 := at.x + w * .5 + .43
	var y := at.y - .02
	var vs := PackedVector3Array([Vector3(x0,y,front),Vector3(x1,y,front),Vector3(x1,y,rear),Vector3(x0,y,rear)])
	var ns := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var uv := PackedVector2Array()
	for v in vs:
		uv.append(Vector2(v.x, v.z))
	var c := Color(.30, .285, .255, 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([c,c,c,c])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	_bucket("roof").append(arrays, Transform3D.IDENTITY)


## Retain each raised pad on downhill and side edges. Old _yard collision
## remains a coarse block; do not turn decorative drains/planters into colliders.
func add_yard(world, at: Vector3, w: float, d: float, row: int, serial: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var front := at.z - d * .5 - 1.9
	var rear := at.z + d * .5 + .45
	var lod := _lod(row)
	var id: String = MODULE_IDS[posmod(serial + row, 2)]
	var span := w + .88
	var low := minf(float(world.height(at.x - w * .5, front)), float(world.height(at.x + w * .5, front))) - .12
	var high := maxf(.15, at.y - low)
	_retaining(id, lod, Vector3(at.x, low, front + RETAIN_DEPTH * .5), PI, span, high, serial)
	_yard_top(at, w, front + RETAIN_DEPTH * .5, rear)
	world.solid(Vector3(at.x, low + high * .5, front + 1.05), Vector3(w + .9, high, 2.1))
	# Return walls recede into the hill in short retaining sections, so the
	# sides taper with actual terrain rather than enclosing every pad in cubes.
	var run := rear - front - RETAIN_DEPTH
	var segments := maxi(1, roundi(run / 3.8))
	var length := run / segments
	for side: float in [-1.0, 1.0]:
		var x := at.x + side * (w * .5 + .43 - RETAIN_DEPTH * .5)
		for j in segments:
			var z0 := front + RETAIN_DEPTH + length * j
			var z1 := z0 + length
			var b := minf(float(world.height(x,z0)), float(world.height(x,z1))) - .09
			_retaining(id, lod, Vector3(x,b,(z0+z1)*.5), side*PI*.5, length, at.y-b, serial)
	return true


## Two 12-tread flights replace the original 22 decorative steps; sample
## terrain rise at the start/end of each so rails and treads sit on the hill.
## Module front points +Z locally, so PI rotation runs uphill toward +world Z.
## Baseline steps are decorative; no new physics collision is added here.
func add_steps(world, x: float, z: float, wide: float, row: int, serial: int) -> bool:
	if not _ready or _finished or row <= 0:
		return false
	var total := 22.0 * .43
	var lod := _lod(row)
	var flight := total * .5
	# A shallow slope still gets usable-sized risers; if terrain turns level,
	# leave the original lane so it does not become an unnatural staircase.
	var middle := float(world.height(x, z + flight))
	var bottom := float(world.height(x,z))
	var top := float(world.height(x,z + total))
	if minf(middle-bottom,top-middle) < .36:
		return false
	for i in 2:
		var z0 := z + flight * i
		var y0 := bottom if i == 0 else middle
		var y1 := middle if i == 0 else top
		var scale := Vector3(wide / STEP_WIDTH, (y1-y0) / STEP_RISE, flight / STEP_LENGTH)
		var center := Vector3(x, y0 - .035, z0 + flight * .5)
		_append("alley_steps", lod, Transform3D(Basis(Vector3.UP,PI) * Basis.from_scale(scale), center), serial)
		_module_count += 1
	return true


func _material(key: String) -> Material:
	if _material_cache.has(key):
		return _material_cache[key]
	var material: Material
	if key.begins_with("wall_"):
		var palette := int(key.trim_prefix("wall_"))
		material = Harbour.plaster(Color(WALL_COLORS[palette]).darkened(.20))
	elif key == "glass":
		var glass := ShaderMaterial.new()
		glass.shader = GlassShader
		material = glass
	else:
		var finish := ShaderMaterial.new()
		finish.shader = _finish_shader
		finish.set_shader_parameter("metal_mix", .28 if key == "joinery" else .15)
		material = finish
	_material_cache[key] = material
	return material


## Seal the batch once AFTER the nested row/lot loops. At most five wall
## palettes plus roof, joinery and glass: up to eight visible mesh surfaces
## before renderer passes. Row 0's _house_put batches remain as in baseline.
func finish(world: Node3D) -> Dictionary:
	if not _ready or _finished:
		return {}
	_finished = true
	var triangles := 0
	var calls := 0
	var keys := _batches.keys()
	keys.sort()
	for key: String in keys:
		var b := _batches[key] as Batch
		if b.indices.is_empty():
			continue
		var instance := MeshInstance3D.new()
		instance.name = "HarbourVillageBatch_" + key
		instance.mesh = b.as_mesh()
		instance.material_override = _material(key)
		instance.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		instance.visibility_range_end = 260.0
		world.add_child(instance)
		triangles += floori(float(b.indices.size()) / 3.0)
		calls += 1
	var stats := {
		"houses": _house_count, "near": _near_count, "far": _far_count,
		"modules": _module_count, "surfaces": calls, "triangles": triangles,
	}
	world.set_meta("harbour_village_batch_stats", stats)
	return stats
