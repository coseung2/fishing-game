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
			_dress(mesh.mesh, id)
	var baked := height_of(id)
	if height > 0.0 and baked > 0.0:
		node.scale = Vector3.ONE * height / baked
	# Only the existing, planted kit pine can start the optional forest pilot.
	# Mesh-only uses and discarded placements never enter a map. Defer until
	# waterside_kit has finished seating every piece and registering its wind.
	if id == 'pine' and height > 0.0:
		node.ready.connect(_try_near_forest.bind(node), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return node


static func _try_near_forest(anchor: Node3D) -> void:
	if not is_instance_valid(anchor) or not anchor.is_inside_tree(): return
	if OS.has_feature('web') or RenderingServer.get_current_rendering_method() != 'forward_plus':
		return
	var map := anchor.get_parent() as Node3D
	if map == null or map.get_script() == null or map.get_script().resource_path != 'res://Reservoir.gd':
		return
	if map.has_meta(&'near_forest_attempted'): return
	var look: Dictionary = map.get('look')
	var trees: Dictionary = look.get('trees', {})
	var model_order: Array = trees.get('models', [])
	if trees.get('set') != 'impostor' or model_order.is_empty() or model_order[0] != 'pine_sapling_medium':
		return
	var pilot: Dictionary = trees.get('near_pines', {})
	if pilot.is_empty() or pilot.get('center', []).size() != 2: return
	map.set_meta(&'near_forest_attempted', true)
	var center := Vector2(float(pilot.center[0]), float(pilot.center[1]))
	var pilot_lod := ForestNearLod.new()
	if not pilot_lod.install(map, mesh('pine'), center, float(pilot.get('radius', 0.0))):
		pilot_lod.free()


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


# Nested here so the Web pack cannot pick up an extra project UID.
class ForestNearLod:
	extends Node3D
	## A bounded Sanbit Forward+ pilot. One existing atlas slot (pine) is replaced
	## close up; even its far crown keeps the identical authored transform and material.
	## Only the main viewport's camera drives the choice, so the lake's mirror and
	## the shadow passes see the same representation. No physics, RNG or new assets.
	const ENTER_SQ := 17.0 * 17.0
	const LEAVE_SQ := 22.0 * 22.0
	const REFRESH_SECONDS := 0.16
	const MAX_TREES := 8
	const ATLAS_SLOT_END := 0.25
	const CROWN_SHADER := 'res://CrownLit.gdshader'
	# Existing #190 Scots pine. The root and the same main-stem ring at y=12 m
	# were measured from indexed bark sections, not from the foliage envelope.
	const PINE_ROOT := Vector3(-0.002725, 0.0, 0.001169)
	const PINE_UPPER_STEM := Vector3(0.852820, 12.0, 0.320960)
	const PINE_SOURCE_MIN := Vector3(-5.276690, -0.915555, -5.797026)
	const PINE_SOURCE_MAX := Vector3(7.305906, 18.090128, 7.566414)
	# From all bark and foliage vertices after aligning that stem about its root.
	const PINE_ALIGNED_TOP := 18.088177
	const PINE_ALIGNED_WIDTH := 13.662011 # longest XZ support span, not radius from root
	const SHEET_WIDTH := 0.57

	var _far: MultiMeshInstance3D
	var _near: MultiMeshInstance3D
	var _poses: Array[Transform3D] = []
	var _solid_poses: Array[Transform3D] = []
	var _active := PackedByteArray()
	var _until_refresh := 0.0


	## Find the original one-kind pine batch, via its lit crown shader and the
	## first UV quarter of the baked atlas and the authored pilot footprint. The
	## far rim also has a pine batch, but it cannot intersect this footprint.
	## If the format ever changes, leave the
	## original forest intact rather than guessing a mapping or adding duplicates.
	static func _pine_batch(map: Node3D, center: Vector2, radius: float) -> MultiMeshInstance3D:
		var found: MultiMeshInstance3D
		for n in map.get_children():
			var batch := n as MultiMeshInstance3D
			if batch == null or batch.multimesh == null: continue
			var m := batch.material_override as ShaderMaterial
			var mesh := batch.multimesh.mesh as ArrayMesh
			if m == null or m.shader == null or m.shader.resource_path != CROWN_SHADER: continue
			if mesh == null or mesh.get_surface_count() != 1 or mesh.surface_get_array_len(0) != 18: continue
			var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			if uv.size() != 18: continue
			var first_slot := true
			for texel in uv:
				if texel.x <= 0.0 or texel.x >= ATLAS_SLOT_END: first_slot = false
			if not first_slot: continue
			var in_footprint := false
			for i in batch.multimesh.instance_count:
				var at := batch.multimesh.get_instance_transform(i).origin
				if center.distance_squared_to(Vector2(at.x, at.z)) <= radius * radius:
					in_footprint = true
					break
			if not in_footprint: continue
			if found != null: return null
			found = batch
		return found


	func install(map: Node3D, piece: Array, center: Vector2, radius: float) -> bool:
		if piece.size() != 2 or radius <= 0.0: return false
		var solid_mesh := piece[0] as ArrayMesh
		if solid_mesh == null or solid_mesh.get_surface_count() < 2: return false
		var original := _pine_batch(map, center, radius)
		if original == null: return false
		var old := original.multimesh
		# crowns() uses plain 3-D transforms and all instances visible. Refuse
		# richer per-instance data rather than accidentally dropping it.
		if old.transform_format != MultiMesh.TRANSFORM_3D or old.use_colors or old.use_custom_data:
			return false
		if old.visible_instance_count >= 0 and old.visible_instance_count != old.instance_count:
			return false
		var asset_xf: Transform3D = piece[1]
		var bounds := asset_xf * solid_mesh.get_aabb()
		# A materially different kit piece needs its own fit; keep the sheets instead.
		if bounds.position.distance_to(PINE_SOURCE_MIN) > .02 or bounds.end.distance_to(PINE_SOURCE_MAX) > .02:
			return false
		# One rigid correction about the actual root puts it at the original tree
		# anchor. Preserve the branch shape; no separate crown translation or shear.
		var stem := (PINE_UPPER_STEM - PINE_ROOT).normalized()
		var upright := Basis(Quaternion(stem, Vector3.UP))
		var align := Transform3D(upright, -(upright * PINE_ROOT))
		var horizontal_scale := SHEET_WIDTH / PINE_ALIGNED_WIDTH
		var fit := Transform3D(Basis.from_scale(Vector3(horizontal_scale,
			1.0 / PINE_ALIGNED_TOP, horizontal_scale)), Vector3.ZERO) * align * asset_xf
		var eligible: Array[Vector2] = []
		for i in old.instance_count:
			var pose := old.get_instance_transform(i)
			var p := pose.origin
			var d := center.distance_squared_to(Vector2(p.x, p.z))
			var clearance := pose.basis.y.length() * .285 + .35
			if d <= radius * radius and map.call('kit_clear', p.x, p.z, clearance) and not map.call('kit_path', p.x, p.z):
				eligible.append(Vector2(d, i))
		eligible.sort_custom(func(a: Vector2, b: Vector2) -> bool:
			return a.x < b.x or (a.x == b.x and a.y < b.y))
		var count := mini(eligible.size(), MAX_TREES)
		if count == 0: return false
		var tuned_mesh := _tuned_pine(map, solid_mesh)
		if tuned_mesh == null: return false
		var selected := {}
		for i in count: selected[int(eligible[i].y)] = true

		name = 'SanbitNearPines'
		var rest: Array[Transform3D] = []
		for i in old.instance_count:
			var pose := old.get_instance_transform(i)
			if selected.has(i):
				_poses.append(pose)
				_solid_poses.append(pose * fit)
			else:
				rest.append(pose)
		transform = original.transform
		_active.resize(count)
		_far = _instance('OriginalCrowns', original, old.mesh, _poses)
		_near = _instance('SolidPines', original, tuned_mesh, _solid_poses)
		_near.material_override = null
		_near.extra_cull_margin = maxf(original.extra_cull_margin, 0.5)
		_near.multimesh.visible_instance_count = 0
		original.multimesh = _mesh_rows(old.mesh, rest)
		map.add_child(self)
		_refresh()
		return true


	## Only the eight pilot meshes get this foliage finish. MultiMesh has no
	## per-surface override, so fork one mesh/material; the bark, atlas and kit
	## mesh stay as they were. Keep leaf cutouts, wind, roughness and normals.
	static func _tuned_pine(map: Node3D, mesh: ArrayMesh) -> ArrayMesh:
		var leaf_index := -1
		var leaf: ShaderMaterial
		for i in mesh.get_surface_count():
			var surface := mesh.surface_get_material(i) as ShaderMaterial
			if surface == null or surface.shader == null or surface.shader.resource_path != FOLIAGE_SHADER:
				return null
			if float(surface.get_shader_parameter('cutoff')) <= 0.0: continue
			if leaf_index >= 0: return null
			leaf_index = i
			leaf = surface
		if leaf == null: return null
		# The default kit finish produces bright grazing glints here. Override
		# that one quantity in a private shader, not in the shared wind shader.
		# If this source changes, leave the original atlas batch intact.
		const RELIEF_LINE := 'NORMAL_MAP_DEPTH = relief_strength;'
		var source := leaf.shader.code
		if source.count(RELIEF_LINE) != 1: return null
		var shader := Shader.new()
		shader.code = source.replace(RELIEF_LINE, RELIEF_LINE + '\n\tSPECULAR = 0.050;')
		var material := leaf.duplicate(false) as ShaderMaterial
		material.shader = shader
		for parameter in leaf.shader.get_shader_uniform_list():
			var key: String = parameter.name
			var value = leaf.get_shader_parameter(key)
			if value != null: material.set_shader_parameter(key, value)
		material.set_shader_parameter('tint', Color(0.96, 0.76, 0.85, 1.0))
		var private_mesh := mesh.duplicate(false) as ArrayMesh
		if private_mesh == null: return null
		private_mesh.surface_set_material(leaf_index, material)
		map.call('windy', material)
		return private_mesh


	static func _mesh_rows(mesh: Mesh, poses: Array[Transform3D], stable_bounds := false) -> MultiMesh:
		var out := MultiMesh.new()
		out.transform_format = MultiMesh.TRANSFORM_3D
		out.mesh = mesh
		out.instance_count = poses.size()
		var bounds := AABB()
		for i in poses.size():
			out.set_instance_transform(i, poses[i])
			if stable_bounds:
				var box := poses[i] * mesh.get_aabb()
				bounds = box if i == 0 else bounds.merge(box)
		if stable_bounds: out.custom_aabb = bounds
		return out


	func _instance(label: String, source: MultiMeshInstance3D, mesh: Mesh,
			poses: Array[Transform3D]) -> MultiMeshInstance3D:
		var node := MultiMeshInstance3D.new()
		node.name = label
		node.multimesh = _mesh_rows(mesh, poses, true)
		node.layers = source.layers
		node.cast_shadow = source.cast_shadow
		node.gi_mode = source.gi_mode
		node.ignore_occlusion_culling = source.ignore_occlusion_culling
		node.extra_cull_margin = source.extra_cull_margin
		node.material_override = source.material_override
		add_child(node)
		return node


	func _process(dt: float) -> void:
		_until_refresh -= dt
		if _until_refresh > 0.0: return
		_until_refresh = REFRESH_SECONDS
		_refresh()


	func _refresh() -> void:
		var eye := get_viewport().get_camera_3d()
		if eye != null: _choose(to_local(eye.global_position))


	func _choose(eye: Vector3) -> void:
		# Compare in XZ so eye bob and the reservoir's slope can't churn the LOD.
		var changed := false
		var at := Vector2(eye.x, eye.z)
		for i in _poses.size():
			var p := _poses[i].origin
			var d := at.distance_squared_to(Vector2(p.x, p.z))
			var next := int(d <= ENTER_SQ if _active[i] == 0 else d < LEAVE_SQ)
			if next == _active[i]: continue
			_active[i] = next
			changed = true
		if not changed: return
		# Only two tightly bounded instance buffers, and no writes when membership
		# stays put. Each tree appears in exactly one prefix in the same frame.
		var far_count := 0
		var near_count := 0
		for i in _poses.size():
			if _active[i] == 1:
				_near.multimesh.set_instance_transform(near_count, _solid_poses[i])
				near_count += 1
			else:
				_far.multimesh.set_instance_transform(far_count, _poses[i])
				far_count += 1
		_near.multimesh.visible_instance_count = near_count
		_far.multimesh.visible_instance_count = far_count
