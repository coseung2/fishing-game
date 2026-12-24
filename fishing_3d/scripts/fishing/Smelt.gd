extends RefCounted
## The smelt of the lake under Fuji. They lie in the deep water in a few tight
## shoals that never settle: each stays over one piece of water for a while and
## then crosses to another, so an angler who wants many of them goes after them.
##
## Where they are comes from the day and the outing's clock alone. The shoal that
## is seen (maps/SmeltShoals.gd) is the one that bites, and no dice are thrown.

const PLACE := "fuji_lake"
const KIND := "bingeo"
## Each has its own third of the shore, so one is never a long walk away.
const SHOALS := 3
## A cast this near the middle of one comes down among them (m).
const REACH := 4.0
## Game minutes one stays, the crossing at the end of them included.
const STAYS := 36.0
const CROSSES := 3.0
## How many of those a day holds.
const LEGS := 40
## The water they keep to: this far off the bank, and this far along it (m). All
## of it is within a cast of the promenade, and some of it hangs by the jetty.
const OFF := Vector2(13.0, 19.5)
const ALONG := Vector2(-46.0, 24.0)
const GRID := 2.5
## How far they cross at a time (m).
const NEXT := Vector2(6.0, 20.0)
## A smelt's share of the bites (Schools) over a shoal and away from one.
const AMONG := 240.0
const ELSEWHERE := .10

## By shoal: the places it may stay.
var waters: Array[PackedVector2Array] = []
## By shoal: where it stays, leg by leg.
var _plan: Array[PackedVector2Array] = []


func _init(world: Object, day: int) -> void:
	var all: Array[Vector2] = []
	for ix in int((ALONG.y - ALONG.x) / GRID) + 1:
		for iz in 24:
			var at := Vector2(ALONG.x + ix * GRID, 12.0 - iz * GRID)
			var off := -float(world.call("shore", at.x, at.y))
			if off >= OFF.x and off <= OFF.y and _open(world, at): all.append(at)
	all.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	for k in SHOALS: waters.append(PackedVector2Array(all.slice(all.size() * k / SHOALS, all.size() * (k + 1) / SHOALS)))
	turn(day)


## Deep water all round, and nothing in the way of a float.
static func _open(world: Object, at: Vector2) -> bool:
	for i in 9:
		var p := at if i == 8 else at + Vector2.from_angle(TAU * i / 8.0) * REACH * .8
		if float(world.call("height", p.x, p.y)) > -1.6 or world.call("cast_blocked", Vector3(p.x, 0, p.y)): return false
	return true


## Another day. Each ends where the next one begins, so midnight is not seen.
func turn(day: int) -> void:
	_plan.clear()
	for k in SHOALS:
		var mine := waters[k]
		var way := PackedVector2Array()
		if not mine.is_empty():
			way.append(_first(day, k))
			for leg in range(1, LEGS): way.append(_next(way[leg - 1], mine, hash([day, k, leg])))
			way.append(_first(day + 1, k))
		_plan.append(way)


func _first(day: int, k: int) -> Vector2:
	return waters[k][posmod(hash([day, k, "first"]), waters[k].size())]


static func _next(from: Vector2, mine: PackedVector2Array, roll: int) -> Vector2:
	var near := Array(mine).filter(func(at: Vector2) -> bool: return at.distance_to(from) >= NEXT.x and at.distance_to(from) <= NEXT.y)
	return from if near.is_empty() else near[posmod(roll, near.size())]


## Where a shoal is at a game minute. They do not all move at once.
func at(k: int, minute: float) -> Vector2:
	if _plan[k].is_empty(): return Vector2.INF
	var clock := minute + k * STAYS / SHOALS
	var leg := clampi(int(clock / STAYS), 0, LEGS)
	var going := (clock - leg * STAYS - (STAYS - CROSSES)) / CROSSES
	if going <= 0.0 or leg >= LEGS: return _plan[k][leg]
	return _plan[k][leg].lerp(_plan[k][leg + 1], smoothstep(0.0, 1.0, going))


## The shoal a cast at this point comes down among, or -1.
func over(x: float, z: float, minute: float) -> int:
	var best := -1
	var near := REACH
	for k in SHOALS:
		var far := at(k, minute).distance_to(Vector2(x, z))
		if far <= near:
			near = far
			best = k
	return best
