extends RefCounted
## Photoreal tier: the nature kit, real trees, ground cover, deadwood and
## rocks baked to GLB by tools/scenery/nature (assets/photoreal/nature, which
## the web exports leave out, as they leave out this file).
##   var pine := NatureKit.piece('pine', 14.0)   # a 14 m pine, base at y 0
## kit.json lists every piece with its size; tools/scenery/nature_preview.gd
## draws them all on one sheet.
##   - trees and cover keep the materials they were baked with (bark and leaf
##     scans, leaves alpha-cut and lit through from behind);
##   - rocks wear NatureRock.gdshader: their baked colour and moss under
##     Outcrop's generated granite texture, darkened and glossy where they
##     stand in water (wet()).

const DIR := 'res://assets/photoreal/nature/'
const ROCK_SHADER := 'res://maps/photoreal/NatureRock.gdshader'
## Light that comes through a leaf held against the sun: warm green, a fifth
## of the light behind it.
const LEAF_BACKLIGHT := Color(0.2, 0.24, 0.1)

static var _kit := {}
static var _rock_material: ShaderMaterial
static var _dressed := {}


## kit.json: {pieces: {id: {kind, triangles, min, max, ...}}, rock: {...}}.
static func kit() -> Dictionary:
	if _kit.is_empty() and FileAccess.file_exists(DIR + 'kit.json'):
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + 'kit.json'))
		if data is Dictionary:
			_kit = data
	return _kit


static func ids() -> Array:
	return kit().get('pieces', {}).keys()


static func has(id: String) -> bool:
	return kit().get('pieces', {}).has(id) and ResourceLoader.exists(DIR + id + '.glb')


## The piece's baked height in metres (0 when unknown).
static func height_of(id: String) -> float:
	var p: Dictionary = kit().get('pieces', {}).get(id, {})
	if p.is_empty():
		return 0.0
	return float(p.max[1]) - float(p.min[1])


## One piece, its base at the origin. height > 0 scales it to that height.
## Null when the piece is missing (the web, or a checkout without the kit).
static func piece(id: String, height := 0.0) -> Node3D:
	if not has(id):
		return null
	var scene := load(DIR + id + '.glb') as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	var rock: bool = kit().pieces[id].kind == 'rock'
	for mesh: MeshInstance3D in node.find_children('*', 'MeshInstance3D', true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if rock:
			mesh.material_override = rock_material()
		else:
			_dress(mesh.mesh)
	var baked := height_of(id)
	if height > 0.0 and baked > 0.0:
		node.scale = Vector3.ONE * height / baked
	return node


## Wet the rocks in a piece where they stand below water_y (world space),
## with the splash line reaching reach metres above it.
static func wet(node: Node3D, water_y: float, reach := 0.25) -> void:
	for mesh: MeshInstance3D in node.find_children('*', 'MeshInstance3D', true, false):
		if mesh.material_override == _rock_material and _rock_material != null:
			mesh.set_instance_shader_parameter('water_level', water_y)
			mesh.set_instance_shader_parameter('wet_reach', reach)


static func rock_material() -> ShaderMaterial:
	if _rock_material == null:
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = load(ROCK_SHADER)
		var r: Dictionary = kit().get('rock', {})
		_rock_material.set_shader_parameter('detail', load(DIR + str(r.get('detail', 'rock_detail.webp'))))
		_rock_material.set_shader_parameter('relief', load(DIR + str(r.get('normal', 'rock_normal.webp'))))
		_rock_material.set_shader_parameter('repeat', 1.0 / maxf(float(r.get('metres_per_repeat', 2.0)), 0.1))
	return _rock_material


## The baked materials, once per mesh: vertex colours tint the scans (as the
## glTF says they should), leaves are lit through from behind.
static func _dress(mesh: Mesh) -> void:
	if mesh == null or _dressed.has(mesh):
		return
	_dressed[mesh] = true
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null:
			continue
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR:
			m.vertex_color_use_as_albedo = true
		if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			m.backlight_enabled = true
			m.backlight = LEAF_BACKLIGHT
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
