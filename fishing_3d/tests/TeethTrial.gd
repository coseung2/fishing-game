extends "res://tools/CheckedTree.gd"
## CI: (?m)^TEETH_TRIAL: [1-9]\d* checks, 0 failures$
## Pure tooth and wire-leader rules (docs/place-purpose/amazon_blackwater.md
## 4.2, 4.3): which species and places, the starting over 1.4 and cap 3.4,
## wire stops teeth and cuts other bites to 0.8, the wait factor from the lost
## share, and the frayed-end amount. No scene, save or catalog change.
const Teeth := preload("res://scripts/fishing/Teeth.gd")
const Hooks := preload("res://scripts/fishing/Hooks.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")

class MapWithTeeth extends RefCounted:
	func teeth_enabled() -> bool:
		return true
class MapWithout extends RefCounted:
	pass

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TEETH_FAIL: " + name)


func _run() -> void:
	_check(Teeth.TOOTHED.size() == 5 and Teeth.toothed("red_piranha") and Teeth.toothed("black_piranha") and Teeth.toothed("payara") and Teeth.toothed("aimara") and Teeth.toothed("samchi"), "the five toothed species")
	_check(not Teeth.toothed("peacock_bass") and not Teeth.toothed("tambaqui") and not Teeth.toothed("redtail_catfish"), "other fish are not toothed")
	_check(Teeth.enabled_place("amazon_blackwater") and not Teeth.enabled_place("sanbit_reservoir") and not Teeth.enabled_place("casimbu_riffle") and not Teeth.enabled_place("open_sea"), "only the blackwater enables the rule so far")
	_check(Teeth.enabled_map(MapWithTeeth.new()) and not Teeth.enabled_map(MapWithout.new()) and not Teeth.enabled_map(null), "a map can opt in explicitly and is off otherwise")

	# The minimum over is 1.4, so a light piranha still frays 2.0 x 1.4 = 2.8;
	# heavier fish rise towards the 3.4 cap (6.8 a second).
	_check(is_equal_approx(Teeth.over(5, 0.3), 1.4) and is_equal_approx(Teeth.fray_rate(true, "red_piranha", 5, 0.3, false), 2.8), "light red piranha starts at over 1.4, x2.8")
	var aimara_over := maxf(1.4, Hooks.outmatched(5, 2.6))
	_check(is_equal_approx(Teeth.fray_rate(true, "aimara", 5, 2.6, false), 2.0 * minf(3.4, aimara_over)), "a 2.6 kg aimara on the first leader uses its weight over")
	_check(is_equal_approx(Teeth.fray_rate(true, "payara", 5, 80.0, false), 2.0 * 3.4), "over 3.4 is capped at 6.8 a second")
	_check(Teeth.fray_rate(true, "red_piranha", 5, 0.3, true) == 0.0 and Teeth.fray_rate(true, "peacock_bass", 5, 1.4, false) == 0.0 and Teeth.fray_rate(false, "red_piranha", 5, 0.3, false) == 0.0, "wire, non-toothed fish and disabled maps do not fray")
	_check(is_equal_approx(Teeth.fray_rate(true, "samchi", 9, 5.0, false), 2.0 * minf(3.4, maxf(1.4, Hooks.outmatched(9, 5.0)))), "samchi is in the pure species set for a later sea rule")

	# Wire: toothed fish keep their share, others bite 0.8; off maps are 1.
	_check(is_equal_approx(Teeth.bite_scale(true, "red_piranha", true), 1.0) and is_equal_approx(Teeth.bite_scale(true, "peacock_bass", true), 0.8), "wire cuts only non-toothed fish to 0.8")
	_check(is_equal_approx(Teeth.bite_scale(true, "peacock_bass", false), 1.0) and is_equal_approx(Teeth.bite_scale(false, "peacock_bass", true), 1.0), "no wire or no rule leaves the bite as it was")
	var traits: Dictionary = Teeth.bite_traits(_catalog())
	_check(is_equal_approx(float(traits.red_piranha.wire.on), 1.0) and is_equal_approx(float(traits.peacock_bass.wire.on), 0.8), "the BiteModel trait table has the wire condition")

	# The blackwater's own weights: 11 of 35 are toothed. Reducing the other
	# 24 to 0.8 leaves 30.2, lifts the toothed share to 36.4% and stretches
	# the wait by 35 / 30.2 = 1.159.
	var catalog := _catalog()
	var weights: Array = MapCatalog.NEGRO
	var before := []
	var after := []
	var toothed_before := 0.0
	var toothed_after := 0.0
	var total_before := 0.0
	var total_after := 0.0
	for i in catalog.size():
		var w := float(weights[i]) if i < weights.size() else 0.0
		var id := str(catalog[i].get("species_id", ""))
		var scaled := w * Teeth.bite_scale(true, id, true)
		before.append(w)
		after.append(scaled)
		total_before += w
		total_after += scaled
		if Teeth.toothed(id):
			toothed_before += w
			toothed_after += scaled
	_check(is_equal_approx(total_before, 35.0) and is_equal_approx(toothed_before / total_before, 11.0 / 35.0), "the blackwater has 11 of 35 toothed weight")
	_check(absf(Teeth.wait_factor(before, after) - 35.0 / 30.2) < .0001, "the wait factor is sum before over sum after")
	_check(absf(toothed_after / total_after - .36424) < .0005, "the wire lifts the toothed share to about 36.4%")
	_check(Teeth.wait_factor([], []) == 1.0 and Teeth.wait_factor([1.0], [0.0]) == 1.0, "nothing to wait for is no stretch")

	# The visual amount: none without the tooth cause; at least 35% as soon
	# as it starts, rising with the loss and capped at 1.
	_check(Teeth.fray_amount({}) == 0.0 and Teeth.fray_amount({"fray_from": "heavy", "leader_new": 111.0, "leader": 80.0}) == 0.0, "other leader wear leaves the tooth-marked end off")
	var fresh := Teeth.fray_amount({"fray_from": "teeth", "leader_new": 111.0, "leader": 111.0})
	var half := Teeth.fray_amount({"fray_from": "teeth", "leader_new": 111.0, "leader": 90.0})
	var spent := Teeth.fray_amount({"fray_from": "teeth", "leader_new": 111.0, "leader": 70.0})
	_check(is_equal_approx(fresh, .35) and half > fresh and half < 1.0 and is_equal_approx(spent, 1.0), "the frayed end grows %0.2f -> %0.2f -> %0.2f" % [fresh, half, spent])
	print("TEETH_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _catalog() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	return data if data is Array else []
