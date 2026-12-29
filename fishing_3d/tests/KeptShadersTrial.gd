extends "res://tools/CheckedTree.gd"
## CI: (?m)^KEPT_SHADERS_TRIAL checks=[1-9]\d*, failures=0$
## A shader in use when a place is left is still there after the place is gone;
## one never used is not loaded for it.
const Kept := preload("res://maps/KeptShaders.gd")
const USED := "res://maps/photoreal/TidalMud.gdshader"
const UNUSED := "res://maps/photoreal/TidalSky.gdshader"
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ", what)


func _initialize() -> void:
	var kept := Kept.new()
	kept.hold()
	check(kept._paths.size() > 100, "the shaders are not found: %d" % kept._paths.size())
	check(kept._paths.has(USED) and kept._paths.has(UNUSED), "the two of this trial are not listed")
	for path: String in ["res://CrownLit.gdshader", "res://Water.gdshader", "res://ui/Backdrop.gdshader"]:
		check(kept._paths.has(path), "not listed: " + path)
	check(not ResourceLoader.has_cached(USED) and not ResourceLoader.has_cached(UNUSED), "loaded before anything used them")
	var material := ShaderMaterial.new()
	material.shader = load(USED)
	material = null
	check(not ResourceLoader.has_cached(USED), "stays by itself: nothing needs keeping")
	material = ShaderMaterial.new()
	material.shader = load(USED)
	var id := material.shader.get_instance_id()
	var before := kept.count()
	kept.hold()
	material = null
	check(kept.count() == before + 1, "held %d more, not one" % (kept.count() - before))
	check(ResourceLoader.has_cached(USED) and load(USED).get_instance_id() == id, "went with its place")
	check(not ResourceLoader.has_cached(UNUSED), "loaded one that nothing used")
	kept = null
	check(not ResourceLoader.has_cached(USED), "outlives the game that kept it")
	print("KEPT_SHADERS_TRIAL checks=%d, failures=%d" % [checks, failures])
	quit(1 if failures else 0)
