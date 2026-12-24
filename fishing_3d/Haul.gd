extends Node3D
## What comes up that is no fish, seen: under the float while it is wound in,
## out of the water, and held before the eyes until something is done with it.
const Kit := preload("res://ui/Kit.gd")
const Bycatch := preload("res://scripts/fishing/Bycatch.gd")
const HANGS := .22
const UP_S := .55

var game
var thing: Bycatch
var body: Node3D
var card := Control.new()
var _choices: Array = []
var _hover := -1
var _first := false
var _shown := 0.0
var _from := Transform3D.IDENTITY
var _broke := false
var _turn := 0.0
var _dragging := false
## The model while another thread builds it.
var _task := -1
var _making: Array = []
## Models nobody waits for any more, still being built: [task, making].
var _left: Array = []


func setup(lake) -> void:
	game = lake
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(_draw_card)
	card.hide()


## Follows the hook while the rig comes in.
func follow(dt: float) -> void:
	if game.screen == "haul": return
	var f = game.f
	var now: Bycatch = f.clung if f.phase == "retrieve" else null
	if now != thing:
		clear()
		thing = now
		if thing != null:
			# A quarter of a second's work, done aside while it is still deep.
			var one := thing
			_making = [null]
			var into := _making
			_task = WorkerThreadPool.add_task(func() -> void: into[0] = one.build())
			_broke = false
	if body == null and _task >= 0 and WorkerThreadPool.is_task_completed(_task): _made()
	if body == null: return
	var out: float = smoothstep(.72, 1.0, f.brought_in())
	var at: Vector3 = f.bob + Vector3.DOWN * HANGS
	var swell: float = game.w.swell_at(at.x, at.z)
	# Head to the line under water, hanging by the hook once it is out.
	var to_rod: Vector3 = ((game.gear.tip.global_position - at) * Vector3(1, 0, 1)).normalized()
	var way := to_rod.lerp(Vector3.UP, out).normalized()
	var side := way.cross(Vector3.UP if out < .7 else to_rod).normalized()
	body.global_transform = Transform3D(Basis(way, side.cross(way), side).orthonormalized(), at)
	if body.has_method("set_lifted"): body.set_lifted(out > .5)
	if body.has_method("pose"): body.pose(thing.t, .35 + .65 * thing.pulls())
	game.w.pass_water(&"fish", at, at.y - swell, thing.size * .5, dt)
	if not _broke and at.y > swell:
		_broke = true
		game.w.splash_burst(Vector3(at.x, swell, at.z), clampf(.16 + thing.size * .6, .16, .4), .3)


## Until the other thread is done. It may itself be waiting for the renderer to
## take a shader from it, which only this one can let happen.
func _wait() -> void:
	while not WorkerThreadPool.is_task_completed(_task):
		RenderingServer.force_sync()
		OS.delay_msec(1)
	WorkerThreadPool.wait_for_task_completion(_task)


func _made() -> void:
	_wait()
	_task = -1
	body = _making[0]
	_making = []
	if body != null: add_child(body)


## Only at the very end is anything waited for.
func _exit_tree() -> void:
	clear()
	while not _left.is_empty(): _sweep(true)


## Puts away the models that were finished too late.
func _sweep(now := false) -> void:
	for one: Array in _left.duplicate():
		if now:
			_task = one[0]
			_wait()
			_task = -1
		elif not WorkerThreadPool.is_task_completed(one[0]): continue
		else: WorkerThreadPool.wait_for_task_completion(one[0])
		if one[1][0] != null: one[1][0].free()
		_left.erase(one)


## At once: a model still being built is left to itself.
func clear() -> void:
	if _task >= 0:
		_left.append([_task, _making])
		_task = -1
		_making = []
	if is_instance_valid(body): body.queue_free()
	body = null
	thing = null
	_choices = []
	card.hide()


## It is in: brought before the eyes, with what can be done with it.
func show_up(one: Bycatch, first: bool, baits: bool, keeps := true) -> void:
	if _task >= 0: _made()
	if body == null:
		body = one.build()
		add_child(body)
		body.global_position = game.gear.tip.global_position
	thing = one
	_first = first
	_choices = thing.choices(baits, keeps)
	_shown = 0.0
	_turn = 0.0
	_hover = -1
	body.reparent(game.p.eye)
	_from = body.transform
	if body.has_method("set_lifted"): body.set_lifted(false)
	game.gear.rod.hide()
	game.gear.line.hide()
	game.gear.bob.hide()
	game.landing._stand_out(true)
	game.landing._veil.position.z = -1.5
	card.show()


func _process(dt: float) -> void:
	if not _left.is_empty(): _sweep()
	if game == null or game.screen != "haul" or body == null: return
	_shown += dt
	thing.t += dt
	var v := smoothstep(0.0, UP_S, _shown)
	# Small things are held nearer, so that a crab is seen as well as a turtle.
	var far := clampf(thing.size * 3.1, .19, .95)
	var turn := Basis(Vector3.UP, 2.55 + _turn + .10 * sin(_shown * .7)) * Basis(Vector3.BACK, 0.0)
	turn = Basis(Vector3.RIGHT, .34) * turn
	# What is not alive hangs from the hook; a starfish shows its back.
	if not thing.alive(): turn = Basis(Vector3.UP, (PI * .5 if thing.row().model == "Starfish" else .5) + _turn + .12 * sin(_shown * .7)) * Basis(Vector3.BACK, PI * .5)
	var middle := turn * Vector3(-thing.size * (.5 if thing.turtle() else .42), 0, 0)
	var held := Transform3D(turn, Vector3(0, .03 * far, -far) - middle)
	body.transform = _from.interpolate_with(held, v)
	if body.has_method("pose"): body.pose(thing.t, .30 + .4 * thing.pulls())
	card.queue_redraw()


func rect(i: int) -> Rect2:
	return Rect2(card.size.x * .5 - (_choices.size() * 190 - 12) * .5 + i * 190, card.size.y - 104, 178, 62)


func handle(e: InputEvent) -> void:
	if _shown < .25: return
	if e is InputEventKey and e.pressed and not e.echo:
		var i: int = e.physical_keycode - KEY_1
		if i >= 0 and i < _choices.size(): _choose(i)
	elif e is InputEventMouseMotion:
		_hover = -1
		for i in _choices.size():
			if rect(i).has_point(e.position): _hover = i
		if _dragging: _turn += e.relative.x * .008
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.is_canceled():
		_dragging = e.pressed
		if not e.pressed: return
		for i in _choices.size():
			if rect(i).has_point(e.position):
				_choose(i)
				return


func _choose(i: int) -> void:
	_dragging = false
	var what: String = _choices[i][0]
	var one := thing
	game.landing._stand_out(false)
	clear()
	game.haul_done(one, what)


func _draw_card() -> void:
	if thing == null: return
	var x := card.size.x * .5
	_words(x, 82, thing.row().name, 44, Color.WHITE, Kit.BOLD)
	_words(x, 120, "%s  /  %.1f cm" % [thing.weight_text(), thing.size * 100.0], 22, Kit.CREAM)
	if _first: _words(x, 152, "처음 건져 올림", 17, Kit.GOLD, Kit.BOLD)
	for i in _choices.size():
		var box := rect(i)
		card.draw_rect(box, Color(Kit.DARK, .82))
		card.draw_style_box(Kit.skin("leather" if i == _hover else "wood", Color(1.2, 1.2, 1.2) if i == _hover else Color.WHITE), box)
		var extra: String = "  +%d" % int(thing.row().bait) if _choices[i][0] == "bait" else ""
		_words(box.get_center().x, box.get_center().y - 3, _choices[i][1] + extra, 19, Kit.CREAM)
		_words(box.get_center().x, box.get_center().y + 20, "[ %d ]" % (i + 1), 14, Kit.GOLD)


func _words(x: float, y: float, s: String, px: int, col: Color, font: Font = Kit.FONT) -> void:
	var at := Vector2(x - font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * .5, y)
	card.draw_string(font, at + Vector2(0, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Kit.SHADOW)
	card.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
