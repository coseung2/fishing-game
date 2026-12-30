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
const TipBite := preload('res://scripts/fishing/TipBite.gd')
const Troll := preload('res://scripts/fishing/Troll.gd')
const BiteModel := preload('res://scripts/fishing/BiteModel.gd')
const Rigs := preload('res://scripts/fishing/Rigs.gd')
const RodStand := preload('res://assets/RodStand.gd')
const Tackle := preload('res://Tackle.gd')
const BiteAlarm := preload('res://assets/BiteAlarm.gd')
const TackleSounds := preload('res://scripts/audio/TackleSounds.gd')
const SLOTS := 3
## How near a laid rod must be to take it up, and the room between stands (m).
const REACH := 3.4
const APART := .34
## A committed pull rings repeatedly rather than depending on oscillation.
const WEIGHT_BELL_INTERVAL := .42
## A touch rings it lightly, yet over the wind and the birds. A fish that comes
## in with the weight shakes it once and leaves it still, the line hanging.
const KNOCK_DB := -8.0
const SHAKEN_DB := -5.0
const STOOL := 'res://assets/models/folding_wooden_stool.glb'
const STOOL_HIGH := .44

## Everything of a cast that belongs to the rod rather than to the angler.
const OF_THE_ROD := ['phase', 'timer', 'target', 'start', 'bob', 'index', 'power', 'bail_open', 'stance', 'cast_from',
	'cast_depth_m', 'spot_conditions', '_spot_place', '_cast_bait', '_cast_spotted', '_cast_rig', '_managed_cast',
	'_free_bait', '_cast_loadout', '_cast_gear_stages', '_cast_rated_drag', 'rig', 'hook_size', 'bait', '_spent', 'minnow_equipped', 'alarm', 'drops', 'taken_up', 'sunk', 'gathered', 'chum_read', 'story', '_startled', 'coming', 'robbed', 'troll_boil', 'held_from', 'held_for', 'held_own', 'loose_line']

var game
## The slot of the rod in the hand, or -1 with empty hands.
var hand := 0
## By slot: its LaidCast (null for one not taken out yet), its stand with the
## Tackle that draws it, built once and hidden, and the same while it lies out.
var casts := [null, null, null]
var kits := []
var stands := [null, null, null]
## By slot: its Troll while a lure rod rides the stern holder (null otherwise).
var trolls := [null, null, null]
# Separate per-slot mount and actual-take provenance. Neither is a generic
# rod property: a pre-existing held bite put on the stern cannot mint one.
var _troll_mounts: Array[Dictionary] = [{}, {}, {}]
var _troll_bites: Array[Dictionary] = [{}, {}, {}]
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
## says nothing of a bite. A rod trolling from the stern holder is always
## taken straight from the helm, so its number stays on the hotbar there too.
func standing(slot: int) -> String:
	if slot == hand: return 'hand'
	if not laid(slot): return 'away'
	return 'laid' if in_reach(slot) or trolls[slot] != null else 'far'


## True while a rod trolling from the stern holder has a fish on it (the
## hotbar shakes and brightens its number; nothing is written).
func trolling_bite(slot: int) -> bool:
	return slot >= 0 and slot < SLOTS and trolls[slot] != null and casts[slot] != null and casts[slot].phase == 'bite'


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
## Without a screen the rods change over at once.
var shows_moves := DisplayServer.get_name() != "headless"
const LAY_S := .55
const STOW_S := .34
const DRAW_S := .42
const TAKE_S := .52
## Out of sight below: where a rod goes that is put away.
const STOWED := Vector3(-.03, -.78, .06)
const STOWED_TURN := Vector3(-1.10, .22, 0)


func _show_moves(moves: Array) -> void:
	if not shows_moves: return
	_moves = moves
	_moving = 0.0
	game.f.hands_full = 0.0
	for move: Array in moves: game.f.hands_full += move[1]
	# At once as it begins: not one picture of the rod already on its stand.
	show_hands(0.0)
	game.gear.update_gear(game.f, 0.0)
	if moves[0][0] == "lay": kits[moves[0][2]].get_meta("gear").update_gear(casts[moves[0][2]], 0.0)
	show_waiting(0.0)


## Before Tackle draws this step: it draws each rod's line from where that rod
## is on its way, so that the two are never apart.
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
			# The very rod its line hangs from is carried over; of the one in the
			# hand only the hands are seen, and they go with it.
			var gear = kits[move[2]].get_meta("gear")
			var seat: Transform3D = gear.rod.get_parent().global_transform * home
			rod.transform = home.interpolate_with(eye.global_transform.affine_inverse() * seat, u)
			# The stand stays; the rod comes down onto it from above.
			rod.position.y += .10 * sin(PI * u)
			game.gear.show_hands_only(true)
			gear.carried = gear.rod.get_parent().global_transform.affine_inverse() * rod.global_transform
		"take": rod.transform = (eye.global_transform.affine_inverse() * (move[3] as Transform3D)).interpolate_with(home, u)
		"stow": rod.transform = home.interpolate_with(away, u)
		"draw": rod.transform = away.interpolate_with(home, u)
	game.gear.carried = rod.transform
	if _moving < move[1]: return
	_put_down(move)
	_moves.pop_front()
	_moving = 0.0
	if _moves.is_empty(): game.show_rod()
	else: show_hands(0.0) # The next begins in this very picture.


## A move is over: the rod it was about is where it belongs.
func _put_down(move: Array) -> void:
	game.gear.carried = null
	if move[0] != "lay": return
	kits[move[2]].get_meta("gear").carried = null
	game.gear.show_hands_only(false)


## A rod to be taken up keeps its line until the hand is free for it: Angling has
## that cast already, and it is still drawn from the stand.
func show_waiting(dt: float) -> void:
	if _moves.is_empty() or _moves[-1][0] != "take" or _moves[0][0] == "take": return
	kits[_moves[-1][2]].get_meta("gear").update_gear(game.f, dt)
	game.gear.hide_line()


## Something else has begun: the rods are where they belong.
func settle_hands() -> void:
	for move: Array in _moves:
		_put_down(move)
		if move[0] == "take": kits[move[2]].visible = false
	_moves = []
	game.f.hands_full = 0.0


## The number key of a rod.
func press(slot: int) -> void:
	var f = game.f
	if f.hands_full > 0.0: return
	if f.phase in ['charge', 'flight', 'retrieve', 'fight', 'land']: return
	# A lure rod on the open sea goes in the stern holder to troll (Troll):
	# the line pays out astern once she drives. Any other lure is worked by hand.
	var trolling := hand >= 0 and _troll_ready()
	if f.spin != null and not trolling: f.cancel()
	# A rod on the stern holder is taken from the helm itself: _take lowers
	# the angler to the deck. Only rods on ordinary stands need reach.
	if slot != hand and laid(slot) and trolls[slot] == null and not in_reach(slot): return
	var moves := []
	if hand >= 0:
		if trolling or f.phase in ['wait', 'bite']:
			if not _lay(hand, trolling): return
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


## Another water has its own baits (Baits.at_place): every rod put away keeps
## the one it had, if it is had there.
func learn_baits(list: Array) -> void:
	if game == null: return # The first place, before there are rods.
	for cast in casts:
		if cast != null: cast.kept.bait = game.f.Baits.kept(game.f.baits, cast.kept.bait, list)
	game.f.learn_baits(list)


## The hands are free: Angling idles with nothing out.
func _rest_hands() -> void:
	game.f.cancel()
	game.f.taken_up = 0.0
	game.f.bail_open = false
	game.show_rod()


func _take(slot: int) -> void:
	var f = game.f
	var cast = casts[slot]
	var tr = trolls[slot]
	var handoff:=_troll_pickup(slot,cast,tr)
	f.cancel()
	hand = slot
	if tr == null and cast != null and cast.out():
		# In the hand it goes on as it was on the stand.
		var stood = kits[slot].get_meta('gear')
		game.gear.nod = stood.nod
		game.gear.slack = stood.slack
	if tr != null:
		# A rod from the stern holder: she drops to a slow way and the angler
		# comes down from the helm to fight it as ever.
		if game.w.has_method('helm_calm'): game.w.helm_calm()
		if game.has_method('leave_helm'): game.leave_helm()
	if cast != null:
		var kept: Dictionary = cast.give()
		for key in OF_THE_ROD: f.set(key, kept[key])
		if cast.out():
			# Schools can move while the selected fish and bite clock stay with the rod.
			f._read_schools(game.w, f.target)
			# It is fished from here now, not from where it was thrown.
			f.stance = game.p.position
			f.cast_from = game.p.eye.global_position
			f.start = f.cast_from
			# Taken up on a bite, there is a whole moment left to strike it.
			# One that has hooked itself is on it, however long ago.
			if f.phase == 'bite' and f.held_from < 0.0: f.timer = 0.0
		if tr != null:
			f._tug_cast_m = Vector2(f.target.x - game.p.position.x, f.target.z - game.p.position.z).length()
			# Taken up off a fish, the trailing line comes in to the hand.
			if f.phase != 'bite': f.cancel()
			elif not handoff.is_empty(): f._accept_troll_handoff(handoff,game.w)
	else:
		f.bail_open = false
		f.taken_up = 0.0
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
		# A trolling lure lies in the sea's own coordinates and its rod is set
		# each step by Camp.tick, not shifted as a float on the deck would be.
		if cast != null and cast.out() and shift != Vector2.ZERO and trolls[slot] == null:
			cast.target += d
			cast.start += d
			cast.bob += d
			for key in ['target', 'start', 'bob']:
				if cast.kept.has(key): cast.kept[key] = cast.kept[key] + d


## Whether a rod in the hand can go into the stern holder to troll: on the
## open sea, a lure rig that flies as a lure, not in the middle of a cast.
func _troll_ready() -> bool:
	if not game.w.has_method('troll_holder'): return false
	if game.f.phase not in ['idle', 'wait', 'bite']: return false
	return game.f.rig == 'lure' and game.f.casts_lure()


func _lay(slot: int, troll := false) -> bool:
	# Starting a stern-holder cast has the same broken-tackle gate as a
	# physical cast. Refuse before moving the hand, stand or held bite.
	if troll and hand>=0 and hand<SLOTS:
		var failed:String=game.f.equipment.broken(hand)
		if not failed.is_empty():
			game.f.notice.emit(failed+' 교체 필요 · U 장비')
			return false
	# Relaying or a failed lay must not leave a native take in the hand.
	game.f._clear_troll_handoff()
	_troll_mounts[slot]={}
	_troll_bites[slot]={}
	var had_lure: bool = game.f.phase in ['wait', 'bite'] and game.f.spin != null
	var cast = LaidCast.of(_kept())
	var at
	if troll:
		_troll_mounts[slot]=game.f._troll_mount_snapshot()
		# In the stern holder the lure trails the boat (Troll), not a float on
		# a spot: its phase is wait, and a bite stays on if one was on.
		var biting: bool = cast.phase == 'bite'
		cast.phase = 'bite' if biting else 'wait'
		cast.timer = 0.0
		cast.drops = false
		cast.dragged = true
		for key in ['phase', 'timer', 'drops']:
			cast.kept[key] = cast.get(key)
		cast.kept['story'] = null
		# Mounted from the hand before any cast, it is fished as a lure.
		cast.kept['rig'] = 'lure'
		cast.kept['_cast_rig'] = 'lure'
		cast.kept['_cast_bait'] = 'lure'
		var tr = Troll.new()
		tr.begin(game.w.boat_at(), game.w.boat_forward())
		if had_lure:
			tr.place(Vector2(cast.bob.x, cast.bob.z) + game.w.helm.pos, game.w.boat_at(), game.w.boat_forward())
		_sync_troll(cast, tr)
		trolls[slot] = tr
		at = game.w.troll_holder(slot)
	else:
		at = _place_for(slot, cast.target)
		if at == null:
			game.notify('여기는 낚싯대를 내려놓을 자리가 없어요')
			return false
		# In the hand a bite is short; on the stand the whole of it starts again.
		# One that has hooked itself is on it as before, however long ago.
		if cast.phase == 'bite' and not cast.on_the_hook(): cast.timer = 0.0
	casts[slot] = cast
	var stand: Node3D = kits[slot]
	stand.global_transform = at
	stand.visible = true
	stands[slot] = stand
	var gear = stand.get_meta('gear')
	gear.world = game.w
	# It goes on as it was in the hand: as far bent, and its line as slack.
	if not troll:
		gear.nod = game.gear.nod
		gear.slack = game.gear.slack
	gear.update_gear(cast, 0.0)
	var kind: String = cast.kept.alarm
	stand.get_meta('bell').visible = kind == BiteAlarm.BELL
	stand.get_meta('alarm').visible = kind in [BiteAlarm.ALARM, BiteAlarm.WIRELESS]
	stand.get_meta('alarm').get_meta('aerial').visible = kind == BiteAlarm.WIRELESS
	_told[slot] = {'pulling': false, 'line': 0.0, 'lamp': 0.0, 'brightness': -1.0}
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
	var drag_sound := AudioStreamPlayer3D.new()
	drag_sound.unit_size = 3.0
	drag_sound.max_distance = 26.0
	stand.add_child(drag_sound)
	stand.set_meta('gear', gear)
	stand.set_meta('bell', bell)
	stand.set_meta('alarm', alarm)
	stand.set_meta('bell_sound', bell_sound)
	stand.set_meta('beeper', beeper)
	stand.set_meta('drag_sound', drag_sound)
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
	trolls[slot] = null
	_troll_mounts[slot]={}
	_troll_bites[slot]={}


## Every line in and every rod back, as for leaving. Rigs stay on the rods.
func gather() -> int:
	game.f._clear_troll_handoff()
	var n := laid_count()
	for slot in SLOTS:
		if slot != hand and casts[slot] != null:
			# Bait still on the hook comes home with it, once.
			var kept: Dictionary = casts[slot].kept
			if game.f.purse != null and str(kept.get('_spent', '')) != '' and not kept.get('robbed', false): game.f.purse.give_back(kept._spent)
			kept['_spent'] = ''
			kept['spot_conditions'] = {}
			casts[slot].phase = 'idle'
			casts[slot].bail_open = false
		_clear(slot)
	return n


func tick(dt: float) -> void:
	for slot in SLOTS:
		if not laid(slot): continue
		var cast = casts[slot]
		if trolls[slot] != null:
			_troll_tick(slot, dt)
		elif cast.tick(dt) and not cast.bottom_weight(): game.w.splash_burst(Vector3(cast.bob.x, game.w.swell_at(cast.bob.x, cast.bob.z), cast.bob.z), .18, .3)
		var tug: float = cast.tug()
		var gear = stands[slot].get_meta('gear')
		gear.light_up(game.chemlight())
		gear.update_gear(cast, dt)
		# A trolling take bends the rod on its stand and rings its fitted bell
		# or alarm (when sound is on), as any laid rod does.
		_tell(slot, tug, dt)


## Puts a trolling lure's mark into the world: the sea shifts past the boat,
## so its place in the sea is its place in the world plus her own.
func _sync_troll(cast, tr) -> void:
	var off: Vector2 = game.w.helm.pos
	var at := Vector3(tr.at.x - off.x, 0.0, tr.at.y - off.y)
	cast.target = at
	cast.bob = at
	# A metre ahead of the lure, so target - start is the way the lure trails.
	var fwd: Vector2 = game.w.boat_forward()
	cast.start = at + Vector3(fwd.x, 0.0, fwd.y)
	for key in ['target', 'start', 'bob']:
		cast.kept[key] = cast.get(key)


## One step of a rod trolling from the stern holder: the lure pays out astern,
## crossing a school's middle puts it down early, and the take comes by the
## speed window, the depth and the boil near by (Troll).
func _troll_tick(slot: int, dt: float) -> void:
	var w = game.w
	var cast = casts[slot]
	var tr: Troll = trolls[slot]
	var knots: float = w.boat_knots()
	var boat: Vector2 = w.boat_at()
	tr.step(dt, boat, w.boat_forward(), knots)
	var sea: Dictionary = {} if game.f.boils == null else game.f.boils.now
	if cast.phase == 'wait':
		_troll_bites[slot]={}
		var cut: float = tr.cross(dt, boat, sea)
		if cut > 0.0 and game.f.boils != null: game.f.boils.spooked(cut)
		if tr.rng.randf() < Troll.take_rate(knots, boat, sea) * dt:
			_troll_bite(slot)
	elif cast.phase == 'bite':
		cast.timer += dt
		var told: Dictionary = _told[slot]
		told['drag'] = float(told.get('drag', 0.0)) + dt
		while float(told['drag']) >= .11:
			told['drag'] = float(told['drag']) - .11
			_sound(stands[slot].get_meta('drag_sound'), TackleSounds.DRAG, slot, -6.0)
		if cast.timer > Troll.HOLDS:
			_troll_bites[slot]={}
			# Late: it has shaken the lure and gone; the lure trails on.
			cast.phase = 'wait'
			cast.timer = 0.0
			cast.drops = false
			cast.kept['phase'] = 'wait'
			cast.kept['drops'] = false
			told['drag'] = 0.0
	_sync_troll(cast, tr)
	# The lure and line drawn through the surface leave their wake on the live
	# water grid, in world coordinates (the lure's mark is already world-space).
	if w.has_method('pass_water'):
		w.pass_water(StringName('troll%d' % slot), Vector3(cast.bob.x, 0.0, cast.bob.z), 0.0, .10, dt)


## A fish takes the trolling lure: one of the hunters of Troll.SPECIES by the
## place's weights and the hour, weather, tide and the water the lure passes
## (Boils: the great-flock rule rides along); the rod bends and the drag
## answers. False when none can be drawn.
func _troll_bite(slot: int) -> bool:
	if slot<0 or slot>=SLOTS: return false
	var cast = casts[slot]
	var tr = trolls[slot]
	if cast == null or tr == null or cast.phase != 'wait': return false
	_troll_bites[slot]={}
	var sea: Dictionary = troll_boil(slot)
	var selected:Dictionary={}
	var idx: int = tr.pick(_troll_odds(slot, sea, selected))
	if idx < 0: return false
	cast.kept['index'] = idx
	cast.kept['troll_boil'] = sea
	_mint_troll_bite(slot,idx,cast,tr,sea,selected)
	cast.phase = 'bite'
	cast.timer = 0.0
	cast.drops = false
	cast.kept['phase'] = 'bite'
	cast.kept['timer'] = 0.0
	cast.kept['drops'] = false
	_told[slot]['drag'] = 0.0
	_sound(stands[slot].get_meta('drag_sound'), TackleSounds.DRAG, slot, -6.0)
	return true


# The lure is in absolute sea coordinates, but height() is queried with
# the same local position as _sync_troll and the real cast path.
func _troll_water(tr)->Dictionary:
	var w=game.w
	if w==null or str(w.get('place_id'))!='open_sea' or not tr.at.is_finite() or not is_finite(tr.depth):
		return {}
	var local:Vector2=tr.at-w.helm.pos
	# The seabed can be wet underneath a hull or island; only an open
	# surface point can supply native trolling provenance.
	if not local.is_finite() or not w.has_method('cast_blocked') or w.cast_blocked(Vector3(local.x,0.0,local.y)): return {}
	var water_depth:float=-w.height(local.x,local.y)
	if not is_finite(water_depth) or tr.depth<=0.0 or water_depth<=tr.depth: return {}
	return {'sea_at':tr.at,'lure_depth_m':tr.depth,'water_depth_m':water_depth}

func _mint_troll_bite(slot:int,idx:int,cast,tr,sea:Dictionary,selected:Dictionary)->void:
	var f=game.f
	var snapshot:Dictionary=_troll_mounts[slot]
	if not f._troll_snapshot_valid(snapshot) or idx<0 or idx>=f.catalog.size() or not f.catalog[idx] is Dictionary: return
	var species:=str(f.catalog[idx].get('species_id',''))
	if species not in f.TROLL_NATIVE_SPECIES: return
	var water:=_troll_water(tr)
	if water.is_empty(): return
	var proof:=snapshot.duplicate(true)
	proof.merge({'slot':slot,'index':idx,'species_id':species,'place_id':'open_sea','world_id':game.w.get_instance_id(),
		'cast_id':cast.get_instance_id(),'troll_id':tr.get_instance_id(),'bite_sea_at':water.sea_at,
		'bite_lure_depth_m':water.lure_depth_m,'bite_water_depth_m':water.water_depth_m,'bite_boil':sea.duplicate(true),'bite_conditions':selected.duplicate(true)})
	_troll_bites[slot]=proof

func _troll_pickup(slot:int,cast,tr)->Dictionary:
	var proof:Dictionary=_troll_bites[slot]
	_troll_bites[slot]={}
	if proof.is_empty() or cast==null or tr==null or cast.phase!='bite' or cast.timer>Troll.HOLDS:
		return {}
	if cast.get_instance_id()!=proof.cast_id or tr.get_instance_id()!=proof.troll_id or cast.kept.index!=proof.index or game.w.get_instance_id()!=proof.world_id:
		return {}
	var water:=_troll_water(tr)
	if water.is_empty(): return {}
	# The normal troll tick has already placed the fish. Do not resync a
	# Classic cast as a side-effect of collecting metadata. If these frames
	# disagree, leave the original pickup alone and grant no native proof.
	var sea:Vector2=game.w.sea_at(cast.target.x,cast.target.z)
	if not sea.is_finite() or sea.distance_to(water.sea_at)>.10: return {}
	var result:=proof.duplicate(true)
	result.merge(water)
	return result


## What the water under this rod's trailing lure is doing now, as a bite
## condition (Boils.now): the lure's place in the sea, mid-water, as a lure.
func troll_boil(slot: int) -> Dictionary:
	var f = game.f
	if f.boils == null or slot < 0 or slot >= SLOTS or trolls[slot] == null: return {}
	var tr: Troll = trolls[slot]
	var period: String = str(f.bite_conditions.get('time', 'day'))
	return f.boils.trailed(Vector3(tr.at.x, 0.0, tr.at.y), str(Rigs.info('lure').column), period)


## Weight per catalog row for a trolling take: the place's weights and the
## bite conditions, on a lure, kept to Troll.SPECIES only. The lure's boil
## condition (`boil` when none is passed) brings the great-flock rule to
## trolling as it is for a cast: great fish only at a great flock's feeding
## edge, and elsewhere their weight is nothing.
func _troll_odds(slot: int = 0, boil: Dictionary = {}, selected:Variant=null) -> Array:
	var f = game.f
	var conditions := {}
	for key in ['time', 'weather', 'tide', 'run']:
		if f.bite_conditions.has(key): conditions[key] = f.bite_conditions[key]
	var sea: Dictionary = boil if not boil.is_empty() else (troll_boil(slot) if f.boils != null else {})
	conditions.merge(sea, true)
	# Copy precisely the condition set actually used for this draw.
	if selected is Dictionary: selected.assign(conditions)
	var odds: Array = BiteModel.odds(f.catalog, f.species_weights, 'lure', conditions, f._bite_traits)
	for i in odds.size():
		var row = f.catalog[i] if i < f.catalog.size() else null
		var ok: bool = row is Dictionary and str(row.get('species_id', '')) in Troll.SPECIES
		if not ok: odds[i] = 0.0
	return odds


## What the fitted thing makes of the pull, and no more than that.
func _tell(slot: int, tug: float, dt: float) -> void:
	var stand: Node3D = stands[slot]
	var told: Dictionary = _told[slot]
	var cast = casts[slot]
	var weight: bool = cast.bottom_weight()
	match cast.kept.alarm:
		BiteAlarm.BELL:
			if weight:
				# Use the existing story's knock starts, not the regular wind
				# sway. Repeated committed pulls ring at a bounded cadence.
				if cast.phase == 'wait' and TipBite.knock_bell(cast.kept.get('story'), cast.timer - dt, cast.timer):
					_sound(stand.get_meta('bell_sound'), TackleSounds.BELL, slot, KNOCK_DB)
				var pulling: bool = cast.phase == 'bite' and tug > .25 and (not cast.drops or cast.on_the_hook())
				var elapsed: float = told.get('weight_bell_elapsed', 0.0)
				if pulling:
					elapsed += dt
					if not told.pulling or elapsed >= WEIGHT_BELL_INTERVAL:
						_sound(stand.get_meta('bell_sound'), TackleSounds.BELL, slot, linear_to_db(tug))
						elapsed = 0.0
				else: elapsed = 0.0
				told['weight_bell_elapsed'] = elapsed
				var comes: bool = cast.phase == 'bite' and cast.drops
				if comes and not told.get('comes', false): _sound(stand.get_meta('bell_sound'), TackleSounds.BELL, slot, SHAKEN_DB)
				told['comes'] = comes
				told.pulling = pulling
			else:
				if tug > .25 and not told.pulling: _sound(stand.get_meta('bell_sound'), TackleSounds.BELL, slot, linear_to_db(tug))
				told.pulling = tug > (.12 if told.pulling else .25)
		BiteAlarm.ALARM, BiteAlarm.WIRELESS:
			# Line falling back over the wheel turns it too, only slower.
			var travel: float = maxf(tug, 0.0) + .16 * absf(minf(tug, 0.0)) if weight else tug + (.16 if cast.drops and cast.phase == 'bite' else 0.0)
			told.line += travel * dt * .62
			if told.line >= BiteAlarm.PER_BEEP:
				told.line = 0.0
				told.lamp = BiteAlarm.LIT
				_sound(stand.get_meta('beeper'), TackleSounds.BEEP, slot, -4.0)
				if casts[slot].kept.alarm == BiteAlarm.WIRELESS and not in_reach(slot): _sound(_pocket, TackleSounds.BEEP, slot, -16.0)
			told.lamp = maxf(0.0, told.lamp - dt)
			var brightness := clampf(told.lamp * 3.0, 0.0, 1.0)
			if brightness != told.brightness:
				BiteAlarm.light(stand.get_meta('alarm'), brightness)
				told.brightness = brightness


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
