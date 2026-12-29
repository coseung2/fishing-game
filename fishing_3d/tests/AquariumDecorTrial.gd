extends "res://tools/CheckedTree.gd"
## CI: (?m)^AQUARIUM_DECOR_TRIAL local: 106 checks, 0 failures$
## Run with pinned Godot --headless --audio-driver Dummy --path fishing_3d
## --script res://tests/AquariumDecorTrial.gd. Optional '-- write' then '-- check'
## in two processes using the SAME throwaway user-data home only.

const Decor := preload("res://scripts/aquarium/AquariumDecor.gd")
const Journal := preload("res://scripts/aquarium/AquariumDecorJournal.gd")
const Catch := preload("res://scripts/save/CatchJournal.gd")
const Meshes := preload("res://assets/AquariumDecorMeshes.gd")
const Presentation := preload("res://assets/AquariumPresentation.gd")

const ROWS := [{"id":0,"cm":26.4,"grams":190,"place":"tank"},
	{"id":3,"cm":33.0,"grams":315,"place":"tank"}]
const EXPECTED := [{"id":1,"kind":"plant","x":1,"z":0,"turn":1},
	{"id":3,"kind":"wood","x":-3,"z":1,"turn":1}]

var _tests := 0
var _failed := 0


class RemovedByFailedRename extends "res://scripts/aquarium/AquariumDecorJournal.gd":
	var fail_file := ""
	func _promote(source: String, dest: String) -> Error:
		if dest == fail_file:
			fail_file = ""
			DirAccess.remove_absolute(dest)
			return ERR_FILE_CANT_WRITE
		return super._promote(source,dest)


func _initialize() -> void:
	_run.call_deferred()


func _ok(ok: bool, why: String) -> void:
	_tests += 1
	if not ok:
		_failed += 1
		push_error(why)


func _put(path: String, contents: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	_ok(file != null, "Test file was not created")
	if file != null:
		_ok(file.store_string(contents), "Test file was not written")
		file.close()


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _fixture(name: String, args: PackedStringArray) -> String:
	return "user://qa-aquarium-decor-restart" if not args.is_empty() else "user://qa-aquarium-decor-%s-%s" % [
		name, Crypto.new().generate_random_bytes(10).hex_encode()]


func _remove_fixture(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for file: String in dir.get_files():
		_ok(dir.remove(file)==OK, "Could not remove the isolated test file")
	_ok(DirAccess.remove_absolute(folder)==OK, "Could not remove the isolated test directory")


func _save_trials(folder: String) -> void:
	var path := folder.path_join("strict-decor.json")
	var pending := path+".tmp"
	var one := Journal.new(path)
	_ok(one.load_error==OK and one.snapshot().is_empty(),"Absent separate decor journal was not empty")
	_ok(one.place("unknown",Vector2i.ZERO,0)==ERR_INVALID_DATA, "Unknown shapes are accepted")
	_ok(one.place("wood",Vector2i(5,3),0)==ERR_INVALID_DATA and not FileAccess.file_exists(path),
		"Out-of-bounds two-tile footprint wrote storage")
	_ok(one.place("plant",Vector2i.ZERO,0)==OK,"Verified first standalone placement failed")
	_ok(one.place("stone",Vector2i.ZERO,0)==ERR_INVALID_DATA,"Overlapping placement was not refused")
	_ok(one.place("wood",Vector2i(4,2),0)==OK,"Verified two-cell prop did not persist")
	_ok(one.item_at(Vector2i(5,2)).id==2,"Rotating selection cannot find second occupied cell")
	_ok(one.move(1,Vector2i(4,2),1)==ERR_INVALID_DATA,"Occupied move was not refused")
	var before := _read(path)
	_put(pending,"untouched foreign staging")
	_ok(one.move(1,Vector2i(-4,-1),1)==ERR_BUSY and _read(path)==before and _read(pending)=="untouched foreign staging",
		"Unknown pending file was silently overwritten")
	_ok(DirAccess.remove_absolute(pending)==OK,"Can't clean up isolated pending file")
	_ok(one.move(1,Vector2i(-4,-1),1)==OK,"Verified relocation failed")
	var stale := Journal.new(path)
	_ok(one.remove(2)==OK and one.snapshot().size()==1 and not one.snapshot()[0].has("deleted"),
		"Removal did not compact committed rows")
	var newer := _read(path)
	_ok(stale.place("stone",Vector2i(-1,1),3)==ERR_BUSY and stale.snapshot().size()==2 and _read(path)==newer,
		"A stale snapshot was allowed to overwrite the newer placement")
	_ok(one.place("stone",Vector2i(0,0),3)==OK and one.snapshot()[1].id==3,
		"Removal reused an existing or historical item identity")
	_ok(Journal.new(path).snapshot()==one.snapshot(),"Verified changed layout did not reload identically")
	before = _read(path)
	_ok(one.move(1,Vector2i(-4,-1),1)==OK and _read(path)==before and not FileAccess.file_exists(pending),
		"Identical move churned stored bytes")
	var cut := RemovedByFailedRename.new(path)
	cut.fail_file = path
	_ok(cut.remove(1)==ERR_FILE_CANT_WRITE and _read(path)==before and cut.snapshot()==one.snapshot(),
		"Simulated failed replacement did not restore previous canonical state")
	_ok(cut.remove(1)==OK and Journal.new(path).snapshot()[0].id==3,"After rollback, an explicit retry did not work")
	var bad := folder.path_join("damaged-decor.json")
	var a := {"id":1,"kind":"stone","x":-1,"z":0,"turn":0}
	var dupe_id := {"id":1,"kind":"plant","x":1,"z":0,"turn":0}
	var dupe_area := {"id":2,"kind":"wood","x":0,"z":0,"turn":2}
	var out_of_bounds := {"id":2,"kind":"wood","x":5,"z":0,"turn":0}
	var fraction := {"id":2,"kind":"stone","x":1.5,"z":0,"turn":0}
	var oversized := "x".repeat(Journal.MAX_BYTES+1)
	var bad_cases := ["{not valid json", "[]", oversized,
		JSON.stringify({"version":2,"next_id":3,"items":[a]}),
		JSON.stringify({"version":1,"next_id":3,"items":[a,dupe_id]}),
		JSON.stringify({"version":1,"next_id":3,"items":[a,dupe_area]}),
		JSON.stringify({"version":1,"next_id":3,"items":[out_of_bounds]}),
		JSON.stringify({"version":1,"next_id":3,"items":[fraction]})]
	for broken: String in bad_cases:
		_put(bad,broken)
		var damaged := Journal.new(bad)
		_ok(damaged.load_error!=OK and not damaged.notice.is_empty() and damaged.snapshot().is_empty(),
			"Malformed/oversized/invalid/duplicate source did not enter read-only mode")
		_ok(damaged.place("plant",Vector2i.ZERO,0)!=OK and _read(bad)==broken
			and not FileAccess.file_exists(bad+".bak") and not FileAccess.file_exists(bad+".tmp"),
			"Invalid existing storage was rewritten")
	var fill := Journal.new(folder.path_join("full-decor.json"))
	for i: int in range(Journal.MAX_ITEMS):
		_ok(fill.place("stone",Vector2i(i+Journal.MIN_CELL.x,0),0)==OK,"Unexpected early decor cap")
	_ok(fill.place("plant",Vector2i(0,1),0)==ERR_INVALID_DATA and fill.snapshot().size()==Journal.MAX_ITEMS,
		"Decor cap changed the persistent snapshot")


func _geometry_trials() -> void:
	for kind: String in Journal.KINDS:
		var m := Meshes.build(kind)
		var box := m.get_aabb()
		var tri: int = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3
		_ok(m.get_surface_count()==1 and tri<=500 and tri>=40,"Ornament one-surface/triangle budget not met")
		_ok(box.position.x >= -.18 and box.end.x <= (.54 if kind=="wood" else .18)
			and box.position.z >= -.18 and box.end.z <= .18, "Ornament mesh crossed its modeled footprint")
		var highest := -99.0
		for x: int in range(Journal.MIN_CELL.x,Journal.MAX_CELL.x+1):
			for z: int in range(Journal.MIN_CELL.y,Journal.MAX_CELL.y+1):
				highest = maxf(highest,Presentation._sand_y(x*Journal.GRID,z*Journal.GRID)-.025+box.end.y)
		print("Aquarium mesh ",kind,": ",tri," triangles; top at most ",highest," tank-local m")
		_ok(highest < -1.125,"Decoration enters reserved swimmer clearance")


func _key(controller: Node, key: int, system_modifier: bool = false) -> bool:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.ctrl_pressed = system_modifier
	return controller.route_input(event)


func _install(game: Node, path: String) -> Node:
	var backdrop: Node = game.tank.get_child(1)
	var controller := backdrop.get_node_or_null("AquariumDecor")
	if controller==null:
		controller = Decor.new()
		backdrop.add_child(controller)
		controller.configure(game.tank_cam,path,Callable(Presentation,&"_sand_y"),game.ui)
	return controller


func _open_lake(catch_path: String, decor_path: String) -> Node:
	var game: Node = load("res://Lake.tscn").instantiate()
	game.save_path = catch_path
	# The adapter is owned separately. Support an unchanged #24 scene and the
	# integrated scene while keeping *every* test path isolated.
	for row: Dictionary in game.get_property_list():
		if row.name == &"aquarium_save_path":
			game.set("aquarium_save_path",decor_path)
	root.add_child(game)
	await process_frame
	return game


func _residents(game: Node) -> Array:
	return game.tank.get_children().slice(3)


func _enter_game_mode(game: Node, controller: Node, next: String) -> void:
	game.menu(next)
	controller.set_active(next=="tank")
	await process_frame


func _exercise(folder: String, phase: String) -> void:
	var catch_path := folder.path_join("fixture-catch.json")
	var decor_path := folder.path_join("fixture-decor.json")
	if phase != "check":
		_ok(not FileAccess.file_exists(catch_path) and not FileAccess.file_exists(decor_path),"Fixture user-data is not fresh")
		var seed := Catch.new(catch_path,5)
		for row: Dictionary in ROWS:
			_ok(seed.append(row)==OK,"Could not seed isolated real catch journal")
	var real_catches := _read(catch_path)
	var game := await _open_lake(catch_path,decor_path)
	var controller := _install(game,decor_path)
	var tank: Node = game.tank
	var base_tank := tank.get_children()
	_ok(tank.get_child_count()==5 and _residents(game).size()==2 and tank.get_child(0)==game.tank_cam
		and tank.get_child(1) is MeshInstance3D and tank.get_child(2) is OmniLight3D,
		"Existing tank hierarchy/resident range changed")
	_ok(not controller.is_editing() and not _key(controller,KEY_E),
		"Decor claimed outside play inputs")
	_ok(not game.p.eye.get_cull_mask_value(Presentation.AQUARIUM_LAYER),"Game view shows decorations")
	await _enter_game_mode(game,controller,"tank")
	_ok(not controller.is_editing() and not _key(controller,KEY_ENTER),"Browsing consumed an unarmed place")
	if phase == "check":
		_ok(controller.snapshot()==EXPECTED and Journal.new(decor_path).snapshot()==EXPECTED,
			"A separate engine process did not reopen the exact placed prop positions/IDs/turns")
		for row: Dictionary in EXPECTED:
			var model: MeshInstance3D = controller.get_node_or_null("Ornament_%d" % row.id)
			_ok(model != null and model.layers==1<<18 and model.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				and is_equal_approx(model.position.x,row.x*Journal.GRID) and is_equal_approx(model.position.z,row.z*Journal.GRID),
				"Reload did not instantiate exact owned ornament geometry")
	else:
		_ok(_key(controller,KEY_E) and controller.is_editing(),"Explicit E did not enter decorate mode")
		_ok(not _key(controller,KEY_R,true) and not _key(controller,KEY_1,true) and not _key(controller,KEY_E,true)
			and controller.is_editing(),"Decor claimed a system/browser shortcut")
		_key(controller,KEY_ENTER) # plant at 0,0
		_ok(controller.snapshot().size()==1,"Keyboard preview did not commit the plant")
		_key(controller,KEY_G)
		_key(controller,KEY_ENTER) # select plant
		_key(controller,KEY_RIGHT)
		_key(controller,KEY_R)
		_key(controller,KEY_ENTER)
		_ok(controller.snapshot()==[EXPECTED[0]],"Move/rotate did not update the same displayed identity")
		_key(controller,KEY_2)
		_key(controller,KEY_LEFT)
		_key(controller,KEY_ENTER)
		_ok(controller.snapshot().size()==2,"Stone did not commit")
		_key(controller,KEY_X)
		_key(controller,KEY_ENTER) # arm removal, no deletion yet
		_ok(controller.snapshot().size()==2 and _key(controller,KEY_ESCAPE) and not controller.is_editing(),
			"Escape did not cancel unconfirmed remove and remain in aquarium")
		_key(controller,KEY_E)
		_key(controller,KEY_X)
		_key(controller,KEY_ENTER)
		_key(controller,KEY_ENTER)
		_ok(controller.snapshot()==[EXPECTED[0]],"Confirmed removal or compaction failed")
		_key(controller,KEY_3)
		for i in range(3):
			_key(controller,KEY_LEFT)
		_key(controller,KEY_DOWN)
		_key(controller,KEY_R)
		var before := _read(decor_path)
		_ok(DirAccess.make_dir_absolute(decor_path+".tmp")==OK,"Failed to stage the write error fixture")
		_key(controller,KEY_ENTER)
		_ok(controller.snapshot()==[EXPECTED[0]] and _read(decor_path)==before
			and controller.status_text().contains("저장"),"I/O failure mutated the visible or persisted decor")
		_ok(DirAccess.remove_absolute(decor_path+".tmp")==OK,"Couldn't clean up the isolated fault")
		_key(controller,KEY_ENTER)
		_ok(controller.snapshot()==EXPECTED and _read(decor_path)!=before,"Explicit retry did not save the wood")
		var before_tap := _read(decor_path)
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = Vector2(639,620)
		touch.pressed = true
		_ok(controller.route_input(touch) and controller.owns_pointer(touch),"World touch was not reserved in edit")
		touch.position = Vector2(32,220) # Release over GUI still belongs to the original gesture.
		touch.pressed = false
		_ok(controller.owns_pointer(touch) and not controller.wants_gui(touch) and controller.route_input(touch)
			and not controller.owns_pointer(touch) and _read(decor_path)==before_tap,"Touch/GUI pairing wrote or leaked")
		await _enter_game_mode(game,controller,"play")
		_ok(not controller.is_editing() and not _key(controller,KEY_ENTER) and not controller.owns_pointer(touch),
			"Outside playing view was not restored on decor close")
		await _enter_game_mode(game,controller,"tank")
		_ok(not controller.is_editing() and controller.snapshot()==EXPECTED,"Leaving/reentering lost durable props or resumed edit")
	_ok(tank.get_children()==base_tank and _read(catch_path)==real_catches,
		"Decor changed a direct tank sibling or the catch journal")
	game.free()
	await process_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and (args.size()!=1 or args[0] not in ["write","check"]):
		push_error("Use only write then check in separate isolated engine processes")
		quit(2)
		return
	var phase := args[0] if not args.is_empty() else "local"
	var folder := _fixture(phase,args)
	if phase!="check":
		if DirAccess.make_dir_absolute(folder)!=OK:
			push_error("Could not create fresh isolated aquarium test directory")
			quit(2)
			return
	else:
		_ok(DirAccess.dir_exists_absolute(folder),"Separate process had no previous fixture home")
	if phase=="local":
		_save_trials(folder)
		_geometry_trials()
	await _exercise(folder,phase)
	if phase!="write":
		_remove_fixture(folder)
	print("AQUARIUM_DECOR_TRIAL ",phase,": ",_tests," checks, ",_failed," failures")
	quit(0 if _failed==0 else 1)
