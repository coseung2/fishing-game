extends RefCounted
## A display-only checkpoint. The journals remain the only owners of catches.
## Each mark identifies the journal of one recent, confirmed tank addition.
## No clock, species IDs as identity, recovery of catches, or save migration.
const LIMIT := 10
const LEGACY := "1"
const EXTENDED := "2"
const FORMAT := "sanbit.aquarium-order.v1"
const MAX_BYTES := 384
const HEX := "0123456789abcdef"

var _path: String
var _prior := ""
var _writable := true
var _order := ""
var _revision: Array


static func path_for(catch_path: String) -> String:
	return catch_path + ".aquarium-order-v1.json"


## revision holds the two authoritative readers' digest strings ("" absent,
## null not trustworthy), not hashes newly sampled from a different snapshot.
func _init(path: String, revision: Array, legacy: Array, extended: Array) -> void:
	_path = path
	_revision = revision.duplicate()
	var payload: Variant = _read(_path)
	if payload == null:
		_writable = false
		return
	_prior = payload
	if _prior.is_empty():
		return
	var decoded := _decode(_prior)
	if decoded.is_empty():
		_writable = false
		return
	if revision == [decoded.legacy, decoded.extended]:
		if _fits(decoded.order, [_last(legacy), _last(extended)]):
			_order = decoded.order
		else:
			_writable = false


## Only after a successful journal append/adoption, never for a not-yet-
## confirmed catch. A replay, bag, or release carries no new tank mark.
func committed(revision: Array, mark: String, adopted: bool) -> void:
	if adopted and _revision != revision:
		_order = ""  # We cannot date rows found in the adopted snapshot.
	_revision = revision.duplicate()
	if mark in [LEGACY, EXTENDED]:
		_order += mark
		_order = _order.right(LIMIT)
	if _writable and not _order.is_empty() and _sha(revision[0]) and _sha(revision[1]):
		_checkpoint()


## Within each stream trust its array order. Only confirmed cross-stream
## marks can claim global recency. Unknown older fish retain the previous
## deterministic v1/v2 display grouping; the caller labels it as uncertain.
func project(legacy: Array, extended: Array) -> Dictionary:
	var groups := [_last(legacy), _last(extended)]
	var known := []
	var order := _order if _fits(_order, groups) else ""
	for i in range(order.length() - 1, -1, -1):
		var lane := 0 if order[i] == LEGACY else 1
		known.push_front(groups[lane].pop_back())
	var uncertain: bool = known.size() < LIMIT and not groups[0].is_empty() and not groups[1].is_empty()
	var older: Array = groups[0] + groups[1]
	return {"fish": older.slice(maxi(0, older.size() - (LIMIT - known.size()))) + known,
		"uncertain": uncertain}


static func _last(rows: Array) -> Array:
	var tail := []
	for i in range(rows.size() - 1, -1, -1):
		if rows[i].get("place", "tank") != "tank":
			continue
		tail.push_front(rows[i])
		if tail.size() == LIMIT:
			break
	return tail


static func _fits(order: String, groups: Array) -> bool:
	return order.count(LEGACY) <= groups[0].size() and order.count(EXTENDED) <= groups[1].size()


static func _sha(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for c in value:
		if not c in HEX:
			return false
	return true


static func _decode(text: String) -> Dictionary:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {}
	var row: Variant = parser.data
	if not row is Dictionary or row.size() != 4 or row.get("format") != FORMAT:
		return {}
	if not _sha(row.get("legacy")) or not _sha(row.get("extended")):
		return {}
	var order: Variant = row.get("order")
	if not order is String or order.is_empty() or order.length() > LIMIT:
		return {}
	if order.count(LEGACY) + order.count(EXTENDED) != order.length():
		return {}
	return row if JSON.stringify(row) == text else {}


## Sidecar is optional. No file creation on read, no large/untrusted parse.
static func _read(path: String) -> Variant:
	if DirAccess.dir_exists_absolute(path):
		return null
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var size := file.get_length()
	if size < 1 or size > MAX_BYTES:
		return null
	var bytes := file.get_buffer(size)
	if bytes.size() != size:
		return null
	# The schema only uses ASCII. Reject other bytes before decoding.
	for byte in bytes:
		if byte > 127:
			return null
	return bytes.get_string_from_ascii()


func _checkpoint() -> void:
	var payload := JSON.stringify({"format": FORMAT, "legacy": _revision[0],
		"extended": _revision[1], "order": _order})
	if payload == _prior:
		return
	if _read(_path) != _prior:
		_writable = false
		return
	# Independent staging name. A failed, abandoned or older staged write is
	# never consulted, and cannot prevent the next normal journal decision.
	var suffix := Crypto.new().generate_random_bytes(8).hex_encode()
	if suffix.length() != 16:
		return
	var tmp := _path + ".tmp-" + suffix
	if FileAccess.file_exists(tmp) or DirAccess.dir_exists_absolute(tmp):
		return
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return
	var stored := file.store_string(payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if stored and error == OK and _read(tmp) == payload and _read(_path) == _prior:
		DirAccess.rename_absolute(tmp, _path)
		if _read(_path) == payload:
			_prior = payload
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
