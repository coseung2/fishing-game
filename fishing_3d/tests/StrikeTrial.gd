extends "res://tools/CheckedTree.gd"
## CI: (?m)^STRIKE_TRIAL: [1-9]\d* checks, 0 failures$
## The strike and retrieve rules on a real Lake: the ways a float bite ends,
## left and right buttons, Q, the screen staying quiet at a bite, and lifting
## or netting a fish at the bank. No real save is touched.

const LAKE := preload("res://Lake.tscn")
const Land := preload("res://tests/Land.gd")
const FloatBite := preload("res://scripts/fishing/FloatBite.gd")
const Spinning := preload("res://scripts/fishing/Spinning.gd")
const Technique := preload("res://Technique.gd")
const DT := 1.0 / 60.0
const BARE := '빈 바늘이에요. 미끼를 뺏겼어요'

var lake
var f
var notices: Array = []
var landed: Array = []
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('STRIKE_FAIL: ', what)


func row(id: String) -> int:
	return f.catalog.find_custom(func(r: Dictionary) -> bool: return str(r.get('species_id', '')) == id)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		lake._input(e)


func right(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	e.position = Vector2(640, 360)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	lake._input(e)


func left(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(640, 360)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	lake._input(e)


func prep_wait() -> void:
	f.cancel()
	f._spot_place = 'sanbit_reservoir'
	f._cast_rig = 'float'
	f._cast_bait = 'worm'
	f.bail_open = false
	f.spin = null
	f.start = Vector3(0, 0, 10)
	f.target = Vector3(0, 0, 4)
	f.bob = Vector3(0, .02, 4)
	f.in_from = f.bob
	f.phase = 'wait'
	f.timer = -0.02
	f.coming = 0.0
	f.robbed = false
	f.story = null


func prep_bite(style: StringName, timer: float) -> void:
	prep_wait()
	f.index = row('crucian_carp')
	f.hooked_cm = 24.0
	var story = FloatBite.of(str(f.catalog[f.index].species_id), f.hooked_cm, f.target, 0, 0)
	story.style = style
	story.ends = FloatBite.TAKE
	f.story = story
	f.timer = timer
	f.phase = 'bite'


## A rod laid down and taken up tells the story it was cast with.
func laid_checks() -> void:
	const LaidCast := preload("res://scripts/fishing/LaidCast.gd")
	for ends: StringName in [FloatBite.TAKE, FloatBite.STRIP, FloatBite.LEAVE]:
		prep_wait()
		var story = FloatBite.of('crucian_carp', 24.0, f.target)
		story.ends = ends
		f.story = story
		f.timer = -.5
		f.coming = 1.0
		var cast = LaidCast.of(lake.camp._kept())
		check(is_equal_approx(cast.timer, f.told()), 'laid down, the bite is as far off as in the hand: %s' % ends)
		var bit := false
		for i in 120:
			if cast.tick(DT): bit = true
		var kept: Dictionary = cast.give()
		check(bit == (ends == FloatBite.TAKE), 'a laid rod bites only on a take: %s' % ends)
		check(bool(kept.robbed) == (ends == FloatBite.STRIP), 'only a stripped hook is bare: %s' % ends)
		check(ends != FloatBite.LEAVE or kept.story != null and kept.timer < -5.0, 'a fish that turned away comes back later')
	# Bait brought in untouched is not used up, and is given back only once.
	var purse = f.purse
	check(purse != null, 'the place keeps a purse')
	if purse == null: return
	for robbed in [false, true]:
		purse.bait['paste'] = 3
		prep_wait()
		f._spent = 'paste'
		f.robbed = robbed
		var slot := 1 if lake.camp.hand != 1 else 2
		lake.camp.casts[slot] = LaidCast.of(lake.camp._kept())
		f._spent = ''
		f.cancel()
		lake.camp.gather()
		lake.camp.gather()
		check(purse.left('paste') == (3 if robbed else 4), 'gathering a laid rod settles its bait once, robbed %s: %d' % [robbed, purse.left('paste')])
		lake.camp.casts[slot] = null


## A fish is lifted or netted only from water before the feet.
func bank_checks() -> void:
	var stood: Vector3 = lake.p.position
	to_bank('mid_latitude_catfish', 58.0, 5)
	f.gap=3.0
	f._mood=60
	f.use_net()
	check(f.net_in<0.0,'no net can reach a fish three metres outside the bank')
	f.pull(true,lake.p,lake.w)
	f.tick(DT,lake.p,null,lake.w)
	check(is_zero_approx(f.raised),'no remote rod lift')
	f.pull(false,lake.p,lake.w)
	f.held=true
	for i in 250: f.tick(DT,lake.p,null,lake.w)
	check(f.gap<=f.WITHIN and f._within_hand(),'continued winding brings the fish into physical reach')
	to_bank('mid_latitude_catfish', 58.0, 5)
	check(f.phase == 'land' and lake.w.height(f.bank_at.x, f.bank_at.z) < 0.0, 'it lies in water')
	f._mood = 60.0
	f.kicking = false
	lake.p.position = stood + lake.p.basis.x * 1.0
	for i in 120: f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
	check(lake.w.height(f.bank_at.x, f.bank_at.z) < 0.0, 'led along the edge it is still in water: %s' % f.bank_at)
	# Far inland there is none to take it from.
	var way: Vector3 = f.bank_away
	lake.p.position = Vector3(0, 1, 75)
	for i in 4: f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
	f.use_net()
	f.pull(true, lake.p, lake.w)
	for i in 90: f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
	f.pull(false, lake.p, lake.w)
	check(not f.in_reach and f.phase == 'land' and f.netted < 0.0 and f.raised < .1, 'no net and no lift over dry land')
	lake.p.position = stood
	f.cancel()


func finish_retrieve(dt := 0.05, limit := 400) -> void:
	for _i in limit:
		if f.phase != 'retrieve': break
		f.tick(dt, lake.p, lake.gear.tip.global_position, lake.w)


func to_bank(id: String, cm: float, hook := 5) -> void:
	f.cancel()
	f.hook_size = hook
	f.index = row(id)
	f.hooked_cm = cm
	f._spot_place = 'sanbit_reservoir'
	f._cast_rig = 'float'
	f._cast_bait = 'worm'
	f.bail_open = false
	f.spin = null
	f.start = lake.p.eye.global_position
	f.target = f.start - lake.p.basis.z * 10.0
	# This fixture starts with the fish actually beside the angler, not ten
	# metres away merely because its phase is changing to 'land'.
	f.hook = f.start - lake.p.basis.z * f.BANK_M
	f.bob = f.hook
	f.appearance_seed = 12345
	f.tech = Technique.new()
	f.state = {'fish': f.catalog[f.index], 'distance': 10.0, 'tension': 24.0, 'stamina': 100.0, 'result': ''}
	f._to_bank(lake.p)


func run() -> void:
	var folder := 'user://strike-trial-' + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(folder)
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join('save.json')
	lake.aquarium_save_path = folder.path_join('decor.json')
	lake._shop_profile_dir = folder
	root.add_child(lake)
	await process_frame
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	lake.menu('play')
	lake.pointer.mode = 'drag'
	await process_frame
	f = lake.f
	f.notice.connect(func(text: String): notices.append(text))
	for link: Dictionary in f.landed.get_connections():
		f.landed.disconnect(link.callable)
	f.landed.connect(func(i: int, cm: float): landed.append([i, cm]))

	# Bite windows and the ways a visit ends.
	prep_bite(FloatBite.LIFT, 0.0)
	check(f.learning(), 'a fresh profile only learns the first fish')
	var win: Vector2 = f.strike_window()
	check(is_equal_approx(win.x, 0.45) and is_equal_approx(win.y, 6.6),
		'lift bite can be struck from 0.45 s, and a first fish holds twice as long: %s' % str(win))

	prep_bite(FloatBite.LIFT, 0.44)
	notices.clear()
	f.click(true, lake.p, lake.w)
	check(f.phase == 'retrieve', 'a strike before the window brings the rig in')
	f.robbed = true # As often as not the bait is still on (Hooked.EARLY_LEAVES_BAIT).
	finish_retrieve()
	check(f.phase == 'idle' and notices.has(BARE), 'a too-early strike says the bait was taken: %s' % str(notices))

	prep_bite(FloatBite.LIFT, 0.46)
	notices.clear()
	f.click(true, lake.p, lake.w)
	check(f.phase == 'fight', 'a strike inside the window sets the hook')
	f.cancel()

	prep_bite(FloatBite.LIFT, 6.7)
	notices.clear()
	f.tick(0.01, lake.p, lake.gear.tip.global_position, lake.w)
	# Late, the fish is on the hook by itself, gone with the bait, or gone without it.
	check(notices.is_empty() and (f.on_the_hook() or f.phase == 'wait'), 'a late strike misses silently')
	f.robbed=true
	f.held_from=-1.0
	f._let_be(lake.w)
	check(f.phase == 'wait' and f.story == null and f.timer < -9.0e5, 'a robbed hook is bare')
	f.tick(30.0, lake.p, lake.gear.tip.global_position, lake.w)
	check(f.phase == 'wait' and f.story == null, 'a bare hook waits on without biting')

	prep_wait()
	var strip_story = FloatBite.of('crucian_carp', 24.0, f.target, 0, 0)
	strip_story.ends = FloatBite.STRIP
	f.story = strip_story
	f.timer = -0.01
	notices.clear()
	f.tick(0.02, lake.p, lake.gear.tip.global_position, lake.w)
	check(f.phase == 'wait' and f.robbed and f.story == null and f.timer < -9.0e5 and notices.is_empty(),
		'a stolen bait looks like a float waiting still')
	f.tick(30.0, lake.p)
	check(f.phase == 'wait' and f.story == null, 'a stolen bait never bites again')

	prep_wait()
	var leave_story = FloatBite.of('crucian_carp', 24.0, f.target, 0, 0)
	leave_story.ends = FloatBite.LEAVE
	f.story = leave_story
	f.timer = -0.01
	notices.clear()
	f.tick(0.02, lake.p, lake.gear.tip.global_position, lake.w)
	check(f.phase == 'wait' and not f.robbed and f.story != null and f.story != leave_story and notices.is_empty(),
		'a fish that loses interest leaves the bait and another comes')
	f.story.ends = FloatBite.TAKE
	f.timer = -0.02
	f.coming = 0.0
	f.tick(0.03, lake.p, lake.gear.tip.global_position, lake.w)
	check(f.phase == 'bite', 'the next fish does take its turn')

	# Left button always strikes and winds the rig in; no alarm when empty.
	prep_wait()
	notices.clear()
	lake._reset_hand()
	f.click(true, lake.p, lake.w)
	check(f.phase == 'retrieve' and not f.robbed, 'left button in wait winds the float in')
	finish_retrieve()
	check(f.phase == 'idle' and notices.is_empty(), 'a whole retrieve says nothing of the bait still on: %s' % str(notices))

	prep_wait()
	notices.clear()
	# Use the real lake's water point, so letting go can resume this same cast.
	f.start = lake.p.eye.global_position
	f.target = f.start - lake.p.basis.z * 15.0
	f.target.y = 0.0
	f.bob = f.target
	f.timer = -20.0
	f.bail_open = true
	# The cast keeps paying out in flight, but remembers a tap to close
	# the bail as the rig meets the water.
	f.phase='flight'
	f.timer=0.0
	f.power=.5
	left(true)
	left(false)
	check(f.bail_open and f._latch_at_splash, 'tap in the air does not cut the trajectory short')
	for i in 320:
		if f.phase!='flight': break
		f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
	check(f.phase=='wait' and not f.bail_open and not f.held,'quick flight tap closes exactly on splash without retrieving')
	f.bail_open=true
	f.timer=-20.0
	var at: Vector3 = f.bob
	left(true)
	left(false)
	check(not f.bail_open and f.phase == 'wait' and f.bob.is_equal_approx(at), 'tap after splash closes bail only')
	f.loose_line=0.0 # What the throw left slack: HookedTrial winds it up.
	left(true)
	for i in 48:
		lake._stationary_crank(DT)
		f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
	var wound: Vector3=f.bob
	left(false)
	check(f.phase=='wait' and wound.distance_to(at)>.2 and wound.distance_to(at)<1.3, 'a partial crank moves centimetres, not a full retrieve')
	for i in 100: f.tick(DT,lake.p,lake.gear.tip.global_position,lake.w)
	check(f.phase=='wait' and Vector2(wound.x,wound.z).distance_to(Vector2(f.bob.x,f.bob.z))<.02, 'release stops winding and leaves bait in water')
	left(true)
	lake._stationary_crank(f.LATCH_S)
	finish_retrieve()
	left(false)
	check(f.phase == 'idle' and notices.is_empty(), 'resume the crank to bring an unrobbed bait to hand')

	# A bought bait comes back when the rig is brought in whole.
	prep_wait()
	f.purse.bait['paste'] = 0
	f._spent = 'paste'
	f.robbed = false
	notices.clear()
	f.click(true, lake.p, lake.w)
	finish_retrieve()
	check(f.phase == 'idle' and f.purse.left('paste') == 1 and notices.is_empty(),
		'a bait still on the hook is given back: %d %s' % [f.purse.left('paste'), str(notices)])

	prep_wait()
	f.purse.bait['paste'] = 0
	f._spent = 'paste'
	f.robbed = true
	notices.clear()
	f.click(true, lake.p, lake.w)
	finish_retrieve()
	check(f.phase == 'idle' and f.purse.left('paste') == 0 and notices.has(BARE),
		'a robbed hook comes back bare and tells of it: %s' % str(notices))

	# Q gathers a float; a fight requires an uninterrupted physical hold.
	prep_wait()
	lake._reset_hand()
	f.phase = 'wait'
	key(KEY_Q)
	check(f.phase == 'retrieve', 'Q gathers a float in the water')
	finish_retrieve()
	check(f.phase == 'idle', 'the gathered float ends at rest')
	prep_wait()
	f.phase = 'fight'
	lake._reset_hand()
	landed.clear()
	notices.clear()
	key(KEY_Q)
	check(f.phase == 'fight' and landed.is_empty() and notices.is_empty(), 'short Q does not give up or reset the fight')
	var q:=InputEventKey.new()
	q.physical_keycode=KEY_Q
	q.keycode=KEY_Q
	q.pressed=true
	Input.parse_input_event(q)
	Input.flush_buffered_events()
	# This trial manually drives physics; wait the same monotonic wall time
	# as gameplay rather than assuming a SceneTree timer's simulated time.
	var armed:bool=lake.line_cut_active()
	var wall_begin:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-wall_begin<850000:
		await process_frame
	lake._line_cut_tick()
	q=q.duplicate()
	q.pressed=false
	Input.parse_input_event(q)
	Input.flush_buffered_events()
	check(armed and f.phase == 'idle' and f.state.get('result')=='line_cut' and landed.is_empty() and notices.is_empty()
		and f.equipment.rows[lake.camp.hand][2]==1.0, 'held Q cuts the leader without a catch or message: %s/%s/%s/%s' % [armed,f.phase,f.state.get('result'),notices])
	f.equipment.service(lake.camp.hand,2,true)

	# Right button only looks closer, in wait and in bite alike.
	prep_wait()
	lake.p.zoom = false
	right(true)
	var zoom_wait: bool = lake.p.zoom
	right(false)
	check(zoom_wait and f.phase == 'wait' and not lake.p.zoom, 'right button zooms a waiting float')
	prep_bite(FloatBite.PECK, 0.2)
	lake.p.zoom = false
	notices.clear()
	right(true)
	var zoom_bite: bool = lake.p.zoom
	var still_bite: bool = f.phase == 'bite' and not f.robbed and f.story != null
	right(false)
	check(zoom_bite and zoom_bite == zoom_wait and still_bite and notices.is_empty(),
		'right button zooms a bite just the same and never strikes it')

	# A lure is still struck by the right button; a missed lure bite goes back to wait.
	f.cancel()
	f._spot_place = 'sanbit_reservoir'
	f._cast_rig = 'lure'
	f._cast_bait = 'lure'
	f.bail_open = false
	f.power = .5
	f.start = Vector3(0, 0, 10)
	f.target = Vector3(0, 0, 4)
	f.bob = f.target
	f.index = row('largemouth_bass')
	f.hooked_cm = 35.0
	f.phase = 'bite'
	f.timer = 0.2
	f.story = null
	f.spin = Spinning.new()
	f.spin.drop(f.target)
	f.pull(true, lake.p, lake.w)
	check(f.phase == 'fight', 'the right button still sets the hook on a lure bite')
	f.cancel()
	f._spot_place = 'sanbit_reservoir'
	f._cast_rig = 'lure'
	f._cast_bait = 'lure'
	f.start = Vector3(0, 0, 10)
	f.target = Vector3(0, 0, 4)
	f.bob = f.target
	f.phase = 'bite'
	f.spin = Spinning.new()
	f.spin.drop(f.target)
	f.timer = 3.2
	f.beginner = true
	f.held = false
	f.bail_open = false
	f.tick(0.02, lake.p, null, lake.w)
	check(f.phase == 'wait' and f.spin != null and f.timer == 0.0, 'a missed lure bite goes back to waiting')

	# The screen does not change when a fish takes the float.
	prep_wait()
	f.cast_depth_m = 2.4
	f.phase = 'wait'
	f.timer = -10.0
	lake.hud._process(0.0)
	lake.chrome._process(0.0)
	var quiet_depth: bool = lake.hud.depth_label.visible
	var quiet_text: String = lake.hud.depth_label.text
	var quiet_chip: bool = lake.chrome.chip.visible
	var quiet_corner: float = lake.chrome.corner.modulate.a
	check(quiet_depth and quiet_depth == true and quiet_text != '', 'depth shows while waiting')
	f.phase = 'bite'
	f.timer = 0.2
	lake.hud._process(0.0)
	lake.chrome._process(0.0)
	check(lake.hud.depth_label.visible == quiet_depth and lake.hud.depth_label.text == quiet_text
		and lake.chrome.chip.visible == quiet_chip and is_equal_approx(lake.chrome.corner.modulate.a, quiet_corner),
		'depth, bait chip and corner stay unchanged at the bite')

	# Learning ends with the first kept fish: the hold drops to the ordinary grace.
	var first = f.catalog[row('crucian_carp')]
	var added = f.catch_log.add({'species': str(first.species_id), 'name': str(first.name), 'cm': 24.0, 'place': 'release'})
	prep_bite(FloatBite.LIFT, 0.0)
	check(not f.learning() and is_equal_approx(f.strike_window().y, 3.3 * f.GRACE),
		'after the first fish the hold is one grace longer: %s %s %s' % [str(f.strike_window()), str(added), str(f.catch_log.species())])

	laid_checks()
	bank_checks()

	# Landing: a light fish comes up in the hand, a heavy one needs the net.
	f.cancel()
	prep_wait()
	f.start = Vector3(0, 0, 10)
	f.target = Vector3(0, 0, 0)
	f.hook = f.target
	f.index = row('bluegill')
	f.hooked_cm = 17.0
	f.appearance_seed = 7
	f.tech = Technique.new()
	f.initial = 10.0
	f._bank_m = 2.6
	f.state = {'fish': f.catalog[f.index], 'distance': 2.8, 'tension': 37.0, 'stamina': 100.0,
		'fish_depth': .8, 'bait_depth': .65, 'slack': 0.0, 'result': ''}
	f.phase = 'fight'
	f.held = true
	for _i in 300:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		if f.phase != 'fight': break
	check(f.phase == 'land', 'winding to the bank moves the fight to land')
	f.cancel()

	landed.clear()
	to_bank('bluegill', 17.0, 5)
	check(f.phase == 'land' and not f.needs_net(), 'a small bluegill waits at the bank for the hand')
	f.pull(true, lake.p, lake.w)
	var lift_t := 0.0
	while f.phase == 'land' and lift_t < 4.0:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		lift_t += DT
	f.pull(false, lake.p, lake.w)
	check(f.phase == 'idle' and landed.size() == 1 and landed[0][0] == row('bluegill')
		and absf(lift_t - (f.LIFT_S + f.HAND_S)) < 0.12, 'holding right lifts it into the hand and raises landed: %.2f s' % lift_t)

	landed.clear()
	to_bank('mid_latitude_catfish', 58.0, 5)
	check(f.needs_net(), 'a 58 cm catfish needs the net')
	f._mood = 20.0
	f.kicking = false
	f.use_net()
	var net_t := 0.0
	while f.phase == 'land' and net_t < 3.0:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		net_t += DT
	check(f.phase == 'idle' and landed.size() == 1 and landed[0][1] == 58.0
		and absf(net_t - (f.NET_S + f.NET_UP_S)) < 0.12, 'netting a heavy fish brings it up: %.2f s' % net_t)

	# Forcing a heavy fish with the rod parts the leader.
	landed.clear()
	notices.clear()
	to_bank('mid_latitude_catfish', 58.0, 5)
	f.pull(true, lake.p, lake.w)
	var snap_t := 0.0
	while f.phase == 'land' and snap_t < 4.0:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		snap_t += DT
	f.pull(false, lake.p, lake.w)
	check(f.phase == 'idle' and landed.is_empty() and f.state.get('result', '') == 'leader_break'
		and absf(snap_t - f.SNAP_S) < 0.12 and notices.any(func(t): return str(t).contains('무거워서 목줄')),
		'lifting a heavy fish with the rod snaps the leader: %.2f s %s' % [snap_t, str(notices)])

	# A kick while the net comes throws the fish back out; left winds it in again.
	landed.clear()
	to_bank('mid_latitude_catfish', 58.0, 5)
	f.kicking = true
	f._mood = 0.8
	f.use_net()
	var kick_t := 0.0
	while f.net_in >= 0.0 and kick_t < 1.5:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		kick_t += DT
	check(f.phase == 'land' and f.net_in < 0.0 and f.gap >= 0.6,
		'a kicking fish escapes the net and goes back out: gap %.2f' % f.gap)
	f.held = true
	f.pulling = false
	f.bail_open = false
	var wind_t := 0.0
	while f.gap > f.WITHIN and wind_t < 3.0:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		wind_t += DT
	f.held = false
	check(f.phase == 'land' and f.gap <= f.WITHIN, 'left winds the kicked fish back in: %.2f s at %.2f m' % [wind_t, f.gap])
	f.kicking = false
	f._mood = 20.0
	f.use_net()
	var back_t := 0.0
	while f.phase == 'land' and back_t < 3.0:
		f.tick(DT, lake.p, lake.gear.tip.global_position, lake.w)
		back_t += DT
	check(f.phase == 'idle' and landed.size() == 1, 'and the net succeeds once it is calm')

	# What needs the net: 55 cm or 30% of the leader's hold in kg.
	f.cancel()
	f.hook_size = 5
	f.index = row('crucian_carp')
	f.hooked_cm = 40.0
	check(f.needs_net(), 'a 40 cm crucian at 1.15 kg needs the net on hook 5')
	f.hooked_cm = 35.0
	check(not f.needs_net(), 'a 35 cm crucian stays under it')
	f.hook_size = 12
	f.hooked_cm = 50.0
	check(not f.needs_net(), 'hook 12 raises the weight the rod can lift')
	f.index = row('channel_catfish')
	f.hooked_cm = 54.0
	check(not f.needs_net(), '54 cm of channel catfish is still under 55 cm')
	f.hooked_cm = 55.0
	check(f.needs_net(), '55 cm is netted whatever its weight')

	print('STRIKE_TRIAL: %d checks, %d failures' % [checks, failures])
	lake.free()
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	quit(0 if failures == 0 else 1)
