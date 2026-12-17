extends RefCounted
## Isolated extended-collection schema. No I/O, save path, promotion, or migration.
## A future caller must verify profile ownership separately. V1 and v2 are
## separate histories permanently: no automatic migration, merge, or repair.
const FORMAT := "sanbit.collection.v2"
const MAX_ROWS := 20000
const MAX_BYTES := 4000000
const LEGACY_CATALOG_CAP := 9
const STOCK_PREFIX := [
	"mid_latitude_minnow", "mid_latitude_carp", "mid_latitude_catfish", "mid_latitude_bass",
	"mid_latitude_trout_or_salmon", "crucian_carp", "shiri", "northern_snakehead", "bluegill",
]
const PLACES := ["bag", "tank", "release"]
enum ReadError {
	NONE, CORRUPT, UNSUPPORTED_VERSION, OVERSIZE, CATALOG_MISMATCH, LEGACY_UNVERSIONED,
	NONCANONICAL,
}

## Always returns {ok: bool, error: ReadError, text: String}. Do not use
## text unless ok is true; every failure carries an empty text field.
static func encode(rows: Array, catalog_keys: PackedStringArray) -> Dictionary:
	var checked := _normalize(rows, catalog_keys)
	if not checked.ok:
		return _encode_failure(checked.error)
	var result := _serialize(checked.rows)
	# Retain the byte cap as a second guard if row/key budgets change later.
	if result.to_utf8_buffer().size() > MAX_BYTES:
		return _encode_failure(ReadError.OVERSIZE)
	return {"ok": true, "error": ReadError.NONE, "text": result}

static func _encode_failure(error: ReadError) -> Dictionary:
	return {"ok": false, "error": error, "text": ""}

static func decode(text: String, catalog_keys: PackedStringArray) -> Dictionary:
	if text.length() > MAX_BYTES or text.to_utf8_buffer().size() > MAX_BYTES:
		return _failure(ReadError.OVERSIZE)
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK:
		return _failure(ReadError.CORRUPT)
	var parsed: Variant = json.data
	if parsed is Array:
		# It might be v1. Never import automatically or fill in missing fields.
		return _failure(ReadError.LEGACY_UNVERSIONED)
	if not (parsed is Dictionary):
		return _failure(ReadError.CORRUPT)
	var format: Variant = parsed.get("format")
	if not (format is String):
		return _failure(ReadError.CORRUPT)
	if format != FORMAT and format.begins_with("sanbit.collection.v"):
		var number: String = format.trim_prefix("sanbit.collection.v")
		if number.is_valid_int():
			return _failure(ReadError.UNSUPPORTED_VERSION)
	var rows: Variant = parsed.get("rows")
	if format != FORMAT or parsed.size() != 2 or not (rows is Array):
		return _failure(ReadError.CORRUPT)
	var checked := _normalize(rows, catalog_keys)
	if not checked.ok:
		return checked
	# A parsed body can still contain ambiguous duplicate keys or alternate
	# spellings. NONCANONICAL also fails closed; never rewrite it on read.
	if _serialize(checked.rows) != text:
		return _failure(ReadError.NONCANONICAL)
	return checked

static func _serialize(rows: Array) -> String:
	return JSON.stringify({"format": FORMAT, "rows": rows}, "", true, true)

static func _failure(error: ReadError) -> Dictionary:
	return {"ok": false, "error": error}

static func _normalize(rows: Array, catalog_keys: PackedStringArray) -> Dictionary:
	if rows.size() > MAX_ROWS:
		return _failure(ReadError.OVERSIZE)
	if not _valid_catalog(catalog_keys):
		return _failure(ReadError.CATALOG_MISMATCH)
	var checked: Array = []
	for raw in rows:
		if not (raw is Dictionary):
			return _failure(ReadError.CORRUPT)
		var has_seed: bool = raw.has("appearance_seed")
		if raw.size() != (6 if has_seed else 5):
			return _failure(ReadError.CORRUPT)
		var id := _whole(raw.get("id"), 0, 2147483647)
		var cm10 := _whole(raw.get("cm10"), 1, 100000)
		var grams := _whole(raw.get("grams"), 1, 100000000)
		var key: Variant = raw.get("species")
		var place: Variant = raw.get("place")
		if id < 0 or cm10 < 0 or grams < 0 or not (key is String) or not _stable_key(key) \
				or not (place is String) or not PLACES.has(place):
			return _failure(ReadError.CORRUPT)
		if id >= catalog_keys.size() or key != catalog_keys[id]:
			return _failure(ReadError.CATALOG_MISMATCH)
		# Preserve chronology, including byte-identical rows from separate real catches.
		var row := {"id": id, "species": key, "cm10": cm10, "grams": grams, "place": place}
		if has_seed:
			# Same positive int32 bound as main's CatchReceiptShape.valid_appearance.
			var appearance_seed := _whole(raw.get("appearance_seed"), 1, 2147483647)
			if appearance_seed < 0:
				return _failure(ReadError.CORRUPT)
			row["appearance_seed"] = appearance_seed
		checked.append(row)
	return {"ok": true, "error": ReadError.NONE, "rows": checked}

static func _valid_catalog(keys: PackedStringArray) -> bool:
	if keys.size() < LEGACY_CATALOG_CAP:
		return false
	var seen := {}
	for i in keys.size():
		var key := keys[i]
		if not _stable_key(key) or seen.has(key) or (i < LEGACY_CATALOG_CAP and key != STOCK_PREFIX[i]):
			return false
		seen[key] = true
	return true

static func _stable_key(key: String) -> bool:
	return (not key.is_empty() and key.length() <= 64 and key.is_valid_ascii_identifier()
		and key.to_lower() == key and key.unicode_at(0) >= 97 and key.unicode_at(0) <= 122)

static func _whole(value: Variant, low: int, high: int) -> int:
	if not (value is int or value is float):
		return -1
	var number := float(value)
	if not is_finite(number) or number < low or number > high or floorf(number) != number:
		return -1
	return int(number)
