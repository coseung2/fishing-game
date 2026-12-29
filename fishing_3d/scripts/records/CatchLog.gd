extends RefCounted
## The angler's own catch log: where, how and when each fish was caught, the
## longest of each fish (overall and at each place), and the conditions each
## fish has been caught under so far. It is separate from the catch journal
## (CatchJournal), which owns the collection, sales and rewards; nothing here
## changes those, and a failed write here never loses a catch there.
## One complete snapshot is staged in a .tmp beside the file, checked, and
## renamed over it after the previous file is copied to .bak. A file that
## cannot be read is never overwritten: the log turns read-only instead.

const VERSION := 1
const FILE := "catch_log_v1.json"
const DEFAULT_PATH := "user://" + FILE
## Recent catches kept in full. Records and learned conditions keep everything.
const RECENT := 200
const MAX_BYTES := 1024 * 1024
const MAX_CM := 1000.0
const MAX_WORD := 48
## Kinds of one condition kept per fish (places, rigs, ...).
const MAX_KINDS := 64
## How a catch was caught, in the order the log keeps and tells it.
const FIELDS := ["place", "spot", "rig", "bait", "time", "weather", "tide"]
const FIELD_WORDS := {"place": "장소", "spot": "자리", "rig": "채비", "bait": "미끼", "time": "시간", "weather": "날씨", "tide": "물때"}
## Where on the place's map the line lay (GeoFrame.grid_code). It is kept with
## the recent catches only: no condition to learn, and older logs have none.
const AT := "at"
const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const WORD_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_"
const OTHER_SAVES := ["reservoir_demo_v1.json", "aquarium_decor_v1.json"]
const SAVE_FAILED := "기록: 조과 일지를 저장하지 못했어요. 이번 물고기는 도감에 그대로 남아요."

var notice := ""
var load_error: Error = OK
## The reservoir's household (HomeWater), which some requests read beside the
## log, or null. It has a file of its own; the log never touches it.
var home = null
## What requests were paid for (Purse), or null: a request that counts fish stays
## done after those have gone from the catches kept in full.
var purse = null
var _path: String
var _data := _blank()
## The primary file as this log last read or wrote it, "" when there is none.
var _digest := ""


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	if not path.begins_with("user://") or path != path.simplify_path() or not path.ends_with(".json") \
			or path.get_file() in OTHER_SAVES:
		load_error = ERR_INVALID_PARAMETER
		notice = "조과 일지 저장 위치를 열 수 없어요."
		return
	var primary := _read(_path)
	if primary.present and primary.error == OK:
		_data = primary.data
		_digest = primary.digest
		return
	var backup := _read(_path + ".bak")
	if backup.present and backup.error == OK:
		_data = backup.data
		notice = "조과 일지 백업에서 %d마리 기록을 불러왔어요." % count()
	if primary.present:
		# Unreadable is not empty: keep the file as it is and only read.
		load_error = primary.error
		notice = "조과 일지를 읽지 못해 원본은 그대로 두었어요."
		if backup.present and backup.error == OK:
			notice += " 백업의 %d마리 기록만 볼 수 있어요." % count()


## The log kept beside a catch journal, named after it like the other files
## that belong to one save (ExtendedCollectionStore.path_for), so a test's or
## another map's save never shares the player's log.
static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".catch-log-v1.json"


static func _blank() -> Dictionary:
	return {"version": VERSION, "count": 0, "recent": [], "bests": {}, "place_bests": {}, "learned": {}}


## The catalog row of a species id, or -1. The log keys fish by species id;
## the screens and requests that read it share this one lookup.
static func catalog_row(catalog: Array, species_id: String) -> int:
	for i in catalog.size():
		if catalog[i] is Dictionary and str(catalog[i].get("species_id", "")) == species_id:
			return i
	return -1


static func is_word(x: Variant) -> bool:
	if not x is String or x.is_empty() or x.length() > MAX_WORD:
		return false
	for c in x:
		if not WORD_CHARS.contains(c):
			return false
	return true


static func _length(x: Variant) -> float:
	if not (x is float or x is int):
		return 0.0
	var cm := float(x)
	return cm if cm > 0.0 and cm <= MAX_CM and is_finite(cm) else 0.0


## A catch as the log keeps it, or {} when it names no fish or no length.
## Conditions that are missing or not plain ids are left out.
static func clean_entry(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not is_word(raw.get("species")) or _length(raw.get("cm")) <= 0.0:
		return {}
	var out := {"species": raw.species, "cm": snappedf(_length(raw.cm), 0.1)}
	if out.cm <= 0.0:
		out["cm"] = 0.1
	for field in FIELDS:
		if is_word(raw.get(field)):
			out[field] = raw[field]
	if is_word(raw.get(AT)) and GeoFrame.spot_of(raw[AT]).is_finite():
		out[AT] = raw[AT]
	return out


## A checked copy of a saved log, or {} when it is not one.
static func _normal(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var version: Variant = raw.get("version")
	if not (version is float or version is int) or float(version) != float(VERSION):
		return {}
	var out := _blank()
	var n: Variant = raw.get("count")
	if not (n is float or n is int) or float(n) < 0.0 or float(n) != floorf(float(n)):
		return {}
	out["count"] = int(n)
	if not raw.get("recent") is Array:
		return {}
	for key in ["bests", "place_bests", "learned"]:
		if not raw.get(key) is Dictionary:
			return {}
	if raw.recent.size() > RECENT:
		return {}
	for e in raw.recent:
		var entry := clean_entry(e)
		if entry.is_empty() or entry.size() != e.size():
			return {}
		out.recent.append(entry)
	for species in raw.bests:
		var top: Variant = raw.bests[species]
		if not is_word(species) or not top is Dictionary or _length(top.get("cm")) <= 0.0:
			return {}
		var kept := {"cm": _length(top.cm)}
		if top.has("place"):
			if not is_word(top.place):
				return {}
			kept["place"] = top.place
		out.bests[species] = kept
	for place in raw.place_bests:
		var row: Variant = raw.place_bests[place]
		if not is_word(place) or not row is Dictionary:
			return {}
		out.place_bests[place] = {}
		for species in row:
			if not is_word(species) or _length(row[species]) <= 0.0:
				return {}
			out.place_bests[place][species] = _length(row[species])
	for species in raw.learned:
		var seen: Variant = raw.learned[species]
		if not is_word(species) or not seen is Dictionary:
			return {}
		out.learned[species] = {}
		for field in seen:
			var kinds: Variant = seen[field]
			if not field in FIELDS or not kinds is Array or kinds.size() > MAX_KINDS:
				return {}
			for kind in kinds:
				if not is_word(kind):
					return {}
			out.learned[species][field] = kinds.duplicate()
	if out.count < out.recent.size():
		return {}
	return out


## How many fish the log holds, counting ones no longer kept in full.
func count() -> int:
	return int(_data.count)


## The latest catches, oldest first.
func recent() -> Array:
	return _data.recent.duplicate(true)


## How many of the latest catches are this fish from this place.
func caught(species: String, place: String) -> int:
	var n := 0
	for entry: Dictionary in _data.recent: n += int(entry.species == species and entry.get("place", "") == place)
	return n


## {cm, place} of the longest of this fish, or {}.
func best(species: String) -> Dictionary:
	return _data.bests.get(species, {}).duplicate()


## The longest of this fish caught at this place, or 0.
func best_at(place: String, species: String) -> float:
	return float(_data.place_bests.get(place, {}).get(species, 0.0))


## Avoid allocating a list of keys on each first-lesson check.
func species_count() -> int:
	return _data.bests.size()


## Fish with a record. The order is not kept across a reload.
func species() -> Array:
	return _data.bests.keys()


## place -> the longest of this fish caught there.
func places_for(species_id: String) -> Dictionary:
	var out := {}
	for place in _data.place_bests:
		if _data.place_bests[place].has(species_id):
			out[place] = float(_data.place_bests[place][species_id])
	return out


## field -> kinds this fish has been caught under, in the order first seen.
func learned(species: String) -> Dictionary:
	return _data.learned.get(species, {}).duplicate(true)


func is_read_only() -> bool:
	return load_error != OK


## Keeps one catch. Returns error (OK when saved), first (the first of this
## fish), best (longer than every earlier one), place_best (longest of this
## fish here, where the place is known), previous_cm (the earlier best, or
## 0), and learned (conditions this fish had not been caught under before).
## Nothing is adopted unless the whole snapshot was written.
func add(raw: Dictionary) -> Dictionary:
	var out := {"error": OK, "first": false, "best": false, "place_best": false, "previous_cm": 0.0, "learned": []}
	if load_error != OK:
		out["error"] = load_error
		return out
	var entry := clean_entry(raw)
	if entry.is_empty():
		out["error"] = ERR_INVALID_DATA
		return out
	var next := _data.duplicate(true)
	var species: String = entry.species
	var cm: float = entry.cm
	next["count"] = int(next.count) + 1
	next.recent.append(entry)
	while next.recent.size() > RECENT:
		next.recent.pop_front()
	var before: Dictionary = next.bests.get(species, {})
	out["first"] = before.is_empty()
	out["previous_cm"] = float(before.get("cm", 0.0))
	if out.first or cm > out.previous_cm:
		out["best"] = true
		next.bests[species] = {"cm": cm}
		if entry.has("place"):
			next.bests[species]["place"] = entry.place
	if entry.has("place"):
		var here: Dictionary = next.place_bests.get(entry.place, {})
		if cm > float(here.get(species, 0.0)):
			out["place_best"] = true
			here[species] = cm
			next.place_bests[entry.place] = here
	var seen: Dictionary = next.learned.get(species, {})
	for field in FIELDS:
		if not entry.has(field):
			continue
		var kinds: Array = seen.get(field, [])
		if not entry[field] in kinds and kinds.size() < MAX_KINDS:
			kinds.append(entry[field])
			seen[field] = kinds
			out.learned.append(field)
	next.learned[species] = seen
	var error := _commit(next)
	if error != OK:
		out["error"] = error
		return out
	_data = next
	return out


## The one line a catch earns in the notice, or "" when there is no news.
static func news(result: Dictionary, fish_name: String, cm: float) -> String:
	if result.get("error", OK) != OK:
		return SAVE_FAILED
	var told := "%.1fcm" % cm
	if result.get("first", false):
		return "기록: %s 첫 조과 %s" % [fish_name, told]
	if result.get("best", false):
		return "기록: %s 개인 최고 %s (이전 %.1fcm)" % [fish_name, told, float(result.get("previous_cm", 0.0))]
	if result.get("place_best", false):
		return "기록: 여기서 잡은 %s 중 가장 커요 %s" % [fish_name, told]
	var fields: Array = result.get("learned", [])
	if not fields.is_empty():
		var words := PackedStringArray()
		for field in fields:
			words.append(FIELD_WORDS.get(field, field))
		var listed := _list_words(words)
		return "기록: %s%s 무는 %s%s 새로 알았어요" % [fish_name, _subject(fish_name), listed, _object(listed)]
	return ""


## "자리와 채비" for two, "장소, 자리, 채비" for more, natural Korean listing.
static func _list_words(words: PackedStringArray) -> String:
	if words.size() <= 1:
		return "" if words.is_empty() else words[0]
	if words.size() == 2:
		return "%s%s %s" % [words[0], "과" if _final_consonant(words[0]) else "와", words[1]]
	return ", ".join(words)


static func _final_consonant(word: String) -> bool:
	if word.is_empty():
		return false
	var code := word.unicode_at(word.length() - 1)
	return code >= 0xAC00 and code <= 0xD7A3 and (code - 0xAC00) % 28 != 0


static func _subject(word: String) -> String:
	return "이" if _final_consonant(word) else "가"


static func _object(word: String) -> String:
	return "을" if _final_consonant(word) else "를"


func _commit(next: Dictionary) -> Error:
	var text := JSON.stringify(next, "", true, true)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	var digest := text.sha256_text()
	var current := _read(_path)
	if current.error != OK or current.digest != _digest:
		return ERR_BUSY
	var pending := _path + ".tmp"
	var error := _stage(pending, text, digest)
	if error == OK and current.present:
		var backup := _path + ".bak.tmp"
		error = _stage(backup, current.text, current.digest)
		if error == OK:
			error = DirAccess.rename_absolute(backup, _path + ".bak")
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup)
	if error == OK and _read(_path).digest != _digest:
		error = ERR_BUSY
	if error == OK:
		error = DirAccess.rename_absolute(pending, _path)
	if error == OK and FileAccess.get_sha256(_path) != digest:
		error = ERR_BUSY
	if FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	if error == OK:
		_digest = digest
	return error


func _stage(path: String, text: String, digest: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	var error := file.get_error()
	file.close()
	if error == OK and FileAccess.get_sha256(path) != digest:
		error = ERR_FILE_CANT_WRITE
	return error


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"present": false, "error": OK, "digest": "", "text": "", "data": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"present": true, "error": FileAccess.get_open_error(), "digest": "?", "text": "", "data": {}}
	if file.get_length() > MAX_BYTES:
		return {"present": true, "error": ERR_FILE_CORRUPT, "digest": "?", "text": "", "data": {}}
	var text := file.get_as_text()
	file.close()
	# JSON.parse() reports a bad file by its return value; parse_string()
	# would also print an engine error for a file the log only refuses.
	var json := JSON.new()
	var data := _normal(json.data) if json.parse(text) == OK else {}
	return {"present": true, "error": OK if not data.is_empty() else ERR_FILE_CORRUPT,
		"digest": text.sha256_text(), "text": text, "data": data}
