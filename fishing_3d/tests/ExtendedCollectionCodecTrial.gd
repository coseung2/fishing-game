extends SceneTree
## CI: (?m)^Extended collection codec: 20 checks, 0 failures; no profile I/O$
const Codec := preload("res://scripts/save/ExtendedCollectionCodec.gd")
const Reason := Codec.ReadError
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
	_check(Array(stock) == Codec.STOCK_PREFIX, "all nine literal legacy numeric slots")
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
	_check(Codec.decode(text, stock).get("error") == Reason.CATALOG_MISMATCH, "prior catalog refuses future rows as a whole")
	_check(Codec.decode('[{"id":0,"cm":9.8}]', extended).get("error") == Reason.LEGACY_UNVERSIONED, "legacy array refused by extended codec")
	_check(Codec.decode(text.replace("sanbit.collection.v2", "sanbit.collection.v3"), extended).get("error") == Reason.UNSUPPORTED_VERSION, "unsupported version refused")
	_check(Codec.decode(text.replace('"id":9', '"id":8,"id":9'), extended).get("error") == Reason.CORRUPT, "duplicate serialized key refused")
	_check(Codec.decode(text.replace('"bag"', '"none"'), extended).get("error") == Reason.CORRUPT, "bad disposition refused")
	_check(Codec.encode([old_row, new_row.merged({"species": stock[0]}, true)], extended).is_empty(), "numeric/key mismatch")
	_check(Codec.encode([new_row.merged({"cm10": 75.2}, true)], extended).is_empty(), "fractional tenths")
	_check(Codec.encode([new_row.merged({"grams": 0}, true)], extended).is_empty(), "invalid grams")
	_check(Codec.encode([new_row.merged({"id": true}, true)], extended).is_empty(), "booleans are not ids")
	_check(Codec.encode([old_row, new_row.merged({"receipt": "unapproved"}, true)], extended).is_empty(), "no foreign receipt metadata")
	var repeated := extended.duplicate()
	repeated.append(repeated[0])
	_check(Codec.encode([old_row], repeated).is_empty(), "duplicate stable catalog key")
	var reversed_prefix := extended.duplicate()
	reversed_prefix[0] = stock[1]
	reversed_prefix[1] = stock[0]
	_check(Codec.decode(text, reversed_prefix).get("error") == Reason.CATALOG_MISMATCH,
		"reordered stock prefix fails even if values look like valid ids")
	_check(Codec.encode([], reversed_prefix).is_empty(), "empty collection cannot bless wrong prefix")
	var extra := extended.duplicate()
	extra[extra.size() - 1] = "Bad key"
	_check(Codec.decode(text, extra).get("error") == Reason.CATALOG_MISMATCH, "stable extension-key contract")
	_check(Codec.decode(" ".repeat(Codec.MAX_BYTES + 1), extended).get("error") == Reason.OVERSIZE,
		"oversize distinct from damaged")
	_check(Codec.decode("{", extended).get("error") == Reason.CORRUPT, "syntax typed corruption")
	var duplicate_rows := [new_row, old_row, new_row]
	_check(Codec.decode(Codec.encode(duplicate_rows, extended), extended).get("rows") == duplicate_rows,
		"order and duplicate catches retained")
	var invalid := new_row.duplicate()
	invalid.erase("grams")
	_check(Codec.encode([invalid], extended).is_empty(), "new codec cannot invent legacy missing fields")
	print("Extended collection codec: %d checks, %d failures; no profile I/O" % [checks, failures])
	quit(0 if failures == 0 else 1)
