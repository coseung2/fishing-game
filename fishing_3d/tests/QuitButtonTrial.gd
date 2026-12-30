extends "res://tools/CheckedTree.gd"
## CI: (?m)^QUIT_BUTTON_TRIAL: [1-9]\d* checks, 0 failures$
## The title and the menu both carry a way out of the game. It asks once, forgets
## the question after a moment, and never shows over the water.

var checks := 0
var failures := 0
var lake: Node
var folder: DirAccess
var confirmed := false
var reopening := false
var main_trace:Array=[]
var saved_before_quit:Dictionary={}
const Position:=preload("res://scripts/save/FishingPosition.gd")
const Wear:=preload("res://scripts/fishing/TackleWear.gd")
const Purse:=preload("res://scripts/shop/Purse.gd")
const YoyoLog:=preload("res://scripts/records/YoyoLog.gd")
const Bycatch:=preload("res://scripts/fishing/Bycatch.gd")
const HomeStore:=preload("res://scripts/records/HomeWater.gd")
const OtherStore:=preload("res://scripts/records/BycatchBook.gd")

# Only the orderly-exit warnings; the game must warn, not add a UI notice.
class ExitWarnings extends Logger:
	var _mutex:=Mutex.new()
	var lines:Array[String]=[]
	func _log_error(_function:String,_file:String,_line:int,code:String,
			message:String,_editor:bool,kind:int,_backtraces:Array[ScriptBacktrace])->void:
		if kind!=ERROR_TYPE_WARNING: return
		var text:=code+" "+message
		if not text.contains("Exit save:"): return
		_mutex.lock()
		lines.append(text)
		_mutex.unlock()

# Same Lake script and startup as Lake.tscn. Trace the real save/audio calls
# and read the disk state exactly where quit() would run.
class QuitProbe extends "res://Lake.gd":
	var trace:Array=[]
	var before_quit:Dictionary={}
	var real_quit:=false
	func _save_position(notice:=true) -> bool:
		trace.append("position")
		return super(notice)
	func set_audio(enabled):
		if not enabled: trace.append("audio")
		super(enabled)
	func _finish_quit() -> void:
		trace.append("quit")
		var stored_wear:=Wear.new()
		stored_wear.load_for(f.equipment.path.trim_suffix(".tackle-v1.json"))
		var stored_home:=HomeWater._read(home.path)
		var stored_other:=BycatchBook._read(odd_book.path)
		before_quit={"position":Position.read(save_path),"wear":stored_wear.rows[0][0],
			"purse":Purse.new(f.purse.path).keepnet_clock,
			"yoyo":YoyoLog._read(yoyo_log.path).get("clock",-1.0),"audible":audible,
			"home":stored_home.get("days",-1),
			"bycatch":stored_other.get("seen",{}).get("river_mussel",{}).get("times",-1)}
		if real_quit: super()

func make_probe(here:String) -> QuitProbe:
	var game:=QuitProbe.new()
	var pressure:=preload("res://scripts/fishing/CatchPressure.gd").new()
	pressure.name="CatchPressure"
	game.add_child(pressure)
	game.save_path=here.path_join("save.json")
	game.aquarium_save_path=here.path_join("decor.json")
	game._shop_profile_dir=here
	root.add_child(game)
	return game

# Use only the dedicated temp profile's actual legacy stores. The normal
# time-of-day outing clock is intentionally not part of the save format.
func dirty_exit_state(game:QuitProbe) -> void:
	game.persist_position=true
	game._played=true
	game.p.position=Vector3(8.25,.72,31.5)
	game.p.rotation.y=.37
	game.p.eye.rotation.x=-.23
	var row:PackedFloat64Array=game.f.equipment.rows[0].duplicate()
	row[0]=.41
	game.f.equipment.record(0,row)
	game.f.purse.keepnet_clock=2.75
	game.yoyo_log.hung={"test:1":{"row":0,"species":"fixture","cm":20.0,"seed":41,
		"hung_at":0.0,"bite_at":10.0,"period":"day","snap":false,"spot":"fixture"}}
	game.yoyo_log.clock=3.25
	game.trace.clear()

func clocks_and_wear(proof:Dictionary) -> bool:
	return is_equal_approx(proof.get("wear",-1.0),.41) and is_equal_approx(proof.get("purse",-1.0),2.75) \
		and is_equal_approx(proof.get("yoyo",-1.0),3.25) and not proof.get("audible",true)

func fail_position_on_window_close() -> void:
	var room:=DirAccess.create_temp("quit-failure-XXXXXX")
	if room==null:
		check(false,"isolated failure profile")
		return
	var original:=room.get_current_dir()
	var probe:=make_probe(original)
	probe.set_process(false)
	probe.set_physics_process(false)
	await process_frame
	check(not auto_accept_quit,"attached Lake owns window close")
	dirty_exit_state(probe)
	# No such directory: position write fails, all other store paths remain valid.
	probe.save_path=original.path_join("absent").path_join("save.json")
	var notices:int=probe._later_notices.size()
	var trace:Array=probe.trace
	probe.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(probe.leaving and trace==["position","audio","quit"],"WM close runs same ordered exit")
	check(probe.before_quit.position.is_empty() and clocks_and_wear(probe.before_quit),"failed position does not stop equipment/clocks or exit")
	check(probe._later_notices.size()==notices,"close failure produces no popup notice")
	# M would normally enable sound and write preferences on the title.
	var original_sound:bool=probe.prefs.sound
	var late:=InputEventKey.new()
	late.physical_keycode=KEY_M
	late.keycode=KEY_M
	late.pressed=true
	probe._input(late)
	check(not probe.audible and probe.prefs.sound==original_sound,"late same-frame input cannot restart sound or save preferences")
	probe.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	probe.leave()
	check(trace==["position","audio","quit"],"repeated menu/window close does not save again")
	await let_sounds_go()
	probe.free()
	check(trace==["position","audio","quit"],"tree teardown does not repeat a failed exit sequence")
	check(auto_accept_quit,"previous quit policy restored on scene removal")
	await process_frame


# A failed store has a valid prior file, but an actual directory prevents its
# staging file from being opened. Removing that obstruction *after* the
# first close also proves that duplicate close/teardown do not retry the save.
func store_paths(game:QuitProbe)->Dictionary:
	return {"position":Position.path_for(game.save_path),"equipment":game.f.equipment.path,
		"purse":game.f.purse.path,"home":game.home.path,"bycatch":game.odd_book.path,"yoyo":game.yoyo_log.path}

func store_hashes(paths:Dictionary)->Dictionary:
	var out:={}
	for key:String in paths:
		var path:String=paths[key]
		out[key]=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	return out

func mussel()->RefCounted:
	var dice:=RandomNumberGenerator.new()
	dice.seed=417
	return Bycatch.of("river_mussel",dice)

func seed_store_baselines(game:QuitProbe)->bool:
	var row:PackedFloat64Array=game.f.equipment.rows[0].duplicate()
	row[0]=.11
	game.f.equipment.record(0,row)
	if not game.f.equipment.flush(): return false
	game.f.purse.keepnet_clock=.25
	if not game.f.purse.flush(true): return false
	# A released real catalog fish makes the home clock dirty when a day passes.
	if not game.home.settle(str(game.f.catalog[1].species_id),24.0,101,true): return false
	if game.home.fish.size()!=1: return false
	game.odd_book.note(mussel())
	if not game.odd_book.flush(true): return false
	return true

func dirty_later_again(game:QuitProbe)->void:
	# If any second exit sequence is run, even stores that already succeeded
	# would now receive different bytes. No actual fishing action is needed.
	game.p.position=Vector3(1,2,3)
	var row:PackedFloat64Array=game.f.equipment.rows[0].duplicate()
	row[0]=.73
	game.f.equipment.record(0,row)
	game.f.purse.keepnet_clock+=1.0
	game.home.turn(game.home._date,game.home._midnights+1)
	game.odd_book.note(mussel())
	game.yoyo_log.clock+=1.0

# Reopen the six real save files in a separate Godot process, not only a
# second object in this one. The child refuses every path except a marked
# temp fixture, and has a fresh user-data directory of its own.
func reopen_in_child(here:String,kind:String,expected_days:int,expected_times:int)->bool:
	var token:=Crypto.new().generate_random_bytes(12).hex_encode()
	var marker:=FileAccess.open(here.path_join(".quit-followup-fixture"),FileAccess.WRITE)
	if marker==null: return false
	marker.store_string(token)
	marker.close()
	var profile:=DirAccess.create_temp("quit-reopen-XXXXXX")
	if profile==null: return false
	var keys:=["HOME","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","APPDATA","LOCALAPPDATA"]
	var previous:={}
	for key:String in keys:
		previous[key]=OS.get_environment(key) if OS.has_environment(key) else null
		OS.set_environment(key,profile.get_current_dir())
	var output:Array=[]
	var result:=OS.execute(OS.get_executable_path(),["--headless","--audio-driver","Dummy","--path",
		ProjectSettings.globalize_path("res://"),"--script","res://tests/QuitButtonTrial.gd","--",
		"--reopen-fixture",here,kind,token,str(expected_days),str(expected_times)],output,true)
	for key:String in keys:
		if previous[key]==null: OS.unset_environment(key)
		else: OS.set_environment(key,previous[key])
	var log:="\n".join(output).replace("\r","")
	print(log)
	return result==0 and not log.contains("ERROR:") and RegEx.create_from_string("(?m)^QUIT_REOPEN "+kind+": PASS$").search(log)!=null

func reopen_fixture(args:PackedStringArray)->void:
	reopening=true
	if args.size()!=6 or args[2] not in ["equipment","purse","home","bycatch"]:
		quit(2)
		return
	var here:String=args[1]
	var kind:String=args[2]
	var marker:=here.path_join(".quit-followup-fixture")
	if not here.is_absolute_path() or not here.get_file().begins_with("quit-failure-"+kind+"-") or not FileAccess.file_exists(marker) or FileAccess.get_file_as_string(marker)!=args[3]:
		printerr("QUIT_REOPEN refuses any unmarked non-fixture folder")
		quit(2)
		return
	var path:=here.path_join("save.json")
	var position:=Position.read(path)
	var stored_wear:=Wear.new()
	stored_wear.load_for(path)
	var stored_purse:=Purse.new(Purse.path_for(path))
	var stored_home:=HomeStore.new(HomeStore.path_for(path))
	var stored_other:=OtherStore.new(OtherStore.path_for(path))
	var stored_yoyo:=YoyoLog.new(YoyoLog.path_for(path))
	var ok:bool=position.get("position",Vector3.ZERO).is_equal_approx(Vector3(8.25,.72,31.5)) \
		and is_equal_approx(position.get("yaw",0.0),.37) and is_equal_approx(position.get("pitch",0.0),-.23) \
		and not stored_wear.protected and not stored_purse.locked and not stored_home.locked and not stored_other.locked and not stored_yoyo.locked \
		and is_equal_approx(stored_wear.rows[0][0],.11 if kind=="equipment" else .41) \
		and is_equal_approx(stored_purse.keepnet_clock,.25 if kind=="purse" else 2.75) \
		and stored_home.days==int(args[4]) and int(stored_other.seen.get("river_mussel",{}).get("times",-1))==int(args[5]) \
		and is_equal_approx(stored_yoyo.clock,3.25)
	print("QUIT_REOPEN "+kind+": "+("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)

func fail_store_on_close(kind:String,via_menu:bool)->void:
	var room:=DirAccess.create_temp("quit-failure-"+kind+"-XXXXXX")
	if room==null:
		check(false,"isolated "+kind+" failure room")
		return
	var probe:=make_probe(room.get_current_dir())
	probe.set_process(false)
	probe.set_physics_process(false)
	await process_frame
	if not seed_store_baselines(probe):
		check(false,kind+": could not seed all valid real store files")
		probe.free()
		return
	var paths:=store_paths(probe)
	var baseline:=store_hashes(paths)
	var original_days:int=probe.home.days
	var original_times:int=probe.odd_book.seen["river_mussel"].times
	check(not baseline[kind].is_empty(),kind+": valid old file exists")
	dirty_exit_state(probe)
	probe.home.turn(probe.home._date,probe.home._midnights+2)
	probe.odd_book.note(mussel())
	var target_days:int=probe.home.days
	var target_times:int=probe.odd_book.seen["river_mussel"].times
	check(target_days==original_days+2 and target_times==original_times+1,kind+": home and bycatch genuinely dirty")
	var obstacle:String=paths[kind]+".tmp"
	if DirAccess.make_dir_absolute(obstacle)!=OK:
		check(false,kind+": could not create staging-path directory obstacle")
		probe.free()
		return
	check(DirAccess.dir_exists_absolute(obstacle),kind+": actual staging path is a directory")
	# Active legacy-fight wear has its own internal flush and notice signal,
	# before Lake's final equipment flush. Both writes really fail against
	# the staging directory; on exit that signal must not surface a HUD line.
	var active_wear_signals:Array[String]=[]
	if kind=="equipment":
		probe.f.tug=null
		probe.f.wear_slot=0
		probe.f.state["scars"]=true
		probe.f.state["leader_new"]=85.0
		probe.f.state["leader"]=40.0
		probe.f.notice.connect(func(text:String):active_wear_signals.append(text))
	probe._angling_notice("normal notice before close")
	check(probe.message.text=="normal notice before close" and is_equal_approx(probe.expire,3.4),kind+": normal angling notices still work")
	var notices:int=probe._later_notices.size()
	var message_before:String=probe.message.text
	var expire_before:float=probe.expire
	var trace:Array=probe.trace
	var warnings:=ExitWarnings.new()
	OS.add_logger(warnings)
	if via_menu:
		var b:=probe.chrome._bar_buttons["quit"] as Button
		# Exercise the actual two-stage menu handler. Physical button hit
		# testing remains in the successful-close trial below.
		probe.chrome._ask_quit()
		check(not probe.leaving and b.text=="정말 끝낼까요?",kind+": real menu asks first")
		probe.chrome._ask_quit()
	else:
		probe.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	OS.remove_logger(warnings)
	var expected_warning:String={"equipment":"tackle wear","purse":"purse","home":"home water","bycatch":"bycatch book"}[kind]
	check(warnings.lines.size()==1 and warnings.lines[0].contains(expected_warning+" was not written"),kind+": one specific exit failure warning")
	check(probe.leaving and trace==["position","audio","quit"],kind+": quit still reached after save and audio stop")
	check(probe._later_notices.size()==notices and probe.message.text==message_before and is_equal_approx(probe.expire,expire_before),kind+": no popup notice or in-game save message")
	if kind=="equipment":
		check(active_wear_signals.size()==1 and active_wear_signals[0].contains("채비 내구도 저장 실패") and probe.f.wear_slot==-1,
			"active-wear internal flush actually failed and emitted its signal, hidden while leaving")
	var proof:Dictionary=probe.before_quit
	var position:Dictionary=proof.get("position",{})
	check(position.get("place","")==probe.map_id and position.get("position",Vector3.ZERO).is_equal_approx(Vector3(8.25,.72,31.5))
		and is_equal_approx(position.get("yaw",0.0),.37) and is_equal_approx(position.get("pitch",0.0),-.23),kind+": actual position still on disk")
	check(is_equal_approx(proof.get("yoyo",-1.0),3.25) and not proof.get("audible",true),kind+": actual yoyo clock saved and audio off")
	check(is_equal_approx(proof.get("wear",-1.0),.11 if kind=="equipment" else .41),kind+": equipment file has expected value")
	check(is_equal_approx(proof.get("purse",-1.0),.25 if kind=="purse" else 2.75),kind+": purse file has expected value")
	check(proof.get("home",-1)==(original_days if kind=="home" else target_days),kind+": home file has expected day")
	check(proof.get("bycatch",-1)==(original_times if kind=="bycatch" else target_times),kind+": bycatch file has expected count")
	var after:=store_hashes(paths)
	check(after[kind]==baseline[kind] and DirAccess.dir_exists_absolute(obstacle),kind+": old failed file unchanged, real obstacle remains")
	for key:String in ["equipment","purse","home","bycatch"]:
		if key!=kind: check(after[key]!=baseline[key],kind+": remaining "+key+" file committed")
	# Give the failed write a real chance to succeed if erroneously retried.
	check(DirAccess.remove_absolute(obstacle)==OK,kind+": restore write access before duplicate close")
	dirty_later_again(probe)
	probe.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	probe.leave()
	check(trace==["position","audio","quit"] and store_hashes(paths)==after,kind+": duplicate close neither retries failed store nor rewrites successful stores")
	await let_sounds_go()
	probe.free()
	check(trace==["position","audio","quit"] and store_hashes(paths)==after,kind+": teardown cannot repeat any save")
	check(auto_accept_quit,kind+": previous quit policy restored")
	check(reopen_in_child(room.get_current_dir(),kind,original_days if kind=="home" else target_days,
		original_times if kind=="bycatch" else target_times),kind+": fresh process reopens failed-old and successful-new stores")
	check(store_hashes(paths)==after,kind+": fresh-process reading leaves all records unchanged")
	await process_frame



func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("QUIT_FAIL: ", what)


func press(b: Button) -> void:
	var at := b.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)


func ask(b: Button) -> void:
	# 글자 폭이 바뀌면 상위 컨테이너까지 다시 배치된 뒤 눌러야 한다.
	for i in 2: await process_frame
	press(b)
	check(not lake.leaving and b.text == "정말 끝낼까요?", "첫 클릭으로 확인 상태에 들어간다")
	for i in 2: await process_frame


# Explicitly exercise the production close pump, not a replacement quit
# sequence. A held builder makes the duration independent of scene complexity.
func slow_builder_close() -> void:
	var room := DirAccess.create_temp("quit-builder-XXXXXX")
	var probe := make_probe(room.get_current_dir())
	probe.set_process(false)
	probe.set_physics_process(false)
	dirty_exit_state(probe)
	var release := Semaphore.new()
	probe._ahead_work = Thread.new()
	check(probe._ahead_work.start(release.wait) == OK, "start controlled builder")
	var started := Time.get_ticks_msec()
	probe.leave()
	check(probe.leaving and probe.trace == ["position","audio"] and probe._closing_note == null,
		"save and mute immediately; no closing label or quit while first waiting")
	probe.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	probe.leave()
	var frames := 0
	while probe._closing_note == null and Time.get_ticks_msec() - started < 3000:
		await process_frame
		frames += 1
	if probe._closing_note != null:
		var overlay := probe._closing_note.get_parent() as CanvasLayer
		check(Time.get_ticks_msec() - started > 300 and frames > 0 and overlay != null and overlay.layer > 90
			and probe._closing_note.is_visible_in_tree() and probe._closing_note.text == "닫는 중",
			"long wait displays one small note above the travel cover with frames pumping")
	else: check(false, "missing delayed builder close notice")
	check(probe.trace == ["position","audio"], "duplicate requests never quit while builder is active")
	release.post()
	var deadline := Time.get_ticks_msec() + 3000
	while probe.trace.size() < 3 and Time.get_ticks_msec() < deadline: await process_frame
	check(probe.trace == ["position","audio","quit"] and not probe._ahead_work.is_alive(), "quit once after builder finishes")
	probe.free()
	await process_frame

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty() and args[0]=="--reopen-fixture":
		reopen_fixture(args)
		return
	await slow_builder_close()
	await fail_position_on_window_close()
	for kind:String in ["equipment","purse","home","bycatch"]:
		await fail_store_on_close(kind,kind in ["equipment","home"])
	folder = DirAccess.create_temp("quit-button-XXXXXX")
	var here := folder.get_current_dir()
	lake = make_probe(here)
	lake.real_quit=true
	for i in 4: await process_frame
	var b := lake.chrome._bar_buttons["quit"] as Button
	var bar: Rect2 = lake.chrome.bar.get_global_rect()
	check(b.is_visible_in_tree() and b.text == "끝내기", "the title has a way out")
	check(bar.position.x >= 0.0 and bar.end.x <= root.get_visible_rect().size.x, "and the bar still fits the screen")
	await ask(b)
	bar = lake.chrome.bar.get_global_rect()
	check(bar.position.x >= 0.0 and bar.end.x <= root.get_visible_rect().size.x, "the question fits too")
	await create_timer(lake.chrome.QUIT_ASK_S + 0.3).timeout
	check(not lake.leaving and b.text == "끝내기", "and it is forgotten after a moment")
	lake.menu("play")
	await process_frame
	check(not b.is_visible_in_tree(), "there is no way out by a slip at the water")
	lake.menu("pause")
	for i in 2: await process_frame
	check(b.is_visible_in_tree(), "the menu has it as well")
	await ask(b)
	lake.menu("play")
	lake.menu("pause")
	await process_frame
	check(b.text == "끝내기", "going back to the water forgets the question")
	await ask(b)
	lake.chrome.open_settings()
	lake.chrome.close_settings()
	await process_frame
	check(b.text == "끝내기" and not lake.leaving, "so does a look at the settings")
	await ask(b)
	lake.chrome.toggle_travel()
	lake.chrome.toggle_travel()
	await process_frame
	check(b.text == "끝내기" and not lake.leaving, "and a look at the other places")
	await ask(b)
	dirty_exit_state(lake)
	main_trace=lake.trace
	press(b)
	confirmed = lake.leaving
	saved_before_quit=lake.before_quit
	check(main_trace==["position","audio","quit"] and lake._closing_note == null,"real menu closes in the same frame without flashing a closing label")
	var saved:Dictionary=saved_before_quit.get("position",{})
	check(saved.get("place","")==lake.map_id and saved.get("position",Vector3.ZERO).is_equal_approx(Vector3(8.25,.72,31.5)) \
		and is_equal_approx(saved.get("yaw",0.0),.37) and is_equal_approx(saved.get("pitch",0.0),-.23),"actual position and view persisted at quit")
	check(clocks_and_wear(saved_before_quit),"actual equipment and record clocks already on disk at quit")
	# A second close request and eventual teardown must not overwrite the
	# final position with a pose changed after the first exit request.
	lake.p.position=Vector3(1.0,2.0,3.0)
	lake.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	lake.leave()
	check(main_trace==["position","audio","quit"],"real quit accepts duplicates without saving again")
	# 실제 종료 요청이 없으면 다음 프레임까지 실행된다.
	process_frame.connect(_still_running, CONNECT_ONE_SHOT)


func _still_running() -> void:
	check(false, "두 번째 클릭 뒤에도 게임이 실행 중이다")
	quit(1)


func _finalize() -> void:
	super()
	if reopening: return
	check(confirmed, "두 번째 클릭으로 종료 경로에 들어갔다")
	if confirmed:
		check(main_trace==["position","audio","quit"],"teardown leaves one exit sequence")
		check(Position.read(folder.get_current_dir().path_join("save.json"))==saved_before_quit.position,
			"the saved pose is unchanged after _exit_tree")
	print("QUIT_BUTTON_TRIAL: %d checks, %d failures" % [checks, failures])
	if failures > 0: quit(1)
