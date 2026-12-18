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
## Condition factors: for each key in `conditions` (for example "column",
## "time", "weather", "spot") a species may have a table mapping a value to a
## multiplier. The table comes from the catalog row's "bite_<key>" field, or
## else from `traits`, a Dictionary of species_id -> {key: table} kept outside
## catalog.json (Rigs.bite_traits() is one). A missing table or value counts
## as 1.0, and a negative multiplier counts as 0.
## Weather arrives here as a plain name from the caller; this script never
## reads WeatherState, a map or any scene.
##
## With no conditions every weight is a whole number and pool() repeats the
## original draw exactly: same rows, same order, same pick_random() result for
## the same seed. The default float rig passes no conditions.

## Shares per unit of weight once any weight is fractional. A weight keeps
## 1/20 precision (1.3 stays 1.3, 0.07 rounds to 0.05), and a weight above
## zero that would round to nothing keeps one share, so it can still bite.
const FINE_STEPS := 20


static func place_share(place_weights: Variant, row: Dictionary, index: int) -> float:
	if place_weights is Array:
		var by_row: Array = place_weights
		if by_row.is_empty():
			return 1.0
		return float(by_row[index]) if index < by_row.size() else 0.0
	if place_weights is Dictionary:
		var by_id: Dictionary = place_weights
		if by_id.is_empty():
			return 1.0
		return float(by_id.get(str(row.get("species_id", "")), 0))
	return 1.0


static func condition_factor(row: Dictionary, conditions: Dictionary, traits: Dictionary = {}) -> float:
	var factor := 1.0
	var own: Variant = traits.get(str(row.get("species_id", "")), {})
	for key in conditions:
		var table: Variant = row.get("bite_%s" % key)
		if not table is Dictionary and own is Dictionary:
			table = (own as Dictionary).get(key)
		if table is Dictionary:
			factor *= maxf(0.0, float((table as Dictionary).get(str(conditions[key]), 1.0)))
	return factor


static func odds(catalog: Array, place_weights: Variant, bait_name: String, conditions: Dictionary = {}, traits: Dictionary = {}) -> Array:
	var weights: Array = []
	for i in catalog.size():
		var row: Dictionary = catalog[i] if catalog[i] is Dictionary else {}
		var weight := place_share(place_weights, row, i)
		if weight > 0.0:
			var baits: Variant = row.get("baits", [])
			if baits is Array and bait_name in baits:
				weight *= 2.0
			if not conditions.is_empty():
				weight *= condition_factor(row, conditions, traits)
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
