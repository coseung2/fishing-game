extends Node
## The first scene, the loading screen: the game's name over the last fishing place's
## picture, what is being made ready and how far it is, while the game is read
## and its first place built behind it. Then the live view comes through; the
## picture is the title's own view, so it simply comes alive.
## Without Forward+ (headless runs) the game starts at once.

const Fidelity := preload("res://maps/Fidelity.gd")
const GAME := "res://Lake.tscn"
const SAVE := "user://reservoir_demo_v1.json" # Lake.SAVE; loading Lake here would hold up the picture.
const Maps := preload("res://maps/MapCatalog.gd")
const Position := preload("res://scripts/save/FishingPosition.gd")
const PICTURE := "res://ui/art/arrival_sanbit_reservoir.webp"
var _saved_position: Dictionary
var _arrival_id := Maps.DEFAULT
const SETTLE := 10 # Frames for the first pipelines, under the picture.
const FADE := 0.7
const Kit := preload("res://ui/Kit.gd")
const ShaderStock := preload("res://scripts/save/ShaderStock.gd")
## The part of the line each stage fills, and roughly how long the building of
## the place takes (s): it gives no count of its own, so the line slows
## towards the stage's end instead of stopping.
const READ := 0.34
const BUILT := 0.86
const BUILDING := 5.0
const READING := 1.5

var _layer := CanvasLayer.new()
var _cover := Control.new()
var _doing: Label
var _share: Label
var _line: Control
var _goal := 0.0
var _shown := 0.0
var _reading := -1.0
var _building := -1.0
var _reader: Thread
var _builder: Thread
var _hurried := false
var _cap := 0
var _pace := DisplayServer.VSYNC_ENABLED
var _card := RenderingServer.get_video_adapter_name()
var _first := first_time(_card)
## Closed while loading. The builder asks the main thread's renderer for things
## and waits, so the main thread may not stand waiting for it in turn: the
## frames go on until the step in hand is done, and only then is it all closed.
var _closing := false
var _close_started_ms := 0
var _close_shown := false
var _nobody_works := 0 # frames since it was closed with no thread at work
var _keeps_close := false
var _closes_itself := true
var _quit_now := func() -> void: get_tree().quit()


func _ready() -> void:
	_saved_position = Position.read(SAVE)
	_arrival_id = arrival_id(_saved_position)
	# An exported game without the native fight quietly uses the old one, so
	# leave that in the log. Nothing on screen, and nothing while developing.
	if OS.has_feature("template") and not load("res://scripts/fishing/RustTug.gd").available():
		push_error("Native fight missing: RustFishingFight (fishing_godot.dll) is not loaded or has another ABI. Using the old fight.")
	if not Fidelity.photoreal():
		var first: Node = load(GAME).instantiate()
		first.prepare_resume(_arrival_id, _saved_position)
		_begin.call_deferred(first)
		return
	# The window as the player left it, before the first picture is in it.
	var graphics := preload("res://scripts/save/Graphics.gd")
	graphics.new(graphics.path_for(SAVE)).apply_display()
	_show_cover()
	_load_covered()


func _load_covered() -> void:
	_keep_close()
	await _frames(2)
	if _closed_meanwhile(): return
	# Read on a thread, so the line keeps moving (Godot 4.8 can: 4.6 could not
	# resolve the scripts' imported files there).
	_cap = Engine.max_fps
	_pace = DisplayServer.window_get_vsync_mode()
	_hurried = true
	# The reader and the frames want the same locks: few frames, a quicker read.
	Engine.max_fps = 60
	# A thread of our own with an ordinary load, not load_threaded_request: where
	# the engine has few workers that one goes on reading what the scripts
	# preload after it says it is done, beside the builder and beside quitting.
	_reading = 0.0
	_reader = Thread.new()
	_reader.start(ResourceLoader.load.bind(GAME, "PackedScene"))
	while _reader.is_alive(): await get_tree().process_frame
	var scene := _reader.wait_to_finish() as PackedScene
	_reader = null
	_reading = -1.0
	if _closed_meanwhile(): return
	if scene == null:
		_give_back()
		_leave_close()
		_stage("물가를 불러오지 못했어요", 0.0)
		return
	_stage("물가를 만드는 중", READ)
	_building = 0.0
	# Never first compiled by the builder: that closes the game (SkyShaders).
	preload("res://maps/SkyShaders.gd").ready()
	await _frames(1)
	if _closed_meanwhile(): return
	var game: Node = scene.instantiate()
	# The scene loader is finished. Resolve the selected map's resources now,
	# before launching its builder; never build a discarded reservoir.
	game.prepare_resume(_arrival_id, _saved_position)
	# Its own stream of chance, so the shared global RNG keeps its own state.
	game.w.enable_private_construction_rng()
	# One after the other, never beside the reading: two builders at once came to
	# a standstill now and then. This one waits for a frame each time it asks the
	# renderer for something, so the frames come as quickly as they can.
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_builder = Thread.new()
	_builder.start(game.w.make)
	while _builder.is_alive(): await get_tree().process_frame
	_builder.wait_to_finish()
	_builder = null
	_give_back()
	if _closed_meanwhile(): return
	_building = -1.0
	_stage("물고기를 풀어놓는 중", BUILT)
	await _frames(1)
	if _closed_meanwhile(): return
	_leave_close() # from here the game closes itself, and saves first
	_begin(game)
	await _frames(SETTLE)
	_goal = .95
	await game.aquarium.rehearse()
	game.p.eye.current = game.screen != 'tank'
	note_prepared(_card)
	# Chosen before this version or this card: the second set of shaders.
	if ShaderStock.due(game.graphics):
		_first = true
		_stage("화면 설정에 맞게 준비하는 중", .95)
		await ShaderStock.prepare(get_tree(), func(part: float) -> void: _goal = lerpf(.95, .995, part))
	await _reveal_prepared()


## All preparation and the covered rehearsal have finished. Show that fact
## now, instead of waiting for the estimated progress to catch up before fading.
func _reveal_prepared() -> void:
	_goal = 1.0
	_shown = _goal
	_show_share()
	var fade := create_tween()
	fade.tween_property(_cover, "modulate:a", 0.0, FADE)
	await fade.finished
	_layer.queue_free()
	set_process(false)


## The frames' own pace again, once.
func _give_back() -> void:
	if not _hurried: return
	_hurried = false
	Engine.max_fps = _cap
	DisplayServer.window_set_vsync_mode(_pace)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not _keeps_close or _closing: return
	_closing = true
	_close_started_ms = Time.get_ticks_msec()


## The window's closing is ours while the game is read and built.
func _keep_close() -> void:
	_closes_itself = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	_keeps_close = true


func _leave_close() -> void:
	if not _keeps_close: return
	_keeps_close = false
	get_tree().auto_accept_quit = _closes_itself


## Between two steps, with no thread at work: closes now if it was asked for.
func _closed_meanwhile() -> bool:
	if not _closing: return false
	if not _keeps_close: return true # already handed off to quit
	_leave_close()
	_give_back()
	_quit_now.call()
	return true


## The loading came to grief between two steps, so none of them will close it.
func _close_if_stuck() -> void:
	if not _closing or not _keeps_close or _reader != null or _builder != null:
		_nobody_works = 0
		return
	_nobody_works += 1
	if _nobody_works > 60: _closed_meanwhile()


## However else it is taken away: the threads are waited for.
func _exit_tree() -> void:
	if _reader != null: _reader.wait_to_finish()
	_reader = null
	if _builder != null: _builder.wait_to_finish()
	_builder = null
	_give_back()


func _begin(game: Node) -> void:
	get_tree().root.add_child(game)
	get_tree().current_scene = game


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


static func arrival_id(saved: Dictionary) -> String:
	var id: String = saved.get("place", Maps.DEFAULT)
	return Maps.DEFAULT if Maps.find(id).is_empty() else id


static func arrival_picture(id: String) -> String:
	var path := "res://ui/art/arrival_%s.webp" % id
	return path if ResourceLoader.exists(path) else PICTURE


func _show_cover() -> void:
	_layer.layer = 90
	add_child(_layer)
	_layer.add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = load(arrival_picture(_arrival_id))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Darker at the foot, where the words stand.
	var shade := TextureRect.new()
	var fall := Gradient.new()
	fall.set_color(0, Color(Kit.DARK, .0))
	fall.set_color(1, Color(Kit.DARK, .88))
	var sheet := GradientTexture2D.new()
	sheet.gradient = fall
	sheet.fill_from = Vector2(0, 0)
	sheet.fill_to = Vector2(0, 1)
	shade.texture = sheet
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	_cover.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.anchor_top = .40
	# The same two names as on the title screen that follows.
	var called := _word(Maps.find(_arrival_id).title, 66, Kit.CREAM)
	called.offset_top = -233
	called.offset_bottom = -148
	var game_name := _word("Evening Angler", 22, Kit.GOLD)
	game_name.offset_top = -148
	game_name.offset_bottom = -116
	_doing = _word("", 19, Kit.CREAM_SOFT)
	_stage("낚시 도구를 챙기는 중", 0.0)
	_doing.offset_top = -100
	_doing.offset_bottom = -72
	_share = _word("0%", 19, Kit.CREAM)
	_share.offset_top = -100
	_share.offset_bottom = -72
	_share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line = Kit.bar(3.0)
	_cover.add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_left = 64
	_line.offset_right = -64
	_line.offset_top = -58
	_line.offset_bottom = -55
	_show_share()


func _word(text: String, size: int, color: Color) -> Label:
	var one := Kit.words(Label.new(), size, color)
	one.text = text
	one.add_theme_font_override("font", Kit.FONT)
	_cover.add_child(one)
	one.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	one.offset_left = 64
	one.offset_right = -64
	return one


## The graphics driver prepares every material once for each graphics card, and
## the picture stands still for many of those seconds. The card it was last done
## for is noted down when the game has come up.
const PREPARED := "user://prepared_for.txt"


static func first_time(card: String, noted := PREPARED) -> bool:
	return not FileAccess.file_exists(noted) or FileAccess.get_file_as_string(noted) != card


static func note_prepared(card: String, noted := PREPARED) -> void:
	var file := FileAccess.open(noted, FileAccess.WRITE)
	if file != null: file.store_string(card)


func _stage(words: String, at: float) -> void:
	_doing.text = words + (" · 처음 한 번만 오래 걸려요" if _first else "")
	_goal = at


func _show_share() -> void:
	(_line.get_child(1) as Control).anchor_right = _shown
	_share.text = "%d%%" % roundi(_shown * 100.0)


func _process(delta: float) -> void:
	_close_if_stuck()
	if _closing and _keeps_close and not _close_shown and _doing != null:
		if Time.get_ticks_msec() - _close_started_ms > 300 and (
				(_reader != null and _reader.is_alive()) or (_builder != null and _builder.is_alive())):
			_doing.text = "닫는 중"
			_close_shown = true
	if _line == null: return
	if _reading >= 0.0:
		_reading += delta
		_goal = READ * (1.0 - exp(-_reading / READING))
	if _building >= 0.0:
		_building += delta
		_goal = lerpf(READ, BUILT, 1.0 - exp(-_building / BUILDING))
	_shown = move_toward(lerpf(_shown, _goal, 1.0 - exp(-minf(delta, .05) * 7.0)), _goal, delta * .04)
	_show_share()
