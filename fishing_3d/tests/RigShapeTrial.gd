extends "res://tools/CheckedTree.gd"
## CI: (?m)^RIG_SHAPE_TRIAL: [1-9]\d* checks, 0 failures$
## The table every part of the rigs reads: each rig is in it, throws further
## with more power, and only float rigs carry a float.
const Shape := preload("res://scripts/fishing/RigShape.gd")
const Rigs := preload("res://scripts/fishing/Rigs.gd")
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
	ck(Shape.kind("bottom", "fuji_lake") == Shape.FLOAT and Shape.kind("lure", "fuji_lake") == Shape.LURE, "elsewhere as before")
	print("RIG_SHAPE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
