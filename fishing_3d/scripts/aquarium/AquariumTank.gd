extends Node3D
## One tank as a thing in the room: walnut cabinet, glass, water, gravel,
## plants and rocks, and the lamp hood over it. Fish are added by the room.
## Static ornaments are shown here only for neighbours; the current tank's
## ornaments belong to AquariumDecor.

const Meshes := preload("res://assets/AquariumMeshes.gd")
const Presentation := preload("res://assets/AquariumPresentation.gd")
const DecorMeshes := preload("res://assets/AquariumDecorMeshes.gd")
const Journal := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const SCAN := "res://assets/photoreal/"

const MID_Z := (Meshes.IN_BACK + Meshes.IN_FRONT) * 0.5
const DEPTH := Meshes.IN_FRONT - Meshes.IN_BACK
const OUT_X := Meshes.IN_X + Meshes.GLASS

var tank_id := 0
var _ornaments := Node3D.new()
var _ornament_rows: Array = []


## Meshes and materials every tank shares, made once.
static func make_kit() -> Dictionary:
	var kit := {}
	kit.cabinet = _scan("dark_wooden_planks", Color(2.05, 1.55, 1.16), 0.22)
	kit.trim = _scan("dark_wooden_planks", Color(1.30, 1.00, 0.78), 0.34)
	kit.brass = _brass()
	kit.gravel = _scan("mossy_rock", Color(1.0, 0.97, 0.90), 0.30)
	kit.gravel.vertex_color_use_as_albedo = true
	kit.led = _glow(Color(1.0, 0.90, 0.72), 1.7)
	kit.sand = _shader("AquariumSand", 0)
	for map: String in ["albedo", "normal", "arm"]:
		var suffix: String = {"albedo": "_diff", "normal": "_nor", "arm": "_arm"}[map]
		kit.sand.set_shader_parameter(map + "_map", load(SCAN + "coast_sand_01" + suffix + ".webp"))
	kit.sand.set_shader_parameter(&"tint", Color(1.50, 1.36, 1.10))
	kit.water = _shader("AquariumWater", -2)
	kit.surface = _shader("AquariumSurface", -1)
	kit.back = _shader("AquariumBack", 0)
	kit.bubble = _shader("AquariumBubble", 0)
	kit.plant = _shader("AquariumPlant", 0)
	kit.red_plant = _shader("AquariumPlant", 0)
	kit.red_plant.set_shader_parameter(&"root_color", Color(0.20, 0.13, 0.08))
	kit.red_plant.set_shader_parameter(&"tip_color", Color(0.66, 0.30, 0.16))
	kit.front_glass = _shader("AquariumGlass", 2)
	kit.side_glass = _shader("AquariumGlass", 2)
	for glass: ShaderMaterial in [kit.front_glass, kit.side_glass]:
		glass.set_shader_parameter(&"water_y", Meshes.WATER)
	kit.front_glass.set_shader_parameter(&"pane_min", Vector2(-OUT_X, Meshes.BOTTOM))
	kit.front_glass.set_shader_parameter(&"pane_max", Vector2(OUT_X, Meshes.TOP))
	kit.side_glass.set_shader_parameter(&"axis", 0)
	kit.side_glass.set_shader_parameter(&"pane_min", Vector2(Meshes.IN_BACK, Meshes.BOTTOM))
	kit.side_glass.set_shader_parameter(&"pane_max", Vector2(Meshes.IN_FRONT, Meshes.TOP))

	kit.cabinet_mesh = _cabinet_mesh()
	kit.frame_mesh = _frame_mesh()
	kit.knob_mesh = _knob_mesh()
	kit.trim_mesh = _trim_mesh()
	kit.hood_mesh = _hood_mesh()
	kit.arm_mesh = _arm_mesh()
	kit.led_mesh = Meshes.boxes([[Vector3(0, 1.705, 0.12), Vector3(3.7, 0.035, 0.36), 0.015]])
	kit.bed_mesh = Meshes.bed()
	var height := Meshes.TOP - Meshes.BOTTOM
	var mid_y := (Meshes.TOP + Meshes.BOTTOM) * 0.5
	kit.front_mesh = Meshes.boxes([[Vector3(0, mid_y, Meshes.IN_FRONT + Meshes.GLASS * 0.5),
		Vector3(OUT_X * 2.0, height, Meshes.GLASS), 0.012]])
	for side: int in [-1, 1]:
		kit["side_mesh%d" % side] = Meshes.boxes([[Vector3(side * (Meshes.IN_X + Meshes.GLASS * 0.5), mid_y, MID_Z),
			Vector3(Meshes.GLASS, height, DEPTH), 0.012]])
	kit.back_mesh = Meshes.boxes([[Vector3(0, mid_y, Meshes.IN_BACK - 0.03),
		Vector3(OUT_X * 2.0, height, 0.05), 0.012]])
	var body := BoxMesh.new()
	body.size = Vector3(Meshes.IN_X * 2.0 - 0.006, Meshes.WATER - Meshes.BOTTOM, DEPTH - 0.004)
	kit.water_mesh = body
	kit.water.set_shader_parameter(&"box_min", -body.size * 0.5)
	kit.water.set_shader_parameter(&"box_max", body.size * 0.5)
	var top := PlaneMesh.new()
	top.size = Vector2(Meshes.IN_X * 2.0 - 0.01, DEPTH - 0.008)
	top.subdivide_width = 36
	top.subdivide_depth = 18
	kit.surface_mesh = top
	kit.ornament = {}
	kit.ornament_look = {}
	for kind: String in Journal.KINDS:
		kit.ornament[kind] = DecorMeshes.build(kind)
		kit.ornament_look[kind] = DecorMeshes.material(kind)
	return kit


static func _scan(id: String, tint: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(SCAN + id + "_diff.webp")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(SCAN + id + "_nor.webp")
	m.normal_scale = 0.9
	var arm: Texture2D = load(SCAN + id + "_arm.webp")
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = roughness + 0.35
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	# A thin oil finish over the photographed boards.
	m.clearcoat_enabled = true
	m.clearcoat = 0.28
	m.clearcoat_roughness = 0.35
	return m


static func _brass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.83, 0.62, 0.31)
	m.metallic = 0.92
	m.roughness = 0.55
	m.roughness_texture = load(SCAN + "rusty_metal_02_arm.webp")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.normal_enabled = true
	m.normal_texture = load(SCAN + "rusty_metal_02_nor.webp")
	m.normal_scale = 0.18
	return m


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func _shader(named: String, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://maps/photoreal/%s.gdshader" % named)
	m.render_priority = priority
	return m


## Countertop, carcass, two panelled doors and a plinth.
static func _cabinet_mesh() -> ArrayMesh:
	var parts := [
		[Vector3(0, -2.04, 0.06), Vector3(5.06, 0.11, 2.76), 0.028],
		[Vector3(0, -2.135, 0.06), Vector3(4.92, 0.08, 2.62), 0.030],
		[Vector3(0, -2.93, 0.04), Vector3(4.80, 1.56, 2.50), 0.020],
		[Vector3(0, -3.79, 0.06), Vector3(4.96, 0.19, 2.66), 0.035],
	]
	for center: float in [-1.12, 1.12]:
		parts.append([Vector3(center, -2.94, 1.30), Vector3(1.70, 0.96, 0.075), 0.036])
	return Meshes.boxes(parts, 0.22)


## The doors' frames and the corner posts, in the darker trim wood.
static func _frame_mesh() -> ArrayMesh:
	var parts := []
	for x: float in [-2.33, 2.33]:
		parts.append([Vector3(x, -2.93, 1.29), Vector3(0.14, 1.56, 0.08), 0.030])
	for center: float in [-1.12, 1.12]:
		var y := -2.94
		var wide := 2.14
		var high := 1.40
		var rail := 0.17
		parts.append([Vector3(center, y + (high - rail) * 0.5, 1.32), Vector3(wide, rail, 0.08), 0.034])
		parts.append([Vector3(center, y - (high - rail) * 0.5, 1.32), Vector3(wide, rail, 0.08), 0.034])
		for side: float in [-1.0, 1.0]:
			parts.append([Vector3(center + side * (wide - rail) * 0.5, y, 1.318), Vector3(rail, high - rail * 2.0 + 0.04, 0.078), 0.034])
	return Meshes.boxes(parts, 0.5)


static func _knob_mesh() -> ArrayMesh:
	var tool := Meshes.surface()
	var profile := PackedVector2Array([Vector2(0.045, 0.0), Vector2(0.050, 0.012), Vector2(0.022, 0.028),
		Vector2(0.020, 0.052), Vector2(0.048, 0.070), Vector2(0.052, 0.090), Vector2(0.040, 0.108),
		Vector2(0.001, 0.116)])
	for x: float in [-0.14, 0.14]:
		Meshes.lathe(tool, Vector3(x, -2.90, 1.34), profile, 18, Basis(Vector3.RIGHT, PI * 0.5))
	return Meshes.finish(tool)


## The base slab under the glass and the slim rim around its top.
static func _trim_mesh() -> ArrayMesh:
	var across := OUT_X * 2.0 + 0.10
	var front := Meshes.IN_FRONT + Meshes.GLASS
	var back := Meshes.IN_BACK - 0.08
	var deep := front - back + 0.05
	var mid := (front + back) * 0.5
	var parts := [[Vector3(0, -1.925, mid), Vector3(across, 0.135, deep + 0.04), 0.022]]
	for z: float in [back + 0.04, front - 0.005]:
		parts.append([Vector3(0, 1.405, z), Vector3(across - 0.04, 0.075, 0.095), 0.022])
	for x: float in [-1.0, 1.0]:
		parts.append([Vector3(x * (Meshes.IN_X + 0.028), 1.405, mid), Vector3(0.095, 0.074, deep - 0.06), 0.022])
	return Meshes.boxes(parts, 0.8)


static func _hood_mesh() -> ArrayMesh:
	return Meshes.boxes([
		[Vector3(0, 1.82, 0.10), Vector3(4.10, 0.20, 0.86), 0.085],
		[Vector3(0, 1.935, 0.08), Vector3(3.70, 0.07, 0.66), 0.030],
		[Vector3(0, 1.72, 0.55), Vector3(4.04, 0.055, 0.05), 0.022],
	], 0.7)


static func _arm_mesh() -> ArrayMesh:
	var tool := Meshes.surface()
	for side: float in [-1.0, 1.0]:
		Meshes.rod(tool, PackedVector3Array([
			Vector3(side * (OUT_X + 0.02), 1.42, -0.20), Vector3(side * (OUT_X + 0.02), 1.66, -0.19),
			Vector3(side * (OUT_X - 0.04), 1.76, -0.10), Vector3(side * (OUT_X - 0.20), 1.81, 0.04),
			Vector3(side * (OUT_X - 0.30), 1.81, 0.08)]), 0.026)
		Meshes.lathe(tool, Vector3(side * (OUT_X + 0.02), 1.44, -0.20),
			PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.046, 0.026), Vector2(0.001, 0.034)]), 14)
	return Meshes.finish(tool)


func build(kit: Dictionary, id: int) -> void:
	tank_id = id
	name = StringName("Tank_%d" % id)
	_part(kit.cabinet_mesh, kit.cabinet, true)
	_part(kit.frame_mesh, kit.trim, true)
	_part(kit.knob_mesh, kit.brass)
	_part(kit.trim_mesh, kit.trim)
	_part(kit.hood_mesh, kit.trim)
	_part(kit.arm_mesh, kit.brass)
	_part(kit.led_mesh, kit.led)
	_part(kit.back_mesh, kit.back)
	_part(kit.bed_mesh, kit.sand)
	var water := _part(kit.water_mesh, kit.water)
	water.position = Vector3(0, (Meshes.WATER + Meshes.BOTTOM) * 0.5, MID_Z)
	var top := _part(kit.surface_mesh, kit.surface)
	top.position = Vector3(0, Meshes.WATER, MID_Z)
	_part(kit.front_mesh, kit.front_glass)
	_part(kit["side_mesh-1"], kit.side_glass)
	_part(kit.side_mesh1, kit.side_glass)
	_aquascape(kit, id)
	_lights()
	add_child(_ornaments)


## Planting and rock work that differs a little from tank to tank. It stays
## behind and beside the decorating grid.
func _aquascape(kit: Dictionary, id: int) -> void:
	var style := (id - 1) % 3
	var tall_side: float = [-1.0, 1.0, -1.0][style]
	var green := Meshes.surface()
	Meshes.ribbons(green, Vector2(tall_side * 1.86, -0.90), 22, 2.45, 0.050, id * 11.3)
	Meshes.ribbons(green, Vector2(tall_side * 1.46, -0.98), 10, 1.55, 0.042, id * 5.9)
	Meshes.ribbons(green, Vector2(-tall_side * 1.93, -0.86), 12, 1.45, 0.046, id * 17.1)
	Meshes.ribbons(green, Vector2(tall_side * 2.06, -0.20), 7, 0.72, 0.036, id * 3.3)
	Meshes.ribbons(green, Vector2(-tall_side * 2.08, 0.30), 9, 0.42, 0.026, id * 7.7)
	_part(Meshes.finish(green), kit.plant, true)
	var red := Meshes.surface()
	Meshes.ribbons(red, Vector2(-tall_side * (1.50 if style != 2 else 0.55), -0.98),
		9 if style == 2 else 7, 1.05, 0.055, id * 23.9)
	_part(Meshes.finish(red), kit.red_plant, true)

	var rock_side := -tall_side
	_scan_prop("rock_07", Vector3(rock_side * 1.70, 0, -0.86), 2.55, 0.7 + id)
	_scan_prop("rock_07", Vector3(rock_side * 1.30, 0, -0.98), 1.70, 2.9 + id)
	_scan_prop("boulder_01", Vector3(tall_side * 1.55, 0, -0.90), 0.28, 1.3 * id)
	var gravel := Meshes.surface()
	for i: int in 34:
		var s := id * 41.0 + i * 3.17
		var side := rock_side if i % 3 else tall_side
		var x := side * (1.86 + 0.34 * Meshes.salt(s))
		var z := -0.95 + 2.05 * pow(Meshes.salt(s + 1.0), 1.4)
		var r := 0.022 + 0.055 * pow(Meshes.salt(s + 2.0), 2.0)
		var tone := 0.45 + 0.55 * Meshes.salt(s + 3.0)
		Meshes.pebble(gravel, Vector3(x, Meshes.bed_height(x, z) + r * 0.2, z), Vector3(r, r * 0.62, r * 0.85),
			s, Color(tone, tone * 0.95, tone * 0.86))
	_part(Meshes.finish(gravel), kit.gravel, true)

	var bubbles := MultiMeshInstance3D.new()
	bubbles.multimesh = Meshes.bubbles(22, id * 2.3)
	bubbles.material_override = kit.bubble
	bubbles.layers = Presentation.MASK
	bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubbles.position = Vector3(rock_side * 2.02, Meshes.bed_height(rock_side * 2.02, -0.75) + 0.02, -0.75)
	bubbles.custom_aabb = AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 3.0, 0.6))
	add_child(bubbles)


func _scan_prop(id: String, at: Vector3, size: float, turn: float) -> void:
	var prop: Node3D = load("res://assets/models/%s.glb" % id).instantiate()
	prop.position = Vector3(at.x, Meshes.bed_height(at.x, at.z) - 0.04, at.z)
	prop.rotation.y = turn
	prop.scale = Vector3.ONE * size
	for part: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		part.layers = Presentation.MASK
	add_child(prop)


func _lights() -> void:
	var lamp := SpotLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, 1.66, 0.20)
	lamp.rotation.x = -PI * 0.5
	lamp.spot_angle = 68.0
	lamp.spot_range = 6.5
	lamp.spot_attenuation = 0.6
	lamp.spot_angle_attenuation = 0.9
	lamp.light_color = Color(1.0, 0.93, 0.82)
	lamp.light_energy = 6.5
	lamp.light_specular = 0.6
	lamp.shadow_enabled = true
	lamp.shadow_blur = 1.6
	lamp.light_cull_mask = Presentation.MASK
	add_child(lamp)
	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(0, 0.55, 0.95)
	fill.omni_range = 3.4
	fill.light_color = Color(0.62, 0.90, 0.95)
	fill.light_energy = 0.55
	fill.light_specular = 0.2
	fill.light_cull_mask = Presentation.MASK
	add_child(fill)
	# The hood's spill up the wall, so the tank stands clear of the dark.
	var spill := OmniLight3D.new()
	spill.name = "Spill"
	spill.position = Vector3(0, 2.35, -1.35)
	spill.omni_range = 3.6
	spill.omni_attenuation = 1.2
	spill.light_color = Color(1.0, 0.80, 0.55)
	spill.light_energy = 1.3
	spill.light_cull_mask = Presentation.MASK
	add_child(spill)
	# Warm room light falling on the cabinet doors.
	var hearth := OmniLight3D.new()
	hearth.name = "Hearth"
	hearth.position = Vector3(-1.6, -2.0, 3.4)
	hearth.omni_range = 4.2
	hearth.light_color = Color(1.0, 0.70, 0.45)
	hearth.light_energy = 0.9
	hearth.light_specular = 0.4
	hearth.light_cull_mask = Presentation.MASK
	add_child(hearth)


func _part(mesh: Mesh, material: Material, casts := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.layers = Presentation.MASK
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## A neighbour's saved ornaments, read only.
func show_ornaments(kit: Dictionary, rows: Array) -> void:
	if rows == _ornament_rows:
		return
	_ornament_rows = rows.duplicate(true)
	for child: Node in _ornaments.get_children():
		child.free()
	for row: Dictionary in rows:
		var node := MeshInstance3D.new()
		node.mesh = kit.ornament[row.kind]
		node.material_override = kit.ornament_look[row.kind]
		node.layers = Presentation.MASK
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var x := float(row.x) * Journal.GRID
		var z := float(row.z) * Journal.GRID
		node.position = Vector3(x, Presentation._sand_y(x, z) - 0.025, z)
		node.rotation.y = float(row.turn) * PI * 0.5
		_ornaments.add_child(node)
