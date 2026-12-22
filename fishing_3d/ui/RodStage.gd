extends SubViewportContainer
## The rod in the hand laid out on a workbench, whole: blank and rings, reel,
## line, float, leader and hook, the game's own models at true size. The eye
## moves in on the part that is being looked at.

const Fidelity := preload("res://maps/Fidelity.gd")
const Props := preload("res://assets/Props.gd")
const HookRig := preload("res://assets/HookRig.gd")
const RodStand := preload("res://assets/RodStand.gd")
const BiteAlarm := preload("res://assets/BiteAlarm.gd")
const StrikeFloat := preload("res://assets/StrikeFloat.gd")
const Lure := preload("res://assets/SpinnerLure.gd")
const HookBait := preload("res://assets/HookBait.gd")
## It rests on the reel and the tip, the crank standing up.
const HIGH := .056
const LEAN := -.0200
## The float is drawn large on the water, to be seen; here it is its true size.
const FLOAT_SIZE := .5
const FLOAT_AT := Vector3(.255, .0245, -.66)
const HOOK_AT := Vector3(.265, .0015, -.245)
## By part: what the eye looks at, where it stands from there and how wide it sees.
const VIEWS := {
	&"all": [Vector3(.06, 0, -.66), Vector3(.62, 1.22, 1.10), 41.0],
	&"rod": [Vector3(.00, 0, -.72), Vector3(.42, .62, .80), 42.0],
	&"reel": [Vector3(-.050, .046, -.215), Vector3(.25, .36, .19), 40.0],
	&"line": [Vector3(.10, .01, -1.02), Vector3(.30, .58, .62), 40.0],
	&"leader": [Vector3(.262, 0, -.420), Vector3(.03, .60, .30), 53.0],
	&"hook": [HOOK_AT + Vector3(.004, 0, .008), Vector3(.020, .130, .070), 24.0],
	&"rig": [Vector3(.262, .01, -.625), Vector3(.10, .30, .26), 40.0],
	&"bait": [HOOK_AT + Vector3(.006, 0, .014), Vector3(.030, .150, .090), 28.0],
	&"alarm": [Vector3(-.015, .012, -2.045), Vector3(.10, .17, .19), 34.0],
}

## Made when first looked at.
var _view: SubViewport
var _eye: Camera3D
var _look := Vector3.ZERO
var _from := Vector3.ONE
var _wide := 40.0
var _part := &"all"
var _gear: Node3D
var _maker: Node3D
var _end: Node3D
var _leader: StandardMaterial3D
var _bell: Node3D
var _alarm: Node3D
var _made := []
var _worn := PackedFloat64Array()
## The catalogue's row for the fish used as bait.
var _minnow := 0
var _moving: Tween


func _init() -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE


## Built when first looked at; nothing is drawn while the page is shut.
func wake(catalog: Array = []) -> void:
	_minnow = maxi(0, catalog.find_custom(func(row: Dictionary) -> bool: return row.species_id == "mid_latitude_minnow"))
	if _view == null:
		_build()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func sleep() -> void:
	if _view != null: _view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func look(part: StringName, at_once := false) -> void:
	_part = part
	if not _made.is_empty(): show_rig(_made[0], _made[1], _made[2], _worn, _made[4])
	_aim(at_once)


func _aim(at_once := false) -> void:
	var view: Array = VIEWS.get(_part, VIEWS[&"all"])
	if _part == &"alarm" and _alarm != null and _alarm.visible:
		view = [_alarm.position + Vector3(0, .005, 0), Vector3(.12, .20, .30), 34.0]
	if _moving != null: _moving.kill()
	if at_once or not is_inside_tree():
		_look = view[0]
		_from = view[1]
		_wide = view[2]
		_place()
		return
	_moving = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_moving.tween_property(self, "_look", view[0], .55)
	_moving.tween_property(self, "_from", view[1], .55)
	_moving.tween_property(self, "_wide", view[2], .55)


func _process(_dt: float) -> void:
	if _moving != null and _moving.is_running(): _place()


func _place() -> void:
	if _eye == null: return
	_eye.position = _look + _from
	_eye.look_at_from_position(_eye.position, _look)
	_eye.fov = _wide


## What is on the rod now. worn: the parts' wear in TackleWear's order.
func show_rig(rig: String, hook: int, alarm: String, worn: PackedFloat64Array, bait: String) -> void:
	# Seen from afar the lines are drawn thicker, or they come out in dashes.
	var near_by := _part in [&"hook", &"bait"]
	_worn = worn
	var said := [rig, hook, alarm, snappedf(worn[2], .05), bait, near_by, _part == &"hook"]
	if said == _made or _gear == null: return
	_made = said
	if _end != null: _end.free()
	_end = Node3D.new()
	_view.add_child(_end)
	_leader = Props.finish("e2d6b4", .22, 0.0).duplicate()
	_leader.albedo_color = Color("e2d6b4").lerp(Color("8d7350"), smoothstep(.1, 1.0, worn[2]))
	var main: Material = Props.finish("d8c48f", .32, 0.0)
	var lure := rig == "lure"
	# Out of the last ring, where the thread along the rod ends.
	var tip: Vector3 = _gear.rod.transform * _gear.tip.position
	var near := HOOK_AT if not lure else Vector3(.24, .012, -.40)
	var lies := Vector3(sin(.14), 0, cos(.14))
	var flat := Vector3(0, -FLOAT_AT.y + .001, 0)
	if lure:
		_strand([tip, Vector3(.10, .001, -1.98), Vector3(.24, .001, -1.62), Vector3(.17, .001, -1.20), Vector3(.27, .001, -.78), near], .0008, main)
		var spoon := Lure.new()
		_end.add_child(spoon)
		spoon.position = near
		spoon.rotation = Vector3(0, PI + .3, PI * .5)
	else:
		var top := FLOAT_AT - lies * .203 * FLOAT_SIZE
		_strand([tip, Vector3(.10, .001, -1.98), Vector3(.25, .001, -1.62), Vector3(.17, .001, -1.22), top - lies * .10 + flat, top], .0008, main)
		var float_ := StrikeFloat.build()
		_end.add_child(float_)
		float_.position = FLOAT_AT
		float_.rotation = Vector3(-PI * .5, .14, 0)
		float_.scale = Vector3.ONE * FLOAT_SIZE
		var under := FLOAT_AT + lies * .102 * FLOAT_SIZE
		var way := [under, under + lies * .035 + flat, Vector3(.315, .001, -.50), Vector3(.300, .001, -.41), Vector3(.225, .001, -.40), Vector3(.215, .001, -.33), near]
		_strand(way, .00022 if near_by else .00055, _leader)
		# Pinched on by depth: more shot the deeper it is to sit.
		var lead: Material = Props.finish("5a5f63", .55, .55)
		for i in {"float_shallow": 1, "float": 2, "float_deep": 4, "bottom": 5}.get(rig, 2):
			var shot := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = .0042
			ball.height = .0076
			shot.mesh = ball
			shot.material_override = lead
			shot.position = _along(way, .24 + i * .045) + Vector3(0, .0030, 0)
			_end.add_child(shot)
		var barb := HookRig.build(hook)
		_end.add_child(barb)
		barb.position = near + Vector3(0, HookRig.SHAPE[hook][2] * .0005, 0)
		barb.rotation.y = .32
		if _part != &"hook":
			barb.add_child(HookBait.build(bait, hook, func(parent: Node3D) -> Node3D: return _gear.fish(parent, _minnow, 5.5)))
	_bell.visible = alarm == BiteAlarm.BELL
	_alarm.visible = alarm in [BiteAlarm.ALARM, BiteAlarm.WIRELESS]
	_alarm.get_meta("aerial").visible = alarm == BiteAlarm.WIRELESS
	if _part == &"alarm": _aim()


static func _along(points: Array, part: float) -> Vector3:
	var curve := _curve(points)
	return curve.sample_baked(curve.get_baked_length() * part, true)


static func _curve(points: Array) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = .006
	for i in points.size():
		var pull: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * .19
		curve.add_point(points[i], -pull, pull)
	return curve


func _strand(points: Array, thick: float, finish: Material) -> void:
	# A bend may not dip into the bench.
	Props.bar(_end, Array(_curve(points).get_baked_points()).map(func(at: Vector3) -> Vector3: return Vector3(at.x, maxf(at.y, thick), at.z)), thick, finish, 6)


func _build() -> void:
	_view = SubViewport.new()
	_eye = Camera3D.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.positional_shadow_atlas_size = 4096
	_view.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	_view.handle_input_locally = false
	add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("120d09")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfd8e6")
	env.ambient_light_energy = .34
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = .12
	env.ssao_intensity = 2.2
	var world := WorldEnvironment.new()
	world.environment = env
	_view.add_child(world)
	# A lamp over the bench on the left and the window's cool light behind.
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(-.85, 1.75, -.15)
	lamp.light_color = Color("ffdfb4")
	lamp.light_energy = 9.0
	lamp.light_size = .05
	lamp.spot_range = 5.0
	lamp.spot_angle = 58.0
	lamp.spot_attenuation = .7
	lamp.shadow_enabled = true
	lamp.shadow_bias = .012
	lamp.shadow_normal_bias = .4
	_view.add_child(lamp)
	lamp.look_at_from_position(lamp.position, Vector3(.12, 0, -.65))
	var window := DirectionalLight3D.new()
	window.rotation_degrees = Vector3(-34, 158, 0)
	window.light_color = Color("bcd2ff")
	window.light_energy = .55
	_view.add_child(window)
	var glint := ReflectionProbe.new()
	glint.size = Vector3(5, 3, 6)
	glint.interior = true
	glint.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	glint.position = Vector3(0, .6, -.6)
	_view.add_child(glint)
	var top := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(7, 8)
	top.mesh = sheet
	var wood := Fidelity.scan_material("rough_wood", 1.15, Color(.86, .70, .56))
	if wood != null:
		# Close to, the scan's grain again and finer, or the hook lies on a blur.
		wood.detail_enabled = true
		wood.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		wood.uv2_triplanar = true
		wood.uv2_world_triplanar = true
		wood.uv2_scale = Vector3.ONE * 9.3
		wood.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		wood.detail_albedo = wood.albedo_texture
		wood.detail_normal = wood.normal_texture
		var half := GradientTexture2D.new()
		half.gradient = Gradient.new()
		for i in 2: half.gradient.set_color(i, Color(.6, .6, .6))
		half.width = 4
		half.height = 4
		wood.detail_mask = half
	top.material_override = wood if wood != null else Props.finish("6b4a30", .8, 0.0)
	_view.add_child(top)
	_maker = load("res://maps/MapBase.gd").new()
	var held := Node3D.new()
	_view.add_child(held)
	_gear = load("res://Tackle.gd").new()
	_view.add_child(_gear)
	_gear.setup(_maker, held, true)
	_gear.update_gear(load("res://scripts/fishing/LaidCast.gd").new(), 0.0)
	_gear.rod.position = Vector3(0, HIGH, 0)
	_gear.rod.rotation = Vector3(LEAN, 0, -PI * .5)
	for mesh: GeometryInstance3D in held.find_children("*", "GeometryInstance3D", true, false):
		mesh.layers = 1
	_gear.bob.hide()
	_gear.line.hide()
	_bell = RodStand.bell()
	_gear.tip.add_child(_bell)
	_alarm = BiteAlarm.build(0)
	_view.add_child(_alarm)
	_alarm.position = Vector3(.10, .062, -.98)
	_view.add_child(_eye)
	_eye.near = .01
	_eye.current = true
	look(&"all", true)


func _exit_tree() -> void:
	if _maker != null: _maker.free()
	_maker = null
