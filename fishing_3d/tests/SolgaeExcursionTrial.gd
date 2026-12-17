extends SceneTree
## CI: (?m)^SOLGAE_ROUTE_TRIAL: real walks, two legitimate casts, distinct ecology, live land and no-write release$
## Separate QA only. Uses actual Lake dispatch/Walker, physics ticks and Landing.
## Run with XDG_DATA_HOME set before launch to a fresh $HOME/solgae-excursion-data.
const STOCK := preload("res://Lake.tscn")
const LOCAL := preload("res://habitats/solgae/SolgaeExcursion.tscn")
const REACH := preload("res://habitats/solgae/SolgaeReach.gd")
const SEED := 309 # Existing nine-species DirectFightTrial's ordinary trout seed.
const LOCAL_WORM := [1,1,2,5,5]
const LOCAL_SHRIMP := [1,1,2,2,5,5]
const LOCAL_MINNOW := [1,2,2,5]
const SENTINEL := "fresh, isolated comparator, not a player's save\n"
var game: Node
var buttons := 0
var joins := 0
var fault := ""
var casts := 0

func _initialize() -> void:
	_run.call_deferred()

func _need(ok: bool, why: String) -> bool:
	if not ok and fault.is_empty():
		fault=why
		if is_instance_valid(game):
			printerr("SOLGAE_FAIL: ",why,"; observed screen=",game.screen," phase=",game.f.phase,
				" walk=",game.p.position," timer=",game.f.timer," index=",game.f.index,
				" depth=",game.f.cast_depth_m," casts=",casts," joins=",joins)
		else:
			printerr("SOLGAE_FAIL: ",why,"; observed casts=",casts," joins=",joins)
	return fault.is_empty()

func _key(code: Key, down: bool, physical: bool = false) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	if physical:
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		_need(Input.is_physical_key_pressed(code)==down,"physical key was not accepted")
	else:
		root.push_input(e,true)

func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)

func _left(down: bool) -> void:
	var e := InputEventMouseButton.new()
	buttons=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=buttons
	e.pressed=down
	e.position=Vector2(root.size)*0.5
	e.global_position=e.position
	root.push_input(e,true)

func _frames(count: int) -> void:
	for _i in count: await physics_frame

func _line() -> bool:
	var beam: MeshInstance3D = game.gear.line
	var fish: Node3D = game.landing.specimen
	var mesh := beam.mesh as CylinderMesh
	if not _need(is_instance_valid(fish) and is_instance_valid(mesh) and fish.visible and beam.visible,
		"fight has no genuine specimen/line"):
		return false
	var half := beam.global_basis.y*mesh.height*0.5
	var tip: Vector3 = game.gear.tip.global_position
	var lip := fish.to_global(Vector3(0.47,0.0,0.0))
	var at := fish.global_position
	joins += 1
	return _need((beam.global_position+half).distance_to(tip)<0.0001
		and (beam.global_position-half).distance_to(lip)<0.0001
		and absf(game.f.span_m-tip.distance_to(lip))<0.0001
		and game.w.height(at.x,at.z)<at.y-0.10,"line, lip, and actual fight floor clearance")

func _until(screen_need: String, phase_need: String, limit: int, observe_lines: bool = false) -> bool:
	for _i in limit:
		await physics_frame
		if game.screen == screen_need and game.f.phase == phase_need:
			return _need(true,"")
		if observe_lines and game.screen == "play" and game.f.phase == "fight" and not _line():
			return false
	return _need(false,"timeout "+screen_need+"/"+phase_need+" observed "+game.screen+"/"+game.f.phase)

func _load(scene: PackedScene, profile: String) -> void:
	game=scene.instantiate()
	game.save_path=profile.path_join("comparison-scratch.json")
	game.aquarium_save_path=profile.path_join("comparison-decor.json")
	# Set only the scratch destination; configure_shop_profile() opts the
	# stock comparator into protected tackle instead of ordinary free bait.
	game._shop_profile_dir=profile
	root.add_child(game)

func _cast() -> bool:
	seed(SEED)
	_left(true)
	await _frames(18)
	if not _need(game.f.phase=="charge" and is_equal_approx(game.f.timer,0.30),"not the genuine 18-tick charge"):
		return false
	_left(false)
	if not _need(game.f.phase=="flight" and game.f.cast_depth_m>0.12,"cast did not genuinely launch into water"):
		return false
	casts += 1
	return await _until("play","wait",45)

func _stock(prof: String) -> bool:
	_load(STOCK,prof)
	if not _need(game.screen=="intro" and game.journal!=null,"missing old read-only comparator"):
		return false
	_tap(KEY_ENTER)
	_tap(KEY_R)
	await _frames(39)
	var before: Vector3=game.p.position
	_key(KEY_W,true,true)
	await _frames(238)
	_key(KEY_W,false,true)
	await _frames(18)
	if not _need(game.p.is_on_floor() and absf(before.z-36.0)<0.01 and absf(game.p.position.z-23.7033)<0.06,
		"old stock walk differs from pinned DirectFightTrial"):
		return false
	if not (await _cast()):
		return false
	if not _need(game.f.index==4 and absf(game.f.timer+3.329294)<0.001,
		"old normal nine-species draw or timer changed"):
		return false
	_tap(KEY_Q)
	await _frames(2)
	return _need(game.f.phase=="idle" and game.records.is_empty(),"old stock cancel or no-write comparator failed")

func _dry_negatives() -> bool:
	_tap(KEY_ENTER)
	await _frames(40)
	if not _need(game.screen=="play" and game.p.is_on_floor() and game._game_records_allowed()==false
		and game.journal==null and game._shop_wallet==null and not game._points_requested,
		"native outing admission or no-user-profile boundary"):
		return false
	seed(SEED)
	var untouched := randi()
	seed(SEED)
	_left(true)
	await _frames(18)
	_left(false)
	return _need(game.f.phase=="idle" and not game.f.held and randi()==untouched and game.p.position.z>33.0,
		"dry trail can unexpectedly start a cast or consume RNG")

func _walk_to_landing() -> bool:
	var reached:=false
	var previous: Vector3=game.p.position
	var physically_safe:=true
	_key(KEY_W,true,true)
	for _i in 340:
		await physics_frame
		var now: Vector3=game.p.position
		if absf(now.y-previous.y)>0.085 or not game.p.is_on_floor(): physically_safe=false
		previous=now
		if now.z<17.94:
			reached=true
			break
	_key(KEY_W,false,true)
	await _frames(18)
	return _need(reached and physically_safe and game.p.is_on_floor()
		and REACH.STANCE.has_point(Vector2(game.p.position.x,game.p.position.z))
		and absf(game.p.position.x)<0.025,"no actual continuous W walk to the authored marked casting pad")

func _cove(prof: String) -> bool:
	_load(LOCAL,prof)
	if not _need(game.w.has_method("target_ok") and game.w.HABITAT_ID==&"solgae_bend"
		and game._can_open_shop()==false and game._shop_profile_dir=="" and game.save_path=="",
		"expected actual native secondary habitat and disabled shop"):
		return false
	if not _need(game.f.catalogue_ok() and game.f._species_pool("worm")==LOCAL_WORM
		and game.f._species_pool("shrimp")==LOCAL_SHRIMP and game.f._species_pool("minnow")==LOCAL_MINNOW,
		"missing real rigs or local weighted bait subset"):
		return false
	if not (await _dry_negatives()) or not (await _walk_to_landing()):
		return false
	# Independent expectation: consume just the standard wait RNG, then
	# draw from the documented map pool. No call or field selects the fish.
	seed(SEED)
	var delay: float=randf_range(2.6,5.5)
	var expected: int=LOCAL_WORM.pick_random()
	if not (await _cast()):
		return false
	if not _need(game.f.index==expected and game.f.index in [1,2,5] and game.f.index!=4
		and absf(game.f.timer+delay)<0.001 and is_equal_approx(game.f.cast_depth_m,4.06),
		"real mapping did not dispatch a normal new-pool species versus stock ID4"):
		return false
	if not (await _until("play","bite",305)):
		return false
	await _frames(6)
	_left(true)
	await _frames(3)
	if not _need(game.f.phase=="fight" and game.f.held and game.f.tech.winding and is_instance_valid(game.landing.specimen),
		"ordinary trusted-style LMB did not hook and wind the new-pool fish"):
		return false
	if not (await _until("lift","idle",2400,true)):
		return false
	_left(false)
	if not _need(game.f.state.result=="caught" and game.pending.get("id")==expected
		and game.pending.get("cm",0)>0.0 and game.pending.get("grams",0)>0 and joins>=50,
		"expected actual unforced catch lifted from the same outing"):
		return false
	if not (await _until("result","idle",190)):
		return false
	if not _need(game.card.visible and game.records.is_empty() and game.journal==null
		and game.pending.get("id")==expected,"actual stock Landing result not a no-save card for that fish"):
		return false
	_tap(KEY_1)
	_tap(KEY_3)
	if not _need(game.screen=="result" and game.pending.get("id")==expected and game.records.is_empty(),
		"unavailable bag and tank cannot mutate the result"):
		return false
	var into: Vector3=game.f.target.lerp(game.p.position,0.65)
	if not _need(game.w.height(into.x,into.z)<-0.3,"configured release endpoint unexpectedly out of the pool"):
		return false
	_tap(KEY_2)
	if not _need(game.screen=="release" and game.pending.is_empty(),"normal visible release option did not act"):
		return false
	if not (await _until("play","idle",120)):
		return false
	return _need(game.records.is_empty() and game.journal==null and game.landing.specimen==null
		and game.p.is_on_floor() and buttons==0 and casts==2,"no-write release did not return actual controls")

func _app_data_snapshot(base_path: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(base_path):
		# Stock runs with file logging may already have created user://.
		return {"directories":PackedStringArray(),"files":{},"exists":false}
	var remaining: Array[String]=[""]
	var dirs := PackedStringArray()
	var files: Dictionary={}
	var bytes := 0
	while not remaining.is_empty():
		var parent: String=remaining.pop_back()
		var absolute := base_path if parent.is_empty() else base_path.path_join(parent)
		var dir := DirAccess.open(absolute)
		if dir==null:
			return {}
		dir.include_hidden=true
		for name: String in dir.get_directories():
			if dir.is_link(absolute.path_join(name)):
				return {}
			var rel := name if parent.is_empty() else parent.path_join(name)
			dirs.append(rel)
			remaining.append(rel)
		for name: String in dir.get_files():
			if dir.is_link(absolute.path_join(name)):
				return {}
			var rel := name if parent.is_empty() else parent.path_join(name)
			# Engine logs may grow during the test. Their names and directories
			# still have to match; all other files must retain identical bytes.
			if parent=="logs" and name.begins_with("godot") and name.ends_with(".log"):
				files[rel]="engine log"
				continue
			var path := base_path.path_join(rel)
			var length := FileAccess.get_size(path)
			if length<0 or length>16777216 or bytes+length>33554432:
				return {}
			bytes+=length
			var digest := FileAccess.get_sha256(path)
			if digest.length()!=64:
				return {}
			files[rel]=digest
		if files.size()+dirs.size()>256:
			return {}
	dirs.sort()
	return {"directories":dirs,"files":files,"exists":true}

func _run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var app_dir := OS.get_user_data_dir()
	var expected_app := home.path_join("solgae-excursion-data/godot/app_userdata/Evening Angler")
	if (DisplayServer.get_name()!="headless" or not OS.has_feature("linux")
		or Engine.get_version_info().hex!=0x040601 or not str(Engine.get_version_info().hash).begins_with("14d19694e")
		or Engine.physics_ticks_per_second!=60 or not home.is_absolute_path()
		or not (home.get_file().begins_with("fishing-gate-") or home.get_file().begins_with("fishing-solgae-"))
		or data!=home.path_join("solgae-excursion-data") or app_dir!=expected_app
		or ProjectSettings.globalize_path("user://").trim_suffix("/")!=expected_app
		or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot")):
		printerr("SOLGAE_FAIL: use the dedicated official trial app-data")
		quit(2)
		return
	var home_dir := DirAccess.open(home)
	if (home_dir==null or not DirAccess.dir_exists_absolute(data) or home_dir.is_link(data)
		or home_dir.is_link(data.path_join("godot")) or home_dir.is_link(app_dir.get_base_dir()) or home_dir.is_link(app_dir)):
		printerr("SOLGAE_FAIL: dedicated app-data path is missing or linked")
		quit(2)
		return
	var app_before := _app_data_snapshot(app_dir)
	if app_before.is_empty():
		printerr("SOLGAE_FAIL: could not snapshot isolated app-data before play")
		quit(2)
		return
	var work := DirAccess.create_temp("solgae-route-"+Crypto.new().generate_random_bytes(12).hex_encode(),true)
	if work==null or not work.get_files().is_empty() or not work.get_directories().is_empty():
		quit(2)
		return
	var owned := work.get_current_dir()
	var marker := owned.path_join("reservoir_demo_v1.json")
	var sentinel := FileAccess.open(marker,FileAccess.WRITE)
	if sentinel==null:
		quit(2)
		return
	sentinel.store_string(SENTINEL)
	sentinel.close()
	var passed := await _stock(owned)
	game.free()
	game=null
	await _frames(2)
	if passed:
		passed=await _cove(owned)
	if is_instance_valid(game):
		if buttons!=0:
			_tap(KEY_Q)
			_left(false)
		_key(KEY_W,false,true)
		game.free()
		game=null
	_need(FileAccess.get_file_as_string(marker)==SENTINEL and work.get_files()==PackedStringArray(["reservoir_demo_v1.json"])
		and work.get_directories().is_empty(),"protected comparator bytes or other observed files changed")
	work=null
	# Only the unique proof directory and its original synthetic file.
	_need(DirAccess.remove_absolute(marker)==OK and DirAccess.remove_absolute(owned)==OK,"cannot clean test-owned directory")
	var app_after := _app_data_snapshot(app_dir)
	_need(not app_after.is_empty() and app_after==app_before,
		"isolated app-data file/directory names or payload digests changed (observed %d files and %d dirs, expected %d and %d)" %
		[app_after.get("files",{}).size(),app_after.get("directories",[]).size(),
			app_before.files.size(),app_before.directories.size()])
	if not passed or not fault.is_empty():
		quit(1)
		return
	print("SOLGAE_ROUTE_TRIAL: real walks, two legitimate casts, distinct ecology, live land and no-write release")
	quit(0)
