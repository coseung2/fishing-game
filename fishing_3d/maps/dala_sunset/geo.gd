extends RefCounted
## The mesh, casts and spawn use MapBase.ground's NW→SE triangle diagonal.
const BASE := "res://maps/dala_sunset/data/"
const N := 91
var h := PackedFloat32Array()
var s := PackedFloat32Array()
var meta: Dictionary
var horizon: Dictionary

func _init() -> void:
	meta = JSON.parse_string(FileAccess.get_file_as_string(BASE + "manifest.json"))
	horizon = JSON.parse_string(FileAccess.get_file_as_string(BASE + "horizon.json"))
	h = _grid("height", meta.height_f32le_sha256)
	s = _grid("shore", meta.shore_f32le_sha256)

func _grid(id: String, digest: String) -> PackedFloat32Array:
	var a: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + id + ".json"))
	if not a is Array or a.size() != N*N:
		push_error("Dal-a invalid grid: " + id)
		return PackedFloat32Array()
	var v := PackedFloat32Array(a)
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(v.to_byte_array())
	if hash_ctx.finish().hex_encode() != digest:
		push_error("Dal-a grid hash mismatch: " + id)
		return PackedFloat32Array()
	return v

func valid() -> bool:
	return h.size() == N*N and s.size() == N*N and horizon.angle_deg_range_m.size() == 720

func triangle(a: PackedFloat32Array, x: float, z: float) -> float:
	var gx := clampf((x+450.0)/10.0, 0.0, 90.0)
	var gz := clampf((z+450.0)/10.0, 0.0, 90.0)
	var i := mini(floori(gx),89)
	var j := mini(floori(gz),89)
	var u := gx-i
	var v := gz-j
	var k := j*N+i
	if u >= v: return (1.0-u)*a[k]+(u-v)*a[k+1]+v*a[k+N+1]
	return (1.0-v)*a[k]+(v-u)*a[k+N]+u*a[k+N+1]
