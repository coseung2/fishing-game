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
	## Sanbit desktop pilot. Eight trees use opaque spatial needles near and
	## mid, and an impostor sourced from that same mid mesh only at long range.
	## All other trees keep their original atlas batch.
	## Only the main viewport's camera drives the choice, so the lake's mirror and
	## the shadow passes see the same coverage. Physics and game RNG are untouched.
	const ENTER_SQ := 17.0 * 17.0
	const LEAVE_SQ := 22.0 * 22.0
	const ENTER_MID_SQ := 46.0 * 46.0
	const EXIT_MID_SQ := 54.0 * 54.0
	const TRANSITION_SECONDS := 0.28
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
	var _mid: MultiMeshInstance3D
	var _near: MultiMeshInstance3D
	var _poses: Array[Transform3D] = []
	var _solid_poses: Array[Transform3D] = []
	var _active := PackedByteArray()
	var _level := PackedFloat32Array()
	var _camera_ready := false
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
		var bark := solid_mesh.surface_get_material(0) as ShaderMaterial
		if bark == null or bark.get_shader_parameter('roughness') == null: return false
		var far_mesh := _pine_impostor(map, float(bark.get_shader_parameter('roughness')))
		if far_mesh == null: return false
		var solid_lods := _opaque_pine_meshes(map, solid_mesh)
		if solid_lods.size() != 2: return false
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
		_level.resize(count)
		_far = _instance('PineImpostorsFar', original, far_mesh, _poses)
		_mid = _instance('SolidPinesMid', original, solid_lods[0], _solid_poses)
		_near = _instance('SolidPines', original, solid_lods[1], _solid_poses)
		for pilot in [_far,_mid,_near]:
			pilot.material_override = null
			pilot.extra_cull_margin = maxf(original.extra_cull_margin,0.5)
		_write_intervals()
		original.multimesh = _mesh_rows(old.mesh, rest)
		map.add_child(self)
		_refresh()
		return true


	# Both representations are opaque, oriented solid geometry. The only
	# shared surface is the original spatial bark (not the #190 leaf cards).
	const SOLID_PINE_FILE := DIR + 'sanbit_solid_pine.sbpine'
	const SOLID_NEEDLES := """
shader_type spatial;
render_mode cull_back;
#include "res://maps/Wind.gdshaderinc"
uniform float piece_height = 19.01;
uniform float bark_roughness;
void vertex() {
	float h = clamp(VERTEX.y / piece_height, 0.0, 1.0);
	vec3 root = MODEL_MATRIX[3].xyz;
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_push(root, TIME, 5.0) * h * h * tall * 0.22;
	vec3 bend = vec3(push.x, -dot(push, push) * 0.6, push.y);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * bend;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	// COLOR.a is a material tag, not transparency. Each twig and
	// leaf owns one uninterrupted closed shell.
	ROUGHNESS = mix(bark_roughness,0.85,COLOR.a);
	SPECULAR = mix(0.50,0.050,COLOR.a);
	BACKLIGHT = vec3(0.033, 0.047, 0.010)*COLOR.a;
}
"""

	static func _opaque_pine_meshes(map: Node3D, original: ArrayMesh, with_dither := true) -> Array[ArrayMesh]:
		var archive := ZIPReader.new()
		if not FileAccess.file_exists(SOLID_PINE_FILE) or archive.open(SOLID_PINE_FILE) != OK:
			return []
		var data_far := _needle_arrays(archive.read_file('far.mesh'))
		var data_near := _needle_arrays(archive.read_file('near.mesh'))
		archive.close()
		if data_far.is_empty() or data_near.is_empty() or original.get_surface_count() != 2:
			return []
		var old_leaf := original.surface_get_material(1) as ShaderMaterial
		if old_leaf == null or float(old_leaf.get_shader_parameter('cutoff')) <= 0.0:
			return []
		var live_bark := original.surface_get_material(0) as ShaderMaterial
		if with_dither:
			live_bark = _clone_bark_dither(live_bark)
		if live_bark == null: return []
		var shader := Shader.new()
		shader.code = _with_dither(SOLID_NEEDLES) if with_dither else SOLID_NEEDLES
		var needles := ShaderMaterial.new()
		needles.shader = shader
		needles.set_shader_parameter('bark_roughness',live_bark.get_shader_parameter('roughness'))
		var meshes: Array[ArrayMesh] = []
		for data in [data_far, data_near]:
			var copy := original.duplicate(false) as ArrayMesh
			if copy == null: return []
			copy.shadow_mesh = null
			copy.surface_remove(1)
			copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
			if copy.get_surface_count() != 2: return []
			copy.surface_set_name(1, 'SolidNeedleSprays')
			copy.surface_set_material(0, live_bark)
			copy.surface_set_material(1, needles)
			meshes.append(copy)
		map.call('windy', needles)
		if with_dither: map.call('windy', live_bark)
		return meshes


	static func _needle_arrays(bytes: PackedByteArray) -> Array:
		const MAGIC := [83, 66, 80, 73, 78, 69, 51, 0] # SBPINE3, null
		if bytes.size() < 20 or bytes.slice(0, 8) != PackedByteArray(MAGIC): return []
		var read := StreamPeerBuffer.new()
		read.data_array = bytes
		read.seek(8)
		if read.get_u32() != 2: return []
		var vertices := read.get_u32()
		var indices := read.get_u32()
		if vertices < 4 or vertices > 50000 or indices < 12 or indices > 160000 or indices % 3 != 0:
			return []
		if bytes.size() != 20 + vertices * 22 + indices * 4: return []
		var pos := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var triangles := PackedInt32Array()
		pos.resize(vertices)
		normals.resize(vertices)
		colors.resize(vertices)
		triangles.resize(indices)
		for i in vertices:
			pos[i] = Vector3(read.get_float(), read.get_float(), read.get_float())
			if not pos[i].is_finite(): return []
		for i in vertices:
			normals[i] = Vector3(read.get_16(), read.get_16(), read.get_16()) / 32767.0
		for i in vertices:
			colors[i] = Color(read.get_u8() / 255.0, read.get_u8() / 255.0, read.get_u8() / 255.0, read.get_u8() / 255.0)
		for i in indices:
			triangles[i] = read.get_u32()
			if triangles[i] >= vertices or triangles[i] < 0: return []
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = pos
		out[Mesh.ARRAY_NORMAL] = normals
		out[Mesh.ARRAY_COLOR] = colors
		out[Mesh.ARRAY_INDEX] = triangles
		return out


	# Stable screen-space coverage; both surfaces at one raster coordinate
	# use the same tree phase and complementary half-open coverage ranges.
	const PINE_DITHER := """
varying flat vec4 pine_coverage;
int pine_pattern(ivec2 p) {
	ivec2 q = p & ivec2(1);
	return ((q.x ^ q.y) << 1) | q.y;
}
bool pine_visible(vec2 fragment_position) {
	if (pine_coverage.w < 0.5) { return true; }
	int seed = int(round(pine_coverage.z * 16.0));
	ivec2 p = ivec2(floor(fragment_position)) + ivec2(seed & 3, seed >> 2);
	float h = (float(pine_pattern(p) * 4 + pine_pattern(ivec2(p.x >> 1, p.y >> 1))) + 0.5) / 16.0;
	return h >= pine_coverage.x && h < pine_coverage.y;
}
"""
	const FAR_PINE_FILE := DIR + 'sanbit_solid_far.sbpine'
	const FAR_PINE_SIZE := Vector2i(192, 288)
	const FAR_PINE_VIEWS := 48
	const FAR_PINE_VERT_SPAN := 1.14
	const FAR_PINE_CENTER := 0.48
	const FAR_PINE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://maps/Wind.gdshaderinc"
uniform sampler2DArray col_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray n_atlas : filter_linear_mipmap, repeat_disable;
uniform float bark_roughness;
varying flat vec4 angle_slots;
varying flat vec4 angle_weights;
varying flat vec3 to_view_x;
varying flat vec3 to_view_y;
varying flat vec3 to_view_z;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 eye_point = (MODEL_MATRIX*vec4(0.0,0.48,0.0,1.0)).xyz;
	// Current view selects both directional samples including reflection lows
	// or the orthographic directional-light shadow pass.
	vec3 axis = PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz-eye_point;
	vec3 local_direction = normalize(inverse(mat3(MODEL_MATRIX))*axis);
	vec2 front = length(local_direction.xz) > 0.001 ? normalize(local_direction.xz) : vec2(0.0,1.0);
	float frame = mod(atan(front.x,front.y) * (12.0 / TAU),12.0);
	float f = smoothstep(0.0,1.0,fract(frame));
	float elevation = degrees(asin(clamp(local_direction.y,-1.0,1.0)));
	float row = elevation < -5.0 ? 0.0 : (elevation < 12.0 ? 1.0 : 2.0);
	float pitch_f = elevation < -5.0 ? smoothstep(-18.0,-5.0,elevation)
		: (elevation < 12.0 ? smoothstep(-5.0,12.0,elevation) : smoothstep(12.0,52.0,elevation));
	angle_slots = vec4(floor(frame),mod(floor(frame)+1.0,12.0),floor(frame)+12.0,mod(floor(frame)+1.0,12.0)+12.0)+row*12.0;
	angle_weights = vec4((1.0-f)*(1.0-pitch_f),f*(1.0-pitch_f),(1.0-f)*pitch_f,f*pitch_f);
	to_view_x = MODELVIEW_MATRIX[0].xyz;
	to_view_y = MODELVIEW_MATRIX[1].xyz;
	to_view_z = MODELVIEW_MATRIX[2].xyz;
	vec3 right = vec3(front.y,0.0,-front.x);
	vec3 vertical = normalize(cross(local_direction,right) + vec3(0.0,0.00001,0.0));
	VERTEX = right*VERTEX.x + vertical*(VERTEX.y-0.48) + vec3(0.0,0.48,0.0);
	float relative_height = 19.01/18.088177;
	float h = clamp(VERTEX.y/relative_height,0.0,1.0);
	float tall = relative_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_push(root,TIME,5.0) * h*h*tall*0.22;
	VERTEX += inverse(mat3(MODEL_MATRIX))*vec3(push.x,-dot(push,push)*0.6,push.y);
}

void fragment() {
	vec3 sum_color = vec3(0.0);
	vec3 sum_normals = vec3(0.0);
	float total_leaf = 0.0;
	float coverage = 0.0;
	for (int sample_ix = 0; sample_ix < 4; sample_ix++) {
		if (angle_weights[sample_ix] < 0.0001) { continue; }
		vec3 uvw = vec3(UV, angle_slots[sample_ix]);
		vec4 al = texture(col_atlas,uvw);
		vec4 nr = texture(n_atlas,uvw);
		float a = al.a * angle_weights[sample_ix];
		coverage += a;
		sum_color += al.rgb * a;
		sum_normals += (nr.rgb*2.0-1.0) * a;
		total_leaf += nr.a * a;
	}
	// Where a needle lies in only one of the neighboring views, keep
	// fractional ordered coverage instead of two full-strength silhouettes.
	float alpha_sample = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	float covered = smoothstep(0.028,0.94,coverage);
	if (coverage < 0.01 || covered <= alpha_sample) { discard; }
	ALBEDO = sum_color / coverage;
	NORMAL = normalize(mat3(to_view_x,to_view_y,to_view_z)*sum_normals + vec3(0.0,0.00001,0.0));
	float needle = total_leaf/coverage;
	ROUGHNESS = mix(bark_roughness,0.85,needle);
	SPECULAR = mix(0.50,0.050,needle);
	BACKLIGHT = vec3(0.033,0.047,0.010)*needle;
}
"""
	static var _pine_angles: Array[Texture2DArray] = []


	static func _with_dither(source: String) -> String:
		const VERTEX_FN := 'void vertex() {'
		const FRAGMENT_FN := 'void fragment() {'
		if source.count(VERTEX_FN) != 1 or source.count(FRAGMENT_FN) != 1: return ''
		return source.replace(VERTEX_FN, PINE_DITHER + '\n' + VERTEX_FN
			+ '\n\tpine_coverage = INSTANCE_CUSTOM;').replace(FRAGMENT_FN, FRAGMENT_FN
			+ '\n\tif (!pine_visible(FRAGCOORD.xy)) { discard; }')


	static func _clone_bark_dither(source: ShaderMaterial) -> ShaderMaterial:
		if source == null or source.shader == null: return null
		var code := _with_dither(source.shader.code)
		if code.is_empty(): return null
		var shader := Shader.new()
		shader.code = code
		var out := source.duplicate(false) as ShaderMaterial
		out.shader = shader
		for u in source.shader.get_shader_uniform_list():
			var key: String = u.name
			var value = source.get_shader_parameter(key)
			if value != null: out.set_shader_parameter(key,value)
		return out


	static func _load_pine_atlas() -> Array[Texture2DArray]:
		if _pine_angles.size() == 2: return _pine_angles
		var archive := ZIPReader.new()
		if not FileAccess.file_exists(FAR_PINE_FILE) or archive.open(FAR_PINE_FILE) != OK:
			return []
		var manifest = JSON.parse_string(archive.read_file('manifest.json').get_string_from_utf8())
		if not manifest is Dictionary or manifest.get('version') != 2 \
				or manifest.get('views') != FAR_PINE_VIEWS or manifest.get('width') != FAR_PINE_SIZE.x \
				or manifest.get('height') != FAR_PINE_SIZE.y or manifest.get('pitch_degrees', []) != [-18.0, -5.0, 12.0, 52.0]:
			archive.close()
			return []
		if not is_equal_approx(float(manifest.get('vertical_span', 0.0)), FAR_PINE_VERT_SPAN) \
				or not is_equal_approx(float(manifest.get('center_y', 0.0)), FAR_PINE_CENTER):
			archive.close()
			return []
		if manifest.get('mid_geometry_sha256') != FileAccess.get_sha256(SOLID_PINE_FILE) \
				or manifest.get('wood_source_sha256') != FileAccess.get_sha256(DIR + 'pine.glb'):
			archive.close()
			return []
		var need := 0
		var s := FAR_PINE_SIZE
		while true:
			need += s.x * s.y * 4
			if s == Vector2i.ONE: break
			s = (s / 2).max(Vector2i.ONE)
		var found: Array[Texture2DArray] = []
		for prefix in ['c','n']:
			var layers: Array[Image] = []
			for i in FAR_PINE_VIEWS:
				var raw := archive.read_file('%s%02d.rgba' % [prefix,i])
				if raw.size() != need:
					archive.close()
					return []
				var im := Image.create_from_data(FAR_PINE_SIZE.x,FAR_PINE_SIZE.y,true,Image.FORMAT_RGBA8,raw)
				if im == null or im.is_empty():
					archive.close()
					return []
				layers.append(im)
			var texture := Texture2DArray.new()
			if texture.create_from_images(layers) != OK:
				archive.close()
				return []
			found.append(texture)
		archive.close()
		_pine_angles = found
		return _pine_angles


	static func _pine_impostor(map: Node3D, bark_roughness: float) -> ArrayMesh:
		var atlases := _load_pine_atlas()
		if atlases.is_empty(): return null
		var shader := Shader.new()
		shader.code = _with_dither(FAR_PINE_SHADER)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter('col_atlas',atlases[0])
		material.set_shader_parameter('n_atlas',atlases[1])
		material.set_shader_parameter('bark_roughness',bark_roughness)
		var h := FAR_PINE_VERT_SPAN
		var w := h * float(FAR_PINE_SIZE.x) / float(FAR_PINE_SIZE.y)
		var top := FAR_PINE_CENTER + h * 0.5
		var bottom := top - h
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w*.5,top,0),Vector3(w*.5,top,0),
			Vector3(w*.5,bottom,0),Vector3(-w*.5,bottom,0)])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		mesh.surface_set_material(0,material)
		var radius := Vector2(w, h).length() * 0.5
		mesh.custom_aabb = AABB(Vector3(-radius,FAR_PINE_CENTER-radius,-radius),Vector3.ONE*radius*2.0)
		map.call('windy',material)
		return mesh


	static func _mesh_rows(mesh: Mesh, poses: Array[Transform3D], stable_bounds := false) -> MultiMesh:
		var out := MultiMesh.new()
		out.transform_format = MultiMesh.TRANSFORM_3D
		out.use_custom_data = stable_bounds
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
		if _until_refresh <= 0.0:
			_until_refresh = REFRESH_SECONDS
			_refresh()
		_roll_intervals(dt)


	func _refresh() -> void:
		var eye := get_viewport().get_camera_3d()
		if eye != null: _choose(to_local(eye.global_position))


	func _choose(eye: Vector3) -> void:
		# Only the player's camera sets LOD coverage. Reflection and shadow
		# passes consume the same instance intervals but pick their own angle.
		var at := Vector2(eye.x,eye.z)
		for i in _poses.size():
			var p := _poses[i].origin
			var d := at.distance_squared_to(Vector2(p.x,p.z))
			var want := int(_active[i])
			if want == 2:
				if d >= EXIT_MID_SQ: want = 0
				elif d >= LEAVE_SQ: want = 1
			elif want == 1:
				if d <= ENTER_SQ: want = 2
				elif d >= EXIT_MID_SQ: want = 0
			else:
				if d <= ENTER_SQ: want = 2
				elif d <= ENTER_MID_SQ: want = 1
			_active[i] = want
			if not _camera_ready: _level[i] = float(want)
		if not _camera_ready:
			_camera_ready = true
			_write_intervals()


	func _roll_intervals(dt: float) -> void:
		var changed := false
		for i in _level.size():
			var value := move_toward(_level[i],float(_active[i]), maxf(dt,0.0) / TRANSITION_SECONDS)
			if value == _level[i]: continue
			_level[i] = value
			changed = true
		if changed: _write_intervals()


	func _write_intervals() -> void:
		var count_far := 0
		var count_mid := 0
		var count_near := 0
		for i in _poses.size():
			var f := clampf(1.0-_level[i],0.0,1.0)
			var n := 1.0-clampf(_level[i]-1.0,0.0,1.0)
			var stable_phase := float(i) / 16.0
			if f > 0.0:
				_far.multimesh.set_instance_transform(count_far,_poses[i])
				_far.multimesh.set_instance_custom_data(count_far,Color(0.0,f,stable_phase,1.0))
				count_far += 1
			if n > f:
				_mid.multimesh.set_instance_transform(count_mid,_solid_poses[i])
				_mid.multimesh.set_instance_custom_data(count_mid,Color(f,n,stable_phase,1.0))
				count_mid += 1
			if n < 1.0:
				_near.multimesh.set_instance_transform(count_near,_solid_poses[i])
				_near.multimesh.set_instance_custom_data(count_near,Color(n,1.0,stable_phase,1.0))
				count_near += 1
		_far.multimesh.visible_instance_count = count_far
		_mid.multimesh.visible_instance_count = count_mid
		_near.multimesh.visible_instance_count = count_near
