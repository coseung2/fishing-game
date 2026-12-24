extends RefCounted
## Where the fish are. A place's water is laid out in stations a cast apart,
## and at each part of the day every station has a school that keeps it and
## another that comes along. A cast is mostly taken by the school it lands on,
## so the same water at the same hour gives the same few kinds; another bank
## or another hour gives others. Rarely a stranger passes.
##
## Not every kind is about on every day: the common ones two days in three, the
## uncommon one in three, the rare one in five and then only at the hours they
## hunt (ROUND). The rest of the day's kinds are all but gone, never quite.
##
## Nothing here is random at the time of a cast. The stations come from the
## water's own shape, and who keeps one from how the kind likes to live
## (Rigs.FEEDS, Spots.BY_COLUMN, Feeding) and from the day, so a kind
## comes back to much the same water, but never quite. A catch does not thin a school.
##
## The share goes in as one more bite condition ("school"), so bait, rig and
## hour still count on top: a carp school does not take a spoon.

const Rigs := preload("res://scripts/fishing/Rigs.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Feeding := preload("res://scripts/fishing/Feeding.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Smelt := preload("res://scripts/fishing/Smelt.gd")

## At the lake under Fuji the smelt keep no station: they go about in shoals of
## their own (Smelt). So few kinds live there that all are about every day.
const PLACES := ["sanbit_reservoir", Smelt.PLACE]
## Metres between stations, the shallowest water that holds one, and how far
## the next stations still lend a fish.
const APART := 8.0
const SHALLOWEST := .45
const NEXT := 12.0
## How much likelier than a stranger's, for the school the cast lands on, the
## one that comes with it and those next door.
const KEEPER := 60.0
const COMPANION := 13.0
const NEIGHBOUR := 2.2
const STRANGER := .10
## What is left of the bites of a kind that is not about today, or not at this
## hour, wherever the line lies and whatever is on it (Angling._thin).
const AWAY := .05
## By rarity: in so many days, on how many it is about.
const ROUND := {"common": [3, 2], "uncommon": [3, 1], "rare": [5, 1]}
## A catfish at night is one of the lake's own evenings, so it is about oftener.
const OFTENER := {"mid_latitude_catfish": [3, 2]}
## How many stations a kind may keep at once.
const SPREAD := {"common": 9, "uncommon": 2, "rare": 1}
## A kind this long wants this much water under it.
const LARGE_CM := 30.0
const LARGE_DEPTH := 1.0

var day := 0
## The outing's clock, which the smelt go by (Lake keeps it).
var minute := 0.0
## The lake's shoals of smelt, or null where there are none.
var smelt: Smelt = null
var _smelt_row := -1
## [Vector2 at, kind of water, depth]
var stations: Array = []
var _rows: Array = []
## The rows about today.
var _about := {}
var _catalog: Array = []
## period -> [[keeper row, companion row] per station]
var _kept := {}


static func enabled(place: String) -> bool:
	return place in PLACES


## Whether a place keeps station schools (Sanbit). Fuji has only the shoals of
## smelt (Smelt), so the station rules stay off there everywhere.
static func stations_at(place: String) -> bool:
	return place in PLACES and place != Smelt.PLACE


## Leaves a place: no stations, and nothing of them among the bite tables.
func forget(traits: Dictionary) -> void:
	smelt = null
	stations.clear()
	_rows.clear()
	_kept.clear()
	_about.clear()
	for id: String in traits:
		(traits[id] as Dictionary).erase("school")
		(traits[id] as Dictionary).erase("smelt")


## Lays out the stations of a place. `weights` names the rows that live there.
## The lake under Fuji keeps no stations: only its shoals of smelt are settled.
func settle(world: Object, catalog: Array, weights: Array, on_day: int, half := 44.0) -> void:
	stations.clear()
	_rows.clear()
	_catalog = catalog
	smelt = Smelt.new(world, on_day) if str(world.get("place_id")) == Smelt.PLACE else null
	_smelt_row = -1
	for i in catalog.size():
		if i >= weights.size() or float(weights[i]) <= 0.0: continue
		if smelt != null:
			if str(_of(i, "species_id", "")) == Smelt.KIND: _smelt_row = i
			continue
		_rows.append(i)
	if smelt == null:
		var across := int(ceil(half / APART))
		for ix in range(-across, across + 1):
			for iz in range(-across, across + 1):
				# Every other row stands between the last one's.
				var at := Vector2(ix * APART + (APART * .5 if posmod(iz, 2) == 1 else 0.0), iz * APART * .87)
				var depth := -float(world.call("height", at.x, at.y))
				if depth < SHALLOWEST: continue
				stations.append([at, Spots.classify(world, Vector3(at.x, 0, at.y)), depth])
	turn(on_day)
	# All of the day now, while the place is being made ready: worked out at the
	# first cast it would be felt as a hitch.
	if not stations.is_empty():
		for period: String in GameClock.PERIODS: kept(period)


## Another day over the same water. Each part of it is laid out when it is
## first asked for, so a midnight on the water is not felt.
func turn(on_day: int) -> void:
	day = on_day
	_kept.clear()
	_about.clear()
	if smelt != null: smelt.turn(on_day)
	for row: int in _rows:
		if _out(row): _about[row] = true


## Whether a kind is about today: on so many days out of each few, which ones
## its own name and that stretch of days decide.
func _out(row: int) -> bool:
	var id := str(_of(row, "species_id", ""))
	var often: Array = OFTENER.get(id, ROUND.get(_of(row, "rarity", "common"), ROUND.common))
	var stretch := floori(float(day) / often[0])
	var mine := hash([id, stretch, posmod(day, often[0])])
	var before := 0
	for i: int in often[0]:
		if hash([id, stretch, i]) < mine: before += 1
	return before < int(often[1])


## Whether a kind can be met today, and at this hour if one is given. Always
## where there are no schools.
func about(row: int, period := "") -> bool:
	if stations.is_empty() or smelt != null: return true
	if not _about.has(row): return false
	return period.is_empty() or _of(row, "rarity", "common") != "rare" or _awake(row, period) > 1.0


## The rows about today of these rarities.
func today(rarities: Array) -> Array:
	return _about.keys().filter(func(row: int) -> bool: return _of(row, "rarity", "common") in rarities)


func _of(row: int, key: String, other: Variant) -> Variant:
	return (_catalog[row] as Dictionary).get(key, other)


## How well a station suits a kind at an hour.
func _suits(row: int, station: Array, period: String) -> float:
	var id := str(_of(row, "species_id", ""))
	var column: String = Rigs.FEEDS.get(id, "mid")
	var liked := float(Spots.BY_COLUMN[column].get(station[1], 1.0))
	if float(_of(row, "nominal_cm", 10.0)) >= LARGE_CM and station[2] < LARGE_DEPTH: liked *= .2
	# Its own taste for this water, a little different each day.
	var settled := float(hash([id, station[0]]) % 1000) / 1000.0
	var today := float(hash([id, station[0], period, day]) % 1000) / 1000.0
	return liked * liked * (.40 + 1.0 * settled + .10 * today)


func _awake(row: int, period: String) -> float:
	var group := Feeding.group_of(str(_of(row, "species_id", "")))
	return 1.0 if group == "" else float(Feeding.GROUPS[group].time[period])


## Who keeps each station in this part of the day. Every kind about now
## keeps one before any keeps two; the rare choose first and keep only one.
func _lay_out(period: String) -> Array:
	var keepers: Array = []
	keepers.resize(stations.size())
	keepers.fill(-1)
	var here := _rows.filter(func(row: int) -> bool: return about(row, period))
	if here.is_empty() or stations.is_empty(): return []
	var order := here.duplicate()
	var turn := {"rare": 0, "uncommon": 1, "common": 2}
	order.sort_custom(func(a: int, b: int) -> bool:
		var ra: int = turn.get(_of(a, "rarity", "common"), 2)
		var rb: int = turn.get(_of(b, "rarity", "common"), 2)
		return ra < rb if ra != rb else a < b)
	# How each kind likes each station at this hour, asked for many times below.
	var liking := {}
	for row: int in here:
		var row_likes := PackedFloat32Array()
		for station: Array in stations: row_likes.append(_suits(row, station, period))
		liking[row] = row_likes
	var free := stations.size()
	var going := 0
	while free > 0 and going < 9:
		for row: int in order:
			if free == 0: break
			var most: int = SPREAD.get(_of(row, "rarity", "common"), 9)
			# Those that sleep now keep the one station and no more.
			if going >= (most if _awake(row, period) >= .9 else 1): continue
			var best := -1
			var how := -1.0
			for s in stations.size():
				if keepers[s] >= 0: continue
				var suits: float = liking[row][s]
				if suits > how:
					how = suits
					best = s
			keepers[best] = row
			free -= 1
		going += 1
	var out: Array = []
	for s in stations.size():
		var with := -1
		var how := -1.0
		for row: int in here:
			if row == keepers[s]: continue
			var suits: float = liking[row][s] * _awake(row, period)
			if suits > how:
				how = suits
				with = row
		out.append([keepers[s], with])
	return out


func kept(period: String) -> Array:
	if not _kept.has(period): _kept[period] = _lay_out(period)
	return _kept[period]


## The station nearest a point, or -1 in water that has none.
func station_at(x: float, z: float) -> int:
	var best := -1
	var near := APART * 1.2
	for s in stations.size():
		var far: float = (stations[s][0] as Vector2).distance_to(Vector2(x, z))
		if far < near:
			near = far
			best = s
	return best


## row -> how much likelier it takes a cast here now. Empty where no school is.
## At Fuji only the smelt row has a share, the same wherever the float lands.
func shares(x: float, z: float, period: String) -> Dictionary:
	if smelt != null:
		return {_smelt_row: Smelt.AMONG if among(x, z) else Smelt.ELSEWHERE} if _smelt_row >= 0 else {}
	var here := station_at(x, z)
	if here < 0: return {}
	var laid := kept(period)
	var out := {}
	for row: int in _rows: out[row] = STRANGER
	for s in stations.size():
		if s != here and (stations[s][0] as Vector2).distance_to(stations[here][0]) <= NEXT and laid[s][0] >= 0:
			out[laid[s][0]] = NEIGHBOUR
	if laid[here][1] >= 0: out[laid[here][1]] = COMPANION
	if laid[here][0] >= 0: out[laid[here][0]] = KEEPER
	return out


## Whether a cast here now comes down among the smelt.
func among(x: float, z: float) -> bool:
	return smelt != null and smelt.over(x, z, minute) >= 0


## Puts the shares among the bite tables. At Sanbit under "school" for the
## condition {"school": "here"}; at Fuji the smelt's own "smelt" share rides on
## {"smelt": "among" | "away"}, one for the shoal and one for the rest of the
## lake, so no other kind, hook or bait rule is touched there.
func tell(traits: Dictionary, x: float, z: float, period: String) -> bool:
	if smelt != null:
		if _smelt_row < 0: return false
		var id := str(_of(_smelt_row, "species_id", ""))
		if not traits.has(id): traits[id] = {}
		traits[id]["smelt"] = {"among": Smelt.AMONG, "away": Smelt.ELSEWHERE}
		return true
	var now := shares(x, z, period)
	for row: int in now:
		var id := str(_of(row, "species_id", ""))
		if not traits.has(id): traits[id] = {}
		traits[id]["school"] = {"here": now[row]}
	return not now.is_empty()


## The layer the keeper of a station swims in: what shows on the water of it.
func shows(station: int, period: String) -> String:
	var keeper: int = kept(period)[station][0]
	return "" if keeper < 0 else str(Rigs.FEEDS.get(str(_of(keeper, "species_id", "")), "mid"))
