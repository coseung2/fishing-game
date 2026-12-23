extends RefCounted
## Groundbait: chummed water where bait keeps landing. At Sanbit only, each
## landing of a non-lure rig feeds a spot; fish gather there while the chum
## holds (half gone after five minutes), so the next cast there waits less
## and a laid rod tries again sooner. The ground has its own clock, ticked by
## the map, so it never reads the system time.

## Places where chummed water gathers fish.
const PLACES := ['sanbit_reservoir']
## Strength halves every this many seconds.
const HALF_LIFE := 300.0
## A spot weaker than this is gone.
const FLOOR := .02
## A landing this close to a spot feeds it.
const NEAR_M := 3.5
const FEED_ADD := .22
## A fed spot moves this share of the way to the new landing.
const SHIFT := .3
const MAX_SPOTS := 6
## How near the strongest spot pulls at full strength, and where it stops.
const NEAR_GATHER_M := 2.0
const FAR_GATHER_M := 5.0
## A fish landed there adds this much.
const LAND_ADD := .1

## Each spot: [Vector2 position on the water, strength 0..1].
var spots: Array = []


## Time passes: chum fades and a spot too weak to matter is gone.
func tick(dt: float) -> void:
	var fade := pow(.5, dt / HALF_LIFE)
	var kept: Array = []
	for spot in spots:
		spot[1] = float(spot[1]) * fade
		if spot[1] >= FLOOR:
			kept.append(spot)
	spots = kept


## A bait rig landed at `at`: feed the nearest spot within reach, or make one.
## rich: how much this bait feeds it against a worm.
func feed(at: Vector3, rich := 1.0) -> void:
	var p := Vector2(at.x, at.z)
	var i := _nearest(p)
	if i >= 0:
		var spot: Array = spots[i]
		spot[0] = (spot[0] as Vector2).lerp(p, SHIFT)
		spot[1] = minf(1.0, float(spot[1]) + FEED_ADD * rich)
		return
	if spots.size() >= MAX_SPOTS:
		spots.remove_at(_weakest())
	spots.append([p, FEED_ADD * rich])


## A fish landed at `at`: the spot there holds a little more.
func landed(at: Vector3) -> void:
	var i := _nearest(Vector2(at.x, at.z))
	if i >= 0:
		spots[i][1] = minf(1.0, float(spots[i][1]) + LAND_ADD)


## How strongly the chum pulls fish to `at`: for every spot its strength
## times the falloff (full within NEAR_GATHER_M, smoothly none at
## FAR_GATHER_M), taking the largest. A weak spot close by still counts when
## the strongest one is far away.
func gathered(at: Vector3) -> float:
	var best := 0.0
	var p := Vector2(at.x, at.z)
	for spot in spots:
		var d := (spot[0] as Vector2).distance_to(p)
		best = maxf(best, float(spot[1]) * (1.0 - smoothstep(NEAR_GATHER_M, FAR_GATHER_M, d)))
	return best


## The strongest spot as [Vector2, strength], or [] when there is none.
func strongest() -> Array:
	var best: Array = []
	for spot in spots:
		if best.is_empty() or float(spot[1]) > float(best[1]):
			best = spot
	return best


func clear() -> void:
	spots = []


func _nearest(p: Vector2) -> int:
	var found := -1
	var best := NEAR_M
	for i in spots.size():
		var d := (spots[i][0] as Vector2).distance_to(p)
		if d <= best:
			best = d
			found = i
	return found


func _weakest() -> int:
	var weak := 0
	for i in spots.size():
		if float(spots[i][1]) < float(spots[weak][1]):
			weak = i
	return weak
