extends "res://tools/CheckedTree.gd"
## CI: UI_KIT_TRIAL [1-9]\d* checks, 0 failures
## Every screen is built from the one look (ui/Kit.gd): the panes and pictures
## load, no other script makes a box of its own, and the hand torch switches
## both its lights.
const Kit := preload("res://ui/Kit.gd")
const Torch := preload("res://assets/Torch.gd")
const ICONS := ["aquarium", "bag", "book", "cloud", "coin", "float", "fog", "line", "line_strong", "log", "lure", "minnow", "moon",
	"mouse_left", "mouse_right", "overcast", "pause", "rain", "reel", "settings", "shrimp", "sound_off", "sound_on", "start", "sun", "torch", "travel", "worm"]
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
		var s: StyleBoxFlat = Kit.skin(sheet)
		_check(s.bg_color.a > 0.0 and s.bg_color.a < 1.0, sheet + " lets the game show through")
		_check(s.content_margin_left == Kit.SHEETS[sheet].room.x and s.content_margin_top == Kit.SHEETS[sheet].room.y, sheet + " keeps its room")
		_check(Kit.skin(sheet, Color(1.25, 1.25, 1.25)).bg_color.a >= s.bg_color.a, sheet + " lifts under the pointer")
	for id: String in ICONS:
		_check(Kit.icon(id) != null and Kit.icon(id).get_width() >= 128, "a picture for " + id)
	var b := Button.new()
	Kit.dress(b, "leather")
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		_check(b.get_theme_stylebox(state) is StyleBoxFlat, "a button has a %s look" % state)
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
		if file.ends_with(".gd") and folder.path_join(file) != "res://ui/Kit.gd":
			_check(not FileAccess.get_file_as_string(folder.path_join(file)).contains("StyleBoxFlat"), folder.path_join(file) + " draws no box of its own")
	for sub in DirAccess.get_directories_at(folder):
		if sub.begins_with(".") or sub in ["tests", "tools"]: continue
		_no_drawn_boxes(folder.path_join(sub))
