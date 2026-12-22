extends RefCounted
## What the angler has earned and bought: points, bags of bait, the small live
## fish in the bucket and the hooks in the box. Kept beside the save it belongs
## to, like the catch log. Points are the game's own; nothing here is real money.
##
## A worm and the first hook are always there, so an empty purse never keeps
## anyone from fishing. A hook bought once is had for good, on every rod. Bait
## goes by the cast, and only where each bait has its own takers (Schools).
##
## ShopWallet is the older ledger for a protected profile, which the game as
## it ships never opens; its prices and records are not touched from here.

const Hooks := preload("res://scripts/fishing/Hooks.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const FREE := "worm"
const BAG := 10
const MOST := 200
const BAG_PRICES := {"paste": 15, "maggot": 15, "corn": 20, "shrimp": 35}
## About twenty of the fish that the size before it brings in.
const HOOK_PRICES := {3: 120, 7: 300, 9: 500, 12: 650}
## A kept fish up to this long can go on the hook again, alive.
const LIVE_CM := 13.0
const BUCKET := 20
## What a kept fish brings: its kind's worth (the catalogue) by how it has
## grown for its kind. In the aquarium it stays the angler's own, for less.
const TANK := .6
const SMALLEST := .6
const LARGEST := 2.0
## Requests of the log (Requests.LIST), paid once each.
const REQUESTS := {"crucian_first": 20, "kinds_5": 40, "shiri_mist": 40, "carp_bottom": 50, "mandarin_dropoff": 80,
	"bass_breakwater": 60, "crucian_big": 50, "goby_flood": 50, "catfish_night": 80, "nuchi_dawn": 50, "kinds_10": 80}
const MOST_POINTS := 9999999
const UNSAVED := "저장하지 못했어요. 저장 공간을 확인해 주세요"

var points := 0
## bait -> casts left.
var bait := {}
var hooks: Array[int] = [Hooks.DEFAULT]
## Requests that have been paid for.
var paid: Array[String] = []
var notice := ""
var path := ""
## True when the file could not be read: it is left as it is, and nothing new
## is written over it.
var locked := false
var _dirty := false


func _init(at := "") -> void:
	path = at
	if path.is_empty(): return
	var main := _read(path)
	if main.is_empty() and FileAccess.file_exists(path):
		locked = true
		main = _read(path + ".bak")
		notice = "지갑 파일을 읽지 못해 원본은 그대로 두었어요"
	elif main.is_empty():
		main = _read(path + ".bak")
	if not main.is_empty(): _take(main)


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".purse-v1.json"


# --- What is had ----------------------------------------------------------------

func has_hook(size: int) -> bool:
	return size in hooks


func left(id: String) -> int:
	return int(bait.get(id, 0))


func has_bait(id: String) -> bool:
	return id == FREE or left(id) > 0


# --- Earning --------------------------------------------------------------------

## What a fish of this row and length brings when it is kept there.
static func worth(row: Dictionary, cm: float, place: String) -> int:
	if place not in ["bag", "tank"]: return 0
	var grown := clampf(cm / maxf(1.0, float(row.get("nominal_cm", cm))), SMALLEST, LARGEST)
	return maxi(1, roundi(float(row.get("value", 0)) * grown * (TANK if place == "tank" else 1.0)))


func earn(amount: int) -> bool:
	var before := _data()
	points = mini(MOST_POINTS, points + maxi(0, amount))
	return _settled(before)


## Pays for every request done and not yet paid; returns what they came to.
func pay_requests(done: PackedStringArray) -> int:
	var before := _data()
	var sum := 0
	for id in done:
		if id in paid or not REQUESTS.has(id): continue
		paid.append(id)
		sum += int(REQUESTS[id])
	if sum == 0: return 0
	points = mini(MOST_POINTS, points + sum)
	return sum if _settled(before) else 0


## A small fish just kept goes into the bucket. True when there was room.
func keep_live(cm: float) -> bool:
	if cm > LIVE_CM or left(Baits.LIVE) >= BUCKET: return false
	var before := _data()
	bait[Baits.LIVE] = left(Baits.LIVE) + 1
	return _settled(before)


# --- Spending -------------------------------------------------------------------

## Why this cannot be bought now, or "" when it can.
func refusal(cost: int) -> String:
	if locked: return "지갑 파일을 읽지 못해 살 수 없어요"
	return "%d점이 모자라요" % (cost - points) if points < cost else ""


func buy_bag(id: String) -> String:
	if not BAG_PRICES.has(id): return "팔지 않아요"
	if left(id) + BAG > MOST: return "더 담을 수 없어요"
	var why := refusal(BAG_PRICES[id])
	if why != "": return why
	var before := _data()
	points -= int(BAG_PRICES[id])
	bait[id] = left(id) + BAG
	return "" if _settled(before) else UNSAVED


func buy_hook(size: int) -> String:
	if not HOOK_PRICES.has(size) or has_hook(size): return "이미 있어요"
	var why := refusal(HOOK_PRICES[size])
	if why != "": return why
	var before := _data()
	points -= int(HOOK_PRICES[size])
	hooks.append(size)
	hooks.sort()
	return "" if _settled(before) else UNSAVED


## One cast's worth. Written down with flush(), once the line is in again, so
## the splash never waits for the disk.
func use(id: String) -> void:
	if id == FREE or left(id) <= 0: return
	bait[id] = left(id) - 1
	_dirty = true


func flush() -> bool:
	if not _dirty: return true
	# Tried once; the next thing bought or earned writes it down again.
	_dirty = false
	return _save()


# --- The file -------------------------------------------------------------------

func _data() -> Dictionary:
	return {"version": 1, "points": points, "bait": bait.duplicate(), "hooks": hooks.duplicate(), "paid": paid.duplicate()}


func _take(from: Dictionary) -> void:
	points = int(from.points)
	bait = {}
	for id: String in from.bait: bait[id] = int(from.bait[id])
	hooks.assign(from.hooks.map(func(size: Variant) -> int: return int(size)))
	paid.assign(from.paid)


## Keeps the change if it could be written, else goes back to how it was.
func _settled(before: Dictionary) -> bool:
	if _save():
		_dirty = false
		return true
	_take(before)
	return false


func _save() -> bool:
	if path.is_empty(): return true
	if locked: return false
	var text := JSON.stringify(_data(), "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK: return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _whole(x: Variant, top: int) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= 0.0 and float(x) <= top and floorf(float(x)) == float(x)


## The file's contents, or {} for one that is missing or not a purse.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if d.get("version") != 1 or not _whole(d.get("points"), MOST_POINTS): return {}
	if not (d.get("bait") is Dictionary and d.get("hooks") is Array and d.get("paid") is Array): return {}
	for id: Variant in d.bait:
		if not (id is String and Baits.WORDS.has(id) and _whole(d.bait[id], MOST)): return {}
	for size: Variant in d.hooks:
		if not (_whole(size, 99) and int(size) in Hooks.ORDER): return {}
	if not d.hooks.any(func(size: Variant) -> bool: return int(size) == Hooks.DEFAULT): return {}
	for id: Variant in d.paid:
		if not (id is String and REQUESTS.has(id)): return {}
	return d
