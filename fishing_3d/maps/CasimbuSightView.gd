extends Node3D
## The drawn side of Casimbu's sight casting: the piranha shoal around the
## pure state's centre and heading, and the single fish (peacock bass,
## tambaqui, aimara) with the catch's existing models and the water shader.
## The state itself (SightFish.gd) knows nothing of nodes or shaders; this
## reads its fish each frame. Headless and plain tiers take the old simple
## fish mesh instead of the scans, so tests and the web tier keep working.

const MapBase = preload("res://maps/MapBase.gd")
const SightFish = preload("res://scripts/fishing/SightFish.gd")
const SHADER := "res://maps/photoreal/Shoal.gdshader"
const UNSEEN_LAYER := 2
## Visible sizes are the catch's nominal lengths: the model is about 1 m at
## scale 1, the old simple mesh about 0.13 m.
const NOMINAL_M := {"peacock_bass": .45, "tambaqui": .60, "aimara": .60}
const PLAIN_M := .13
## The single fish are 5-20 m off: half the scan's triangles (LOD 1 of the
## generated chain) keep their silhouette and fins without the full 11k.
const MODEL_LOD := 1
const TINT := {
	"peacock_bass": Vector3(1.0, 1.0, .93),
	"tambaqui": Vector3(.95, .96, .9),
	"aimara": Vector3(.86, .83, .8),
}
const WATER := Vector3(.015, .07, .075)
const HAZE := .55
const SHEEN := .8
const SHADER_CRUISE := {"peacock_bass": .5, "tambaqui": .3, "aimara": .2}
## A frightened single darts visibly this long, then is gone for the rest of
## its recovery (a caught one goes at once).
const ESCAPE_SHOW := .65
## The shoal spreads to this many times its offsets when startled.
const SHOAL_SPREAD := 1.8
const PLAIN_COLOR := {
	"peacock_bass": Color("6f8b5a"),
	"tambaqui": Color("4d5552"),
	"aimara": Color("3e342d"),
}

var _map: Node
var _shoal_fish: Dictionary = {}
var _shoal_node: MultiMeshInstance3D
var _shoal_parts: Array = []
var _shoal_mesh: ArrayMesh
var _singles: Array = []
var _dice := RandomNumberGenerator.new()
var _models: Dictionary = {}
var _plain_mesh_cache: ArrayMesh
var _plain_mats: Dictionary = {}


func setup(map: Node, state: RefCounted) -> void:
	_map = map
	_dice.seed = 83917
	_build_shoal(state)
	_build_singles(state)


func _make_shoal_mesh() -> ArrayMesh:
	if _shoal_mesh != null:
		return _shoal_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := [Vector3(0, 0, -.06), Vector3(.012, 0, 0), Vector3(0, .016, 0),
		Vector3(-.012, 0, 0), Vector3(0, -.014, 0), Vector3(0, 0, .04)]
	for tri in [[0, 1, 2], [0, 2, 3], [0, 4, 1], [0, 3, 4], [5, 2, 1], [5, 3, 2], [5, 1, 4], [5, 4, 3]]:
		for i in tri:
			st.add_vertex(body[i])
	for v in [Vector3(0, 0, .035), Vector3(0, .018, .07), Vector3(0, -.018, .07)]:
		st.add_vertex(v)
	for v in [Vector3(0, 0, .035), Vector3(0, -.018, .07), Vector3(0, .018, .07)]:
		st.add_vertex(v)
	st.generate_normals()
	_shoal_mesh = st.commit()
	return _shoal_mesh


func _build_shoal(state: RefCounted) -> void:
	_shoal_fish = state.of("red_piranha") if state != null else {}
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _make_shoal_mesh()
	mm.instance_count = 36
	MapBase.unseen(mm)
	_shoal_node = MultiMeshInstance3D.new()
	_shoal_node.multimesh = mm
	var m := StandardMaterial3D.new()
	var scanned := bool(_map.get("scanned"))
	m.albedo_color = Color("b9c4bc") if not scanned else Color("4f5a45")
	m.metallic = .5 if not scanned else .15
	m.roughness = .35 if not scanned else .5
	m.emission_enabled = not scanned
	m.emission = Color("2a3a36")
	_shoal_node.material_override = m
	_shoal_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shoal_node.custom_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 12, 60))
	_shoal_node.layers = UNSEEN_LAYER
	add_child(_shoal_node)
	# The same numbers and the same map random stream the old shoe took,
	# so the butterflies after it start where they did.
	var rng: RandomNumberGenerator = _map.motion_rng
	for i in mm.instance_count:
		_shoal_parts.append({
			"off": Vector3(rng.randf_range(-.6, .6), rng.randf_range(-.1, .1), rng.randf_range(-.6, .6)),
			"seed": rng.randf() * 500.0, "size": rng.randf_range(.8, 1.3), "last": Vector3.ZERO,
		})


func _plain_fish_mesh() -> ArrayMesh:
	if _plain_mesh_cache != null:
		return _plain_mesh_cache
	_plain_mesh_cache = _make_shoal_mesh()
	return _plain_mesh_cache


func _plain_material(species: String) -> StandardMaterial3D:
	if _plain_mats.has(species):
		return _plain_mats[species]
	var m := StandardMaterial3D.new()
	m.albedo_color = PLAIN_COLOR.get(species, Color("6f7d76"))
	m.metallic = .15
	m.roughness = .55
	_plain_mats[species] = m
	return m


func _model_mesh(species: String) -> ArrayMesh:
	if _models.has(species):
		return _models[species]
	var mesh := ArrayMesh.new()
	# Kept with the place: reading the model's arrays waits for the renderer.
	var parts: Array = _map.keep("sight_fish_" + species, _model_arrays.bind(species)) if _map.has_method("keep") else _model_arrays(species)
	for row: Array in parts:
		var part: String = row[0]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, row[1])
		var look := ShaderMaterial.new()
		look.shader = load(SHADER)
		look.set_shader_parameter(&"skin", load("res://catch/models/%s%s" % [species, "_fins.webp" if part == "Fins" else "_body.webp"]))
		look.set_shader_parameter(&"fins", 1.0 if part == "Fins" else 0.0)
		look.set_shader_parameter(&"tint", TINT.get(species, Vector3.ONE))
		look.set_shader_parameter(&"water", WATER)
		look.set_shader_parameter(&"haze", HAZE)
		look.set_shader_parameter(&"sheen", SHEEN)
		look.set_shader_parameter(&"wag", .07)
		look.set_shader_parameter(&"cruise", float(SHADER_CRUISE.get(species, .3)))
		mesh.surface_set_material(mesh.get_surface_count() - 1, look)
	_models[species] = mesh
	return mesh


## [[part, surface arrays], ...] of a species' model at its drawn level.
func _model_arrays(species: String) -> Array:
	var scene: Node = load("res://catch/models/%s.glb" % species).instantiate()
	var out := []
	for part in ["Body", "Fins"]:
		var from: MeshInstance3D = scene.find_child(part, true, false)
		if from == null:
			continue
		var source: Mesh = from.mesh
		var arrays := source.surface_get_arrays(0)
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(60.0, 60.0, [])
		var steps := importer.get_surface_lod_count(0)
		if steps > 0:
			var lod := clampi(MODEL_LOD, 0, steps - 1)
			arrays[Mesh.ARRAY_INDEX] = importer.get_surface_lod_indices(0, lod)
		out.append([part, arrays])
	scene.free()
	return out


func _build_singles(state: RefCounted) -> void:
	if state == null:
		return
	var scanned := bool(_map.get("scanned"))
	for f: Dictionary in state.fish:
		var species := str(f.species)
		if species == "red_piranha":
			continue
		var entry := {
			"fish": f, "species": species, "scanned": scanned,
			"size": float(NOMINAL_M.get(species, .5)),
		}
		if scanned:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = _model_mesh(species)
			mm.instance_count = 1
			MapBase.unseen(mm)
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var phase := _dice.randf()
			var pace := _dice.randf_range(.75, 1.15)
			var stray := _dice.randf_range(.025, .06) if species != "aimara" else _dice.randf_range(.008, .018)
			mm.set_instance_custom_data(0, Color(phase, pace, stray, .9))
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.layers = UNSEEN_LAYER
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3, 3, 3))
			add_child(node)
			entry["node"] = node
			entry["mm"] = mm
			entry["beat0"] = _dice.randf() * TAU
		else:
			var node := MeshInstance3D.new()
			node.mesh = _plain_fish_mesh()
			node.material_override = _plain_material(species)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			entry["node"] = node
		_singles.append(entry)


func sync(state: RefCounted, clock: float) -> void:
	if state == null:
		return
	_sync_shoal(clock)
	for entry: Dictionary in _singles:
		_sync_single(entry, clock)


func _shoal_spread(f: Dictionary) -> float:
	if f.is_empty():
		return 1.0
	match int(f.state):
		SightFish.ALARM:
			var used := float(f.recover) - float(f.timer)
			return 1.0 + SHOAL_SPREAD * smoothstep(0.0, .4, used)
		SightFish.RETURN:
			var left := float(f.timer) / maxf(float(f.return_total), .01)
			return 1.0 + SHOAL_SPREAD * smoothstep(0.0, .5, left)
	return 1.0


func _sync_shoal(clock: float) -> void:
	if _shoal_node == null or _shoal_fish.is_empty():
		return
	var f := _shoal_fish
	var mm: MultiMesh = _shoal_node.multimesh
	var center: Vector3 = f.pos
	var hf := Vector3(f.heading.x, 0, f.heading.z)
	if hf.length_squared() < 1e-6:
		hf = Vector3(0, 0, -1)
	hf = hf.normalized()
	var base_yaw := atan2(-hf.x, -hf.z)
	var basis := Basis(Vector3.UP, base_yaw)
	var spread := _shoal_spread(f)
	var track: FastNoiseLite = _map._track
	var t := clock
	for i in _shoal_parts.size():
		var part: Dictionary = _shoal_parts[i]
		var sd := float(part.seed)
		var off: Vector3 = (part.off as Vector3).rotated(Vector3.UP, t * .3)
		off += Vector3(track.get_noise_2d(t * 6, sd), track.get_noise_2d(t * 5, sd + 40) * .08, track.get_noise_2d(t * 6, sd + 80)) * .35
		var world := center + basis * (off * spread)
		var last: Vector3 = part.last
		part.last = world
		var heading := base_yaw
		var v := world - last
		if v.length_squared() > 1e-8 and last != Vector3.ZERO:
			heading = atan2(-v.x, -v.z)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, heading).scaled(Vector3.ONE * float(part.size)), world))
	_shoal_node.custom_aabb = AABB(center - Vector3(6, 2, 6), Vector3(12, 4, 12))


func _sync_single(entry: Dictionary, clock: float) -> void:
	var f: Dictionary = entry.fish
	var node: Node3D = entry.node
	var species := str(entry.species)
	var showing := true
	var fear := .12
	var rate := 1.0
	match int(f.state):
		SightFish.CALM:
			fear = .12
		SightFish.RETURN:
			fear = .85
			rate = 1.7
		SightFish.ALARM:
			var used := float(f.recover) - float(f.timer)
			showing = str(f.cause) != "caught" and used < ESCAPE_SHOW
			fear = 1.0
			rate = 2.2
	node.visible = showing
	if not showing:
		return
	var flat := Vector3(f.heading.x, 0, f.heading.z)
	if flat.length_squared() < 1e-6:
		flat = Vector3.RIGHT
	flat = flat.normalized()
	if bool(entry.scanned):
		var yaw := atan2(-flat.z, flat.x)
		var size := float(entry.size)
		node.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), f.pos)
		node.set_instance_shader_parameter(&"centre", f.pos)
		node.set_instance_shader_parameter(&"beat", fposmod((clock * TAU * 1.8 + float(entry.beat0)) * rate, TAU * 100.0))
		node.set_instance_shader_parameter(&"spread", 1.0)
		node.set_instance_shader_parameter(&"curve", 0.0)
		node.set_instance_shader_parameter(&"fear", fear)
	else:
		var yaw := atan2(-flat.x, -flat.z)
		var size := float(entry.size) / PLAIN_M
		node.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), f.pos)
