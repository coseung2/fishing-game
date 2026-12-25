extends RefCounted
## Spots: what the water is like where the float lands. Walking along the
## bank and casting at a shallow margin, a steep drop or open deep water now
## changes which species come, and a cast close to a fish that just rose
## draws surface and mid-water feeders. BiteModel weighs the result like any
## other condition, through bite_traits(). Every place, Sanbit included,
## reads the water it lands in.
##
## A spot is read from the map contract alone (height and shore at the
## landing point), so no map script needs spot data. The "open" spot adds no
## condition, so open water bites exactly as before.

const Rigs = preload("res://scripts/fishing/Rigs.gd")

## Places whose bites follow the spot.
const PLACES := ["mist_valley", "solgae_bend", "estuary_breakwater", "cypress_bayou",
	"fuji_lake", "amazon_blackwater", "casimbu_riffle", "tidal_flat",
	"open_sea", "jeju_rocks", "sanbit_reservoir"]

const OPEN := "open"
const SPOTS := {
	"shallows": {"title": "얕은 물가", "hint": "수면 가까이 노는 물고기가 많아요"},
	"edge": {"title": "물가 가장자리", "hint": "가장자리에 숨어 기다리는 물고기가 많아요"},
	"dropoff": {"title": "깊어지는 골", "hint": "바닥과 중층 물고기가 오가는 길목이에요"},
	"deep": {"title": "깊은 곳", "hint": "바닥에 붙어 사는 물고기가 많아요"},
	"riffle": {"title": "여울", "hint": "얕고 빠른 물에 피라미가 모여요"},
	"boulder": {"title": "바위 뒤", "hint": "물살을 피한 물고기가 바위 뒤에 숨어요"},
	"undercut": {"title": "파인 둑 밑", "hint": "뿌리 그늘에 큰 물고기가 숨어요"},
	"hollow": {"title": "물속 웅덩이", "hint": "바닥이 깊어 큰 물고기가 모여요"},
	"weedline": {"title": "수초 앞", "hint": "수초 그늘에서 물고기가 나와요"},
	"sunken": {"title": "가라앉은 나무", "hint": "물속 나무 곁에 물고기가 숨어요"},
	"open": {"title": "탁 트인 물", "hint": ""},
}

## Shallower than this is a shallow margin.
const SHALLOW_M := 1.2
## At least this deep, away from banks and drops, is deep water. The stream
## and swamp maps are under 3 m at their deepest, so this stays below that.
const DEEP_M := 2.2
## Within this many metres of the waterline is the bank edge, checked
## before drops so a steep bank reads as the edge.
const EDGE_M := 5.0
## A depth change this large within PROBE_M either way is a drop.
const STEEP_M := 0.6
const PROBE_M := 2.5

## How much each spot suits a species, by the column it feeds at (Rigs.FEEDS).
const BY_COLUMN := {
	"surface": {"shallows": 1.5, "edge": 1.2, "dropoff": 0.8, "deep": 0.6, "riffle": 1.8, "boulder": 1.0, "undercut": 0.8,
		"hollow": 0.6, "weedline": 1.2, "sunken": 0.8},
	"mid": {"shallows": 1.0, "edge": 1.4, "dropoff": 1.3, "deep": 1.0, "riffle": 1.0, "boulder": 1.7, "undercut": 1.5,
		"hollow": 0.9, "weedline": 1.4, "sunken": 1.8},
	"bottom": {"shallows": 0.7, "edge": 1.0, "dropoff": 1.5, "deep": 1.5, "riffle": 0.8, "boulder": 1.4, "undercut": 1.4,
		"hollow": 1.8, "weedline": 1.4, "sunken": 1.4},
}

## A cast landing this close to a rise, this soon after it, counts as near.
const RISE_M := 4.5
const RISE_MSEC := 8000
const RISE := {"surface": 2.0, "mid": 1.5, "bottom": 1.0}
## Kinds that lie in midwater but come up for flies: at a rise they are read
## as fish of this column, with its column and rise factors.
const RISE_AS := {"sancheoneo": "surface"}
## Sight casting (Casimbu): a fish ahead of a cast weighs this much for 8 s;
## in rain it is 2.8 rather than 4. A rise with no visible fish still keeps
## its own near bonus, and a cast 1.2-4.5 m above (upstream of) the rise adds
## x1.3. Rain keeps the bonus part above 1.0 at seven tenths: the 4 becomes
## 2.8, the 1.3 becomes 1.21, and a 2.0 rise becomes 1.7.
const SIGHT_KIND := "sight_cast"
const AHEAD_FACTOR := 4.0
const AHEAD_RAIN := .7
const RISE_RAIN_KEEP := .7
const RISE_ABOVE := 1.3
const RISE_ABOVE_RAIN := 1.0 + (RISE_ABOVE - 1.0) * RISE_RAIN_KEEP
const RISE_ABOVE_WINDOW := Vector2(1.2, 4.5)
const RISE_ABOVE_SIDE := 1.5
## Inclusive edges survive float rounding in Vector3 arithmetic.
const EDGE := .0001


static func enabled(world: Object) -> bool:
	return world != null and str(world.get("place_id")) in PLACES


static func depth_at(world: Object, x: float, z: float) -> float:
	return -float(world.call("height", x, z))


## The spot id at a water point.
static func classify(world: Object, at: Vector3) -> String:
	# A place that knows its own water says so.
	if world.has_method("spot_at"):
		var said: String = world.call("spot_at", at.x, at.z)
		if not said.is_empty(): return said
	var depth := depth_at(world, at.x, at.z)
	if depth < SHALLOW_M:
		return "shallows"
	if float(world.call("shore", at.x, at.z)) > -EDGE_M:
		return "edge"
	# Only water counts: the bank itself is not a drop.
	var steep := 0.0
	for step in [Vector2(PROBE_M, 0), Vector2(-PROBE_M, 0), Vector2(0, PROBE_M), Vector2(0, -PROBE_M)]:
		var near := depth_at(world, at.x + step.x, at.z + step.y)
		if near > 0.0:
			steep = maxf(steep, absf(near - depth))
	if steep >= STEEP_M:
		return "dropoff"
	if depth >= DEEP_M:
		return "deep"
	return OPEN


## True when the place's nearest rise in the last RISE_MSEC was close to `at`.
static func rise_near(world: Object, at: Vector3, now_msec: int) -> bool:
	var list: Variant = world.get("rises")
	if not list is Array:
		return false
	var nearest := INF
	for one in list:
		if not one is Dictionary or not (one as Dictionary).has("at"):
			continue
		var p: Vector3 = one["at"]
		var age := now_msec - int(one.get("msec", -RISE_MSEC - 1))
		if age >= 0 and age <= RISE_MSEC:
			nearest = minf(nearest, Vector2(p.x - at.x, p.z - at.z).length())
	return nearest <= RISE_M


## Conditions with the rig's column added for a rise, so the kinds that rise
## are weighed as the fish they come up as.
static func with_rise_column(conditions: Dictionary) -> Dictionary:
	if conditions.get("rise", "") != "near" or not conditions.has("column"):
		return conditions
	var out := conditions.duplicate()
	out["rise_column"] = str(conditions["column"])
	return out


## The map's living fish state when it offers sight casting (a map that names
## features kind "sight_cast" and exposes sight_state()), else null. A map
## without the feature is never asked for its state.
static func sight_state(world: Object) -> Object:
	if world == null or not world.has_method("fishing_features") or not world.has_method("sight_state"):
		return null
	var features: Variant = world.call("fishing_features")
	if not features is Dictionary or str((features as Dictionary).get("kind", "")) != SIGHT_KIND:
		return null
	var state: Variant = world.call("sight_state")
	return state if state != null and state is Object else null


## Bite conditions for a cast landing at `at`. Empty where spots are off, and
## open water without a rise adds nothing. `weather` is the outing's weather:
## only the sight-casting rise bonuses change in rain.
static func conditions(world: Object, at: Vector3, now_msec: int, weather := "clear") -> Dictionary:
	if not enabled(world):
		return {}
	var out := {}
	var id := classify(world, at)
	if id != OPEN:
		out["spot"] = id
	var near := rise_near(world, at, now_msec)
	if near:
		out["rise"] = "near"
	if sight_state(world) == null:
		return out
	var wet := weather == "rain"
	if near and wet:
		out["rise_rain"] = "near"
	var list: Variant = world.get("rises")
	if list is Array:
		for one in list:
			if not one is Dictionary:
				continue
			var entry: Dictionary = one
			if not entry.has("at"):
				continue
			var stamp := int(entry.get("msec", -RISE_MSEC - 1))
			var age := now_msec - stamp
			if age < 0 or age > RISE_MSEC:
				continue
			var p: Vector3 = entry.at
			var forward := p.z - at.z
			if forward >= RISE_ABOVE_WINDOW.x - EDGE and forward <= RISE_ABOVE_WINDOW.y + EDGE \
					and absf(p.x - at.x) <= RISE_ABOVE_SIDE + EDGE:
				out["rise_above"] = "rain" if wet else "clear"
				break
	return out


## species_id -> {"spot": table, "rise": table, "rise_column": table,
## "ahead": table, "ahead_rain": table, "rise_rain": table,
## "rise_above": table} for BiteModel. The ahead and rain tables are only
## read when a sight-casting map puts those conditions in spot_conditions.
static func bite_traits() -> Dictionary:
	var out := {}
	for species_id in Rigs.FEEDS:
		var column: String = Rigs.FEEDS[species_id]
		var at_rise: String = RISE_AS.get(species_id, column)
		var rise_factor: float = RISE[at_rise]
		var own: Dictionary = {"spot": BY_COLUMN[column].duplicate(), "rise": {"near": rise_factor},
			"ahead": {species_id: AHEAD_FACTOR}, "ahead_rain": {species_id: AHEAD_RAIN},
			"rise_above": {"clear": RISE_ABOVE, "rain": RISE_ABOVE_RAIN},
			"rise_rain": {"near": (1.0 + (rise_factor - 1.0) * RISE_RAIN_KEEP) / rise_factor}}
		if at_rise != column:
			var shift := {}
			for at in Rigs.COLUMNS:
				shift[at] = Rigs.column_factor(at_rise, at) / Rigs.column_factor(column, at)
			own["rise_column"] = shift
		out[species_id] = own
	return out


## Trait tables from both sources, per species and per key.
static func merge_traits(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for source in [a, b]:
		for species_id in source:
			var mine: Dictionary = out.get(species_id, {})
			mine.merge(source[species_id], true)
			out[species_id] = mine
	return out
