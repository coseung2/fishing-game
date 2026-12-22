extends Node
## The first scene: shows the reservoir's picture while the game is read and
## its first place built behind it, then lets the live view through. The
## picture is the title's own view, so it simply comes alive.
## Without Forward+ (headless runs) the game starts at once.

const Fidelity := preload("res://maps/Fidelity.gd")
const GAME := "res://Lake.tscn"
const PICTURE := "res://ui/art/arrival_sanbit_reservoir.webp"
const SETTLE := 10 # Frames for the first pipelines, under the picture.
const FADE := 0.7

var _layer := CanvasLayer.new()
var _cover := Control.new()
var _float := TextureRect.new()
var _clock := 0.0


func _ready() -> void:
	if not Fidelity.photoreal():
		_begin.call_deferred(load(GAME).instantiate())
		return
	_show_cover()
	await _frames(2)
	ResourceLoader.load_threaded_request(GAME)
	while ResourceLoader.load_threaded_get_status(GAME) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var game: Node = (ResourceLoader.load_threaded_get(GAME) as PackedScene).instantiate()
	await _frames(1)
	# Its own stream of chance: the shared one is not this thread's alone.
	game.w.enable_private_construction_rng()
	var work := Thread.new()
	work.start(game.w.make)
	while work.is_alive():
		await get_tree().process_frame
	work.wait_to_finish()
	_begin(game)
	await _frames(SETTLE)
	await game.aquarium.rehearse()
	game.p.eye.current = game.screen != 'tank'
	await _frames(2)
	var fade := create_tween()
	fade.tween_property(_cover, "modulate:a", 0.0, FADE)
	await fade.finished
	_layer.queue_free()
	set_process(false)


func _begin(game: Node) -> void:
	get_tree().root.add_child(game)
	get_tree().current_scene = game


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _show_cover() -> void:
	_layer.layer = 90
	add_child(_layer)
	_layer.add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = load(PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A float on the water keeps moving while the place is built.
	_float.texture = load("res://ui/art/icon_float.png")
	_float.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_float.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_float.custom_minimum_size = Vector2(56, 56)
	_float.pivot_offset = Vector2(28, 40)
	_cover.add_child(_float)
	_float.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)


func _process(delta: float) -> void:
	_clock += delta
	if not is_instance_valid(_float): return
	_float.position = _cover.size - Vector2(104, 104 + 5.0 * sin(_clock * 2.4))
	_float.rotation = 0.12 * sin(_clock * 1.7)
