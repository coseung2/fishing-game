extends "res://tools/CheckedTree.gd"
## CI: (?m)^TIDAL_MUD_TEXTURE_TRIAL: [1-9]\d* checks, 0 failures$
const Mud := preload("res://maps/photoreal/TidalMud.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Baked := preload("res://maps/Baked.gd")
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()
func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", why)

func image(w: int, h: int, format: Image.Format, value: float) -> Image:
	var out := Image.create_empty(w, h, false, format)
	out.fill(Color(value, value, value, 1.0))
	return out

func run() -> void:
	var cache := Mud.TextureCache.new()
	var a := image(4, 4, Image.FORMAT_R8, .25)
	var same := image(4, 4, Image.FORMAT_R8, .25)
	var first := cache.texture(&"runs", a, false)
	check(first == cache.texture(&"runs", same, false), "identical separately built pixels reuse exact texture")
	var old: PackedByteArray = a.get_data()
	a.set_pixel(1, 1, Color(.7, 0, 0))
	check(a.get_data() != old and cache._slots[&"runs"].data == old, "mutating source cannot change cached payload")
	var changed := cache.texture(&"runs", a, false)
	check(changed != first and cache._slots[&"runs"].data == a.get_data(), "one byte replacement, no stale texture")
	check(changed == cache.texture(&"runs", a, false), "modified value now hits")
	var dims := image(8, 2, Image.FORMAT_R8, .25)
	var shape := cache.texture(&"runs", dims, false)
	check(shape != changed and shape.get_width() == 8 and shape.get_height() == 2, "dimension guard with same byte count")
	var rg := image(4, 2, Image.FORMAT_RG8, .25)
	var format := cache.texture(&"runs", rg, false)
	check(format != shape and cache._slots[&"runs"].meta[2] == Image.FORMAT_RG8, "format guard with same byte count")
	var policy := cache.texture(&"runs", rg, true)
	check(policy != format, "mipmap policy participates in cache key")
	rg.generate_mipmaps()
	var mip := cache.texture(&"runs", rg, true)
	check(mip != policy and cache._slots[&"runs"].meta[3], "actual mip chain participates in key")
	check(mip == cache.texture(&"runs", rg.duplicate(), true), "exact mip bytes reused")
	check(cache._slots.size() == 1, "only latest entry per slot retained")
	for slot: StringName in Mud.TextureCache.SLOTS:
		cache.texture(slot, same, false)
	var unused := cache.texture(&"unrecognized", same, false)
	check(unused != null and not cache._slots.has(&"unrecognized") and cache._slots.size() == 6, "six fixed slots only")

	# Isolate same-content and different-content concurrent callers.
	var concurrent := Mud.TextureCache.new()
	var threads: Array[Thread] = []
	for i in 4:
		var t := Thread.new()
		check(t.start(concurrent.texture.bind(&"rills_map", image(8, 8, Image.FORMAT_R8, .3), false)) == OK, "worker started")
		threads.append(t)
	var results: Array = []
	for t in threads: results.append(t.wait_to_finish())
	check(results.all(func(tex): return tex == results[0]) and concurrent._slots.size() == 1, "concurrent same content returns single published texture")
	threads.clear()
	for size in [8, 16]:
		var t := Thread.new()
		check(t.start(concurrent.texture.bind(&"rills_map", image(size, 8, Image.FORMAT_R8, .6), false)) == OK, "mismatch worker started")
		threads.append(t)
	results.clear()
	for t in threads: results.append(t.wait_to_finish())
	check(results[0] != results[1] and results[0].get_width() == 8 and results[1].get_width() == 16, "concurrent mismatch returns matching resources")
	check(concurrent._slots.size() == 1 and concurrent._slots[&"rills_map"].texture in results, "bounded latest publication")

	# Actual TidalFlat shape data and dress() path; retain the original material
	# lifetime semantics, not just the direct cache helper.
	var parts := Baked.read("tidal_flat")
	check(parts.has("runnels_0") and parts.has("rills_0") and parts.has("flat_n_0"), "actual baked inputs exist")
	if not parts.has("runnels_0") or not parts.has("rills_0") or not parts.has("flat_n_0"):
		quit(1)
		return
	Shape.lay(parts.runnels_0)
	Shape.lay_rills(parts.rills_0)
	Shape.lay_flat_n(parts.flat_n_0)
	var land1 := MeshInstance3D.new()
	var m1 := Mud.dress(land1)
	Shape.lay(parts.runnels_0)
	Shape.lay_rills(parts.rills_0)
	Shape.lay_flat_n(parts.flat_n_0)
	var land2 := MeshInstance3D.new()
	var m2 := Mud.dress(land2)
	check(m1 != m2 and land1.material_override == m1 and land2.material_override == m2, "fresh material each arrival")
	for slot: StringName in Mud.TextureCache.SLOTS:
		var tex: Variant = m1.get_shader_parameter(slot)
		check(tex is ImageTexture and tex == m2.get_shader_parameter(slot), "actual dress texture identity " + str(slot))
	check(Shape.runs.has_mipmaps() and Shape.rills.has_mipmaps() and Shape.flat_n.has_mipmaps(), "CPU image mip semantics retained")
	m1.set_shader_parameter("tide_rise", .2)
	m2.set_shader_parameter("tide_rise", .05)
	check(is_equal_approx(m1.get_shader_parameter("tide_rise"), .2) and is_equal_approx(m2.get_shader_parameter("tide_rise"), .05), "tide material state independent")
	Mud.stand(0, -10, .5, 1.)
	Mud.settle(m1)
	Mud.stand(1, -11, .5, 1.)
	Mud.settle(m2)
	var stand1: Variant = m1.get_shader_parameter("stands")
	var stand2: Variant = m2.get_shader_parameter("stands")
	check(stand1 is ImageTexture and stand2 is ImageTexture and stand1 != stand2, "dynamic stands never reused")
	check(not Mud._static_textures._slots.has(&"stands") and Mud._static_textures._slots.size() == 6, "dress cache contains only six static images")
	land1.free()
	land2.free()
	print("TIDAL_MUD_TEXTURE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
