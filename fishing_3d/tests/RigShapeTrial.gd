extends "res://tools/CheckedTree.gd"
## CI: (?m)^RIG_SHAPE_TRIAL: [1-9]\d* checks, 0 failures$
## The table every part of the rigs reads: each rig is in it, throws further
## with more power, and only float rigs carry a float.
const Shape := preload("res://scripts/fishing/RigShape.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Floats := preload("res://assets/floats/Floats.gd")
const Sinker := preload("res://assets/floats/Sinker.gd")
const HOME := "sanbit_reservoir"
var checks := 0
var failures := 0

func ck(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("RIG_SHAPE: " + what)

func _initialize() -> void:
	for rig: String in Rigs.ORDER:
		ck(Shape.RIGS.has(rig), rig + " is in the table")
		var before := -1.0
		for step in 14:
			var far := Shape.reach(rig, step * .1)
			ck(far >= before, "%s goes no shorter with more power" % rig)
			before = far
		var row := Shape.of(rig)
		ck(is_equal_approx(Shape.reach(rig, 0.0), row.near), rig + " near")
		ck(is_equal_approx(Shape.reach(rig, 1.0), row.far), rig + " far")
		ck(is_equal_approx(Shape.reach(rig, 1.3), row.far + row.past), rig + " past")
		ck((Shape.kind(rig, HOME) == Shape.FLOAT) == (rig not in ["bottom", "lure"]), rig + " float or none")
	ck(Shape.reach("bottom", 1.0) > Shape.reach("lure", 1.0) and Shape.reach("lure", 1.0) > Shape.reach("float", 1.0), "weight, lure, float")
	ck(Shape.kind("bottom", "") == Shape.FLOAT and Shape.kind("lure", "") == Shape.LURE, "a trial's own water as before")
	for place: String in load("res://maps/MapCatalog.gd").ids():
		ck(Shape.kind("bottom", place) == Shape.WEIGHT and Shape.kind("float", place) == Shape.FLOAT, place + " has the weight and the float")
		ck((Shape.of("float", place).model == &"hole") == (place in Shape.SALT), place + " has its own water's float")
	ck(Shape.sits("float", "jeju_rocks").x + Shape.sits("float", "jeju_rocks").y < Floats.top_at(&"hole") and Shape.sits("float", "fuji_lake") == Vector2(.03, .033), "the sea float lies on the water, the others as before")
	ck(Shape.of("bottom", "jeju_rocks") == Shape.RIGS.bottom and Shape.of("wakasagi", "jeju_rocks") == Shape.RIGS.wakasagi, "the sea changes the float only")
	_models()
	print("RIG_SHAPE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every model the table names is there and true to its size.
func _models() -> void:
	for rig: String in Shape.RIGS:
		if Shape.RIGS[rig].kind == Shape.FLOAT: ck(Floats.SPECS.has(Shape.RIGS[rig].model), rig + " has its float")
	for model: StringName in Floats.SPECS:
		var made := Floats.build(model)
		var box := made.mesh.get_aabb()
		ck(absf(box.end.y - Floats.top_at(model)) < .0005, "%s antenna tip" % model)
		ck(absf(box.position.y - Floats.tie_at(model)) < .0005, "%s eye" % model)
		ck(absf(box.size.x - Floats.SPECS[model].body) < .0005, "%s body width" % model)
		made.free()
	var weight := Sinker.build(Shape.of("bottom").model)
	var drop: AABB = (weight.get_node("Body") as MeshInstance3D).mesh.get_aabb()
	ck(absf(drop.size.y - .037) < .0005 and absf(drop.size.x - .023) < .0005, "the weight is 23 by 37 mm")
	ck(drop.end.y < 0.0, "the weight hangs under its ring")
	weight.free()
