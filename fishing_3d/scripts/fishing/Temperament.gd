extends RefCounted
## Path-independent fish temperament from one catalog row and its weight (kg).
## The classic Technique fight and the Rust line-out/drag path both read these
## values instead of each keeping their own species order.
##
## Returns:
##   personality: quick / dash / bottom / unpredictable / steady
##   weights:     {run, side, dive, rest} shares; each > 0 and sum 1. Technique
##                picks its pulls among run, side and dive alone, since a rest
##                always follows one; there `rest` only makes the rests longer.
##   durations:   {run, side, dive, rest} Vector2 seconds ranges, within 0.9..4.0
##   endurance:   0..1 how hard the fish keeps a run going
##   turn_rate:   0..1 how readily it swings to another direction

const ACTIONS := ["run", "side", "dive", "rest"]
const MIN_SECONDS := 0.9
const MAX_SECONDS := 4.0

const BASE_WEIGHTS := {
	"quick": {"run": 0.18, "side": 0.52, "dive": 0.14, "rest": 0.16},
	"dash": {"run": 0.49, "side": 0.16, "dive": 0.15, "rest": 0.20},
	"bottom": {"run": 0.14, "side": 0.12, "dive": 0.54, "rest": 0.20},
	"unpredictable": {"run": 0.28, "side": 0.27, "dive": 0.27, "rest": 0.18},
	"steady": {"run": 0.28, "side": 0.30, "dive": 0.26, "rest": 0.16},
}

const BASE_DURATIONS := {
	"quick": {"run": Vector2(1.0, 1.6), "side": Vector2(0.9, 1.4), "dive": Vector2(1.0, 1.5), "rest": Vector2(1.1, 1.5)},
	"dash": {"run": Vector2(2.3, 3.3), "side": Vector2(1.4, 2.0), "dive": Vector2(1.8, 2.5), "rest": Vector2(2.1, 2.7)},
	"bottom": {"run": Vector2(1.6, 2.4), "side": Vector2(1.2, 1.8), "dive": Vector2(2.8, 4.0), "rest": Vector2(1.6, 2.2)},
	"unpredictable": {"run": Vector2(1.0, 3.6), "side": Vector2(0.9, 3.2), "dive": Vector2(1.0, 3.8), "rest": Vector2(1.2, 2.6)},
	"steady": {"run": Vector2(1.6, 2.4), "side": Vector2(1.4, 2.1), "dive": Vector2(1.6, 2.4), "rest": Vector2(1.4, 1.9)},
}

const BASE_ENDURANCE := {
	"quick": 0.28,
	"dash": 0.86,
	"bottom": 0.42,
	"unpredictable": 0.55,
	"steady": 0.50,
}

const BASE_TURN := {
	"quick": 0.86,
	"dash": 0.30,
	"bottom": 0.40,
	"unpredictable": 0.72,
	"steady": 0.45,
}


static func _number(row: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = row.get(key, fallback)
	if not (value is float or value is int):
		return fallback
	var number := float(value)
	return number if is_finite(number) else fallback


static func personality_of(row: Dictionary) -> String:
	var pattern := str(row.get("pattern", "steady"))
	var speed := _number(row, "speed", 1.0)
	var nominal := _number(row, "nominal_cm", 20.0)
	var stout := _number(row, "stout", 1.0)
	var body := str(row.get("body_group", ""))
	if pattern == "pattern_shift":
		return "unpredictable"
	if pattern == "dash":
		return "dash"
	if pattern == "dive" or body == "catfish_like" or (stout >= 1.1 and nominal >= 16.0):
		return "bottom"
	if nominal <= 20.0 and speed >= 0.9:
		return "quick"
	return "steady"


static func of(row: Dictionary, weight_kg: float = 0.0) -> Dictionary:
	var kind := personality_of(row)
	var speed := _number(row, "speed", 1.0)
	var difficulty := _number(row, "difficulty", 24.0)
	var stout := _number(row, "stout", 1.0)
	var nominal := _number(row, "nominal_cm", 20.0)
	var weight := maxf(0.0, weight_kg if is_finite(weight_kg) else 0.0)

	var base: Dictionary = BASE_WEIGHTS[kind]
	var run := float(base.run)
	var side := float(base.side)
	var dive := float(base.dive)
	var rest := float(base.rest)
	match kind:
		"quick":
			side += clampf((speed - 0.9) * 0.5, 0.0, 0.18)
			run += clampf((difficulty - 20.0) * 0.002, 0.0, 0.08)
		"dash":
			run += clampf((speed - 1.0) * 0.35, 0.0, 0.15)
			dive += clampf((difficulty - 40.0) * 0.002, 0.0, 0.08)
		"bottom":
			dive += clampf((stout - 1.0) * 0.9, 0.0, 0.30) + clampf((difficulty - 40.0) * 0.002, 0.0, 0.08)
			rest += clampf((nominal - 30.0) * 0.002, 0.0, 0.08)
		"unpredictable":
			run += clampf((speed - 1.0) * 0.2, -0.08, 0.10)
			dive += clampf((difficulty - 50.0) * 0.002, 0.0, 0.08)
		_:
			side += clampf((speed - 0.9) * 0.2, 0.0, 0.10)
			run += clampf((nominal - 30.0) * 0.0015, 0.0, 0.08)
			dive += clampf((difficulty - 30.0) * 0.002 + (stout - 1.0) * 0.4, 0.0, 0.10)
	run = maxf(0.02, run)
	side = maxf(0.02, side)
	dive = maxf(0.02, dive)
	rest = maxf(0.02, rest)
	var weight_total := run + side + dive + rest
	run /= weight_total
	side /= weight_total
	dive /= weight_total
	rest = 1.0 - run - side - dive
	if rest < 0.02:
		rest = 0.02

	var source: Dictionary = BASE_DURATIONS[kind]
	var tempo := clampf(1.0 - (speed - 1.0) * 0.16, 0.84, 1.14)
	var bulk := clampf(1.0 + (difficulty - 50.0) * 0.0015 + (stout - 1.0) * 0.12, 0.88, 1.15)
	var durations := {}
	for action: String in ACTIONS:
		var span: Vector2 = source[action]
		var scale: float = tempo if action in ["run", "side"] else bulk
		var low := clampf(span.x * scale, MIN_SECONDS, MAX_SECONDS)
		var high := clampf(span.y * scale, MIN_SECONDS, MAX_SECONDS)
		if high < low:
			high = low
		durations[action] = Vector2(low, high)

	var endurance := float(BASE_ENDURANCE[kind])
	endurance += (speed - 1.0) * 0.25
	endurance += (difficulty - 50.0) * 0.002
	endurance += (stout - 1.0) * 0.15
	endurance += clampf(weight / 4.0, 0.0, 1.0) * 0.15
	endurance = clampf(endurance, 0.0, 1.0)

	var turn := float(BASE_TURN[kind])
	turn += (speed - 1.0) * 0.25
	turn -= clampf((nominal - 20.0) / 150.0, -0.15, 0.25)
	turn -= clampf(weight / 4.0, 0.0, 1.0) * 0.08
	turn = clampf(turn, 0.0, 1.0)

	return {
		"personality": kind,
		"weights": {"run": run, "side": side, "dive": dive, "rest": rest},
		"durations": durations,
		"endurance": endurance,
		"turn_rate": turn,
	}
