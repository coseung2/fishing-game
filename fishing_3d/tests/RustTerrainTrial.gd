extends "res://tools/CheckedTree.gd"
## CI: (?m)^Rust terrain trial: 37 checks, 0 failures$
## Headless after project import:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/RustTerrainTrial.gd
## The Rust terrain trial (maps/terrain_trial, made by tools/terrain_rs):
## the data files are the ones the manifest names; the ground Godot builds
## stands at exactly the generator's heights; its collision answers a ray
## at those heights; the angler walks the bank; the lake is at y 0; casts
## from the fishing spot land in water; placement keeps its bands. The
## trial is opened as the game opens it, and is not in the place catalog.

const DATA := 'res://maps/terrain_trial/data/'
const DT := 1.0 / 60.0
var checks := 0
var failures := 0
var lake: Node
var walker: CharacterBody3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr('RUST_TERRAIN_FAIL: ', description)

func _key_w(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	if DisplayServer.get_name() != 'headless':
		printerr('Run RustTerrainTrial with --headless --audio-driver Dummy.')
		quit(2)
		return
	var manifest: Dictionary = files()
	var folder := 'user://rust-terrain-trial-' + Crypto.new().generate_random_bytes(8).hex_encode()
	check(DirAccess.make_dir_recursive_absolute(folder) == OK, 'isolated test folder made')
	lake = load('res://maps/terrain_trial/TerrainTrialLake.tscn').instantiate()
	lake.save_path = folder.path_join('journal.json')
	lake.aquarium_save_path = folder.path_join('aquarium_decor.json')
	lake.set('_shop_profile_dir', folder)
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.set_process_input(false)
	lake.landing.set_process(false)
	await process_frame
	var map = lake.w
	check(map.get_script() == preload('res://maps/terrain_trial/TerrainTrial.gd'), 'the game opened on the trial')
	check(map.load_error == '' and map.grid_size == int(manifest.get('size', -1)), 'trial data loaded: ' + str(map.load_error))
	check(map.place_id == 'terrain_trial' and lake.place_title() == 'Rust 지형 시범', 'trial id and title')
	check(not preload('res://maps/MapCatalog.gd').ids().has('terrain_trial'), 'the trial is not in the place catalog')
	if map.grid_size > 0 and not manifest.is_empty():
		heights(map, manifest)
		water(map, manifest)
		layers(map, manifest)
		await walk(map, manifest)
		await casts(map, manifest)
	lake.free()
	await process_frame
	# Whatever the game wrote for this run (the trial never casts a catch).
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	check(DirAccess.remove_absolute(folder) == OK, 'isolated test folder removed')
	print('Rust terrain trial: %d checks, %d failures' % [checks, failures])
	quit(0 if failures == 0 else 1)

## The four data files are the ones the manifest describes, byte for byte.
func files() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA + 'manifest.json'))
	check(parsed is Dictionary, 'manifest.json reads')
	if not parsed is Dictionary: return {}
	var manifest: Dictionary = parsed
	var names := {'height': 'height.bin', 'shore': 'shore.bin', 'masks': 'masks.bin', 'placement': 'placement.json'}
	for key in names:
		var row: Dictionary = manifest.files.get(key, {})
		var bytes := FileAccess.get_file_as_bytes(DATA + names[key])
		var hasher := HashingContext.new()
		hasher.start(HashingContext.HASH_SHA256)
		hasher.update(bytes)
		var digest := hasher.finish().hex_encode()
		check(bytes.size() == int(row.get('bytes', -1)) and digest == str(row.get('sha256', '')),
			'%s is the generator\'s file (%d bytes, %s)' % [names[key], bytes.size(), digest.left(12)])
	var n := int(manifest.size)
	check(n * n * 4 == int(manifest.files.height.bytes) and float(manifest.origin) == -(n - 1) * float(manifest.cell) * .5,
		'grid of %d x %d vertices centred on the origin' % [n, n])
	return manifest

## The heights Godot reads, draws and collides with are the Rust ones.
func heights(map, manifest: Dictionary) -> void:
	var worst := 0.0
	for probe in manifest.probes:
		worst = maxf(worst, absf(float(map.height(float(probe[0]), float(probe[1]))) - float(probe[2])))
	check(manifest.probes.size() >= 100 and worst < 1e-5, '%d manifest probes read back within %.7f m' % [manifest.probes.size(), worst])
	# Every vertex of the drawn ground, which ground() also makes its
	# walking collision from, against height.bin.
	var land: MeshInstance3D = map.get('_land')
	var raw := FileAccess.get_file_as_bytes(DATA + 'height.bin').to_float32_array()
	var built := PackedVector3Array()
	if land != null and land.mesh != null:
		built = land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var off := 0.0
	var n: int = map.grid_size
	for k in mini(built.size(), raw.size()):
		off = maxf(off, absf(built[k].y - raw[k]))
		off = maxf(off, absf(built[k].x - (float(manifest.origin) + (k % n) * float(manifest.cell))))
	check(built.size() == raw.size() and off < 1e-4, 'drawn ground has all %d Rust vertices, worst %.7f m off' % [built.size(), off])
	# Rays down onto the collision where nothing else stands.
	var space := walker_space()
	var cast := 0
	var miss := 0.0
	for probe in manifest.probes:
		if int(probe[3]) != 1: continue
		var x := float(probe[0])
		var z := float(probe[1])
		var h := float(probe[2])
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, h + 40.0, z), Vector3(x, h - 5.0, z))
		query.exclude = [lake.p.get_rid()]
		var hit := space.intersect_ray(query)
		cast += 1
		miss = maxf(miss, INF if hit.is_empty() else absf(float(hit.position.y) - h))
	check(cast >= 60 and miss < .01, '%d rays hit the collision at the Rust height, worst %.4f m' % [cast, miss])
	# Between vertices the collision follows the drawn triangles.
	var between := 0.0
	for k in 40:
		var x := -37.3 + k * 1.913
		var z := 18.7 - k * 0.871
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -20.0, z))
		query.exclude = [lake.p.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.collider.get_parent() == land:
			between = maxf(between, absf(float(hit.position.y) - float(map.drawn_height(x, z))))
	check(between < .01, 'collision between vertices follows the drawn ground (%.4f m)' % between)

func walker_space() -> PhysicsDirectSpaceState3D:
	return (lake.p as Node3D).get_world_3d().direct_space_state

## One lake at y 0: deep in the middle, the pad dry and near it.
func water(map, manifest: Dictionary) -> void:
	var level := float(manifest.water_level)
	check(map.water is Node3D and is_equal_approx((map.water as Node3D).global_position.y, level), 'water plane at y %.2f' % level)
	var c: Array = manifest.lake.centre
	check(float(map.height(float(c[0]), float(c[1]))) < level - 2.0, 'lake middle is over 2 m deep')
	check(float(map.shore(float(c[0]), float(c[1]))) < -10.0, 'lake middle is far from the shore')
	var s: Dictionary = map.spawn()
	var at: Vector3 = s.position
	var ground := float(map.height(at.x, at.z))
	var d := float(map.shore(at.x, at.z))
	check(ground > level + .2 and at.y >= ground and d > .5 and d <= 6.0, 'fishing pad dry at %.2f m, %.2f m from the water' % [ground, d])
	# The edge of the ground is all hills, so the one water plane shows only the lake.
	var n: int = map.grid_size
	var edge := INF
	for k in n:
		for xz in [Vector2(k, 0), Vector2(k, n - 1), Vector2(0, k), Vector2(n - 1, k)]:
			edge = minf(edge, float(map.heights[int(xz.y) * n + int(xz.x)]))
	check(edge > level + 2.0, 'map edge stands over the water (lowest %.1f m)' % edge)

## Each layer of placement.json is set down, and keeps its shore band.
func layers(map, manifest: Dictionary) -> void:
	var placement: Dictionary = map.placement
	for layer in ['trees', 'rocks', 'wood', 'reeds', 'cover']:
		var rows: Array = placement.get(layer, [])
		var band: Array = manifest.bands[layer]
		var outside := 0
		for p in map.placed_at.get(layer, []):
			var d := float(map.shore(p.x, p.z))
			if d < float(band[0]) - .01 or d > float(band[1]) + .01: outside += 1
		check(rows.size() == int(manifest.counts[layer]) and rows.size() > 0 and int(map.placed.get(layer, 0)) == rows.size() and outside == 0,
			'%s: %d of %d set down, all within shore %s m' % [layer, int(map.placed.get(layer, 0)), rows.size(), band])
	var near := 0
	var s: Vector3 = map.spawn().position
	for p in map.placed_at.trees + map.placed_at.rocks:
		if Vector2(p.x - s.x, p.z - s.z).length() < 5.5: near += 1
	check(near == 0, 'the pad is clear of trees and rocks')

## The angler walks the bank behind the pad on the generated ground.
func walk(map, manifest: Dictionary) -> void:
	walker = lake.p
	lake.call('_stand', map.spawn())
	for i in 20:
		await physics_frame
		walker.step(DT, true)
	check(walker.is_on_floor() and absf(walker.position.y - float(map.height(walker.position.x, walker.position.z))) < .1, 'angler stands on the pad')
	var travelled := 0.0
	var route: Array = manifest.walk
	for i in range(1, route.size()):
		var target := Vector2(float(route[i][0]), float(route[i][1]))
		var from := walker.position
		var reached := false
		var lowest := INF
		_key_w(true)
		for t in 360:
			await physics_frame
			var delta := target - Vector2(walker.position.x, walker.position.z)
			if delta.length() <= .2:
				reached = true
				break
			walker.rotation.y = atan2(-delta.x, -delta.y)
			walker.step(DT, true)
			lowest = minf(lowest, walker.position.y)
		_key_w(false)
		walker.velocity = Vector3.ZERO
		travelled += Vector2(walker.position.x - from.x, walker.position.z - from.z).length()
		check(reached and walker.is_on_floor() and lowest > -0.04, 'walked to %s on the bank (lowest %.2f m)' % [target, lowest])
	check(travelled > 6.0, 'walked %.1f m along the bank' % travelled)

## From the pad, short and full casts land in the lake and splash down.
func casts(map, manifest: Dictionary) -> void:
	lake.call('_stand', map.spawn())
	for i in 10:
		await physics_frame
		walker.step(DT, true)
	var fishing = lake.f
	if not fishing.bail_open: fishing.toggle_bail()
	for charge in [0.0, 0.7, 1.6]:
		fishing.click(true, walker, map)
		fishing.tick(charge, walker)
		fishing.click(false, walker, map)
		var target: Vector3 = fishing.target
		var depth := -float(map.height(target.x, target.z))
		# A mere touch drops the float at the edge, short of the casting water.
		check(fishing.phase == 'flight' and depth >= (.12 if charge == 0.0 else float(manifest.cast.shallowest) - .05) and not map.cast_blocked(target),
			'cast after %.1f s charge lands %.1f m out in %.2f m of water' % [charge, Vector2(target.x - walker.position.x, target.z - walker.position.z).length(), depth])
		fishing.tick(fishing.FLIGHT_S + .05, walker)
		check(fishing.phase == 'wait', 'the float splashed down and waits for a bite (%s)' % fishing.phase)
		fishing.cancel()
