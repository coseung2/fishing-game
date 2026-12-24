extends Node3D
## What the angler sets out around them: up to three rods and a stool.
##
## One rod is in the hand (Angling and Tackle, as before) or none is. The
## number of the rod in the hand lays it on a stand while its line is out,
## and puts it away when it is not; another number takes that rod up. A rod on
## its stand goes on fishing (LaidCast) and is struck by taking it up. No words
## tell of a bite: the tip nods, and the bell or alarm fitted to that rod sounds
## as well as it can (BiteAlarm). A bite nobody comes for may leave a bare hook
## (LaidCast). Nothing here is saved.
const LaidCast := preload('res://scripts/fishing/LaidCast.gd')
const RodStand := preload('res://assets/RodStand.gd')
const Tackle := preload('res://Tackle.gd')
const BiteAlarm := preload('res://assets/BiteAlarm.gd')
const TackleSounds := preload('res://scripts/audio/TackleSounds.gd')
const SLOTS := 3
## How near a laid rod must be to take it up, and the room between stands (m).
const REACH := 3.4
const APART := .34
const STOOL := 'res://assets/models/folding_wooden_stool.glb'
const STOOL_HIGH := .44

## Everything of a cast that belongs to the rod rather than to the angler.
const OF_THE_ROD := ['phase', 'timer', 'target', 'start', 'bob', 'index', 'power', 'bail_open', 'stance', 'cast_from',
	'cast_depth_m', 'spot_conditions', '_spot_place', '_cast_bait', '_cast_spotted', '_cast_rig', '_managed_cast',
	'_free_bait', '_cast_loadout', 'rig', 'hook_size', 'bait', '_spent', 'minnow_equipped', 'alarm', 'drops', 'gathered', 'story', '_startled', 'coming', 'robbed']

var game
## The slot of the rod in the hand, or -1 with empty hands.
var hand := 0
## By slot: its LaidCast (null for one not taken out yet), its stand with the
## Tackle that draws it, built once and hidden, and the same while it lies out.
var casts := [null, null, null]
var kits := []
var stands := [null, null, null]
var stool: Node3D = null
var _told := [{}, {}, {}]
## The receiver in the pocket.
var _pocket := AudioStreamPlayer.new()
## The last bell or beep, for the tests: [slot, kind].
var rang := []


func setup(owner_game) -> void:
	game = owner_game
	name = 'Camp'
	add_child(_pocket)
	_pocket.volume_db = -16.0
	for slot in SLOTS: kits.append(_kit(slot))


func seated() -> bool:
	return stool != null


func laid(slot: int) -> bool:
	return slot != hand and casts[slot] != null and casts[slot].out()


## 'hand', 'laid', 'far' (laid, out of reach) or 'away', for the hotbar. It
## says nothing of a bite.
func standing(slot: int) -> String:
	if slot == hand: return 'hand'
	if not laid(slot): return 'away'
	return 'laid' if in_reach(slot) else 'far'


func laid_count() -> int:
	var n := 0
	for slot in SLOTS: n += int(laid(slot))
	return n


# --- Putting a rod down and taking one up ------------------------------------------

## What the hands still have to do, first to last: [what, seconds, slot, from].
## The rods have already changed over by then (press); this only shows it, and
## Angling waits for it (hands_full).
var _moves := []
var _moving := 0.0
const LAY_S := .55
const STOW_S := .34
const DRAW_S := .42
const TAKE_S := .52
## Out of sight below: where a rod goes that is put away.
const STOWED := Vector3(-.03, -.78, .06)
const STOWED_TURN := Vector3(-1.10, .22, 0)


func _show_moves(moves: Array) -> void:
	if DisplayServer.get_name() == "headless": return
	_moves = moves
	_moving = 0.0
	game.f.hands_full = 0.0
	for move: Array in moves: game.f.hands_full += move[1]


## After Tackle has posed the rod in the hand for this step.
func show_hands(dt: float) -> void:
	if _moves.is_empty(): return
	var rod: Node3D = game.gear.rod
	var eye: Node3D = rod.get_parent()
	var home := Transform3D(Basis.from_euler(Tackle.HOME_TURN), Tackle.ROD_HOME)
	var away := Transform3D(Basis.from_euler(STOWED_TURN), STOWED)
	var move: Array = _moves[0]
	# A rod to be taken up stands there until a hand is free for it.
	if _moves[-1][0] == "take": kits[_moves[-1][2]].visible = move[0] != "take"
	_moving += dt
	var u := smoothstep(0.0, 1.0, clampf(_moving / move[1], 0.0, 1.0))
	rod.visible = true
	match move[0]:
		"lay":
			var there: Node3D = kits[move[2]].get_meta("gear").rod
			there.visible = _moving >= move[1]
			rod.transform = home.interpolate_with(eye.global_transform.affine_inverse() * there.global_transform, u)
			# The stand stays; the rod comes down onto it from above.
			rod.position.y += .10 * sin(PI * u)
		"take": rod.transform = (eye.global_transform.affine_inverse() * (move[3] as Transform3D)).interpolate_with(home, u)
		"stow": rod.transform = home.interpolate_with(away, u)
		"draw": rod.transform = away.interpolate_with(home, u)
	if _moving < move[1]: return
	_moves.pop_front()
	_moving = 0.0
	if _moves.is_empty(): game.show_rod()


## Something else has begun: the rods are where they belong.
func settle_hands() -> void:
	for move: Array in _moves:
		if move[0] == "lay": kits[move[2]].get_meta("gear").rod.visible = true
		if move[0] == "take": kits[move[2]].visible = false
	_moves = []
	game.f.hands_full = 0.0


## The number key of a rod.
func press(slot: int) -> void:
	var f = game.f
	if f.hands_full > 0.0: return
	if f.phase in ['charge', 'flight', 'retrieve', 'fight', 'land']: return
	# A lure is worked by hand: it comes in before the rod is put down.
	if f.spin != null: f.cancel()
	if slot != hand and laid(slot) and not in_reach(slot): return
	var moves := []
	if hand >= 0:
		if f.phase in ['wait', 'bite']:
			if not _lay(hand): return
			moves.append(["lay", LAY_S, hand])
		else:
			casts[hand] = LaidCast.of(_kept())
			moves.append(["stow", STOW_S])
		var was := hand
		hand = -1
		if was == slot:
			_rest_hands()
			_show_moves(moves)
			return
	if laid(slot): moves.append(["take", TAKE_S, slot, stands[slot].get_meta("gear").rod.global_transform])
	else: moves.append(["draw", DRAW_S])
	_take(slot)
	_show_moves(moves)


func _kept() -> Dictionary:
	var kept := {}
	for key in OF_THE_ROD: kept[key] = game.f.get(key)
	return kept


## The hands are free: Angling idles with nothing out.
func _rest_hands() -> void:
	game.f.cancel()
	game.f.bail_open = false
	game.show_rod()


func _take(slot: int) -> void:
	var f = game.f
	var cast = casts[slot]
	f.cancel()
	hand = slot
	if cast != null:
		var kept: Dictionary = cast.give()
		for key in OF_THE_ROD: f.set(key, kept[key])
		if cast.out():
			# It is fished from here now, not from where it was thrown.
			f.stance = game.p.position
			f.cast_from = game.p.eye.global_position
			f.start = f.cast_from
			# Taken up on a bite, there is a whole moment left to strike it.
			if f.phase == 'bite': f.timer = 0.0
	else: f.bail_open = false
	casts[slot] = null
	_clear(slot)
	game.show_rod()
	game.play_tackle(TackleSounds.SWITCH)


func in_reach(slot: int) -> bool:
	var d: Vector3 = stands[slot].global_position - game.p.global_position
	return Vector2(d.x, d.z).length() <= REACH


## The boat carried the deck round the sea's origin by `turn` and shifted the
## sea past it by `shift`: a stand turns with the deck, while the float of a
## line still out lies in the sea and shifts with it.
func carried(turn: float, shift: Vector2) -> void:
	var b := Basis(Vector3.UP, turn)
	var d := Vector3(-shift.x, 0.0, -shift.y)
	for slot in SLOTS:
		var stand: Node3D = stands[slot]
		if stand != null and turn != 0.0:
			stand.global_transform = Transform3D(b * stand.global_basis, b * stand.global_position)
		var cast = casts[slot]
		if cast != null and cast.out() and shift != Vector2.ZERO:
			cast.target += d
			cast.start += d
			cast.bob += d
			for key in ['target', 'start', 'bob']:
				if cast.kept.has(key): cast.kept[key] = cast.kept[key] + d


func _lay(slot: int) -> bool:
	var cast = LaidCast.of(_kept())
	var at = _place_for(slot, cast.target)
	if at == null:
		game.notify('여기는 낚싯대를 내려놓을 자리가 없어요')
		return false
	# In the hand a bite is short; on the stand the whole of it starts again.
	if cast.phase == 'bite': cast.timer = 0.0
	casts[slot] = cast
	var stand: Node3D = kits[slot]
	stand.global_transform = at
	stand.visible = true
	stands[slot] = stand
	var gear = stand.get_meta('gear')
	gear.world = game.w
	gear.update_gear(cast, 0.0)
	var kind: String = cast.kept.alarm
	stand.get_meta('bell').visible = kind == BiteAlarm.BELL
	stand.get_meta('alarm').visible = kind in [BiteAlarm.ALARM, BiteAlarm.WIRELESS]
	stand.get_meta('alarm').get_meta('aerial').visible = kind == BiteAlarm.WIRELESS
	_told[slot] = {'pulling': false, 'line': 0.0, 'lamp': 0.0}
	game.play_tackle(TackleSounds.SWITCH)
	return true


## A rod on its stand, made ahead so that laying one down costs nothing.
func _kit(slot: int) -> Node3D:
	var stand := Node3D.new()
	stand.name = 'Laid%d' % (slot + 1)
	stand.visible = false
	add_child(stand)
	stand.add_child(RodStand.build())
	var held := Node3D.new()
	stand.add_child(held)
	held.transform = RodStand.seat() * Transform3D(Basis.from_euler(Tackle.HOME_TURN), Tackle.ROD_HOME).affine_inverse()
	var gear := Tackle.new()
	gear.name = 'Tackle'
	stand.add_child(gear)
	gear.setup(game.w, held, true)
	var bell := RodStand.bell()
	gear.tip.add_child(bell)
	var alarm := BiteAlarm.build(slot)
	stand.add_child(alarm)
	alarm.position = RodStand.seat() * Vector3(0, -RodStand.BLANK, RodStand.FORK_AT)
	var bell_sound := AudioStreamPlayer3D.new()
	bell_sound.unit_size = 2.6
	bell_sound.max_distance = 16.0
	bell.add_child(bell_sound)
	var beeper := AudioStreamPlayer3D.new()
	beeper.unit_size = 6.0
	beeper.max_distance = 45.0
	alarm.add_child(beeper)
	stand.set_meta('gear', gear)
	stand.set_meta('bell', bell)
	stand.set_meta('alarm', alarm)
	stand.set_meta('bell_sound', bell_sound)
	stand.set_meta('beeper', beeper)
	return stand


## Firm ground in front of the angler, a little to the slot's own side and
## clear of the other stands; null where there is none.
func _place_for(slot: int, target: Vector3) -> Variant:
	var p = game.p
	var way: Vector3 = (target - p.global_position) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > .1 else -p.global_basis.z
	var side := way.cross(Vector3.UP)
	for ahead in [.62, .38, .15, -.1]:
		for across in [(slot - 1) * .46, (slot - 1) * .46 + .4, (slot - 1) * .46 - .4, .75, -.75, 1.1, -1.1]:
			var at: Vector3 = p.global_position + way * ahead + side * across
			if not _clear_of_others(at): continue
			var front = _ground(at + way * .62)
			var back = _ground(at)
			if front == null or back == null or absf(front - back) > .16: continue
			if absf(back - p.global_position.y) > .5: continue
			# Lean with the ground, so both feet stand on it.
			var along: Vector3 = (way * .62 + Vector3.UP * (front - back)).normalized()
			var right := along.cross(Vector3.UP).normalized()
			return Transform3D(Basis(right, right.cross(along), -along), Vector3(at.x, back, at.z))
	return null


func _clear_of_others(at: Vector3) -> bool:
	for stand in stands:
		if stand != null and Vector2(at.x - stand.global_position.x, at.z - stand.global_position.z).length() < APART: return false
	return true


## The height of dry, near level footing under a point, or null.
func _ground(at: Vector3) -> Variant:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .8, at + Vector3.DOWN * .8)
	ray.exclude = [game.p.get_rid()]
	var hit: Dictionary = game.p.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < .8 or hit.position.y < .06: return null
	return hit.position.y


func _clear(slot: int) -> void:
	if stands[slot] != null: stands[slot].visible = false
	stands[slot] = null


## Every line in and every rod back, as for leaving. Rigs stay on the rods.
func gather() -> int:
	var n := laid_count()
	for slot in SLOTS:
		if slot != hand and casts[slot] != null:
			# Bait still on the hook comes home with it, once.
			var kept: Dictionary = casts[slot].kept
			if game.f.purse != null and str(kept.get('_spent', '')) != '' and not kept.get('robbed', false): game.f.purse.give_back(kept._spent)
			kept['_spent'] = ''
			casts[slot].phase = 'idle'
			casts[slot].bail_open = false
		_clear(slot)
	return n


func tick(dt: float) -> void:
	for slot in SLOTS:
		if not laid(slot): continue
		var cast = casts[slot]
		if cast.tick(dt): game.w.splash_burst(Vector3(cast.bob.x, game.w.swell_at(cast.bob.x, cast.bob.z), cast.bob.z), .18, .3)
		var tug: float = cast.tug()
		var gear = stands[slot].get_meta('gear')
		gear.light_up(game.chemlight())
		gear.update_gear(cast, dt)
		_tell(slot, tug, dt)


## What the fitted thing makes of the pull, and no more than that.
func _tell(slot: int, tug: float, dt: float) -> void:
	var stand: Node3D = stands[slot]
	var told: Dictionary = _told[slot]
	match casts[slot].kept.alarm:
		BiteAlarm.BELL:
			if tug > .25 and not told.pulling: _sound(stand.get_meta('bell_sound'), TackleSounds.BELL, slot, linear_to_db(tug))
			told.pulling = tug > (.12 if told.pulling else .25)
		BiteAlarm.ALARM, BiteAlarm.WIRELESS:
			# Line falling back over the wheel turns it too, only slower.
			told.line += (tug + (.16 if casts[slot].drops and casts[slot].phase == 'bite' else 0.0)) * dt * .62
			if told.line >= BiteAlarm.PER_BEEP:
				told.line = 0.0
				told.lamp = BiteAlarm.LIT
				_sound(stand.get_meta('beeper'), TackleSounds.BEEP, slot, -4.0)
				if casts[slot].kept.alarm == BiteAlarm.WIRELESS and not in_reach(slot): _sound(_pocket, TackleSounds.BEEP, slot, -16.0)
			told.lamp = maxf(0.0, told.lamp - dt)
			BiteAlarm.light(stand.get_meta('alarm'), clampf(told.lamp * 3.0, 0.0, 1.0))


func _sound(player, kind: StringName, slot: int, loud: float) -> void:
	rang = [slot, kind]
	if not game.audible: return
	player.stream = game.tackle_clip(kind)
	player.pitch_scale = BiteAlarm.NOTES[slot]
	player.volume_db = loud
	player.play()


## The bell or alarm for the rod in the hand is picked on the tackle page.
func refit() -> void:
	if hand < 0 or game.f.phase not in ['idle', 'wait']: return
	game.open_gear(&"alarm")


# --- The stool -----------------------------------------------------------------

func sit() -> void:
	if seated():
		stand_up()
		return
	var f = game.f
	if f.phase in ['charge', 'flight', 'fight', 'land']: return
	var under = _ground(game.p.global_position)
	if under == null or not game.p.is_on_floor():
		game.notify('여기는 의자를 놓을 자리가 아니에요')
		return
	stool = _stool()
	add_child(stool)
	stool.global_position = Vector3(game.p.global_position.x, under, game.p.global_position.z)
	stool.rotation.y = game.p.rotation.y
	game.p.seated = true
	game.play_tackle(TackleSounds.SWITCH)


func stand_up() -> void:
	if stool != null: stool.queue_free()
	stool = null
	game.p.seated = false


static func _stool() -> Node3D:
	var holder := Node3D.new()
	holder.name = 'Stool'
	var model: Node3D = load(STOOL).instantiate()
	holder.add_child(model)
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children('*', 'MeshInstance3D', true, false):
		var within := Transform3D.IDENTITY
		var node: Node = mesh
		while node != holder:
			within = (node as Node3D).transform * within
			node = node.get_parent()
		var b: AABB = within * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var size := STOOL_HIGH / maxf(.01, box.size.y)
	model.scale *= size
	model.position = (model.position - Vector3(box.get_center().x, box.position.y, box.get_center().z)) * size
	return holder
