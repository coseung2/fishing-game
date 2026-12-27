extends RefCounted
## The stone weir's own book, kept beside the save in its own small file
## (docs/place-purpose/tidal_flat.md section 9-6): which wall columns are
## missing a stone, the last tide seen, how many tides in a row ended with the
## wall whole, the largest fish scooped here, and what happened to the fish of
## the tide under way. Written whole to .tmp, checked, backed up to .bak and
## renamed over; when neither the file nor its backup can be read it is left
## untouched and locked. No other save file is read or written.

const Weir := preload("res://scripts/fishing/Weir.gd")

const UNREAD := "돌살 장부를 읽지 못해 원본은 그대로 두었어요"
const UNSAVED := "돌살 장부를 저장하지 못했어요. 저장 공간을 확인해 주세요"
## Fish of one tide are 3 to 7; indices beyond this can never be valid.
const MOST_FISH := 16

var path := ""
## True when neither the file nor its backup could be read: nothing is
## written over it and the weir runs on its in-memory state only.
var locked := false
var notice := ""
## The last good contents ({} when there were none).
var data := {}
var _digest := ""
var _backup_hurt := false


func _init(at := "") -> void:
	path = at
	_load()


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".weir-v1.json"


func has_data() -> bool:
	return not data.is_empty()


## Writes a whole new book (from Weir.to_state()). False when locked or when
## the book could not be written safely; `notice` then says why.
func save(next: Dictionary) -> bool:
	if locked:
		notice = UNREAD
		return false
	if path.is_empty(): return true
	if not _valid(next):
		notice = UNSAVED
		return false
	if _digest_of(path) != _digest:
		_load()
		notice = UNSAVED
		return false
	var text := JSON.stringify(next, "", true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		notice = UNSAVED
		return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text:
		notice = UNSAVED
		return false
	if not _backup_hurt and FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK:
		notice = UNSAVED
		return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		notice = UNSAVED
		return false
	data = next.duplicate(true)
	_digest = text.sha256_text()
	_backup_hurt = false
	notice = ""
	return true


func _load() -> void:
	_clear()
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
			if locked: notice = UNREAD
			return
	if from_bak:
		_backup_hurt = not _restore()
	data = _normalised(main)
	_digest = _digest_of(path)


func _clear() -> void:
	data = {}
	_digest = ""
	locked = false
	_backup_hurt = false
	notice = ""


## Puts the good backup back in place of a broken main file.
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


static func _whole(x: Variant, low := -2147483648.0, top := 2147483647.0) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= low and float(x) <= top and floorf(float(x)) == float(x)


## The book's contents, or {} for one that is not a weir book.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if not _valid(d): return {}
	return d


## A strict check of the file's shape; ints read back from JSON arrive as floats.
static func _valid(d: Dictionary) -> bool:
	if not _whole(d.get("version")) or int(d.get("version", 0)) != Weir.SAVE_VERSION: return false
	if not _whole(d.get("tide"), -1.0e12, 1.0e12): return false
	if not _whole(d.get("streak"), 0.0, 1000000.0): return false
	var stones: Variant = d.get("stones")
	if not stones is Array or (stones as Array).size() != Weir.COLUMNS: return false
	for one: Variant in stones:
		if not _whole(one, 0.0, 1.0): return false
	var big: Variant = d.get("biggest")
	if not big is Dictionary: return false
	if not (big as Dictionary).is_empty():
		var species: Variant = (big as Dictionary).get("species")
		var cm: Variant = (big as Dictionary).get("cm")
		if not (species is String and not str(species).is_empty() and str(species).length() <= 64): return false
		if not (typeof(cm) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(cm)) and float(cm) > 0.0 and float(cm) <= 1000.0): return false
	var pool: Variant = d.get("pool")
	if not pool is Dictionary: return false
	var p: Dictionary = pool
	if not _whole(p.get("tide"), -1.0e12, 1.0e12): return false
	if not p.get("trapped") is bool: return false
	var caught: Variant = _indices(p.get("caught"))
	var lost: Variant = _indices(p.get("lost"))
	if not (caught is Array and lost is Array): return false
	for i in caught:
		if i in lost: return false
	return true


## A list of whole indices 0..MOST_FISH-1 without repeats, or null.
static func _indices(v: Variant) -> Variant:
	if not v is Array: return null
	var out: Array[int] = []
	for one: Variant in v:
		if not _whole(one, 0.0, float(MOST_FISH - 1)): return null
		var i := int(one)
		if i in out: return null
		out.append(i)
	return out


## The same book with its numbers as ints and its lists as typed int lists.
static func _normalised(d: Dictionary) -> Dictionary:
	var stones: Array = []
	for one: Variant in d.stones: stones.append(int(one))
	var pool: Dictionary = d.pool
	var caught: Array = []
	for one: Variant in pool.caught: caught.append(int(one))
	var lost: Array = []
	for one: Variant in pool.lost: lost.append(int(one))
	var big: Dictionary = {}
	if not (d.biggest as Dictionary).is_empty():
		big = {"species": str(d.biggest.species), "cm": float(d.biggest.cm)}
	return {
		"version": Weir.SAVE_VERSION,
		"tide": int(d.tide),
		"streak": int(d.streak),
		"stones": stones,
		"biggest": big,
		"pool": {"tide": int(pool.tide), "caught": caught, "lost": lost, "trapped": bool(pool.trapped)},
	}
