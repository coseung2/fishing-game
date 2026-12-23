extends RefCounted
## Measurement tuning per numeric Sanbit catch ID, read once from catalog.json.
## The row order is the save ID: append new species, never reorder or remove.
## Density stays a GDScript float (binary64), never a packed float32.

const CATALOG := "res://catalog.json"
static var _rows: Array = _load()


static func species_count() -> int:
	return _rows.size()


static func nominal_cm_for(id: Variant) -> int:
	return int(_positive(id, "nominal_cm"))


static func grams_per_cm3_for(id: Variant) -> float:
	return _positive(id, "grams_per_cm3")


static func model_for(id: int) -> String:
	## Jointed model under catch/models, or "" for a side-profile species.
	return _rows[id].get("model", "") if id >= 0 and id < _rows.size() else ""


static func young_model_for(id: int) -> String:
	## Separate model for the youngest size class, where the pattern differs.
	return _rows[id].get("young_model", "") if id >= 0 and id < _rows.size() else ""


## Whether it is a kind that throws itself out of the water.
static func leaps(id: int) -> bool:
	return bool(_rows[id].get("leaps", false)) if id >= 0 and id < _rows.size() else false


## How strongly individuals of this species differ from each other.
static func vary_for(id: int) -> Dictionary:
	return _rows[id].get("vary", {}) if id >= 0 and id < _rows.size() else {}


## How deep the body is drawn against its model, where the model is off the
## living fish. Only the drawing: weight comes from measured fish.
static func stout_for(id: int) -> float:
	return float(_rows[id].get("stout", 1.)) if id >= 0 and id < _rows.size() else 1.


static func looks_for(id: int) -> Dictionary:
	return _rows[id].get("looks", {}) if id >= 0 and id < _rows.size() else {}


static func _load() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not parsed is Array:
		push_error("Unreadable species catalog")
		return []
	return parsed


static func _positive(id: Variant, field: String) -> float:
	# A typed int parameter would coerce incoming floats before this gate.
	# Loaded legacy journal records use their own, unchanged decoder.
	if typeof(id) != TYPE_INT or id < 0 or id >= _rows.size() or not _rows[id] is Dictionary:
		return 0.0
	var value: Variant = _rows[id].get(field)
	return value if value is float and is_finite(value) and value > 0.0 else 0.0
