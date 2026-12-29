extends RefCounted
## What the angler has earned and bought: points, bags of bait, the small live
## fish in the bucket and the hooks in the box. Kept beside the save it belongs
## to, like the catch log. It is the game's own money; nothing here is real.
## The file and the code count it in points; an angler sees won(), WON to a point.
##
## A worm and the first hook are always there, so an empty purse never keeps
## anyone from fishing. A hook bought once is had for good, on every rod. Bait
## goes by the cast, and only where each bait has its own takers (Schools);
## krill and chum go by the cast wherever they are thrown (Chum).
##
## ShopWallet is the older ledger for a protected profile, which the game as
## it ships never opens; its prices and records are not touched from here.

const Hooks := preload("res://scripts/fishing/Hooks.gd")
const GearStages := preload("res://scripts/fishing/GearStages.gd")
const Teeth := preload("res://scripts/fishing/Teeth.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const FREE := "worm"
const BAG := 10
const MOST := 200
const BAG_PRICES := {"paste": 15, "maggot": 15, "corn": 20, "shrimp": 35, "chum": 15}
## User-approved independent upgrade prices, in points (100 won each).
## Size 3 is the smaller-mouth side step.
const HOOK_PRICES := {3: 60, 7: 120, 9: 180, 12: 220, 16: 400}
const GEAR_KINDS := [&"line", &"rod", &"reel"]
const GEAR_PRICES := {&"line": [0,60,90,130,400], &"rod": [0,120,300,500], &"reel": [0,180,700]}
const GEAR_NAMES := {&"line": ["2호 원줄","3호 원줄","5호 원줄","8호 원줄","대물 원줄"],
	&"rod": ["연질 낚싯대","중경질 낚싯대","경질 낚싯대","대물 낚싯대"], &"reel": ["소형 스피닝 릴","중형 스피닝 릴","대형 스피닝 릴"]}
## The wire leader, bought once and shared by the rods (TACKLE_GROWTH).
const WIRE_PRICE := Teeth.WIRE_PRICE
## A kept fish up to this long can go on the hook again, alive.
## A newly admitted live bait also pays half its ordinary sale value.
const LIVE_SHARE := 0.5
const LIVE_CM := 13.0
const BUCKET := 20
const KEEPNET_CAPACITY := 100
## What a kept fish brings: its kind's worth (the catalogue) by how it has
## grown for its kind. In the aquarium it stays the angler's own, for less.
const TANK := .6
## A protected kind (its row's "conservation") may be kept like any other
## (FISH_GUIDE 7), but let go it brings more. Other kinds let go bring nothing.
const FREED := 1.5
const SMALLEST := .6
const LARGEST := 2.0
## Requests of the log (Requests.LIST), paid once each.
const REQUESTS := {"crucian_first": 20, "kinds_5": 40, "shiri_mist": 40, "carp_bottom": 50, "mandarin_dropoff": 80,
	"bass_breakwater": 60, "crucian_big": 50, "goby_flood": 50, "catfish_night": 80, "nuchi_dawn": 50, "kinds_10": 80,
	"home_again": 50, "home_10": 80, "smelt_30": 60, "channel_night": 80,
	"busiri_open_sea": 80, "bengedom_shallow": 60, "gamseongdom_high": 50, "sancheoneo_dusk": 50, "peacock_trophy": 100}
const MOST_POINTS := 9999999
# Save validator ceiling, not the current board limit (1~3).
const MAX_PREMIUM_PER_DAY := 100
const PREMIUM_MIN_FRESHNESS := 0.8
const WON := 100
const UNSAVED := "저장하지 못했어요. 저장 공간을 확인해 주세요"
## After a failed write, how long to leave the disk alone.
const RETRY_MS := 5000
const MARK := 8

var points := 0
## bait -> casts left.
var bait := {}
var hooks: Array[int] = [Hooks.DEFAULT]
var gear_enabled:=false
var gear_migration_requested:=false
var _gear_owned := [[1],[1],[1]]
var gear_equipped:=Vector3i.ONE
## The wire leader is had once and can be fitted or left off; a purse that
## never bought one writes no wire keys, so old files keep their shape.
var wire := false
var wire_on := false
## Requests that have been paid for.
var paid: Array[String] = []
## Collection of kept fish -> the marks of those settled, eight letters each in
## one string. A fish without its mark is still owed for: after a write that
## failed, or a game closed in between. A record cut short and mended later
## brings back fish that are marked already.
## The last haul that was paid for in bait (BycatchBook.owed): each once.
var hauls_paid := 0
var settled := {}
# Optional purse-owned sale inventory, never reconstructed from already settled fish.
# Same file atomically holds the money, marks, and keepnet. Keep version 1
# readable; versions 2/3 prevent an older build from stripping issued inventory.
var keepnet: Array[Dictionary] = []
var keepnet_clock := 0.0 # monotonic game minutes, not the clock's time of day
var keepnet_stamps: Array[Dictionary] = []
var premium_sold := {} # date -> species -> premium count; never reset by a clock rewind
var _keepnet_enabled := false
var _saved_clock := 0.0
var _digest := ""
var _pending_ages := {}
var notice := ""
var path := ""
## True when the file could not be read: it is left as it is, and nothing new
## is written over it.
var locked := false
## True while something could not be written down.
var trouble := false
var _dirty := false
var _retry_at := 0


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
		if main.is_empty() and FileAccess.file_exists(path+".bak"):
			locked=true
			notice="지갑 백업을 읽지 못해 원본은 그대로 두었어요"
	if not main.is_empty():
		_take(main)
		_saved_clock = keepnet_clock
	_digest = _digest_of(path)


## An amount as it is shown: 86 is "8,600원".
static func won(amount: int) -> String:
	return _commas(amount * WON) + "원"


static func _commas(n: int) -> String:
	var out := str(absi(n))
	for at in range(out.length() - 3, 0, -3): out = out.insert(at, ",")
	return ("-" if n < 0 else "") + out


static func path_for(journal_path: String) -> String:
	return journal_path.get_basename() + ".purse-v1.json"


# --- What is had ----------------------------------------------------------------

func has_hook(size: int) -> bool:
	return size in hooks


## Called on the real game's ordinary purse, after it marks old records.
## A failed write rolls back grants; no upgrade or spend is applied twice.
func enable_gear(active_hook:int=Hooks.DEFAULT) -> bool:
	gear_migration_requested=true
	if gear_enabled: return not locked
	if locked: return false
	var before:=_data()
	for size:int in hooks:
		var grades:=GearStages.from_hook(size)
		for i in 3:
			if grades[i] not in _gear_owned[i]: _gear_owned[i].append(grades[i])
	for i in 3: _gear_owned[i].sort()
	gear_equipped=GearStages.from_hook(active_hook if has_hook(active_hook) else Hooks.DEFAULT)
	gear_enabled=true
	# A brand-new profile starts with the free grade and marker in memory.
	# Its first legitimate write persists v3; opening/looking never creates
	# a purse by itself. Existing primary or recovery backup still migrates
	# atomically now, before any post-upgrade hook can be purchased.
	if path.is_empty() or (_digest.is_empty() and not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak")):
		return true
	return _settled(before)

func has_gear(kind: StringName, grade:int) -> bool:
	var i:=GEAR_KINDS.find(kind)
	return i>=0 and grade in _gear_owned[i]

func equipped_gear(kind:StringName) -> int:
	var i:=GEAR_KINDS.find(kind)
	return gear_equipped[i] if i>=0 else 0

func owns_gear(grades:Vector3i) -> bool:
	return GearStages.valid(grades) and grades.x in _gear_owned[0] and grades.y in _gear_owned[1] and grades.z in _gear_owned[2]

func set_gear(grades:Vector3i) -> bool:
	if not gear_enabled or locked or not owns_gear(grades): return false
	if grades==gear_equipped: return true
	var before:=_data()
	gear_equipped=grades
	return _settled(before)

func buy_gear(kind:StringName, grade:int) -> String:
	var i:=GEAR_KINDS.find(kind)
	if i<0 or grade<2 or grade>GEAR_PRICES[kind].size(): return "팔지 않아요"
	if locked: return refusal(0)
	if not gear_enabled: return UNSAVED
	if has_gear(kind,grade): return "이미 있어요"
	var cost:int=GEAR_PRICES[kind][grade-1]
	var why:=refusal(cost)
	if why!="": return why
	var before:=_data()
	points-=cost
	_gear_owned[i].append(grade)
	_gear_owned[i].sort()
	# A weaker grade than the one worn is only owned; what is worn stays on.
	if grade>gear_equipped[i]: gear_equipped[i]=grade
	return "" if _settled(before) else UNSAVED

func has_wire() -> bool:
	return wire


func wire_fitted() -> bool:
	return wire and wire_on


func left(id: String) -> int:
	return int(bait.get(id, 0))


func has_bait(id: String) -> bool:
	return id == FREE or left(id) > 0


# --- Earning --------------------------------------------------------------------

## Whether the catalogue tells that this kind is protected.
static func guarded(row: Dictionary) -> bool:
	var told: Variant = row.get("conservation")
	return told is Dictionary and told.get("notice") is String and not String(told.notice).strip_edges().is_empty()


## What a fish of this row and length brings when it is kept or let go there.
static func worth(row: Dictionary, cm: float, place: String) -> int:
	# Bag value is a sale quote, not a receipt. Only guarded releases pay at catch.
	var share: float = {"bag": 1.0, "tank": 0.0, "release": FREED if guarded(row) else 0.0}.get(place, 0.0)
	if share == 0.0: return 0
	var grown := clampf(cm / maxf(1.0, float(row.get("nominal_cm", cm))), SMALLEST, LARGEST)
	return maxi(1, roundi(float(row.get("value", 0)) * grown * share))


## Half of the ordinary bag value, rounded to the same 100-won point unit.
static func live_reward(row: Dictionary, cm: float) -> int:
	return maxi(1, roundi(float(worth(row, cm, "bag")) * LIVE_SHARE))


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


## Marks the fish kept before there was a purse, which are not paid for. So are
## those of a history that shares no fish with the one known, as when another
## save was put in its place. Leave out a collection that could not be read.
func begin(records: Dictionary) -> void:
	for kind: String in records:
		var marks := _marks(records[kind])
		if not settled.has(kind): settled[kind] = ""
		elif settled[kind] == "" or marks.is_empty(): continue
		else:
			var known := _known(kind)
			if Array(marks).any(func(one: String) -> bool: return known.has(one)): continue
		if marks.is_empty(): continue
		settled[kind] += "".join(marks)
		_dirty = true


## Sees to it that there is a purse on the disk before the first fish goes into
## the records; without one the next day would take it for an old fish.
func ready_for_catch() -> bool:
	return path.is_empty() or locked or FileAccess.file_exists(path) or _wrote()


## Pays for every fish in the records that has not been paid for, once: points,
## and a place in the bucket for the small ones in the bag. {} when the purse is
## locked, else {points, live, live_points, saved}; unsaved, all of them stay owed.
func settle(records: Dictionary, catalog: Array) -> Dictionary:
	if locked: return {}
	var before := _data()
	var out := {"points": 0, "live": 0, "live_points": 0, "saved": true}
	var changed := false
	for kind: String in records:
		if not settled.has(kind): continue
		var known := _known(kind)
		var marks := _marks(records[kind])
		for i in marks.size():
			if known.has(marks[i]): continue
			changed = true
			settled[kind] += marks[i]
			var rec: Dictionary = records[kind][i]
			if int(rec.id) < 0 or int(rec.id) >= catalog.size(): continue
			var row: Dictionary = catalog[int(rec.id)]
			var place := str(rec.place)
			if place == "release":
				out.points += worth(row, float(rec.cm), place)
			elif place == "bag":
				if float(rec.cm) <= LIVE_CM and left(Baits.LIVE) < BUCKET:
					bait[Baits.LIVE] = left(Baits.LIVE) + 1
					out.live += 1
					var reward := mini(live_reward(row, float(rec.cm)), maxi(0, MOST_POINTS - points - int(out.points)))
					out.points += reward
					out.live_points += reward
				else:
					var key := kind + ":" + marks[i]
					if not _pending_ages.has(key): _pending_ages[key] = keepnet_clock
					keepnet.append({"key": key, "id": int(rec.id), "species":str(row.get("species_id","")), "cm": float(rec.cm),
						"grams": int(rec.get("grams", 0)), "appearance_seed": int(rec.get("appearance_seed", 0)),
						"caught_min": float(_pending_ages[key])})
					_keepnet_enabled = true
	if not changed: return out
	points = mini(MOST_POINTS, points + int(out.points))
	out.saved = _settled(before)
	if out.saved: _pending_ages.clear()
	return out

## Admission only: committed-but-unsettled records reserve room, just like
## already settled inventory. Recovery itself is never capacity-limited:
## the journal is authoritative and even a recovered >100 inventory is valid.
func bag_preview(proposed: Array, records: Dictionary, catalog: Array) -> Dictionary:
	var slots := maxi(0,KEEPNET_CAPACITY-keepnet.size())
	var bait_room := maxi(0,BUCKET-left(Baits.LIVE))
	for kind: String in records:
		if not settled.has(kind): continue
		var known := _known(kind)
		var marks := _marks(records[kind])
		for i in marks.size():
			var rec:Dictionary=records[kind][i]
			if known.has(marks[i]) or rec.get("place")!="bag": continue
			if int(rec.id)<0 or int(rec.id)>=catalog.size(): continue
			if float(rec.cm)<=LIVE_CM and bait_room>0: bait_room-=1
			else: slots=maxi(0,slots-1)
	var admitted:Array[int]=[]
	var value:=0
	var live_count:=0
	var live_value:=0
	for i in proposed.size():
		var rec:Dictionary=proposed[i]
		if int(rec.id)<0 or int(rec.id)>=catalog.size(): break
		if float(rec.cm)<=LIVE_CM and bait_room>0:
			bait_room-=1
			live_count+=1
			live_value+=mini(live_reward(catalog[int(rec.id)],float(rec.cm)),maxi(0,MOST_POINTS-points-live_value))
		elif slots>0:
			slots-=1
			value+=worth(catalog[int(rec.id)],float(rec.cm),"bag")
		else: continue
		admitted.append(i)
	return {"count":admitted.size(),"value":value+live_value,"live_count":live_count,"live_value":live_value,"indices":admitted}

# --- Keepnet and atomic sale --------------------------------------------------

## Called with GameClock.advance()'s elapsed minutes only, never a wall date or
## a selected starting hour. A rewind cannot make catch age negative.
func advance_keepnet(passed: float) -> void:
	if locked or not is_finite(passed) or passed <= 0.0: return
	if not keepnet.is_empty() or not _pending_ages.is_empty():
		keepnet_clock += passed

static func freshness(minutes: float) -> float:
	return 1.0 - .6 * clampf((minutes - 120.0) / 600.0, 0.0, 1.0)

# Use the same tiny tolerance as premium eligibility; never round 79.6 to 80.
static func freshness_percent(fresh: float) -> int:
	return floori(clampf(fresh + 1e-12,0.0,1.0)*100.0)

func fresh_of(record: Dictionary) -> float:
	return freshness(maxf(0.0, keepnet_clock - float(record.get("caught_min", keepnet_clock))))

func _sale_id(record: Dictionary, catalog: Array) -> int:
	var id:=int(record.get("id",-1))
	var species:=str(record.get("species",""))
	if species.is_empty(): return id
	if id>=0 and id<catalog.size() and str(catalog[id].get("species_id",""))==species: return id
	return catalog.find_custom(func(row:Dictionary)->bool:return str(row.get("species_id",""))==species)

func sale_value(record: Dictionary, catalog: Array, multiplier := 1.0) -> int:
	var id := _sale_id(record,catalog)
	if id < 0 or id >= catalog.size(): return 0
	if not is_finite(multiplier) or multiplier < 1.0 or multiplier > 4.0: return 0
	var row: Dictionary = catalog[id]
	return maxi(1, roundi(worth(row, float(record.cm), "bag") * fresh_of(record) * multiplier))


func premium_count(day: int, species: String) -> int:
	return int(premium_sold.get(str(day), {}).get(species, 0))


func _premium_offer(record:Dictionary,catalog:Array,offers:Dictionary,day:int) -> Dictionary:
	var id:=_sale_id(record,catalog)
	if day<0 or id<0 or id>=catalog.size() or fresh_of(record)<PREMIUM_MIN_FRESHNESS-1e-12: return {}
	var species:=str(catalog[id].get("species_id",""))
	var offer:Dictionary=offers.get(species,{})
	if offer.is_empty() or float(record.cm)<float(offer.get("min_cm",0.0)): return {}
	var multiplier:=float(offer.get("times",1.0))
	if not is_finite(multiplier) or multiplier<=1.0 or multiplier>4.0: return {}
	if premium_count(day,species)>=int(offer.get("most",0)): return {}
	return offer

## Quote a deliberate set of fish. Premium slots go to the eligible fish with
## highest actual extra proceeds (full value as a tiebreaker, then stable key).
## This maximizes the integer total even when lengths/freshness differ.
## Never trust a button's old amount: recompute before the one committed write.
func sale_plan(keys: Array, catalog: Array, offers: Dictionary = {}, day := -1) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if locked: return rows
	var selected := {}
	for key: Variant in keys:
		if key is String: selected[key] = true
	var counts: Dictionary = premium_sold.get(str(day), {}).duplicate()
	var picked: Array[Dictionary] = []
	for record in keepnet:
		if selected.has(record.key): picked.append(record)
	# Precompute both quotes once per selected fish; a premium allocation is
	# independent for each species. Highest premium-minus-base is optimal
	# when remaining quota is limited.
	var priority:={}
	for record in picked:
		var offer:=_premium_offer(record,catalog,offers,day)
		var base:=sale_value(record,catalog)
		var full:=sale_value(record,catalog,float(offer.get("times",1.0)))
		priority[record.key]=Vector2i(full-base,full)
	picked.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		var pa:Vector2i=priority[a.key]
		var pb:Vector2i=priority[b.key]
		return pa.x>pb.x or (pa.x==pb.x and (pa.y>pb.y or (pa.y==pb.y and a.key<b.key))))
	for record in picked:
		var id := _sale_id(record,catalog)
		if id<0 or id>=catalog.size(): continue
		var species := str(catalog[id].get("species_id",""))
		var offer:=_premium_offer(record,catalog,offers,day)
		var multiplier := 1.0
		var premium := false
		if not offer.is_empty() and float(record.cm)>=float(offer.get("min_cm",0.0)) and int(counts.get(species,0))<int(offer.get("most",0)):
			multiplier=float(offer.get("times",1.0))
			if multiplier>1.0 and multiplier<=4.0:
				premium=true
				counts[species]=int(counts.get(species,0))+1
			else: multiplier=1.0
		var value := sale_value(record,catalog,multiplier)
		if value<=0: continue
		var rec:=record.duplicate(true)
		rec["id"]=id
		rec["freshness"]=fresh_of(record)
		rec["value"]=value
		rec["premium"]=premium
		rows.append(rec)
	return rows


## Each displayed price is the amount for *that* single fish. The Sell All
## total is its own multi-fish quote, because daily slots can run out.
func sale_rows(catalog: Array, offers: Dictionary = {}, day := -1) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if locked: return rows
	for record in keepnet:
		var id:=_sale_id(record,catalog)
		if id<0 or id>=catalog.size(): continue
		var species:=str(catalog[id].get("species_id",""))
		var offer:=_premium_offer(record,catalog,offers,day)
		var premium:=not offer.is_empty()
		var rec:=record.duplicate(true)
		rec["id"]=id
		rec["freshness"]=fresh_of(record)
		rec["value"]=sale_value(record,catalog,float(offer.times) if premium else 1.0)
		rec["premium"]=premium
		rows.append(rec)
	return rows


func sale_total(catalog: Array, offers: Dictionary = {}, day := -1) -> int:
	var total:=0
	for rec in sale_plan(keepnet.map(func(one: Dictionary):return one.key),catalog,offers,day):
		total+=int(rec.value)
	return total


## Stable keys, no journal deletion. Repeated keys and second sells are no-ops.
## Purse is the transaction boundary: premium counts, stamp receipts, removal
## and credit all commit together, or all are rolled back.
func sell(keys: Array, catalog: Array, offers: Dictionary = {}, day := -1) -> Dictionary:
	var out := {"count": 0, "points": 0, "why": "", "sold": []}
	if locked:
		out.why = "지갑 파일을 읽지 못해 팔 수 없어요"
		return out
	var sold := sale_plan(keys,catalog,offers,day)
	if sold.is_empty(): return out
	var total:=0
	for rec in sold: total+=int(rec.value)
	if total > MOST_POINTS - points:
		out.why = "지갑에 돈을 더 담을 수 없어요"
		return out
	var before := _data()
	var sold_keys := {}
	var counts:Dictionary=premium_sold.get(str(day),{}).duplicate()
	for rec in sold:
		sold_keys[rec.key] = true
		if rec.premium:
			var species := str(catalog[int(rec.id)].get("species_id", ""))
			counts[species]=int(counts.get(species,0))+1
			keepnet_stamps.append({"species": species, "cm": float(rec.cm), "day": day})
	if day>=0 and not counts.is_empty(): premium_sold[str(day)]=counts
	keepnet.assign(keepnet.filter(func(rec: Dictionary) -> bool: return not sold_keys.has(rec.key)))
	points += total
	if not _settled(before):
		out.why = UNSAVED
		return out
	out.count = sold.size()
	out.points = total
	out.sold = sold
	return out


func sell_all(catalog: Array, offers: Dictionary = {}, day := -1) -> Dictionary:
	return sell(keepnet.map(func(rec: Dictionary): return rec.key), catalog, offers, day)

func reconcile_sale_stamps(book) -> bool:
	if book == null or locked: return false
	if keepnet_stamps.is_empty(): return true
	if not book.record(0, keepnet_stamps): return false
	var before := _data()
	keepnet_stamps.clear()
	return _settled(before)


func _known(kind: String) -> Dictionary:
	var out := {}
	for at in range(0, settled[kind].length(), MARK): out[settled[kind].substr(at, MARK)] = true
	return out


## A mark for each fish: what it is, and which of its equals.
static func _marks(rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var twins := {}
	for rec: Dictionary in rows:
		var what := "%d %.1f %d %d" % [int(rec.id), float(rec.cm), int(rec.get("grams", 0)), int(rec.get("appearance_seed", 0))]
		twins[what] = int(twins.get(what, 0)) + 1
		out.append(("%s %d" % [what, twins[what]]).sha256_text().left(MARK))
	return out


# --- Spending -------------------------------------------------------------------

## Why this cannot be bought now, or "" when it can.
func refusal(cost: int) -> String:
	if locked: return "지갑 파일을 읽지 못해 살 수 없어요"
	return "%s이 모자라요" % won(cost - points) if points < cost else ""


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
	# Never turn a post-upgrade purchase into a legacy grant after failed migration.
	if gear_migration_requested and not gear_enabled: return UNSAVED
	if has_hook(size): return "이미 있어요"
	if not HOOK_PRICES.has(size): return "팔지 않아요"
	var why := refusal(HOOK_PRICES[size])
	if why != "": return why
	var before := _data()
	points -= int(HOOK_PRICES[size])
	hooks.append(size)
	hooks.sort()
	return "" if _settled(before) else UNSAVED


## A wire leader costs WIRE_PRICE once and comes fitted. The stage gate in
## TACKLE_GROWTH waits for a stage system; with points it is sold now.
func buy_wire() -> String:
	if wire: return "이미 있어요"
	var why := refusal(WIRE_PRICE)
	if why != "": return why
	var before := _data()
	points -= WIRE_PRICE
	wire = true
	wire_on = true
	return "" if _settled(before) else UNSAVED


## Fits or leaves off an owned wire; false when none is owned or the write
## could not be made (the old state is kept on a failed write).
func set_wire(on: bool) -> bool:
	if not wire: return false
	if wire_on == on: return true
	var before := _data()
	wire_on = on
	return _settled(before)


## One cast's worth. Written down with flush(), once the line is in again, so
## the splash never waits for the disk.
func use(id: String) -> void:
	if id == FREE or left(id) <= 0: return
	bait[id] = left(id) - 1
	_dirty = true


## One that came back on the hook. Chum has gone into the water with the cast.
func give_back(id: String) -> void:
	if id in [FREE, Baits.CHUM_BAIT] or left(id) >= MOST: return
	bait[id] = left(id) + 1
	_dirty = true


## Bait made of what came up (Haul), once for each: the count and the mark that
## it was paid are written as one. How much went in, or -1 when it could not be
## written and is still owed.
func pay_haul(serial: int, id: String, n: int) -> int:
	if locked: return -1
	if serial <= hauls_paid: return 0
	var before := _data()
	var room := clampi(MOST - left(id), 0, n)
	bait[id] = left(id) + room
	hauls_paid = serial
	return room if _settled(before) else -1


## False while there is still something to write. It tries again after a while,
## or at once with `now`, when the game is about to close.
func flush(now := false) -> bool:
	# Age is saved every 15 game minutes while idle; exact elapsed is
	# flushed on sale, other legitimate writes, and orderly exit.
	var age_due := keepnet_clock > _saved_clock and (now or keepnet_clock - _saved_clock >= 15.0)
	if not _dirty and not age_due: return true
	if locked or not now and Time.get_ticks_msec() < _retry_at: return false
	return _wrote()


func _wrote() -> bool:
	trouble = not _save()
	_dirty = trouble
	if trouble: _retry_at = Time.get_ticks_msec() + RETRY_MS
	else: _saved_clock = keepnet_clock
	return not trouble


# --- The file -------------------------------------------------------------------

func _data() -> Dictionary:
	var out := {"version": 1, "points": points, "bait": bait.duplicate(), "hooks": hooks.duplicate(), "paid": paid.duplicate(),
		"settled": settled.duplicate()}
	# A purse that never had the wire keeps the old keys exactly; old builds
	# ignore the two optional booleans when they are present.
	if wire:
		out.wire = true
		out.wire_on = wire_on
	# A purse that was never paid so is written as it always was.
	if hauls_paid > 0: out.hauls_paid = hauls_paid
	if _keepnet_enabled or gear_enabled:
		out.version = 2
		out.keepnet = keepnet.duplicate(true)
		out.keepnet_clock = keepnet_clock
		if not keepnet_stamps.is_empty(): out.keepnet_stamps = keepnet_stamps.duplicate(true)
		if not premium_sold.is_empty(): out.premium_sold = premium_sold.duplicate(true)
	if gear_enabled:
		out.version=3
		out.gear={"migration":1,"owned":{},"equipped":{}}
		for i in 3:
			var kind:=str(GEAR_KINDS[i])
			out.gear.owned[kind]=_gear_owned[i].duplicate()
			out.gear.equipped[kind]=gear_equipped[i]
	return out


func _take(from: Dictionary) -> void:
	points = int(from.points)
	bait = {}
	for id: String in from.bait: bait[id] = int(from.bait[id])
	hooks.assign(from.hooks.map(func(size: Variant) -> int: return int(size)))
	paid.assign(from.paid)
	settled = from.get("settled", {}).duplicate()
	hauls_paid = int(from.get("hauls_paid", 0))
	wire = bool(from.get("wire", false))
	wire_on = bool(from.get("wire_on", false))
	_keepnet_enabled = int(from.get("version", 1)) >= 2
	gear_enabled = int(from.get("version",1)) >= 3
	_gear_owned=[[1],[1],[1]]
	gear_equipped=Vector3i.ONE
	if gear_enabled:
		for i in 3:
			var kind:=str(GEAR_KINDS[i])
			_gear_owned[i].assign(from.gear.owned[kind].map(func(v):return int(v)))
			gear_equipped[i]=int(from.gear.equipped[kind])
	keepnet.clear()
	for rec: Dictionary in from.get("keepnet", []):
		keepnet.append({"key": str(rec.key), "id": int(rec.id), "species":str(rec.get("species","")), "cm": float(rec.cm),
			"grams": int(rec.grams), "appearance_seed": int(rec.appearance_seed), "caught_min": float(rec.caught_min)})
	keepnet_clock = float(from.get("keepnet_clock", 0.0))
	premium_sold={}
	for day: String in from.get("premium_sold",{}):
		premium_sold[day]={}
		for species: String in from.premium_sold[day]: premium_sold[day][species]=int(from.premium_sold[day][species])
	keepnet_stamps.clear()
	for stamp: Dictionary in from.get("keepnet_stamps", []):
		keepnet_stamps.append({"species": str(stamp.species), "cm": float(stamp.cm), "day": int(stamp.day)})


## Keeps the change if it could be written, else goes back to how it was.
func _settled(before: Dictionary) -> bool:
	if _wrote(): return true
	# The transaction changes no time. In particular a first-v1-to-v2
	# registration failure must not rewind already elapsed pending minutes.
	var elapsed:=keepnet_clock
	_take(before)
	keepnet_clock=maxf(elapsed,keepnet_clock)
	return false


static func _digest_of(at: String) -> String:
	return FileAccess.get_sha256(at) if not at.is_empty() and FileAccess.file_exists(at) else ""


func _save() -> bool:
	if path.is_empty(): return true
	if locked or _digest_of(path) != _digest: return false
	var text := JSON.stringify(_data(), "", true, true)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	var wrote := file.get_error() == OK
	file.close()
	if not wrote or FileAccess.get_file_as_string(tmp) != text: return false
	if FileAccess.file_exists(path) and DirAccess.copy_absolute(path, path + ".bak") != OK: return false
	if DirAccess.rename_absolute(tmp, path) != OK: return false
	_digest = text.sha256_text()
	return true


static func _whole(x: Variant, top: int) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and float(x) >= 0.0 and float(x) <= top and floorf(float(x)) == float(x)


## The file's contents, or {} for one that is missing or not a purse.
static func _read(at: String) -> Dictionary:
	if not FileAccess.file_exists(at): return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(at)) != OK or not json.data is Dictionary: return {}
	var d: Dictionary = json.data
	if (d.get("version") != 1 and d.get("version") != 2 and d.get("version") != 3) or not _whole(d.get("points"), MOST_POINTS): return {}
	if not (d.get("bait") is Dictionary and d.get("hooks") is Array and d.get("paid") is Array): return {}
	for id: Variant in d.bait:
		if not (id is String and Baits.WORDS.has(id) and _whole(d.bait[id], MOST)): return {}
	for size: Variant in d.hooks:
		if not (_whole(size, 99) and int(size) in Hooks.ORDER): return {}
	if not d.hooks.any(func(size: Variant) -> bool: return int(size) == Hooks.DEFAULT): return {}
	for id: Variant in d.paid:
		if not (id is String and REQUESTS.has(id)): return {}
	if not d.get("settled", {}) is Dictionary or not _whole(d.get("hauls_paid", 0), 1000000000): return {}
	for kind: Variant in d.get("settled", {}):
		var marks: Variant = d.settled[kind]
		if not (kind is String and marks is String and marks.length() % MARK == 0): return {}
	var wire_owned: Variant = d.get("wire", false)
	var wire_fitted: Variant = d.get("wire_on", false)
	if typeof(wire_owned) != TYPE_BOOL or typeof(wire_fitted) != TYPE_BOOL: return {}
	if wire_fitted and not wire_owned: return {}
	if d.get("version") == 3:
		if not _valid_gear(d): return {}
	if d.get("version") >= 2:
		if not d.get("keepnet") is Array or not _number(d.get("keepnet_clock"), 0.0, 1e12): return {}
		var keys := {}
		# A saleable fish must already have its settlement marker in the
		# same committed purse. Mismatch would let journal recovery insert the
		# same catch again. Fail closed: _init locks the primary, reads only a
		# valid backup for display, and never overwrites the damaged file.
		var history_keys := {}
		for kind: String in d.get("settled", {}):
			var history: String = d.settled[kind]
			for at_index in range(0, history.length(), MARK):
				history_keys[kind+":"+history.substr(at_index, MARK)] = true
		for rec: Variant in d.keepnet:
			if not rec is Dictionary or not rec.get("key") is String or rec.key.is_empty() or keys.has(rec.key): return {}
			if not _whole(rec.get("id"), 1000000) or not _number(rec.get("cm"), .001, 1000.0): return {}
			if not _whole(rec.get("grams"), 1000000000) or not _whole(rec.get("appearance_seed"), 4294967295): return {}
			if not _number(rec.get("caught_min"), 0.0, float(d.keepnet_clock)): return {}
			if rec.has("species") and not rec.species is String: return {}
			if not history_keys.has(rec.key): return {}
			keys[rec.key] = true
		if not d.get("premium_sold",{}) is Dictionary: return {}
		for day: Variant in d.get("premium_sold",{}):
			if not day is String or not day.is_valid_int() or str(int(day))!=day or int(day)<0 or int(day)>10000000 or not d.premium_sold[day] is Dictionary: return {}
			for species: Variant in d.premium_sold[day]:
				if not species is String or species.is_empty() or not _whole(d.premium_sold[day][species],MAX_PREMIUM_PER_DAY): return {}
		if not d.get("keepnet_stamps", []) is Array: return {}
		for stamp: Variant in d.get("keepnet_stamps", []):
			if not stamp is Dictionary or not stamp.get("species") is String or stamp.species.is_empty(): return {}
			if not _whole(stamp.get("day"), 10000000) or not _number(stamp.get("cm"), .001, 1000.0): return {}
	return d

static func _valid_gear(d:Dictionary)->bool:
	var gear:Variant=d.get("gear")
	if not gear is Dictionary or not _whole(gear.get("migration"),1) or int(gear.migration)!=1: return false
	var owned:Variant=gear.get("owned")
	var equipped:Variant=gear.get("equipped")
	if not owned is Dictionary or owned.size()!=3 or not equipped is Dictionary or equipped.size()!=3: return false
	for kind:StringName in GEAR_KINDS:
		var key:=str(kind)
		var max_grade:int=GEAR_PRICES[kind].size()
		var grades:Variant=owned.get(key)
		var worn:Variant=equipped.get(key)
		if not grades is Array or grades.is_empty() or grades.size()>max_grade: return false
		var seen:={}
		for v:Variant in grades:
			if not _whole(v,max_grade) or int(v)<1 or seen.has(int(v)): return false
			seen[int(v)]=true
		if not seen.has(1) or not _whole(worn,max_grade) or not seen.has(int(worn)): return false
	return true

static func _number(value: Variant, low: float, high: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= low and float(value) <= high
