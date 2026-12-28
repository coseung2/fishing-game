extends RefCounted
## Isolated coordinate contract. No scene/catalog integration.
## east_m/north_m are metre offsets from manifest origin, NOT lon/lat.
## Godot local float vectors are used only after subtracting absolute UTM coordinates.
## Y is supplied separately; water height is not a geographic elevation datum.
const SCHEMA := 1
var map_id: String
var geo_version: int
var e0: float
var n0: float
var source_step_m: int
var cells_per_tile: int
var source_min_e: int
var source_max_e: int
var source_min_n: int
var source_max_n: int

func _init(manifest: Dictionary) -> void:
	map_id = String(manifest["map_id"])
	geo_version = int(manifest["geo_version"])
	e0 = float(manifest["origin_easting_m"])
	n0 = float(manifest["origin_northing_m"])
	source_step_m = int(manifest["source_step_m"])
	cells_per_tile = int(manifest["cells_per_tile"])
	source_min_e = int(manifest["vertex_min_e"])
	source_max_e = int(manifest["vertex_max_e"])
	source_min_n = int(manifest["vertex_min_n"])
	source_max_n = int(manifest["vertex_max_n"])
	assert(source_step_m > 0 and cells_per_tile > 0)
	assert(source_max_e > source_min_e and source_max_n > source_min_n)
	assert(not map_id.is_empty() and geo_version > 0)

func from_local(p: Vector3, water_body_id: String) -> Dictionary:
	return {"map_id":map_id,"geo_version":geo_version,
		"east_m":float(p.x),"north_m":-float(p.z),"water_body_id":water_body_id}

func valid_coordinate(c: Dictionary) -> bool:
	if c.get("map_id") != map_id or c.get("geo_version") != geo_version:
		return false
	if not (c.get("water_body_id") is String):
		return false
	for key in ["east_m","north_m"]:
		var v: Variant = c.get(key)
		if not (v is float or v is int) or not is_finite(float(v)):
			return false
	var east := float(c["east_m"])
	var north := float(c["north_m"])
	return east >= source_min_e * source_step_m and east <= source_max_e * source_step_m and north >= source_min_n * source_step_m and north <= source_max_n * source_step_m

func to_local(c: Dictionary, y: float) -> Vector3:
	assert(valid_coordinate(c))
	return Vector3(float(c["east_m"]), y, -float(c["north_m"]))

func to_utm(c: Dictionary) -> Dictionary:
	assert(valid_coordinate(c))
	return {"easting_m":e0+float(c["east_m"]), "northing_m":n0+float(c["north_m"])}

func from_utm(easting_m: float, northing_m: float, water_body_id: String) -> Dictionary:
	return {"map_id":map_id,"geo_version":geo_version,
		"east_m":easting_m-e0,"north_m":northing_m-n0,"water_body_id":water_body_id}

## Half-open tile ownership internally; outermost sampled vertex belongs
## to last available tile. Negative indices use floor, never truncation.
func tile_of(c: Dictionary) -> Vector2i:
	assert(valid_coordinate(c))
	var e := float(c["east_m"])
	var n := float(c["north_m"])
	var width := source_step_m * cells_per_tile
	var tx := floori(e / width)
	var tn := floori(n / width)
	if e == source_max_e * source_step_m:
		tx = ceili(e / width)-1
	if n == source_max_n * source_step_m:
		tn = ceili(n / width)-1
	return Vector2i(tx, tn)

## Inclusive vertex bounds, clipped to the sampled domain. The integer
## sample at a shared edge must be read from one source, not independently interpolated.
func vertex_bounds(tile: Vector2i) -> Dictionary:
	var min_e := maxi(tile.x*cells_per_tile, source_min_e)
	var max_e := mini((tile.x+1)*cells_per_tile, source_max_e)
	var min_n := maxi(tile.y*cells_per_tile, source_min_n)
	var max_n := mini((tile.y+1)*cells_per_tile, source_max_n)
	if min_e >= max_e or min_n >= max_n:
		return {}
	return {"min_e":min_e,"max_e":max_e,"min_n":min_n,"max_n":max_n}

func sample_key(e: int, n: int) -> String:
	assert(e >= source_min_e and e <= source_max_e and n >= source_min_n and n <= source_max_n)
	return "%s/%d/%d/%d" % [map_id,geo_version,e,n]

## Convert a clipped tile's local sample indices to an immutable source-grid
## reference. Source array uses row-major rows from north to south (Godot +Z).
## Adjacent tiles share the same index and key despite different local columns.
func sample_ref(tile: Vector2i, column: int, row: int) -> Dictionary:
	var b := vertex_bounds(tile)
	if b.is_empty() or column < 0 or row < 0 or column > b.max_e-b.min_e or row > b.max_n-b.min_n:
		return {}
	var e: int = b.min_e + column
	var n: int = b.max_n - row
	return {"e":e, "n":n, "key":sample_key(e,n),
		"source_index":(source_max_n-n)*(source_max_e-source_min_e+1)+(e-source_min_e)}
