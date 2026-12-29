extends RefCounted
## The pins of the compass and the map. A pin is {id, kind, label, at: Vector2}
## with `at` in flat world metres. Only the kinds below exist, and only those
## four keys are kept, so nothing about fish, schools or bites can ride along.

const GeoFrame := preload("res://scripts/geo/GeoFrame.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const MARK := "mark"
const KINDS := {"lodge": "관리소", "sign": "표지판", "start": "시작 자리", "rod": "낚싯대",
	"spot": "낚시 자리", "mark": "내 표시"}

## The chosen pin's id, or "".
var target := ""
var _places: Array = []
var _mark: Dictionary = {}
## place_id -> {point index: true}: named spots cast into since the game began.
var _visited: Dictionary = {}


static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var pin: Dictionary = raw
	var kind := str(pin.get("kind", ""))
	var id := str(pin.get("id", ""))
	var at: Variant = pin.get("at")
	if id == "" or not KINDS.has(kind) or not at is Vector2:
		return {}
	var point: Vector2 = at
	if not point.is_finite():
		return {}
	var label := str(pin.get("label", ""))
	return {"id": id, "kind": kind, "label": label if label != "" else str(KINDS[kind]), "at": point}


## Takes the place's pins. The player's own mark is kept apart.
func replace(raw: Array) -> void:
	_places = []
	var seen := {}
	for one in raw:
		var pin := clean(one)
		if pin.is_empty() or pin.id == MARK or seen.has(pin.id):
			continue
		seen[pin.id] = true
		_places.append(pin)
	if target != "" and find(target).is_empty():
		target = ""


func all() -> Array:
	var out := _places.duplicate()
	if not _mark.is_empty():
		out.append(_mark)
	return out


func find(id: String) -> Dictionary:
	for pin: Dictionary in all():
		if pin.id == id:
			return pin
	return {}


func target_pin() -> Dictionary:
	return find(target)


## The player's own mark, or {}.
func mark_pin() -> Dictionary:
	return _mark


## Next or previous pin, with "no target" as one stop of the round.
func step(way: int) -> String:
	var ids: Array = [""]
	for pin: Dictionary in all():
		ids.append(pin.id)
	var from := maxi(ids.find(target), 0)
	target = str(ids[posmod(from + way, ids.size())])
	return target


func select(id: String) -> void:
	target = id if not find(id).is_empty() else ""


func mark(at: Vector2) -> void:
	_mark = clean({"id": MARK, "kind": MARK, "at": at})
	if not _mark.is_empty():
		target = MARK


func unmark() -> void:
	_mark = {}
	if target == MARK:
		target = ""


## A new place: the mark belonged to the old one.
func leave() -> void:
	unmark()
	replace([])


## Call once when a float settles. Only a named spot cast into is shown later.
func note_cast(world: Object, at: Vector3) -> void:
	var points := _points(world)
	var best := -1
	var near := INF
	for i in points.size():
		var far: float = Vector2(points[i][0] - at.x, points[i][1] - at.z).length()
		if far < near:
			near = far
			best = i
	if best < 0 or near > float(points[best][2]):
		return
	var place := str(world.get("place_id"))
	if not _visited.has(place):
		_visited[place] = {}
	_visited[place][best] = true


static func _constants(world: Object) -> Dictionary:
	var script: Script = world.get_script()
	return {} if script == null else script.get_script_constant_map()


static func _points(world: Object) -> Array:
	var points: Variant = _constants(world).get("POINTS", [])
	return points if points is Array else []


## Reads what the place and the camp already know. It changes neither.
func gather(world: Object, camp = null) -> Array:
	var out: Array = []
	var constants := _constants(world)
	if world.has_method("has_shop") and world.call("has_shop") and constants.has("DOOR"):
		var door: Vector3 = constants["DOOR"]
		out.append({"id": "lodge", "kind": "lodge", "at": GeoFrame.flat(world, door)})
	var board: Variant = world.get("travel_sign_at")
	if board is Vector3 and (board as Vector3).is_finite():
		out.append({"id": "sign", "kind": "sign", "at": GeoFrame.flat(world, board)})
	if camp != null:
		for slot in camp.SLOTS:
			if not camp.laid(slot) or camp.stands[slot] == null:
				continue
			var stand: Node3D = camp.stands[slot]
			var stood: Vector3 = stand.global_position if stand.is_inside_tree() else stand.position
			out.append({"id": "rod%d" % (slot + 1), "kind": "rod", "label": "%d번 낚싯대" % (slot + 1),
				"at": GeoFrame.flat(world, stood)})
	var points := _points(world)
	var seen: Dictionary = _visited.get(str(world.get("place_id")), {})
	for i in points.size():
		if seen.has(i):
			var kind := str(points[i][3])
			out.append({"id": "spot%d" % i, "kind": "spot",
				"label": str(Spots.SPOTS.get(kind, {}).get("title", "")),
				"at": Vector2(points[i][0], points[i][1])})
	return out
