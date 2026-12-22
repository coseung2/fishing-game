extends RefCounted
## Which tanks there are, their names, and which fish lives in which.
## A separate sidecar beside the catch journal. The journals, the decor file
## and AquariumResidentOrder keep their own formats and are only read.
##
## Until the player moves a fish the layout is automatic: the newest ten fish
## in the first tank, the ten before them in the next, and so on. The first
## move freezes the layout ("curated"); from then on a new fish takes the first
## tank with room. A fish is named by what its journal row says (species id,
## length, weight, appearance seed or receipt), never by catalog row order.

const VERSION := 1
const CAPACITY := 10
const MAX_TANKS := 6
const FIRST_ID := 1
const MAX_ID := 1000000
const MAX_NAME := 12
const MAX_ENTRIES := 600
const MAX_KEY := 96
const MAX_BYTES := 65536
const SUFFIX := ".aquarium-tanks-v1.json"
const CORRUPT_NOTICE := "수조 정리 파일을 읽지 못했어요. 원본은 그대로 두었어요."

var notice := ""
var load_error: Error = OK
var _path: String
var _data := _blank()
var _digest := ""
var _backup_digest := ""


static func path_for(catch_path: String) -> String:
	return catch_path + SUFFIX


## Tank 1 keeps the player's original decor file; later tanks get their own.
static func decor_path_for(decor_path: String, tank_id: int) -> String:
	if tank_id == FIRST_ID:
		return decor_path
	return "%s.tank%d.json" % [decor_path.get_basename(), tank_id]


func _init(path: String) -> void:
	_path = path
	if not path.begins_with("user://") or path != path.simplify_path() or not path.ends_with(".json"):
		load_error = ERR_INVALID_PARAMETER
		notice = CORRUPT_NOTICE
		return
	var primary := _read(_path)
	var backup := _read(_path + ".bak")
	_digest = primary.digest
	_backup_digest = backup.digest
	if primary.present and primary.error == OK:
		_data = primary.data
	elif backup.present and backup.error == OK:
		_data = backup.data
		notice = "수조 정리 백업을 불러왔어요."
	# Malformed or unreadable is not "absent": never rewrite it.
	load_error = primary.error if primary.error != OK else backup.error
	if load_error != OK:
		notice = CORRUPT_NOTICE


static func _blank() -> Dictionary:
	return {"version": VERSION, "next_id": 2, "curated": false,
		"tanks": [{"id": FIRST_ID, "name": ""}], "placed": {}}


func curated() -> bool:
	return _data.curated


# --- Fish identity ---------------------------------------------------------

## The tank fish of both journals, each with a key that survives restarts.
## lane "a" is the original journal, "b" the newer species journal.
static func keyed(records: Array, extended: Array, catalog: Array) -> Array:
	var out: Array = []
	var lane := "a"
	for rows: Array in [records, extended]:
		var seen := {}
		for rec: Dictionary in rows:
			if rec.get("place", "tank") != "tank":
				continue
			var base := _identity(lane, rec, catalog)
			var nth: int = seen.get(base, 0)
			seen[base] = nth + 1
			out.append({"key": "%s#%d" % [base, nth], "rec": rec})
		lane = "b"
	return out


static func _identity(lane: String, rec: Dictionary, catalog: Array) -> String:
	var receipt: Variant = rec.get("receipt_id")
	if receipt is String and receipt.length() == 32 and receipt.is_valid_hex_number():
		return "r:" + receipt
	var id := int(rec.id)
	var species := ""
	if id >= 0 and id < catalog.size():
		species = String(catalog[id].get("species_id", ""))
	if species.is_empty():
		species = "row%d" % id
	return "%s:%s:%d:%d:%d" % [lane, species.left(48), roundi(float(rec.cm) * 10.0),
		int(rec.get("grams", 0)), int(rec.get("appearance_seed", 0))]


## Oldest first. `newest` is AquariumResidentOrder's projection (the fish the
## single tank used to show); everything older keeps the journals' own order.
static func order(fish: Array, newest: Array) -> Array:
	var older: Array = []
	var recent: Array = []
	var taken := {}
	for wanted: Dictionary in newest:
		for i: int in fish.size():
			if not taken.has(i) and is_same(fish[i].rec, wanted):
				taken[i] = true
				recent.append(fish[i])
				break
	for i: int in fish.size():
		if not taken.has(i):
			older.append(fish[i])
	return older + recent


# --- Layout ----------------------------------------------------------------

## {"tanks":[{"id","name","fish":[{"key","rec"}], oldest first}], "next_id",
## "waiting": fish with no room in any tank}.
func layout(ordered: Array) -> Dictionary:
	var tanks: Array = []
	for tank: Dictionary in _data.tanks:
		tanks.append({"id": tank.id, "name": tank.name, "fish": []})
	var result := {"tanks": tanks, "next_id": int(_data.next_id), "waiting": 0}
	var count := ordered.size()
	if not _data.curated:
		var needed := clampi(ceili(count / float(CAPACITY)), 1, MAX_TANKS)
		while tanks.size() < needed:
			_grow(result)
		for i: int in count:
			# The newest fish is rank 0 and lands in the first tank.
			var rank := count - 1 - i
			var slot := rank / CAPACITY
			if slot < tanks.size():
				tanks[slot].fish.append({"at": i, "key": ordered[i].key, "rec": ordered[i].rec})
			else:
				result.waiting += 1
	else:
		var index := {}
		for i: int in tanks.size():
			index[tanks[i].id] = i
		var homeless: Array = []
		for i: int in range(count - 1, -1, -1):
			var entry := {"at": i, "key": ordered[i].key, "rec": ordered[i].rec}
			var home: Variant = _data.placed.get(entry.key)
			if home != null and tanks[index[int(home)]].fish.size() < CAPACITY:
				tanks[index[int(home)]].fish.append(entry)
			else:
				homeless.append(entry)
		for entry: Dictionary in homeless: # Newest first.
			_settle(result, entry)
	for tank: Dictionary in tanks:
		tank.fish.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return result


func _grow(result: Dictionary) -> Dictionary:
	var tank := {"id": result.next_id, "name": "", "fish": []}
	result.next_id += 1
	result.tanks.append(tank)
	return tank


func _settle(result: Dictionary, entry: Dictionary) -> void:
	for tank: Dictionary in result.tanks:
		if tank.fish.size() < CAPACITY:
			tank.fish.append(entry)
			return
	if result.tanks.size() < MAX_TANKS:
		_grow(result).fish.append(entry)
		return
	# Every tank is full: the newest fish take the places of the oldest.
	var oldest: Dictionary = {}
	var holder: Array = []
	for tank: Dictionary in result.tanks:
		for other: Dictionary in tank.fish:
			if oldest.is_empty() or other.at < oldest.at:
				oldest = other
				holder = tank.fish
	if not oldest.is_empty() and oldest.at < entry.at:
		holder.erase(oldest)
		holder.append(entry)
	result.waiting += 1


static func label_of(shown: Dictionary, index: int) -> String:
	var own: String = shown.tanks[index].name
	return own if not own.is_empty() else "%d번 수조" % (index + 1)


static func index_of(shown: Dictionary, tank_id: int) -> int:
	for i: int in shown.tanks.size():
		if shown.tanks[i].id == tank_id:
			return i
	return -1


static func clean_name(text: String) -> String:
	var out := ""
	for c: String in text.strip_edges():
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	return out.left(MAX_NAME).strip_edges()


# --- Management. Each call writes one complete snapshot or changes nothing. ---

func add_tank(shown: Dictionary) -> Error:
	if shown.tanks.size() >= MAX_TANKS or shown.next_id >= MAX_ID:
		return ERR_UNAVAILABLE
	var next := _snapshot(shown, _data.curated)
	next.tanks.append({"id": next.next_id, "name": ""})
	next.next_id += 1
	return _commit(next)


func rename(shown: Dictionary, tank_id: int, text: String) -> Error:
	var next := _snapshot(shown, _data.curated)
	var wanted := clean_name(text)
	for tank: Dictionary in next.tanks:
		if tank.id == tank_id:
			tank.name = wanted
			return _commit(next)
	return ERR_DOES_NOT_EXIST


## Only an empty tank can go, and never the first one, whose decor file is the
## player's original. Fish records are never touched.
func can_remove(shown: Dictionary, tank_id: int) -> bool:
	var i := index_of(shown, tank_id)
	return i >= 0 and tank_id != FIRST_ID and shown.tanks.size() > 1 and shown.tanks[i].fish.is_empty()


func remove(shown: Dictionary, tank_id: int) -> Error:
	if not can_remove(shown, tank_id):
		return ERR_UNAVAILABLE
	var next := _snapshot(shown, _data.curated)
	next.tanks = next.tanks.filter(func(tank: Dictionary) -> bool: return tank.id != tank_id)
	for key: String in next.placed.keys():
		if next.placed[key] == tank_id:
			next.placed.erase(key)
	return _commit(next)


func move(shown: Dictionary, fish_key: String, tank_id: int) -> Error:
	var target := index_of(shown, tank_id)
	if target < 0:
		return ERR_DOES_NOT_EXIST
	if shown.tanks[target].fish.size() >= CAPACITY:
		return ERR_UNAVAILABLE
	var found: bool = shown.tanks.any(func(tank: Dictionary) -> bool:
		return tank.fish.any(func(entry: Dictionary) -> bool: return entry.key == fish_key))
	if not found:
		return ERR_DOES_NOT_EXIST
	var next := _snapshot(shown, true)
	next.placed[fish_key] = tank_id
	return _commit(next)


## After a curated layout takes in new fish, remember where they went.
func keep(shown: Dictionary) -> Error:
	if not _data.curated or load_error != OK:
		return OK
	var next := _snapshot(shown, true)
	if JSON.stringify(next, "", true, true) == JSON.stringify(_data, "", true, true):
		return OK
	return _commit(next)


func _snapshot(shown: Dictionary, curate: bool) -> Dictionary:
	var tanks: Array = []
	var counts := {}
	for tank: Dictionary in shown.tanks:
		tanks.append({"id": int(tank.id), "name": String(tank.name)})
		counts[int(tank.id)] = 0
	var placed := {}
	if curate:
		for tank: Dictionary in shown.tanks:
			for entry: Dictionary in tank.fish:
				placed[entry.key] = int(tank.id)
				counts[int(tank.id)] += 1
		# Fish a journal cannot show just now keep their place where there is room.
		for key: String in _data.placed:
			var home := int(_data.placed[key])
			if not placed.has(key) and counts.has(home) and counts[home] < CAPACITY \
					and placed.size() < MAX_ENTRIES:
				placed[key] = home
				counts[home] += 1
	return {"version": VERSION, "next_id": int(shown.next_id), "curated": curate,
		"tanks": tanks, "placed": placed}


static func _integer(x: Variant, lo: int, hi: int) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= lo and x <= hi and floorf(x) == x


static func _normal(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != 5 or not _integer(raw.get("version"), VERSION, VERSION) \
			or not _integer(raw.get("next_id"), 2, MAX_ID) or not raw.get("curated") is bool \
			or not raw.get("tanks") is Array or not raw.get("placed") is Dictionary:
		return {}
	if raw.tanks.is_empty() or raw.tanks.size() > MAX_TANKS or raw.placed.size() > MAX_ENTRIES:
		return {}
	var result := {"version": VERSION, "next_id": int(raw.next_id), "curated": raw.curated,
		"tanks": [], "placed": {}}
	var counts := {}
	for row: Variant in raw.tanks:
		if not row is Dictionary or row.size() != 2 or not _integer(row.get("id"), 1, result.next_id - 1) \
				or not row.get("name") is String or row.name != clean_name(row.name) \
				or counts.has(int(row.id)):
			return {}
		counts[int(row.id)] = 0
		result.tanks.append({"id": int(row.id), "name": row.name})
	if not counts.has(FIRST_ID) or (not result.curated and not raw.placed.is_empty()):
		return {}
	for key: Variant in raw.placed:
		var home: Variant = raw.placed[key]
		if not key is String or key.is_empty() or key.length() > MAX_KEY \
				or not _integer(home, 1, MAX_ID) or not counts.has(int(home)):
			return {}
		counts[int(home)] += 1
		if counts[int(home)] > CAPACITY:
			return {}
		result.placed[key] = int(home)
	return result


func _commit(value: Dictionary) -> Error:
	if load_error != OK:
		return load_error
	var next := _normal(value)
	if next.is_empty():
		return ERR_INVALID_DATA
	var text := JSON.stringify(next, "", true, true)
	var digest := text.sha256_text()
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_INVALID_DATA
	var error := _check_current()
	if error != OK:
		return error
	var pending := _stage(_path, text)
	if pending.is_empty():
		return ERR_FILE_CANT_WRITE
	# Keep the last good file as the backup before replacing it.
	if not _digest.is_empty() and _backup_digest != _digest:
		var previous := _read(_path)
		var copy := _stage(_path + ".bak", previous.text) if previous.digest == _digest else ""
		if copy.is_empty() or DirAccess.rename_absolute(copy, _path + ".bak") != OK:
			_discard(copy)
			_discard(pending)
			return ERR_FILE_CANT_WRITE
		_backup_digest = _digest
	error = _check_current()
	if error == OK:
		error = DirAccess.rename_absolute(pending, _path)
		if error == OK and FileAccess.get_sha256(_path) != digest:
			error = ERR_BUSY
	_discard(pending)
	if error != OK:
		return error
	_digest = digest
	_data = next
	return OK


func _check_current() -> Error:
	for file: String in [_path, _path + ".bak"]:
		var seen := _read(file)
		if seen.error != OK:
			return seen.error
		if seen.digest != (_digest if file == _path else _backup_digest):
			return ERR_BUSY
	return OK


## A fresh staging name each time: an abandoned one is never read or reused.
static func _stage(target: String, text: String) -> String:
	var pending := "%s.tmp-%s" % [target, Crypto.new().generate_random_bytes(8).hex_encode()]
	if FileAccess.file_exists(pending) or DirAccess.dir_exists_absolute(pending):
		return ""
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return ""
	var stored := file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK or FileAccess.get_sha256(pending) != text.sha256_text():
		_discard(pending)
		return ""
	return pending


static func _discard(path: String) -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


static func _read(path: String) -> Dictionary:
	var result := {"present": false, "error": OK, "digest": "", "data": {}, "text": ""}
	if DirAccess.dir_exists_absolute(path):
		result.error = ERR_FILE_CANT_READ
		return result
	if not FileAccess.file_exists(path):
		return result
	result.present = true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.error = ERR_FILE_CANT_READ
		return result
	var length := file.get_length()
	if length <= 0 or length > MAX_BYTES:
		file.close()
		result.error = ERR_FILE_CORRUPT
		return result
	var raw := file.get_buffer(length)
	file.close()
	if raw.size() != length:
		result.error = ERR_FILE_CANT_READ
		return result
	var text := raw.get_string_from_utf8()
	var parser := JSON.new()
	if text.to_utf8_buffer() != raw or parser.parse(text) != OK:
		result.error = ERR_FILE_CORRUPT
		return result
	var data := _normal(parser.data)
	if data.is_empty():
		result.error = ERR_FILE_CORRUPT
		return result
	result.digest = text.sha256_text()
	result.text = text
	result.data = data
	return result
