extends RefCounted
## The reservoir's own household: every native fish the angler has let go
## there. Each lives on as the one fish it was (its seed keeps its looks),
## grows with the days, and may take the hook again at the length it has by
## then. Let go once more it is still the same fish; kept, it has left the water.
##
## A day is a day of the player's or a midnight of the outing's clock, as with
## the schools (Lake._day_out). Growth is worked out from the days alone; only
## which fish comes to the hook is by chance, on dice of its own, so the bites
## are the ones they were without it.
##
## Kept beside the save it belongs to, like the purse, and written the same way:
## staged, checked, renamed over, the last one kept as .bak. A file that cannot
## be read is left as it is, and the household is then only looked at.

const Profile := preload("res://scripts/data/SanbitCatchProfile.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")
const Individual := preload("res://scripts/data/Individual.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const PLACE := "sanbit_reservoir"
## In the reservoir's list, but brought to Korea from elsewhere: let go, they
## are not taken into the household.
const FOREIGN := ["bluegill", "largemouth_bass", "choeo", "baengnyeoneo"]
## With more than this many, the smallest for its kind of the commonest kind
## goes, never the one just let go.
const MOST := 40
## A fish let go does not bite again before the next day.
const REST := 1
## The chance that a bite of a kind is one of the household's, for each of
## that kind in it, and at most.
const EACH := .5
const TOP := .8
## A kind with some of the household rested bites this many times as readily,
## by how many of them there are, and is about on every day.
const PULL := [1.0, 3.0, 3.5, 4.0, 4.5, 5.0]
## How fast a fish nears the length its kind ends at (SizeClass): each day it
## goes this share of what is left, divided by the cube root of its kind's
## usual length. The small kinds are grown soon, the big ones take years.
const PACE := .12
const RETRY_MS := 5000
## The lodge names this many kinds of the household.
const NAMED := 5
const UNREAD := "저수지 장부를 읽지 못해 원본은 그대로 두었어요"
const UNSAVED := "저수지 장부를 저장하지 못했어요. 저장 공간을 확인해 주세요"

## [{species, cm, on, since, seed, first, times}]: how long it was when it was
## let go, the date of that (days since 1970), the water's own day, the date it
## was first let go, and how many times it has been met since.
var fish: Array[Dictionary] = []
## Days gone by on this water.
var days := 0
## Fish met again so far, and the largest the household has been. Neither goes
## down, so a request once done stays done.
var met := 0
var most := 0
## {species, was, cm, on} of the last one met again, or {}.
var last := {}
var notice := ""
var path := ""
## The file could not be read: nothing bites from it and nothing is written.
var locked := false
## True while something could not be written down.
var trouble := false
## The last date seen, and the midnights of this session counted so far.
var _date := 0
var _midnights := 0
var _dirty := false
var _retry_at := 0
var _dice := RandomNumberGenerator.new()


func _init(at := "") -> void:
	_dice.randomize()
	path = at
	if path.is_empty(): return
	var main := _read(path)
	if main.is_empty():
		locked = FileAccess.file_exists(path)
		if locked: notice = UNREAD
		main = _read(path + ".bak")
	if not main.is_empty(): _take(main)


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".reservoir-v1.json"


# --- The household ----------------------------------------------------------------

## The catalog row of a kind that stays in the reservoir, or -1.
static func row_of(species: String) -> int:
	if species in FOREIGN: return -1
	for row in MapCatalog.SANBIT.size():
		if MapCatalog.SANBIT[row] > 0 and str(Profile._rows[row].get("species_id", "")) == species: return row
	return -1


## Brings the water to this date, with so many midnights gone by in the game.
func turn(date: int, midnights: int) -> void:
	var gone := maxi(0, midnights - _midnights) + (maxi(0, date - _date) if _date > 0 else 0)
	_midnights = midnights
	# A day back is a journey west, and is not lived twice; more than that and
	# the clock had been wrong, which must not hold the water still till then.
	if date > _date or date < _date - 1: _date = date
	days += gone
	if gone > 0 and not fish.is_empty(): _dirty = true


## How long a fish of this row is, so many days after it was this long.
static func grown(row: int, cm: float, gone: int) -> float:
	var end := SizeClass.length_for(row, 1.0)
	if cm >= end or gone <= 0: return cm
	return snappedf(end - (end - cm) * exp(-PACE * gone / pow(Profile.nominal_cm_for(row), 1.0 / 3.0)), .1)


func length_of(one: Dictionary) -> float:
	return grown(row_of(one.species), one.cm, days - int(one.since))


## 0 for an empty water, 1 for a full household.
func share() -> float:
	return clampf(float(fish.size()) / MOST, 0.0, 1.0)


## How much more readily this kind bites for those of it that live here.
func pull(species: String) -> float:
	if locked or fish.is_empty(): return 1.0
	var rested := 0
	for one in fish: rested += int(one.species == species and days - int(one.since) >= REST)
	return PULL[mini(rested, PULL.size() - 1)]


## The one of the household that takes this bite, as {species, seed, cm: its
## length now, was: its length when let go, on: the date of that, days: since,
## first, times: with this one}.
## {} when it is another fish.
func meets(species: String) -> Dictionary:
	if locked: return {}
	var here := fish.filter(func(one: Dictionary) -> bool: return one.species == species and days - int(one.since) >= REST)
	if here.is_empty() or _dice.randf() >= minf(TOP, 1.0 - pow(1.0 - EACH, here.size())): return {}
	var one: Dictionary = here[_dice.randi() % here.size()]
	return {"species": species, "seed": one.seed, "cm": length_of(one), "was": one.cm, "on": one.on, "days": days - int(one.since), "first": one.first, "times": int(one.times) + 1}


## What became of a fish landed here: whether it was let go, and, if it is one
## met again, which (meets). False when it could not be written down yet.
func settle(species: String, cm: float, own_seed: int, let_go: bool, known := {}) -> bool:
	if locked: return true
	if not known.is_empty():
		met += 1
		last = {"species": species, "was": known.was, "cm": cm, "on": _date}
		_leave(species, known.seed)
		_dirty = true
	if let_go and row_of(species) >= 0:
		fish.append({"species": species, "cm": cm, "on": _date, "since": days, "seed": own_seed if own_seed > 0 else Individual.new_seed(),
			"first": known.get("first", _date), "times": known.get("times", 0)})
		while fish.size() > MOST: _make_room()
		most = maxi(most, fish.size())
		_dirty = true
	return flush(true)


## Takes out those the records show kept: the game closed before this was told.
func leave_kept(records: Array) -> void:
	if fish.is_empty() or locked: return
	var kept := {}
	for rec: Dictionary in records:
		if rec.get("place", "tank") != "release": kept[int(rec.get("appearance_seed", 0))] = int(rec.id)
	for one: Dictionary in fish.duplicate():
		if kept.get(one.seed, -1) == row_of(one.species): _leave(one.species, one.seed)


func _leave(species: String, own_seed: int) -> void:
	for i in fish.size():
		if fish[i].species == species and fish[i].seed == own_seed:
			fish.remove_at(i)
			_dirty = true
			return


func _make_room() -> void:
	var count := {}
	for one in fish: count[one.species] = int(count.get(one.species, 0)) + 1
	var going := 0
	var least := INF
	for i in fish.size() - 1:
		# The commonest kind first, then the smallest for its kind.
		var size: float = length_of(fish[i]) / Profile.nominal_cm_for(row_of(fish[i].species)) - 100.0 * int(count[fish[i].species])
		if size < least:
			least = size
			going = i
	fish.remove_at(going)


# --- Words for the lodge and the card ---------------------------------------------

static func date_text(on: int) -> String:
	var date := Time.get_date_dict_from_unix_time(on * 86400)
	return "%d월 %d일" % [date.month, date.day]


## How a fish met again has fared.
static func story(known: Dictionary) -> String:
	var more: float = snappedf(known.cm - known.was, .1)
	var said := "%s에 %.1fcm로 놓아줌.  %d일 동안 %s" % [date_text(known.on), known.was, known.days, "%.1fcm 자람" % more if more > 0.0 else "그대로"]
	return said if known.times < 2 else "%d번째 만남.  %s" % [known.times, said]


static func _name(species: String) -> String:
	return str(Profile._rows[row_of(species)].name)


## The rows of the lodge's page (StationShop.TABS).
func page() -> Array:
	var kinds := {}
	var largest := {}
	for one in fish:
		kinds[one.species] = int(kinds.get(one.species, 0)) + 1
		if largest.is_empty() or length_of(one) > length_of(largest): largest = one
	var out: Array = []
	if locked: out.append({"title": "저수지 장부", "text": UNREAD})
	out.append({"title": "저수지 식구", "text": "%d마리, %d종" % [fish.size(), kinds.size()] if not fish.is_empty()
		else "아직 없음. 여기서 놓아준 토종 물고기는 남아서 자람"})
	if kinds.size() > 1:
		var most_first := kinds.keys()
		most_first.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
		var said := ", ".join(most_first.slice(0, NAMED).map(func(id: String) -> String: return "%s %d" % [_name(id), kinds[id]]))
		out.append({"title": "누가 사는지", "text": said if kinds.size() <= NAMED else "%s 외 %d종" % [said, kinds.size() - NAMED]})
	if not largest.is_empty(): out.append({"title": "가장 큰 식구", "text": "%s %.1fcm" % [_name(largest.species), length_of(largest)]})
	if not last.is_empty():
		out.append({"title": "최근에 다시 만남", "text": "%s %s,  %.1fcm에서 %.1fcm로" % [date_text(last.on), _name(last.species), last.was, last.cm]})
	return out


# --- The file ---------------------------------------------------------------------

## False while there is still something to write. Tries again after a while, or
## at once with `now`.
func flush(now := false) -> bool:
	if not _dirty or locked: return true
	if not now and Time.get_ticks_msec() < _retry_at: return false
	trouble = not _save()
	_dirty = trouble
	if trouble: _retry_at = Time.get_ticks_msec() + RETRY_MS
	return not trouble


func _save() -> bool:
	if path.is_empty(): return true
	var text := JSON.stringify({"version": 1, "date": _date, "days": days, "met": met, "most": most, "last": last, "fish": fish}, "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK: return false
	return DirAccess.rename_absolute(tmp, path) == OK


func _take(from: Dictionary) -> void:
	_date = int(from.date)
	days = int(from.days)
	met = int(from.met)
	most = int(from.most)
	if not from.last.is_empty():
		last = {"species": from.last.species, "was": float(from.last.was), "cm": float(from.last.cm), "on": int(from.last.on)}
	for one: Dictionary in from.fish:
		fish.append({"species": one.species, "cm": float(one.cm), "on": int(one.on), "since": int(one.since), "seed": int(one.seed),
			"first": int(one.first), "times": int(one.times)})


static func _whole(x: Variant, low := 0, top := 2147483647) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= low and float(x) <= top and floorf(float(x)) == float(x)


static func _length(x: Variant) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) > 0.0 and float(x) <= 1000.0


static func _kind(x: Variant) -> bool:
	return x is String and row_of(x) >= 0


## The file's contents, or {} for one that is missing or not a household.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not d.get("fish") is Array or not d.get("last") is Dictionary: return {}
	if not ["date", "days", "met", "most"].all(func(key: String) -> bool: return _whole(d.get(key))): return {}
	var l: Dictionary = d.last
	if not l.is_empty() and not (_kind(l.get("species")) and _length(l.get("was")) and _length(l.get("cm")) and _whole(l.get("on"))): return {}
	if d.fish.size() > MOST: return {}
	for one: Variant in d.fish:
		if not (one is Dictionary and _kind(one.get("species")) and _length(one.get("cm")) and _whole(one.get("on"))
				and _whole(one.get("since"), 0, int(d.days)) and _whole(one.get("seed"), 1)
				and _whole(one.get("first")) and _whole(one.get("times"))): return {}
	return d
