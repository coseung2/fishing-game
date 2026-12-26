extends RefCounted
## The auction hall's board at Solbaram harbour. Each day it tells which fish
## the boats brought in plenty and which three are scarce. The plentiful ones
## bite better off the breakwater that day; a scarce one, weighed at the hall's
## desk, counts for two to four times its worth in points. A kept fish has had
## its worth already (Purse.settle), so the desk adds only what is over that,
## and never takes any back. The fish stays in every record.
##
## Points are a measure, not money, and nothing on the screen speaks of
## selling: an angler's catch may not be sold (Fishing Management and Promotion
## Act, art. 7-2). See docs/place-purpose/estuary_breakwater.md.
##
## The board is worked out from the player's own date, so nothing has to be
## saved for it to say the same all day. What has to be saved is beside
## the save, in a small book of the day: how many fish had been paid for when
## the day's first one was kept, and the marks of those weighed. A fish is
## today's when its mark came into the purse after that. So an old fish is
## never fresh, whatever the clock is turned to, and a fish weighed once lies
## before the next day's start for good.

const Purse := preload("res://scripts/shop/Purse.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const PLACE := "estuary_breakwater"
## Korean sea and river fish that boats and farms bring to port auctions and
## fish markets as food. Left out, though Korean: whatever the catalogue marks as
## protected; pollack (no catching at all since 2019), bluefin tuna (caught by
## quota), eel, dace, longtooth and redspotted grouper (dwindling or guarded in
## places), pufferfish (poison); the salmon row, which
## stands for several fish; and small fish nobody brings to an auction.
const KNOWN := [
	# The breakwater's own.
	"mid_latitude_bass", "bengedom", "bollak", "bungjangeo", "dorumuk", "gamseongdom", "godeungeo", "hakgongchi", "imyeonsueo",
	"jeongaengi", "jopibollak", "jwichi", "jwinoraemi", "noraemi",
	# The tidal creek's.
	"baendaengi", "gasungeo", "jeoneo", "jjangttungeo", "munjeolmangduk", "sungeo", "ungeo",
	# The open sea's.
	"bangeo", "bulbollak", "busiri", "chamjogi", "daegu", "gadarangeo", "galchi", "jaetbangeo", "mineo", "nunbolde", "okdom", "samchi",
	# Jeju's.
	"benjari", "borimyeol", "chamdom", "dokgasichi", "doldom", "gaebollak", "jaridom", "maljwichi", "neungseongeo", "samsegi", "seongdae",
	"sseombaengi",
	# Lakes and rivers'.
	"mid_latitude_carp", "mid_latitude_catfish", "crucian_carp", "northern_snakehead", "bingeo", "mandarin_fish", "dongjagae",
	"misgurnus_mizolepis",
]
## No fish this long or shorter may be kept (cm): those the reference confirms.
const TOO_SMALL := {"gamseongdom": 25, "jopibollak": 23, "jwinoraemi": 20, "mid_latitude_bass": 30}
## Months in which a kind may not be caught, so the board never asks for it.
const CLOSED := {"jwinoraemi": [11, 12], "galchi": [7], "mandarin_fish": [5, 6]}
## By rarity: the call from and to, in halves, and how many are weighed. A dear
## fish is called at less over its worth, or one good day would buy the shop.
const CALLS := {"common": [3.0, 4.0, 2, 3], "uncommon": [2.5, 3.5, 1, 2], "rare": [2.0, 2.5, 1, 1]}
## On about half the days one of the three has to be a good size: this share
## of its kind's usual length, and the call is half a time higher.
const SIZED := .5
const GOOD_SIZE := [.9, 1.0, 1.1]
## What came in plenty is about off the breakwater too, and what is scarce less.
const PLENTY := 1.4
const SCARCE := .7
const UNSAVED := "저장하지 못했어요. 저장 공간을 확인해 주세요"
const UNREAD := "위판장 장부를 읽지 못해 원본은 그대로 두었어요"

var path := ""
## True when the book could not be read: it is left as it is, and the hall
## weighs nothing.
var locked := false
var _day := {}
## The day's start is known but not yet written down.
var _unwritten := false
## The book as this game last read or wrote it, "" when there is none.
var _digest := ""
## True when a good backup could not be put back in place: the next save
## replaces the hurt original without copying it over that backup.
var _backup_hurt := false
## The stamp book beside the save, once the game has made it. A failed stamp
## write leaves its entries in the day's book, and this fills them later.
var _stamps = null


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".market-v1.json"


## The stamp book's pending entries are filled on the next start or weighing.
func attach_stamps(stamps) -> bool:
	_stamps = stamps
	return _reconcile_stamps(stamps)


## Made before anything is written to the purse: a weighing cut off between the two
## files is told by whether the purse has changed since.
func _init(at := "", purse: Purse = null) -> void:
	path = at
	_load()
	if locked or not _day.has("open"): return
	if purse != null and _digest_of(purse.path) == _day.open.purse:
		# Never paid for, so never weighed.
		var count := mini(maxi(0, int(_day.open.count)), _day.weighed.size())
		var rolled := {}
		for at_index in range(_day.weighed.size() - count, _day.weighed.size()):
			var one: Variant = _day.weighed[at_index]
			if one is Dictionary: rolled[str(one.get("mark", ""))] = true
		_day.weighed.resize(_day.weighed.size() - count)
		if _day.get("pending_stamps") is Array:
			var kept := []
			for one: Variant in _day.pending_stamps:
				if one is Dictionary and rolled.has(str(one.get("mark", ""))): continue
				kept.append(one)
			if kept.is_empty(): _day.erase("pending_stamps")
			else: _day["pending_stamps"] = kept
	_day.erase("open")
	_write(_day)


# --- What the hall calls ----------------------------------------------------------

## The player's own date, as a count of days.
static func today() -> int:
	return int(Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system()) / 86400.0)


## The day's board. scarce: three of {row, species, times, most, min_cm (from
## this length, 0 for any), over (longer than this, 0 for any), here}, the first
## of which bites at the breakwater itself and the second only elsewhere.
## plenty: two or three rows of the breakwater's own.
static func board(day: int, catalog: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("market %d" % day)
	var month: int = Time.get_date_dict_from_unix_time(day * 86400).month
	var local: Array = MapCatalog.find(PLACE).species
	var here := []
	var away := []
	for row in catalog.size():
		var id := str(catalog[row].get("species_id", ""))
		if id not in KNOWN or month in CLOSED.get(id, []): continue
		(here if row < local.size() and local[row] > 0 else away).append(row)
	var out := []
	var taken := []
	for pool: Array in [here, away, here + away]:
		var open := pool.filter(func(row: int) -> bool: return row not in taken)
		if open.is_empty(): continue
		var row: int = open[rng.randi() % open.size()]
		taken.append(row)
		var call: Array = CALLS.get(str(catalog[row].get("rarity", "common")), CALLS.common)
		out.append({"row": row, "species": str(catalog[row].species_id), "times": call[0] + .5 * rng.randi_range(0, roundi((call[1] - call[0]) * 2.0)),
			"most": rng.randi_range(call[2], call[3]), "min_cm": 0, "over": int(TOO_SMALL.get(str(catalog[row].species_id), 0)), "here": row in here})
	if not out.is_empty() and rng.randf() < SIZED:
		var one: Dictionary = out[rng.randi() % out.size()]
		one.min_cm = maxi(one.over + 1, roundi(float(catalog[one.row].get("nominal_cm", 1)) * GOOD_SIZE[rng.randi() % GOOD_SIZE.size()]))
		one.times = minf(4.0, one.times + .5)
	var plenty := []
	var left := here.filter(func(row: int) -> bool: return row not in taken and catalog[row].get("rarity", "") != "rare")
	for i in mini(left.size(), rng.randi_range(2, 3)): plenty.append(left.pop_at(rng.randi() % left.size()))
	return {"scarce": out, "plenty": plenty}


## The breakwater's own odds on that day; any other place's as they are. Only
## the shares change: a cast still draws once, and nobody is left out.
static func odds_here(place: String, weights: Array, day: int, catalog: Array) -> Array:
	if place != PLACE or weights.is_empty(): return weights
	var out := weights.duplicate()
	var says := board(day, catalog)
	for row: int in says.plenty: out[row] *= PLENTY
	for one: Dictionary in says.scarce:
		if one.here: out[one.row] *= SCARCE
	return out


static func fits(want: Dictionary, cm: float) -> bool:
	return cm >= want.min_cm and (want.over == 0 or cm > want.over)


## What the desk adds to what the fish brought when it was kept.
static func gain(row: Dictionary, cm: float, times: float) -> int:
	var had := Purse.worth(row, cm, "bag")
	return maxi(0, roundi(had * times) - had)


# --- The day's fish ---------------------------------------------------------------

## Called before a fish goes into the records: the day's first one starts its
## page of the book. `records` is what was already kept before the day began,
## so a fish whose worth was settled late is not taken for today's.
func mind_day(day: int, purse: Purse, records: Dictionary = {}) -> void:
	if locked or purse == null: return
	_reconcile_stamps()
	if int(_day.get("day", -1)) == day:
		if _unwritten: _unwritten = not _write(_day)
		return
	var pending: Array = []
	if _day.get("pending_stamps") is Array:
		pending = _day.pending_stamps.duplicate(true)
	var from := {}
	for kind: String in purse.settled: from[kind] = purse.settled[kind].length() / Purse.MARK
	var already := []
	for kind: String in records:
		var rows: Variant = records[kind]
		if not rows is Array: continue
		for mark: String in Purse._marks(rows): already.append(mark)
	_day = {"version": 1, "day": day, "from": from, "weighed": [], "already": already}
	if not pending.is_empty(): _day["pending_stamps"] = pending
	_unwritten = not _write(_day)


## The day's three with what of today's catch can be weighed, the largest
## first: each one of board().scarce with done (how many were weighed already),
## ready ([{cm, mark}]), small (how many are too short) and points.
func lines(day: int, records: Dictionary, catalog: Array, purse: Purse) -> Array:
	var fresh := _fresh(day, records, purse)
	var gone := {}
	var weighed: Array = _day.get("weighed", []) if int(_day.get("day", -1)) == day else []
	for one: Dictionary in weighed: gone[one.mark] = true
	var out := []
	for want: Dictionary in board(day, catalog).scarce:
		want.done = weighed.filter(func(one: Dictionary) -> bool: return one.species == want.species).size()
		var caught: Array = fresh.filter(func(one: Dictionary) -> bool: return one.row == want.row and not gone.has(one.mark))
		var ready: Array = caught.filter(func(one: Dictionary) -> bool: return fits(want, one.cm))
		want.small = caught.size() - ready.size()
		ready.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.cm > b.cm or (a.cm == b.cm and a.mark < b.mark))
		want.ready = ready.slice(0, maxi(0, want.most - want.done))
		want.points = 0
		for one: Dictionary in want.ready: want.points += gain(catalog[want.row], one.cm, want.times)
		out.append(want)
	return out


## Weighs everything the desk takes today: {count, points, why}, why being
## "" when it went well. Both files change or neither does. When a stamp book
## is given, the stamp values are kept in the book's optional pending field
## until the stamp book can take them; filling them later never adds points.
func weigh(day: int, records: Dictionary, catalog: Array, purse: Purse, stamps = null) -> Dictionary:
	var out := {"count": 0, "points": 0, "why": ""}
	if locked or purse == null or purse.locked:
		out.why = UNREAD if locked else "지갑 파일을 읽지 못해 점수를 드릴 수 없어요"
		return out
	if stamps != null: _stamps = stamps
	var book = stamps if stamps != null else _stamps
	if book != null: _reconcile_stamps(book)
	var before := _day
	var next := _day.duplicate(true)
	var sum := 0
	var count := 0
	for line: Dictionary in lines(day, records, catalog, purse):
		sum += line.points
		for one: Dictionary in line.ready:
			next.weighed.append({"mark": one.mark, "species": line.species})
			if book != null:
				var pending: Array = next.get("pending_stamps", []) if next.get("pending_stamps") is Array else []
				pending.append({"mark": one.mark, "species": line.species, "day": day, "cm": float(one.cm)})
				next["pending_stamps"] = pending
			count += 1
	if count == 0: return out
	next.open = {"purse": _digest_of(purse.path), "count": count}
	if not _write(next):
		out.why = UNSAVED
		return out
	if not purse.earn(sum):
		# Should this not be written either, the next start sees that the purse
		# never changed and takes the weighing back.
		_write(before)
		out.why = UNSAVED
		return out
	next.erase("open")
	_day = next
	_write(next)
	if book != null: _reconcile_stamps(book)
	out.count = count
	out.points = sum
	return out


## Fills the stamp book from what the day's book kept when an earlier stamp
## write or load could not take it. Never earns points or weighs a fish again.
func _reconcile_stamps(stamps = null) -> bool:
	var book = stamps if stamps != null else _stamps
	if book == null or locked: return false
	var pending: Variant = _day.get("pending_stamps", [])
	if not pending is Array or pending.is_empty(): return true
	var day := int(_day.get("day", 0))
	if day < 0: day = 0
	if not book.record(day, pending): return false
	var cleared: Dictionary = _day.duplicate(true)
	cleared.erase("pending_stamps")
	if not _write(cleared): return false
	_day = cleared
	return true


## Today's kept fish that lie in the bag: {row, cm, mark}.
func _fresh(day: int, records: Dictionary, purse: Purse) -> Array:
	var out := []
	if locked or purse == null or int(_day.get("day", -1)) != day: return out
	var already := {}
	for mark: Variant in _day.get("already", []): already[str(mark)] = true
	for kind: String in records:
		if not _day.from.has(kind) or not purse.settled.has(kind): continue
		var new := {}
		var known: String = purse.settled[kind]
		for at in range(int(_day.from[kind]) * Purse.MARK, known.length(), Purse.MARK): new[known.substr(at, Purse.MARK)] = true
		if new.is_empty(): continue
		var marks := Purse._marks(records[kind])
		for i in marks.size():
			var rec: Dictionary = records[kind][i]
			if new.has(marks[i]) and not already.has(marks[i]) and rec.get("place", "") == "bag": out.append({"row": int(rec.id), "cm": float(rec.cm), "mark": marks[i]})
	return out


# --- The file ---------------------------------------------------------------------

func _load() -> void:
	_day = {}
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
			# A missing book with no backup is a fresh save; a hurt one is locked.
			locked = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
			return
	if from_bak:
		# Put the good backup back in the original's place. If that cannot be
		# written now, keep the backup whole and replace the original on save.
		_backup_hurt = not _restore()
	_day = main
	_digest = _digest_of(path)


## Writes the backup's own text back to the book's path.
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


## Written whole beside the book and then put in its place. Refused when
## another window has written in it meanwhile; what that one wrote is read then.
func _write(data: Dictionary) -> bool:
	if path.is_empty(): return true
	if locked: return false
	if _digest_of(path) != _digest:
		_load()
		return false
	var text := JSON.stringify(data, "", true, true)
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


## The book's contents, or {} for one that is not a day's page.
static func _read(at: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not Purse._whole(d.get("day"), 10000000) or not d.get("from") is Dictionary or not d.get("weighed") is Array: return {}
	for kind: Variant in d.from:
		if not (kind is String and Purse._whole(d.from[kind], 100000000)): return {}
	for one: Variant in d.weighed:
		if not (one is Dictionary and one.get("mark") is String and one.mark.length() == Purse.MARK and one.get("species") is String): return {}
	if d.has("already"):
		if not d.already is Array: return {}
		for mark: Variant in d.already:
			if not (mark is String and mark.length() == Purse.MARK): return {}
	if d.has("pending_stamps"):
		if not d.pending_stamps is Array: return {}
		for entry: Variant in d.pending_stamps:
			if not entry is Dictionary: return {}
			if not (entry.get("mark") is String and entry.mark.length() == Purse.MARK): return {}
			if not (entry.get("species") is String and not str(entry.species).is_empty()): return {}
			if not Purse._whole(entry.get("day"), 10000000): return {}
			var cm: Variant = entry.get("cm")
			if not (typeof(cm) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(cm)) and float(cm) > 0.0 and float(cm) <= 1000.0): return {}
	if d.has("open"):
		if not (d.open is Dictionary and d.open.get("purse") is String and Purse._whole(d.open.get("count"), d.weighed.size())): return {}
	return d
