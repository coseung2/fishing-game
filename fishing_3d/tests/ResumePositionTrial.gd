extends SceneTree
## CI: (?m)^RESUME_POSITION_CI: 3 cases, [1-9]\d* checks, 0 failures$
## With no arguments the gate starts three isolated child Godot processes.
## Each child uses a new empty resume4427-* profile (XDG on Linux,
## APPDATA/LOCALAPPDATA on Windows).
## This uses actual Boot.tscn (including its normal headless startup branch),
## not a replacement scene, and will not touch the player's profile.
const SAVE := "user://reservoir_demo_v1.json"
const Position := preload("res://scripts/save/FishingPosition.gd")
const Maps := preload("res://maps/MapCatalog.gd")
var checks := 0
var failures := 0
var worlds: Array[String] = []
const CI_CASES := ["bad", "unknown", "airborne"]
const MANUAL_CASES := ["blank", "valid", "unsupported", "airborne", "cypress", "tidal", "unknown", "bad", "partial"]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("RESUME_FAIL ",detail)

func _tap(key: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode=key
		e.physical_keycode=key
		e.pressed=down
		root.push_input(e,true)

## Boot reads user:// in its own startup path. Changing XDG_DATA_HOME in
## this already-running SceneTree would not isolate it: start a new process
## for each case, with a directory created by the test itself.
func _run_ci() -> void:
	var keys := ["HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
		"APPDATA", "LOCALAPPDATA"]
	var previous := {}
	for key in keys:
		previous[key] = OS.get_environment(key) if OS.has_environment(key) else null
	var completed := 0
	var total := 0
	for kind: String in CI_CASES:
		var room := DirAccess.create_temp("resume4427-" + kind + "-")
		if room == null:
			check(false, "create isolated room " + kind)
			break
		# A live DirAccess owns this temporary directory until the child exits.
		var path := room.get_current_dir()
		if not room.get_files().is_empty() or not room.get_directories().is_empty():
			check(false, "new room is not blank " + kind)
			break
		for key in keys: OS.set_environment(key, path)
		var output := []
		var result := OS.execute(OS.get_executable_path(), [
			"--headless", "--audio-driver", "Dummy", "--path",
			ProjectSettings.globalize_path("res://"), "--script",
			"res://tests/ResumePositionTrial.gd", "--", kind], output, true)
		for key in keys:
			if previous[key] == null: OS.unset_environment(key)
			else: OS.set_environment(key, previous[key])
		var log := "\n".join(output).replace("\r", "") # Windows ends its lines with both.
		print(log)
		var proof := RegEx.create_from_string("(?m)^RESUME_POSITION_TRIAL " + kind + ": ([1-9]\\d*) checks, 0 failures$")
		var matches := proof.search_all(log)
		var passed := result == 0 and not log.contains("ERROR:") and matches.size() == 1
		check(passed, "isolated real Boot " + kind + " exit " + str(result))
		if passed:
			completed += 1
			total += int(matches[0].get_string(1))
		# Release the temporary directory only after the child has closed.
		room = null
	print("RESUME_POSITION_CI: ", completed, " cases, ", total, " checks, ", failures, " failures")
	quit(0 if completed == CI_CASES.size() and failures == 0 else 1)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_run_ci()
		return
	if args.size() != 1 or args[0] not in MANUAL_CASES:
		printerr("Unknown resume test case")
		quit(2)
		return
	var home := OS.get_environment("XDG_DATA_HOME")
	if not home.get_file().begins_with("resume4427-") or not OS.get_user_data_dir().begins_with(home+"/"):
		printerr("Refusing a non-isolated profile")
		quit(2)
		return
	var path := Position.path_for(SAVE)
	if FileAccess.file_exists(path) or FileAccess.file_exists(SAVE):
		printerr("Refusing existing save")
		quit(2)
		return
	var kind := args[0]
	var expected := Maps.DEFAULT
	var at := Vector3(14.2,.62,-6.2)
	var heading := -.43
	var tilt := -.27
	var legacy := '[{"id":1,"cm":44.1,"grams":671,"place":"tank"}]'
	if kind!="blank":
		var journal := FileAccess.open(SAVE,FileAccess.WRITE)
		journal.store_string(legacy)
		journal.close()
	match kind:
		"valid":
			expected = "mist_valley"
			check(Position.store(SAVE,expected,at,heading,tilt),"write valid fixture")
		"unsupported":
			expected = "mist_valley"
			check(Position.store(SAVE,expected,Vector3(999,99,999),heading,tilt),"write unsupported fixture")
		"airborne":
			expected = "mist_valley"
			check(Position.store(SAVE,expected,Vector3(at.x,99,at.z),heading,tilt),"write unsupported in-bounds fixture")
		"cypress":
			expected = "cypress_bayou"
			check(Position.store(SAVE,expected,Vector3(999,99,999),heading,tilt),"write Cypress fixture")
		"tidal":
			expected = "tidal_flat"
			check(Position.store(SAVE,expected,Vector3(999,99,999),heading,tilt),"write Tidal fixture")
		"unknown":
			check(Position.store(SAVE,"retired_map",at,heading,tilt),"write retired fixture")
		"bad":
			var out := FileAccess.open(path,FileAccess.WRITE)
			out.store_string('{"place":"mist_valley","x":')
			out.close()
		"partial":
			var out := FileAccess.open(path+".tmp",FileAccess.WRITE)
			out.store_string('{"place":"mist_valley","x":')
			out.close()
	var before := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	node_added.connect(func(node: Node):
		if node.has_method("make") and node.has_method("build") and node.get("place_id") is String:
			worlds.append(node.place_id))
	var boot = load("res://Boot.tscn").instantiate()
	for id in Maps.ids():
		check(boot.arrival_id({"place":id})==id and boot.arrival_picture(id)=="res://ui/art/arrival_%s.webp"%id,"cover exists "+id)
	check(boot.arrival_id({"place":"retired"})==Maps.DEFAULT,"unknown cover default")
	root.add_child(boot)
	for i in 240:
		if current_scene!=null and current_scene.get("screen")=="intro": break
		await process_frame
	var game = current_scene
	check(game!=null and game.screen=="intro","real title reached")
	if game==null: quit(1);return
	for i in 4: await physics_frame
	check(game.map_id==expected and game.w.place_id==expected and worlds==[expected],"exactly one attached world "+str(worlds))
	check(game.w._made and game._resume_at.is_empty(),"completed build and restore")
	check(game.f.baits==game.f.Baits.at_place(expected),"same bait selection as ordinary travel")
	check(boot._arrival_id==expected,"cover choice matches world")
	# Headless Boot does not show a cover on its real startup path. Exercise
	# the actual cover builder separately, not a Forward+ visual assertion.
	boot._show_cover()
	check(boot._cover.get_child(0).texture.resource_path==boot.arrival_picture(expected),"actual cover texture")
	check(boot._cover.get_child(2).text==Maps.find(expected).title,"actual Korean cover title")
	boot._layer.queue_free()
	boot.set_process(false)
	await process_frame
	if kind=="valid":
		check(game.p.position.distance_to(at)<.01 and absf(game.p.rotation.y-heading)<.01 and absf(game.p.eye.rotation.x-tilt)<.01,"supported position + direction restored "+str(game.p.position))
	else:
		var arrival: Vector3 = game.w.spawn().position
		check(Vector2(game.p.position.x,game.p.position.z).distance_to(Vector2(arrival.x,arrival.z))<.03 and absf(game.p.position.y-arrival.y)<.1,"arrival position fallback "+str(game.p.position)+" expected "+str(arrival))
	if kind=="cypress": check(is_instance_valid(game.yoyo),"yoyo attached on initial arrival")
	if kind=="tidal": check(is_instance_valid(game.worms),"worms attached on initial arrival")
	if kind!="blank":
		check(FileAccess.get_file_as_string(SAVE)==legacy,"legacy catch journal unchanged")
	check((FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "")==before,"title-only position file unchanged")
	if kind in ["valid","blank"]:
		_tap(KEY_ENTER)
		check(game.screen=="play","actual Enter")
		for i in 4: await physics_frame
		game.queue_free()
		await process_frame
		var saved := Position.read(SAVE)
		check(saved.get("place","")==expected,"exit after play saves correct place")
		if kind=="valid": check(saved.position.distance_to(at)<.3,"exit saves real spot")
	else:
		game.queue_free()
		await process_frame
		check((FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "")==before,"no overwrite on title-only exit")
	boot.queue_free()
	await process_frame
	print("RESUME_POSITION_TRIAL ",kind,": ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
