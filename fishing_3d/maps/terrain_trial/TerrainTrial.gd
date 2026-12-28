extends 'res://maps/MapBase.gd'
## Rust 지형 시범 (terrain trial): a small valley lake whose ground, shore
## distance, masks and placement all come from the offline Rust generator
## tools/terrain_rs (heightmap, hydraulic and thermal erosion, lake basin,
## flow/wetness/slope masks, Poisson-disk placement), read here from
## maps/terrain_trial/data and built with the shared map pieces: ground() for
## the drawn ground and its walking collision, weather() for the water at
## y = 0, and the photoreal nature kit (maps/photoreal/NatureKit.gd) at the
## generated spots.
##
## It is a separate trial: it is not in MapCatalog and no other place
## changes. maps/terrain_trial/TerrainTrialLake.tscn opens the game on it
## (tools/terrain_rs/README.md). The look has not been through the
## reference-photo process in fishing_3d/AGENTS.md.

const ID := 'terrain_trial'
const DATA := 'res://maps/terrain_trial/data/'
const LOOK := 'res://maps/terrain_trial/look.json'
const NatureKit := preload('res://maps/photoreal/NatureKit.gd')
const Catalog := preload('res://maps/MapCatalog.gd')

## manifest.json as written by tools/terrain_rs.
var manifest: Dictionary = {}
var grid_size := 0
var grid_cell := 1.0
var grid_origin := 0.0
var heights := PackedFloat32Array()
var shores := PackedFloat32Array()
## Three planes of grid_size^2 bytes: slope, flow, wetness.
var mask_bytes := PackedByteArray()
var placement: Dictionary = {}
## Why the data did not load; empty when it did.
var load_error := ''
## Per layer of placement.json: how many pieces were set down, and where
## (x, ground height, z), for tests/RustTerrainTrial.gd.
var placed := {}
var placed_at := {}

## The photoreal look comes from this trial's own look.json, not from
## maps/photoreal (so the CI's per-place look sheets leave it alone).
func _enter_tree():
	place_id = ID
	walk_radius = 88.0
	if not scanned or not look.is_empty(): return
	if FileAccess.file_exists(LOOK):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOOK))
		if parsed is Dictionary: look = parsed
	stone_scan = str(look.get('stone', ''))
	Fidelity.rock_scan = str(look.get('rock', ''))

# --- Data ------------------------------------------------------------------

## Loads manifest, heights, shore distance, masks and placement once.
func loaded() -> bool:
	if grid_size > 0: return true
	if not load_error.is_empty(): return false
	var text := FileAccess.get_file_as_string(DATA + 'manifest.json')
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		load_error = 'manifest.json missing or unreadable'
		return false
	manifest = parsed
	var n := int(manifest.get('size', 0))
	var expect := n * n
	var h := _floats('height.bin', expect)
	var s := _floats('shore.bin', expect)
	var m := FileAccess.get_file_as_bytes(DATA + 'masks.bin')
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA + 'placement.json'))
	if n < 3 or h.size() != expect or s.size() != expect or m.size() != expect * 3 or not p is Dictionary:
		load_error = 'terrain data missing or the wrong size (run tools/terrain_rs)'
		return false
	heights = h
	shores = s
	mask_bytes = m
	placement = p
	grid_cell = float(manifest.get('cell', 1.0))
	grid_origin = float(manifest.get('origin', 0.0))
	grid_size = n
	return true

func _floats(file: String, count: int) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(DATA + file)
	if bytes.size() != count * 4: return PackedFloat32Array()
	return bytes.to_float32_array()

## Bilinear sample of a grid at world (x, z), clamped to its edge, exactly as
## the generator's Grid::sample.
func sample(values: PackedFloat32Array, x: float, z: float) -> float:
	if not loaded(): return 0.0
	var last := float(grid_size - 1)
	var fx := clampf((x - grid_origin) / grid_cell, 0.0, last)
	var fz := clampf((z - grid_origin) / grid_cell, 0.0, last)
	var i := mini(int(floor(fx)), grid_size - 2)
	var j := mini(int(floor(fz)), grid_size - 2)
	var u := fx - i
	var w := fz - j
	var k := j * grid_size + i
	var a: float = values[k] + (values[k + 1] - values[k]) * u
	var b: float = values[k + grid_size] + (values[k + grid_size + 1] - values[k + grid_size]) * u
	return a + (b - a) * w

## A mask (0 slope, 1 flow, 2 wetness) at the nearest vertex, 0..1.
func mask(plane: int, x: float, z: float) -> float:
	if not loaded(): return 0.0
	var i := clampi(roundi((x - grid_origin) / grid_cell), 0, grid_size - 1)
	var j := clampi(roundi((z - grid_origin) / grid_cell), 0, grid_size - 1)
	return mask_bytes[plane * grid_size * grid_size + j * grid_size + i] / 255.0

# --- Contract --------------------------------------------------------------

func height(x, z):
	return sample(heights, float(x), float(z))
func shore(x, z):
	return sample(shores, float(x), float(z))
func spawn() -> Dictionary:
	if not loaded(): return super()
	var s: Dictionary = manifest.spawn
	return {'position': Vector3(float(s.x), float(s.y), float(s.z)), 'yaw': float(s.yaw), 'pitch': float(s.pitch)}
func reset_point() -> Dictionary:
	return spawn()
## The reservoir's fish: this is a trial of the ground, not of the catch.
func species_weights() -> Array:
	return Catalog.find(Catalog.DEFAULT).get('species', [])
func ambience() -> Dictionary:
	return {'birds': -19.0, 'wind': -20.0, 'shore': -12.0, 'shore_stream': 'res://maps/audio/lapping_lake.ogg'}

## Leaf litter where it is dry and gentle, pebbles and wet mud at the
## waterline, in stream beds and on steep slopes; darker where it is wet.
func ground_color(x, z) -> Color:
	var slope := mask(0, x, z) * 1.5
	var wet := mask(2, x, z)
	var flow := mask(1, x, z)
	var d := float(shore(x, z))
	var c := Color('6f7650').lerp(Color('59684a'), smoothstep(6.0, 40.0, d))
	c = c.lerp(Color('7c7262'), smoothstep(.45, .9, slope))
	c = c.lerp(Color('4f4a40'), wet * .55)
	var mottle := .92 + .08 * sin(x * .23 + z * .31) * cos(z * .37 - x * .145)
	var out := c.lerp(Color.WHITE, .1) * mottle
	# Alpha 1 picks the main texture (litter), 0 the alt (pebbles).
	var bare := maxf(1.0 - smoothstep(.4, 1.8, absf(d)), maxf(smoothstep(.55, 1.0, slope), smoothstep(.45, .7, flow)))
	out.a = 1.0 - bare
	if scanned:
		var n: float = noise.get_noise_2d(x * 3.0, z * 3.0)
		var wetc := Color('4a463f')
		var pebbles := Color('c6bfae').lerp(Color('a8a294'), .5 + .5 * n)
		var land := Color('8b9d68').lerp(Color('758a58'), .5 + .5 * n)
		var tint := wetc.lerp(pebbles, smoothstep(-.35, .15, d))
		tint = tint.lerp(land, smoothstep(1.6, 3.8, d) * (1.0 - smoothstep(.5, .9, slope)))
		tint = tint.lerp(wetc, wet * .35)
		out = Color(tint.r, tint.g, tint.b, out.a) * mottle
	return out

# --- Building --------------------------------------------------------------

func _ready():
	if not loaded():
		push_error('terrain trial: ' + load_error)
		return
	var half := (grid_size - 1) * grid_cell * .5
	if absf(grid_origin + half) > 1e-4:
		push_error('terrain trial: the grid must be centred on the origin')
		return
	_seed_construction(int(manifest.get('seed', 1)))
	noise.seed = int(manifest.get('seed', 1)) % 100000
	noise.frequency = .05
	set_wind(Vector2(-.6, .8), .32)
	ground(grid_size - 1, grid_cell, preload('res://nature/forest_floorDiffuse.webp'), preload('res://nature/forest_floornor_gl.webp'), .27, .55,
		[preload('res://nature/rocky_terrain_02Diffuse.webp'), preload('res://nature/rocky_terrain_02nor_gl.webp'), .35, 1.4])
	weather({
		'horizon': Vector3(.86, .85, .80), 'zenith': Vector3(.34, .49, .68),
		'cloud_light': Vector3(1, .97, .92), 'cloud_dark': Vector3(.64, .67, .72), 'cover': Vector2(.32, .70),
		'ambient': Color('d4d4c6'), 'ambient_energy': .8,
		'fog': .0032, 'fog_color': Color('bcc4be'), 'sun_scatter': .1,
		'sun_angle': Vector3(-30, -40, 0), 'sun_color': Color('ffe4bc'), 'sun_energy': 1.1,
		'deep': Vector3(.04, .1, .1), 'shallow': Vector3(.09, .15, .12),
		'reflect_far': Vector3(.8, .84, .8), 'reflect_near': Vector3(.6, .68, .64),
		'murk': 1.0, 'water_size': 230.0,
		'tonemap': Environment.TONE_MAPPER_FILMIC, 'exposure': 1.02, 'white': 6.0, 'bloom': .16,
	})
	# Hills beyond the generated ground, so its edge is not the horizon.
	ridges(Vector3.ZERO, 165.0, -PI * .98, PI * .98, 42.0, '4a5a42', .55, 160, 5.0)
	ridges(Vector3.ZERO, 290.0, -PI * .98, PI * .98, 95.0, '5d6b5a', .5, 160, 11.0)
	set_down()
	life()

## Every placement.json layer, as the nature kit, on the drawn ground.
func set_down() -> void:
	for layer in ['trees', 'rocks', 'wood', 'reeds', 'cover']:
		placed[layer] = 0
		placed_at[layer] = []
	var cover := {}
	for layer in ['reeds', 'cover']:
		for row in placement.get(layer, []):
			var kind := str(row[0])
			if not cover.has(kind): cover[kind] = []
			cover[kind].append(row)
			_mark(layer, float(row[1]), float(row[2]))
	var wetland: Variant = NatureKit._wetland()
	for kind in cover:
		var m: Array = NatureKit.mesh(kind)
		if m.is_empty(): continue
		var poses := []
		for row in cover[kind]:
			var x := float(row[1])
			var z := float(row[2])
			var b := Basis(Vector3.UP, float(row[3])).scaled(Vector3.ONE * float(row[4]))
			poses.append(Transform3D(b, Vector3(x, drawn_height(x, z) - .06, z)) * m[1])
		if wetland != null and wetland.has(kind):
			wetland.batch_cover(self, kind, poses, 150.0)
		else:
			var node: MultiMeshInstance3D = batch(m[0], poses, null)
			node.visibility_range_end = 150.0
			node.visibility_range_end_margin = 10.0
	for row in placement.get('rocks', []):
		var rock := NatureKit.piece(str(row[0]), float(row[4]))
		if rock == null: continue
		var x := float(row[1])
		var z := float(row[2])
		rock.rotation.y = float(row[3])
		rock.position = Vector3(x, drawn_height(x, z) - .12 * float(row[4]), z)
		kit_settle(rock)
		add_child(rock)
		NatureKit.wet(rock, 0.0, .3)
		for mesh in rock.find_children('*', 'MeshInstance3D', true, false):
			(mesh as MeshInstance3D).visibility_range_end = 170.0
		_mark('rocks', x, z)
	for row in placement.get('wood', []):
		var kind := str(row[0])
		var piece := NatureKit.piece(kind, NatureKit.height_of(kind) * float(row[4]))
		if piece == null: continue
		var x := float(row[1])
		var z := float(row[2])
		piece.rotation.y = float(row[3])
		piece.position = Vector3(x, drawn_height(x, z) - .25, z)
		var spec: Dictionary = NatureKit.kit().pieces[kind]
		if kind == 'log': _lay_log(piece, float(spec.max[0]))
		elif kind == 'stump': _seat_stump(piece, float(spec.max[0]))
		kit_settle(piece)
		add_child(piece)
		for mesh in piece.find_children('*', 'MeshInstance3D', true, false):
			(mesh as MeshInstance3D).visibility_range_end = 130.0
		_mark('wood', x, z)
	for row in placement.get('trees', []):
		var tree := NatureKit.piece(str(row[0]), float(row[4]))
		if tree == null: continue
		var x := float(row[1])
		var z := float(row[2])
		tree.rotation.y = float(row[3])
		tree.position = Vector3(x, drawn_height(x, z) - .25, z)
		kit_settle(tree)
		add_child(tree)
		for mesh in tree.find_children('*', 'MeshInstance3D', true, false):
			(mesh as MeshInstance3D).visibility_range_end = 280.0
		solid(tree.position + Vector3.UP * 2.0, Vector3(.5, 5, .5))
		_mark('trees', x, z)
	for mat in NatureKit.foliage_materials(): windy(mat)

func _mark(layer: String, x: float, z: float) -> void:
	placed[layer] += 1
	placed_at[layer].append(Vector3(x, height(x, z), z))

## Midges over the margin and fish rising in the lake.
func life() -> void:
	drift('motes', Vector3(0, 1.2, 4), Vector3(18, 1, 12), 40, {'blink': 0.0, 'color': Color('fff4d6'), 'size': .018, 'wander': .9, 'rise': .3, 'strength': .45})
	fish_rises(scan_rise_spots(60, 2.5, -1.0), 8.0, .25, Color('6a6450'))
