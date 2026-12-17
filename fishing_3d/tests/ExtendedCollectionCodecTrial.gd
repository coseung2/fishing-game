extends SceneTree
## CI: (?m)^Extended collection codec: 13 checks, 0 failures; no profile I/O$
const Codec := preload("res://scripts/save/ExtendedCollectionCodec.gd")
var checks := 0
var failures := 0

func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Extended collection codec: ", why)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var baseline: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var stock := PackedStringArray()
	if not (baseline is Array) or baseline.size() < Codec.LEGACY_CATALOG_CAP:
		printerr("Original catalog prefix missing")
		quit(1)
		return
	for i in Codec.LEGACY_CATALOG_CAP:
		stock.append(baseline[i].species_id)
	_check(stock.size() == 9 and stock[0] == "mid_latitude_minnow" and stock[8] == "bluegill", "known legacy catalog prefix")
	var extended := stock.duplicate()
	extended.append("synthetic_future_test")
	var old_row := {"id": 0, "species": stock[0], "cm10": 98, "grams": 16, "place": "tank"}
	var new_row := {"id": 9, "species": "synthetic_future_test", "cm10": 75, "grams": 5, "place": "bag"}
	var text := Codec.encode([old_row, new_row], extended)
	var decoded := Codec.decode(text, extended)
	var decoded_rows: Array = decoded.get("rows", [])
	var typed_rows := decoded_rows.size() == 2
	for row in decoded_rows:
		typed_rows = typed_rows and typeof(row.id) == TYPE_INT and typeof(row.cm10) == TYPE_INT \
			and typeof(row.grams) == TYPE_INT
	_check(decoded.get("ok") == true and typed_rows and decoded_rows == [old_row, new_row],
		"old and prospective rows roundtrip as integers")
	_check(not Codec.decode(text, stock).get("ok"), "prior catalog refuses future rows as a whole")
	_check(not Codec.decode('[{"id":0,"cm":9.8,"grams":16,"place":"tank"}]', extended).get("ok"), "legacy array refused by extended codec")
	_check(not Codec.decode(text.replace("sanbit.collection.v2", "sanbit.collection.v3"), extended).get("ok"), "unsupported version refused")
	_check(not Codec.decode(text.replace('"id":9', '"id":8,"id":9'), extended).get("ok"), "duplicate serialized key refused")
	_check(not Codec.decode(text.replace('"bag"', '"none"'), extended).get("ok"), "bad disposition refused")
	_check(Codec.encode([old_row, new_row.merged({"species": stock[0]}, true)], extended).is_empty(), "numeric/key mismatch")
	_check(Codec.encode([new_row.merged({"cm10": 75.2}, true)], extended).is_empty(), "fractional tenths")
	_check(Codec.encode([new_row.merged({"grams": 0}, true)], extended).is_empty(), "invalid grams")
	_check(Codec.encode([new_row.merged({"id": true}, true)], extended).is_empty(), "booleans are not ids")
	_check(Codec.encode([old_row, new_row.merged({"receipt": "unapproved"}, true)], extended).is_empty(), "no foreign receipt metadata")
	var repeated := extended.duplicate()
	repeated.append(repeated[0])
	_check(Codec.encode([old_row], repeated).is_empty(), "duplicate stable catalog key")
	print("Extended collection codec: %d checks, %d failures; no profile I/O" % [checks, failures])
	quit(0 if failures == 0 else 1)
