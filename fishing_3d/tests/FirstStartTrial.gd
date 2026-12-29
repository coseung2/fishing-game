extends "res://tools/CheckedTree.gd"
## CI: (?m)^FIRST_START_TRIAL: [1-9]\d* checks, 0 failures$
## What keeps the first start short. A single material with subsurface
## scattering anywhere makes Godot 4.8 prepare a second, heavier set of
## pipelines for every material there is (59 s against 33 s on an RTX 4070,
## 2026-12-29), and materials prepared for another number of samples than the
## screen's are made again when first drawn.

## Everything but what never ships.
const SKIP := ["res://tests", "res://tools", "res://.godot"]
const SIGNS := ["subsurf_scatter_enabled", "sss_strength", "sss_transmittance"]
var checks := 0
var failures := 0


## Exercise the real cover and its release without starting a whole game or
## requiring a display. No graphics preparation or save is emulated here.
class PreparedCover extends "res://Boot.gd":
	func _ready() -> void:
		_show_cover()


func prepared_cover() -> void:
	var cover := PreparedCover.new()
	root.add_child(cover)
	var layer := cover._layer
	cover._shown = .86
	cover._goal = .95
	cover._show_share()
	check(cover._share.text == "86%", "unfinished progress remains an estimate")
	cover._reveal_prepared()
	check(cover._share.text == "100%" and is_equal_approx(cover._line.get_child(1).anchor_right, 1.0),
		"the finished label and bar agree without an extra frame")
	check(not layer.is_queued_for_deletion() and is_equal_approx(cover._cover.modulate.a, 1.0),
		"completion starts the fade; it does not remove the cover early")
	await create_timer(cover.FADE + .2).timeout
	check(not is_instance_valid(layer) and not cover.is_processing(), "the normal fade releases the cover")
	cover.queue_free()
	await process_frame


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FIRST_START_FAIL: ", what)


func scan(folder: String, found: PackedStringArray, seen: Dictionary) -> void:
	var dir := DirAccess.open(folder)
	if dir == null: return
	for name in dir.get_directories():
		if folder.path_join(name) not in SKIP: scan(folder.path_join(name), found, seen)
	for name in dir.get_files():
		var kind := name.get_extension().to_lower()
		if kind not in ["gd", "gdshader", "gdshaderinc", "tres", "tscn", "res"]: continue
		seen[folder.path_join(name)] = true
		if kind == "res":
			var kept := load(folder.path_join(name))
			if kept is BaseMaterial3D and kept.subsurf_scatter_enabled: found.append(folder.path_join(name))
			if kept is Mesh:
				for s in kept.get_surface_count():
					var m: Material = kept.surface_get_material(s)
					if m is BaseMaterial3D and m.subsurf_scatter_enabled: found.append(folder.path_join(name))
			continue
		var words := FileAccess.get_file_as_string(folder.path_join(name))
		for line in words.split("\n"):
			var code := line.strip_edges()
			if code.begins_with("#") or code.begins_with("//"): continue
			if SIGNS.any(func(sign: String) -> bool: return code.containsn(sign)):
				found.append(folder.path_join(name) + ": " + code)


func run() -> void:
	var found := PackedStringArray()
	var seen := {}
	scan("res://", found, seen)
	check(seen.size() > 500, "the game's own files are read (%d)" % seen.size())
	for path: String in ["res://Lake.gd", "res://Skin.gdshader", "res://assets/AnglerHand.gd", "res://maps/photoreal/BaitSkin.gdshader"]:
		check(seen.has(path), "and among them " + path)
	check(found.is_empty(), "no material scatters light under its surface: " + ", ".join(found))
	var glove: StandardMaterial3D = load("res://assets/AnglerHand.gd")._finish("glove", 1.0)
	check(not glove.subsurf_scatter_enabled and not glove.backlight_enabled, "the hands are plainly lit")
	check(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")) == Viewport.MSAA_4X, "materials are prepared for the 4x samples the game starts with")
	check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")) == RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "and for its shadows")
	# The loading screen says so until a start has finished on this card.
	var boot := load("res://Boot.gd")
	var kept := DirAccess.create_temp("first-start")
	var note: String = kept.get_current_dir().path_join("prepared_for.txt")
	check(boot.first_time("card A", note), "nothing noted is a first start")
	boot.note_prepared("card A", note)
	check(not boot.first_time("card A", note), "the same card is a later one")
	check(boot.first_time("card B", note), "another card is a first start again")
	await prepared_cover()
	print("FIRST_START_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
