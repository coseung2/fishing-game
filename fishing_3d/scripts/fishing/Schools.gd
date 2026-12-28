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
const RESERVOIR := "sanbit_reservoir"
const PLACES := [RESERVOIR, Smelt.PLACE, "mist_valley", "solgae_bend", "estuary_breakwater",
	"cypress_bayou", "amazon_blackwater", "casimbu_riffle", "tidal_flat", "jeju_rocks"]
const TRAVEL_MINUTES := 30.0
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
## Public stations remains the reservoir-only legacy contract for bait shops, cues,
## hooks, leader wear and the almanac. The geographic grid is independent of those.
var _sites: Array = []
var _cell := {}
var _partner := PackedInt32Array()
var _place := ""
var _habitat: WeakRef
var _residents: Array = []
var _weights: Array = []
var _rows: Array = []
## The rows about today.
var _about := {}
var _catalog: Array = []
## period -> [[keeper row, companion row] per station]
var _kept := {}
var _last_night: Array = []


static func enabled(place: String) -> bool:
	return place in PLACES


## Whether a place keeps station schools (Sanbit). Fuji has only the shoals of
## smelt (Smelt), so the station rules stay off there everywhere.
static func stations_at(place: String) -> bool:
	return place == RESERVOIR


## Leaves a place: no stations, and nothing of them among the bite tables.
func forget(traits: Dictionary) -> void:
	smelt = null
	_place = ""
	_sites = []
	_cell.clear()
	_partner.clear()
	_residents.clear()
	_last_night = []
	_habitat = null
	stations.clear()
	_rows.clear()
	_kept.clear()
	_about.clear()
	for id: String in traits:
		(traits[id] as Dictionary).erase("school")
		(traits[id] as Dictionary).erase("local_school")
		(traits[id] as Dictionary).erase("smelt")


## Lays out the stations of a place. `weights` names the rows that live there.
## The lake under Fuji keeps no stations: only its shoals of smelt are settled.
func settle(world: Object, catalog: Array, weights: Array, on_day: int, cast_reach := 29.6) -> void:
	stations = []
	_place = str(world.get("place_id"))
	_sites = stations if _place == RESERVOIR else []
	_cell.clear()
	_partner.clear()
	_residents.clear()
	_last_night = []
	_rows.clear()
	_catalog = catalog
	_weights = weights
	_kept.clear()
	_habitat = weakref(world)
	smelt = Smelt.new(world, on_day) if _place == Smelt.PLACE else null
	_smelt_row = -1
	for i in catalog.size():
		if i >= weights.size() or float(weights[i]) <= 0.0: continue
		if smelt != null:
			if str(_of(i, "species_id", "")) == Smelt.KIND: _smelt_row = i
			continue
		_rows.append(i)
	if enabled(_place) and smelt == null:
		var radius := float(world.get("walk_radius")) + cast_reach
		var stride_z := APART * .87
		var nx := ceili(radius / APART)
		var nz := ceili(radius / stride_z)
		for ix in range(-nx, nx + 1):
			for iz in range(-nz, nz + 1):
				var at := Vector2(ix * APART + posmod(iz, 2) * APART * .5, iz * stride_z)
				if at.length_squared() > radius * radius: continue
				var depth := -float(world.call("height", at.x, at.y))
				if depth < SHALLOWEST or world.call("cast_blocked", Vector3(at.x, 0, at.y)): continue
				_cell[Vector2i(ix, iz)] = _sites.size()
				# The legacy reservoir allocator uses the classified habitat.
				var kind := Spots.classify(world, Vector3(at.x, 0, at.y)) if _place == RESERVOIR else ""
				_sites.append([at, kind, depth])
		_pair_neighbours(world)
		if _place != RESERVOIR:
			_seed_residents()
	turn(on_day)
	if _place == RESERVOIR and not stations.is_empty():
		for period: String in GameClock.PERIODS: kept(period)


## Match short reversible routes; holes, islands and narrow dry isthmuses are not
## waypoints. Isolated sites are refuges rather than jumps through the bank.
func _pair_neighbours(world: Object) -> void:
	_partner.resize(_sites.size())
	_partner.fill(-1)
	for key: Vector2i in _cell:
		var i: int = _cell[key]
		if _partner[i] >= 0: continue
		var a: Vector2 = _sites[i][0]
		var side := 1 if posmod(key.y, 2) == 1 else -1
		for step in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i(side, 1), Vector2i.LEFT,
				Vector2i.UP, Vector2i(side, -1)]:
			var j := int(_cell.get(key + step, -1))
			if j < 0 or _partner[j] >= 0: continue
			var ok := true
			for part in [0.25, 0.5, 0.75]:
				var q := a.lerp(_sites[j][0], part)
				if not _wet(world, q): ok = false; break
			if ok:
				_partner[i] = j
				_partner[j] = i
				break
		if _partner[i] < 0: _partner[i] = i


func _wet(world: Object, q: Vector2) -> bool:
	return float(world.call("height", q.x, q.y)) <= -SHALLOWEST and not world.call("cast_blocked", Vector3(q.x, 0, q.y))


## Weighted fair assignment over a deterministic permutation of the sites. No venue
## binaries and no cast RNG. Every positive catalog row gets a host when space permits.
func _seed_residents() -> void:
	if _rows.is_empty() or _sites.is_empty(): return
	var order: Array = range(_sites.size())
	var keys := PackedInt64Array()
	for site: Array in _sites: keys.append(hash([_place, site[0]]))
	order.sort_custom(func(a:int,b:int)->bool: return keys[a] < keys[b] if keys[a] != keys[b] else a < b)
	var debt := PackedFloat64Array()
	debt.resize(_rows.size())
	var total := 0.0
	for row: int in _rows: total += float(_weights[row])
	_residents.resize(order.size())
	var companion_shift := maxi(1, floori(_rows.size() * .5))
	for rank in order.size():
		var best := rank if rank < _rows.size() else 0
		for k in _rows.size():
			debt[k] += float(_weights[_rows[k]])
			if rank >= _rows.size() and debt[k] > debt[best]: best = k
		debt[best] -= total
		var with := posmod(best + companion_shift + rank % maxi(1, _rows.size()-1), _rows.size())
		if with == best: with = posmod(with+1, _rows.size())
		_residents[order[rank]] = [_rows[best], _rows[with] if with != best else -1]


## Another day over the same water. Each part of it is laid out when it is
## first asked for, so a midnight on the water is not felt.
func turn(on_day: int) -> void:
	# Night spans midnight. Keep the previous roster for a half-hour hand-off
	# only on a live calendar tick, never between unrelated trips or tests.
	_last_night = kept(GameClock.NIGHT) if _place == RESERVOIR and day+1==on_day and minute>=1439.0 and _kept.has(GameClock.NIGHT) and not stations.is_empty() else []
	day = on_day
	_kept.clear()
	_about.clear()
	if smelt != null: smelt.turn(on_day)
	for row: int in _rows:
		if _place == RESERVOIR and _out(row): _about[row] = true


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
func _nearby(q: Vector2, radius: float) -> Array[int]:
	var out: Array[int] = []
	var stride_z := APART * .87
	for iz in range(ceili((q.y-radius)/stride_z), floori((q.y+radius)/stride_z)+1):
		var offset := posmod(iz, 2) * APART * .5
		for ix in range(ceili((q.x-radius-offset)/APART), floori((q.x+radius-offset)/APART)+1):
			var i := int(_cell.get(Vector2i(ix, iz), -1))
			if i >= 0 and i < _sites.size() and q.distance_squared_to(_sites[i][0]) <= radius*radius:
				out.append(i)
	return out


func station_at(x: float, z: float) -> int:
	var q := Vector2(x,z)
	var best := -1
	var near := APART*APART*1.44
	for i in _nearby(q, APART*1.2):
		var d := q.distance_squared_to(_sites[i][0])
		if d < near: best = i; near = d
	return best


## Movement is indexed by simulation minute, not by frame or number of casts.
## Alternate end of a short route at the four transitions. Midnight stays in night.
func _progress(period: String, at_minute: float) -> float:
	if GameClock.period_at(at_minute) != period: return 1.0
	for start: Array in GameClock.STARTS:
		if float(start[0]) != 0 and str(start[1]) == period:
			return smoothstep(0.0, TRAVEL_MINUTES, fposmod(at_minute - float(start[0]), GameClock.MINUTES_PER_DAY))
	return 1.0


func _at_end(i: int, period: String) -> Vector2:
	return _sites[_partner[i] if period in [GameClock.DAY, GameClock.NIGHT] else i][0]


## Plain data only. Same record positions and radii feed both the public query and
## catch weights. The weak terrain reference is used only for current wetness (tides).
func schools_near(x: float, z: float, period: String, at_minute: float, radius: float = NEXT) -> Array:
	var out: Array = []
	if _sites.is_empty() or (_place == RESERVOIR and stations.is_empty()) or _rows.is_empty(): return out
	var q := Vector2(x,z)
	var previous := GameClock.period_after(period,-1)
	var t := _progress(period, at_minute)
	var cur := kept(period) if _place == RESERVOIR else _residents
	var prev := kept(previous) if _place == RESERVOIR and t < 1.0 else cur
	if period == GameClock.NIGHT and at_minute >= 0.0 and at_minute < TRAVEL_MINUTES and not _last_night.is_empty():
		previous = GameClock.NIGHT
		t = smoothstep(0.0,TRAVEL_MINUTES,at_minute)
		prev = _last_night
	var world: Object = _habitat.get_ref()
	if world == null or cur.is_empty(): return out
	for i in _nearby(q,radius+APART*1.01):
		var pos := _at_end(i, previous).lerp(_at_end(i, period), t)
		if q.distance_squared_to(pos) > radius*radius or not _wet(world, pos): continue
		for slot in 2:
			var row: int = cur[i][slot]
			var old: int = prev[i][slot] if not prev.is_empty() else -1
			if old >= 0 and old != row and t < 1.0:
				out.append(_record(i,slot,old,pos,1.0-t,at_minute))
			if row >= 0 and (row == old or t > 0.0):
				out.append(_record(i,slot,row,pos,1.0 if row == old else t,at_minute))
	return out


func _record(i:int,slot:int,row:int,pos:Vector2,strength:float,at_minute:float) -> Dictionary:
	var id := str(_of(row,"species_id",""))
	return {"id":"%s:%d:%d:%s"%[_place,i,slot,id],"map_id":_place,"species_id":id,"row":row,
		"at":pos,"column":Rigs.FEEDS.get(id,"mid"),"radius":NEXT,"minute":at_minute,
		"strength":strength,"slot":slot}


## Only cast-local residents are visited; a passing school contributes according
## to distance from its interpolated centre, not a crossfade of stationary spots.
func shares(x: float, z: float, period: String) -> Dictionary:
	if smelt != null:
		return {_smelt_row: Smelt.AMONG if among(x, z) else Smelt.ELSEWHERE} if _smelt_row >= 0 else {}
	if _sites.is_empty() or (_place == RESERVOIR and stations.is_empty()): return {}
	var world: Object = _habitat.get_ref()
	var q := Vector2(x,z)
	if world == null or not _wet(world,q): return {}
	var local := schools_near(x,z,period,minute)
	if local.is_empty(): return {}
	var out := {}
	for row: int in _rows: out[row] = STRANGER
	for rec: Dictionary in local:
		var d := q.distance_to(rec.at)
		var envelope := (1.0-smoothstep(0,APART,d)) + .035*(1.0-smoothstep(APART,NEXT,d))
		var gain := KEEPER if int(rec.slot)==0 else COMPANION
		out[rec.row] = maxf(out[rec.row], STRANGER + (gain-STRANGER)*float(rec.strength)*minf(1.0,envelope))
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
		traits[id]["school" if _place == RESERVOIR else "local_school"] = {"here": now[row]}
	return not now.is_empty()


## The layer the keeper of a station swims in: what shows on the water of it.
func shows(station: int, period: String) -> String:
	if station < 0 or station >= stations.size(): return ""
	var q: Vector2 = stations[station][0]
	var best := -1.0
	var layer := ""
	for rec: Dictionary in schools_near(q.x,q.y,period,minute,APART*.65):
		if rec.slot != 0: continue
		var influence: float = rec.strength * (1.0-q.distance_to(rec.at)/APART)
		if influence > best: best=influence; layer=str(rec.column)
	return layer
