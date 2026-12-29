extends "res://maps/LakeLife.gd"
## What lives along a mountain stream: schools of minnows holding in the slack
## under the banks, skaters in the still corners, darters over the pool, frogs
## at the edge, and tits, a woodpecker and an owl in the wood. The place tells
## where its banks are (round_shore, shore) and which way the water lies
## (toward_water).

## Birds and frogs of ponds and paddies, not of a mountain stream.
const ABSENT := ['pond_frog', 'heron']
## A quiet pool's shallows, where minnows school and skaters row: [x, z], set by
## the place before setup().
var slack: Array = []
## Where darters may sit.
var perches: Array = []


func _init() -> void:
	calls = CALLS.filter(func(c: Dictionary) -> bool: return not ABSENT.has(c.id) and c.from != 'pier')
	# No crickets or grasshoppers yet in early summer.
	beds = ['reservoir_rain']
	# Early summer: green-bodied ones.
	darter_tints = {'abdomen': Vector3(.012, .075, .055), 'thorax': Vector3(.02, .06, .035), 'eye': Vector3(.03, .02, .012)}


## What can be heard now, by name, for the lodge's page.
static func heard(period_id: String, weather_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if weather_id == 'rain': out.append('빗소리')
	for call in CALLS:
		if not ABSENT.has(call.id) and call.from != 'pier' and not call.name.is_empty() and gap(call, period_id, weather_id) > 0.0: out.append(call.name)
	return out


func _find_edge() -> void: pass


func _bearing(p: Vector3) -> float: return world.bearing(p.x, p.z)
func _inward(p: Vector3) -> Vector3: return world.toward_water(p.x, p.z)
func _from_water(p: Vector3) -> float: return world.shore(p.x, p.z)
func _bank(a: float, off: float) -> Vector3: return world.round_shore(a, off)


func _set_shoals() -> void:
	var meshes := []
	if decorative_shoals:
		meshes = [_fish('fry', 'l0', 'minnow', Vector3(.19, .20, .15), .11, .14),
			_fish('fry', 'l1', 'minnow', Vector3(.19, .20, .15), .11, .14)]
	for at: Vector2 in slack:
		var path := PackedVector3Array()
		if decorative_shoals:
			for i in 40:
				var u := i * TAU / 40.0
				path.append(_swum(Vector3(at.x + .9 * cos(u), 0, at.y + 2.2 * sin(u)), .28))
		else: path.resize(40)
		_shoal(meshes, _clear_way(path, .28) if decorative_shoals else path, rng.randi_range(26, 54), .078, .34, .15)


func _skater_home(i: int) -> Vector3:
	var at: Vector2 = slack[i % slack.size()]
	return Vector3(at.x + rng.randfn(0.0, .7), 0, at.y + rng.randfn(0.0, 1.2))


func _set_perches() -> void:
	for p: Vector3 in perches: _perches.append(p)


## Nothing is shed yet, and the current keeps the bed clear of weed.
func _set_leaves() -> void: pass
func _set_deep() -> void: _set_silt()
