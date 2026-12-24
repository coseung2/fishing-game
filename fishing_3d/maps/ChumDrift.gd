extends Node3D
## What the water shows of the chum (Chum): the ladles pattering down round the
## float, krill and crumbs sinking away down the tide, the fish that come to a
## band once it is at their depth, breaking the surface over it as it goes, the
## opaleye higher with every float kept in it, and the small fry milling at the
## feet while chum lies there. Nothing is written, and no bite is drawn here:
## its dice are its own. Lake ticks it with the play frame.
##
## Off the photoreal tier only what is told of the water is kept (schools),
## with nothing to draw.

const Chum := preload("res://scripts/fishing/Chum.gd")
const Fidelity := preload("res://maps/Fidelity.gd")
## Out of the water's mirror, like the other fish.
const UNSEEN := 2
const CLOUDS := 5
const KRILL := 80
const CRUMBS := 260
## Seconds after the float at which each ladle comes down.
const LADLES := [.25, .75, 1.3]
const LADLE_M := .55
## Fish: catalogue model, how many, metres long, how wide they mill.
const FEET := {"skin": "jaridom", "count": 36, "long": .120, "wide": 1.15}
const MIXED := {"skin": "jaridom", "count": 22, "long": .105, "wide": 1.30}
const RISEN := {"skin": "bengedom", "count": 9, "long": .30, "wide": 1.45}
const KINDS := {"feet": FEET, "mixed": MIXED, "risen": RISEN}
## How deep the opaleye keep: when they have only just come, and on top.
const DEEP := 2.6
const TOP := .42
const TINT := Vector3(1.0, 1.0, .94)
const WATER := Vector3(.0, .013, .040)
const SEE_M := 60.0

var game
## By name: {at: Vector3, shown (0 to 1), want, yaw, beat, nodes}.
var schools := {}
var _dice := RandomNumberGenerator.new()
var _clouds: Array[Dictionary] = []
var _falling: Array[Array] = []
var _cue := {"band": 0.0, "feet": 0.0}
var _clock := 0.0
## Where the band is that they feed on.
var _over := Vector2.ZERO
## Frames still to be drawn out of sight (arrive).
var _warm := 0
## Shapes made once: krill, crumb and one school's mesh to a kind of fish.
var _shapes := {}


func setup(lake) -> void:
	name = "ChumDrift"
	game = lake
	_dice.seed = 40517
	set_process(false)
	for id: String in ["feet", "mixed", "risen"]:
		schools[id] = {"at": Vector3(0, -DEEP, 0), "shown": 0.0, "want": 0.0, "yaw": _dice.randf() * TAU, "beat": 0.0, "nodes": []}


func tick(dt: float) -> void:
	if _warm > 0: return
	if not Chum.FLOWING.has(game.map_id):
		if visible: _put_away()
		return
	visible = true
	_clock += dt
	game.f.chum.tick(dt, Chum.flow(game.map_id, game.clock.minute), game.w)
	for one: Dictionary in game.f.chum.thrown: _pour(one)
	game.f.chum.thrown.clear()
	_sink(dt)
	_gather(dt)
	_stir(dt)


## Makes all of it as the place is reached and draws it for a few frames under
## the ground ahead (as Warmup does), so that no cast stops to wait for it.
func arrive() -> void:
	if not Fidelity.photoreal() or not Chum.FLOWING.has(game.map_id): return
	while _clouds.size() < CLOUDS: _clouds.append(_cloud())
	for id: String in schools:
		if schools[id].nodes.is_empty(): schools[id].nodes = [_school(KINDS[id])]
	var eye: Camera3D = game.p.eye
	var at := eye.global_position - eye.global_basis.z * Vector3(1, 0, 1) * 30.0
	at.y = -14.0
	visible = true
	for node: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false):
		node.position = at
		node.multimesh.visible_instance_count = -1
		node.set_instance_shader_parameter(&"centre", at)
		node.set_instance_shader_parameter(&"age", 3.0)
		node.visible = true
	_warm = 6
	set_process(true)


func _process(_dt: float) -> void:
	_warm -= 1
	if _warm > 0: return
	set_process(false)
	for node: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false): node.visible = false


func _put_away() -> void:
	visible = false
	_falling.clear()
	for cloud in _clouds: cloud.band = {}
	for id: String in schools: schools[id].shown = 0.0


# --- The chum itself -----------------------------------------------------------------

func _pour(one: Dictionary) -> void:
	for when: float in LADLES:
		var by := Vector2.from_angle(_dice.randf() * TAU) * sqrt(_dice.randf()) * LADLE_M
		for k in 2: _falling.append([when + .07 * k, one.at + by + Vector2.from_angle(_dice.randf() * TAU) * .16 * k])
	if not Fidelity.photoreal() or game.f.chum.bands.is_empty(): return
	var band: Dictionary = game.f.chum.bands[-1]
	for other in game.f.chum.bands:
		if other.feet == one.feet and other.at.distance_to(one.at) < band.at.distance_to(one.at): band = other
	if _clouds.size() < CLOUDS: _clouds.append(_cloud())
	var pick := _clouds[0]
	for cloud in _clouds:
		if cloud.band.is_empty() or (not pick.band.is_empty() and cloud.age > pick.age): pick = cloud
	var eye: Vector3 = game.p.position
	var from: Vector2 = Vector2(eye.x, eye.z) - one.at
	pick.merge({"band": band, "age": 0.0, "off": one.at - band.at, "from": from.normalized() * minf(from.length(), 7.0), "turn": _dice.randf() * TAU}, true)


func _cloud() -> Dictionary:
	const Krill := preload("res://assets/Krill.gd")
	if _shapes.is_empty(): _shapes = {"krill": Krill.mesh(), "crumb": Krill.crumb()}
	var nodes := []
	for part: Array in [[_shapes.krill, KRILL, 1.0], [_shapes.crumb, CRUMBS, 0.0]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = part[0]
		mm.instance_count = part[1]
		for i in mm.instance_count:
			var by := Vector2.from_angle(_dice.randf() * TAU) * pow(_dice.randf(), .6)
			var turn := Basis(Vector3(_dice.randf() - .5, _dice.randf() - .5, _dice.randf() - .5).normalized(), _dice.randf() * TAU)
			# Krill are much of a size; of crumbs there are a few clots and many specks.
			var size: float = _dice.randf_range(.75, 1.2) if part[2] > 0.0 else .22 + .9 * pow(_dice.randf(), 3.0)
			mm.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * size), Vector3(by.x, 0, by.y)))
			mm.set_instance_custom_data(i, Color(_dice.randf(), _dice.randf(), _dice.randf(), _dice.randf()))
		var look := ShaderMaterial.new()
		look.shader = preload("res://maps/photoreal/ChumGrain.gdshader")
		look.set_shader_parameter(&"water", WATER)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = look
		node.layers = UNSEEN
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3.ONE * -9.0, Vector3.ONE * 18.0)
		node.visible = false
		add_child(node)
		nodes.append(node)
	return {"nodes": nodes, "band": {}, "age": 0.0, "off": Vector2.ZERO, "from": Vector2.ZERO, "turn": 0.0}


func _sink(dt: float) -> void:
	for one in _falling: one[0] -= dt
	while not _falling.is_empty() and _falling[0][0] <= 0.0: _break(_falling.pop_front()[1], _dice.randf_range(.09, .15), .3)
	for cloud in _clouds:
		cloud.age += dt
		if cloud.band.is_empty() or cloud.age > 42.0: cloud.band = {}
		for node: MultiMeshInstance3D in cloud.nodes:
			node.visible = not cloud.band.is_empty()
			if not node.visible: continue
			var at: Vector2 = cloud.band.at + cloud.off
			node.transform = Transform3D(Basis(Vector3.UP, cloud.turn), Vector3(at.x, game.w.swell_at(at.x, at.y), at.y))
			node.set_instance_shader_parameter(&"centre", node.position)
			node.set_instance_shader_parameter(&"age", cloud.age)
			node.set_instance_shader_parameter(&"from", cloud.from)
			node.set_instance_shader_parameter(&"bed", maxf(.3, -float(game.w.height(at.x, at.y))))


# --- The fish that come to it -----------------------------------------------------------

## Where the fish are: at the strongest band that is at their depth, and at the
## feet while chum lies there.
func _gather(dt: float) -> void:
	var band := {}
	var feet := {}
	for one in game.f.chum.bands:
		if one.feet:
			if feet.is_empty() or one.strength > feet.strength: feet = one
		elif Chum.in_layer(one) and not Chum.too_much(one) and (band.is_empty() or one.strength > band.strength): band = one
	if not band.is_empty(): _over = band.at
	var held: float = 0.0 if band.is_empty() else game.f.chum.feet_held(Vector3(band.at.x, 0, band.at.y))
	_lead("feet", feet, 0.0 if feet.is_empty() else clampf(feet.strength / Chum.FEED_ADD, .3, 1.0), .40, dt)
	_lead("mixed", band, 0.0 if band.is_empty() else clampf(.35 + band.strength, 0.0, 1.0) * (1.0 - .85 * held), .75, dt)
	var up: float = 0.0 if band.is_empty() else Chum.risen({"kind": "band", "over": false, "strength": band.strength})
	_lead("risen", band, 0.0 if band.is_empty() else lerpf(.35, 1.0, up), lerpf(DEEP, TOP, up), dt)


func _lead(id: String, to: Dictionary, want: float, deep: float, dt: float) -> void:
	var s: Dictionary = schools[id]
	s.want = want
	var was: float = s.shown
	s.shown = move_toward(was, want, dt * .16)
	if not to.is_empty():
		var bed: float = -float(game.w.height(to.at.x, to.at.y))
		var goal := Vector3(to.at.x, -minf(deep, maxf(.25, bed - .35)), to.at.y)
		# The first of them come up from below; later they swim after it.
		if was <= .001: s.at = Vector3(goal.x, minf(goal.y - 1.6, -DEEP), goal.z)
		s.at = s.at.move_toward(goal, dt * (.35 if was < .3 else 1.4))
	elif s.shown > 0.0: s.at.y -= dt * .4
	s.yaw = fposmod(s.yaw + dt * .55 * (1.0 if id != "feet" else -.8), TAU)
	s.beat += dt * 9.0
	if not Fidelity.photoreal(): return
	if s.shown <= 0.0 and s.nodes.is_empty(): return
	if s.nodes.is_empty(): s.nodes = [_school(KINDS[id])]
	for node: MultiMeshInstance3D in s.nodes:
		node.visible = s.shown > 0.0
		node.multimesh.visible_instance_count = ceili(s.shown * node.multimesh.instance_count)
		node.transform = Transform3D(Basis(Vector3.UP, s.yaw), s.at)
		node.set_instance_shader_parameter(&"centre", s.at)
		node.set_instance_shader_parameter(&"beat", fposmod(s.beat, TAU * 100.0))
		node.set_instance_shader_parameter(&"spread", 1.0 + .16 * sin(_clock * .5 + s.yaw))
		node.set_instance_shader_parameter(&"curve", .0)
		# Feeding, no two of them head the same way.
		node.set_instance_shader_parameter(&"fear", 1.0 if id != "risen" else .8)


## A school of the catch's own model, body and fins.
func _school(kind: Dictionary) -> MultiMeshInstance3D:
	if not _shapes.has(kind.skin): _shapes[kind.skin] = _fish(kind.skin)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _shapes[kind.skin]
	mm.instance_count = kind.count
	for i in mm.instance_count:
		var by: Vector2 = Vector2.from_angle(_dice.randf() * TAU) * pow(_dice.randf(), .55) * kind.wide
		var size: float = kind.long * _dice.randf_range(.78, 1.22)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(by.x, _dice.randf_range(-.22, .14), by.y)))
		mm.set_instance_custom_data(i, Color(_dice.randf(), _dice.randf(), .10 + .14 * _dice.randf(), _dice.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.layers = UNSEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -5.0, Vector3.ONE * 10.0)
	add_child(node)
	return node


func _fish(skin: String) -> ArrayMesh:
	var scene: Node = load("res://catch/models/%s.glb" % skin).instantiate()
	var mesh := ArrayMesh.new()
	for part: String in ["Body", "Fins"]:
		var from: MeshInstance3D = scene.find_child(part, true, false)
		if from == null: continue
		var arrays := from.mesh.surface_get_arrays(0)
		var steps := ImporterMesh.new()
		steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		steps.generate_lods(60.0, 60.0, [])
		if steps.get_surface_lod_count(0) > 1: arrays[Mesh.ARRAY_INDEX] = steps.get_surface_lod_indices(0, mini(1, steps.get_surface_lod_count(0) - 1))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var look := ShaderMaterial.new()
		look.shader = load("res://maps/photoreal/Shoal.gdshader")
		look.set_shader_parameter(&"skin", load("res://catch/models/%s%s" % [skin, "_fins.webp" if part == "Fins" else "_body.webp"]))
		look.set_shader_parameter(&"fins", 1.0 if part == "Fins" else 0.0)
		look.set_shader_parameter(&"tint", TINT)
		look.set_shader_parameter(&"water", WATER)
		look.set_shader_parameter(&"haze", .55)
		look.set_shader_parameter(&"wag", .07)
		look.set_shader_parameter(&"cruise", .14)
		mesh.surface_set_material(mesh.get_surface_count() - 1, look)
	scene.free()
	return mesh


# --- What breaks the surface ----------------------------------------------------------------

## Over a band at the fish's depth the water is broken now and then, oftener
## and harder the more have come; at the feet the fry dimple it. A band that is
## still sinking, or too rich, shows nothing. This is what the next cast is
## aimed by, so it is where the band is and not where its fish lag behind it,
## and strong enough to be made out twenty metres off.
func _stir(dt: float) -> void:
	for id: String in _cue: _cue[id] -= dt
	var band: Dictionary = schools.mixed
	if _cue.band <= 0.0 and (band.want > 0.0 or schools.risen.want > 0.0):
		var up := smoothstep(DEEP, TOP, -schools.risen.at.y) * float(schools.risen.shown)
		_cue.band = _dice.randf_range(.9, 2.2) * lerpf(1.0, .7, up)
		var by := Vector2.from_angle(_dice.randf() * TAU) * sqrt(_dice.randf()) * 1.3
		var great: bool = _dice.randf() < up * .5
		_break(_over + by, _dice.randf_range(.42, .60) if great else _dice.randf_range(.24, .36), .6 if great else .45)
	if _cue.feet <= 0.0 and schools.feet.shown > .25:
		_cue.feet = _dice.randf_range(1.6, 4.5)
		_break(Vector2(schools.feet.at.x, schools.feet.at.z) + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf() * 1.1, _dice.randf_range(.07, .12), .18)


## A little water thrown up at p. The shoals of the place are not to bolt from
## what feeds beside them, so it is not told to them (MapBase.splashed).
func _break(p: Vector2, force: float, share: float) -> void:
	var w = game.w
	if Vector2(game.p.position.x, game.p.position.z).distance_to(p) > SEE_M or float(w.height(p.x, p.y)) > -.12: return
	w.set_block_signals(true)
	w.splash_burst(Vector3(p.x, w.swell_at(p.x, p.y), p.y), force, share)
	w.set_block_signals(false)
