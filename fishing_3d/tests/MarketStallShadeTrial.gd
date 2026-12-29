extends "res://tools/CheckedTree.gd"
## CI: (?m)^MARKET_STALL_SHADE: [1-9]\d* checks, 0 failures$
## CPU-only inner shade reconstruction must match the prior immediate
## renderer round trip, including its octahedral normal quantization.
const Stall := preload("res://maps/photoreal/MarketStall.gd")
const Mesher := preload("res://assets/AquariumMeshes.gd")
var checks := 0
var failures := 0

class PlaceFixture extends Node3D:
	var solids := []
	func paint(hex: String, rough := .7, metal := 0.0) -> StandardMaterial3D:
		return _flat_paint(hex, rough, metal)
	func _flat_paint(hex: String, rough: float, metal: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = rough
		m.metallic = metal
		return m
	func glow(hex: String, energy := 1.0) -> StandardMaterial3D:
		var m := paint(hex)
		m.emission_enabled = true
		m.emission = Color(hex)
		m.emission_energy_multiplier = energy
		return m
	func later(what: Callable) -> void:
		what.call() # As MapBase.later does on the main thread.
	func solid(pos: Vector3, size: Vector3) -> void:
		solids.append([pos, size])

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, desc: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("MARKET_STALL_SHADE_FAIL: ", desc)

func _inner() -> SurfaceTool:
	var inner := Mesher.surface()
	Mesher.lathe(inner, Vector3.ZERO, PackedVector2Array([Vector2(.0006, -.030), Vector2(.050, -.032), Vector2(.108, -.058), Vector2(.166, -.116), Vector2(.176, -.142)]), 36)
	return inner

# Reference path: the former intermediate renderer mesh and readback.
func _old_inside_out(tool: SurfaceTool) -> SurfaceTool:
	var arrays := tool.commit().surface_get_arrays(0)
	var out := Mesher.surface()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(0, v.size(), 3):
		for k: int in [0, 2, 1]: Mesher._vert(out, v[i + k], -n[i + k], uv[i + k])
	return out

func run() -> void:
	var old := _old_inside_out(_inner())
	var candidate := Stall._inside_out(_inner())
	check(var_to_bytes(old.commit_to_arrays()) == var_to_bytes(candidate.commit_to_arrays()), "exact CPU arrays, including positions, normals, UVs, colors and winding")
	var old_mesh := Mesher.finish(old)
	var new_mesh := Mesher.finish(candidate)
	var expected := var_to_bytes(old_mesh.surface_get_arrays(0))
	check(var_to_bytes(new_mesh.surface_get_arrays(0)) == expected, "exact indexed renderer arrays incl tangents")
	check(old_mesh.get_aabb() == new_mesh.get_aabb(), "exact mesh bounds")
	check(old_mesh.surface_get_array_len(0) == 296 and old_mesh.surface_get_array_index_len(0) == 864, "intact 288 shade triangles")
	# Use the real MarketStall constructor at the hall's authored board pose.
	var p := PlaceFixture.new()
	var at := Transform3D(Basis(Vector3.UP, PI), Vector3(11, 2.72, 40.8))
	var stall := Stall.new(p, at)
	var shades := []
	for n in stall.get_children():
		if not n is MeshInstance3D or not n.get_meta(&"open", false): continue
		var m := n.material_override as StandardMaterial3D
		if m != null and m.emission_enabled:
			shades.append(n)
			check(var_to_bytes(n.mesh.surface_get_arrays(0)) == expected, "constructor uses same inner shade")
			check(n.mesh.get_aabb() == old_mesh.get_aabb(), "constructor shade bounds")
			check(n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.gi_mode == GeometryInstance3D.GI_MODE_STATIC and n.visibility_range_end == 60.0, "unchanged shade render flags")
			check(is_equal_approx(m.emission_energy_multiplier, .55) and m.emission.is_equal_approx(Color("ffdcae")), "unchanged enamel lining finish")
	check(shades.size() == 2 and shades[0].transform != shades[1].transform, "two distinct shade placements")
	check(stall.transform == at and stall.name == &"MarketStall", "board frame")
	check(stall.get_child_count() == 49 and p.solids.size() == 7, "stall children and collision count")
	check(stall._slate != null and stall._writing == null and stall.day == -1, "fresh dynamic board state")
	stall.free()
	p.free()
	print("MARKET_STALL_SHADE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
