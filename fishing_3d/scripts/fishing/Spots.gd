extends RefCounted
## Spots: what the water is like where the float lands. Walking along the
## bank and casting at a shallow margin, a steep drop or open deep water now
## changes which species come, and a cast close to a fish that just rose
## draws surface and mid-water feeders. BiteModel weighs the result like any
## other condition, through bite_traits().
##
## A spot is read from the map contract alone (height and shore at the
## landing point), so no map script needs spot data. The "open" spot adds no
## condition, so open water bites exactly as before.
##
## Sanbit keeps its original odds for now: its seeded trials pin the exact
## species drawn at the dock landing. It joins PLACES together with updated
## trials.

const Rigs = preload("res://scripts/fishing/Rigs.gd")

## Places whose bites follow the spot.
const PLACES := ["mist_valley", "solgae_bend", "estuary_breakwater", "cypress_bayou",
	"fuji_lake", "amazon_blackwater", "casimbu_riffle", "tidal_flat",
	"open_sea", "jeju_rocks"]

const OPEN := "open"
const SPOTS := {
	"shallows": {"title": "얕은 물가", "hint": "수면 가까이 노는 물고기가 많아요"},
	"edge": {"title": "물가 가장자리", "hint": "가장자리에 숨어 기다리는 물고기가 많아요"},
	"dropoff": {"title": "깊어지는 골", "hint": "바닥과 중층 물고기가 오가는 길목이에요"},
	"deep": {"title": "깊은 곳", "hint": "바닥에 붙어 사는 물고기가 많아요"},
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
	"surface": {"shallows": 1.5, "edge": 1.2, "dropoff": 0.8, "deep": 0.6},
	"mid": {"shallows": 1.0, "edge": 1.4, "dropoff": 1.3, "deep": 1.0},
	"bottom": {"shallows": 0.7, "edge": 1.0, "dropoff": 1.5, "deep": 1.5},
}

## A cast landing this close to a rise, this soon after it, counts as near.
const RISE_M := 4.5
const RISE_MSEC := 8000
const RISE := {"surface": 2.0, "mid": 1.5, "bottom": 1.0}


static func enabled(world: Object) -> bool:
	return world != null and str(world.get("place_id")) in PLACES


static func depth_at(world: Object, x: float, z: float) -> float:
	return -float(world.call("height", x, z))


## The spot id at a water point.
static func classify(world: Object, at: Vector3) -> String:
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


## True when the place's last rise was close to `at` and recent.
static func rise_near(world: Object, at: Vector3, now_msec: int) -> bool:
	var last: Variant = world.get("last_rise")
	if not last is Dictionary or not (last as Dictionary).has("at"):
		return false
	var p: Vector3 = last["at"]
	var age := now_msec - int(last.get("msec", -RISE_MSEC - 1))
	return age >= 0 and age <= RISE_MSEC and Vector2(p.x - at.x, p.z - at.z).length() <= RISE_M


## Bite conditions for a cast landing at `at`. Empty where spots are off, and
## open water without a rise adds nothing.
static func conditions(world: Object, at: Vector3, now_msec: int) -> Dictionary:
	if not enabled(world):
		return {}
	var out := {}
	var id := classify(world, at)
	if id != OPEN:
		out["spot"] = id
	if rise_near(world, at, now_msec):
		out["rise"] = "near"
	return out


## species_id -> {"spot": table, "rise": table} for BiteModel.
static func bite_traits() -> Dictionary:
	var out := {}
	for species_id in Rigs.FEEDS:
		var column: String = Rigs.FEEDS[species_id]
		out[species_id] = {"spot": BY_COLUMN[column].duplicate(), "rise": {"near": RISE[column]}}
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
