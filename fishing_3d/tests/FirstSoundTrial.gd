extends "res://tools/CheckedTree.gd"
## CI: (?m)^FIRST_SOUND_TRIAL: [1-9]\d* checks, 0 failures$
## A new player hears the game from the start; nobody else's choice changes.

const LAKE := preload("res://Lake.tscn")
const Preferences := preload("res://scripts/save/Preferences.gd")
var checks := 0
var failures := 0
var folder := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FIRST_SOUND_FAIL: ", what)


func clear() -> void:
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))


## Starts the game on this folder once: [heard, what the settings say after].
func visit(greets := true) -> Array:
	var lake: Node = LAKE.instantiate()
	lake.save_path = folder.path_join("save.json")
	lake.greets_aloud = greets
	root.add_child(lake)
	await process_frame
	var heard: bool = lake.audible and lake.audio.playing
	lake.set_audio(false)
	await create_timer(0.3).timeout
	lake.queue_free()
	await process_frame
	await process_frame
	return [heard, Preferences.new(Preferences.path_for(folder.path_join("save.json"))).sound]


func put(name: String, text: String) -> void:
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func run() -> void:
	folder = "user://first-sound-%d" % Time.get_ticks_usec()
	check(DirAccess.make_dir_recursive_absolute(folder) == OK, "a folder of its own")
	check(await visit() == [true, true], "the first visit is heard, and that is kept")
	# The save is there now, as after a first fish.
	put("save.json.note", "x")
	check(await visit() == [true, true], "the second visit is heard too")
	var prefs := Preferences.new(Preferences.path_for(folder.path_join("save.json")))
	prefs.sound = false
	check(prefs.store(), "the player turns it off")
	check(await visit() == [false, false], "and it stays off")
	clear()
	put("settings.cfg", "[graphics]\n\npreset=\"high\"\n")
	check(await visit() == [false, false], "settings that say nothing of sound stay muted")
	clear()
	put("save.catch-log-v1.json", "{}")
	check(not Preferences.first_visit(folder.path_join("save.json")), "an earlier player is not a new one")
	for left: String in ["aquarium_decor_v1.json", "sanbit_shop_v1-a.json"]:
		clear()
		put(left, "{}")
		check(not Preferences.first_visit(folder.path_join("save.json")), "nor is one who left " + left)
	clear()
	check(await visit(false) == [false, false], "trials and tools stay muted")
	clear()
	check(DirAccess.remove_absolute(folder) == OK, "the folder is gone again")
	print("FIRST_SOUND_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
