extends "res://tools/CheckedTree.gd"
## CI: (?m)^AQUARIUM_TANKS_TRIAL: 76 checks, 0 failures$
## The row of tanks: which fish lives where, what is written, and moving
## through them with keys, wheel, drag and buttons. Real Lake, throwaway saves.
const Tanks := preload("res://scripts/aquarium/AquariumTanks.gd")
const Catch := preload("res://scripts/save/CatchJournal.gd")
const CATALOG := [{"species_id": "carp", "name": "잉어"}, {"species_id": "crucian", "name": "붕어"}]

var checks := 0
var failures := 0
var lake
var aquarium


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TANKS_FAIL: ", what)


func _rows(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"id": i % 2, "cm": 20.0 + i, "grams": 100 + i, "appearance_seed": 7 + i, "place": "tank"})
	return out


func _shown(store: Tanks, rows: Array) -> Dictionary:
	return store.layout(Tanks.order(Tanks.keyed(rows, [], CATALOG), rows.slice(-10)))


func _counts(shown: Dictionary) -> Array:
	return shown.tanks.map(func(tank: Dictionary) -> int: return tank.fish.size())


func _store() -> void:
	var folder := "user://aquarium-tanks-trial"
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder + "/journal.json" + Tanks.SUFFIX
	for file in [path, path + ".bak"]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	var rows := _rows(23)
	var store := Tanks.new(path)
	var shown := _shown(store, rows)
	check(_counts(shown) == [10, 10, 3] and shown.waiting == 0, "an old save's 23 fish fill three tanks: %s" % [_counts(shown)])
	check(shown.tanks[0].fish.back().rec == rows.back() and shown.tanks[0].fish.size() == 10, "the newest ten stay in the first tank")
	check(shown.tanks[2].fish[0].rec == rows[0], "the oldest fish, never shown before, is in the last")
	check(not FileAccess.file_exists(path), "looking writes nothing")
	check(Tanks.decor_path_for("user://aquarium_decor_v1.json", 1) == "user://aquarium_decor_v1.json"
		and Tanks.decor_path_for("user://aquarium_decor_v1.json", 3) == "user://aquarium_decor_v1.tank3.json", "tank 1 keeps the player's decor file")
	check(_counts(_shown(store, [])) == [1 - 1], "no fish is one empty tank")
	check(_counts(_shown(store, _rows(65))) == [10, 10, 10, 10, 10, 10] and _shown(store, _rows(65)).waiting == 5, "six tanks at most; the rest wait")
	var twins := [{"id": 0, "cm": 20.0, "place": "tank"}, {"id": 0, "cm": 20.0, "place": "tank"}, {"id": 0, "cm": 20.0, "place": "bag"}]
	var named := Tanks.keyed(twins, [], CATALOG)
	check(named.size() == 2 and named[0].key != named[1].key, "two alike fish are still two; a bagged one is none")
	var swapped := [CATALOG[1], CATALOG[0]]
	check(Tanks.keyed([{"id": 1, "cm": 20.0, "place": "tank"}], [], swapped)[0].key == Tanks.keyed([{"id": 0, "cm": 20.0, "place": "tank"}], [], CATALOG)[0].key,
		"a fish is known by its species, not its row")

	var moved: String = shown.tanks[0].fish[4].key
	check(store.move(shown, moved, shown.tanks[1].id) == ERR_UNAVAILABLE, "a full tank takes no more")
	check(store.move(shown, moved, 99) == ERR_DOES_NOT_EXIST and store.move(shown, "none", 1) == ERR_UNAVAILABLE, "no such tank or fish")
	check(store.move(shown, moved, shown.tanks[2].id) == OK and store.curated(), "one fish moves to the third tank")
	store = Tanks.new(path)
	shown = _shown(store, rows)
	check(_counts(shown) == [9, 10, 4] and shown.tanks[2].fish.any(func(e): return e.key == moved), "and is still there after a restart")
	rows = _rows(24)
	shown = _shown(store, rows)
	check(_counts(shown) == [10, 10, 4] and shown.tanks[0].fish.back().rec == rows.back(), "a new fish takes the first tank with room")
	check(store.keep(shown) == OK and _counts(_shown(Tanks.new(path), rows)) == [10, 10, 4], "and is remembered there")

	check(store.rename(shown, 1, "  연못\n친구들 하나둘셋넷다섯 ") == OK, "rename")
	shown = _shown(Tanks.new(path), rows)
	check(shown.tanks[0].name == Tanks.clean_name("연못친구들 하나둘셋넷다섯") and shown.tanks[0].name.length() <= Tanks.MAX_NAME
		and Tanks.label_of(shown, 0) == shown.tanks[0].name and Tanks.label_of(shown, 1) == "2번 수조", "names are short, clean and kept")
	for i in 3:
		check(store.add_tank(shown) == OK, "a new tank")
		shown = _shown(store, rows)
	check(shown.tanks.size() == 6 and store.add_tank(shown) == ERR_UNAVAILABLE, "six is the most")
	check(not store.can_remove(shown, 1) and not store.can_remove(shown, shown.tanks[2].id)
		and store.remove(shown, shown.tanks[2].id) == ERR_UNAVAILABLE, "neither the first tank nor one with fish can be cleared away")
	var gone: int = shown.tanks[4].id
	check(store.remove(shown, gone) == OK, "an empty one can")
	shown = _shown(store, rows)
	check(shown.tanks.size() == 5 and Tanks.index_of(shown, gone) < 0 and _counts(shown) == [10, 10, 4, 0, 0], "and every fish is where it was")
	check(store.add_tank(shown) == OK and _shown(store, rows).tanks.back().id > gone, "a cleared tank's number is not used again")

	var good := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	var broken := Tanks.new(path)
	shown = _shown(broken, rows)
	check(broken.load_error != OK and not broken.notice.is_empty(), "a broken file is told")
	check(shown.tanks.size() >= 3 and _counts(shown).reduce(func(a, b): return a + b) == 24, "every fish is still shown")
	check(broken.rename(shown, 1, "새 이름") != OK and FileAccess.get_file_as_string(path) == "{broken", "and the file is left as it was")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good)
	file.close()
	var here := Tanks.new(path)
	shown = _shown(here, rows)
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(good + " ")
	file.close()
	check(here.rename(shown, 1, "겹침") != OK, "a file changed by another launch is not written over")
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## A place on the tank with no fish under it.
func _water() -> Vector2:
	var tank: Rect2 = aquarium.tank_screen_rect(0)
	for y in range(3, 9):
		for x in range(2, 9):
			var at := tank.position + tank.size * Vector2(x, y) / 10.0
			if aquarium.fish_at(at).is_empty() and not aquarium._over_buttons(at): return at
	return tank.get_center()


class Log:
	func recent() -> Array:
		return [{"species": "chum_salmon", "cm": 1.0}, {"species": "crucian_carp", "cm": 20.0, "place": "sanbit_reservoir", "time": "dawn", "weather": "rain"}]


func _facts() -> void:
	const Facts := preload("res://scripts/aquarium/AquariumFishFacts.gd")
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	var id := 0
	while catalog[id].species_id != "crucian_carp": id += 1
	var fish := {"id": id, "cm": 20.0, "grams": 0, "appearance_seed": 5}
	var known: Dictionary = Facts.of(fish, catalog, [fish, {"id": id, "cm": 9.0}, {"id": id + 1, "cm": 9.0}], "dawn", Log.new())
	check(known.name == catalog[id].name and known.length == "20.0 cm" and known.weight.ends_with("g") and not known.build.is_empty(), "name, length, weight and build")
	check(known.mood == "활발해요" and known.friends == "같은 종 1마리와 함께", "its hour and its company")
	check(known.met == "산빛 저수지  새벽  비", "where it was met: " + known.met)
	known = Facts.of(fish, catalog, [fish], "day", null)
	check(known.mood == "편안해요" and known.friends == "혼자 지내요" and known.met.is_empty(), "alone, by day, with no log")
	const Scale := preload("res://ui/SizeScale.gd")
	check(Scale.share(id, 1.0) == 0.0 and Scale.share(id, 999.0) == 1.0, "the size scale has ends")
	check(known.baits.contains("지렁이") and known.likes == "새벽, 저녁, 흐림, 비", "what it likes: %s / %s" % [known.baits, known.likes])


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)


func _button(which: MouseButton, down: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and which == MOUSE_BUTTON_LEFT else 0
	root.push_input(e, true)


## Clicks the button under `box` whose words begin with `words`.
func _press(box: Node, words: String) -> void:
	for button: Button in box.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text.begins_with(words):
			var at := button.get_global_rect().get_center()
			_button(MOUSE_BUTTON_LEFT, true, at)
			await process_frame
			_button(MOUSE_BUTTON_LEFT, false, at)
			await process_frame
			return
	check(false, "a button that says " + words)


func _drag(from: Vector2, to: Vector2) -> void:
	_button(MOUSE_BUTTON_LEFT, true, from)
	for i in 6:
		var e := InputEventMouseMotion.new()
		e.position = from.lerp(to, (i + 1) / 6.0)
		e.global_position = e.position
		e.relative = (to - from) / 6.0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e, true)
	_button(MOUSE_BUTTON_LEFT, false, to)
	aquarium.settle()


func _screen() -> void:
	root.size = Vector2i(1280, 720)
	var stamp := Crypto.new().generate_random_bytes(8).hex_encode()
	var path := "user://aquarium-tanks-%s.json" % stamp
	var seeds := Catch.new(path, preload("res://scripts/save/ExtendedCollectionStore.gd").LEGACY_CAP)
	for i in 23:
		check_quiet(seeds.append({"id": i % 9, "cm": 20.0 + i, "grams": 100 + i, "place": "tank", "appearance_seed": 500 + i}) == OK)
	var journal := FileAccess.get_sha256(path)
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = path
	lake.aquarium_save_path = "user://aquarium-tanks-decor-%s.json" % stamp
	root.add_child(lake)
	await process_frame
	aquarium = lake.aquarium
	lake.menu("tank")
	await process_frame
	check(aquarium.shown().tanks.size() == 3 and aquarium.current_index() == 0 and aquarium.mode == &"row", "opens on the first of three tanks")
	check(lake.tank.get_child_count() == 13, "ten fish swim in the tank on screen")
	# First visit: actual residents, meshes and sun. Re-entry must not retain
	# deleted nodes or miss newly added nested lights while the room was closed.
	var rendered := true
	var edit_kit: Dictionary = lake.aquarium_decor.ornament_resources()
	for kind in ["stone", "plant", "wood"]:
		rendered = rendered and is_same(aquarium.room._kit.ornament[kind], edit_kit.ornament[kind]) \
			and is_same(aquarium.room._kit.ornament_look[kind], edit_kit.ornament_look[kind])
	check(rendered, "all three editor and neighbour meshes and materials are shared")
	var fish_node: Node = lake.tank.get_child(3)
	lake.menu("intro")
	var parent := Node3D.new()
	lake.w.add_child(parent)
	var added := DirectionalLight3D.new()
	parent.add_child(added)
	var outside := DirectionalLight3D.new()
	lake.add_child(outside)
	var mask := preload("res://assets/AquariumPresentation.gd").MASK
	lake.w.sun.light_cull_mask |= mask
	lake.menu("tank")
	check(not (lake.w.sun.light_cull_mask & mask) and not (added.light_cull_mask & mask),
		"unchanged world re-applies masks, including a new nested light")
	check((outside.light_cull_mask & mask) != 0 and is_same(fish_node, lake.tank.get_child(3)),
		"other lights and the resident node are untouched")
	added.reparent(lake)
	added.light_cull_mask |= mask
	aquarium._shut_out_daylight(lake.w)
	check((added.light_cull_mask & mask) != 0, "light moved out of the place is no longer changed")
	var replacement := Node3D.new()
	var new_sun := DirectionalLight3D.new()
	replacement.add_child(new_sun)
	lake.add_child(replacement)
	aquarium._shut_out_daylight(replacement)
	check(not (new_sun.light_cull_mask & mask), "replacement place has its own light index")
	replacement.free()
	added.free()
	parent.free()
	outside.free()
	aquarium._shut_out_daylight(lake.w)
	check(is_same(fish_node, lake.tank.get_child(3)) and not (lake.w.sun.light_cull_mask & mask),
		"freed and replaced places leave no stale light references")
	_key(KEY_RIGHT)
	aquarium.settle()
	check(aquarium.current_index() == 1, "right arrow")
	_key(KEY_D)
	aquarium.settle()
	check(aquarium.current_index() == 2 and lake.tank.get_child_count() == 6, "D; the last tank holds three")
	_key(KEY_RIGHT)
	aquarium.settle()
	check(aquarium.current_index() == 2, "the row ends there")
	_key(KEY_LEFT)
	_key(KEY_A)
	aquarium.settle()
	check(aquarium.current_index() == 0, "left arrow and A go back")
	var middle := Vector2(640, 330)
	_drag(middle + Vector2(150, 0), middle - Vector2(150, 0))
	check(aquarium.current_index() == 1, "a drag to the left brings the next tank")
	_drag(middle, middle - Vector2(40, 0))
	check(aquarium.current_index() == 1 and aquarium.mode == &"row", "a short drag springs back and is no tap")
	_drag(middle - Vector2(150, 0), middle + Vector2(150, 0))
	check(aquarium.current_index() == 0, "and to the right the one before")
	_button(MOUSE_BUTTON_WHEEL_DOWN, true, middle)
	aquarium.settle()
	check(aquarium.current_index() == 1, "the wheel turns the row")
	aquarium._previous.pressed.emit()
	aquarium.settle()
	check(aquarium.current_index() == 0, "so does the arrow button")

	# Nothing on the screen lies on something else.
	await process_frame
	await process_frame
	var boxes: Array = [aquarium._header, aquarium._leave, aquarium._plate]
	boxes.append_array(aquarium._tools.get_children())
	var clear := true
	for size in [Vector2i(1280, 720), Vector2i(720, 1280)]:
		root.size = size
		for i in 3: await process_frame
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
		var seen := boxes.filter(func(c: Control) -> bool: return c.is_visible_in_tree())
		for i in seen.size():
			clear = clear and view.encloses(seen[i].get_global_rect())
			for j in i: clear = clear and not seen[i].get_global_rect().grow(-1.0).intersects(seen[j].get_global_rect())
	check(clear, "labels and buttons stay apart and on screen, wide and tall")
	root.size = Vector2i(1280, 720)
	await process_frame

	var picked: String = aquarium.shown().tanks[0].fish[3].key
	var swimmer: Vector2 = lake.tank_cam.unproject_position(aquarium.room.fish_node(picked).global_position)
	picked = aquarium.fish_at(swimmer)
	_button(MOUSE_BUTTON_LEFT, true, swimmer)
	_button(MOUSE_BUTTON_LEFT, false, swimmer)
	aquarium.settle()
	check(aquarium.mode == &"fish" and aquarium._picked == picked and aquarium._card.visible and aquarium._tray.get_child_count() == 10,
		"a tap on a fish opens its card and the row of its tank")
	for i in 12: aquarium.room._animate(0.1)
	var lit: Node3D = aquarium.room.fish_node(picked)
	check(lit.position.z > 0.7 and lit.get_meta(&"light", 0.0) == 1.0, "The chosen fish comes forward into the light")
	check(aquarium._keys().all(func(key: String) -> bool: return key == picked or aquarium.room.fish_node(key).get_meta(&"light", 0.0) == -1.0),
		"The others fall back into the shade")
	_key(KEY_RIGHT)
	check(aquarium._picked != picked and aquarium._card.visible, "the arrows step through the fish")
	await process_frame
	await process_frame
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	check(screen.encloses(aquarium._card.get_global_rect()) and not aquarium._card.get_global_rect().intersects(aquarium._tray.get_child(9).get_global_rect()), "the card fits above the row")
	picked = aquarium._picked
	aquarium._card.move_to.emit(aquarium.shown().tanks[2].id)
	check(aquarium.shown().tanks[2].fish.any(func(e): return e.key == picked) and aquarium.mode == &"fish"
		and aquarium._picked != picked and aquarium._undo.visible, "the card moves it and shows the next one")
	aquarium.undo_move()
	check(aquarium.shown().tanks[0].fish.any(func(e): return e.key == picked) and not aquarium._undo.visible, "and it can be put back")
	_key(KEY_ESCAPE)
	aquarium.settle()
	check(aquarium.mode == &"row" and lake.screen == "tank" and not aquarium._card.visible, "Esc puts the card away")
	var water := _water()
	_button(MOUSE_BUTTON_LEFT, true, water)
	_button(MOUSE_BUTTON_LEFT, false, water)
	aquarium.settle()
	check(aquarium.mode == &"close", "a tap on the tank looks closer")
	aquarium._pick(aquarium.shown().tanks[0].fish[0].key)
	_key(KEY_ESCAPE)
	check(aquarium.mode == &"close" and not aquarium._card.visible, "there Esc puts a card away first")
	_key(KEY_ESCAPE)
	aquarium.settle()
	check(aquarium.mode == &"row" and lake.screen == "tank", "Esc comes back to the row")
	_key(KEY_E)
	aquarium.settle()
	check(aquarium.mode == &"edit" and lake.aquarium_decor.is_editing(), "E decorates")
	_key(KEY_ESCAPE)
	aquarium.settle()
	check(aquarium.mode == &"row" and not lake.aquarium_decor.is_editing(), "and Esc ends that")

	var fish: Dictionary = aquarium.shown().tanks[0].fish[0]
	aquarium.move_fish(fish.key, aquarium.shown().tanks[2].id)
	aquarium.settle()
	check(aquarium.shown().tanks[0].fish.size() == 9 and aquarium.shown().tanks[2].fish.size() == 4
		and lake.tank.get_child_count() == 12, "a moved fish leaves this tank for the third")
	aquarium.open_rename()
	check(aquarium.mode == &"name", "the name panel")
	_key(KEY_ESCAPE)
	check(aquarium.mode == &"row" and lake.screen == "tank", "Esc closes only the panel")
	# The panel's and the card's own buttons, really pressed: each takes itself
	# off the screen while its press is still being told.
	aquarium.open_rename()
	await process_frame
	await process_frame
	await _press(aquarium._panel, "취소")
	check(aquarium.mode == &"row" and aquarium._panel == null, "its own button closes the panel")
	aquarium.open_fish()
	await process_frame
	await process_frame
	var moving: String = aquarium._picked
	await _press(aquarium._card, "3번 수조")
	check(aquarium.shown().tanks[2].fish.any(func(e): return e.key == moving) and aquarium._picked != moving, "the card's own button moves the fish")
	aquarium.undo_move()
	_key(KEY_ESCAPE)
	aquarium.settle()
	aquarium.rename_tank("물풀 방")
	check(aquarium._name_line.text == "물풀 방", "the plate shows the new name")
	aquarium.add_tank()
	aquarium.settle()
	check(aquarium.current_index() == 3 and lake.tank.get_child_count() == 3 and aquarium._remove_button.visible, "a new tank is empty and can be cleared away")
	aquarium.remove_tank()
	aquarium.settle()
	check(aquarium.shown().tanks.size() == 3, "cleared away")
	check(FileAccess.get_sha256(path) == journal and lake.records.size() == 23, "the catch journal is untouched by all of it")
	_key(KEY_ESCAPE)
	check(lake.screen != "tank" and root.get_camera_3d() == lake.p.eye and not aquarium._ui.visible, "Esc on the row leaves the aquarium")
	lake.free()
	for i in 12: await process_frame
	for name in DirAccess.get_files_at("user://"):
		if name.contains(stamp): DirAccess.remove_absolute("user://" + name)


func check_quiet(ok: bool) -> void:
	if not ok:
		failures += 1
		printerr("TANKS_FAIL: seed")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_store()
	_facts()
	await _screen()
	print("AQUARIUM_TANKS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
