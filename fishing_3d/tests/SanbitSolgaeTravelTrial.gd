extends SceneTree
## Manual / separate QA only. No CI auto-glob: this trial requires an
## explicitly disposable fresh app-data tree and its own guarded fixture.
const TRIP := preload("res://habitats/travel/SanbitSolgaeTravel.tscn")
const SEED := 309
const PROBE := 26061979
const OLD_RECORD := '[{"id":1,"cm":37.0,"grams":612,"place":"tank"}]\n'
const FILES := ["reservoir_demo_v1.json","reservoir_demo_v1.json.bak"]
var trip
var stock
var game
var fault := ""
var casts := 0
var releases := 0
var left_down := false
var stock_ticket: Dictionary={}
var expected_pond_id := -1

func _initialize() -> void:
	_run.call_deferred()

func _need(ok: bool, why: String) -> bool:
	if not ok and fault.is_empty():
		fault=why
		var stage: String="none"
		if is_instance_valid(game):
			stage="%s/%s at %s" % [game.screen,game.f.phase,str(game.p.position)]
		printerr("SOLGAE_TRAVEL_FAIL: ",fault," (",stage,")")
	return fault.is_empty()

func _key(code: Key, pressed: bool, physical := false, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	event.echo=echo
	if physical:
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		_need(Input.is_physical_key_pressed(code)==pressed,"native polled input rejected")
	else:
		root.push_input(event,true)

func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)

func _left(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position=Vector2(root.get_visible_rect().size)*0.5
	event.global_position=event.position
	left_down=pressed
	root.push_input(event,true)

func _frames(count: int) -> void:
	for _i in count:
		await physics_frame

func _until(screen_need: String, phase_need: String, limit: int) -> bool:
	for _i in limit:
		await physics_frame
		if game.screen==screen_need and game.f.phase==phase_need:
			return true
	return _need(false,"timeout "+screen_need+"/"+phase_need)

func _drive(code: Key, axis: int, goal: float, increasing: bool, budget: int) -> bool:
	var start: Vector3=game.p.position
	var achieved := false
	var on_floor := true
	_key(code,true,true)
	for _i in budget:
		await physics_frame
		on_floor=on_floor and game.p.is_on_floor()
		var at: Vector3=game.p.position
		if (at[axis]>=goal if increasing else at[axis]<=goal):
			achieved=true
			break
	_key(code,false,true)
	await _frames(18)
	return _need(achieved and on_floor and game.p.is_on_floor()
		and absf(game.p.position[axis]-start[axis])>1.0,"no continuous walking to the sign/marker")

func _stock_board() -> bool:
	if not (await _drive(KEY_S,2,41.18,true,390)):
		return false
	if not (await _drive(KEY_D,0,3.02,true,85)):
		return false
	await process_frame
	return _need(trip._neutral(stock) and trip._prompt.visible and not stock._can_open_shop(),
		"stock travel marker is not physically reachable/outside the station")

func _stock_cast() -> bool:
	_tap(KEY_R)
	await _frames(39)
	if not _need(absf(stock.p.position.z-36.0)<0.01,"stock reset anchor differs"):
		return false
	_key(KEY_W,true,true)
	await _frames(238)
	_key(KEY_W,false,true)
	await _frames(18)
	return _need(stock.p.is_on_floor() and absf(stock.p.position.z-23.7033)<0.06,
		"stock launch needs genuine dock footwork")

func _launch(expected_id: int, delay: float) -> bool:
	seed(SEED)
	_left(true)
	await _frames(18)
	if not _need(game.f.phase=="charge" and is_equal_approx(game.f.timer,0.30),"real 18-tick charge missing"):
		return false
	_left(false)
	if not _need(game.f.phase=="flight" and game.f.cast_depth_m>0.12,"real flight missing"):
		return false
	casts+=1
	if not (await _until("play","wait",45)):
		return false
	return _need(game.f.index==expected_id and absf(game.f.timer+delay)<0.001,"seeded natural map dispatch/clock wrong")

func _land_release(expected_id: int) -> bool:
	if not (await _until("play","bite",305)):
		return false
	await _frames(6)
	_left(true)
	await _frames(3)
	if not _need(game.f.phase=="fight" and game.f.held and game.f.tech.winding
		and is_instance_valid(game.landing.specimen) and game.gear.line.visible,
		"missing ordinary real strike/reel/specimen"):
		return false
	var last := -1.0
	for _i in 80:
		await physics_frame
		if game.f.phase=="fight":
			last=game.f.span_m
	if not _need(last>0.0 and game.f.phase=="fight","did not observe attached moving fight"):
		return false
	if not (await _until("lift","idle",2400)):
		return false
	_left(false)
	if not _need(game.f.state.result=="caught" and game.pending.get("id")==expected_id,
		"different/noncaptured fish reached lift"):
		return false
	if not (await _until("result","idle",200)):
		return false
	if not _need(game.card.visible and game.pending.get("id")==expected_id
		and game.pending.get("cm",0.0)>0.0 and game.pending.get("grams",0)>0
		and game.records.is_empty() and game.journal==null,
		"live result lost fish identity or attached a journal"):
		return false
	for event in [KEY_E,KEY_1,KEY_3,KEY_P]:
		_tap(event)
	if not _need(game.screen=="result" and game.pending.get("id")==expected_id and not game.card.busy,
		"nonrelease controls mutated result or queued a photo"):
		return false
	_tap(KEY_2)
	if not _need(game.screen=="release" and game.pending.is_empty(),"explicit no-write release missing"):
		return false
	if not (await _until("play","idle",120)):
		return false
	releases+=1
	return _need(game.landing.specimen==null and game.pending.is_empty(),"release did not return ordinary controls")

func _start() -> bool:
	game=stock
	if not _need(game.screen=="intro" and not stock.trip_earned and stock.save_path==""
		and not stock._game_records_allowed() and stock.journal==null
		and stock.records.is_empty() and stock._shop_wallet==null and not stock._points_requested,
		"stock launch accessed or accepted a profile"):
		return false
	_tap(KEY_ENTER)
	_tap(KEY_R)
	await _frames(39)
	_tap(KEY_E)
	if not _need(trip.excursion==null,"E away from the board transferred"):
		return false
	if not (await _stock_board()):
		return false
	_tap(KEY_E)
	await _frames(4)
	if not _need(trip.excursion==null and not stock.trip_earned,"empty trip became unlocked"):
		return false
	if not (await _stock_cast()) or not (await _launch(4,3.329294)) or not (await _land_release(4)):
		return false
	if not _need(stock.trip_earned,"genuine Sanbit disposition didn't open the trip"):
		return false
	return await _stock_board()

func _outbound() -> bool:
	_tap(KEY_ESCAPE)
	_tap(KEY_E)
	await _frames(3)
	if not _need(trip.excursion==null and stock.screen=="pause","E can leak from pause"):
		return false
	_tap(KEY_ENTER)
	await _frames(5)
	_key(KEY_E,true)
	trip.notification(NOTIFICATION_APPLICATION_FOCUS_OUT) # Explicit notification negative, not OS focus proof.
	_key(KEY_E,false)
	trip.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(5)
	if not _need(trip.excursion==null,"blur allowed a stale E release"):
		return false
	_left(true)
	await _frames(3)
	_tap(KEY_E)
	await _frames(3)
	if not _need(trip.excursion==null and stock.f.phase=="charge","travel overrode an already-owned charge"):
		return false
	_tap(KEY_Q)
	_left(false)
	_tap(KEY_N)
	_tap(KEY_M)
	await _frames(4)
	if not _need(stock.f.minnow_equipped and stock.audible and stock.audio.playing
		and stock.wind.playing and stock.shore_audio.playing,"live stock kit/audio setup"):
		return false
	stock_ticket={"instance":stock.get_instance_id(),"position":stock.p.position,"yaw":stock.p.rotation.y,
		"shade_mode":stock.w.reflection.render_target_update_mode,"driver":root.disable_3d}
	seed(PROBE)
	var next_rng := randi()
	seed(PROBE)
	_key(KEY_E,true)
	_key(KEY_E,true,false,true)
	await _frames(5)
	if not _need(trip.excursion==null,"held or echo E transferred before release"):
		return false
	_key(KEY_E,false)
	await _frames(8)
	if not _need(is_instance_valid(trip.excursion) and randi()==next_rng,"physical travel failed or consumed stock RNG"):
		return false
	game=trip.excursion
	stock_ticket["time"]=stock.f.timer
	return _need(game.screen=="intro" and game.pointer.mode=="idle" and game.get_world_3d()!=stock.get_world_3d()
		and game.w.reflection.find_world_3d()==game.get_world_3d() and game.w.HABITAT_ID==&"solgae_bend"
		and trip.outing_view.size==Vector2i(root.get_visible_rect().size)
		and stock.process_mode==Node.PROCESS_MODE_DISABLED and not stock.is_processing_input()
		and stock.screen=="pause" and not stock.ui.visible and root.disable_3d
		and stock.w.reflection.render_target_update_mode==SubViewport.UPDATE_DISABLED
		and not stock.audible and not stock.audio.playing and not stock.wind.playing and not stock.shore_audio.playing,
		"stock processes/audio/mirror or native side world are not isolated")

func _side() -> bool:
	_tap(KEY_ENTER)
	await _frames(40)
	if not _need(game.screen=="play" and game.p.is_on_floor() and game.journal==null
		and game._shop_wallet==null and not game._game_records_allowed(),"subviewport Enter or side profile boundary"):
		return false
	if not (await _drive(KEY_W,2,17.94,false,340)):
		return false
	seed(SEED)
	var delay: float=randf_range(2.6,5.5)
	var map_pool := [1,1,2,5,5]
	expected_pond_id=int(map_pool.pick_random())
	if not (await _launch(expected_pond_id,delay)) or not (await _land_release(expected_pond_id)):
		return false
	if not _need(expected_pond_id in [1,2,5] and expected_pond_id!=4 and stock.f.timer==stock_ticket.time
		and stock.p.position==stock_ticket.position and stock.f.minnow_equipped,
		"stock advanced underneath the actual side trip"):
		return false
	if not (await _drive(KEY_S,2,33.16,true,340)):
		return false
	_key(KEY_LEFT,true,true)
	await _frames(81)
	_key(KEY_LEFT,false,true)
	await _frames(8)
	await process_frame
	return _need(trip._neutral(game) and trip._prompt.visible,"could not turn toward the actual dry return board")

func _return_stock() -> bool:
	var side_ref: WeakRef=weakref(game)
	seed(PROBE)
	var next_rng := randi()
	seed(PROBE)
	_tap(KEY_E)
	await _frames(7)
	game=stock
	if not _need(trip.excursion==null and side_ref.get_ref()==null and randi()==next_rng
		and stock.get_instance_id()==stock_ticket.instance and stock.screen=="pause" and stock.pointer.mode=="idle"
		and stock.p.position==stock_ticket.position and stock.p.rotation.y==stock_ticket.yaw
		and stock.f.minnow_equipped and stock.trip_earned and stock.ui.visible and root.disable_3d==stock_ticket.driver
		and stock.w.reflection.render_target_update_mode==stock_ticket.shade_mode
		and stock.is_processing_input() and not stock.audio.playing,
		"same paused Sanbit camera/kit/route/audio did not survive teardown"):
		return false
	seed(PROBE)
	next_rng=randi()
	seed(PROBE)
	_key(KEY_W,true,true)
	_tap(KEY_ENTER)
	await _frames(8)
	_key(KEY_W,false,true)
	await _frames(2)
	if not _need(stock.screen=="play" and stock.pointer.mode=="locked" and stock.f.phase=="idle"
		and not stock.pointer.down and stock.audible and stock.audio.playing and stock.wind.playing
		and stock.shore_audio.playing and randi()==next_rng
		and Vector2(stock.p.position.x,stock.p.position.z).distance_to(Vector2(stock_ticket.position.x,stock_ticket.position.z))<0.001,
		"fresh Enter must keep held movement retired and must not reroll ambience"):
		return false
	_tap(KEY_M)
	_tap(KEY_N)
	if not (await _stock_cast()) or not (await _launch(4,3.329294)):
		return false
	_tap(KEY_Q)
	await _frames(2)
	return _need(stock.f.phase=="idle" and stock.records.is_empty() and not stock.pointer.down,"unclean stock after round trip")

func _run() -> void:
	var home := OS.get_environment("HOME")
	var data := OS.get_environment("XDG_DATA_HOME")
	var app_dir := OS.get_user_data_dir()
	var reported_picture_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	# Linux headless may expose no platform Pictures directory at all.
	var picture_dir := (home.path_join("Pictures") if reported_picture_dir.is_empty() else reported_picture_dir).simplify_path()
	if (DisplayServer.get_name()!="headless" or not OS.has_feature("linux")
		or Engine.get_version_info().hex!=0x040601 or not str(Engine.get_version_info().hash).begins_with("14d19694e")
		or Engine.physics_ticks_per_second!=60 or not home.is_absolute_path() or data!=home.path_join("data")
		or not app_dir.begins_with(data+"/") or not picture_dir.begins_with(home+"/")
		or not home.get_file().begins_with("fishing-solgae-travel-")
		or ProjectSettings.globalize_path("res://project.godot")!=home.path_join("fishing_3d/project.godot")
		or OS.get_cmdline_user_args()!=PackedStringArray(["--fresh-travel-qa"])):
		printerr("SOLGAE_TRAVEL_FAIL: require authorized new HOME, its Pictures and exact pinned engine/project")
		quit(2)
		return
	if reported_picture_dir.is_empty():
		print("SOLGAE_TRAVEL_PICTURES: no OS directory in headless; monitoring isolated HOME/Pictures")
	if not DirAccess.get_files_at(app_dir).is_empty():
		printerr("SOLGAE_TRAVEL_FAIL: app-data directory must have no prior files")
		quit(2)
		return
	for file: String in FILES:
		var stream := FileAccess.open(app_dir.path_join(file),FileAccess.WRITE)
		if stream==null:
			quit(2)
			return
		stream.store_string(OLD_RECORD)
		stream.close()
	var files := DirAccess.get_files_at(app_dir)
	var dirs := DirAccess.get_directories_at(app_dir)
	var old_pictures := DirAccess.get_files_at(picture_dir) if DirAccess.dir_exists_absolute(picture_dir) else PackedStringArray()
	trip=TRIP.instantiate()
	root.add_child(trip)
	stock=trip.stock
	if not _need(is_instance_valid(stock),"missing Sanbit adapter"):
		trip.free()
		quit(1)
		return
	var passed: bool=await _start()
	if passed:
		passed=await _outbound()
	if passed:
		passed=await _side()
	if passed:
		passed=await _return_stock()
	for code: Key in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_LEFT]:
		_key(code,false,true)
	if left_down:
		_tap(KEY_Q)
		_left(false)
	trip.free()
	_need(DirAccess.get_files_at(app_dir)==files and DirAccess.get_directories_at(app_dir)==dirs,
		"route created an app-data file or directory")
	for file: String in FILES:
		_need(FileAccess.get_file_as_string(app_dir.path_join(file))==OLD_RECORD,"legacy fixture changed")
	var new_pictures := DirAccess.get_files_at(picture_dir) if DirAccess.dir_exists_absolute(picture_dir) else PackedStringArray()
	_need(old_pictures==new_pictures,"route wrote Pictures")
	if not passed or not _need(casts==3 and releases==2 and not left_down,"unmet complete traversal"):
		quit(1)
		return
	print("SOLGAE_TRAVEL_TRIAL: 3 real casts, 2 releases, gated return, isolated viewport and no game writes")
	quit(0)
