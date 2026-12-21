extends RefCounted
## Photoreal tier: the nature kit, real trees, ground cover, deadwood and
## rocks baked to GLB by tools/scenery/nature (assets/photoreal/nature, which
## the web exports leave out, as they leave out this file).
##   var pine := NatureKit.piece('pine', 14.0)   # 14 m from root tips to crown
## The origin is where the trunk meets the ground; a tree's roots and a
## rock's foot reach a little below y 0 (kit.json min), so set them on the
## ground and they bed in.
## kit.json lists every piece with its size; tools/scenery/nature_preview.gd
## draws them all on one sheet.
##   - trees and cover wear NatureFoliage.gdshader, built from the materials
##     they were baked with (bark and leaf scans, leaves alpha-cut and lit
##     through from behind), and bend in the place's wind: pass
##     foliage_materials() to MapBase.windy();
##   - rocks wear NatureRock.gdshader: their baked colour and moss under
##     Outcrop's generated granite texture, darkened and glossy where they
##     stand in water (wet()).

const DIR := 'res://assets/photoreal/nature/'
const ROCK_SHADER := 'res://maps/photoreal/NatureRock.gdshader'
const FOLIAGE_SHADER := 'res://maps/photoreal/NatureFoliage.gdshader'
## Light that comes through a leaf held against the sun: warm green, a fifth
## of the light behind it.
const LEAF_BACKLIGHT := Color(0.2, 0.24, 0.1)

static var _kit := {}
static var _rock_material: ShaderMaterial
static var _dressed := {}
static var _foliage: Array[ShaderMaterial] = []
## How each kind bends: stiffness (a reed is 1; deadwood never moves) and
## how far its leaves flutter on their own at full gust, in metres.
const SWAY := {'tree': [5.0, 0.05], 'cover': [1.2, 0.02], 'debris': [1000.0, 0.0]}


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
	if _wetland() != null and _wetland().has(id):
		return true
	return kit().get('pieces', {}).has(id) and ResourceLoader.exists(DIR + id + '.glb')


## Reeds and sedge modelled in code as real leaves and stems (Wetland.gd),
## which stand in for the baked blade-card pieces of the same ids.
static func _wetland():
	return load('res://maps/photoreal/Wetland.gd')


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
	if _wetland() != null and _wetland().has(id):
		var plant: Node3D = _wetland().piece(id)
		var tall: float = (plant as MeshInstance3D).mesh.get_aabb().end.y
		if height > 0.0 and tall > 0.0:
			plant.scale = Vector3.ONE * height / tall
		return plant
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
			_dress(mesh.mesh, id)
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


## The piece's mesh with its materials dressed, for a MultiMesh of many
## copies, and where it sits in the piece (its node's transform). Null when
## the piece is missing.
static func mesh(id: String) -> Array:
	if _wetland() != null and _wetland().has(id):
		return _wetland().mesh(id)
	var node := piece(id)
	if node == null:
		return []
	var found := node.find_children('*', 'MeshInstance3D', true, false)
	var out := []
	if not found.is_empty():
		var first: MeshInstance3D = found[0]
		out = [first.mesh, _to_piece(node, first)]
	node.free()
	return out


## The middle-distance level of a cover piece: the same plant in 3D with
## fewer, wider leaves, laid over the same poses beyond the near range.
## Empty when the piece has none (the baked GLBs).
static func mesh_mid(id: String) -> Array:
	if _wetland() != null and _wetland().has(id):
		return _wetland().mesh(id, 1)
	return []


static func _to_piece(top: Node3D, child: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = child
	while n != null and n != top:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Every material made for trees and cover so far, for MapBase.windy().
static func foliage_materials() -> Array[ShaderMaterial]:
	return _foliage


## The baked materials, once per mesh, as NatureFoliage.gdshader: vertex
## colours tint the scans (as the glTF says they should), leaves are cut out
## and lit through from behind, and the piece bends as its kind does.
static func _dress(mesh: Mesh, id: String) -> void:
	if mesh == null or _dressed.has(mesh):
		return
	_dressed[mesh] = true
	var sway: Array = SWAY.get(kit().pieces[id].kind, SWAY.cover)
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null:
			continue
		var leaf := m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		var f := ShaderMaterial.new()
		f.shader = load(FOLIAGE_SHADER)
		if m.albedo_texture != null:
			f.set_shader_parameter('colour', m.albedo_texture)
		if m.normal_enabled and m.normal_texture != null:
			f.set_shader_parameter('relief', m.normal_texture)
			f.set_shader_parameter('relief_strength', m.normal_scale)
		f.set_shader_parameter('roughness', m.roughness)
		f.set_shader_parameter('cutoff', m.alpha_scissor_threshold if leaf else 0.0)
		f.set_shader_parameter('backlight', LEAF_BACKLIGHT if leaf else Color.BLACK)
		f.set_shader_parameter('piece_height', maxf(height_of(id), 0.1))
		f.set_shader_parameter('stiffness', sway[0])
		f.set_shader_parameter('flutter', sway[1] if leaf else 0.0)
		mesh.surface_set_material(s, f)
		_foliage.append(f)
