extends "res://tools/CheckedTree.gd"
## Actual guarded input path: never use the player's data directory.
## Headless local-only trial: set SANBIT_AQUARIUM_PROFILE to a fresh isolated
## aq-right-profile-* data root matching the OS data directory. Not selected by CI.
const Catch := preload("res://scripts/save/CatchJournal.gd")
const Extended := preload("res://scripts/save/ExtendedCollectionStore.gd")
const Decor := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const SAVE := "user://reservoir_demo_v1.json"
var _marks: Array[Dictionary] = []
var _measuring := false

func _initialize() -> void:
	_run.call_deferred()

func right_diag_mark(label: String) -> void:
	if _measuring:
		_marks.append({"stage": label, "us": Time.get_ticks_usec()})

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _fail(reason: String) -> void:
	printerr("AQ_RIGHT_FAIL ", reason)
	quit(1)

func _guard() -> bool:
	var p := OS.get_environment("SANBIT_AQUARIUM_PROFILE").replace("\\","/").simplify_path()
	var dir := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if p.is_empty() or not p.is_absolute_path() or not p.get_file().begins_with("aq-right-profile-") or not dir.begins_with(p+"/"):
		return false
	if not DirAccess.get_files_at("user://").is_empty():
		return false
	for folder: String in DirAccess.get_directories_at("user://"):
		if folder != "logs":
			return false
	return true

func _residents(game: Node) -> bool:
	var aq: Node = game.aquarium
	var room: Node = aq.room
	for i: int in room._shells.keys():
		var holder: Node = game.tank if i == aq.current_index() else room.shell(i).get_node("Fish")
		var base := 3 if i == aq.current_index() else 0
		var entries: Array = aq.shown().tanks[i].fish
		if holder.get_child_count() != base + entries.size():
			return false
		for j in entries.size():
			var fish: Node3D = room.fish_node(entries[j].key)
			if not is_instance_valid(fish) or fish != holder.get_child(base+j) or fish.get_meta(&"lane")!=j or fish.get_meta(&"tank")!=i:
				return false
	return true

func _run() -> void:
	if not _guard():
		_fail("Fresh isolated aq-right-profile-* required before game load.")
		return
	if DisplayServer.get_name() != "headless":
		_fail("This CPU regression trial requires headless.")
		return
	var journal := Catch.new(SAVE, Extended.LEGACY_CAP)
	for i in 23:
		if journal.append({"id": i%9, "cm":20.0+i, "grams":100+i, "place":"tank", "appearance_seed":500+i}) != OK:
			_fail("Synthetic seed failed.")
			return
	var saves := {SAVE:FileAccess.get_sha256(SAVE)}
	for id: int in [Tanks.FIRST_ID,Tanks.FIRST_ID+1,Tanks.FIRST_ID+2]:
		var path := Tanks.decor_path_for(Decor.DEFAULT_PATH,id)
		if Decor.new(path).place("plant", Vector2i(id-2,0), 0) != OK:
			_fail("Synthetic decor seed failed.")
			return
		saves[path]=FileAccess.get_sha256(path)
	var boot: Node = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(boot)
	while current_scene == null:
		await process_frame
	var game := current_scene
	await process_frame
	_key(KEY_ENTER)
	if game.screen!="play":
		_fail("Enter did not reach play.")
		return
	_key(KEY_T)
	var aq: Node = game.aquarium
	var room: Node = aq.room
	if game.screen!="tank" or aq.current_index()!=0 or aq.shown().tanks.size()!=3 or room._shells.size()!=2 or room._fish.size()!=20 or not _residents(game):
		_fail("Initial T state mismatch.")
		return
	for i in 8: await process_frame
	var previous: Dictionary = room._fish.duplicate()
	_measuring=true
	right_diag_mark("first_RIGHT_begin")
	_key(KEY_RIGHT)
	right_diag_mark("first_RIGHT_end")
	_measuring=false
	if aq.current_index()!=1 or room._shells.size()!=3 or room._fish.size()!=23 or not _residents(game) or game.aquarium_decor.ornaments().size()!=1 or root.get_camera_3d()!=game.tank_cam:
		_fail("First Right state mismatch.")
		return
	for key: String in previous:
		if room.fish_node(key)!=previous[key]:
			_fail("Retained fish replaced.")
			return
	room.settle()
	if not is_equal_approx(room._scroll,1.0) or not _residents(game):
		_fail("Glide settle mismatch.")
		return
	var timings := []
	for code: Key in [KEY_RIGHT,KEY_LEFT,KEY_LEFT,KEY_RIGHT,KEY_RIGHT,KEY_LEFT]:
		var wanted: int = aq.current_index()+(1 if code==KEY_RIGHT else -1)
		var started := Time.get_ticks_usec()
		_key(code)
		timings.append(Time.get_ticks_usec()-started)
		if aq.current_index()!=wanted or not _residents(game) or game.aquarium_decor.ornaments().size()!=1:
			_fail("Repeated navigation mismatch.")
			return
		room.settle()
		if not _residents(game):
			_fail("Settled navigation mismatch.")
			return
	_key(KEY_ESCAPE)
	if game.screen!="play" or root.get_camera_3d()!=game.p.eye:
		_fail("Esc failed.")
		return
	for path: String in saves:
		if FileAccess.get_sha256(path)!=saves[path]:
			_fail("Synthetic save changed.")
			return
	print("AQ_RIGHT_RESULT ",JSON.stringify({"marks":_marks,"repeat_us":timings,"saves":saves,"headless":true,"draw":null,"present":null}))
	print("AQ_RIGHT_PASS")
	quit()
