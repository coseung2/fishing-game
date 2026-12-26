extends Node3D
## The stone weir (돌살) on the tidal flat: the ring wall of scanned boulders,
## its walk-through collision, the pool's fish, the egret, the sounds and the
## two [E] actions. Rules and state live in scripts/fishing/Weir.gd, saving in
## scripts/records/WeirLog.gd; this node only draws and answers what the flat's
## terrain and the tide do. It is attached by maps/TidalFlat.gd alone.

const Weir := preload("res://scripts/fishing/Weir.gd")
const WeirLog := preload("res://scripts/records/WeirLog.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const TidalWorks := preload("res://maps/photoreal/TidalWorks.gd")
const TidalLife := preload("res://maps/TidalLife.gd")
const Specimen := preload("res://Specimen.gd")
const Kit := preload("res://ui/Kit.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")

const STONE_NAMES := ["boulder_0", "boulder_1", "boulder_2", "boulder_3", "boulder_4", "boulder_5", "stone_0", "stone_1"]
## A shader and a scan for each rock piece: assets/photoreal/<name>_diff/_nor/_arm.
const BUILD_SEED := 771903
const REPAIR_TIME := 0.55
## Unbound (just looked at, not played): mid-flood, fish in the pool.
const PREVIEW_MINUTE := 500.0
const RATE := 22050

var _world: Node = null
var _state: Weir = null
var _weights: Array = []
var _catalog: Array = []
var _log: WeirLog = null
var _clock = null
var _day := -1
var _last_clock_min := -1.0
var _bound := false
var _preview_minute := NAN
var _save_told := false

## The eight scanned rock kinds: {name, mesh, box, lower, upper}.
var _kinds: Array[Dictionary] = []
## Kept wall columns: {slot, angle, ground, top_y, perch_down, top_h}.
var _cols := {}
var _top_cols: Array = [[], [], [], [], [], [], [], []]
var _top_nodes: Array = []
var _top_ref := {}
## The top stone transforms last handed to the MultiMeshes, by column slot.
var _top_shown := {}
var _repair_anim := {}
var _wall_body: StaticBody3D = null

var _fish_nodes: Array = []
var _fish_top: Array = []
var _fish_rate: Array = []
var _wake_timer: Array = []
var _fx_rng := RandomNumberGenerator.new()
var _swim_t := 0.0

var _bird_node: MultiMeshInstance3D = null
var _bird_mat: ShaderMaterial = null
var _bird_slot := -1
var _bird_x := 0.0
var _bird_z := 0.0
var _bird_yaw := 0.0
var _bird_t := 0.0
var _night_set := -1.0

var _keycap: PanelContainer = null

var _splash_clips: Array[AudioStreamWAV] = []
var _thud_clip: AudioStreamWAV = null
var _roll_clip: AudioStreamWAV = null
var _leak_clip: AudioStreamWAV = null
var _splash_players: Array[AudioStreamPlayer3D] = []
var _splash_next := 0
var _thud_player: AudioStreamPlayer3D = null
var _roll_player: AudioStreamPlayer3D = null
var _leak_player: AudioStreamPlayer3D = null


# --- Build (inside the map's make(), possibly off the main thread) ------------------

func setup(world) -> void:
	_world = world
	_fx_rng.seed = 441019
	_weights = world.species_weights()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	_catalog = parsed if parsed is Array else []
	_load_kinds()
	_build_wall()
	_build_bird()
	_build_sounds()
	_state = Weir.new()
	_state.setup(_weights, _catalog, PREVIEW_MINUTE)
	_apply_stones()
	_build_fish_nodes()
	_update_bird()


func _load_kinds() -> void:
	_kinds.clear()
	var scene: PackedScene = load("res://assets/photoreal/basalt_boulders.glb") as PackedScene
	if scene == null: return
	var root: Node = scene.instantiate()
	for name in STONE_NAMES:
		var found: Node = root.find_child(name, true, false)
		if found == null:
			for child in root.find_children("*", "MeshInstance3D", true, false):
				if String(child.name) == name or String(child.name).begins_with(name + "_"):
					found = child
					break
		if found is MeshInstance3D and (found as MeshInstance3D).mesh != null:
			var mesh: Mesh = (found as MeshInstance3D).mesh
			_kinds.append({"name": name, "mesh": mesh, "box": mesh.get_aabb(), "lower": _stone_material(name, true), "upper": _stone_material(name, false)})
	root.free()


func _stone_material(scan: String, lower: bool) -> Material:
	if _world != null and _world.scanned:
		var more: Dictionary
		if lower:
			# Tidal band with weed and barnacle crusts on the foot stones.
			more = {"grained": 1.0, "scale": 1.0, "tint": Color(1.0, 1.0, 1.0), "rough": .9, "shine": .2, "relief": 1.2,
				"weed_top": .28, "shell_scale": .30, "wet_cover": .62, "silt": .65, "silt_top": .42}
		else:
			more = {"grained": 1.0, "scale": 1.0, "tint": Color(1.04, 1.01, .96), "rough": .93, "shine": .1, "relief": 1.2,
				"silt": .22, "silt_top": .85}
		var m: Material = TidalWorks.coat(_world, scan, Color.WHITE, more)
		if m != null: return m
	var fallback := StandardMaterial3D.new()
	var pf: String = "res://assets/photoreal/%s_diff.webp" % scan
	if ResourceLoader.exists(pf): fallback.albedo_texture = load(pf)
	fallback.albedo_color = Color(.68, .64, .58) if lower else Color(.76, .72, .66)
	fallback.roughness = .92
	return fallback


func _pitch() -> float:
	return TAU * (Weir.R_IN + 0.375) / float(Weir.COLUMNS)


## One stone of kind `k`, its horizontal box inside the column pitch, set with
## the bottom of its own mesh at `bottom_y` and its AABB centred on the column
## line at `angle`/`radius`.
func _place_stone(k: int, box: AABB, angle: float, radius: float, bottom_y: float, h: float, w: float, d: float, yaw: float) -> Dictionary:
	var size := Vector3(maxf(box.size.x, .001), maxf(box.size.y, .001), maxf(box.size.z, .001))
	var wa := absf(cos(yaw))
	var sa := absf(sin(yaw))
	var t_ext := w * wa + d * sa
	var r_ext := w * sa + d * wa
	var max_t: float = maxf(0.2, _pitch() - 0.06)
	if t_ext > max_t:
		var f := max_t / t_ext
		w *= f
		d *= f
		t_ext = max_t
		r_ext *= f
	var scale := Vector3(w / size.x, h / size.y, d / size.z)
	var theta := -(angle + PI * 0.5) + yaw
	var rot := Basis(Vector3.UP, theta)
	var c_local := Vector3((box.position.x + box.end.x) * .5 * scale.x, 0.0, (box.position.z + box.end.z) * .5 * scale.z)
	var off := rot * c_local
	var center := Vector2(Weir.SITE.x + cos(angle) * radius, Weir.SITE.y + sin(angle) * radius)
	var origin := Vector3(center.x - off.x, bottom_y - box.position.y * scale.y, center.y - off.z)
	return {"xf": Transform3D(rot.scaled_local(scale), origin), "top": bottom_y + h, "h": h, "w": w, "d": d, "r_ext": r_ext, "scale": scale, "box": box}


func _column_ground(angle: float, radius: float) -> float:
	var c := Vector2(Weir.SITE.x + cos(angle) * radius, Weir.SITE.y + sin(angle) * radius)
	var t := Vector2(-sin(angle), cos(angle))
	var r := Vector2(cos(angle), sin(angle))
	var low: float = Shape.height(c.x, c.y)
	for k in 4:
		var a: float = TAU * k / 4.0
		var off := t * cos(a) * 0.26 + r * sin(a) * 0.24
		low = minf(low, Shape.height(c.x + off.x, c.y + off.y))
	return low


func _build_wall() -> void:
	if _kinds.size() == 0: return
	var lower: Array = [[], [], [], [], [], [], [], []]
	var upper: Array = [[], [], [], [], [], [], [], []]
	var rng := RandomNumberGenerator.new()
	rng.seed = BUILD_SEED
	var kind_count := _kinds.size()
	for slot in Weir.COLUMNS:
		if Weir.column_at_entrance(slot): continue
		var angle := Weir.column_angle(slot)
		# Course 1: the foot stone, bedded in the mud.
		var k1 := rng.randi() % kind_count
		var h1 := rng.randf_range(0.29, 0.38)
		var w1 := rng.randf_range(0.50, 0.60)
		var d1 := rng.randf_range(0.46, 0.56)
		var yaw1 := rng.randf_range(-.12, .12)
		var r1_guess := w1 * absf(sin(yaw1)) + d1 * absf(cos(yaw1))
		var rad1: float = Weir.R_IN + 0.05 + r1_guess * 0.5 + rng.randf_range(-.02, .02)
		var ground := _column_ground(angle, rad1)
		var base_bottom := ground - 0.035
		var s1 := _place_stone(k1, _kinds[k1].box, angle, rad1, base_bottom, h1, w1, d1, yaw1)
		lower[k1].append(s1.xf)
		# Course 2: rests on the foot stone, slightly battered in.
		var k2 := rng.randi() % kind_count
		var target_top := rng.randf_range(0.66, 0.82)
		var h2 := maxf(0.22, target_top - h1)
		var w2 := rng.randf_range(0.46, 0.57)
		var d2 := rng.randf_range(0.42, 0.52)
		var yaw2 := rng.randf_range(-.12, .12)
		var r2_guess := w2 * absf(sin(yaw2)) + d2 * absf(cos(yaw2))
		var rad2: float = rad1 - 0.02 + rng.randf_range(-.022, .022)
		# The stones' own ends are rounded: seat each a little into the one
		# below so they show contact, not a gap.
		var seat2 := float(s1.top) - 0.062
		# Keep the wall inside the stated height band for every column.
		var top_rel := seat2 + h2 - ground
		if top_rel > 0.80: h2 = maxf(0.20, h2 - (top_rel - 0.80))
		if top_rel < 0.54: h2 += 0.54 - top_rel
		var s2 := _place_stone(k2, _kinds[k2].box, angle, rad2, seat2, h2, w2, d2, yaw2)
		# Some columns carry a cap stone: the top that can roll off.
		var top_h := float(s2.h)
		var top_xf: Transform3D = s2.xf
		var top_k := k2
		var prev_top := float(s1.top)
		var top_ref_y := float(s2.top)
		var cap_roll := rng.randf()
		var cap_h := 0.0
		if cap_roll < .45:
			cap_h = rng.randf_range(0.10, 0.16)
			var total_rel := float(s2.top) + cap_h - 0.045 - ground
			if total_rel <= 0.885:
				var k3 := rng.randi() % kind_count
				var w3 := rng.randf_range(0.38, 0.48)
				var d3 := rng.randf_range(0.34, 0.44)
				var yaw3 := rng.randf_range(-.14, .14)
				var rad3: float = rad2 + rng.randf_range(-.018, .018)
				var s3 := _place_stone(k3, _kinds[k3].box, angle, rad3, float(s2.top) - 0.045, cap_h, w3, d3, yaw3)
				# The middle stone becomes a fixed upper stone; the cap is the top.
				upper[k2].append(s2.xf)
				top_k = k3
				top_xf = s3.xf
				top_h = cap_h
				prev_top = float(s2.top)
				top_ref_y = float(s3.top)
			else:
				cap_h = 0.0
		# Fallen transform: the top stone lying on the mud inside the ring.
		var fp := Weir.fallen_spot(slot)
		var fg: float = Shape.height(fp.x, fp.y)
		var lie := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-.42, .42)) * Basis(Vector3.BACK, rng.randf_range(-.36, .36))
		var fallen := _lying_xf(top_k, top_xf, lie, fp, fg)
		# Perch heights for the egret: top, and the course below it.
		_cols[slot] = {"slot": slot, "angle": angle, "ground": ground, "top_y": top_ref_y, "perch_down": prev_top, "top_h": top_h}
		_top_cols[top_k].append({"slot": slot, "upright": top_xf, "fallen": fallen})
	# One MultiMesh per stone kind for the foot stones, and one for the dry
	# stones: the fixed upper courses and the movable top stones together.
	for k in kind_count:
		if not (lower[k] as Array).is_empty():
			_make_mm(k, "Weir_lower_%d" % k, lower[k], _kinds[k].lower)
	for k in kind_count:
		var cols: Array = _top_cols[k]
		var poses: Array = []
		for one: Transform3D in upper[k]: poses.append(one)
		var offset: int = poses.size()
		for entry: Dictionary in cols: poses.append(entry.upright)
		if poses.is_empty():
			_top_nodes.append(null)
			continue
		var node := _make_mm(k, "Weir_upper_%d" % k, poses, _kinds[k].upper)
		_top_nodes.append(node)
		var idx := offset
		for entry: Dictionary in cols:
			_top_ref[int(entry.slot)] = {"kind": k, "idx": idx, "upright": entry.upright, "fallen": entry.fallen}
			idx += 1
	_build_collision()


## The stone's upright scale and rotation, laid on the mud at `fp`.
func _lying_xf(k: int, upright: Transform3D, lie: Basis, fp: Vector2, ground: float) -> Transform3D:
	var box: AABB = _kinds[k].box
	var scale := upright.basis.get_scale()
	var rot := lie * Basis(Vector3.UP, 0.0)
	# Scaled box corners in the stone's own frame, rotated onto the mud.
	var low := INF
	for ix in 2:
		for iy in 2:
			for iz in 2:
				var lx: float = (box.end.x if ix == 1 else box.position.x) * scale.x
				var ly: float = (box.end.y if iy == 1 else box.position.y) * scale.y
				var lz: float = (box.end.z if iz == 1 else box.position.z) * scale.z
				var corner: Vector3 = rot * Vector3(lx, ly, lz)
				low = minf(low, corner.y)
	var cx: float = (box.position.x + box.end.x) * .5 * scale.x
	var cz: float = (box.position.z + box.end.z) * .5 * scale.z
	var hc: Vector3 = rot * Vector3(cx, 0.0, cz)
	return Transform3D(rot.scaled_local(scale), Vector3(fp.x - hc.x, ground - low - 0.02, fp.y - hc.z))


func _make_mm(k: int, node_name: String, poses: Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _kinds[k].mesh
	mm.instance_count = poses.size()
	for i in poses.size():
		mm.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = mat
	# No shadow pass: the wall's stones keep their AO and cast none (the frame
	# cost of a visible weir stays within its budget).
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(Weir.SITE.x - 11.0, -2.0, Weir.SITE.y - 11.0), Vector3(22.0, 5.0, 22.0))
	add_child(node)
	return node


func _build_collision() -> void:
	_wall_body = StaticBody3D.new()
	_wall_body.name = "TidalWeir_wall"
	add_child(_wall_body)
	var d := TAU / float(Weir.COLUMNS)
	var a0 := Weir.entrance_angle() + d
	var a1 := Weir.entrance_angle() + TAU - d
	const SEGS := 18
	var span := a1 - a0
	var radius: float = Weir.R_IN + 0.33
	for s in SEGS:
		var step := span / SEGS
		var mid := a0 + step * (s + 0.5)
		var c := Vector2(Weir.SITE.x + cos(mid) * radius, Weir.SITE.y + sin(mid) * radius)
		var g: float = Shape.height(c.x, c.y)
		var length: float = 2.0 * radius * sin(step * 0.5) + 0.05
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 1.0, length)
		col.shape = box
		col.transform = Transform3D(Basis(Vector3.UP, -mid), Vector3(c.x, g + 0.34, c.y))
		_wall_body.add_child(col)


func _build_bird() -> void:
	if _world == null: return
	# The egret perches on the kept column nearest the pool side, facing it.
	var pool_angle := atan2(Weir.POOL.y - Weir.SITE.y, Weir.POOL.x - Weir.SITE.x)
	var best := -1
	var best_d := 999.0
	for slot: int in _cols:
		var diff := absf(wrapf(float(_cols[slot].angle) - pool_angle, -PI, PI))
		if diff < best_d:
			best_d = diff
			best = slot
	if best < 0: return
	_bird_slot = best
	var angle: float = _cols[best].angle
	var c := Vector2(Weir.SITE.x + cos(angle) * (Weir.R_IN + 0.30), Weir.SITE.y + sin(angle) * (Weir.R_IN + 0.30))
	_bird_x = c.x
	_bird_z = c.y
	var toward := Vector2(Weir.POOL.x - c.x, Weir.POOL.y - c.y)
	_bird_yaw = atan2(-toward.x, -toward.y)
	_bird_mat = ShaderMaterial.new()
	_bird_mat.shader = load("res://maps/photoreal/TidalBird.gdshader")
	_bird_mat.set_shader_parameter("neck", TidalLife.BIRDS.egret.neck)
	_bird_mat.set_shader_parameter("dip", TidalLife.BIRDS.egret.dip)
	_bird_mat.set_shader_parameter("mottled", 0.0)
	_bird_mat.set_shader_parameter("kind", 0.0)
	_bird_mat.set_shader_parameter("wet", 0.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = TidalLife._bird("egret", false)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _bird_yaw).scaled(Vector3.ONE * .86), Vector3(_bird_x, float(_cols[best].top_y) - 0.02, _bird_z)))
	mm.set_instance_custom_data(0, Color(.22, 0.0, 0.0, .42))
	_bird_node = MultiMeshInstance3D.new()
	_bird_node.name = "Weir_egret"
	_bird_node.multimesh = mm
	_bird_node.material_override = _bird_mat
	_bird_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bird_node.custom_aabb = AABB(Vector3(_bird_x - 2.0, -1.0, _bird_z - 2.0), Vector3(4.0, 4.0, 4.0))
	add_child(_bird_node)


func _build_sounds() -> void:
	_splash_clips = [_clip_splash(17), _clip_splash(53)]
	_thud_clip = _clip_thud(31)
	_roll_clip = _clip_roll(43)
	_leak_clip = _clip_leak(61, 2.6)
	_splash_players.clear()
	for i in 2:
		var p := _sound_player(4.5, 38.0, -3.0)
		_splash_players.append(p)
	_thud_player = _sound_player(4.0, 30.0, -2.0)
	_thud_player.stream = _thud_clip
	_roll_player = _sound_player(4.0, 32.0, -5.0)
	_roll_player.stream = _roll_clip
	_leak_player = _sound_player(3.6, 28.0, -15.0)
	_leak_player.stream = _leak_clip
	_leak_player.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_leak_player.stream.loop_begin = 0
	_leak_player.stream.loop_end = int(2.6 * RATE) - 1


func _sound_player(unit: float, reach: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = unit
	p.max_distance = reach
	p.volume_db = db
	p.attenuation_filter_cutoff_hz = 6000
	p.attenuation_filter_db = -18
	add_child(p)
	return p


# --- Sounds (all synthesised here; no external recordings) ------------------------

static func _sound(seconds: float, wave: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(seconds * RATE)
	data.resize(count * 2)
	for i in count:
		var v: float = wave.call(i / float(RATE))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


## A body breaking the pool's surface: a low plop under a short noisy splash.
static func _clip_splash(seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var state := [0.0, 0.0, 0.0]
	return _sound(0.42, func(t: float) -> float:
		var n: float = rng.randf_range(-1.0, 1.0)
		state[0] = lerpf(float(state[0]), n, 0.22)
		state[1] = lerpf(float(state[1]), n, 0.06)
		var hiss: float = float(state[0]) - float(state[1])
		var env: float = exp(-t * 10.0) * minf(1.0, t / 0.010)
		var u: float = clampf(t / 0.42, 0.0, 1.0)
		var plop: float = sin(TAU * lerpf(250.0, 105.0, u) * t) * exp(-t * 15.0) * 0.55 * minf(1.0, t / 0.02)
		return hiss * env * 2.1 + plop)


## A stone seated home: a dull, short low knock with a little grit.
static func _clip_thud(seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return _sound(0.30, func(t: float) -> float:
		var env: float = exp(-t * 12.0)
		var body: float = sin(TAU * 82.0 * t) * env * (0.82 + 0.18 * sin(TAU * 37.0 * t))
		var knock: float = sin(TAU * 140.0 * t) * exp(-t * 34.0) * 0.45
		var grit: float = rng.randf_range(-1.0, 1.0) * exp(-t * 70.0) * 0.28
		return body * 0.85 + knock + grit)


## A stone rolling down the wall to the mud: rumbling grinds and a few knocks.
static func _clip_roll(seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var low := [0.0]
	var knocks: Array = [[0.04, 0.9], [0.15, 0.7], [0.27, 0.85], [0.39, 0.55]]
	return _sound(0.62, func(t: float) -> float:
		var n: float = rng.randf_range(-1.0, 1.0)
		low[0] = lerpf(float(low[0]), n, 0.045)
		var env: float = exp(-t * 5.5) * minf(1.0, t / 0.02)
		var out: float = float(low[0]) * env * 1.3
		for k: Array in knocks:
			var s: float = t - float(k[0])
			if s >= 0.0 and s < 0.09:
				out += sin(TAU * 150.0 * s) * exp(-s * 40.0) * float(k[1]) * 0.65
				out += rng.randf_range(-1.0, 1.0) * exp(-s * 80.0) * float(k[1]) * 0.25
		return out)


## Water seeping between stones: a soft trickle with small gurgles, looped.
static func _clip_leak(seed_value: int, seconds: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(seconds * RATE)
	var raw := PackedFloat32Array()
	raw.resize(count)
	var lp := 0.0
	var hp := 0.0
	var bubbles: Array = []
	for i in 26:
		bubbles.append([rng.randf() * seconds, rng.randf_range(280.0, 900.0), rng.randf_range(.08, .35), rng.randf_range(.04, .09), rng.randf_range(.015, .05)])
	for i in count:
		var t := i / float(RATE)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.35)
		hp = lerpf(hp, n, 0.04)
		var band := lp - hp
		var lfo := 0.62 + 0.38 * sin(TAU * t / seconds * 3.0 + 1.1) * sin(TAU * t / seconds * 7.0)
		var v := band * 0.55 * lfo
		for b: Array in bubbles:
			var s: float = t - (float(b[0]) if float(b[0]) <= t else float(b[0]) - seconds)
			if s >= 0.0 and s < float(b[2]):
				v += sin(TAU * float(b[1]) * (1.0 + 3.0 * s) * s) * exp(-s * (18.0 / maxf(float(b[2]), .02))) * float(b[3])
		raw[i] = clampf(v, -.95, .95)
	# Cross-fade the tail into the head so the loop has no seam.
	var fade := mini(int(0.12 * RATE), count / 4)
	for i in fade:
		var u := i / float(fade)
		raw[i] = lerpf(raw[count - fade + i], raw[i], u)
		raw[count - fade + i] *= (1.0 - u * 0.3)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(raw[i], -1.0, 1.0) * 28000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


func _ready_sound(p: AudioStreamPlayer3D, clip: AudioStreamWAV, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not _is_audible(): return
	if clip == null or p == null: return
	p.stream = clip
	p.position = at
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _is_audible() -> bool:
	return _world != null and bool(_world.get("audible"))


func _play_splash(at: Vector3, db := -2.0) -> void:
	if not _is_audible() or _splash_clips.is_empty(): return
	var p: AudioStreamPlayer3D = _splash_players[_splash_next % _splash_players.size()]
	_splash_next += 1
	_ready_sound(p, _splash_clips[_splash_next % _splash_clips.size()], at, db, _fx_rng.randf_range(.9, 1.12))


func _play_thud(at: Vector3) -> void:
	_ready_sound(_thud_player, _thud_clip, at, 0.0, _fx_rng.randf_range(.93, 1.06))


func _play_roll(at: Vector3) -> void:
	_ready_sound(_roll_player, _roll_clip, at, 0.0, _fx_rng.randf_range(.92, 1.08))


# --- Binding to the save and the clock --------------------------------------------

## Called by the tidal flat on arrival (Lake._arrive): loads the weir's own
## book beside the save and follows the outing's clock. `day` overrides the
## calendar day number for trials.
func bind(save_path: String, clock, day := -1) -> void:
	_clock = clock
	_day = day if day >= 0 else floori(Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system()) / 86400.0)
	_log = WeirLog.new(WeirLog.path_for(save_path))
	_state = Weir.new()
	var minute := _absolute_minute()
	if _log.has_data():
		_state.restore(_log.data, _weights, _catalog, minute)
	else:
		_state.setup(_weights, _catalog, minute)
	_bound = true
	_preview_minute = NAN
	_last_clock_min = fposmod(float(clock.minute), 1440.0) if clock != null else -1.0
	_state.events.clear()
	_sync_after_state()
	if not _log.locked:
		if _log.data.is_empty() or JSON.stringify(_state.to_state()) != JSON.stringify(_log.data):
			_save_state()
	elif not _log.notice.is_empty() and not _save_told:
		_save_told = true
		var host := _host()
		if host != null and host.has_method("notify"): host.notify(_log.notice)


## Shows the weir at an exact absolute game minute with no save (photographs).
func preview_minute(abs_minute: float) -> void:
	if not is_finite(abs_minute): return
	_preview_minute = abs_minute
	_bound = false
	_state = Weir.new()
	_state.setup(_weights, _catalog, abs_minute)
	_state.events.clear()
	_sync_after_state()


func _absolute_minute() -> float:
	if _clock == null:
		return _preview_minute if is_finite(_preview_minute) else PREVIEW_MINUTE
	var m := fposmod(float(_clock.minute), 1440.0)
	if _last_clock_min >= 0.0 and m + 600.0 < _last_clock_min:
		_day += 1
	_last_clock_min = m
	return float(_day) * 1440.0 + m


func _host() -> Node:
	if _world == null: return null
	var p: Node = _world.get_parent()
	if p != null and p.has_method("landed") and p.get("f") != null and p.get("p") != null:
		return p
	return null


func _save_state() -> bool:
	if _log == null: return true
	if _log.locked:
		return false
	var ok: bool = _log.save(_state.to_state())
	if not ok and not _save_told and _log.notice != WeirLog.UNREAD:
		_save_told = true
		var host := _host()
		if host != null and host.has_method("notify"): host.notify(_log.UNSAVED)
	return ok


func _sync_after_state() -> void:
	_apply_stones()
	_build_fish_nodes()
	_repair_anim.clear()
	_update_bird()


# --- Per frame --------------------------------------------------------------------

func _process(dt: float) -> void:
	if _state == null or not _state.ready(): return
	var host := _host()
	if _bound and _clock != null:
		var minute := _absolute_minute()
		var ev: Array[Dictionary] = _state.tick(minute, _weights, _catalog)
		if not ev.is_empty(): _handle_events(ev)
	# Fish move; the angler coming near puts them up.
	var angler := Vector3.INF
	var has_angler := false
	var player = null
	if host != null:
		player = host.get("p")
		if player != null:
			angler = player.global_position
			has_angler = host.get("screen") == "play"
	var cue: Dictionary = _state.swim(minf(dt, 0.1), angler, has_angler and player != null)
	if bool(cue.get("darted", false)):
		for pt: Vector2 in cue.get("splashes", []):
			_splash_at(Vector3(pt.x, 0.0, pt.y), .16, -.3)
	_update_fish_visuals(dt)
	_update_repair(dt)
	_update_bird()
	_update_leak()
	_ensure_keycap(host)
	_update_prompt(host)
	_swim_t += dt


func _handle_events(events: Array) -> void:
	var rebuild := false
	for ev: Dictionary in events:
		match str(ev.get("kind", "")):
			"release":
				_splash_at(Vector3(Weir.POOL.x, 0.0, Weir.POOL.y), .22, -1.0)
			"enter":
				rebuild = true
				_splash_at(Vector3(Weir.POOL.x, 0.0, Weir.POOL.y), .18, -2.0)
			"fall":
				var slot := int(ev.get("slot", -1))
				_repair_anim.erase(slot)
				_apply_stone_slot(slot)
				var c := Weir.column_center(slot, Weir.R_IN + 0.30)
				_play_roll(Vector3(c.x, 0.4, c.y))
			"escape":
				var lost: Array = ev.get("indices", [])
				if not lost.is_empty():
					for idx: int in lost:
						var one: Dictionary = _state.fish_at(idx)
						if one.is_empty(): continue
						var pt: Vector2 = one.pos
						_splash_at(Vector3(pt.x, 0.0, pt.y), .16, -4.0)
	_apply_stones()
	if rebuild: _build_fish_nodes()
	_save_state()


func _splash_at(at: Vector3, force: float, db: float) -> void:
	if _world != null:
		if _world.has_method("splash_burst"): _world.splash_burst(at, force, .35)
		if _world.has_method("touch_water"): _world.touch_water(at, force * .7)
	_play_splash(at, db)


# --- Stones -----------------------------------------------------------------------

func _apply_stones() -> void:
	if _state == null: return
	for slot: int in _top_ref:
		if _repair_anim.has(slot): continue
		_apply_stone_slot(slot)


func _set_top(slot: int, idx: int, xf: Transform3D) -> void:
	_top_shown[slot] = xf
	if not _top_ref.has(slot): return
	var ref: Dictionary = _top_ref[slot]
	var node: MultiMeshInstance3D = _top_nodes[int(ref.kind)]
	if node != null: node.multimesh.set_instance_transform(idx, xf)


func _apply_stone_slot(slot: int) -> void:
	if not _top_ref.has(slot): return
	var ref: Dictionary = _top_ref[slot]
	var xf: Transform3D = ref.fallen if int(_state.down[slot]) != 0 else ref.upright
	_set_top(slot, int(ref.idx), xf)


func _start_repair(slot: int) -> void:
	if not _top_ref.has(slot): return
	var ref: Dictionary = _top_ref[slot]
	var node: MultiMeshInstance3D = _top_nodes[int(ref.kind)]
	if node == null: return
	var from: Transform3D = _top_shown.get(slot, ref.fallen)
	_repair_anim[slot] = {"t": 0.0, "kind": int(ref.kind), "idx": int(ref.idx), "from": from, "to": ref.upright}


func _update_repair(dt: float) -> void:
	if _repair_anim.is_empty(): return
	for slot: int in _repair_anim.keys():
		var anim: Dictionary = _repair_anim[slot]
		anim.t = minf(1.0, float(anim.t) + dt / REPAIR_TIME)
		var u: float = smoothstep(0.0, 1.0, float(anim.t))
		var from_xf: Transform3D = anim.from
		var to_xf: Transform3D = anim.to
		var xf: Transform3D = from_xf.interpolate_with(to_xf, u)
		xf.origin.y += 0.34 * sin(PI * u)
		_set_top(slot, int(anim.idx), xf)
		if float(anim.t) >= 1.0:
			_repair_anim.erase(slot)
			_set_top(slot, int(anim.idx), to_xf)
			var c := Weir.column_center(slot, Weir.R_IN + 0.25)
			_play_thud(Vector3(c.x, float(_cols.get(slot, {}).get("ground", 0.15)) + 0.5, c.y))


# --- Fish in the pool -------------------------------------------------------------

func _build_fish_nodes() -> void:
	for n in _fish_nodes:
		if is_instance_valid(n): n.queue_free()
	_fish_nodes.clear()
	_fish_top.clear()
	_fish_rate.clear()
	_wake_timer.clear()
	if _state == null: return
	for i in _state.fish.size():
		var one: Dictionary = _state.fish[i]
		var node: MeshInstance3D = Specimen.new()
		add_child(node)
		node.setup(int(one.row), float(one.cm), int(one.seed))
		node.scale = Vector3.ONE * (float(one.cm) * 0.01)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.motion(4.0, .15)
		_fish_nodes.append(node)
		_fish_top.append(_model_profile(node))
		_fish_rate.append(-1.0)
		_wake_timer.append(0.3 + 0.45 * float(i))


## The fish's own top in model units: the fins' highest point (dorsal fin)
## and the highest non-fin part (body and eyes), so the fish can swim with
## only the fins cutting the water's surface.
func _model_profile(node: Node3D) -> Dictionary:
	var fin := 0.0
	var body := 0.0
	for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null: continue
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != node:
			if p is Node3D: xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var box: AABB = xf * mesh.get_aabb()
		if String(mi.name).to_lower().begins_with("fin"):
			fin = maxf(fin, box.end.y)
		else:
			body = maxf(body, box.end.y)
	if fin <= 0.0: fin = maxf(body, .16)
	if body <= 0.0: body = fin
	return {"fin": fin, "body": body}


func _update_fish_visuals(dt: float) -> void:
	if _state == null: return
	var present := 0
	for i in _fish_nodes.size():
		var node: MeshInstance3D = _fish_nodes[i]
		if not is_instance_valid(node): continue
		var one: Dictionary = _state.fish[i] if i < _state.fish.size() else {}
		var show := not one.is_empty() and not bool(one.caught) and not bool(one.lost)
		node.visible = show
		if not show: continue
		present += 1
		var scale := float(one.cm) * 0.01
		var prof: Dictionary = _fish_top[i]
		var fin_top := float(prof.get("fin", .2))
		var body_top := float(prof.get("body", .1))
		# Only the dorsal fin (and the very tip of the tail) shows above the
		# water; the body and eyes stay just under it.
		var above := clampf(0.008 + 0.016 * scale, 0.008, 0.015)
		var below := clampf(0.002 + 0.004 * scale, 0.002, 0.005)
		var y_center: float = -fin_top * scale + above
		var body_world: float = y_center + body_top * scale
		if body_world > -below:
			y_center -= body_world + below
		var hd: Vector2 = Weir.heading_of(one)
		node.position = Vector3(float(one.pos.x), y_center, float(one.pos.y))
		node.rotation = Vector3(0.0, atan2(-hd.y, hd.x), 0.0)
		if node.has_method("motion"):
			var rate: float = 4.0 + float(one.speed) * 9.0 + (7.0 if float(one.panic) > 0.0 else 0.0)
			if absf(rate - float(_fish_rate[i])) > 1.0:
				_fish_rate[i] = rate
				node.motion(rate, .15)
		# A faint wake now and then as it swims; a ring while it darts.
		_wake_timer[i] = float(_wake_timer[i]) - dt
		if float(_wake_timer[i]) <= 0.0:
			_wake_timer[i] = _fx_rng.randf_range(.55, 1.35)
			if _world != null and _world.has_method("touch_water"):
				var force: float = .042 if float(one.panic) > 0.0 else .018
				_world.touch_water(Vector3(float(one.pos.x), 0.0, float(one.pos.y)), force)
	if _bird_node != null:
		_bird_node.visible = present > 0


# --- The bird ---------------------------------------------------------------------

func _update_bird() -> void:
	if _bird_node == null: return
	var present := _state.present_count() if _state != null else 0
	_bird_node.visible = present > 0
	if not _bird_node.visible: return
	var col: Dictionary = _cols.get(_bird_slot, {})
	var down := _state != null and int(_state.down[_bird_slot]) != 0
	var y: float = float(col.get("perch_down" if down else "top_y", 0.8)) - 0.02
	var dip: float = clampf(0.20 + 0.09 * sin(_swim_t * 1.05) + 0.36 * smoothstep(.86, .99, sin(_swim_t * .43 + 1.2)), 0.0, .85)
	var mm: MultiMesh = _bird_node.multimesh
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _bird_yaw).scaled(Vector3.ONE * .86), Vector3(_bird_x, y, _bird_z)))
	mm.set_instance_custom_data(0, Color(dip, fposmod(_swim_t * .55, TAU), 0.0, .42))
	if _bird_mat != null and _world != null:
		var h: Variant = _world.get("_hour")
		var dark := 0.0
		if h is Dictionary: dark = float((h as Dictionary).get("dark", 0.0))
		if absf(dark - _night_set) > .02:
			_night_set = dark
			_bird_mat.set_shader_parameter("night", 1.0 if dark > .5 else 0.0)


# --- Leak, keycap, interaction -----------------------------------------------------

func _update_leak() -> void:
	if _leak_player == null or _state == null: return
	var gaps := _state.gap_count()
	if gaps <= 0 or not _is_audible():
		if _leak_player.playing: _leak_player.stop()
		return
	var slots := _state.gaps_list()
	var mid := Vector2.ZERO
	for slot in slots:
		mid += Weir.column_center(slot, Weir.R_IN + 0.20)
	mid /= maxf(1.0, float(slots.size()))
	_leak_player.position = Vector3(mid.x, 0.35, mid.y)
	_leak_player.volume_db = -19.0 + 2.0 * float(mini(gaps, 4) - 1)
	_leak_player.pitch_scale = .94 + .04 * float(mini(gaps, 4))
	if not _leak_player.playing: _leak_player.play()


func _ensure_keycap(host: Node) -> void:
	if _keycap != null or host == null: return
	var ui: Variant = host.get("ui")
	if not (ui is Node): return
	_keycap = PanelContainer.new()
	_keycap.name = "WeirKey"
	_keycap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keycap.add_theme_stylebox_override("panel", Kit.roomy("tin", Vector2(16, 6)))
	_keycap.add_child(KeyGuide.caps(["E"], 17, 26))
	_keycap.hide()
	(ui as Node).add_child(_keycap)


func _update_prompt(host: Node) -> void:
	if _keycap == null: return
	var show := false
	if host != null and host.get("screen") == "play":
		var f: Variant = host.get("f")
		var player: Variant = host.get("p")
		if f != null and player != null and f.phase == "idle" and not f.held:
			if _state.nearest_fallen(player.global_position) >= 0:
				show = true
			elif _state.near_pool(player.global_position):
				var eye: Camera3D = player.eye
				show = _state.aimed(eye.global_position, -eye.global_basis.z) >= 0
	_keycap.visible = show
	if show:
		_keycap.size = _keycap.get_combined_minimum_size()
		var vp: Vector2 = host.get_viewport().get_visible_rect().size
		_keycap.position = Vector2((vp.x - _keycap.size.x) * .5, vp.y * .84 - _keycap.size.y * .5).round()


func _exit_tree() -> void:
	if is_instance_valid(_keycap):
		_keycap.queue_free()
		_keycap = null


## The angler's [E] at the weir: put the nearest fallen stone back, or scoop
## the fish under the view centre from the pool's edge. Returns true when
## something was done (the caller then goes no further down the E chain).
func use_e(player) -> bool:
	if _state == null or not _state.ready() or player == null: return false
	var host := _host()
	if host != null:
		if host.get("screen") != "play": return false
		var f: Variant = host.get("f")
		if f == null or f.phase != "idle" or f.held: return false
	var pos: Vector3 = player.global_position
	# Aiming at a fish from the pool's edge takes the fish; otherwise a fallen
	# stone in reach is put back. Looking elsewhere by a fallen stone repairs.
	if host != null and _state.near_pool(pos):
		var eye: Camera3D = player.eye
		var idx := _state.aimed(eye.global_position, -eye.global_basis.z)
		if idx >= 0:
			var one := _state.scoop(idx)
			if not one.is_empty():
				# Cues: water thrown up where it was, then the existing result.
				var pt: Vector2 = one.pos
				_splash_at(Vector3(pt.x, 0.0, pt.y), .20, -1.0)
				_save_state()
				var ok: bool = host.f.catch_from_weir(int(one.row), float(one.cm), int(one.seed), "tidal_flat")
				if not ok: return false
				return true
	var slot := _state.nearest_fallen(pos)
	if slot >= 0:
		if _state.repair(slot):
			_start_repair(slot)
			_save_state()
		return true
	return false
