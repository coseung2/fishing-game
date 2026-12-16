extends RefCounted
## Measurement tuning for the five existing numeric Sanbit catch IDs.
## Scalar reads create no profile Object. Density remains GDScript float
## precision (binary64), never a vector component or a packed float32.

const _BY_ID: Dictionary[int, Dictionary] = {
	0: {&"nominal_cm":9, &"grams_per_cm3":.009},
	1: {&"nominal_cm":52, &"grams_per_cm3":.017},
	2: {&"nominal_cm":58, &"grams_per_cm3":.008},
	3: {&"nominal_cm":34, &"grams_per_cm3":.012},
	4: {&"nominal_cm":40, &"grams_per_cm3":.011},
}


static func nominal_cm_for(id: Variant) -> int:
	if not _contains_id(id):
		return 0
	return _BY_ID[id][&"nominal_cm"]


static func grams_per_cm3_for(id: Variant) -> float:
	if not _contains_id(id):
		return 0.0
	return _BY_ID[id][&"grams_per_cm3"]


static func _contains_id(id: Variant) -> bool:
	# A typed int parameter would coerce incoming floats before this gate.
	# Loaded legacy journal records use their own, unchanged decoder.
	return typeof(id) == TYPE_INT and _BY_ID.has(id)
