extends RefCounted
## What came up that was no fish: how many of each kind, the largest, and the
## ones taken home. Kept beside the save in a file of its own, staged, checked
## and renamed over as HomeWater's is; one that cannot be read is left alone.

const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
const UNREAD := "건져 올린 것 기록을 읽지 못해 원본은 그대로 두었어요"
const UNSAVED := "건져 올린 것 기록을 저장하지 못했어요. 저장 공간을 확인해 주세요"
const MOST := 200
const RETRY_MS := 5000

## {kind: {times, cm}}
var seen := {}
## [{kind, cm, kg, seed, on, place}]
var kept: Array[Dictionary] = []
## Bait that is still to be paid for: [{serial, bait, n}]. Written down with the
## haul itself, and struck out once the purse has it (Purse.pay_haul).
var owed: Array[Dictionary] = []
var notice := ""
var path := ""
var locked := false
var _dirty := false
var _retry_at := 0


func _init(at := "") -> void:
	path = at
	if path.is_empty(): return
	var from := _read(path)
	if from.is_empty():
		locked = FileAccess.file_exists(path)
		if locked: notice = UNREAD
		from = _read(path + ".bak")
	if from.is_empty(): return
	for id: String in from.seen: seen[id] = {"times": int(from.seen[id].times), "cm": float(from.seen[id].cm)}
	for one: Dictionary in from.kept:
		kept.append({"kind": one.kind, "cm": float(one.cm), "kg": float(one.kg), "seed": int(one.seed), "on": int(one.on), "place": one.place})

	for one: Dictionary in from.get("owed", []): owed.append({"serial": int(one.serial), "bait": one.bait, "n": int(one.n)})


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".bycatch-v1.json"


## True when none of its kind had come up before.
func note(one: Bycatch) -> bool:
	if locked: return false
	var was: Dictionary = seen.get(one.kind, {"times": 0, "cm": 0.0})
	seen[one.kind] = {"times": int(was.times) + 1, "cm": maxf(was.cm, snappedf(one.size * 100.0, .1))}
	_dirty = true
	return int(was.times) == 0


func keep(one: Bycatch, place: String, on: int) -> void:
	if locked: return
	kept.append({"kind": one.kind, "cm": snappedf(one.size * 100.0, .1), "kg": snappedf(one.kg, .01), "seed": one.seed_, "on": on, "place": place})
	if kept.size() > MOST: kept.pop_front()
	_dirty = true


func owe(serial: int, bait: String, n: int) -> void:
	if locked: return
	owed.append({"serial": serial, "bait": bait, "n": n})
	_dirty = true


func struck_out(serial: int) -> void:
	owed = owed.filter(func(one: Dictionary) -> bool: return one.serial != serial)
	_dirty = true


## False while there is still something to write.
func flush(now := false) -> bool:
	if not _dirty or locked: return true
	if not now and Time.get_ticks_msec() < _retry_at: return false
	_dirty = not _save()
	if _dirty: _retry_at = Time.get_ticks_msec() + RETRY_MS
	return not _dirty


func _save() -> bool:
	if path.is_empty(): return true
	var text := JSON.stringify({"version": 1, "seen": seen, "kept": kept, "owed": owed}, "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK: return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _number(x: Variant, low: float, top: float) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= low and float(x) <= top


static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not d.get("seen") is Dictionary or not d.get("kept") is Array or d.kept.size() > MOST: return {}
	for id: Variant in d.seen:
		var one: Variant = d.seen[id]
		if not (Bycatch.KINDS.has(id) and one is Dictionary and _number(one.get("times"), 1, 1e9) and _number(one.get("cm"), 0, 1000)): return {}
	for one: Variant in d.kept:
		if not (one is Dictionary and Bycatch.KINDS.has(one.get("kind")) and _number(one.get("cm"), 0, 1000) and _number(one.get("kg"), 0, 1000)
				and _number(one.get("seed"), 0, 1e9) and _number(one.get("on"), 0, 1e9) and one.get("place") is String): return {}
	if not d.get("owed", []) is Array or d.get("owed", []).size() > MOST: return {}
	for one: Variant in d.get("owed", []):
		if not (one is Dictionary and _number(one.get("serial"), 1, 1e9) and one.get("bait") == "shrimp" and _number(one.get("n"), 1, 20)): return {}
	return d
