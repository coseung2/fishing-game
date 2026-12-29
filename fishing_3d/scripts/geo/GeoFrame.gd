extends RefCounted
## Where a point of the world is, for the compass and the map. The world is
## x/z metres. The Geo contract puts a real place (UTM 52N) at x = east offset
## and z = minus north offset from its origin. A made-up place is a local grid:
## it has no real north, so nothing may name a bearing or a latitude there.

const LOCAL := "local"
const UTM52N := "utm52n"
## A made-up place's numbers are read from a corner this far out, so that no
## player meets a minus sign. Codes keep the plain offset from the middle.
const CORNER := 150

var map_id := ""
var geo_version := ""
var water_body_id := ""
var crs := LOCAL
## UTM easting and northing of world (0, 0). Real places only.
var origin_east := 0.0
var origin_north := 0.0


## meta: map_id, geo_version, water_body_id, crs, origin_east_m,
## origin_north_m. A place is real only when crs, geo_version and both
## origins all say so.
func _init(meta: Dictionary = {}) -> void:
	map_id = str(meta.get("map_id", ""))
	geo_version = str(meta.get("geo_version", ""))
	water_body_id = str(meta.get("water_body_id", ""))
	var east: Variant = meta.get("origin_east_m")
	var north: Variant = meta.get("origin_north_m")
	if str(meta.get("crs", "")) == UTM52N and geo_version != "" and _number(east) and _number(north):
		crs = UTM52N
		origin_east = float(east)
		origin_north = float(north)


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


func is_real() -> bool:
	return crs == UTM52N


## The flat (x, z) of a world position; a boat's sea carries its own offset.
static func flat(world: Object, at: Vector3) -> Vector2:
	if world != null and world.has_method("sea_at"):
		var sea: Vector2 = world.call("sea_at", at.x, at.z)
		return sea
	return Vector2(at.x, at.z)


## The exchange record. In a local grid east_m and north_m are grid offsets.
func to_geo(xz: Vector2) -> Dictionary:
	return {"map_id": map_id, "geo_version": geo_version, "east_m": origin_east + xz.x,
		"north_m": origin_north - xz.y, "water_body_id": water_body_id}


func from_geo(point: Dictionary) -> Vector2:
	return Vector2(float(point.east_m) - origin_east, origin_north - float(point.north_m))


## A spot to the metre as a plain word ([a-z0-9_]), so a catch log can keep
## it. Local grid: x and y (y is minus z). Real place: e and n. "m" is minus.
func grid_code(xz: Vector2) -> String:
	if is_real():
		var point := to_geo(xz)
		return "e%s_n%s" % [_part(point.east_m), _part(point.north_m)]
	return "x%s_y%s" % [_part(xz.x), _part(-xz.y)]


## The same from a world position, with no screen involved.
func grid_code_at(world: Object, at: Vector3) -> String:
	return grid_code(flat(world, at))


## The letters shown for a code, or "" when it is not one.
static func grid_words(code: String) -> String:
	var parts := code.split("_")
	if parts.size() != 2 or parts[0].length() < 2 or parts[1].length() < 2:
		return ""
	var values: Array = []
	for part: String in parts:
		var digits := part.substr(1)
		var minus := digits.begins_with("m")
		if minus:
			digits = digits.substr(1)
		if not digits.is_valid_int():
			return ""
		values.append(-int(digits) if minus else int(digits))
	match parts[0].substr(0, 1) + parts[1].substr(0, 1):
		"xy":
			return "%d : %d" % [values[0] + CORNER, values[1] + CORNER]
		"en":
			return "E %d · N %d" % values
	return ""


## The flat spot a local code names, or INF when it is not one.
static func spot_of(code: String) -> Vector2:
	var parts := code.split("_")
	if parts.size() != 2 or not parts[0].begins_with("x") or not parts[1].begins_with("y") or grid_words(code) == "":
		return Vector2.INF
	var out: Array = []
	for part: String in parts:
		var digits := part.substr(1)
		out.append(-digits.substr(1).to_float() if digits.begins_with("m") else digits.to_float())
	return Vector2(out[0], -out[1])


static func _part(value: float) -> String:
	var whole := roundi(value)
	return "m%d" % -whole if whole < 0 else str(whole)


func place_words(xz: Vector2) -> String:
	return grid_words(grid_code(xz))


## Degrees from where the view points to a spot, right positive.
static func relative_deg(from: Vector2, yaw: float, to: Vector2) -> float:
	var way := to - from
	if way.length_squared() < 0.000001:
		return 0.0
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	return rad_to_deg(atan2(way.dot(right), way.dot(ahead)))


static func relative_words(deg: float) -> String:
	var off := absi(roundi(deg))
	if off <= 10:
		return "앞"
	if off >= 170:
		return "뒤"
	return ("오른쪽 %d°" if deg > 0.0 else "왼쪽 %d°") % off


## Bearing of the view, clockwise from UTM grid north. Real places only.
static func heading_deg(yaw: float) -> float:
	return fposmod(-rad_to_deg(yaw), 360.0)
