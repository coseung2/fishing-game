extends "res://tools/CheckedTree.gd"
## Walking a stream with a spinning rod: the course can be waded across at its
## riffles and not at its pools, a lure thrown there is wound back through the
## water, draws fish past their lies and none where there are none, and a lie
## that has been worked goes quiet and recovers.
## CI: (?m)^Spinning: [1-9]\d* checks, 0 failures$

const DT := 1.0 / 60.0
var checks := 0
var failures := 0


class FakeStream extends Object:
	func height(_x: float, _z: float) -> float: return -1.5
	func current_at(_x: float, _z: float) -> Vector2: return Vector2(1.0, 0.0)

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('SPINNING_FAIL: ', what)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	seed(20261222)
	var a = load('res://Lake.tscn').instantiate()
	a.save_path = 'user://spinning-trial/journal.json'
	root.add_child(a)
	await process_frame
	check(a.travel('solgae_bend'), 'travel to the stream')
	a.menu('play')
	var w = a.w
	for i in 30: await physics_frame
	check(a.p.is_on_floor(), 'the angler stands on the bank')
	check(is_equal_approx(a.p.wade, w.WADE), 'and may wade')
	# The path's three fords and the pools between them.
	var deepest := 0.0
	for i in range(0, 176):
		var at: Vector2 = w.course._paths[int(i / 175.0 * (w.course._paths.size() - 1))]
		if at.length() < w.walk_radius: deepest = maxf(deepest, -w.height(at.x, at.y))
	check(deepest > .08 and deepest < w.WADE - .03, 'the path can be waded all the way (%.2f m)' % deepest)
	for pool: Vector2 in [w.CLIFF, w.UNDERCUT, w.BEACH]: check(w.height(pool.x, pool.y) < -1.0, 'a pool is too deep to cross at %s' % pool)
	check(await wade(a, Vector2(4.5, 39.5), Vector2(4.0, 32.5)), 'the angler walks through the ford')
	check(not await wade(a, Vector2(33.0, 57.0), Vector2(52.0, 55.0)), 'and not through the pool')
	check(w.lies.size() > 25, 'fish have places to lie (%d)' % w.lies.size())
	var kinds := {}
	for lie: Array in w.lies:
		kinds[lie[4]] = true
		if w.height(lie[0], lie[1]) > -.1: check(false, 'a lie is under water at %s' % str(lie))
	check(kinds.size() == 4, 'of four kinds')

	# The lure.
	var f = a.f
	f.set_rig('lure')
	var takes := 0
	var species := {}
	for n in 60:
		for i in w._fresh.size(): w._fresh[i] = [1.0, Time.get_ticks_msec()]
		var i: int = n % w.lies.size()
		if work(a, Vector2(w.lies[i][0], w.lies[i][1])):
			takes += 1
			species[f.index] = true
			check(f.phase == 'fight', 'winding sets the hook')
		f.cancel()
	print('takes ', takes, ' of 60: ', species.keys())
	check(takes > 12 and takes < 52, 'a cast past a fresh lie is taken often, not always (%d of 60)' % takes)
	check(species.keys().all(func(id): return 'lure' in f.catalog[id].baits), 'only by fish that chase lures')
	var idle := 0
	for n in 30:
		for i in w._fresh.size(): w._fresh[i] = [0.0, Time.get_ticks_msec()]
		if work(a, Vector2(w.lies[n % w.lies.size()][0], w.lies[n % w.lies.size()][1])): idle += 1
		f.cancel()
	check(idle < 8, 'worked-out water stays quiet (%d of 30)' % idle)
	w._fresh[2] = [1.0, Time.get_ticks_msec()]
	var casts := 0
	while w.freshness(2) > .6 and casts < 40:
		work(a, Vector2(w.lies[2][0], w.lies[2][1]))
		f.cancel()
		casts += 1
	check(casts >= 1 and casts < 12, 'a lie cast over again and again goes quiet (%d casts)' % casts)
	w._fresh[0] = [0.0, Time.get_ticks_msec() - 120000]
	w._empty.erase(0)
	check(absf(w.freshness(0) - .5) < .05, 'and comes back with rest')

	# What comes up the line: the lure's own drag, a knock, and a take, each
	# plainly more than the last; then a fish on, and only then its mark.
	throw(a, Vector2(w.lies[2][0], w.lies[2][1]))
	var lure = f.spin
	for i in 40: lure.step(DT, false, a.p.position, w)
	var hung: float = f.lure_pull()
	for i in 40: lure.step(DT, true, a.p.position, w)
	var wound: float = f.lure_pull()
	for i in 40: lure.step(DT, true, a.p.position, w, true)
	var raced: float = f.lure_pull()
	check(hung < .03 and wound > hung + .04 and raced > wound + .03, 'a lure pulls more the faster it is wound: %.3f %.3f %.3f' % [hung, wound, raced])
	for i in 40: lure.step(DT, true, a.p.position, w)
	check(lure.knock() and not lure.knock(), 'a knock is not followed by another at once')
	var jump := 0.0
	for i in 24:
		lure.step(DT, true, a.p.position, w)
		jump = maxf(jump, f.lure_pull())
	check(jump > wound + .10 and f.phase == 'wait', 'a knock makes the line jump and hooks nothing: %.3f' % jump)
	f.phase = 'bite'
	f.timer = 0.0
	f.index = 0
	for id in f.catalog.size(): if 'lure' in f.catalog[id].baits: f.index = id
	f.held = true
	var took := 0.0
	var felt_for := 0
	while f.phase == 'bite' and felt_for < 120:
		took = maxf(took, f.lure_pull())
		f.tick(DT, a.p, null, w)
		felt_for += 1
	check(took > jump + .10, 'a take outweighs a knock: %.3f' % took)
	check(f.phase == 'fight' and felt_for * DT > .4 and felt_for * DT < .6, 'and is felt before the fight begins (%.2f s)' % (felt_for * DT))
	f.cancel()
	check(f.line_tension() == 0.0, 'nothing on the line once it is in')

	# With the shop's bait the lure stays in the box: a float flies, and is seen.
	f._cast_rig = 'lure'
	for shop in [false, true]:
		f._managed_cast = shop
		f._free_bait = false
		f.phase = 'flight'
		f.timer = .7
		f.start = a.p.eye.global_position
		f.target = Vector3(w.lies[2][0], 0, w.lies[2][1])
		f.bob = f.start.lerp(f.target, .6)
		a.gear.update_gear(f, 0.0)
		check(f.casts_lure() != shop and a.gear.lure.visible != shop and a.gear._float.visible == shop, 'what flies is what is fished, the shop bait %s' % ('on' if shop else 'off'))
	f._managed_cast = false
	f.cancel()

	# One that only lies there.
	throw(a, Vector2(w.lies[2][0], w.lies[2][1]))
	f.spin._spark = 0.0
	f.spin._since = 9.0
	var bit := false
	for i in 1200:
		f.tick(DT, a.p, null, w)
		if i > 300 and f.phase == 'bite': bit = true
		if f.phase != 'wait': break
	check(not bit, 'nothing takes a lure left on the bottom')
	f.cancel()

	# Each way of working it is told apart, on the same water.
	var pool := Vector2(w.UNDERCUT.x, w.UNDERCUT.y)
	for told: Array in [['steady', func(t): return [t > .2, false, false]], ['burn', func(t): return [t > .2, false, true]],
			['stop_go', func(t): return [fmod(t, 2.0) < 1.2, false, false]], ['twitch', func(t): return [false, t > 1.6 and fmod(t, .9) < .07, false]],
			['pop', func(t): return [false, fmod(t, .5) < .07, false]], ['crawl', func(t): return [t > 5.0 and fmod(t, 1.4) < .5, false, false]],
			['jerk', func(t): return [false, fmod(t, 1.6) < .5 and t < 2.4, false]], ['lift_fall', func(t): return [false, t > 9.0 and fmod(t, 4.0) < .5, false]]]:
		throw(a, pool)
		var seen := {}
		var pulled := false
		var lowest := 0.0
		for i in (1140 if told[0] == 'lift_fall' else 780):
			var now: Array = told[1].call(i * DT)
			if f.spin == null or f.spin.home: break
			if now[1] != pulled: pulled = now[1]; f.spin.pull(pulled)
			f.spin.step(DT, now[0], a.p.position, w, now[2])
			if i * DT > {'lift_fall': 9.6, 'crawl': 7.4, 'twitch': 3.0}.get(told[0], 1.9): seen[f.spin.move] = seen.get(f.spin.move, 0) + 1
			lowest = minf(lowest, f.spin.at.y)
		var most := ''
		for m in seen: if most == '' or seen[m] > seen[most]: most = m
		check(most == told[0], '%s is told for what it is %s' % [told[0], str(seen)])
		if told[0] == 'lift_fall': check(lowest < -1.0, 'and it was on the bottom of the pool')
		f.cancel()
	# How deep it runs is how fast it is wound.
	var depths := []
	for pace: Array in [[.5, false], [1.0, false], [1.0, true]]:
		throw(a, pool)
		for i in 90: f.spin.step(DT, false, a.p.position, w)
		var deep := 0.0
		var broke := 0
		for i in 150:
			f.spin.step(DT, true, a.p.position, w, pace[1], pace[0])
			if f.spin.splash > 0.0: broke += 1
			if i == 110: deep = -f.spin.at.y
		depths.append(deep)
		check((broke > 2) == pace[1], 'only a lure wound fast breaks the surface (%d)' % broke)
		f.cancel()
	check(depths[0] > depths[1] + .15 and depths[1] > depths[2] + .15 and depths[2] < .08, 'the slower the deeper: %s' % str(depths))
	# In the stream, with the reel locked, it swings round and hangs there.
	var stream := FakeStream.new()
	f.spin = f.Spinning.new()
	f.spin.drop(Vector3(0, 0, -12))
	var furthest := 0.0
	for i in 60 * 90:
		f.spin.step(DT, false, Vector3.ZERO, stream)
		furthest = maxf(furthest, Vector2(f.spin.at.x, f.spin.at.z).length())
	var rests: Vector3 = f.spin.at
	for i in 120: f.spin.step(DT, false, Vector3.ZERO, stream)
	check(furthest < 12.05 and rests.x > 10.5, 'a locked reel holds it on its line: %.2f m, at %s' % [furthest, rests])
	check(rests.distance_to(f.spin.at) < .15 and f.spin.loose < .05, 'and it hangs still on a tight line')
	for i in 300: f.spin.step(DT, false, Vector3.ZERO, stream, false, 1.0, true)
	check(Vector2(f.spin.at.x, f.spin.at.z).length() > 13.0, 'an open one lets it run')
	stream.free()
	f.cancel()
	# A fish's own taste shows in what is caught.
	var caught := {}
	for style in ['steady', 'lift_fall']:
		caught[style] = {}
		for n in 400:
			for look in 40:
				var id: int = f._draw_species('lure', 'lure')
				if id < 0 or not 'lure' in f.catalog[id].baits: continue
				if randf() < f.Spinning.LureMoves.likes(f.catalog[id].species_id, style): caught[style][id] = caught[style].get(id, 0) + 1
				break
	check(caught.steady.get(20, 0) > caught.lift_fall.get(20, 0) * 2, 'steady winding draws pale chub')
	check(caught.lift_fall.get(80, 0) > caught.steady.get(80, 0) * 1.5, 'lifting off the bottom draws aucha perch')

	# The first left contact throws the bail over but does not crank.
	# A released/new hold is required to wind even a lure.
	throw(a, Vector2(w.lies[2][0], w.lies[2][1]))
	f.bail_open = true
	f.click(true, a.p, w)
	var latched_at: float = a.p.position.distance_to(f.spin.at)
	for i in 45: if f.phase == 'wait': f.tick(DT, a.p, null, w)
	check(not f.bail_open and not f.held and f.phase == 'wait'
		and a.p.position.distance_to(f.spin.at) >= latched_at - .15, 'holding the first contact closes the bail but does not wind')
	f.click(false, a.p, w)
	f.click(true, a.p, w)
	check(not f.bail_open and f.held, 'fresh contact starts the crank')
	var was: float = a.p.position.distance_to(f.spin.at)
	for i in 60: if f.phase == 'wait': f.tick(DT, a.p, null, w)
	check(f.phase != 'wait' or a.p.position.distance_to(f.spin.at) < was - .7, 'the lure comes in')
	f.cancel()
	check(f.spin == null, 'and is gone when the cast is over')
	a.queue_free()
	await process_frame
	print('Spinning: %d checks, %d failures' % [checks, failures])
	quit(0 if failures == 0 else 1)


## Walks straight from one point toward another; true if it gets there.
func wade(a, from: Vector2, to: Vector2) -> bool:
	a.p.clear_walk_recovery()
	a.p.position = Vector3(from.x, a.w.height(from.x, from.y) + .05, from.y)
	a.p.velocity = Vector3.ZERO
	var press := InputEventKey.new()
	press.physical_keycode = KEY_W
	press.keycode = KEY_W
	press.pressed = true
	Input.parse_input_event(press)
	a.p.wait_for_keys = false
	a.p.rotation.y = atan2(from.x - to.x, from.y - to.y)
	var there := false
	for i in 700:
		await physics_frame
		a.p.wait_for_keys = false
		if Vector2(a.p.position.x, a.p.position.z).distance_to(to) < .8: there = true; break
	var lift := press.duplicate()
	lift.pressed = false
	Input.parse_input_event(lift)
	await physics_frame
	return there


## Puts a lure in the water a few metres beyond a lie, the angler on this side.
func throw(a, lie: Vector2) -> void:
	var f = a.f
	var w = a.w
	var bank: Vector2 = lie
	var best := 1e9
	for k in 48:
		var way := Vector2.from_angle(TAU * k / 48.0)
		for d in range(3, 16):
			var at := lie + way * float(d)
			if w.shore(at.x, at.y) > .3:
				if absf(d - 9.0) < best: best = absf(d - 9.0); bank = at
				break
	a.p.position = Vector3(bank.x, w.height(bank.x, bank.y), bank.y)
	var beyond: Vector2 = lie + (lie - bank).normalized() * 2.5
	if w.height(beyond.x, beyond.y) > -.15: beyond = lie
	f.cancel()
	f.phase = 'wait'
	f.timer = 0.0
	f._cast_rig = 'lure'
	f._cast_bait = 'lure'
	f._cast_spotted = true
	f.cast_from = a.p.eye.global_position
	f.start = f.cast_from
	f.target = Vector3(beyond.x, 0, beyond.y)
	f.spin = f.Spinning.new()
	f.spin.drop(f.target)
	f.bail_open = false


## Winds it home, stopping now and then; true if a fish has it.
func work(a, lie: Vector2) -> bool:
	var f = a.f
	throw(a, lie)
	for i in 1500:
		f.held = f.phase == 'bite' or i % 110 < 80
		if f.spin != null and i % 110 in [92, 96]: f.spin.pull(i % 110 == 92)
		f.tick(DT, a.p, null, a.w)
		if f.phase == 'fight': return true
		if f.phase == 'idle': return false
	return false
