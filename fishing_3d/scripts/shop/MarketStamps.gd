extends RefCounted
## The stamps the auction hall's scale leaves in the fish book: for every
## kind weighed, the first day it went on the scale and the longest fish yet
## weighed. It lives beside the save in its own small file, apart from the
## day's book, and adds neither points nor anything else. Nothing weighed
## before stamps were kept is guessed at: the book starts empty.

const FishMarket := preload("res://scripts/shop/FishMarket.gd")

var path := ""
## True when neither the stamp file nor its backup could be read: it is left
## as it is and nothing new is written over it.
var locked := false
## species_id -> {day, cm}
var stamped := {}
var _digest := ""
var _backup_hurt := false


func _init(at := "") -> void:
	path = at
	_load()


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".market-stamps-v1.json"


static func date_words(day: int) -> String:
	var cal := Time.get_date_dict_from_unix_time(day * 86400)
	return "%d월 %d일" % [int(cal.month), int(cal.day)]


## What a kind's stamp holds, or {} when it has none yet.
func stamp(species_id: String) -> Dictionary:
	return stamped.get(species_id, {})


func has(species_id: String) -> bool:
	return stamped.has(species_id)


func for_row(row: int, catalog: Array) -> Dictionary:
	if row < 0 or row >= catalog.size(): return {}
	return stamp(str(catalog[row].get("species_id", "")))


## Kinds that can be called to the board and are in this catalogue.
static func known_in(catalog: Array) -> Dictionary:
	var out := {}
	for row: Variant in catalog:
		if not row is Dictionary: continue
		var id := str(row.get("species_id", ""))
		if id in FishMarket.KNOWN: out[id] = true
	return out


func total(catalog: Array) -> int:
	return known_in(catalog).size()


func count(catalog: Array = []) -> int:
	if catalog.is_empty():
		var all := 0
		for id: Variant in stamped:
			if str(id) in FishMarket.KNOWN: all += 1
		return all
	var known := known_in(catalog)
	var n := 0
	for id: Variant in stamped:
		if known.has(str(id)): n += 1
	return n


## Marks the kinds put on the scale on `day`: the first day sticks and only a
## longer fish replaces the length. An entry may carry its own `day` (a
## weighing recovered from the day's book), and an older day still becomes the
## first. Returns false when nothing could be saved.
func record(day: int, weighed: Array) -> bool:
	if locked or day < 0: return false
	var next := stamped.duplicate(true)
	var changed := false
	for one: Variant in weighed:
		if not one is Dictionary: continue
		var id := str(one.get("species", ""))
		var cm := float(one.get("cm", 0.0))
		var when := day
		if one.has("day"):
			var said: Variant = one.get("day")
			if not (typeof(said) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(said)) and float(said) >= 0.0 and floorf(float(said)) == float(said)): continue
			when = int(said)
		if id.is_empty() or id not in FishMarket.KNOWN or not is_finite(cm) or cm <= 0.0: continue
		var old: Dictionary = next.get(id, {})
		var first := when
		var best := cm
		if not old.is_empty():
			first = mini(int(old.get("day", when)), when)
			best = maxf(float(old.get("cm", 0.0)), cm)
		if not old.is_empty() and int(old.get("day", first)) == first and is_equal_approx(float(old.get("cm", best)), best): continue
		next[id] = {"day": first, "cm": best}
		changed = true
	if not changed: return true
	if not _write(next): return false
	stamped = next
	return true


func _load() -> void:
	stamped = {}
	_digest = ""
	locked = false
	_backup_hurt = false
	if path.is_empty(): return
	var main := _read(path)
	var from_bak := false
	if main.is_empty():
		var bak := _read(path + ".bak")
		if not bak.is_empty():
			main = bak
			from_bak = true
		else:
			locked = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
			return
	if from_bak:
		_backup_hurt = not _restore()
	stamped = main.stamps.duplicate(true)
	_digest = _digest_of(path)


func _restore() -> bool:
	var backup := path + ".bak"
	if not FileAccess.file_exists(backup): return false
	var text := FileAccess.get_file_as_string(backup)
	if text.is_empty(): return false
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _digest_of(at: String) -> String:
	return FileAccess.get_sha256(at) if not at.is_empty() and FileAccess.file_exists(at) else ""


## Written whole beside the stamp book and then put in its place, with the
## same temporary and backup steps as the day's book.
func _write(stamps: Dictionary) -> bool:
	if path.is_empty(): return true
	if locked: return false
	if _digest_of(path) != _digest:
		_load()
		return false
	var text := JSON.stringify({"version": 1, "stamps": stamps}, "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	if not _backup_hurt and FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK: return false
	if DirAccess.rename_absolute(tmp, path) != OK: return false
	_digest = text.sha256_text()
	_backup_hurt = false
	return true


## The stamp book's contents, or {} for one that is not a stamp book.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not d.get("stamps") is Dictionary: return {}
	for id: Variant in d.stamps:
		if not (id is String and not str(id).is_empty()): return {}
		var one: Variant = d.stamps[id]
		if not one is Dictionary: return {}
		var day: Variant = one.get("day")
		var cm: Variant = one.get("cm")
		if not (typeof(day) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(day)) and float(day) >= 0.0 and floorf(float(day)) == float(day)): return {}
		if not (typeof(cm) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(cm)) and float(cm) > 0.0 and float(cm) <= 1000.0): return {}
	return d
