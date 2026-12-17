extends RefCounted
## Isolated extended-collection schema. No I/O, save path, promotion, or migration.
## Use only after an independent caller has verified profile ownership.
const FORMAT := "sanbit.collection.v2"
const MAX_ROWS := 20000
const MAX_BYTES := 4000000
const LEGACY_CATALOG_CAP := 9
const PLACES := ["bag", "tank", "release"]

static func encode(rows: Array, catalog_keys: PackedStringArray) -> String:
	var checked: Variant = _normalize(rows, catalog_keys)
	if checked == null:
		return ""
	var result := _serialize(checked)
	return result if result.to_utf8_buffer().size() <= MAX_BYTES else ""

static func decode(text: String, catalog_keys: PackedStringArray) -> Dictionary:
	if text.is_empty() or text.length() > MAX_BYTES or text.to_utf8_buffer().size() > MAX_BYTES:
		return {"ok": false}
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary) or parsed.size() != 2 or parsed.get("format") != FORMAT:
		return {"ok": false}
	var rows: Variant = parsed.get("rows")
	if not (rows is Array):
		return {"ok": false}
	# Reject duplicate JSON keys, partial or future rows, and ambiguous noncanonical input.
	var checked: Variant = _normalize(rows, catalog_keys)
	if checked == null or _serialize(checked) != text:
		return {"ok": false}
	# JSON numbers enter as floats; only the checked integer rows leave the codec.
	return {"ok": true, "rows": checked}

static func _serialize(rows: Array) -> String:
	return JSON.stringify({"format": FORMAT, "rows": rows}, "", true, true)

static func _normalize(rows: Array, catalog_keys: PackedStringArray) -> Variant:
	if rows.size() > MAX_ROWS or not _valid_catalog(catalog_keys):
		return null
	var checked: Array = []
	for raw in rows:
		if not (raw is Dictionary):
			return null
		var row := _row(raw, catalog_keys)
		if row.is_empty():
			return null
		checked.append(row)
	return checked

static func _valid_catalog(keys: PackedStringArray) -> bool:
	if keys.size() < LEGACY_CATALOG_CAP:
		return false
	var seen := {}
	for key in keys:
		if key.is_empty() or seen.has(key):
			return false
		seen[key] = true
	return true

static func _row(raw: Dictionary, keys: PackedStringArray) -> Dictionary:
	if raw.size() != 5:
		return {}
	var id := _whole(raw.get("id"), 0, keys.size() - 1)
	var cm10 := _whole(raw.get("cm10"), 1, 100000)
	var grams := _whole(raw.get("grams"), 1, 100000000)
	var key: Variant = raw.get("species")
	var place: Variant = raw.get("place")
	if id < 0 or cm10 < 0 or grams < 0 or not (key is String) or key != keys[id] \
			or not (place is String) or not PLACES.has(place):
		return {}
	return {"id": id, "species": key, "cm10": cm10, "grams": grams, "place": place}

static func _whole(value: Variant, low: int, high: int) -> int:
	if not (value is int or value is float):
		return -1
	var number := float(value)
	if not is_finite(number) or number < low or number > high or floorf(number) != number:
		return -1
	return int(number)
