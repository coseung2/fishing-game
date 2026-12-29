extends Node3D
## The stone weir (돌살) on the tidal flat: the ring wall of scanned boulders,
## its walk-through collision, the pool's fish, the egret, the sounds and the
## two [E] actions. Rules and state live in scripts/fishing/Weir.gd, saving in
## scripts/records/WeirLog.gd; this node only draws and answers what the flat's
## terrain and the tide do. It is attached by maps/TidalFlat.gd alone.
##
## The wall's stone poses come from tools/scenery/weir_wall/make_wall.py
## (Blender rigid body settlement on the real local ground); the rocks, their
## dry/wet atlas and LOD meshes are the Doksal pack in res://assets/Doksal.
# --- Build (inside the map's make(), possibly off the main thread) ------------------

const Weir := preload("res://scripts/fishing/Weir.gd")
const WeirLog := preload("res://scripts/records/WeirLog.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const TidalLife := preload("res://maps/TidalLife.gd")
const Specimen := preload("res://Specimen.gd")
const Kit := preload("res://ui/Kit.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")

const DOKSAL := "res://assets/Doksal/"
const WALL_JSON := "res://maps/photoreal/weir_wall.json"
const WALL_SHADER := preload("res://assets/Doksal/DoksalBlend.gdshader")
const SHELL_DIR := "res://assets/tidal_shells/"
const SHELL_NAMES := ["acorn_crescent", "oyster_with_settlers", "oyster_shingle"]
const SHELL_MAT := "res://assets/tidal_shells/weir_shell_shared.tres"
const SHELL_RANGE := 12.0
## Near stone meshes inside this distance, far LOD meshes beyond; shadows only
## within 40 m of the site. Shells are only drawn within 12 m.
const NEAR_DIST := 6.5
const SHADOW_RANGE := 40.0
## The tide line of the dry/wet blend: world height at the wall foot plus the
## lower half metre of the wall, with a per-stone shift of +/-WET_WOBBLE.
const WET_ABOVE_SITE := 0.36
const WET_WOBBLE := 0.08
const SHELL_MAX_HOSTS := 0.25
const SHELL_TARGET_HOSTS := 0.05
const SHELL_COLONIES := 10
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

## The Doksal rock kinds: {name, mesh (L0), far (L1), shadow (L2/L1), box,
## mat, large}.
var _kinds: Array[Dictionary] = []
var _wall_mat: ShaderMaterial = null
var _refl_mat: ShaderMaterial = null
var _tide_y := 0.0
var _wet_above := 0.06
## Tide level: every ground-bound node of the weir (stones, shadows, shells,
## contact decals, collision, perched bird) moves down with the flat; the fish
## and the trapped inner water surface stay at the water plane.
var _tide_rise := 0.0
var _tide_nodes: Array = []
var _inner_water: MeshInstance3D = null
var _inner_lag := 0.0
var _wall_turn := Basis.IDENTITY
var _ring_gap_half := 0.11
const WALL_SECTORS := 6

## Wall stones, in local-ring order changed to the site's world frame.
var _stones: Array[Transform3D] = []
var _stone_kind: PackedInt32Array = PackedInt32Array()
var _kind_stones: Array = []
var _stone_kind_idx: PackedInt32Array = PackedInt32Array()
var _stone_wobble: PackedFloat32Array = PackedFloat32Array()
## Small loose chips perched on the crest (1) or stones pressed into the wall (0).
var _stone_cap: PackedFloat32Array = PackedFloat32Array()
var _stone_views: Array = []
var _sectors: Array = []
var _shadow_nodes: Array = []
var _shadow_mat: StandardMaterial3D = null
var _refl_nodes: Array = []
var _shown_stones := {}
var _shell_hosts: Array = []
var _shell_nodes: Array = []
var _shell_mat: StandardMaterial3D = null
## Per collapse slot: [{stone, xf}] where the group of 3-5 stones lies outside.
var _slot_spills := {}
var _repair_anim := {}
## Contact-shadow overlays under the currently open spill slots. The standing
## wall's foot shadow is baked into the mud's distance map; a spilled group
## moves in and out of the wall, so its soft 8 cm shade follows its own slot.
var _spill_shade_nodes := {}
var _spill_shade_mat: ShaderMaterial = null
var _spill_shade_pts := {}
const SPILL_SHADE_RINGS := [[0.0, 0.66], [0.035, 0.32], [0.060, 0.12], [0.080, 0.0]]
const SPILL_SHADE_LIFT := 0.004
var _wall_body: StaticBody3D = null
var _perch_top := 0.8
var _perch_low := 0.55
var _perch_angle := 0.0

var _fish_nodes: Array = []
var _fish_top: Array = []
var _fish_rate: Array = []
var _pass_drawn := 0
var _fx_rng := RandomNumberGenerator.new()
var _swim_t := 0.0

var _bird_node: MultiMeshInstance3D = null
var _bird_mat: ShaderMaterial = null
var _bird_slot := -1
var _bird_x := 0.0
var _bird_z := 0.0
var _bird_yaw := 0.0
var _bird_t := 0.0
var _bird_top := 0.0
var _bird_stone := -1
var _bird_pool_angle := 0.0
var _bird_rise := -99.0
var _bird_key := ""
var _kind_verts: Dictionary = {}

# Thin streams from open gaps: one ribbon per fallen column, out over the
# outer foot, visible when the tide is low enough for water to stand inside.
var _leak_nodes: Dictionary = {}
var _leak_mat: ShaderMaterial = null
var _leak_verts: Dictionary = {}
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
	_wall_turn = Basis(Vector3.UP, -Weir.entrance_angle())
	_load_wall()
	_build_wall()
	_build_spill_shadows()
	_build_shells()
	_build_bird()
	_build_sounds()
	_state = Weir.new()
	_state.setup(_weights, _catalog, PREVIEW_MINUTE)
	_apply_stones()
	_build_fish_nodes()
	_update_bird()
	_build_inner_water()
	_bind_tide_nodes()


func _ground(x: float, z: float) -> float:
	return Shape.height(x, z)


## The flat's ground lowering for this tide: move every drawing, collider
## and sound of the wall down by the same amount, keeping fish and pool at
## the water plane.
func set_tide_rise(r: float) -> void:
	if is_equal_approx(r, _tide_rise): return
	var dy: float = _tide_rise - r
	for n in _tide_nodes:
		if is_instance_valid(n): (n as Node3D).position.y += dy
	_tide_rise = r
	if _wall_mat != null:
		_wall_mat.set_shader_parameter("tide_y", _tide_y - r)
		_wall_mat.set_shader_parameter("inner_lag", _inner_lag)
	if _refl_mat != null:
		_refl_mat.set_shader_parameter("tide_y", _tide_y - r)
		_refl_mat.set_shader_parameter("inner_lag", _inner_lag)
	_update_leaks()


func set_wet_above(v: float) -> void:
	_wet_above = maxf(0.0, v)
	for m in [_wall_mat, _refl_mat]:
		if m != null: m.set_shader_parameter("wet_above", _wet_above)


func _bind_tide_nodes() -> void:
	_tide_nodes.clear()
	var seen := {}
	var add := func(n: Variant) -> void:
		if n is Node3D and is_instance_valid(n) and not seen.has(n):
			seen[n] = true
			_tide_nodes.append(n)
	for sec: Dictionary in _sectors:
		for n in sec.get("near", []): add.call(n)
		for n in sec.get("far", []): add.call(n)
	for n in _shadow_nodes: add.call(n)
	for n in _refl_nodes: add.call(n)
	for n in _shell_nodes: add.call(n)
	for slot in _spill_shade_nodes: add.call(_spill_shade_nodes[slot])
	add.call(_wall_body)
	add.call(_bird_node)
	for n in _leak_nodes.values():
		add.call(n)


## The water trapped inside the wall: a flat disk cut to the inner face and
## drawn at the outside water plane plus the lag (0 at high water and after
## the ebb leakage, up to 10 cm above the falling water outside).
func _build_inner_water() -> void:
	var seg := 96
	var radius: float = Weir.R_IN + 0.06
	var verts := PackedVector3Array([Vector3.ZERO])
	var norms := PackedVector3Array([Vector3.UP])
	var idx := PackedInt32Array()
	for i in seg:
		var a := TAU * float(i) / float(seg)
		verts.append(Vector3(cos(a) * radius, 0.0, sin(a) * radius))
		norms.append(Vector3.UP)
	for i in seg:
		var n := 1 + (i + 1) % seg
		var c := 1 + i
		idx.append_array([0, n, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_inner_water = MeshInstance3D.new()
	_inner_water.name = "Weir_inner_water"
	_inner_water.mesh = mesh
	_inner_water.layers = 2
	_inner_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inner_water.position = Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	_inner_water.visible = false
	add_child(_inner_water)


func set_inner_lag(lag: float) -> void:
	_inner_lag = maxf(0.0, lag)
	if _inner_water == null: return
	if _world != null and _world.get("water") != null and _inner_water.material_override == null:
		_inner_water.material_override = (_world.get("water") as MeshInstance3D).material_override
	_inner_water.position.y = _inner_lag
	_inner_water.visible = _inner_lag > 0.0005
	for m in [_wall_mat, _refl_mat]:
		if m != null: m.set_shader_parameter("inner_lag", _inner_lag)
	_update_leaks()


var _leak_shader: Shader = null

func _ensure_leak_mat() -> void:
	if _leak_mat != null: return
	if _leak_shader == null:
		_leak_shader = Shader.new()
		_leak_shader.code = """shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled;
uniform float night = 0.0;
void fragment() {
	// A wet-mud decal: the ground's own colour is multiplied by about 0.6
	// (dark, damp earth), with a faint broken sky sheen from the low roughness.
	// No water ribbon or flat grey paint is laid over the mud.
	float edge = clamp(abs(UV.y - 0.5) * 2.0, 0.0, 1.0);
	float wet = 1.0 - smoothstep(0.48, 0.96, edge);
	float along = smoothstep(0.0, 0.06, UV.x) * (1.0 - smoothstep(0.74, 1.0, UV.x));
	float s = smoothstep(0.30, 0.80, sin(UV.x * 17.0 + UV.y * 8.0 + TIME * 0.55) * 0.5 + 0.5);
	vec3 sky = mix(vec3(0.125, 0.145, 0.165), vec3(0.030, 0.040, 0.058), night);
	vec3 damp = vec3(0.60, 0.585, 0.57) + sky * (0.12 + 0.28 * s);
	ALBEDO = mix(vec3(1.0), damp, wet * along);
	ALPHA = 1.0;
}
"""
	_leak_mat = ShaderMaterial.new()
	_leak_mat.shader = _leak_shader
	_leak_mat.render_priority = 1


func _ensure_leak(slot: int) -> MeshInstance3D:
	if _leak_nodes.has(slot): return _leak_nodes[slot]
	_ensure_leak_mat()
	var a := Weir.column_angle(slot)
	var raddir := Vector2(cos(a), sin(a))
	var tangent := Vector2(-sin(a), cos(a))
	var steps := 18
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var across: Array = [-2.2, -0.42, 0.42, 2.2]
	var uv_across: Array = [0.0, 0.40, 0.60, 1.0]
	for i in steps + 1:
		var t := float(i) / float(steps)
		# From inside the gap, out over the outer mud, swaying a little and
		# thinning to a wet thread at the end.
		var r: float = lerpf(Weir.R_IN + 0.15, Weir.R_OUT + 2.5, t)
		var sway: float = (sin(t * 5.3 + float(slot) * 1.7) * 0.24 + sin(t * 12.0 + float(slot) * 0.7) * 0.08) * t
		var c := Vector2(Weir.SITE.x, Weir.SITE.y) + raddir * r + tangent * sway
		var w: float = lerpf(0.016, 0.044, t) * (0.80 + 0.26 * sin(t * 10.0 + float(slot) * 0.8)) * (1.0 + 0.55 * smoothstep(0.74, 1.0, t))
		for j in 4:
			var p := c + tangent * (float(across[j]) * w)
			var gy: float = Weir.pool_ground(_ground(p.x, p.y), p.x, p.y) + 0.006
			verts.append(Vector3(p.x, gy, p.y))
			norms.append(Vector3.UP)
			uvs.append(Vector2(t, float(uv_across[j])))
		if i < steps:
			var b := i * 4
			for j in 3:
				var q := b + j
				idx.append_array([q, q + 4, q + 1, q + 1, q + 4, q + 5])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var node := MeshInstance3D.new()
	node.name = "Weir_leak_%d" % slot
	node.mesh = mesh
	node.material_override = _leak_mat
	node.layers = 2
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	_tide_nodes.append(node)
	_leak_nodes[slot] = node
	return node

func _update_leaks() -> void:
	if _state == null: return
	var dark := 0.0
	if _world != null:
		var h: Variant = _world.get("_hour")
		if h is Dictionary: dark = float((h as Dictionary).get("dark", 0.0))
	if _leak_mat != null: _leak_mat.set_shader_parameter("night", dark)
	for slot: int in _leak_nodes:
		var n: MeshInstance3D = _leak_nodes[slot]
		if n != null: n.visible = int(_state.down[slot]) > 0 and not _repair_anim.has(slot) and _tide_rise < 0.40
	var gaps := _state.gaps_list()
	for slot: int in gaps:
		var n2 := _ensure_leak(slot)
		n2.position.y = -_tide_rise
		n2.visible = not _repair_anim.has(slot) and _tide_rise < 0.40
		if _leak_mat != null: _leak_mat.set_shader_parameter("night", dark)


## The Doksal pack: L0 is the drawn stone, L1 the distance mesh, L2 (big
## stones only) the low-poly shadow. One shared material blends dry and wet
## atlas by world height, shifted a little per stone.
func _load_kinds(defs: Array) -> void:
	_kinds.clear()
	_kind_stones.clear()
	for d in defs:
		if not (d is Dictionary): continue
		var nm := String(d.get("name", ""))
		var near_p := DOKSAL + "native/" + nm + "_L0.res"
		var far_p := DOKSAL + "native/" + nm + "_L1.res"
		var sh_p := DOKSAL + "native/" + nm + "_L2.res"
		if nm == "" or not ResourceLoader.exists(near_p): continue
		var near: Mesh = load(near_p) as Mesh
		var far: Mesh = load(far_p) as Mesh if ResourceLoader.exists(far_p) else near
		var sh: Mesh = load(sh_p) as Mesh if ResourceLoader.exists(sh_p) else far
		if near == null: continue
		_kinds.append({"name": nm, "mesh": near, "far": far, "shadow": sh,
			"box": near.get_aabb(), "mat": _wall_mat, "large": bool(d.get("large", true))})
		_kind_stones.append([])
	# Reading a mesh back waits on the renderer: kept in the baked file.
	var read: Array = _world.keep("stone_points", _kind_readings)
	if read.size() != _kinds.size(): read = _kind_readings()
	for k in _kinds.size():
		_kinds[k]["verts"] = read[k][0]
		_kinds[k]["norms"] = read[k][1]


## [vertices, normals] of each stone kind's near mesh.
func _kind_readings() -> Array:
	var out := []
	for kind: Dictionary in _kinds:
		var mesh: Mesh = kind.mesh
		var arr: Array = mesh.surface_get_arrays(0) if mesh.get_surface_count() > 0 else []
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		if arr.size() > 0:
			if arr[Mesh.ARRAY_VERTEX] != null: verts = arr[Mesh.ARRAY_VERTEX]
			if arr[Mesh.ARRAY_NORMAL] != null: norms = arr[Mesh.ARRAY_NORMAL]
		out.append([verts, norms])
	return out


func _make_wall_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	_refl_mat = ShaderMaterial.new()
	m.shader = WALL_SHADER
	_refl_mat.shader = WALL_SHADER
	for pair in [["dry_color", "A_albedo.jpg"], ["dry_normal", "A_normal.png"], ["dry_orm", "A_ORM.png"],
			["wet_color", "B_albedo.jpg"], ["wet_normal", "B_normal.png"], ["wet_orm", "B_ORM.png"]]:
		var tex := load(DOKSAL + "atlas/" + pair[1])
		m.set_shader_parameter(pair[0], tex)
		_refl_mat.set_shader_parameter(pair[0], tex)
	_tide_y = _ground(Weir.SITE.x, Weir.SITE.y) + WET_ABOVE_SITE
	# _tide_y is 0.36 m above the footing: at high water that is 8 cm above
	# the surface, on the ebb it stays higher, and at low it is the damp foot.
	# ShaderMaterial.duplicate() enumerates native uniforms and waits; these
	# are all the parameters assigned before that old copy.
	for mat: ShaderMaterial in [m, _refl_mat]:
		mat.set_shader_parameter("tide_y", _tide_y)
		mat.set_shader_parameter("transition_m", 0.03)
		mat.set_shader_parameter("water_y", 0.0)
		mat.set_shader_parameter("inner_lag", _inner_lag)
		mat.set_shader_parameter("wet_above", _wet_above)
	_refl_mat.set_shader_parameter("mirror_only", 1.0)
	return m

func _wobble_for(i: int) -> float:
	var x := sin(float(i) * 12.9898 + 4.1) * 43758.5453
	return x - floor(x)


func _load_wall() -> void:
	_stones.clear(); _stone_kind.clear(); _kind_stones.clear()
	_stone_kind_idx.clear(); _stone_wobble.clear(); _stone_cap.clear()
	_slot_spills.clear(); _shown_stones.clear(); _kinds.clear()
	_stones.resize(0)
	if not FileAccess.file_exists(WALL_JSON): return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WALL_JSON))
	if not (parsed is Dictionary): return
	var data: Dictionary = parsed
	var ring: Dictionary = data.get("ring", {})
	_ring_gap_half = float(ring.get("gap_half", 0.11))
	_wall_mat = _make_wall_mat()
	_load_kinds(data.get("kinds", []))
	if _kinds.is_empty(): return
	var site3 := Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	# Poses are on the real local ground, so the height is used as written.
	for sv in data.get("stones", []):
		var st: Array = sv
		var kind := clampi(int(st[0]), 0, _kinds.size() - 1)
		var local_b := Basis(Vector3(float(st[1]), float(st[2]), float(st[3])), Vector3(float(st[4]), float(st[5]), float(st[6])), Vector3(float(st[7]), float(st[8]), float(st[9])))
		var lp := Vector3(float(st[10]), 0.0, float(st[12]))
		var wp := site3 + _wall_turn * lp
		var xf := Transform3D(_wall_turn * local_b, Vector3(wp.x, float(st[11]), wp.z))
		var si := _stones.size()
		_stones.append(xf)
		_stone_kind.append(kind)
		_stone_wobble.append(_wobble_for(si))
		_kind_stones[kind].append(si)
		_stone_kind_idx.append(_kind_stones[kind].size() - 1)
	# A stone perched high on the crest is marked so the stone shader holds
	# it to the wall's damp darkness (not a pale separate stone); a dry top
	# still catches the sun through the lighting.
	for i in _stones.size():
		var cap := 0.0
		var k := _stone_kind[i]
		var box: AABB = _kinds[k].box
		var xf2: Transform3D = _stones[i]
		var top := -1.0e9
		for c in 8:
			var lp2 := Vector3(box.end.x if c & 1 else box.position.x, box.end.y if c & 2 else box.position.y, box.end.z if c & 4 else box.position.z)
			top = maxf(top, (xf2.basis * lp2 + xf2.origin).y)
		if top - _ground(xf2.origin.x, xf2.origin.z) > 0.40: cap = 1.0
		_stone_cap.append(cap)
	for key in data.get("collapses", {}):
		var slot := int(key)
		var entries: Array = []
		for ev in data["collapses"][key]:
			var ent: Array = ev
			var kind := int(_stone_kind[int(ent[0])]) if int(ent[0]) < _stone_kind.size() else 0
			var b := Basis(Vector3(float(ent[1]), float(ent[2]), float(ent[3])), Vector3(float(ent[4]), float(ent[5]), float(ent[6])), Vector3(float(ent[7]), float(ent[8]), float(ent[9])))
			var lp := Vector3(float(ent[10]), 0.0, float(ent[12]))
			var wp := site3 + _wall_turn * lp
			var xf := Transform3D(_wall_turn * b, Vector3(wp.x, float(ent[11]), wp.z))
			entries.append({"stone": int(ent[0]), "kind": kind, "xf": xf})
		_slot_spills[slot] = entries


func _build_wall() -> void:
	if _kinds.is_empty() or _stones.is_empty(): return
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.roughness = 1.0
	var site3 := Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	var shadow_box := AABB(Vector3(-11.0, -2.0, -11.0), Vector3(22.0, 5.0, 22.0))
	_stone_views.clear()
	_stone_views.resize(_stones.size())
	for i in _stone_views.size(): _stone_views[i] = []
	# One shadow-only low-poly MultiMesh per kind, shown only within 40 m.
	_shadow_nodes.clear()
	for k in _kinds.size():
		var idxs: Array = _kind_stones[k]
		if idxs.is_empty():
			_shadow_nodes.append(null)
			continue
		var smm := MultiMesh.new()
		smm.transform_format = MultiMesh.TRANSFORM_3D
		smm.mesh = _kinds[k].shadow
		smm.instance_count = idxs.size()
		for j in idxs.size():
			var xf: Transform3D = _stones[int(idxs[j])]
			smm.set_instance_transform(j, Transform3D(xf.basis, xf.origin - site3))
		var snode := MultiMeshInstance3D.new()
		snode.name = "Weir_shadow_%d" % k
		snode.layers = 2
		snode.position = site3
		snode.multimesh = smm
		snode.material_override = _shadow_mat
		snode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		snode.custom_aabb = shadow_box
		add_child(snode)
		_shadow_nodes.append(snode)
		for j in idxs.size():
			_stone_views[int(idxs[j])].append([snode, j, 2]) # shadow = mode 2
	# The water's mirror sees only the lightest mesh (L2) on the mirror's own
	# layer. The eye skips these through the shader (mirror_only) and the
	# mirror clips the submerged part at the water plane.
	_refl_nodes.clear()
	for k in _kinds.size():
		var ridxs: Array = _kind_stones[k]
		if ridxs.is_empty(): continue
		var rmm := MultiMesh.new()
		rmm.transform_format = MultiMesh.TRANSFORM_3D
		rmm.use_custom_data = true
		rmm.mesh = _kinds[k].shadow
		rmm.instance_count = ridxs.size()
		for j in ridxs.size():
			var si2 := int(ridxs[j])
			var rxf: Transform3D = _stones[si2]
			rmm.set_instance_transform(j, Transform3D(rxf.basis, rxf.origin - site3))
			rmm.set_instance_custom_data(j, Color(_stone_wobble[si2], _stone_cap[si2], 0.0, 0.0))
		var rnode := MultiMeshInstance3D.new()
		rnode.name = "Weir_mirror_%d" % k
		rnode.layers = 1
		rnode.position = site3
		rnode.multimesh = rmm
		rnode.material_override = _refl_mat
		rnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rnode.custom_aabb = shadow_box
		add_child(rnode)
		_refl_nodes.append(rnode)
		for j in ridxs.size():
			_stone_views[int(ridxs[j])].append([rnode, j, 3])
	# Near (original scan) and far (200-400 tri) MultiMeshes by wall sector and
	# kind, so only the sectors nearest the eye draw their original stones.
	var buckets: Array = []
	for _s in WALL_SECTORS: buckets.append({})
	for i in _stones.size():
		var xf: Transform3D = _stones[i]
		var ang := wrapf(atan2(xf.origin.z - Weir.SITE.y, xf.origin.x - Weir.SITE.x), 0.0, TAU)
		var sec := int(floor(ang / TAU * WALL_SECTORS)) % WALL_SECTORS
		var k := _stone_kind[i]
		if not buckets[sec].has(k): buckets[sec][k] = []
		buckets[sec][k].append(i)
	_sectors.clear()
	for sec in WALL_SECTORS:
		var bucket: Dictionary = buckets[sec]
		if bucket.is_empty(): continue
		var center := Vector2.ZERO
		var count := 0
		var box := AABB(Vector3.INF, Vector3.ZERO)
		var near_nodes: Array = []
		var far_nodes: Array = []
		for k in bucket:
			var idxs: Array = bucket[k]
			for mode in 2:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				mm.mesh = _kinds[int(k)].mesh if mode == 0 else _kinds[int(k)].far
				mm.instance_count = idxs.size()
				for j in idxs.size():
					var si := int(idxs[j])
					mm.set_instance_transform(j, _stones[si])
					mm.set_instance_custom_data(j, Color(_stone_wobble[si], _stone_cap[si], 0.0, 0.0))
				var node := MultiMeshInstance3D.new()
				node.layers = 2
				node.name = "Weir_%s_s%d_%d" % ["wall" if mode == 0 else "far", sec, int(k)]
				node.multimesh = mm
				node.material_override = _kinds[int(k)].mat
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				if mode == 0: near_nodes.append(node)
				else: far_nodes.append(node)
				for j in idxs.size():
					_stone_views[int(idxs[j])].append([node, j, mode])
			for si in idxs:
				var xf2: Transform3D = _stones[int(si)]
				if count == 0:
					box = _stone_box_world(xf2, _kinds[int(k)].box)
				else:
					box = box.merge(_stone_box_world(xf2, _kinds[int(k)].box))
				center += Vector2(xf2.origin.x, xf2.origin.z)
				count += 1
		center /= maxf(1.0, float(count))
		for n: MultiMeshInstance3D in near_nodes: n.custom_aabb = box.grow(0.25)
		for n: MultiMeshInstance3D in far_nodes: n.custom_aabb = box.grow(0.25)
		_sectors.append({"center": center, "near": near_nodes, "far": far_nodes})
	# The four live views have just received the standing transforms.
	# Remember them, so applying the preview/persisted gaps does not send
	# the same transform to all four views again for an unchanged stone.
	for i in _stones.size():
		if not _stone_views[i].is_empty(): _shown_stones[i] = _stones[i]
	_build_collision()
	_find_perch()


func _spill_hull_points(w: Array) -> PackedVector2Array:
	var out: Array = []
	for q: Vector2 in w: out.append(q)
	out.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if a.x != b.x: return a.x < b.x
		return a.y < b.y)
	var uniq: Array = []
	for q: Vector2 in out:
		if uniq.is_empty() or uniq[-1].distance_to(q) > 1e-6: uniq.append(q)
	if uniq.size() <= 2:
		var r := PackedVector2Array()
		for q: Vector2 in uniq: r.append(q)
		return r
	var lo: Array = []
	for q: Vector2 in uniq:
		while lo.size() >= 2 and _spill_cross(lo[-2], lo[-1], q) <= 0.0: lo.pop_back()
		lo.append(q)
	var hi: Array = []
	for idx in range(uniq.size() - 1, -1, -1):
		var q2: Vector2 = uniq[idx]
		while hi.size() >= 2 and _spill_cross(hi[-2], hi[-1], q2) <= 0.0: hi.pop_back()
		hi.append(q2)
	lo.pop_back(); hi.pop_back()
	var hull := PackedVector2Array()
	for q3: Vector2 in lo: hull.append(q3)
	for q4: Vector2 in hi: hull.append(q4)
	return hull


func _spill_cross(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


## Unique local vertices of a stone kind, to project its real footprint.
func _spill_local_pts(k: int) -> PackedVector3Array:
	if _spill_shade_pts.has(k): return _spill_shade_pts[k]
	var soup: PackedVector3Array = _kinds[k].verts
	var seen := {}
	var out := PackedVector3Array()
	for p in soup:
		var key := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
		if seen.has(key): continue
		seen[key] = true
		out.append(p)
	_spill_shade_pts[k] = out
	return out


## One soft dark ground decal per collapse slot: each fallen stone's projected
## convex footprint with a shade fading to exactly 0 at 8 cm outward. Shown only
## while that slot is fallen, so no ghost shadow lies on empty mud.
func _build_spill_shadows() -> void:
	_spill_shade_nodes.clear()
	_spill_shade_pts.clear()
	if _slot_spills.is_empty() or _kinds.is_empty(): return
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;\nvoid fragment() { ALBEDO = COLOR.rgb; ALPHA = COLOR.a; }\n"
	_spill_shade_mat = ShaderMaterial.new()
	_spill_shade_mat.shader = sh
	var shades: Dictionary = _world.keep("spill_shades", _spill_shapes)
	for slot in shades:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shades[slot])
		var node := MeshInstance3D.new()
		node.name = "Weir_spill_shade_%d" % int(slot)
		node.mesh = mesh
		node.material_override = _spill_shade_mat
		node.layers = 4
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_spill_shade_nodes[int(slot)] = node


## The mesh arrays of those decals, by slot.
func _spill_shapes() -> Dictionary:
	var out := {}
	for slot in _slot_spills:
		var verts := PackedVector3Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		for one: Dictionary in _slot_spills[slot]:
			var xf: Transform3D = one.xf
			var loc := _spill_local_pts(int(one.kind))
			var proj: Array = []
			for p in loc:
				var w: Vector3 = xf * p
				proj.append(Vector2(w.x, w.z))
			if proj.size() < 3: continue
			var hull := _spill_hull_points(proj)
			if hull.size() < 3: continue
			var area2 := 0.0
			for i in hull.size():
				var p0: Vector2 = hull[i]; var p1: Vector2 = hull[(i + 1) % hull.size()]
				area2 += p0.x * p1.y - p1.x * p0.y
			if area2 < 0.0: hull.reverse()
			var base := verts.size()
			var centroid := Vector2.ZERO
			for p: Vector2 in hull: centroid += p
			centroid /= float(hull.size())
			var gy: float = Weir.pool_ground(_ground(centroid.x, centroid.y), centroid.x, centroid.y) + SPILL_SHADE_LIFT
			verts.append(Vector3(centroid.x, gy, centroid.y))
			cols.append(Color(0.012, 0.014, 0.018, SPILL_SHADE_RINGS[0][1]))
			var rings: Array = []
			for ring_def: Array in SPILL_SHADE_RINGS:
				var off: float = ring_def[0]
				var ring_base := verts.size()
				for i in hull.size():
					var a: Vector2 = hull[i]
					var prev: Vector2 = hull[posmod(i - 1, hull.size())]
					var next: Vector2 = hull[(i + 1) % hull.size()]
					var e0: Vector2 = (a - prev).normalized()
					var e1: Vector2 = (next - a).normalized()
					var n0 := Vector2(e0.y, -e0.x)
					var n1 := Vector2(e1.y, -e1.x)
					var nrm := n0 + n1
					if nrm.length() < 1e-5: nrm = n0
					else: nrm = nrm.normalized()
					var q: Vector2 = a + nrm * off
					var qy: float = Weir.pool_ground(_ground(q.x, q.y), q.x, q.y) + SPILL_SHADE_LIFT
					verts.append(Vector3(q.x, qy, q.y))
					cols.append(Color(0.012, 0.014, 0.018, float(ring_def[1])))
				rings.append(ring_base)
			var r0: int = rings[0]
			for i in hull.size():
				var j := (i + 1) % hull.size()
				idx.append_array([base, r0 + j, r0 + i])
			for ri in range(1, rings.size()):
				var ra: int = rings[ri - 1]; var rb: int = rings[ri]
				for i in hull.size():
					var j2 := (i + 1) % hull.size()
					idx.append_array([ra + i, rb + j2, rb + i, ra + i, ra + j2, rb + j2])
		if verts.is_empty(): continue
		var norms := PackedVector3Array()
		norms.resize(verts.size())
		norms.fill(Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		out[slot] = arrays
	return out


func _stone_box_world(xf: Transform3D, box: AABB) -> AABB:
	var out := AABB(xf.basis * Vector3(box.position.x, box.position.y, box.position.z) + xf.origin, Vector3.ZERO)
	for c in 8:
		var lp := Vector3(box.end.x if c & 1 else box.position.x, box.end.y if c & 2 else box.position.y, box.end.z if c & 4 else box.position.z)
		out = out.expand(xf.basis * lp + xf.origin)
	return out


func _find_perch() -> void:
	_bird_pool_angle = atan2(Weir.POOL.y - Weir.SITE.y, Weir.POOL.x - Weir.SITE.x)
	_perch_angle = _bird_pool_angle
	_bird_key = ""
	_bird_rise = -99.0
	_choose_perch()


func _kind_points(k: int) -> PackedVector3Array:
	if not _kind_verts.has(k):
		_kind_verts[k] = _kinds[k].verts
	return _kind_verts[k]


## The egret stands on the nearest sturdy stone that is above the water at
## this tide: the foot point is the centre of the stone's highest vertices,
## so its feet touch the face, and it never stands on a stone that fell or is
## drowned.
func _choose_perch() -> void:
	if _stones.is_empty(): return
	var pool_p := Vector2(Weir.SITE.x + cos(_bird_pool_angle) * (Weir.R_IN + 0.30), Weir.SITE.y + sin(_bird_pool_angle) * (Weir.R_IN + 0.30))
	var state := _state
	var down := PackedByteArray()
	if state != null: down = state.down
	var best := -1
	var best_score := 1.0e9
	var best_top := Vector3.ZERO
	var ent := Weir.entrance_angle()
	var passes: Array = [[0.62], [PI]]
	for band: Array in passes:
		for i in _stones.size():
			var xf: Transform3D = _stones[i]
			var rel := wrapf(atan2(xf.origin.z - Weir.SITE.y, xf.origin.x - Weir.SITE.x) - ent, 0.0, TAU)
			var col := clampi(int(floor(rel / TAU * Weir.COLUMNS)), 0, Weir.COLUMNS - 1)
			if not down.is_empty() and int(down[col]) != 0: continue
			var ang := atan2(xf.origin.z - Weir.SITE.y, xf.origin.x - Weir.SITE.x)
			if absf(wrapf(ang - _bird_pool_angle, -PI, PI)) > float(band[0]): continue
			var k := _stone_kind[i]
			var pts := _kind_points(k)
			if pts.is_empty(): continue
			var top_y := -1.0e9
			for p: Vector3 in pts:
				top_y = maxf(top_y, (xf.basis * p + xf.origin).y)
			if top_y - _tide_rise <= 0.035: continue
			var sum := Vector3.ZERO
			var n := 0
			for p: Vector3 in pts:
				var w := xf.basis * p + xf.origin
				if w.y >= top_y - 0.055:
					sum += w; n += 1
			var c := sum / maxf(1.0, float(n))
			var d2 := Vector2(c.x - pool_p.x, c.z - pool_p.y).length()
			var score := d2 + (0.0 if bool(_kinds[k].large) else 0.80)
			if score < best_score:
				best_score = score
				best = i
				best_top = c
		if best >= 0: break
	if best < 0: return
	_bird_stone = best
	_bird_x = best_top.x
	_bird_z = best_top.z
	_bird_top = best_top.y
	var toward := Vector2(Weir.POOL.x - _bird_x, Weir.POOL.y - _bird_z)
	_bird_yaw = atan2(-toward.x, -toward.y)


func _build_collision() -> void:
	_wall_body = StaticBody3D.new()
	_wall_body.name = "TidalWeir_wall"
	add_child(_wall_body)
	var d := TAU / float(Weir.COLUMNS)
	var a0 := Weir.entrance_angle() + d
	var a1 := Weir.entrance_angle() + TAU - d
	const SEGS := 18
	var span := a1 - a0
	var radius: float = (Weir.R_IN + Weir.R_OUT) * 0.5
	for s in SEGS:
		var step := span / SEGS
		var mid := a0 + step * (s + 0.5)
		var c := Vector2(Weir.SITE.x + cos(mid) * radius, Weir.SITE.y + sin(mid) * radius)
		var g: float = _ground(c.x, c.y)
		var length: float = 2.0 * radius * sin(step * 0.5) + 0.05
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.45, 0.9, length)
		col.shape = box
		col.transform = Transform3D(Basis(Vector3.UP, -mid), Vector3(c.x, g + 0.36, c.y))
		_wall_body.add_child(col)


# --- Shell colonies ----------------------------------------------------------------

func _shell_mesh(nm: String) -> Mesh:
	var ps: PackedScene = load(SHELL_DIR + nm + ".glb") as PackedScene
	if ps == null: return null
	var inst: Node = ps.instantiate()
	var mi := inst as MeshInstance3D
	if mi == null:
		for ch in inst.find_children("*", "MeshInstance3D", true, false):
			mi = ch as MeshInstance3D
			if mi != null: break
	var out: Mesh = mi.mesh if mi != null else null
	inst.free()
	return out


## Points on one stone's near mesh in the wet band: exposed sides and the
## shaded undersides/crevices, never its top. Returns [world_point, normal].
func _shell_points(si: int, tide: float) -> Array:
	var xf := _stones[si]
	var mesh: Mesh = _kinds[_stone_kind[si]].mesh
	if mesh == null or mesh.get_surface_count() == 0: return []
	var verts: PackedVector3Array = _kinds[_stone_kind[si]].verts
	var norms: PackedVector3Array = _kinds[_stone_kind[si]].norms
	if norms.size() != verts.size(): return []
	var tw: float = tide + (_stone_wobble[si] * 2.0 - 1.0) * WET_WOBBLE
	var out: Array = []
	for i in range(0, verts.size(), 2):
		var p: Vector3 = xf * verts[i]
		if p.y < tw - 0.32 or p.y > tw + 0.01: continue
		var n: Vector3 = (xf.basis * norms[i]).normalized()
		if n.y > 0.08 or n.y < -0.72: continue
		out.append([p, n])
	return out


## Barnacle and oyster colonies only on wet side faces and shaded gaps, a few
## clustered colonies and at most 6% of the wall as hosts (limit 25%); nothing
## is drawn past 12 m.
func _build_shells() -> void:
	_shell_hosts.clear(); _shell_nodes.clear()
	if _kinds.is_empty() or _stones.is_empty(): return
	var meshes: Array = []
	for nm in SHELL_NAMES:
		var m := _shell_mesh(nm)
		if m == null: return
		meshes.append(m)
	var base_mat: StandardMaterial3D = load(SHELL_MAT) as StandardMaterial3D
	if base_mat == null: return
	# Same shared texture set, a little darker and less shiny so wet shells do
	# not read as white paint in full sun.
	var mat: StandardMaterial3D = base_mat.duplicate()
	mat.albedo_color = Color(0.62, 0.60, 0.55)
	mat.metallic_specular = 0.24
	# A faint cool floor added at night: a shell's AO and shadowed side would
	# otherwise turn into a black oval on a dark stone.
	mat.emission_enabled = true
	mat.emission = Color(0.075, 0.082, 0.098)
	mat.emission_energy_multiplier = 0.0
	_shell_mat = mat
	var used := {}
	for slot in _slot_spills:
		for ent: Dictionary in _slot_spills[slot]:
			used[int(ent.stone)] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 9127
	var tide := _tide_y
	var max_hosts: int = int(floor(float(_stones.size()) * SHELL_TARGET_HOSTS))
	if max_hosts > int(floor(float(_stones.size()) * SHELL_MAX_HOSTS)):
		max_hosts = int(floor(float(_stones.size()) * SHELL_MAX_HOSTS))
	var order: Array = []
	for i in _stones.size():
		if not used.has(i): order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = order[i]; order[i] = order[j]; order[j] = tmp
	var cache := {}
	var host_set := {}
	var colonies := 0
	for seed_si: int in order:
		if colonies >= SHELL_COLONIES or _shell_hosts.size() >= max_hosts: break
		if host_set.has(seed_si): continue
		if not cache.has(seed_si): cache[seed_si] = _shell_points(seed_si, tide)
		if (cache[seed_si] as Array).is_empty(): continue
		# One colony: this stone and up to five touching neighbours.
		var group: Array = [seed_si]
		var seed_pos := _stones[seed_si].origin
		for sj: int in order:
			if group.size() >= 6 or _shell_hosts.size() + group.size() >= max_hosts: break
			if sj == seed_si or host_set.has(sj) or group.has(sj): continue
			if _stones[sj].origin.distance_to(seed_pos) > 1.15: continue
			if not cache.has(sj): cache[sj] = _shell_points(sj, tide)
			if not (cache[sj] as Array).is_empty(): group.append(sj)
		colonies += 1
		var col_center := Vector3.ZERO
		for g: int in group: col_center += _stones[g].origin
		col_center /= float(group.size())
		var by_kind: Array = [[], [], []]
		for g: int in group:
			if _shell_hosts.size() >= max_hosts: break
			_shell_hosts.append(g); host_set[g] = true
			var pts: Array = cache[g]
			# spread the shells round the colony stone
			var orderp: Array = []
			for k in pts.size(): orderp.append(k)
			for k in range(orderp.size() - 1, 0, -1):
				var jj := rng.randi_range(0, k)
				var tmp: int = orderp[k]; orderp[k] = orderp[jj]; orderp[jj] = tmp
			var take: int = mini(pts.size(), rng.randi_range(2, 4))
			for n in take:
				var one: Array = pts[int(orderp[n])]
				var p: Vector3 = one[0]
				var y: Vector3 = (one[1] as Vector3).normalized()
				var ref := Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT
				var x := ref.cross(y).normalized()
				x = x.rotated(y, rng.randf() * TAU)
				var z := x.cross(y).normalized()
				var sc := rng.randf_range(0.80, 1.15)
				var basis := Basis(x, y, z).scaled(Vector3(sc, sc, sc))
				var origin := p + y * 0.0012 - col_center
				by_kind[rng.randi_range(0, 2)].append(Transform3D(basis, origin))
		for kind in 3:
			var list: Array = by_kind[kind]
			if list.is_empty(): continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[kind]
			mm.instance_count = list.size()
			for j in list.size(): mm.set_instance_transform(j, list[j])
			var node := MultiMeshInstance3D.new()
			node.name = "Weir_shells_%d_%d" % [_shell_nodes.size(), kind]
			node.position = col_center
			node.layers = 2
			node.multimesh = mm
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = SHELL_RANGE
			node.visibility_range_end_margin = 0.0
			add_child(node)
			_shell_nodes.append(node)


# --- Bird -------------------------------------------------------------------------

func _build_bird() -> void:
	if _world == null: return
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
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _bird_yaw).scaled(Vector3.ONE * .86), Vector3(_bird_x, _bird_top - 0.005, _bird_z)))
	mm.set_instance_custom_data(0, Color(.22, 0.0, 0.0, .42))
	_bird_node = MultiMeshInstance3D.new()
	_bird_node.name = "Weir_egret"
	_bird_node.multimesh = mm
	_bird_node.material_override = _bird_mat
	_bird_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_bird_node.custom_aabb = AABB(Vector3(Weir.SITE.x - 11.0, -2.0, Weir.SITE.y - 11.0), Vector3(22.0, 5.0, 22.0))
	add_child(_bird_node)


## Only the deterministic PCM bytes are baked. Each weir still owns fresh
## audio resources and players (in particular the leak's mutable loop).
static func _sound_bytes() -> Array:
	return [_clip_splash(17).data, _clip_splash(53).data, _clip_thud(31).data,
		_clip_roll(43).data, _clip_leak(61, 2.6).data]


static func _valid_sound_bytes(pcm: Variant) -> bool:
	if not pcm is Array or pcm.size() != 5: return false
	var durations := [0.42, 0.42, 0.30, 0.62, 2.6]
	for i in durations.size():
		if not pcm[i] is PackedByteArray or pcm[i].size() != int(durations[i] * RATE) * 2: return false
	return true


static func _from_pcm(data: PackedByteArray) -> AudioStreamWAV:
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out


func _build_sounds() -> void:
	var pcm: Variant = _world.keep("weir_sound_pcm", _sound_bytes)
	if not _valid_sound_bytes(pcm): pcm = _sound_bytes()
	_splash_clips = [_from_pcm(pcm[0]), _from_pcm(pcm[1])]
	_thud_clip = _from_pcm(pcm[2])
	_roll_clip = _from_pcm(pcm[3])
	_leak_clip = _from_pcm(pcm[4])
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


## Stones tumbling down the wall to the mud: rumbling grinds and a few knocks.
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
	var mix := PackedFloat64Array()
	mix.resize(count)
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
		mix[i] = band * 0.55 * lfo
	# Add each bubble only to the samples it can reach. Two spans cover
	# wrapping across the loop point. Preserve the original bubble order
	# and double precision until the same final Float32 conversion.
	for b: Array in bubbles:
		var start := float(b[0])
		var span := float(b[2])
		for wrap in 2:
			var anchor := start if wrap == 0 else start - seconds
			var first := maxi(0, floori(anchor * RATE) - 1)
			var last := mini(count, ceili((anchor + span) * RATE) + 1)
			for i in range(first, last):
				var t := i / float(RATE)
				if (t < start) != (wrap == 1): continue
				var s := t - anchor
				if s >= 0.0 and s < span:
					mix[i] += sin(TAU * float(b[1]) * (1.0 + 3.0 * s) * s) * exp(-s * (18.0 / maxf(span, .02))) * float(b[3])
	for i in count:
		raw[i] = clampf(mix[i], -.95, .95)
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
	_update_night()
	_update_leak()
	_update_wall_lod()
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
				var c := Weir.column_center(slot, Weir.R_OUT + 0.30)
				_play_roll(Vector3(c.x, _ground(c.x, c.y) - _tide_rise + 0.45, c.y))
				var out := Weir.fallen_outer(slot)
				_world_touch(Vector2(out.x, out.y), .35)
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


func _world_touch(at: Vector2, force: float) -> void:
	if _world != null and _world.has_method("touch_water"):
		_world.touch_water(Vector3(at.x, 0.0, at.y), force)


func _splash_at(at: Vector3, force: float, db: float) -> void:
	if _world != null:
		if _world.has_method("splash_burst"): _world.splash_burst(at, force, .35)
		if _world.has_method("touch_water"): _world.touch_water(at, force * .7)
	_play_splash(at, db)


# --- Stones -----------------------------------------------------------------------

func _resolve_stone(stone: int) -> Transform3D:
	if _state == null: return _stones[stone]
	for slot in range(1, Weir.COLUMNS - 1):
		if int(_state.down[slot]) == 0: continue
		var entries: Array = _slot_spills.get(slot, [])
		for one: Dictionary in entries:
			if int(one.stone) == stone:
				return one.xf
	return _stones[stone]


func _set_stone(stone: int, xf: Transform3D) -> void:
	if _shown_stones.has(stone) and _shown_stones[stone] == xf: return
	_shown_stones[stone] = xf
	if stone < 0 or stone >= _stone_views.size(): return
	var site3 := Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	for view: Array in _stone_views[stone]:
		var node: MultiMeshInstance3D = view[0]
		if node == null: continue
		var j := int(view[1])
		if int(view[2]) >= 2:
			node.multimesh.set_instance_transform(j, Transform3D(xf.basis, xf.origin - site3))
		else:
			node.multimesh.set_instance_transform(j, xf)


func _update_wall_lod() -> void:
	if _sectors.is_empty(): return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null: return
	var cp := Vector2(cam.global_position.x, cam.global_position.z)
	for sec: Dictionary in _sectors:
		var near_on: bool = cp.distance_to(sec.center) <= NEAR_DIST
		for n: MultiMeshInstance3D in sec.near:
			if n != null: n.visible = near_on
		for n: MultiMeshInstance3D in sec.far:
			if n != null: n.visible = not near_on
	var site := Vector2(Weir.SITE.x, Weir.SITE.y)
	var shadows_on: bool = cp.distance_to(site) <= SHADOW_RANGE
	for n: MultiMeshInstance3D in _shadow_nodes:
		if n != null: n.visible = shadows_on


func _apply_stones() -> void:
	if _state == null or _stones.is_empty(): return
	var animating := {}
	for slot in _repair_anim:
		for item: Dictionary in _repair_anim[slot].get("items", []):
			animating[int(item.stone)] = true
	for i in _stones.size():
		if animating.has(i): continue
		_set_stone(i, _resolve_stone(i))
	for slot in _spill_shade_nodes:
		var node: MeshInstance3D = _spill_shade_nodes[slot]
		if node != null:
			node.visible = int(_state.down[slot]) > 0 and not _repair_anim.has(slot)
	_update_leaks()


func _start_repair(slot: int) -> void:
	if not _slot_spills.has(slot): return
	var items: Array = []
	for one: Dictionary in _slot_spills[slot]:
		var stone := int(one.stone)
		# A stone shared with another open slot belongs to that notch still.
		var shared := false
		for other in _slot_spills:
			if other == slot or int(_state.down[other]) == 0: continue
			for o_entry: Dictionary in _slot_spills[other]:
				if int(o_entry.stone) == stone:
					shared = true
					break
			if shared: break
		if shared: continue
		var from: Transform3D = _shown_stones.get(stone, one.xf)
		items.append({"stone": stone, "from": from, "to": _stones[stone]})
	_repair_anim[slot] = {"t": 0.0, "items": items, "play": true}


func _update_repair(dt: float) -> void:
	if _repair_anim.is_empty(): return
	for slot: int in _repair_anim.keys():
		var anim: Dictionary = _repair_anim[slot]
		anim.t = minf(1.0, float(anim.t) + dt / REPAIR_TIME)
		var t: float = float(anim.t)
		var items: Array = anim.items
		for j in items.size():
			var item: Dictionary = items[j]
			var u: float = clampf((t - 0.06 * float(j)) / (1.0 - 0.06 * float(items.size() - 1)), 0.0, 1.0)
			u = smoothstep(0.0, 1.0, u)
			var from_xf: Transform3D = item.from
			var to_xf: Transform3D = item.to
			var xf: Transform3D = from_xf.interpolate_with(to_xf, u)
			xf.origin.y += 0.30 * sin(PI * u)
			_set_stone(int(item.stone), xf)
		if t >= 1.0:
			for item: Dictionary in items:
				_set_stone(int(item.stone), item.to)
			_repair_anim.erase(slot)
			if bool(anim.get("play", true)):
				var c := Weir.column_center(slot, Weir.R_OUT + 0.25)
				_play_thud(Vector3(c.x, _ground(c.x, c.y) - _tide_rise + 0.55, c.y))
			_apply_stones()


# --- Fish in the pool -------------------------------------------------------------

func _build_fish_nodes() -> void:
	for n in _fish_nodes:
		if is_instance_valid(n): n.queue_free()
	_fish_nodes.clear(); _fish_top.clear(); _fish_rate.clear()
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
			var skin := (mi as MeshInstance3D).material_override as ShaderMaterial
			if skin != null:
				# A mullet's back: dark blue-grey; its fins are dusky and not glowing.
				skin.set_shader_parameter("tint", Vector3(0.15, 0.19, 0.24))
				if skin.shader != null and String(skin.shader.resource_path).ends_with("Skin.gdshader"):
					skin.set_shader_parameter("fin_glow", 0.04)
					skin.set_shader_parameter("open_air", 1.0)
		node.motion(4.0, .15)
		_fish_nodes.append(node)
		_fish_top.append(_model_profile(node))
		_fish_rate.append(-1.0)


## The fish's own height in model units: the fins' highest point, the highest
## non-fin part (back, eyes) and the lowest point, so the back can sit 3-6 cm
## under the surface while the body stays clear of the pool bed.
func _model_profile(node: Node3D) -> Dictionary:
	var fin := 0.0
	var body := 0.0
	var bottom := 0.0
	for mi: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null: continue
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != node:
			if p is Node3D: xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var box: AABB = xf * mesh.get_aabb()
		bottom = minf(bottom, box.position.y)
		if String(mi.name).to_lower().begins_with("fin"):
			fin = maxf(fin, box.end.y)
		else:
			body = maxf(body, box.end.y)
	if fin <= 0.0: fin = maxf(body, .16)
	if body <= 0.0: body = fin
	return {"fin": fin, "body": body, "bottom": bottom}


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
		var bottom := float(prof.get("bottom", -.1))
		# The back sits 3.4-5.8 cm under the surface, a little deeper for a
		# bigger fish, so it shows through the silty pool water instead of
		# sitting on the surface. Only the taller dorsal fins of the larger
		# fish break the surface now and then.
		var back_depth := clampf(0.032 + 0.026 * smoothstep(0.2, 0.6, scale), 0.032, 0.058)
		var y_center: float = -back_depth - body_top * scale
		var fin_gap: float = maxf(0.0, (fin_top - body_top) * scale)
		if fin_gap > 0.0:
			var cyc := fposmod(_swim_t * (0.085 + 0.012 * float(i % 3)) + 0.42 + float(i % 7) * 0.079, 1.0)
			var paddle := smoothstep(0.0, 0.16, cyc) * (1.0 - smoothstep(0.16, 0.32, cyc))
			var lift_need := maxf(0.0, back_depth - fin_gap + 0.004)
			var lift_cap := maxf(0.0, back_depth - 0.034)
			y_center += minf(lift_need, lift_cap) * paddle
		var bed: float = Weir.pool_ground(_ground(float(one.pos.x), float(one.pos.y)), float(one.pos.x), float(one.pos.y))
		if y_center + bottom * scale < bed + 0.012:
			y_center = bed + 0.012 - bottom * scale
		var hd: Vector2 = Weir.heading_of(one)
		var yaw := atan2(-hd.y, hd.x)
		node.position = Vector3(float(one.pos.x), y_center, float(one.pos.y))
		node.quaternion = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, -0.13)
		if node.has_method("motion"):
			var rate: float = 4.0 + float(one.speed) * 9.0 + (7.0 if float(one.panic) > 0.0 else 0.0)
			if absf(rate - float(_fish_rate[i])) > 1.0:
				_fish_rate[i] = rate
				node.motion(rate, .15)
		# Only the water surface answers: the fish draws a soft V wake through
		# LiveWater's shader grid (no ribbon mesh), and nothing on dry mud.
		# The fish's wake is kept to under half the height of the shared
		# swimmer's: a low soft V, not a bright set of rings across the pool.
		var broad := clampf(0.08 + float(one.cm) * 0.0025, 0.08, 0.17)
		if _world != null:
			var live: Variant = _world.get("_live")
			if live != null and live.has_method("passing"):
				live.passing(StringName("weir_fish_%d" % i), Vector3(float(one.pos.x), 0.0, float(one.pos.y)), 0.0, broad, dt, 0.40)
			elif _world.has_method("pass_water"):
				_world.pass_water(StringName("weir_fish_%d" % i), Vector3(float(one.pos.x), 0.0, float(one.pos.y)), 0.0, broad, dt)
			_pass_drawn += 1
	if _bird_node != null:
		_bird_node.visible = present > 0


## The wall material shares the flat's night level: its faint emission floor
## keeps shaded rock just above black like the shaded mud beside it.
func _update_night() -> void:
	if _wall_mat == null: return
	var dark := 0.0
	if _world != null:
		var h: Variant = _world.get("_hour")
		if h is Dictionary: dark = float((h as Dictionary).get("dark", 0.0))
	_wall_mat.set_shader_parameter("night_wet", clampf(dark, 0.0, 1.0))
	if _refl_mat != null: _refl_mat.set_shader_parameter("night_wet", clampf(dark, 0.0, 1.0))
	if _shell_mat != null:
		_shell_mat.emission_energy_multiplier = clampf(dark, 0.0, 1.0) * 0.55


# --- The bird ---------------------------------------------------------------------

func _update_bird() -> void:
	if _bird_node == null: return
	var present := _state.present_count() if _state != null else 0
	var night_d := 0.0
	if _world != null:
		var hh: Variant = _world.get("_hour")
		if hh is Dictionary: night_d = float((hh as Dictionary).get("dark", 0.0))
	# The egret roosts away at night: no thin neck silhouette on the dark water.
	_bird_node.visible = present > 0 and night_d < 0.5
	if not _bird_node.visible: return
	var dn := 0
	if _state != null:
		for d: int in _state.down: dn = (dn * 33 + d) & 0x7fffffff
	var key := "%d:%d" % [dn, int(round(_tide_rise * 50.0))]
	if key != _bird_key:
		_bird_key = key
		_choose_perch()
	var dip: float = clampf(0.20 + 0.09 * sin(_swim_t * 1.05) + 0.36 * smoothstep(.86, .99, sin(_swim_t * .43 + 1.2)), 0.0, .85)
	var mm: MultiMesh = _bird_node.multimesh
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _bird_yaw).scaled(Vector3.ONE * .86), Vector3(_bird_x, _bird_top - 0.005, _bird_z)))
	mm.set_instance_custom_data(0, Color(dip, fposmod(_swim_t * .55, TAU), 0.0, .42))
	if _bird_mat != null and _world != null:
		var h: Variant = _world.get("_hour")
		var dark := 0.0
		if h is Dictionary: dark = float((h as Dictionary).get("dark", 0.0))
		if absf(dark - _night_set) > .02:
			_night_set = dark
			_bird_mat.set_shader_parameter("night", 1.0 if dark > .5 else 0.0)


# --- Leak, marks, keycap, interaction ---------------------------------------------

func _update_leak() -> void:
	if _leak_player == null or _state == null: return
	var gaps := _state.gap_count()
	if gaps <= 0 or not _is_audible():
		if _leak_player.playing: _leak_player.stop()
		return
	var slots := _state.gaps_list()
	var mid := Vector2.ZERO
	for slot in slots:
		mid += Weir.column_center(slot, Weir.R_OUT + 0.20)
	mid /= maxf(1.0, float(slots.size()))
	_leak_player.position = Vector3(mid.x, _ground(mid.x, mid.y) - _tide_rise + 0.45, mid.y)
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


## The angler's [E] at the weir: put the nearest fallen stones back, or scoop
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
	# stone's gap in reach is put back. Looking elsewhere by a fallen stone repairs.
	if host != null and _state.near_pool(pos):
		var eye: Camera3D = player.eye
		var idx := _state.aimed(eye.global_position, -eye.global_basis.z)
		if idx >= 0:
			var one := _state.scoop(idx)
			if not one.is_empty():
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
