extends "res://tools/CheckedTree.gd"
## CI: (?m)^QUIT_BUTTON_TRIAL: [1-9]\d* checks, 0 failures$
## The title and the menu both carry a way out of the game. It asks once, forgets
## the question after a moment, and never shows over the water.

var checks := 0
var failures := 0
var lake: Node
var folder: DirAccess
var confirmed := false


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
	folder = DirAccess.create_temp("quit-button-XXXXXX")
	var here := folder.get_current_dir()
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = here.path_join("save.json")
	lake.aquarium_save_path = here.path_join("decor.json")
	lake._shop_profile_dir = here
	root.add_child(lake)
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
	press(b)
	confirmed = lake.leaving
	# 실제 종료 요청이 없으면 다음 프레임까지 실행된다.
	process_frame.connect(_still_running, CONNECT_ONE_SHOT)


func _still_running() -> void:
	check(false, "두 번째 클릭 뒤에도 게임이 실행 중이다")
	quit(1)


func _finalize() -> void:
	super()
	check(confirmed, "두 번째 클릭으로 종료 경로에 들어갔다")
	print("QUIT_BUTTON_TRIAL: %d checks, %d failures" % [checks, failures])
	if failures > 0: quit(1)
