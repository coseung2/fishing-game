extends "res://tools/CheckedTree.gd"
## CI: (?m)^DECOR_SHOALS_TRIAL: [1-9]\d* checks, 0 failures$
## Real map geometry and life setup code, using Dummy rendering for exact
## state comparisons. The optional actual mode exercises full scanned map
## construction (Forward+ or a diagnostic force of Fidelity on Dummy).
const Maps := preload('res://maps/MapCatalog.gd')
const Home := preload('res://scripts/fishing/HomeLife.gd')
const IDS := ['sanbit_reservoir', 'mist_valley', 'jeju_rocks', 'open_sea']
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('DECOR_SHOALS_FAIL ', what)

func life_of(w, id: String):
	return w.life if id == 'sanbit_reservoir' else w.living

func fresh_life(w, id: String, original, draw: bool):
	var life
	if id == 'open_sea':
		life = load('res://maps/photoreal/SeaSchools.gd').new()
		life.clouds = [[6.4, 1.2, 2.6, 1.7, 26]]
	else:
		life = original.get_script().new()
		if id == 'mist_valley':
			life.slack = original.slack.duplicate()
			life.perches = original.perches.duplicate()
			life.hunt = original.hunt
		if id == 'jeju_rocks': life.clouds = original.clouds.duplicate(true)
	life.decorative_shoals = draw
	var scanned: bool = w.scanned
	w.scanned = true # Exercise real visual setup on the normal headless terrain.
	var began := Time.get_ticks_usec()
	life.setup(w)
	print('DECOR_SETUP ', id, ' draw=', draw, ' us=', Time.get_ticks_usec() - began)
	w.scanned = scanned
	life.set_process(false)
	return life

func digest(data: Array) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(data))
	return hash.finish().hex_encode()

func signature(life) -> String:
	var data := [life.rng.state, life._next, life._rings, life._skaters, life._darters,
		life._rise_in, life._frog_rest, life._clock, life._still, life._speed, life._seen]
	# Include all nonfish multimeshes, not only their node counts. Godot Dummy
	# exposes the submitted CPU arrays but cannot establish the visual result.
	var fish := []
	for school: Dictionary in life._shoals: fish.append_array(school.nodes)
	for n in life.get_children():
		if n is MultiMeshInstance3D and n not in fish:
			data.append([n.multimesh.instance_count, n.multimesh.visible_instance_count, n.multimesh.buffer])
	return digest(data)

func fish_signature(life) -> String:
	var data := []
	for school: Dictionary in life._shoals:
		data.append([school.path, school.at, school.yaw, school.beat, school.fear])
		for n: MultiMeshInstance3D in school.nodes:
			data.append([n.transform, n.layers, n.cast_shadow, n.visibility_range_begin, n.visibility_range_end, n.multimesh.buffer])
			for surface in n.multimesh.mesh.get_surface_count():
				data.append(n.multimesh.mesh.surface_get_arrays(surface))
	return digest(data)

func fish_count(life) -> int:
	var count := 0
	for school: Dictionary in life._shoals:
		count += school.nodes[0].multimesh.instance_count
	return count

func exercise(w, life, id: String, draw: bool) -> Array:
	var size := fish_count(life)
	check((size > 0) == draw, id + ' decorative fish only on request')
	check(life._ring_mm != null and life._ring_mm.instance_count == 28, id + ' rings installed')
	if id in ['sanbit_reservoir', 'mist_valley']:
		check(life._skaters.size() == 26 and life._darters.size() == 9, id + ' independent insects installed')
	if id == 'sanbit_reservoir': check(life._falling != null and life._leaf_mats.size() == 2, 'leaves installed')
	if id == 'open_sea': check((not life._waters.is_empty()) == draw, 'marine model materials only ON')
	var at: Vector3 = w.spawn().position
	life._seen = at
	var initial := signature(life)
	var household := Home.new()
	# Fixed movement/rod/clock inputs with muted audio isolate the decorative RNG.
	for i in 600:
		life._seen = at + Vector3(sin(i * .03) * 2.0, 1.59, cos(i * .03) * 2.0)
		life._speed = 1.3 if i % 120 < 60 else 0.0
		life.rod_tip = life._seen + Vector3(0, .1, -3)
		life.hear('night' if i >= 300 else 'day', 'rain' if i >= 450 else 'clear')
		if id == 'sanbit_reservoir': household.tick(.05, life, 16, 1.0)
		if i % 40 == 0:
			life.startle(life._seen, 1.0)
			life._ring(life._seen, .7, .8, .2)
		life._process(.05)
	var end := signature(life)
	if id == 'sanbit_reservoir':
		check(household._added == 2, 'HomeLife advances twice, even when fish are not drawn')
		check(fish_count(life) == size + (160 if draw else 0), 'HomeLife extra fish only ON')
	# SeaSchools deliberately has its own process loop; the base ring clock
	# must work with zero fish for the other three life types.
	if id != 'open_sea':
		life._rise_in = 1000000.0
		life._ring(life._seen, 1.0, 1.0, .01)
		var expires: float = life._clock + .01
		life._process(.05)
		check(not life._rings.has(expires), id + ' ring expires independently of fish')
	print('DECOR_STATE ', id, ' draw=', draw, ' fish=', size, ' start=', initial, ' end=', end, ' rng=', life.rng.state, ' fish_hash=', fish_signature(life))
	return [initial, end]

func run() -> void:
	var actual := OS.get_cmdline_user_args().has('--actual')
	var args := OS.get_cmdline_user_args()
	var draw := '--decorative-shoals' in args and '--no-decorative-shoals' not in args
	var probe = preload('res://maps/LakeLife.gd').new()
	check(probe.decorative_shoals == draw, 'launch default OFF, explicit ON, explicit OFF takes precedence')
	probe.free()
	print('DECOR_LAUNCH draw=', draw, ' args=', args)
	var id_arg := ''
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with('--map='): id_arg = arg.trim_prefix('--map=')
	for id: String in IDS:
		if not id_arg.is_empty() and id != id_arg: continue
		var began := Time.get_ticks_usec()
		var w = Maps.create(id)
		root.add_child(w)
		w.set_process(false)
		w.set_audible(false)
		print('DECOR_MAP ', id, ' scanned=', w.scanned, ' us=', Time.get_ticks_usec() - began)
		var original = life_of(w, id)
		if original != null:
			check(original.decorative_shoals == draw, id + ' actual place inherits launch choice')
		if actual:
			check(w.scanned and original != null, id + ' real scanned construction')
			print('DECOR_WORLD ', id, ' signature=', digest([w.motion_rng.state, w._construction_rng.state, w.rise_spots, w.rise_every, w._next_rise, w.rises.size()]))
			if original != null:
				original.set_process(false)
				exercise(w, original, id, draw)
		else:
			check(not w.scanned, id + ' normal headless terrain')
			if original != null: original.set_process(false)
			var on = fresh_life(w, id, original, true)
			var off = fresh_life(w, id, original, false)
			check(exercise(w, on, id, true) == exercise(w, off, id, false), id + ' exact nonfish state ON/OFF')
		w.free()
		await process_frame
	print('DECOR_SHOALS_TRIAL: %d checks, %d failures' % [checks, failures])
	quit(0 if failures == 0 else 1)
