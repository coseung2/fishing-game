extends SceneTree
## CI: UI_KIT_TRIAL [1-9]\d* checks, 0 failures
## Every screen is built from the one set of real materials (ui/Kit.gd): the
## sheets and pictures load, no script draws a box of its own, and the hand
## torch switches both its lights.
const Kit := preload("res://ui/Kit.gd")
const Torch := preload("res://assets/Torch.gd")
const ICONS := ["aquarium", "bag", "book", "cloud", "coin", "float", "fog", "line", "line_strong", "lock", "log", "lure", "minnow", "moon",
	"mouse_left", "mouse_right", "overcast", "pause", "rain", "settings", "shrimp", "sound_off", "sound_on", "start", "sun", "torch", "travel", "unlock", "worm"]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("UI_KIT_FAIL ", what)


func _run() -> void:
	for sheet: String in Kit.SHEETS:
		var s: StyleBoxTexture = Kit.skin(sheet)
		_check(s.texture != null, sheet + " has its picture")
		if s.texture == null: continue
		var span: float = s.texture_margin_left + s.texture_margin_right
		_check(span < s.texture.get_width() and s.texture_margin_top + s.texture_margin_bottom < s.texture.get_height(), sheet + " keeps a middle to stretch")
		_check(is_equal_approx(s.expand_margin_left, Kit.SHEETS[sheet].pad), sheet + "'s shadow falls outside its box")
	for id: String in ICONS:
		_check(Kit.icon(id) != null and Kit.icon(id).get_width() >= 128, "a picture for " + id)
	var b := Button.new()
	Kit.dress(b, "leather")
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		_check(b.get_theme_stylebox(state) is StyleBoxTexture, "a button's %s look is leather" % state)
	b.free()
	_no_drawn_boxes("res://")
	var rod = load("res://Angling.gd").new()
	var whole: float = rod.line_limit()
	_check(is_equal_approx(whole, rod.model.break_limit(rod._fight_data())) and whole > 100.0, "the tension bar ends where the line breaks")
	rod.state = {"break_limit": whole - 5.0}
	_check(is_equal_approx(rod.line_limit(), whole - 5.0), "or where the weakest part does")
	rod.free()
	var torch := Torch.new()
	root.add_child(torch)
	await process_frame
	_check(not torch.on and not torch.beam.visible and not torch.spill.visible, "the torch starts off")
	torch.toggle()
	for i in 20: await process_frame
	_check(torch.on and torch.beam.visible and torch.spill.visible and torch.beam.light_energy > 0.0, "F lights it")
	torch.toggle()
	_check(not torch.on and not torch.beam.visible and not torch.spill.visible, "and puts it out")
	torch.free()
	print("UI_KIT_TRIAL %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _no_drawn_boxes(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			_check(not FileAccess.get_file_as_string(folder.path_join(file)).contains("StyleBoxFlat"), folder.path_join(file) + " draws no box of its own")
	for sub in DirAccess.get_directories_at(folder):
		if sub.begins_with(".") or sub in ["tests", "tools"]: continue
		_no_drawn_boxes(folder.path_join(sub))
