extends RefCounted
## Which species takes the bait on one cast. Every bite input meets here, so
## later rigs, time of day, weather and spots each add one factor instead of
## another branch in Angling.
##
## odds() gives one weight per catalog row:
##   place share x 2 when the bait is in the row's baits x condition factors
##
## Place share comes from the place's species weights. Two shapes are read:
## the Array indexed by catalog row that MapCatalog uses today, and a
## Dictionary keyed by species_id, so a place can later name rows past the
## first nine without counting positions. An empty Array or Dictionary keeps
## every row at one share. A row the place leaves out, or sets to zero, does
## not bite there.
##
## Condition factors: for each key in `conditions` (for example "time",
## "weather", "rig", "spot") a catalog row may carry a table "bite_<key>"
## mapping a value to a multiplier. A missing table or value counts as 1.0.
## Weather arrives here as a plain name from the caller; this script never
## reads WeatherState, a map or any scene.
##
## No catalog row carries such a table yet and no caller passes conditions, so
## every weight is a whole number and pool() repeats the old draw exactly:
## same rows, same order, same pick_random() result for the same seed.

## Shares per unit of weight once any weight is fractional.
const FINE_STEPS := 4


static func place_share(place_weights: Variant, row: Dictionary, index: int) -> float:
	if place_weights is Array:
		var by_row: Array = place_weights
		if by_row.is_empty():
			return 1.0
		return float(int(by_row[index])) if index < by_row.size() else 0.0
	if place_weights is Dictionary:
		var by_id: Dictionary = place_weights
		if by_id.is_empty():
			return 1.0
		return float(by_id.get(str(row.get("species_id", "")), 0))
	return 1.0


static func condition_factor(row: Dictionary, conditions: Dictionary) -> float:
	var factor := 1.0
	for key in conditions:
		var table: Variant = row.get("bite_%s" % key)
		if table is Dictionary:
			factor *= maxf(0.0, float((table as Dictionary).get(str(conditions[key]), 1.0)))
	return factor


static func odds(catalog: Array, place_weights: Variant, bait_name: String, conditions: Dictionary = {}) -> Array:
	var weights: Array = []
	for i in catalog.size():
		var row: Dictionary = catalog[i] if catalog[i] is Dictionary else {}
		var weight := place_share(place_weights, row, i)
		if weight > 0.0:
			var baits: Variant = row.get("baits", [])
			if baits is Array and bait_name in baits:
				weight *= 2.0
			if not conditions.is_empty():
				weight *= condition_factor(row, conditions)
		weights.append(maxf(weight, 0.0))
	return weights


## Row indices repeated by weight, ready for pick_random(). Whole weights
## repeat a row that many times; otherwise every weight is scaled by
## FINE_STEPS and rounded, and a row above zero keeps at least one entry.
static func pool(weights: Array) -> Array:
	var steps := 1
	for w in weights:
		if not is_equal_approx(float(w), roundf(float(w))):
			steps = FINE_STEPS
			break
	var choices: Array = []
	for i in weights.size():
		var weight := float(weights[i])
		var count := int(roundf(weight * steps))
		if count < 1 and weight > 0.0:
			count = 1
		for n in count:
			choices.append(i)
	return choices
