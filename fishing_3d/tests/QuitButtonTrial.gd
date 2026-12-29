extends "res://tools/CheckedTree.gd"
## CI: (?m)^QUIT_BUTTON_TRIAL: [1-9]\d* checks, 0 failures$
## The title and the menu both carry a way out of the game. It asks once, forgets
## the question after a moment, and never shows over the water.

var checks := 0
var failures := 0
var lake: Node
var folder: DirAccess
var confirmed := false
var main_trace:Array=[]
var saved_before_quit:Dictionary={}
const Position:=preload("res://scripts/save/FishingPosition.gd")
const Wear:=preload("res://scripts/fishing/TackleWear.gd")
const Purse:=preload("res://scripts/shop/Purse.gd")
const YoyoLog:=preload("res://scripts/records/YoyoLog.gd")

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
	func _quit_game() -> void:
		trace.append("quit")
		var stored_wear:=Wear.new()
		stored_wear.load_for(f.equipment.path.trim_suffix(".tackle-v1.json"))
		before_quit={"position":Position.read(save_path),"wear":stored_wear.rows[0][0],
			"purse":Purse.new(f.purse.path).keepnet_clock,
			"yoyo":YoyoLog._read(yoyo_log.path).get("clock",-1.0),"audible":audible}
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


func run() -> void:
	await fail_position_on_window_close()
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
	check(main_trace==["position","audio","quit"],"real menu close saves before muting and quit")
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
	check(confirmed, "두 번째 클릭으로 종료 경로에 들어갔다")
	if confirmed:
		check(main_trace==["position","audio","quit"],"teardown leaves one exit sequence")
		check(Position.read(folder.get_current_dir().path_join("save.json"))==saved_before_quit.position,
			"the saved pose is unchanged after _exit_tree")
	print("QUIT_BUTTON_TRIAL: %d checks, %d failures" % [checks, failures])
	if failures > 0: quit(1)
