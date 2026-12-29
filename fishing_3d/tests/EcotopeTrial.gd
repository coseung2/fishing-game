extends "res://tools/CheckedTree.gd"
## CI: (?m)^EcotopeTrial checks=[1-9]\d* failures=0$
## Pure habitat rules. No asset load, viewport, live clock, map RNG, or user save.
const Eco := preload("res://maps/photoreal/Ecotope.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	var rule := {"weight": 0.8, "height_m": [1.0, 4.0, 2.0], "slope_deg": [0.0, 10.0, 4.0]}
	for test in [[-1.0, 0.0], [0.0, 0.4], [1.0, 0.8], [4.0, 0.8], [5.0, 0.4], [6.0, 0.0]]:
		_check(is_equal_approx(Eco.density(rule, {"height_m": test[0], "slope_deg": 8}), test[1]), "band %s" % test[0])
	_check(is_equal_approx(Eco.density(rule, {"height_m": 0.0, "slope_deg": 12.0}), 0.2), "multiply fades")
	for axis in Eco.AXES:
		var brush := {}
		brush[axis] = [1.0, 2.0, 0.0]
		_check(Eco.density(brush, {}) == 0.0, "required %s" % axis)
		for sample_and_mass in [[0.99, 0.0], [1.0, 1.0], [2.0, 1.0], [2.01, 0.0]]:
			var point := {}
			point[axis] = sample_and_mass[0]
			_check(Eco.density(brush, point) == sample_and_mass[1], "hard edge %s" % axis)
	_check(Eco.density({"height_m": [2.0, 1.0, 1.0]}, {"height_m": 1.0}) == 0.0, "reversed band")
	_check(Eco.density({"height_m": [1.0, 2.0, 1.0]}, {"height_m": NAN}) == 0.0, "no NaN")
	var canopy := {"parent_weight": 1.0, "cluster_weight": 0.5}
	_check(Eco.density(canopy, {"cluster": 1.0}) == 0.0, "missing canopy")
	_check(Eco.density(canopy, {"parent_density": 1.0}) == 0.0, "missing cluster")
	_check(Eco.density(canopy, {"parent_density": 0.0, "cluster": 1.0}) == 0.0, "clearing")
	_check(is_equal_approx(Eco.density(canopy, {"parent_density": 0.4, "cluster": 0.5}), 0.3), "parent to ground")
	var local := RandomNumberGenerator.new()
	var control := RandomNumberGenerator.new()
	local.seed = 13579
	control.seed = local.seed
	seed(8181)
	var next_global := randi()
	seed(8181)
	for i in 48:
		var p := float(i % 3) / 2.0
		var draw := control.randf()
		_check(Eco.accepts({"weight": p}, {}, local) == (p >= 1.0 or draw < p), "trial draw %d" % i)
	_check(local.state == control.state, "one local draw per call")
	for boundary in [-16.0, -8.0, 0.0, 8.0]:
		var left := Eco.cluster_at(Vector2(boundary - 0.001, -3.0), 7, 8.0)
		var right := Eco.cluster_at(Vector2(boundary + 0.001, -3.0), 7, 8.0)
		_check(absf(left - right) < 0.001, "continuous across lattice")
	var difference := 0.0
	for j in range(-9, 10):
		var xz := Vector2(j * 1.7, j * 0.9)
		var a := Eco.cluster_at(xz, 33, 7.0)
		_check(a >= 0.0 and a <= 1.0 and a == Eco.cluster_at(xz, 33, 7.0), "repeatable bounded cluster")
		difference += absf(a - Eco.cluster_at(xz, 34, 7.0))
	_check(difference > 0.5, "different salt produces different pattern")
	_check(randi() == next_global, "no consumption of global RNG")
	print("EcotopeTrial checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
