extends SceneTree
## CI: (?m)^FIRST_START_TRIAL: [1-9]\d* checks, 0 failures$
## What keeps the first start short. A single material with subsurface
## scattering anywhere makes Godot 4.8 prepare a second, heavier set of
## pipelines for every material there is (59 s against 33 s on an RTX 4070,
## 2026-12-29), and materials prepared for another number of samples than the
## screen's are made again when first drawn.

const FOLDERS := ["res://assets", "res://maps", "res://nature", "res://scripts", "res://ui"]
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FIRST_START_FAIL: ", what)


func scan(folder: String, found: PackedStringArray, seen: Array) -> void:
	var dir := DirAccess.open(folder)
	if dir == null: return
	for name in dir.get_directories(): scan(folder.path_join(name), found, seen)
	for name in dir.get_files():
		if name.get_extension() not in ["gd", "gdshader", "gdshaderinc", "tres", "tscn"]: continue
		seen[0] += 1
		var words := FileAccess.get_file_as_string(folder.path_join(name))
		for line in words.split("\n"):
			var code := line.strip_edges()
			if code.begins_with("#") or code.begins_with("//"): continue
			if (code.contains("subsurf_scatter_enabled") and code.contains("true")) or code.contains("SSS_STRENGTH") or code.contains("SSS_TRANSMITTANCE"):
				found.append(folder.path_join(name) + ": " + code)


func run() -> void:
	var found := PackedStringArray()
	var seen := [0]
	for folder: String in FOLDERS: scan(folder, found, seen)
	check(seen[0] > 300, "the game's own files are read (%d)" % seen[0])
	check(found.is_empty(), "no material scatters light under its surface: " + ", ".join(found))
	var glove: StandardMaterial3D = load("res://assets/AnglerHand.gd")._finish("glove", 1.0)
	check(not glove.subsurf_scatter_enabled and glove.backlight_enabled, "the hands take their glow from behind")
	check(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")) == Viewport.MSAA_4X, "materials are prepared for the 4x samples the game starts with")
	check(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality")) == RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "and for its shadows")
	print("FIRST_START_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
