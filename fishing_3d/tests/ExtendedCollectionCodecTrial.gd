extends SceneTree
## CI: (?m)^Extended collection codec: 52 checks, 0 failures; no profile I/O$
const Codec := preload("res://scripts/save/ExtendedCollectionCodec.gd")
const Reason := Codec.ReadError
var checks := 0
var failures := 0

func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("Extended collection codec: ", why)

func _encode_rejected(result: Dictionary, reason: int) -> bool:
	return (result.size() == 3 and result.get("ok") == false
		and result.get("error") == reason and result.get("text") is String and result.text.is_empty())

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
	var encoded := Codec.encode([old_row, new_row], extended)
	_check(encoded.size() == 3 and encoded.get("ok") == true and encoded.get("error") == Reason.NONE
		and encoded.get("text") is String and not encoded.text.is_empty(), "typed successful encoder result")
	var text: String = encoded.get("text", "")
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
	var ambiguous := Codec.decode(text.replace('"id":9', '"id":8,"id":9'), extended)
	_check(not ambiguous.ok and ambiguous.error == Reason.NONCANONICAL and not ambiguous.has("rows"),
		"duplicate key is noncanonical and cannot yield usable rows")
	var spaced := Codec.decode(" " + text + "\n", extended)
	_check(not spaced.ok and spaced.error == Reason.NONCANONICAL and not spaced.has("rows"),
		"JSON whitespace differs from malformed input and is never healed")
	_check(Codec.decode(text.replace('"bag"', '"none"'), extended).get("error") == Reason.CORRUPT, "bad disposition refused")
	_check(_encode_rejected(Codec.encode([old_row, new_row.merged({"species": stock[0]}, true)], extended),
		Reason.CATALOG_MISMATCH), "numeric/key mismatch")
	_check(_encode_rejected(Codec.encode([new_row.merged({"cm10": 75.2}, true)], extended), Reason.CORRUPT),
		"fractional tenths")
	_check(_encode_rejected(Codec.encode([new_row.merged({"grams": 0}, true)], extended), Reason.CORRUPT),
		"invalid grams")
	_check(_encode_rejected(Codec.encode([new_row.merged({"id": true}, true)], extended), Reason.CORRUPT),
		"booleans are not ids")
	_check(_encode_rejected(Codec.encode([old_row, new_row.merged({"receipt": "unapproved"}, true)], extended),
		Reason.CORRUPT), "no foreign receipt metadata")
	var repeated := extended.duplicate()
	repeated.append(repeated[0])
	_check(_encode_rejected(Codec.encode([old_row], repeated), Reason.CATALOG_MISMATCH), "duplicate stable catalog key")
	var reversed_prefix := extended.duplicate()
	reversed_prefix[0] = stock[1]
	reversed_prefix[1] = stock[0]
	_check(Codec.decode(text, reversed_prefix).get("error") == Reason.CATALOG_MISMATCH,
		"reordered stock prefix fails even if values look like valid ids")
	_check(_encode_rejected(Codec.encode([], reversed_prefix), Reason.CATALOG_MISMATCH),
		"empty collection cannot bless wrong prefix")
	var extra := extended.duplicate()
	extra[extra.size() - 1] = "Bad key"
	_check(Codec.decode(text, extra).get("error") == Reason.CATALOG_MISMATCH, "stable extension-key contract")
	_check(Codec.decode(" ".repeat(Codec.MAX_BYTES + 1), extended).get("error") == Reason.OVERSIZE,
		"oversize distinct from damaged")
	_check(Codec.decode("{", extended).get("error") == Reason.CORRUPT, "syntax typed corruption")
	for malformed_envelope: String in [
		'{"format":2,"rows":[]}', '{"format":true,"rows":[]}', '{"format":[],"rows":[]}',
		'{"format":{},"rows":[]}', '{"format":null,"rows":[]}', '{"rows":[]}',
	]:
		var malformed := Codec.decode(malformed_envelope, extended)
		_check(malformed == {"ok": false, "error": Reason.CORRUPT},
			"non-string or absent format never exposes rows: " + malformed_envelope)
	var duplicate_rows := [new_row, old_row, new_row]
	var ordered := Codec.encode(duplicate_rows, extended)
	_check(ordered.ok and Codec.decode(ordered.text, extended).get("rows") == duplicate_rows,
		"order and byte-identical duplicate catches retained")

	_check(Codec.encode(decoded_rows, extended).get("text") == text, "same canonical bytes after roundtrip")
	_check(text == '{"format":"sanbit.collection.v2","rows":[{"cm10":98,"grams":16,"id":0,"place":"tank","species":"mid_latitude_minnow"},{"cm10":75,"grams":5,"id":9,"place":"bag","species":"synthetic_future_test"}]}',
		"known older seedless canonical byte string is unchanged")
	var first_seed := new_row.merged({"appearance_seed": 1}, true)
	var max_seed := new_row.merged({"appearance_seed": 2147483647}, true)
	var seeded_rows := [new_row, max_seed, first_seed, new_row]
	var seeded := Codec.encode(seeded_rows, extended)
	var grown := Codec.decode(seeded.text, extended)
	var grown_rows: Array = grown.get("rows", [])
	_check(seeded.ok and grown.ok and grown_rows == seeded_rows, "mixed rows keep order and seeds")
	_check(grown_rows.size() == 4 and typeof(grown_rows[1].appearance_seed) == TYPE_INT
		and typeof(grown_rows[2].appearance_seed) == TYPE_INT, "integer endpoints stay typed")
	_check(grown_rows.size() == 4 and not grown_rows[0].has("appearance_seed")
		and not grown_rows[3].has("appearance_seed"), "seedless rows remain absent, not defaults")
	_check(Codec.encode(grown_rows, extended).get("text") == seeded.text, "seeded canonical bytes roundtrip")
	var repeated_seed := Codec.decode(seeded.text.replace('"appearance_seed":1,', '"appearance_seed":2,"appearance_seed":1,'), extended)
	_check(repeated_seed == {"ok": false, "error": Reason.NONCANONICAL}, "duplicate seed cannot expose rows")
	for invalid_seed: Variant in [0, -1, 2147483648, 1.25, true, null, "1", [], {}]:
		_check(_encode_rejected(Codec.encode([new_row.merged({"appearance_seed": invalid_seed}, true)], extended), Reason.CORRUPT),
			"invalid optional seed never yields text: " + str(invalid_seed))
	var missing_seeded := first_seed.duplicate()
	missing_seeded.erase("grams")
	_check(_encode_rejected(Codec.encode([missing_seeded], extended), Reason.CORRUPT), "seed does not replace required field")
	_check(_encode_rejected(Codec.encode([first_seed.merged({"receipt_id": "legacy"}, true)], extended), Reason.CORRUPT),
		"seed does not permit unrelated legacy metadata")
	_check(Codec.decode(seeded.text.replace('"appearance_seed":1,', '"appearance_seed":true,'), extended)
		== {"ok": false, "error": Reason.CORRUPT}, "invalid seeded JSON cannot expose rows")
	var invalid := new_row.duplicate()
	invalid.erase("grams")
	_check(_encode_rejected(Codec.encode([invalid], extended), Reason.CORRUPT), "missing grams are never invented")
	var legacy := [{"id": 0, "cm": 9.8}, {"id": 1, "cm": 21., "grams": 214, "place": "bag"}]
	var legacy_bytes := JSON.stringify(legacy)
	var protected_rows := [old_row, new_row]
	var before := JSON.stringify(protected_rows)
	var forbidden_merge := Codec.decode(legacy_bytes, extended)
	_check(not forbidden_merge.ok and forbidden_merge.error == Reason.LEGACY_UNVERSIONED
		and not forbidden_merge.has("rows"), "neither incomplete nor fully recorded v1 rows auto-import")
	_check(_encode_rejected(Codec.encode(protected_rows + legacy, extended), Reason.CORRUPT),
		"mixing a known legacy row with valid v2 rows rejects the whole batch")
	_check(JSON.stringify(legacy) == legacy_bytes and JSON.stringify(protected_rows) == before,
		"rejected merge mutated a caller's legacy or v2 collection")
	var too_many: Array = []
	too_many.resize(Codec.MAX_ROWS + 1)
	too_many.fill(old_row)
	_check(_encode_rejected(Codec.encode(too_many, extended), Reason.OVERSIZE), "encoder row limit error")
	var empty := Codec.encode([], extended)
	var no_rows := Codec.decode(empty.get("text", ""), extended)
	_check(empty.ok and no_rows.ok and no_rows.rows.is_empty(), "legitimate empty v2 collection is not an error")
	print("Extended collection codec: %d checks, %d failures; no profile I/O" % [checks, failures])
	quit(0 if failures == 0 else 1)
