extends "res://tools/CheckedTree.gd"
## Pinned native HEADLESS, disposable user-data only. Run seed then reopen with
## "-- seed|reopen <absolute throwaway user:// directory>" in separate processes.
const Journal := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Floor := preload("res://assets/AquariumPresentation.gd")
const DIR := "user://qa-aquarium-decor-read-only"
const MAIN := DIR + "/valid-primary-bad-backup.json"
const HEALTHY := DIR + "/healthy.json"
const BAD_PRIMARY := DIR + "/bad-primary.json"
const ABSENT_PRIMARY := DIR + "/absent-primary.json"
const BLOCKED_BACKUP := DIR + "/blocked-backup.json"
const BAD_JSON := "{\"version\":1,\"next_id\":3,\"items\":["
const REASON := "꾸미기 백업을 읽을 수 없어요. 확인된 배치는 볼 수 있지만 지금은 편집할 수 없어요."
const GENERIC := "꾸미기 저장 파일을 읽지 못했어요. 원본은 그대로 두었어요."
const JUST_CONFIRMED := " 확인된 배치만 볼 수 있어요."
## Godot itself may create these in a fresh profile (log files, shader caches).
const ENGINE_DIRS := ["logs", "shader_cache", "vulkan"]
const RECORDS := [
	{"id":1,"kind":"plant","x":1,"z":-1,"turn":0},
	{"id":2,"kind":"wood","x":-3,"z":-1,"turn":1},
]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(good: bool, label: String) -> bool:
	checks += 1
	if not good:
		failures += 1
		printerr("DECOR_BACKUP_NOTICE_FAIL ", label)
	return good


func _put(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var result := f.store_buffer(bytes)
	f.close()
	return result


func _seed() -> bool:
	if not _ok(DirAccess.get_files_at("user://").is_empty() and _own_dirs().is_empty(),
			"seed needs a fresh user-data directory"):
		return false
	if not _ok(DirAccess.make_dir_absolute(DIR) == OK, "create only the isolated case directory"):
		return false
	var write := Journal.new(HEALTHY)
	if not _ok(write.place("plant",Vector2i(1,-1),0) == OK and write.place("wood",Vector2i(-3,-1),1) == OK
			and Journal.new(HEALTHY).snapshot() == RECORDS and FileAccess.file_exists(HEALTHY+".bak"),
			"unmodified normal journal write and backup produce real layout bytes"):
		return false
	var primary := FileAccess.get_file_as_bytes(HEALTHY)
	var backup := FileAccess.get_file_as_bytes(HEALTHY+".bak")
	var malformed := BAD_JSON.to_utf8_buffer()
	return _ok(_put(MAIN,primary) and _put(MAIN+".bak",malformed)
		and _put(BAD_PRIMARY,malformed) and _put(BAD_PRIMARY+".bak",backup)
		and _put(ABSENT_PRIMARY+".bak",malformed) and _put(BLOCKED_BACKUP,primary)
		and DirAccess.make_dir_absolute(BLOCKED_BACKUP+".bak") == OK,
		"only the deliberately bad test member differs from known-good journal bytes")


func _own_dirs() -> PackedStringArray:
	var own := PackedStringArray()
	for name in DirAccess.get_directories_at("user://"):
		if name not in ENGINE_DIRS:
			own.append(name)
	return own


func _snapshot_dir() -> Dictionary:
	var result := {"dir":DirAccess.get_directories_at(DIR), "root":DirAccess.get_files_at("user://"),
		"root_dirs":_own_dirs(), "files":{}}
	for name: String in DirAccess.get_files_at(DIR):
		result.files[name] = FileAccess.get_file_as_bytes(DIR.path_join(name))
	return result


func _notice(decor: Node) -> Control:
	var ui := decor.get("_ui") as Control
	return ui.get_node_or_null("AquariumDecorReadOnlyNotice") as Control


func _key(key: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = down
	root.push_input(ev, true)


func _tap(key: Key) -> void:
	_key(key,true)
	_key(key,false)


func _mouse(pixel: Vector2) -> void:
	for down: bool in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed = down
		ev.position = pixel
		ev.global_position = pixel
		root.push_input(ev,true)


func _lake(path: String) -> Node:
	var stage := load("res://Lake.tscn") as PackedScene
	if stage == null:
		return null
	var lake := stage.instantiate()
	lake.save_path = DIR + "/untouched-catch.json"
	lake.aquarium_save_path = path
	root.add_child(lake)
	await process_frame
	lake.menu("tank")
	await process_frame
	await process_frame
	return lake


func _exercise_read_only() -> void:
	var j := Journal.new(MAIN)
	_ok(j.load_error == ERR_FILE_CORRUPT and j.notice == REASON and j.snapshot() == RECORDS,
		"reason requires accepted actual primary and actually rejected backup")
	_ok(j._check_current() == ERR_FILE_CORRUPT and j.place("stone",Vector2i.ZERO,0) == ERR_FILE_CORRUPT
		and j.move(1,Vector2i.ZERO,2) == ERR_FILE_CORRUPT and j.remove(2) == ERR_FILE_CORRUPT,
		"read-only policy unchanged at all public mutation and independent commit gates")
	var lake := await _lake(MAIN)
	if not _ok(lake != null, "actual stock Lake and tank"):
		return
	var decor: Node3D = lake.aquarium_decor
	var notice := _notice(decor)
	var toggle := decor.get("_toggle") as Button
	var message := decor.get("_message") as Label
	var confirm := decor.get("_place_button") as Button
	var tank: Node3D = lake.tank
	var children := tank.get_children()
	_ok(root.get_camera_3d() == lake.tank_cam and children.size() == 3 and children[1] == decor.get_parent()
		and decor.snapshot() == RECORDS, "actual tank shows confirmed arrangement under the original backdrop")
	for row: Dictionary in RECORDS:
		var prop := decor.get_node_or_null("Ornament_%d" % row.id) as MeshInstance3D
		var x: float = row.x * Journal.GRID
		var z: float = row.z * Journal.GRID
		_ok(prop != null and prop.mesh != null and prop.is_visible_in_tree() and prop.layers == 1<<18
			and prop.position.is_equal_approx(Vector3(x,Floor._sand_y(x,z)-.025,z))
			and is_equal_approx(prop.rotation.y,row.turn*PI*.5), "real saved prop transform/layer %d" % row.id)
	_ok(toggle.is_visible_in_tree() and toggle.text.begins_with("꾸미기") and not toggle.disabled
		and not message.is_visible_in_tree(), "ordinary browse affordance preserved")
	if _ok(notice != null and notice.is_visible_in_tree(), "browse shows the read-only reason without a hover or E"):
		var line := notice.get_child(0) as Label
		var point := notice.get_global_rect().get_center()
		var hit := InputEventMouseButton.new()
		hit.position = point
		_ok(line.text == REASON and line.is_visible_in_tree() and line.get_line_count() >= 2
			and notice.get_global_rect().end.y <= 300 and not notice.get_global_rect().intersects(toggle.get_global_rect()),
			"the real font wraps the entire passive notice under the existing toggle")
		_ok(notice.mouse_filter == Control.MOUSE_FILTER_IGNORE and line.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and not decor.wants_gui(hit), "browse notice does not reserve any world gesture")
		_mouse(point)
		_ok(lake.screen == "tank" and not decor.is_editing(), "pointer over notice doesn't change mode")

	_tap(KEY_E)
	await process_frame
	_ok(decor.is_editing() and message.is_visible_in_tree() and message.text == REASON
		and (notice == null or not notice.is_visible_in_tree()), "explicit E shows the same reason in its original edit label")
	_ok(confirm.disabled, "edit has no active confirmation")
	for button: Button in decor.get("_option_buttons"):
		_ok(button.disabled,"edit control remains disabled: " + button.text)
	var preview := decor.get_node_or_null("PlacementPreview") as MeshInstance3D
	_ok(preview != null and preview.is_visible_in_tree() and preview.material_override == decor.get("_red"),
		"blocked preview is red at the otherwise free origin")

	var confirm_signals := [0]
	confirm.pressed.connect(func() -> void: confirm_signals[0] += 1)
	_mouse(confirm.get_global_rect().get_center())
	await process_frame
	_ok(confirm_signals[0] == 0 and decor.snapshot() == RECORDS, "pointer on disabled real confirmation cannot edit")
	for key: Key in [KEY_ENTER,KEY_RIGHT,KEY_R,KEY_ENTER,KEY_G,KEY_ENTER,KEY_X,KEY_ENTER]:
		_tap(key)
		_ok(decor.snapshot() == RECORDS and message.text == REASON,"keyboard preserves layout and reason: " + str(key))
	# Click an empty actual bed cell while remove-selection is armed. Any
	# ordinary 'choose an ornament' toast must not displace the read-only cause.
	var empty_cell := Vector3(.72,Floor._sand_y(.72,-.72),-.72)
	var pick := (lake.tank_cam as Camera3D).unproject_position(decor.to_global(empty_cell))
	_ok(root.get_visible_rect().has_point(pick), "empty-cell control is in the active camera viewport")
	_mouse(pick)
	_ok(decor.snapshot() == RECORDS and message.text == REASON, "world click cannot mask reason or edit")

	_tap(KEY_ESCAPE)
	await process_frame
	_ok(not decor.is_editing() and lake.screen == "tank" and not message.is_visible_in_tree()
		and notice != null and notice.is_visible_in_tree(), "Esc stops editing, and reason moves back to browse")
	# Verified GUI mouse control as a positive counterexample to mere parse-only
	# input, using the same path as the disabled confirmation click.
	_mouse(toggle.get_global_rect().get_center())
	await process_frame
	_ok(decor.is_editing() and message.text == REASON, "ordinary click still opens the actual decoration panel")
	# The press on the passive notice went through to the tank behind it, so the
	# view is close up: Esc closes the panel, steps back to the row, and leaves.
	_tap(KEY_ESCAPE)
	_ok(lake.aquarium.mode == &"close" and not decor.is_editing(), "first Esc closes the decoration panel only")
	_tap(KEY_ESCAPE)
	_ok(lake.aquarium.mode == &"row" and lake.screen == "tank", "second Esc steps back to the row of tanks")
	_tap(KEY_ESCAPE)
	_ok(lake.screen == "intro" and root.get_camera_3d() == lake.p.eye
		and (notice == null or not notice.is_visible_in_tree()), "third Esc restores ordinary lake camera; no notice leaks")
	lake.menu("tank")
	await process_frame
	_ok(not decor.is_editing() and notice != null and notice.is_visible_in_tree()
		and decor.snapshot() == RECORDS and tank.get_children() == children,
		"tank re-entry reuses read-only evidence without changing ornaments/actors")
	lake.free()
	await process_frame


func _exercise_controls() -> void:
	var recover := Journal.new(BAD_PRIMARY)
	var absent := Journal.new(ABSENT_PRIMARY)
	var unreadable := Journal.new(BLOCKED_BACKUP)
	var healthy := Journal.new(HEALTHY)
	_ok(recover.load_error == ERR_FILE_CORRUPT and recover.snapshot() == [RECORDS[0]]
		and recover.notice == GENERIC+JUST_CONFIRMED, "recovered valid backup is not the valid-primary reason")
	_ok(absent.load_error == ERR_FILE_CORRUPT and absent.snapshot().is_empty() and absent.notice == GENERIC,
		"missing primary and bad backup are not the valid-primary reason")
	_ok(unreadable.load_error == ERR_FILE_CANT_READ and unreadable.snapshot() == RECORDS
		and unreadable.notice == GENERIC+JUST_CONFIRMED, "backup directory/read failure keeps the generic message")
	_ok(healthy.load_error == OK and healthy.notice.is_empty() and healthy.snapshot() == RECORDS,
		"healthy original pair never displays a corruption reason")
	var lake := await _lake(BLOCKED_BACKUP)
	if not _ok(lake != null, "actual tank generic-error control"):
		return
	var decor: Node3D = lake.aquarium_decor
	var notice := _notice(decor)
	_ok(notice == null or not notice.is_visible_in_tree(), "generic error does not get the backup-specific browse notice")
	_tap(KEY_E)
	var message := decor.get("_message") as Label
	_ok(message.is_visible_in_tree() and message.text == GENERIC+JUST_CONFIRMED
		and decor.get("_place_button").disabled, "generic error keeps the original read-only edit label")
	lake.free()
	await process_frame

	lake = await _lake(HEALTHY)
	if not _ok(lake != null, "actual tank healthy control"):
		return
	decor = lake.aquarium_decor
	notice = _notice(decor)
	_ok(notice == null or not notice.is_visible_in_tree(), "healthy browse never displays the targeted notice")
	_tap(KEY_E)
	message = decor.get("_message") as Label
	_ok(message.is_visible_in_tree() and message.text != REASON and not decor.get("_place_button").disabled,
		"healthy edit still offers normal confirmation")
	lake.free()
	await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var version := Engine.get_version_info()
	var data_home := OS.get_environment("XDG_DATA_HOME")
	if not _ok(args.size() == 2 and args[0] in ["seed","reopen"] and args[1].begins_with("/") \
		and data_home.get_file().begins_with("aquarium-read-only-qa-") and data_home == data_home.simplify_path() \
		and args[1] == data_home.path_join("godot/app_userdata/Evening Angler") and OS.get_user_data_dir() == args[1] \
		and DisplayServer.get_name() == "headless" and version.hash == "6b1d9928daae3867beddb1110a99468b4b09cf34",
		"explicit exact isolated Godot profile and pinned headless editor"):
		quit(2)
		return
	if args[0] == "seed" and not _seed():
		quit(3)
		return
	var bytes := _snapshot_dir()
	if not _ok(bytes.files.size() == 8 and bytes.root.is_empty()
		and bytes.root_dirs == PackedStringArray([DIR.get_file()])
		and bytes.dir == PackedStringArray([BLOCKED_BACKUP.get_file()+".bak"])
		and bytes.files[MAIN.get_file() + ".bak"] == BAD_JSON.to_utf8_buffer(),
		"only the expected deliberately isolated files and directory exist"):
		quit(4)
		return
	await _exercise_read_only()
	await _exercise_controls()
	_ok(_snapshot_dir() == bytes and DirAccess.get_files_at(BLOCKED_BACKUP+".bak").is_empty()
		and DirAccess.get_directories_at(BLOCKED_BACKUP+".bak").is_empty(),
		"all original fixture bytes, storage listings and refusal cases unchanged")
	print("AQUARIUM_DECOR_BACKUP_NOTICE ", args[0], " pid=", OS.get_process_id(), " checks=", checks, " failures=", failures,
		" primary=", FileAccess.get_sha256(MAIN), " backup=", FileAccess.get_sha256(MAIN+".bak"))
	quit(0 if failures == 0 else 1)
