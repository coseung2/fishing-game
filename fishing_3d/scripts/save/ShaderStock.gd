extends RefCounted
## FSR 2.2 and TAA follow how everything on the screen moves, and for that the
## engine makes a second set of every shader. Left to itself it does so at each
## place as it is first entered, and the picture stands still over and over.
## Here the whole game's are made at once, behind a line that moves, and the
## driver keeps them: it is done once for each graphics card.
const NOTE := "user://prepared_motion.txt"
const WHERE := ["res://maps", "res://assets", "res://ui"]
## The longest the picture may wait before it is drawn again (ms).
const SLICE_MS := 40


static func wanted(graphics) -> bool:
	return graphics != null and (graphics.upscale == "fsr2" or graphics.aa == "taa")


## The card, and what it is spoken to through: each keeps its own.
static func who() -> String:
	var driver := RenderingServer.get_current_rendering_driver_name()
	return RenderingServer.get_video_adapter_name() + ("" if driver == "vulkan" else " " + driver)


static func ready(card := who(), note := NOTE) -> bool:
	return FileAccess.file_exists(note) and FileAccess.get_file_as_string(note) == card


static func note_ready(card := who(), note := NOTE) -> void:
	var file := FileAccess.open(note, FileAccess.WRITE)
	if file != null: file.store_string(card)


static func due(graphics) -> bool:
	return DisplayServer.get_name() != "headless" and wanted(graphics) and not ready()


static func files() -> Array[String]:
	var found: Array[String] = []
	for name: String in ResourceLoader.list_directory("res://"):
		if name.ends_with(".gdshader"): found.append("res://" + name)
	for dir: String in WHERE: _look(dir, found)
	return found


static func _look(dir: String, into: Array[String]) -> void:
	for name: String in ResourceLoader.list_directory(dir):
		if name.ends_with("/"): _look(dir.path_join(name.trim_suffix("/")), into)
		elif name.ends_with(".gdshader"): into.append(dir.path_join(name))


## Makes them all. `told` is given how far it is, 0 to 1. The new choice must
## already be on the viewport: only then does the engine make the second set.
static func prepare(tree: SceneTree, told: Callable) -> void:
	await tree.process_frame
	await tree.process_frame
	var held: Array[Shader] = []
	var paths := files()
	# Reading them sets the making going, on the engine's own threads.
	var since := Time.get_ticks_msec()
	for path: String in paths:
		var one := load(path) as Shader
		if one != null: held.append(one)
		if Time.get_ticks_msec() - since > SLICE_MS:
			await tree.process_frame
			since = Time.get_ticks_msec()
	# Asked for its parameters, each has to be finished.
	for i in held.size():
		RenderingServer.get_shader_parameter_list(held[i].get_rid())
		if Time.get_ticks_msec() - since > SLICE_MS:
			told.call((i + 1.0) / held.size())
			await tree.process_frame
			since = Time.get_ticks_msec()
	told.call(1.0)
	note_ready()
