extends Node
## The air of the picture in the water: the place's own, without the soft
## shading of nooks (SSAO, SSIL) and without bloom. None of it is seen in
## rippled water, and it was reckoned again for the mirror in every frame.
## The hour changes the place's air, so the copy is brought up to it often.

const LEFT_OUT := ["ssao_enabled", "ssil_enabled", "glow_enabled"]
const EVERY := 10

var _from: Environment
var _to: Environment
var _names := PackedStringArray()
var _frame := 0


static func give(place: Node, mirror: Camera3D) -> Node:
	for world: WorldEnvironment in place.find_children("*", "WorldEnvironment", true, false):
		if world.environment == null: continue
		var air = new()
		air.name = "MirrorAir"
		air._from = world.environment
		air._to = world.environment.duplicate()
		for name: String in LEFT_OUT: air._to.set(name, false)
		for one: Dictionary in air._from.get_property_list():
			if one.usage & PROPERTY_USAGE_STORAGE and one.type != TYPE_NIL and one.name not in LEFT_OUT + ["script", "resource_name", "resource_path", "resource_local_to_scene"]:
				air._names.append(one.name)
		mirror.environment = air._to
		place.add_child(air)
		return air
	return null


func _process(_dt: float) -> void:
	_frame += 1
	if _frame % EVERY == 0: bring_up()


func bring_up() -> void:
	for name in _names:
		var now: Variant = _from.get(name)
		if _to.get(name) != now: _to.set(name, now)
