extends RefCounted
## Pure adapter from catalog temperament to Rust's five action preferences.
## Actual stamina/force/endurance remain owned by Rust, not this mapping.
const Model := preload("res://scripts/fishing/Temperament.gd")
const LEGACY_SPECIES := ["crucian_carp", "mid_latitude_carp", "largemouth_bass"]
const ACTIONS := ["run", "side", "dive", "rest"]
const EPS := 0.000001

static func neutral() -> PackedFloat64Array:
	return PackedFloat64Array([1.0, 1.0, 1.0, 1.0, 1.0])

static func _valid_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))

## The row must be the authoritative row already selected by Angling. Older
## callers without that row, malformed rows and mismatched IDs stay neutral.
static func preferences(species: String, row: Dictionary, mass: float) -> PackedFloat64Array:
	if species in LEGACY_SPECIES or species.is_empty() or row.get("species_id", "") != species or not is_finite(mass) or mass <= 0.0:
		return neutral()
	for key in ["speed", "difficulty", "nominal_cm"]:
		if not row.has(key) or not _valid_number(row[key]) or float(row[key]) < 0.0:
			return neutral()
	if float(row.nominal_cm) <= 0.0 or (row.has("stout") and (not _valid_number(row.stout) or float(row.stout) <= 0.0)):
		return neutral()
	if not row.get("pattern", null) is String or not row.get("body_group", null) is String:
		return neutral()
	var actual := Model.of(row, mass)
	# Rust already derives size/endurance from mass and thrust. Use only the
	# catalog residual for the endurance and turn weighting, not mass twice.
	var catalog := Model.of(row, 0.0)
	var weights := PackedFloat64Array()
	var durations := PackedFloat64Array()
	for key in ACTIONS:
		weights.append(float(actual.weights[key]))
		var span: Vector2 = actual.durations[key]
		durations.append((float(span.x) + float(span.y)) * 0.5)
	return _map(weights, durations, float(catalog.endurance), float(catalog.turn_rate))

## Occupancy, in native ABI order Run, Turn, Dive, Rest, Shake. The side
## action is distributed between lateral turn and shake before normalization.
static func _target(weights: PackedFloat64Array, durations: PackedFloat64Array, endurance: float, turn_rate: float) -> PackedFloat64Array:
	if weights.size() != 4 or durations.size() != 4 or not is_finite(endurance) or not is_finite(turn_rate) or endurance < 0.0 or endurance > 1.0 or turn_rate < 0.0 or turn_rate > 1.0:
		return PackedFloat64Array()
	var occupancy := PackedFloat64Array()
	for i in 4:
		if not is_finite(weights[i]) or not is_finite(durations[i]) or weights[i] <= 0.0 or durations[i] <= 0.0:
			return PackedFloat64Array()
		occupancy.append(weights[i] * durations[i])
	var z := 0.15 + 0.5 * turn_rate
	var g := exp(0.4 * (endurance - 0.5))
	var q := PackedFloat64Array([occupancy[0] * g, occupancy[1] * (1.0 - z), occupancy[2] * g, occupancy[3] / g, occupancy[1] * z])
	var total := 0.0
	for value in q:
		total += value
	if not is_finite(total) or total <= 0.0:
		return PackedFloat64Array()
	for i in q.size():
		q[i] /= total
	return q

static func _map(weights: PackedFloat64Array, durations: PackedFloat64Array, endurance: float, turn_rate: float) -> PackedFloat64Array:
	var q := _target(weights, durations, endurance, turn_rate)
	if q.size() != 5:
		return neutral()
	# Fixed steady reference, not a live catalog row/dynamic average.
	var q0 := _target(PackedFloat64Array([0.28, 0.30, 0.26, 0.16]), PackedFloat64Array([2.0, 1.75, 2.0, 1.65]), 0.5, 0.45)
	var logs := PackedFloat64Array()
	var mean := 0.0
	for i in 5:
		var value := log(maxf(q[i], EPS) / q0[i])
		logs.append(value)
		mean += value / 5.0
	var out := PackedFloat64Array()
	for value in logs:
		out.append(clampf(1.0 + (0.35 / 0.8) * 0.7 * (value - mean), 0.35, 1.65))
	return out
