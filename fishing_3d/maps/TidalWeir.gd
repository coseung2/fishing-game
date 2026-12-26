extends Node3D
## The stone weir (돌살) on the tidal flat: the ring wall of scanned boulders,
## its walk-through collision, the pool's fish, the egret, the sounds and the
## two [E] actions. Rules and state live in scripts/fishing/Weir.gd, saving in
## scripts/records/WeirLog.gd; this node only draws and answers what the flat's
## terrain and the tide do. It is attached by maps/TidalFlat.gd alone.
##
## The wall's stone poses come from tools/scenery/weir_wall/make_wall.py
## (Blender rigid body settlement); maps/photoreal/weir_wall.json holds the
## poses and collapse groups, weir_wall_lod.bin the low-poly meshes. Nothing
## here runs physics.

const Weir := preload("res://scripts/fishing/Weir.gd")
const WeirLog := preload("res://scripts/records/WeirLog.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const TidalWorks := preload("res://maps/photoreal/TidalWorks.gd")
const TidalLife := preload("res://maps/TidalLife.gd")
const Specimen := preload("res://Specimen.gd")
const Kit := preload("res://ui/Kit.gd")
const KeyGuide := preload("res://ui/KeyGuide.gd")

const STONE_NAMES := ["boulder_0", "boulder_1", "boulder_2", "boulder_3", "boulder_4", "boulder_5", "stone_0", "stone_1"]
const WALL_JSON := "res://maps/photoreal/weir_wall.json"
const WALL_LOD := "res://maps/photoreal/weir_wall_lod.bin"
const WEIR_WAKE_SHADER := preload("res://maps/photoreal/WeirWake.gdshader")
const WEIR_FOOT_SHADER := preload("res://maps/photoreal/WeirFoot.gdshader")
const WEIR_PUDDLE_SHADER := preload("res://maps/photoreal/WeirPuddle.gdshader")
## Near stones (original scan meshes) inside this distance, far 200-400 tri
## meshes beyond; shadows only within 40 m of the site.
const NEAR_DIST := 6.5
const SHADOW_RANGE := 40.0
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

## The eight scanned rock kinds: {name, mesh, box, mat}.
var _kinds: Array[Dictionary] = []
var _lods := {}
var _far_meshes: Array = []
var _wall_turn := Basis.IDENTITY
var _ring_gap_half := 0.11
const WALL_SECTORS := 6

## Wall stones, in local-ring order changed to the site's world frame.
var _stones: Array[Transform3D] = []
var _stone_kind: PackedInt32Array = PackedInt32Array()
var _kind_stones: Array = [[], [], [], [], [], [], [], []]
var _stone_kind_idx: PackedInt32Array = PackedInt32Array()
var _stone_views: Array = []
var _sectors: Array = []
var _shadow_nodes: Array = []
var _shadow_mat: StandardMaterial3D = null
var _shown_stones := {}
## Per collapse slot: [{stone, xf}] where the group of 3-5 stones lies outside.
var _slot_spills := {}
var _repair_anim := {}
var _wall_body: StaticBody3D = null
var _gap_marks := {}
var _perch_top := 0.8
var _perch_low := 0.55
var _perch_angle := 0.0

var _fish_nodes: Array = []
var _fish_top: Array = []
var _fish_rate: Array = []
var _wake_timer: Array = []
var _wake_nodes: Array = []
var _wake_mesh: ArrayMesh = null
var _wake_mat: ShaderMaterial = null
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
	_wall_turn = Basis(Vector3.UP, -Weir.entrance_angle())
	_load_kinds()
	_load_wall()
	_build_wall()
	_build_foot()
	_build_gap_marks()
	_build_bird()
	_build_sounds()
	_state = Weir.new()
	_state.setup(_weights, _catalog, PREVIEW_MINUTE)
	_apply_stones()
	_build_fish_nodes()
	_update_bird()


func _ground(x: float, z: float) -> float:
	return Shape.height(x, z)


func _load_kinds() -> void:
	_kinds.clear()
	_far_meshes.clear()
	var lods := _read_lods()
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
			var k := _kinds.size()
			_kinds.append({"name": name, "mesh": mesh, "box": mesh.get_aabb(), "mat": _stone_material(name)})
			var lod: Dictionary = lods.get(name, {})
			_far_meshes.append(_far_mesh(lod, mesh))
	root.free()


func _read_lods() -> Dictionary:
	var out := {}
	var bytes := FileAccess.get_file_as_bytes(WALL_LOD)
	if bytes.size() < 6 or bytes.decode_u32(0) != 0x31444C57: return out
	var p := 4
	var count := bytes.decode_u16(p); p += 2
	for _i in count:
		var nl := bytes.decode_u16(p); p += 2
		var name := bytes.slice(p, p + nl).get_string_from_ascii(); p += nl
		var tris := bytes.decode_u32(p); p += 4
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var n := tris * 3
		vertices.resize(n); normals.resize(n); uvs.resize(n)
		for v in n:
			vertices[v] = Vector3(bytes.decode_float(p), bytes.decode_float(p + 4), bytes.decode_float(p + 8))
			normals[v] = Vector3(bytes.decode_float(p + 12), bytes.decode_float(p + 16), bytes.decode_float(p + 20))
			uvs[v] = Vector2(bytes.decode_float(p + 24), bytes.decode_float(p + 28))
			p += 32
		out[name] = {"verts": vertices, "normals": normals, "uvs": uvs, "tris": tris}
	return out


## The far mesh of one rock kind: the decimated mesh from the tool, triangulated
## and with tangents for the scan material (UVs kept, so the atlas maps right).
func _far_mesh(lod: Dictionary, near: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not lod.is_empty():
		var lv: PackedVector3Array = lod.verts
		var ln: PackedVector3Array = lod.normals
		var lu: PackedVector2Array = lod.uvs
		for i in lv.size():
			st.set_normal(ln[i])
			st.set_uv(lu[i])
			st.add_vertex(lv[i])
	elif near != null and near.get_surface_count() > 0:
		var na: Array = near.surface_get_arrays(0)
		var nvv: PackedVector3Array = na[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = na[Mesh.ARRAY_NORMAL]
		var nu: PackedVector2Array = na[Mesh.ARRAY_TEX_UV]
		var ni: PackedInt32Array = na[Mesh.ARRAY_INDEX]
		if ni.size() == 0:
			for i in nvv.size(): ni.append(i)
		for i in ni:
			st.set_normal(nn[i]); st.set_uv(nu[i]); st.add_vertex(nvv[i])
	else:
		return ArrayMesh.new()
	st.index()
	st.generate_tangents()
	var fm: ArrayMesh = st.commit()
	return fm if fm != null else ArrayMesh.new()


func _stone_material(scan: String) -> Material:
	if _world != null and _world.scanned:
		var more := {
			"grained": 1.0, "scale": 1.0, "atlas": 1.0, "grey_mix": 0.55,
			"tint": Color(0.88, 0.86, 0.81), "rough": 0.98, "shine": 0.03, "relief": 0.0,
			# The foot of the wall stays wet and dark, with barnacle and oyster
			# crusts in its lower 40 cm; above the tide line it dries grey-brown.
			"weed_top": 0.58, "wet_cover": 0.68, "shell_scale": 0.10, "shell_crust": 0.50,
			"silt": 0.20, "silt_top": 0.68,
		}
		var m: Material = TidalWorks.coat(_world, scan, Color.WHITE, more)
		if m != null: return m
	var fallback := StandardMaterial3D.new()
	var pf: String = "res://assets/photoreal/%s_diff.webp" % scan
	if ResourceLoader.exists(pf):
		fallback.albedo_texture = load(pf)
	fallback.albedo_color = Color(.62, .58, .52)
	fallback.roughness = .92
	return fallback


func _load_wall() -> void:
	_stones.clear(); _stone_kind.clear(); _kind_stones = [[], [], [], [], [], [], [], []]
	_stone_kind_idx.clear(); _slot_spills.clear(); _shown_stones.clear()
	_stones.resize(0)
	if not FileAccess.file_exists(WALL_JSON): return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WALL_JSON))
	if not (parsed is Dictionary): return
	var data: Dictionary = parsed
	var ring: Dictionary = data.get("ring", {})
	_ring_gap_half = float(ring.get("gap_half", 0.11))
	var site3 := Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	for sv in data.get("stones", []):
		var st: Array = sv
		var kind := clampi(int(st[0]), 0, _kinds.size() - 1)
		var local_b := Basis(Vector3(float(st[1]), float(st[2]), float(st[3])), Vector3(float(st[4]), float(st[5]), float(st[6])), Vector3(float(st[7]), float(st[8]), float(st[9])))
		var lp := Vector3(float(st[10]), 0.0, float(st[12]))
		var wp := site3 + _wall_turn * lp
		var gy := _ground(wp.x, wp.z)
		var xf := Transform3D(_wall_turn * local_b, Vector3(wp.x, float(st[11]) + gy, wp.z))
		var si := _stones.size()
		_stones.append(xf)
		_stone_kind.append(kind)
		_kind_stones[kind].append(si)
		_stone_kind_idx.append(_kind_stones[kind].size() - 1)
	for key in data.get("collapses", {}):
		var slot := int(key)
		var entries: Array = []
		for ev in data["collapses"][key]:
			var ent: Array = ev
			var kind := int(_stone_kind[int(ent[0])]) if int(ent[0]) < _stone_kind.size() else 0
			var b := Basis(Vector3(float(ent[1]), float(ent[2]), float(ent[3])), Vector3(float(ent[4]), float(ent[5]), float(ent[6])), Vector3(float(ent[7]), float(ent[8]), float(ent[9])))
			var lp := Vector3(float(ent[10]), 0.0, float(ent[12]))
			var wp := site3 + _wall_turn * lp
			var gy := _ground(wp.x, wp.z)
			var xf := Transform3D(_wall_turn * b, Vector3(wp.x, float(ent[11]) + gy, wp.z))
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
		smm.mesh = _far_meshes[k]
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
				mm.mesh = _kinds[int(k)].mesh if mode == 0 else _far_meshes[int(k)]
				mm.instance_count = idxs.size()
				for j in idxs.size():
					mm.set_instance_transform(j, _stones[int(idxs[j])])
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
	_build_collision()
	_find_perch()


func _stone_box_world(xf: Transform3D, box: AABB) -> AABB:
	var out := AABB(xf.basis * Vector3(box.position.x, box.position.y, box.position.z) + xf.origin, Vector3.ZERO)
	for c in 8:
		var lp := Vector3(box.end.x if c & 1 else box.position.x, box.end.y if c & 2 else box.position.y, box.end.z if c & 4 else box.position.z)
		out = out.expand(xf.basis * lp + xf.origin)
	return out


func _find_perch() -> void:
	var pool_angle := atan2(Weir.POOL.y - Weir.SITE.y, Weir.POOL.x - Weir.SITE.x)
	_perch_angle = pool_angle
	_bird_slot = 1
	var best_d := 999.0
	for i in range(1, Weir.COLUMNS - 1):
		var a := Weir.column_angle(i)
		var d := absf(wrapf(a - pool_angle, -PI, PI))
		if d < best_d:
			best_d = d
			_bird_slot = i
	var top := -99.0
	var low := -99.0
	for i in _stones.size():
		var xf := _stones[i]
		var a := atan2(xf.origin.z - Weir.SITE.y, xf.origin.x - Weir.SITE.x)
		if absf(wrapf(a - pool_angle, -PI, PI)) > 0.10: continue
		var box: AABB = _kinds[_stone_kind[i]].box
		var hi := xf.origin.y
		for c in 8:
			var p := Vector3(box.end.x if c & 1 else box.position.x, box.end.y if c & 2 else box.position.y, box.end.z if c & 4 else box.position.z)
			hi = maxf(hi, (xf.basis * p + xf.origin).y)
		top = maxf(top, hi)
		low = maxf(low, hi - 0.28)
	var g := _ground(Weir.SITE.x, Weir.SITE.y)
	_perch_top = top if top > g + 0.30 else g + 0.72
	_perch_low = maxf(g + 0.2, low if low > -50.0 else _perch_top - 0.26)


func _build_collision() -> void:
	_wall_body = StaticBody3D.new()
	_wall_body.name = "TidalWeir_wall"
	add_child(_wall_body)
	var d := TAU / float(Weir.COLUMNS)
	var a0 := Weir.entrance_angle() + d
	var a1 := Weir.entrance_angle() + TAU - d
	const SEGS := 18
	var span := a1 - a0
	var radius: float = Weir.R_IN + 0.30
	for s in SEGS:
		var step := span / SEGS
		var mid := a0 + step * (s + 0.5)
		var c := Vector2(Weir.SITE.x + cos(mid) * radius, Weir.SITE.y + sin(mid) * radius)
		var g: float = _ground(c.x, c.y)
		var length: float = 2.0 * radius * sin(step * 0.5) + 0.05
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 0.95, length)
		col.shape = box
		col.transform = Transform3D(Basis(Vector3.UP, -mid), Vector3(c.x, g + 0.36, c.y))
		_wall_body.add_child(col)


# --- Foot deposits, puddles and gap marks ------------------------------------------

func _build_foot() -> void:
	if _world == null or not _world.scanned: return
	var foot_mesh := _ribbon_ring(Weir.R_OUT - 0.06, Weir.R_OUT + 0.58, 0.035, 0.0)
	var inner_mesh := _ribbon_ring(Weir.R_IN - 0.46, Weir.R_IN + 0.05, -0.035, 0.0)
	for mesh in [foot_mesh, inner_mesh]:
		if mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.name = "Weir_mud_foot"
		mi.mesh = mesh
		var mat := ShaderMaterial.new()
		mat.shader = WEIR_FOOT_SHADER
		mat.set_shader_parameter("mode", 0.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# Puddles held in the outer foot, at the lowest patches of the ring.
	var puddles := [[0.45, 0.32, 0.20], [1.05, 0.24, 0.17], [1.75, 0.36, 0.22], [2.5, 0.22, 0.15], [3.1, 0.30, 0.18], [3.85, 0.25, 0.16], [4.6, 0.35, 0.20], [5.25, 0.22, 0.15], [5.9, 0.30, 0.19]]
	for one in puddles:
		var a := float(one[0])
		var c := Vector2(Weir.SITE.x + cos(a) * (Weir.R_OUT + 0.38), Weir.SITE.y + sin(a) * (Weir.R_OUT + 0.38))
		var h := _ground(c.x, c.y)
		if h < 0.025: continue
		var quads := _puddle_mesh(c, float(one[1]), float(one[2]), h + 0.014, a)
		var pi := MeshInstance3D.new()
		pi.name = "Weir_puddle"
		pi.mesh = quads
		var pm := ShaderMaterial.new()
		pm.shader = WEIR_PUDDLE_SHADER
		pm.set_shader_parameter("mode", 0.0)
		pi.material_override = pm
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pi)


func _ribbon_ring(r0: float, r1: float, side: float, mode: float) -> ArrayMesh:
	var segs := 128
	var rows := 4
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for s in segs + 1:
		var a := TAU * s / segs
		for j in rows:
			var t := float(j) / float(rows - 1)
			var r: float = lerpf(r0, r1, t)
			var x: float = Weir.SITE.x + cos(a) * r
			var z: float = Weir.SITE.y + sin(a) * r
			var g: float = _ground(x, z)
			var bump := 0.018 * sin(a * 7.0 + t * 5.0) + 0.012 * sin(a * 17.0 + t * 11.0)
			var y: float = g + 0.014 + bump * (1.0 if side > 0.0 else 0.5)
			verts.append(Vector3(x, y, z))
			norms.append(Vector3(0.0, 1.0, 0.0))
			uvs.append(Vector2(t, float(s) / float(segs)))
	for s in segs:
		for j in rows - 1:
			var a0 := s * rows + j
			var a1 := a0 + 1
			var b0 := (s + 1) * rows + j
			var b1 := b0 + 1
			idx.append_array(PackedInt32Array([a0, b0, a1, a1, b0, b1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _puddle_mesh(center: Vector2, length: float, wide: float, y: float, angle: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs := 16
	verts.append(Vector3(center.x, y, center.y))
	norms.append(Vector3(0.0, 1.0, 0.0))
	uvs.append(Vector2(0.5, 0.5))
	for i in segs:
		var a := TAU * i / segs
		var lx := cos(a) * length
		var lz := sin(a) * wide
		var x := center.x + cos(angle) * lx - sin(angle) * lz
		var z := center.y + sin(angle) * lx + cos(angle) * lz
		verts.append(Vector3(x, _ground(x, z) + 0.016, z))
		norms.append(Vector3(0.0, 1.0, 0.0))
		uvs.append(Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
	for i in segs:
		idx.append_array(PackedInt32Array([0, 1 + (i + 1) % segs, 1 + i]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_gap_marks() -> void:
	if _world == null or not _world.scanned: return
	_gap_marks.clear()
	for slot in range(1, Weir.COLUMNS - 1):
		var a := Weir.column_angle(slot)
		var ring := _mark_ribbon(a, 0.14, 0.09, 0.06, 0.0)
		var flow := _mark_ribbon(a, 0.026, 0.016, 0.008, 1.0)
		for pair in [[ring, 1.0, "stain"], [flow, 0.0, "flow"]]:
			var mi := MeshInstance3D.new()
			mi.name = "Weir_%s_%d" % [pair[2], slot]
			mi.mesh = pair[0]
			var mat := ShaderMaterial.new()
			if String(pair[2]) == "stain":
				mat.shader = WEIR_FOOT_SHADER
				mat.set_shader_parameter("mode", 1.0)
			else:
				mat.shader = WEIR_PUDDLE_SHADER
				mat.set_shader_parameter("mode", 1.0)
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			if not _gap_marks.has(slot): _gap_marks[slot] = []
			_gap_marks[slot].append(mi)


func _mark_ribbon(angle: float, top_half: float, foot_half: float, lift: float, mode: float) -> ArrayMesh:
	var steps := 8
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var tangent := Vector2(-sin(angle), cos(angle))
	var dir := Vector2(cos(angle), sin(angle))
	# The outer face of the wall: top (R_OUT - 0.45 at ground + 0.62) down to
	# the outer foot (R_OUT + 0.35). Wider at the top, narrower at the foot.
	var top_c := Vector2(Weir.SITE.x + dir.x * (Weir.R_OUT - 0.38), Weir.SITE.y + dir.y * (Weir.R_OUT - 0.38))
	var foot_c := Vector2(Weir.SITE.x + dir.x * (Weir.R_OUT + 0.34), Weir.SITE.y + dir.y * (Weir.R_OUT + 0.34))
	var g_top := _ground(top_c.x, top_c.y) + 0.60
	var g_foot := _ground(foot_c.x, foot_c.y)
	for i in steps + 1:
		var t := float(i) / float(steps)
		var c := top_c.lerp(foot_c, t)
		var r_out := Weir.R_OUT - 0.38 + 0.72 * t + lift
		c = Vector2(Weir.SITE.x + dir.x * r_out, Weir.SITE.y + dir.y * r_out)
		var y: float = lerpf(g_top, g_foot + 0.015, t)
		# Follow the outer face: slightly bulged between top and foot.
		y = maxf(y, _ground(c.x, c.y) + 0.02)
		var half: float = lerpf(top_half, foot_half, t)
		for sgn in [-1.0, 1.0]:
			var q: Vector2 = c + tangent * half * float(sgn)
			var yy: float = maxf(y if step_lt(t, 0.999) else _ground(q.x, q.y) + 0.018, _ground(q.x, q.y) + 0.012)
			verts.append(Vector3(q.x, yy + lift, q.y))
			var nrm := Vector3(dir.x, 0.65, dir.y).normalized()
			norms.append(nrm)
			uvs.append(Vector2(1.0 if float(sgn) > 0.0 else 0.0, t))
	for i in steps:
		var a0 := i * 2
		var a1 := a0 + 1
		var b0 := a0 + 2
		var b1 := a0 + 3
		idx.append_array(PackedInt32Array([a0, a1, b0, b0, a1, b1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func step_lt(a: float, b: float) -> bool:
	return a < b


# --- Bird -------------------------------------------------------------------------

func _build_bird() -> void:
	if _world == null: return
	var angle: float = _perch_angle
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
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _bird_yaw).scaled(Vector3.ONE * .86), Vector3(_bird_x, _perch_top - 0.02, _bird_z)))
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
	_update_gap_marks()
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
				_play_roll(Vector3(c.x, _ground(c.x, c.y) + 0.45, c.y))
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
	_shown_stones[stone] = xf
	if stone < 0 or stone >= _stone_views.size(): return
	var site3 := Vector3(Weir.SITE.x, 0.0, Weir.SITE.y)
	for view: Array in _stone_views[stone]:
		var node: MultiMeshInstance3D = view[0]
		if node == null: continue
		var j := int(view[1])
		if int(view[2]) == 2:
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
	for slot in _gap_marks:
		var mark_on: bool = int(_state.down[slot]) != 0 and not _repair_anim.has(slot)
		for mi: MeshInstance3D in _gap_marks[slot]:
			mi.visible = mark_on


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
				_play_thud(Vector3(c.x, _ground(c.x, c.y) + 0.55, c.y))
			_apply_stones()


# --- Fish in the pool -------------------------------------------------------------

func _build_fish_nodes() -> void:
	for n in _fish_nodes:
		if is_instance_valid(n): n.queue_free()
	for w in _wake_nodes:
		if is_instance_valid(w): w.queue_free()
	_fish_nodes.clear(); _fish_top.clear(); _fish_rate.clear(); _wake_timer.clear(); _wake_nodes.clear()
	if _state == null: return
	if _wake_mesh == null: _wake_mesh = _make_wake_mesh()
	if _wake_mat == null:
		_wake_mat = ShaderMaterial.new()
		_wake_mat.shader = WEIR_WAKE_SHADER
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
					skin.set_shader_parameter("open_air", 0.0)
		node.motion(4.0, .15)
		_fish_nodes.append(node)
		_fish_top.append(_model_profile(node))
		_fish_rate.append(-1.0)
		_wake_timer.append(0.3 + 0.45 * float(i))
		var wake := MeshInstance3D.new()
		wake.name = "Weir_wake_%d" % i
		wake.mesh = _wake_mesh
		wake.material_override = _wake_mat
		wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wake.visible = false
		wake.set_instance_shader_parameter("phase", float(i) * 0.37)
		add_child(wake)
		_wake_nodes.append(wake)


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


## A V-shaped pair of foam ribbons lying at the water surface. The apex is at
## the fish (+X), the two arms run back and out; UV.x runs along an arm.
func _make_wake_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for side in [-1.0, 1.0]:
		var s: float = float(side)
		var steps := 5
		for i in steps + 1:
			var t := float(i) / float(steps)
			var x: float = lerpf(0.08, -0.82, t)
			var z: float = s * lerpf(0.012, 0.34, t)
			# Width of each foam ribbon; the apex tapers to a point.
			var w: float = lerpf(0.004, 0.020, t)
			var dx := Vector3(-0.90, 0.0, s * 0.328).normalized()
			var side_v := Vector3(-dx.z, 0.0, dx.x)
			for e in 2:
				var off := side_v * (w if e == 0 else -w)
				verts.append(Vector3(x, 0.0, z) + off)
				norms.append(Vector3(0.0, 1.0, 0.0))
				uvs.append(Vector2(t, 0.0 if e == 0 else 1.0))
		var base := 0 if s < 0.0 else (steps + 1) * 2
		for i in steps:
			var a := base + i * 2
			idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _update_fish_visuals(dt: float) -> void:
	if _state == null: return
	var present := 0
	for i in _fish_nodes.size():
		var node: MeshInstance3D = _fish_nodes[i]
		if not is_instance_valid(node): continue
		var one: Dictionary = _state.fish[i] if i < _state.fish.size() else {}
		var show := not one.is_empty() and not bool(one.caught) and not bool(one.lost)
		node.visible = show
		if i < _wake_nodes.size() and is_instance_valid(_wake_nodes[i]):
			_wake_nodes[i].visible = show
		if not show: continue
		present += 1
		var scale := float(one.cm) * 0.01
		var prof: Dictionary = _fish_top[i]
		var fin_top := float(prof.get("fin", .2))
		var body_top := float(prof.get("body", .1))
		# Only the dorsal fin and the tip of the tail show above the surface;
		# the body and eyes stay just under it. The fish is tilted a little
		# tail-high so the tail fin also cuts the water.
		var above := clampf(0.008 + 0.016 * scale, 0.008, 0.015)
		var below := clampf(0.002 + 0.004 * scale, 0.002, 0.005)
		var y_center: float = -fin_top * scale + above
		var body_world: float = y_center + body_top * scale
		if body_world > -below:
			y_center -= body_world + below
		var hd: Vector2 = Weir.heading_of(one)
		var yaw := atan2(-hd.y, hd.x)
		node.position = Vector3(float(one.pos.x), y_center, float(one.pos.y))
		node.quaternion = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, -0.13)
		if node.has_method("motion"):
			var rate: float = 4.0 + float(one.speed) * 9.0 + (7.0 if float(one.panic) > 0.0 else 0.0)
			if absf(rate - float(_fish_rate[i])) > 1.0:
				_fish_rate[i] = rate
				node.motion(rate, .15)
		if i < _wake_nodes.size() and is_instance_valid(_wake_nodes[i]):
			var wake: MeshInstance3D = _wake_nodes[i]
			var elong := clampf(0.28 + float(one.cm) * 0.010, 0.42, 0.74)
			wake.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(elong, 1.0, elong)), Vector3(float(one.pos.x), 0.012, float(one.pos.y)))
		# A faint ring now and then behind the V wake.
		_wake_timer[i] = float(_wake_timer[i]) - dt
		if float(_wake_timer[i]) <= 0.0:
			_wake_timer[i] = _fx_rng.randf_range(.85, 1.7)
			if _world != null and _world.has_method("touch_water"):
				var force: float = .042 if float(one.panic) > 0.0 else .012
				_world.touch_water(Vector3(float(one.pos.x), 0.0, float(one.pos.y)), force)
	if _bird_node != null:
		_bird_node.visible = present > 0


# --- The bird ---------------------------------------------------------------------

func _update_bird() -> void:
	if _bird_node == null: return
	var present := _state.present_count() if _state != null else 0
	_bird_node.visible = present > 0
	if not _bird_node.visible: return
	var down := _state != null and _bird_slot >= 0 and int(_state.down[_bird_slot]) != 0
	var y: float = (_perch_low if down else _perch_top) - 0.02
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
	_leak_player.position = Vector3(mid.x, _ground(mid.x, mid.y) + 0.45, mid.y)
	_leak_player.volume_db = -19.0 + 2.0 * float(mini(gaps, 4) - 1)
	_leak_player.pitch_scale = .94 + .04 * float(mini(gaps, 4))
	if not _leak_player.playing: _leak_player.play()


func _update_gap_marks() -> void:
	if _state == null or _gap_marks.is_empty(): return
	for slot in _gap_marks:
		var on: bool = int(_state.down[slot]) != 0 and not _repair_anim.has(slot)
		for mi: MeshInstance3D in _gap_marks[slot]:
			mi.visible = on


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
