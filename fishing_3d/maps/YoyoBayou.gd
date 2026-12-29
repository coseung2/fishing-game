extends Node3D
## 낙우송 호수의 요요 릴: 가지 자리 찾기, 걸기·확인, 물릴 때의 소리·가지 휨·물결,
## 나무 이름표. Lake가 이 노드를 호수에 붙이고 E와 매 프레임의 tick을 넘긴다.
##
## 자리는 손으로 찍지 않고 지형과 나무 규칙으로 찾는다(YoyoBayou.find_sites):
## 걸어 다닐 수 있는 흙에서 손이 닿는 낮은 가지. 부두와 같은 곳에서 출발해
## 걸어서 닿는 육지만 고른다(물이 갈라놓은 건너편 기슭은 뺀다).
## 가지 모델(assets/photoreal/cypress/yoyo/bough.glb)의 두 수형(3 m, 4.5 m)을
## 줄기의 실제 껍질에 심는다. 모델 네 개(bough·reel·tag·twine)와 bough.glb의
## 수형·hang이 없으면 models_ready()가 false이고 Lake는 이 노드를 아예 만들지 않는다.

const Yoyo := preload("res://scripts/fishing/Yoyo.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const YoyoSounds := preload("res://scripts/audio/YoyoSounds.gd")
const BOUGH_SHADER := preload("res://maps/photoreal/BoughBend.gdshader")
const TRUNK_BARK := preload("res://assets/photoreal/cypress/trees/bark_diff.webp")
## 밑동 30 cm를 줄기 쪽으로 1.72배까지 벌리고, 닿는 6 cm에서 줄기 껍질 색으로 섞는다.
const ROOT_FLARE := 1.72
const ROOT_FLARE_LEN := 0.30
const ROOT_BLEND := 0.06
const CypressRootShapes := preload("res://maps/photoreal/CypressRootShapes.gd")
const WET_TREES := "res://assets/photoreal/cypress/trees/"

const DIR := "res://assets/photoreal/cypress/yoyo/"
const MODEL_FILES := {
	"bough": DIR + "bough.glb", "reel": DIR + "reel.glb",
	"tag": DIR + "tag.glb", "twine": DIR + "twine.glb",
}
## 시험용으로만: {"bough": ..., "reel": ..., "tag": ..., "twine": ...}를 넣으면
## 파일 대신 그 모형/또는 null을 쓴다. 게임에서는 비워 둔다.
static var model_override := {}

## 가지 모델의 두 수형: 0형 3.0 m(피벗 높이 1.20~1.55 m, hang 2.25 m), 1형 4.5 m
## (1.30~1.60 m, hang 3.375 m). 피벗은 줄기 껍질에 닿는 점이고 +X가 뻗는 방향,
## +Y가 위다. 자리는 이 두 수형의 실제 모델 hang으로 찾는다.
const FORM_PIVOT := [Vector2(1.20, 1.55), Vector2(1.30, 1.60)]
## 고리 밑 물 깊이 13 cm 이상(미끼·바늘이 바닥에 박히지 않게)~2.8 m.
const BRANCH_DEPTH := Vector2(0.13, 2.8)
## hang에서 발자리를 찾는 거리와 방향. 손이 닿는 1.4 m 안만 쓴다.
const STRANDS := [0.8, 1.0, 1.2, 1.4]
const BRANCH_DIRS := 48
const STAND_DIRS := 24
const STAND_SHORE := 0.25
const STAND_HEIGHT := Vector2(0.03, 1.4)
const STAND_SLOPE := 0.6
const TREE_CLEAR := 0.55
## 발자리가 가지 밑에 겹치지 않게, 가지가 자기 줄기 밖에서 던질 자리를
## 막지 않게 남기는 여유(m).
const STAND_BOUGH_CLEAR := 0.45
const BOUGH_CAST_CLEAR := 0.7
const DECK_Z := Vector2(-0.8, 35.5)
const FLOOR_Z := Vector2(-2.6, 5.8)
## 릴의 고리(hang)가 물 위에 앉는 높이(m)와, 피벗이 줄기 껍질에 박히는 깊이(m).
const HANG_HEIGHT := Vector2(0.75, 1.1)
const EMBED_DEPTH := Vector2(0.05, 0.10)
## 가지가 땅에 묻히지 않게, 발자리 땅보다 이만큼 이상 높아야 한다.
const HANG_GROUND_GAP := 0.25
## 서 있는 사람이 손을 뻗어 릴에 닿는 거리(m)와, 고리가 땅 위에 있어야 하는 높이.
const HAND_REACH := 1.4
const HANG_ABOVE_GROUND := Vector2(0.2, 1.6)
## 물가에 고른 자리를 호수 중심에서 본 각도로 9° 이상 띄워 최대 12곳 고른다.
## 그래도 10곳이 안 되면(나무가 드문 기슭) 남은 후보 중 가장 먼 것을 채운다.
const MIN_GAP_DEG := 9.0
const MIN_SPOTS := 10
const WANT_SPOTS := 12
## 걸음 판정 격자(m).
const GRID_STEP := 0.8
## 이름표: 글자가 보이는 거리, 빈 면 100x43 mm와 안쪽 여백, 실제 글꼴 크기.
const TAG_SHOW := 6.5
const TAG_ZONE := Vector2(0.100, 0.043)
const TAG_FIT := Vector2(0.094, 0.036)
const TAG_FONT_SIZE := 128
const TAG_SINGLE_EM := 0.009
const TAG_NUMBER_EM := 0.016
## 이름표는 가지 끝에서 이만큼 안쪽 아래에 건다(릴 고리보다 바깥쪽이라 서 있는
## 사람 가까이에 걸리고, 굽힘 가중치가 커 함께 휜다). 모델의 끈 고리 꼭대기
## (로컬 +Y 5.6cm)를 가지 껍질 아래면에 4mm 겹쳐 매단다.
const TAG_TIP_INSET := 0.15
const TAG_UNDERSIDE := 0.004
const TAG_LOOP_TOP := 0.056
## 가지의 굽힘(rad, +가 끝을 아래로)과 hang 꼭짓점 색 G(모델 191/255).
## 물렸을 때도 hang이 물 위 0.5 m 아래로 내려가지 않게 자리마다 각도를 제한한다.
const BEND_RAD := 0.16
const HANG_BEND_G := 191.0 / 255.0
const MIN_HANG_Y := 0.50
## 먼 가지는 수형별 l0/l1을 바꾼다.
const LOD_DISTANCE := 12.0
## 줄·바늘: 줄은 body/line_exit에서 hook/leader_in까지, 바늘 끝(미끼)은 수면 아래
## 10~30 cm. 자리 물 깊이에 맞춰 28 cm까지 넣되 바닥 위 3 cm는 남긴다.
const BAIT_DEPTH := 0.28
const LINE_SCALE := 0.003
const SOUND_UNIT := 3.2
const SOUND_FAR := 58.0

static var _sites_cache := {}
static var _forms_cache := []
static var _forms_cache_key := ""
static var _tree_map_id := 0
static var _tree_cache := {}
static var _scan_index := {}
static var _scan_index_ready := false
static var _scan_templates := {}
static var _wet_templates := {}
static var _tag_font_cache: FontFile
static var _line_mesh_cache: CylinderMesh
static var _line_mat_cache: StandardMaterial3D

var game
var world
var log
var sites: Array = []
var _views: Array = []
var _struck := {}
var _struck_time := {}
## 마지막으로 낸 소리 {"key", "kind"}, 마지막 물림 {"key", "anchor", "water", "snap"}.
var last_sound := {}
var last_strike := {}


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a.ang), float(b.ang)):
		return float(a.ang) < float(b.ang)
	return str(a.key) < str(b.key)


static func _angdist(a: float, b: float) -> float:
	var d := fposmod(absf(a - b), TAU)
	return minf(d, TAU - d)


## 모델 네 파일이 모두 있고, 가지 모델에 hang이 있을 때만 참. 없으면 기능을
## 켜지 않는다.
static func models_ready() -> bool:
	if not model_override.is_empty():
		for kind in ["bough", "reel", "tag", "twine"]:
			if model_override.get(kind) == null:
				return false
		return not _bough_forms().is_empty()
	for kind in MODEL_FILES:
		if not ResourceLoader.exists(MODEL_FILES[kind], "PackedScene"):
			return false
	return not _bough_forms().is_empty()


static func _model_node(kind: String) -> Node3D:
	if not model_override.is_empty():
		var one: Variant = model_override.get(kind)
		if one is PackedScene:
			return (one as PackedScene).instantiate() as Node3D
		if one is Node3D:
			return (one as Node3D).duplicate() as Node3D
		return null
	if not ResourceLoader.exists(MODEL_FILES[kind], "PackedScene"):
		return null
	var packed := load(MODEL_FILES[kind]) as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


static func _part(root: Node, names: Array) -> Node3D:
	if root == null:
		return null
	for wanted: String in names:
		var lower := wanted.to_lower()
		for node: Node in root.find_children("*", "Node3D", true, false):
			if String(node.name).to_lower() == lower:
				return node as Node3D
	return null


## 가지 모델의 수형들. 실제 bough.glb는 노드 0_l0·0_l1·1_l0·1_l1과 빈 노드
## hang_0·hang_1을 갖는다. [{index, hang_local, reach, span, tail, name}] 또는 [].
static func _bough_forms() -> Array:
	var key := "files"
	if not model_override.is_empty():
		key = "override:%s" % [model_override.get("bough")]
	if _forms_cache_key == key and not _forms_cache.is_empty():
		return _forms_cache
	_forms_cache_key = key
	_forms_cache = []
	var root := _model_node("bough")
	if root == null:
		return _forms_cache
	_forms_cache = _forms_from_root(root)
	root.free()
	return _forms_cache


static func _form_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a.index) != int(b.index):
		return int(a.index) < int(b.index)
	return str(a.name) < str(b.name)


static func _forms_from_root(root: Node3D) -> Array:
	var hangs := {}
	var meshes := {}
	for node: Node in root.find_children("*", "Node3D", true, false):
		var nm := String(node.name).to_lower()
		if nm.begins_with("hang"):
			var tail := nm.substr(4)
			var idx := -1
			if tail.is_empty():
				idx = 0
			elif tail.begins_with("_") and tail.substr(1).is_valid_int():
				idx = int(tail.substr(1))
			if idx >= 0:
				hangs[idx] = node as Node3D
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name).to_lower()
		var us := nm.find("_")
		if us <= 0:
			continue
		var left := nm.substr(0, us)
		if not left.is_valid_int():
			continue
		var fi := int(left)
		if not meshes.has(fi):
			meshes[fi] = {}
		if nm.substr(us + 1) == "l0":
			meshes[fi]["l0"] = mi
		elif nm.substr(us + 1) == "l1":
			meshes[fi]["l1"] = mi
	if hangs.is_empty():
		return []
	var indices: Array = hangs.keys()
	indices.sort()
	var out: Array = []
	for one: Variant in indices:
		var fi := int(one)
		var hang := hangs[fi] as Node3D
		if hang == null:
			continue
		var local := _local_origin(hang, root)
		var reach := Vector2(local.x, local.z).length()
		if reach <= 0.2:
			continue
		var span := 0.0
		var tail := PackedVector3Array()
		if meshes.has(fi):
			var ms: Dictionary = meshes[fi]
			var l0 := ms.get("l0") as MeshInstance3D
			if l0 != null and l0.mesh != null:
				var aabb := l0.mesh.get_aabb()
				span = aabb.end.x
				tail = _tail_samples(l0.mesh, aabb)
		if span <= 0.2:
			span = maxf(reach, 3.0 if fi == 0 else 4.5)
		out.append({"index": fi, "hang_local": local, "reach": reach, "span": span,
			"tail": tail, "name": str(fi)})
	out.sort_custom(_form_before)
	return out


## 모델 없이 규칙만 시험할 때의 두 수형(실제 모델과 같은 좌표).
static func _nominal_forms() -> Array:
	return [
		{"index": 0, "hang_local": Vector3(2.25, -0.45, 0.0), "reach": 2.25, "span": 3.0,
			"tail": PackedVector3Array(), "name": "0"},
		{"index": 1, "hang_local": Vector3(3.375, -0.55, 0.0), "reach": 3.375, "span": 4.5,
			"tail": PackedVector3Array(), "name": "1"},
	]


## 가지 밑동의 뒤쪽 꼭짓점(삽입 꼬리) 표본. 줄기 껍질에 5~10 cm 박히는지 잰다.
## 빠르게 재도록 둘레에서 고른 12점만 남긴다(시험은 실제 꼬리 꼭짓점 전부로 확인).
static func _tail_samples(mesh: Mesh, aabb: AABB) -> PackedVector3Array:
	var all := PackedVector3Array()
	var seen := {}
	var xmin := aabb.position.x
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not vv is PackedVector3Array:
			continue
		var verts: PackedVector3Array = vv
		for v: Vector3 in verts:
			if v.x > xmin + 0.015:
				continue
			var key := "%d:%d" % [roundi(v.y * 100.0), roundi(v.z * 100.0)]
			if seen.has(key):
				continue
			seen[key] = true
			all.append(v)
	if all.size() <= 12:
		return all
	var cy := 0.0
	var cz := 0.0
	for v: Vector3 in all:
		cy += v.y
		cz += v.z
	cy /= float(all.size())
	cz /= float(all.size())
	var ranked: Array = []
	for v: Vector3 in all:
		ranked.append({"p": v, "a": atan2(v.z - cz, v.y - cy)})
	ranked.sort_custom(_tail_before)
	var out := PackedVector3Array()
	for k in 12:
		var idx := mini(ranked.size() - 1, int(round(float(k) * float(ranked.size()) / 12.0)))
		out.append((ranked[idx] as Dictionary).p)
	return out


static func _tail_before(a: Dictionary, b: Dictionary) -> bool:
	return float(a.a) < float(b.a)


## hang의 자기 수형 피벗 기준 위치. (부모 변환이 모두 같아 보통 그대로지만,
## glb 노드에 위치·회전이 들어가도 맞게 센다.)
static func _local_origin(node: Node3D, ancestor: Node3D) -> Vector3:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t.origin


## 수형의 피벗 높이(물 위 m). 0형 1.20~1.55 m, 1형 1.30~1.60 m 안에서 나무·수형마다
## 정하고, hang 높이도 0.75~1.1 m 안에 든다.
static func _pivot_height(key: String, form_index: int, hang_y: float) -> float:
	var rg: Vector2 = FORM_PIVOT[clampi(form_index, 0, FORM_PIVOT.size() - 1)]
	var lo := maxf(rg.x, HANG_HEIGHT.x - hang_y)
	var hi := minf(rg.y, HANG_HEIGHT.y - hang_y)
	if hi < lo:
		hi = lo
	var h := Yoyo.stable_hash("yoyo-pivot|%s|%d" % [key, form_index]) % 1000
	return snappedf(lerpf(lo, hi, float(h) / 999.0), 0.01)


# --- 나무의 실제 껍질 찾기 -----------------------------------------------------

static func _reset_trees_for(map: Node3D) -> void:
	var id := map.get_instance_id() if map != null else 0
	if _tree_map_id != id:
		_tree_map_id = id
		_tree_cache = {}
		_scan_index = {}
		_scan_index_ready = false
		_scan_templates = {}


static func _tree(map: Node3D, trunks: PackedVector3Array, ti: int) -> Dictionary:
	_reset_trees_for(map)
	if _tree_cache.has(ti):
		return _tree_cache[ti]
	var d := {}
	if ti >= 0 and ti < trunks.size():
		# Both renderers read the same wet-stand poses saved by CypressBayou and
		# the real tree template, so the player sees exactly the trees the rule
		# tests. Older/synthetic maps without poses fall back to their own mesh.
		d = _build_wet_tree(map, trunks[ti], ti)
		if d.is_empty():
			if bool(map.get("scanned")):
				d = _build_scanned_tree(map, trunks[ti])
			else:
				d = _build_mesh_tree(map, trunks[ti])
	_tree_cache[ti] = d
	return d


## 두 렌더러가 함께 쓰는 실제 낙우송 껍질: CypressBayou의 wet-stand pose와
## CypressTrees.wet의 기울기·굵기·종·per_root를 같은 식으로 계산한다.
static func _build_wet_tree(map: Node3D, t: Vector3, ti: int) -> Dictionary:
	var poses: Variant = map.get("_tree_poses")
	if not poses is Array or ti < 0 or ti >= (poses as Array).size():
		return {}
	var pose: Transform3D = poses[ti]
	if absf(pose.origin.x - t.x) > 0.02 or absf(pose.origin.z - t.z) > 0.02:
		return {}
	var h1 := fposmod(sin(pose.origin.x * 3.17 + pose.origin.z * 5.43) * 43758.5, 1.0)
	var h2 := fposmod(sin(pose.origin.x * 7.13 + pose.origin.z * 2.71) * 9183.1, 1.0)
	var lean := Basis(Vector3(cos(h2 * TAU), 0.0, sin(h2 * TAU)), deg_to_rad(8.0) * h1)
	var h3 := fposmod(sin(pose.origin.x * 2.03 + pose.origin.z * 9.11) * 3719.3, 1.0)
	var thick := 0.5 + 1.1 * h3
	var xf := Transform3D(lean * pose.basis * Basis.from_scale(Vector3(thick, 1.0, thick)) * (1.0 / 13.0),
		pose.origin + Vector3.UP * 0.37)
	var species := "bald_fluted" if posmod(floori(pose.origin.x * 3.31) + floori(pose.origin.z * 5.27), 2) == 0 else "bald_fork"
	var pt := xf.origin
	var tone := fposmod(sin(pt.x * 6.13 + pt.z * 13.27) * 5135.9, 1.0)
	var stain := fposmod(sin(pt.z * 5.49 + pt.x * 0.81) * 4815.2, 1.0)
	var tpl := _wet_template(species)
	if tpl.is_empty():
		return {}
	var high := float(tpl.high)
	var y_scale := maxf(absf(xf.basis.y.y), 0.001)
	var y1 := (1.0 - xf.origin.y) / y_scale - 0.7
	var y2 := (1.8 - xf.origin.y) / y_scale + 0.7
	var y_lo := minf(y1, y2)
	var y_hi := maxf(y1, y2)
	var per_root := Vector2(tone, stain)
	var sa: PackedVector3Array = tpl.a
	var sb: PackedVector3Array = tpl.b
	var sc: PackedVector3Array = tpl.c
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var c := PackedVector3Array()
	for i in sa.size():
		var v0: Vector3 = sa[i]
		var v1: Vector3 = sb[i]
		var v2: Vector3 = sc[i]
		var cy := (v0.y + v1.y + v2.y) / 3.0
		if cy < y_lo or cy > y_hi:
			continue
		a.append(_deform_bark(v0, per_root, high))
		b.append(_deform_bark(v1, per_root, high))
		c.append(_deform_bark(v2, per_root, high))
	if a.is_empty():
		return {}
	return {"kind": "wet", "xf": xf, "inv": xf.affine_inverse(), "a": a, "b": b, "c": c,
		"species": species, "tone": tone, "stain": stain, "high": high, "root_tint": Color(tone, tone, tone, 1.0)}


## 실제 낙우송 l0 껍질 메시(CypressRootShapes.tree를 거친 것)에서 낮은 구간
## 삼각형을 읽는다. 화면 재질 교체만 빠지고 스캔 지도와 기하가 같다.
static func _wet_template(species: String) -> Dictionary:
	if _wet_templates.has(species):
		return _wet_templates[species]
	var scene := load(WET_TREES + species + ".glb") as PackedScene
	if scene == null:
		return {}
	var inst := scene.instantiate()
	var mi := inst.find_child("l0", true, false) as MeshInstance3D
	if mi == null or not mi.mesh is ArrayMesh:
		inst.free()
		return {}
	var shaped: ArrayMesh = CypressRootShapes.tree(mi.mesh as ArrayMesh, species)
	var high := shaped.get_aabb().end.y
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var c := PackedVector3Array()
	for s in shaped.get_surface_count():
		var arrays: Array = shaped.surface_get_arrays(s)
		var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not vv is PackedVector3Array:
			continue
		var verts: PackedVector3Array = vv
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var ids := PackedInt32Array()
		if idx is PackedInt32Array:
			ids = idx
		var count := ids.size() / 3 if not ids.is_empty() else verts.size() / 3
		for j in count:
			var i0 := ids[j * 3] if not ids.is_empty() else j * 3
			var i1 := ids[j * 3 + 1] if not ids.is_empty() else j * 3 + 1
			var i2 := ids[j * 3 + 2] if not ids.is_empty() else j * 3 + 2
			var v0: Vector3 = verts[i0]
			var v1: Vector3 = verts[i1]
			var v2: Vector3 = verts[i2]
			var cy := (v0.y + v1.y + v2.y) / 3.0
			if cy < -0.5 or cy > 8.0:
				continue
			if maxf(maxf(Vector2(v0.x, v0.z).length(), Vector2(v1.x, v1.z).length()),
					Vector2(v2.x, v2.z).length()) > 4.2:
				continue
			a.append(v0); b.append(v1); c.append(v2)
	inst.free()
	var tpl := {"a": a, "b": b, "c": c, "high": high, "buttress": true}
	_wet_templates[species] = tpl
	return tpl


## 일반(비포토리얼) 지도: 그 줄기 자리에 그려진 회전체 나무 메시 그대로.
static func _build_mesh_tree(map: Node3D, t: Vector3) -> Dictionary:
	for node: Node in map.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf: Transform3D = mi.global_transform if mi.is_inside_tree() else mi.transform
		if absf(xf.origin.x - t.x) > 0.02 or absf(xf.origin.z - t.z) > 0.02:
			continue
		if absf(xf.basis.x.length() - t.y / 0.85) > 0.08:
			continue
		var a := PackedVector3Array()
		var b := PackedVector3Array()
		var c := PackedVector3Array()
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not vv is PackedVector3Array:
				continue
			var verts: PackedVector3Array = vv
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			var ids := PackedInt32Array()
			if idx is PackedInt32Array:
				ids = idx
			if ids.is_empty():
				for j in range(0, verts.size() - 2, 3):
					a.append(verts[j]); b.append(verts[j + 1]); c.append(verts[j + 2])
			else:
				for j in range(0, ids.size() - 2, 3):
					a.append(verts[ids[j]]); b.append(verts[ids[j + 1]]); c.append(verts[ids[j + 2]])
		if a.is_empty():
			continue
		return {"kind": "mesh", "xf": xf, "inv": xf.affine_inverse(), "a": a, "b": b, "c": c}
	return {}


## 포토리얼 지도: MultiMesh에 실제로 놓인 그 나무의 변환·per_root·껍질 메시.
static func _build_scanned_tree(map: Node3D, t: Vector3) -> Dictionary:
	if not _scan_index_ready:
		_scan_index_ready = true
		_scan_index = {}
		for node: Node in map.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := node as MultiMeshInstance3D
			if mmi == null:
				continue
			var pass_name := str(mmi.get_meta("cypress_pass", ""))
			if pass_name != "bald_fluted_l0" and pass_name != "bald_fork_l0":
				continue
			var mm: MultiMesh = mmi.multimesh
			if mm == null or mm.mesh == null:
				continue
			var species := pass_name.trim_suffix("_l0")
			for k in mm.instance_count:
				var world: Transform3D = mmi.transform * mm.get_instance_transform(k)
				if world.origin.length_squared() < 0.0001:
					continue
				var key := Vector2i(roundi(world.origin.x * 100.0), roundi(world.origin.z * 100.0))
				if not _scan_index.has(key):
					_scan_index[key] = {"xf": world, "custom": mm.get_instance_custom_data(k),
						"species": species, "mesh": mm.mesh}
	var tkey := Vector2i(roundi(t.x * 100.0), roundi(t.z * 100.0))
	if not _scan_index.has(tkey):
		return {}
	var info: Dictionary = _scan_index[tkey]
	var mesh: Mesh = info.mesh
	var tpl := _scan_template(str(info.species), mesh)
	if tpl.is_empty():
		return {}
	var xf: Transform3D = info.xf
	var custom: Color = info.custom
	var per_root := Vector2(custom.r, custom.g)
	var high := mesh.get_aabb().end.y
	var buttress := bool(tpl.get("buttress", true))
	var y_scale := maxf(absf(xf.basis.y.y), 0.001)
	var y1 := (1.0 - xf.origin.y) / y_scale - 0.7
	var y2 := (1.8 - xf.origin.y) / y_scale + 0.7
	var y_lo := minf(y1, y2)
	var y_hi := maxf(y1, y2)
	var sa: PackedVector3Array = tpl.a
	var sb: PackedVector3Array = tpl.b
	var sc: PackedVector3Array = tpl.c
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var c := PackedVector3Array()
	for i in sa.size():
		var v0: Vector3 = sa[i]
		var v1: Vector3 = sb[i]
		var v2: Vector3 = sc[i]
		var cy := (v0.y + v1.y + v2.y) / 3.0
		if cy < y_lo or cy > y_hi:
			continue
		if buttress:
			v0 = _deform_bark(v0, per_root, high)
			v1 = _deform_bark(v1, per_root, high)
			v2 = _deform_bark(v2, per_root, high)
		a.append(v0); b.append(v1); c.append(v2)
	if a.is_empty():
		return {}
	return {"kind": "scanned", "xf": xf, "inv": xf.affine_inverse(), "a": a, "b": b, "c": c}


## 한 포토리얼 나무 종의 껍질 삼각형(로컬 좌표, 가지가 낮은 구간만).
static func _scan_template(species: String, mesh: Mesh) -> Dictionary:
	var key := "%s:%d" % [species, mesh.get_instance_id()]
	if _scan_templates.has(key):
		return _scan_templates[key]
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var c := PackedVector3Array()
	var buttress := true
	for s in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if not mat is ShaderMaterial:
			continue
		if (mat as ShaderMaterial).get_shader_parameter("water_stem") == null:
			continue
		var modeled: Variant = (mat as ShaderMaterial).get_shader_parameter("modeled_bole")
		if modeled is bool:
			buttress = not bool(modeled)
		var arrays: Array = mesh.surface_get_arrays(s)
		var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not vv is PackedVector3Array:
			continue
		var verts: PackedVector3Array = vv
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var ids := PackedInt32Array()
		if idx is PackedInt32Array:
			ids = idx
		var count := ids.size() / 3 if not ids.is_empty() else verts.size() / 3
		for j in count:
			var i0 := ids[j * 3] if not ids.is_empty() else j * 3
			var i1 := ids[j * 3 + 1] if not ids.is_empty() else j * 3 + 1
			var i2 := ids[j * 3 + 2] if not ids.is_empty() else j * 3 + 2
			var v0: Vector3 = verts[i0]
			var v1: Vector3 = verts[i1]
			var v2: Vector3 = verts[i2]
			var cy := (v0.y + v1.y + v2.y) / 3.0
			if cy < -0.5 or cy > 8.0:
				continue
			if maxf(maxf(Vector2(v0.x, v0.z).length(), Vector2(v1.x, v1.z).length()),
					Vector2(v2.x, v2.z).length()) > 4.2:
				continue
			a.append(v0); b.append(v1); c.append(v2)
	var tpl := {"a": a, "b": b, "c": c, "buttress": buttress}
	_scan_templates[key] = tpl
	return tpl


## BayouTree.gdshader의 정적 변형(바람이 멈춘 값): 밑동 퍼짐·홈. y는 그대로.
static func _deform_bark(v: Vector3, per_root: Vector2, high: float) -> Vector3:
	if high <= 5.0:
		return v
	var ang := atan2(v.z, v.x)
	var ph := per_root.x * 3.7 + per_root.y * 2.1
	var lean_ang := ang + 0.12 * sin(v.y * 0.55 + ph) + 0.05 * sin(ang * 2.0 + ph * 1.3)
	var lump := cos(2.0 * lean_ang + ph) + 0.58 * cos(3.0 * lean_ang + 4.1 - ph * 0.7) \
		+ 0.34 * cos(5.0 * lean_ang + 1.3 + ph) + 0.18 * cos(7.0 * lean_ang - ph * 2.3)
	var shoulders := smoothstep(-1.7, 1.55, lump)
	var reach := 3.9 + 0.75 * sin(ang * 2.0 + ph * 2.0)
	var low := 1.0 - smoothstep(0.15, reach, v.y)
	var core := 1.0 - smoothstep(2.2, 5.0, v.y)
	var uneven := 0.55 + 0.45 * sin(v.y * 0.72 + ph * 0.8 + ang * 0.8)
	var fan := 1.8 + 1.2 * per_root.y
	var wall := clampf(0.45 + 0.55 * shoulders * uneven, 0.0, 1.0)
	var f := 1.0 - 0.10 * core + low * ((fan - 1.0) * wall) + 0.035 * core * sin(ang * 4.0 + v.y * 0.9 + ph)
	var xz := Vector2(v.x, v.z) * f
	var grooves := 5.0 + floorf(per_root.y * 2.99)
	var ga := ang + 0.10 * sin(v.y * 0.85 + ph * 0.6)
	var gutter := pow(maxf(0.0, cos(grooves * ga + ph * 1.7 + 0.45 * sin(ang * 2.0 - ph))), 3.0)
	var gdepth := (0.055 + 0.085 * per_root.x) * (1.0 - smoothstep(0.35, 3.3, v.y))
	var gdir := (Vector2(v.x, v.z) + Vector2(0.0001, 0.0)).normalized()
	xz -= gdir * gutter * gdepth
	return Vector3(xz.x, v.y, xz.y)


## 로컬 좌표 삼각형에서 광선이 처음 만나는 양의 t. 없으면 INF.
static func _ray_first(o: Vector3, d: Vector3, a: PackedVector3Array,
		b: PackedVector3Array, c: PackedVector3Array) -> float:
	var best := INF
	for i in a.size():
		var v0: Vector3 = a[i]
		var e1: Vector3 = b[i] - v0
		var e2: Vector3 = c[i] - v0
		var pv := d.cross(e2)
		var det := e1.dot(pv)
		if absf(det) < 0.000000001:
			continue
		var inv := 1.0 / det
		var tv := o - v0
		var u := tv.dot(pv) * inv
		if u < -0.00001 or u > 1.00001:
			continue
		var qv := tv.cross(e1)
		var w := d.dot(qv) * inv
		if w < -0.00001 or u + w > 1.00001:
			continue
		var t := e2.dot(qv) * inv
		if t > 0.0005 and t < best:
			best = t
	return best


## 세계 y 높이에서 줄기 축으로부터 수평 dir로 나간 광선이 만나는 실제 껍질 점.
static func _tree_bark_point(map: Node3D, trunks: PackedVector3Array, ti: int,
		world_y: float, dir2: Vector2) -> Dictionary:
	var tree := _tree(map, trunks, ti)
	if tree.is_empty():
		return {}
	var xf: Transform3D = tree.xf
	if absf(xf.basis.y.y) < 0.0001:
		return {}
	var yl := (world_y - xf.origin.y) / xf.basis.y.y
	var origin: Vector3 = xf * Vector3(0.0, yl, 0.0)
	var inv: Transform3D = tree.inv
	var o_l: Vector3 = inv * origin
	var d_l: Vector3 = inv.basis * Vector3(dir2.x, 0.0, dir2.y)
	var a: PackedVector3Array = tree.a
	var b: PackedVector3Array = tree.b
	var c: PackedVector3Array = tree.c
	var t := _ray_first(o_l, d_l, a, b, c)
	if not is_finite(t) or t > 12.0:
		return {}
	var hit_l := o_l + d_l * t
	return {"point": xf * hit_l, "local": hit_l, "t": t}


## 세계 점이 그 나무 껍질 안쪽으로 얼마나 들어가 있는가(+안, -밖). 같은 높이의
## 수평 광선으로 잰다.
static func _bark_depth(tree: Dictionary, world_point: Vector3) -> float:
	if tree.is_empty():
		return -1.0
	var inv: Transform3D = tree.inv
	var p_l: Vector3 = inv * world_point
	var r := Vector2(p_l.x, p_l.z).length()
	if r < 0.001:
		return -1.0
	var d_l := Vector3(p_l.x / r, 0.0, p_l.z / r)
	var a: PackedVector3Array = tree.a
	var b: PackedVector3Array = tree.b
	var c: PackedVector3Array = tree.c
	var t := _ray_first(Vector3(0.0, p_l.y, 0.0), d_l, a, b, c)
	if not is_finite(t):
		return -1.0
	return t - r


## 가지 밑동 꼬리 표본들이 모두 껍질 안 5~10 cm에 박혔는가. 통과하면 {min,max},
## 아니면 {}.
static func _embed_depths(tree: Dictionary, root_xf: Transform3D, tail: PackedVector3Array) -> Dictionary:
	if tail.is_empty():
		return {"min": 0.0, "max": 0.0}
	var lo := 1e9
	var hi := -1e9
	for pt: Vector3 in tail:
		var world: Vector3 = root_xf * pt
		var d := _bark_depth(tree, world)
		lo = minf(lo, d)
		hi = maxf(hi, d)
		if d < EMBED_DEPTH.x - 0.002 or d > EMBED_DEPTH.y + 0.004:
			return {}
	return {"min": lo, "max": hi}


## 줄기에서 2.4~4.8 m인 자리 전부. {index, key, trunk, bark, anchor, stand,
## water, tag, pivot, dir, depth, spot, label, hang_y, reach, form ...} 목록.
## forms는 가지 모델의 수형들. 비우면 선언된 두 수형(3 m, 4.5 m)을 쓴다.
static func find_sites(map: Node3D, forms := [], fresh := false) -> Array:
	if map == null or not map.has_method("height") or map.get("_trunks") == null or map.get("CENTER") == null:
		return []
	var use_forms: Array = forms
	if use_forms.is_empty():
		use_forms = _bough_forms()
	if use_forms.is_empty():
		use_forms = _nominal_forms()
	var form_sig: Array = []
	for f: Dictionary in use_forms:
		form_sig.append("%.2f:%.2f:%.2f" % [float(f.get("hang_local", Vector3.ZERO).x),
			float(f.get("hang_local", Vector3.ZERO).y), float(f.get("span", 0.0))])
	var trunks: PackedVector3Array = map.get("_trunks")
	var sig := "%s:%d:%d:%s:%s" % [str(map.get("scanned")), trunks.size(), _trunks_hash(trunks), str(map.walk_radius), str(form_sig)]
	if fresh:
		# A bake or a mismatch must not be hidden by a previous map's RAM hit.
		_sites_cache.erase(sig)
		_tree_map_id = 0
		_props_map = 0
		_cell_cache_map = 0
	if _sites_cache.has(sig):
		return (_sites_cache[sig] as Array).duplicate(true)
	_reset_trees_for(map)
	var reachable := _walk_reachable(map)

	var cands: Array = []
	for i in trunks.size():
		var one := _best_branch(map, trunks[i], trunks, i, use_forms, reachable)
		if not one.is_empty():
			one["trunk_index"] = i
			one["key"] = "%d:%d" % [roundi(trunks[i].x * 10.0), roundi(trunks[i].z * 10.0)]
			cands.append(one)
	var linked: Array = []
	for c: Dictionary in cands:
		var q: Vector2 = c.q
		var cell := _nearest_open(map, q.x, q.y)
		if reachable.has(cell):
			linked.append(c)
	if linked.is_empty():
		return []
	linked.sort_custom(_before)
	var chosen: Array = [linked[0]]
	while chosen.size() < WANT_SPOTS:
		var pick: Dictionary = {}
		var pick_d := -1.0
		for c: Dictionary in linked:
			if chosen.has(c):
				continue
			var d := 999.0
			for other: Dictionary in chosen:
				d = minf(d, _angdist(float(c.ang), float(other.ang)))
			if d > pick_d + 0.0001:
				pick = c
				pick_d = d
		if pick.is_empty():
			break
		if chosen.size() >= MIN_SPOTS and rad_to_deg(pick_d) < MIN_GAP_DEG:
			break
		chosen.append(pick)
	chosen.sort_custom(_before)

	var out: Array = []
	var center: Vector3 = map.get("CENTER")
	for n in chosen.size():
		var c: Dictionary = chosen[n]
		var t: Vector3 = c.trunk
		var dir: Vector2 = c.dir
		var anchor: Vector3 = c.anchor
		var bark: Vector3 = c.bark
		var p: Vector2 = Vector2(anchor.x, anchor.z)
		var site := {
			"index": n,
			"key": str(c.key),
			"trunk": t,
			"trunk_index": int(c.trunk_index),
			"bark": bark,
			"anchor": anchor,
			"stand": Vector3((c.q as Vector2).x, float(c.qy), (c.q as Vector2).y),
			"water": Vector3(p.x, 0.0, p.y),
			"tag": anchor,
			"pivot": bark,
			"dir": dir,
			"depth": float(c.depth),
			"spot": str(c.label),
			"ang": atan2(t.z - center.z, t.x - center.x),
			"hang_y": float(anchor.y),
			"branch_y": float(anchor.y),
			"pivot_y": float(c.pivot_y),
			"reach": float(c.reach_add),
			"span": float(c.span),
			"form": int(c.form),
			"hang_local": c.hang_local,
			"embed": c.embed,
			"tone": float(c.get("tone", 1.0)),
			"stain": float(c.get("stain", 0.0)),
		}
		out.append(site)
	_sites_cache[sig] = out.duplicate(true)
	return out


static func _trunks_hash(trunks: PackedVector3Array) -> int:
	var h := 0
	for t: Vector3 in trunks:
		h = (h * 31 + hash([snappedf(t.x, 0.01), snappedf(t.y, 0.01), snappedf(t.z, 0.01)])) & 0x7fffffff
	return h


static func _seg_dist(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var u := 0.0 if l2 <= 0.0 else clampf((q - a).dot(ab) / l2, 0.0, 1.0)
	return q.distance_to(a + ab * u)


## 가지가 자기 줄기에서 뻗은 뒤 부두·집·다른 나무 앞 던질 자리를 가로지르지
## 않는가. 가지에는 충돌을 두지 않지만, 던질 자리를 눈에 가리지 않게 건너뛴다.
static func _branch_clear_of_cast(map: Node3D, t: Vector3, bark: Vector2, p: Vector2) -> bool:
	var seglen := bark.distance_to(p)
	if seglen <= 0.01:
		return true
	var n := maxi(2, int(ceil(seglen / 0.3)))
	for s in range(1, n):
		var at := bark.lerp(p, float(s) / float(n))
		if at.distance_to(Vector2(t.x, t.z)) <= t.y + BOUGH_CAST_CLEAR:
			continue
		if map.cast_blocked(Vector3(at.x, 0.0, at.y)):
			return false
	return true


## 나무 하나에서 가장 좋은 가지 하나. 없으면 {}.
static func _best_branch(map: Node3D, t: Vector3, trunks: PackedVector3Array, ti: int, forms: Array, reachable: Dictionary = {}) -> Dictionary:
	var best: Dictionary = {}
	var key := "%d:%d" % [roundi(t.x * 10.0), roundi(t.z * 10.0)]
	var tree := _tree(map, trunks, ti)
	if tree.is_empty():
		return {}
	var min_reach := 99.0
	for form0: Dictionary in forms:
		min_reach = minf(min_reach, float(form0.get("reach", 0.0)))
	for fi in forms.size():
		var form: Dictionary = forms[fi]
		var hang_local: Vector3 = form.get("hang_local", Vector3.ZERO)
		var reach_add := float(form.get("reach", Vector2(hang_local.x, hang_local.z).length()))
		if reach_add <= 0.2:
			continue
		var span := float(form.get("span", 0.0))
		if span <= 0.2:
			span = maxf(reach_add, 3.0 if fi == 0 else 4.5)
		var tail: PackedVector3Array = form.get("tail", PackedVector3Array())
		var form_index := int(form.get("index", fi))
		var pivot_y := _pivot_height(key, form_index, hang_local.y)
		for k in BRANCH_DIRS:
			var a := TAU * float(k) / float(BRANCH_DIRS)
			var dir := Vector2(cos(a), sin(a))
			var hit := _tree_bark_point(map, trunks, ti, pivot_y, dir)
			if hit.is_empty():
				continue
			var bark_world: Vector3 = hit.point
			var yaw := -atan2(dir.y, dir.x)
			var basis := Basis(Vector3.UP, yaw)
			var anchor: Vector3 = bark_world + basis * hang_local
			var p := Vector2(anchor.x, anchor.z)
			var hp: float = map.height(p.x, p.y)
			if hp > -BRANCH_DEPTH.x or hp < -BRANCH_DEPTH.y:
				continue
			if map.cast_blocked(Vector3(p.x, 0.0, p.y)):
				continue
			var bark2 := Vector2(bark_world.x, bark_world.z)
			var tip := bark2 + dir * span
			if not _branch_clear_of_cast(map, t, bark2, tip):
				continue
			var root_xf := Transform3D(basis, bark_world)
			var emb := _embed_depths(tree, root_xf, tail)
			if emb.is_empty():
				continue
			var found := false
			for r: float in STRANDS:
				if r > HAND_REACH + 0.0001:
					continue
				for j in STAND_DIRS:
					var sa := TAU * float(j) / float(STAND_DIRS)
					var q: Vector2 = p + Vector2(cos(sa), sin(sa)) * r
					if q.length() > float(map.walk_radius) - 1.5:
						continue
					var on_deck: bool = (absf(q.x) < 1.05 and q.y > DECK_Z.x and q.y < DECK_Z.y) \
						or (absf(q.x) < 4.2 and q.y > FLOOR_Z.x and q.y < FLOOR_Z.y)
					var hq: float = map.height(q.x, q.y)
					if not on_deck:
						if map.shore(q.x, q.y) < STAND_SHORE:
							continue
						if hq < STAND_HEIGHT.x or hq > STAND_HEIGHT.y:
							continue
						var sl: float = absf(map.height(q.x + 0.35, q.y) - hq) + absf(map.height(q.x, q.y + 0.35) - hq)
						if sl > STAND_SLOPE:
							continue
					var ground_y: float = 0.9 if on_deck else hq
					if ground_y > anchor.y - HANG_GROUND_GAP:
						continue
					if Vector2(q.x - t.x, q.y - t.z).length() < t.y + TREE_CLEAR:
						continue
					var free := true
					for u: Vector3 in trunks:
						if u != t and Vector2(q.x - u.x, q.y - u.z).length() < u.y + TREE_CLEAR:
							free = false
							break
					if not free:
						continue
					if _blocked_by_prop(map, q.x, q.y, TREE_CLEAR):
						continue
					if _seg_dist(q, bark2, tip) < STAND_BOUGH_CLEAR:
						continue
					if not reachable.is_empty():
						var cell := _nearest_open(map, q.x, q.y)
						if not reachable.has(cell):
							continue
					var depth := -hp
					var score := minf(depth, 1.0) - 0.06 * r - 0.001 * float(k) \
						- 0.02 * maxf(0.0, reach_add - min_reach)
					if best.is_empty() or score > float(best.score):
						var label: String = Spots.classify(map, Vector3(p.x, 0.0, p.y))
						best = {
							"score": score, "trunk": t, "anchor": anchor, "bark": bark_world,
							"p": p, "q": q, "qy": ground_y, "r": r, "k": k, "depth": depth,
							"dir": dir, "form": fi, "reach_add": reach_add, "span": span,
							"pivot_y": pivot_y, "hang_local": hang_local, "embed": emb,
							"tone": float(tree.get("tone", 1.0)), "stain": float(tree.get("stain", 0.0)),
							"ang": atan2(t.z - float(map.get("CENTER").z), t.x - float(map.get("CENTER").x)),
							"label": label,
						}
					found = true
					break
				if found:
					break
	return best


## 걸어 다닐 수 있는 격자. 부두·데크와, 출발지에서 걸어서 이어지는 흙만.
static func _walk_reachable(map: Node3D) -> Dictionary:
	var spawn: Dictionary = map.spawn()
	var start := _nearest_open(map, float(spawn.position.x), float(spawn.position.z))
	var seen := {}
	if start.x > 9000:
		return seen
	var queue: Array = [start]
	seen[start] = true
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nb: Vector2i = cur + d
			if seen.has(nb):
				continue
			if absi(nb.x) > 102 or absi(nb.y) > 102:
				continue
			if not _cell_open(map, nb):
				continue
			if d.x != 0 and d.y != 0:
				if not _cell_open(map, Vector2i(cur.x + d.x, cur.y)) or not _cell_open(map, Vector2i(cur.x, cur.y + d.y)):
					continue
			seen[nb] = true
			queue.append(nb)
	return seen


static var _cell_cache := {}
static var _cell_cache_map := 0
static var _props_cache := []
static var _props_map := 0


## 이 지도에 실제로 선 둥근 장애물(나무·무릎뿌리·기둥): Vector3(x, z, 반지름).
static func _props(map: Node3D) -> Array:
	if _props_map == map.get_instance_id():
		return _props_cache
	var out := []
	for node: Node in map.find_children("*", "CollisionShape3D", true, false):
		var shape: CollisionShape3D = node as CollisionShape3D
		if shape == null or not (shape.shape is CylinderShape3D):
			continue
		# Build runs before the map enters the tree. The shape may be
		# on a raised/rotated body; its local position alone isn't its place.
		var at: Vector3 = shape.global_position if shape.is_inside_tree() else preload("res://maps/MapBase.gd").within(shape,map).origin
		out.append(Vector3(at.x, at.z, (shape.shape as CylinderShape3D).radius))
	_props_map = map.get_instance_id()
	_props_cache = out
	return out


static func _blocked_by_prop(map: Node3D, x: float, z: float, margin: float) -> bool:
	for one: Vector3 in _props(map):
		var r := one.z + margin
		if absf(one.x - x) > r or absf(one.y - z) > r:
			continue
		if Vector2(one.x - x, one.y - z).length() < r:
			return true
	return false


static func _cell_open(map: Node3D, c: Vector2i) -> bool:
	if _cell_cache_map != map.get_instance_id():
		_cell_cache_map = map.get_instance_id()
		_cell_cache = {}
	if _cell_cache.has(c):
		return bool(_cell_cache[c])
	var x := float(c.x) * GRID_STEP
	var z := float(c.y) * GRID_STEP
	var ok := _open_at(map, x, z)
	_cell_cache[c] = ok
	return ok


static func _open_at(map: Node3D, x: float, z: float) -> bool:
	if Vector2(x, z).length() > float(map.walk_radius) - 1.2:
		return false
	var on_deck: bool = (absf(x) < 0.84 and z > -0.8 and z < 36.0) \
		or (absf(x) < 4.2 and z > -2.6 and z < 5.8)
	if on_deck:
		return true
	if absf(x) >= 0.84 and absf(x) < 1.7 and z > 5.4 and z < 36.44:
		return false
	if map.shore(x, z) < 0.22:
		return false
	var h: float = map.height(x, z)
	if h < 0.02 or h > 1.5:
		return false
	var sl: float = absf(map.height(x + 0.4, z) - h) + absf(map.height(x, z + 0.4) - h)
	if sl > 0.65:
		return false
	var trunks: PackedVector3Array = map.get("_trunks")
	for t: Vector3 in trunks:
		if absf(t.x - x) > 2.0 or absf(t.z - z) > 2.0:
			continue
		if Vector2(x - t.x, z - t.z).length() < t.y + 0.5:
			return false
	if _blocked_by_prop(map, x, z, 0.4):
		return false
	return true


static func _nearest_open(map: Node3D, px: float, pz: float) -> Vector2i:
	var c := Vector2i(roundi(px / GRID_STEP), roundi(pz / GRID_STEP))
	var best := Vector2i(99999, 99999)
	var bd := 1e9
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			var q := c + Vector2i(dx, dz)
			if not _cell_open(map, q):
				continue
			var d := Vector2(float(q.x) * GRID_STEP, float(q.y) * GRID_STEP).distance_to(Vector2(px, pz))
			if d < bd:
				bd = d
				best = q
	return best


## Binary bark and bough inputs are fingerprinted by Baked. Also compare the
## actual planted stand and cylinders on arrival: added or moved obstacles
## cannot silently reuse a site selected for another layout.
static func _site_inputs(map:Node3D, forms:Array) -> PackedByteArray:
	var shape_data: Array = []
	for f:Dictionary in forms:
		shape_data.append([f.index, f.hang_local, f.span, f.tail])
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([map.walk_radius, map._trunks, map._tree_poses, _props(map), shape_data]))
	return digest.finish()


static func bake_sites(map:Node3D) -> Dictionary:
	if not model_override.is_empty() or not models_ready(): return {}
	var forms := _bough_forms()
	var positions := find_sites(map,forms,true)
	return {'inputs':_site_inputs(map,forms), 'sites':positions}


## 호수에 붙일 때 한 번.
func setup(owner_game, owner_world, owner_log) -> void:
	game = owner_game
	world = owner_world
	log = owner_log
	name = "YoyoBayou"
	position = Vector3.ZERO
	var forms := _bough_forms()
	if forms.is_empty():
		forms = _nominal_forms()
	var stored:Dictionary = world.baked_yoyo if "baked_yoyo" in world and model_override.is_empty() else {}
	if not stored.is_empty():
		_props_map = 0 # Check actual arrival obstacles even on a second setup.
	if stored.get('sites') is Array and stored.get('inputs') == _site_inputs(world,forms):
		sites = stored.sites.duplicate(true)
	else:
		sites = find_sites(world, forms, not stored.is_empty())
	_views = []
	for i in sites.size():
		_build_view(sites[i], i, forms)


func _channel(c: int) -> Vector4:
	match c:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1, 0, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0, 1, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0, 0, 1, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0, 0, 0, 1)
	return Vector4(1, 1, 1, 0) / 3.0


## 가지 모델에 붙은 스패니시모스 수염(BeardFiber)은 빈 자리의 끈 고리와 헷갈리므로
## 그 표면만 뺀 메시 사본을 쓴다. 줄기·부러진 가지 표면과 밑동 꼬리는 그대로 둔다.
static func _without_beard(mesh: Mesh) -> Mesh:
	if mesh == null:
		return mesh
	var beard := false
	for s in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if mat != null and "BeardFiber" in str(mat.resource_name):
			beard = true
			break
	if not beard:
		return mesh
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(s)
		if mat != null and "BeardFiber" in str(mat.resource_name):
			continue
		var arrays: Array = mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var idx := out.get_surface_count()
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays)
		if mat != null:
			out.surface_set_material(idx, mat)
		out.surface_set_name(idx, mesh.surface_get_name(s))
	return out


## 가지 모델의 재질(껍질 색·결·거칠기·홈)을 굽힘 셰이더로 옮긴다.
func _bend_material(base: Material, tone := 1.0, stain := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BOUGH_SHADER
	m.set_shader_parameter("root_flare", ROOT_FLARE)
	m.set_shader_parameter("root_flare_len", ROOT_FLARE_LEN)
	m.set_shader_parameter("root_blend", ROOT_BLEND)
	m.set_shader_parameter("trunk_tex", TRUNK_BARK)
	m.set_shader_parameter("trunk_tone", tone)
	m.set_shader_parameter("trunk_stain", stain)
	var b := base as BaseMaterial3D
	if b == null:
		return m
	m.set_shader_parameter("albedo_color", b.albedo_color)
	if b.albedo_texture != null:
		m.set_shader_parameter("albedo_tex", b.albedo_texture)
	if b.normal_enabled and b.normal_texture != null:
		m.set_shader_parameter("use_normal", true)
		m.set_shader_parameter("normal_tex", b.normal_texture)
		m.set_shader_parameter("normal_strength", b.normal_scale)
	m.set_shader_parameter("roughness", b.roughness)
	m.set_shader_parameter("metallic", b.metallic)
	if b.ao_enabled and b.ao_texture != null:
		m.set_shader_parameter("use_ao", true)
		m.set_shader_parameter("ao_tex", b.ao_texture)
		m.set_shader_parameter("ao_channel", _channel(b.ao_texture_channel))
	var orm := b as ORMMaterial3D
	if orm != null and orm.orm_texture != null:
		m.set_shader_parameter("use_roughness", true)
		m.set_shader_parameter("roughness_tex", orm.orm_texture)
		m.set_shader_parameter("roughness_channel", Vector4(0, 1, 0, 0))
		m.set_shader_parameter("use_metallic", true)
		m.set_shader_parameter("metallic_tex", orm.orm_texture)
		m.set_shader_parameter("metallic_channel", Vector4(0, 0, 1, 0))
	else:
		if b.roughness_texture != null:
			m.set_shader_parameter("use_roughness", true)
			m.set_shader_parameter("roughness_tex", b.roughness_texture)
			m.set_shader_parameter("roughness_channel", _channel(b.roughness_texture_channel))
		if b.metallic_texture != null:
			m.set_shader_parameter("use_metallic", true)
			m.set_shader_parameter("metallic_tex", b.metallic_texture)
			m.set_shader_parameter("metallic_channel", _channel(b.metallic_texture_channel))
	return m


func _line_mesh_res() -> CylinderMesh:
	if _line_mesh_cache == null:
		var m := CylinderMesh.new()
		m.top_radius = 0.5
		m.bottom_radius = 0.5
		m.height = 2.0
		m.radial_segments = 5
		m.rings = 0
		_line_mesh_cache = m
	return _line_mesh_cache


func _line_material() -> StandardMaterial3D:
	if _line_mat_cache == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("e5d2a6")
		m.roughness = 0.85
		m.metallic = 0.0
		m.emission_enabled = true
		m.emission = Color("e5d2a6")
		m.emission_energy_multiplier = 0.12
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_line_mat_cache = m
	return _line_mat_cache


## 두 점을 잇는 가는 원통 줄. CylinderMesh 높이 2를 길이에 맞춰 줄인다.
func _connect_line(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	if mi == null:
		return
	var delta := b - a
	var length := delta.length()
	if length < 0.001:
		mi.visible = false
		return
	var up := delta / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var side := up.cross(ref).normalized()
	var fwd := side.cross(up).normalized()
	var basis := Basis(side * LINE_SCALE, up * (length * 0.5), fwd * LINE_SCALE)
	var xf := Transform3D(basis, a + delta * 0.5)
	if mi.is_inside_tree():
		mi.global_transform = xf
	else:
		mi.transform = xf
	mi.visible = true


## 가지 껍질/부러진 가지 메시의 x 둘레에서 가장 아래 꼭짓점 y. 이름표 고리를
## 가지 아래면에 닿게 매다는 데 쓴다.
static func _branch_under_y(mesh: Mesh, x: float) -> float:
	if mesh == null:
		return -0.20
	for span: float in [0.06, 0.12, 0.25, 0.6]:
		var lo := 1e9
		for s in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(s)
			var nm := str(mat.resource_name) if mat != null else ""
			if nm != "" and not ("Bark" in nm or "Wood" in nm):
				continue
			var arrays: Array = mesh.surface_get_arrays(s)
			var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
			if not vv is PackedVector3Array:
				continue
			for v: Vector3 in (vv as PackedVector3Array):
				if absf(v.x - x) <= span:
					lo = minf(lo, v.y)
		if lo < 1e8:
			return lo
	return -0.20


## 가지 메시의 꼭짓점 색 G(굽힘 무게)를 x 위치에서 읽는다. 없으면 x/span.
func _bough_weight(mesh: Mesh, x: float, span: float) -> float:
	if mesh != null:
		var sum := 0.0
		var n := 0
		for s in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var vv: Variant = arrays[Mesh.ARRAY_VERTEX]
			var cc: Variant = arrays[Mesh.ARRAY_COLOR]
			if not vv is PackedVector3Array or not cc is PackedColorArray:
				continue
			var verts: PackedVector3Array = vv
			var cols: PackedColorArray = cc
			for j in verts.size():
				if absf(verts[j].x - x) <= 0.08:
					sum += cols[j].g
					n += 1
		if n > 0:
			return clampf(sum / float(n), 0.0, 1.0)
	return clampf(x / maxf(span, 0.1), 0.0, 1.0)


## 같은 Gowun 글꼴을 MSDF로 만들어 100x43 mm 이름표의 작은 글자가 1 m 밖과
## 손전등 아래에서도 번지지 않게 한다. 미리 크기를 정하지 않아도 선명하다.
static func _tag_font() -> FontFile:
	if _tag_font_cache == null:
		var f := preload("res://maps/PlaceFont.gd").measure().duplicate() as FontFile
		f.multichannel_signed_distance_field = true
		_tag_font_cache = f
	return _tag_font_cache


## 이름표 글자를 100x43 mm 빈 면 안에 실제 글자 폭으로 맞춘다. 짧은 이름은
## 한 줄, 길면 번호와 물고기 두 줄로 나눈다. {text, pixel_size}.
static func _tag_layout(top: Dictionary, number: String) -> Dictionary:
	var font: Font = preload("res://maps/PlaceFont.gd").measure()
	var fs := TAG_FONT_SIZE
	var num := number.strip_edges()
	var fish := ""
	if not top.is_empty():
		fish = "%s %.1fcm" % [str(top.get("name", "")), float(top.get("cm", 0.0))]
	var total_h := font.get_height(fs)
	if fish.is_empty():
		if num.is_empty():
			return {"text": "", "pixel_size": 0.000075}
		var nw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var npx := minf(minf(TAG_FIT.x / maxf(nw, 1.0), TAG_FIT.y / maxf(total_h, 1.0)),
			TAG_NUMBER_EM / float(fs))
		return {"text": num, "pixel_size": npx}
	if not num.is_empty():
		var one := "%s  %s" % [num, fish]
		var ow := font.get_string_size(one, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var opx := TAG_SINGLE_EM / float(fs)
		if ow * opx <= TAG_FIT.x and total_h * opx <= TAG_FIT.y:
			return {"text": one, "pixel_size": opx}
	var two := fish if num.is_empty() else "%s\n%s" % [num, fish]
	var lines := two.split("\n")
	var maxw := 1.0
	for line in lines:
		maxw = maxf(maxw, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var multi := font.get_multiline_string_size(two, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
	var height_px := multi.y if multi.y > 0.0 else float(lines.size()) * total_h
	var px := minf(TAG_FIT.x / maxw, TAG_FIT.y / maxf(height_px, 1.0))
	return {"text": two, "pixel_size": px}


func _build_view(site: Dictionary, i: int, forms: Array) -> void:
	var dir: Vector2 = site.dir
	var key := str(site.key)
	var form: Dictionary = {}
	var form_index := int(site.get("form", 0))
	for one: Dictionary in forms:
		if int(one.get("index", -1)) == form_index:
			form = one
			break
	if form.is_empty() and form_index >= 0 and form_index < forms.size():
		form = forms[form_index]
	var hang_local := Vector3(float(site.reach), 0.0, 0.0)
	if form.get("hang_local") is Vector3:
		hang_local = form.hang_local
	var span := float(site.get("span", 0.0))
	if span <= 0.2:
		span = maxf(float(form.get("span", 0.0)), maxf(hang_local.x, 3.0))
	var branch := _model_node("bough")
	if branch == null:
		branch = Node3D.new()
	branch.name = "Bough"
	branch.transform = Transform3D.IDENTITY
	var yaw_root := -atan2(dir.y, dir.x)
	var root_pos: Vector3 = site.bark
	var spot := Node3D.new()
	spot.name = "Spot%d" % (i + 1)
	spot.position = root_pos
	spot.rotation.y = yaw_root
	add_child(spot)
	spot.add_child(branch)

	# 한 자리에 한 수형만: 고른 수형의 l0/l1만 보이고 나머지와 다른 수형은 숨긴다.
	var lod0: MeshInstance3D = null
	var lod1: MeshInstance3D = null
	var meshes: Array = []
	var tag_name0 := "%d_l0" % form_index
	var tag_name1 := "%d_l1" % form_index
	for node: Node in branch.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name).to_lower()
		if nm != tag_name0 and nm != tag_name1:
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		mi.mesh = _without_beard(mi.mesh)
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _bend_material(mi.get_active_material(s),
				float(site.get("tone", 1.0)), float(site.get("stain", 0.0))))
		if nm == tag_name0:
			lod0 = mi
		else:
			lod1 = mi
		meshes.append(mi)
	if lod1 != null:
		lod1.visible = false
	if lod0 != null:
		lod0.visible = true

	var hang := Node3D.new()
	hang.name = "Hang"
	hang.position = hang_local
	spot.add_child(hang)

	var anchor: Vector3 = spot.transform * hang_local
	var water := Vector3(anchor.x, 0.0, anchor.z)

	# 이름표는 가지 안쪽의 실제 껍질 아래면에 끈 고리를 매단다. 글자는 빈 면
	# (label_center) 앞에 얹는다.
	var x_tag := maxf(0.25, span - TAG_TIP_INSET)
	var branch_under := hang_local.y * (x_tag / maxf(hang_local.x, 0.01))
	if lod0 != null and lod0.mesh != null:
		var sampled_under := _branch_under_y(lod0.mesh, x_tag)
		if sampled_under > -5.0:
			branch_under = sampled_under
	var tag_local := Vector3(x_tag, branch_under + TAG_UNDERSIDE - TAG_LOOP_TOP, 0.0)
	var tag_weight := clampf(x_tag / maxf(span, 0.1), 0.0, 1.0)
	if lod0 != null and lod0.mesh != null:
		var sampled := _bough_weight(lod0.mesh, x_tag, span)
		if sampled > 0.0:
			tag_weight = sampled
	var tag_world := spot.transform * tag_local
	var to_stand: Vector3 = (site.stand as Vector3) - tag_world
	var world_yaw := atan2(to_stand.x, to_stand.z)
	var local_yaw := world_yaw - yaw_root

	var twine := _model_node("twine")
	if twine == null:
		twine = Node3D.new()
	twine.position = Vector3.ZERO
	hang.add_child(twine)
	var reel := _model_node("reel")
	if reel == null:
		reel = Node3D.new()
	reel.position = Vector3.ZERO
	hang.add_child(reel)

	var tag_mesh := _model_node("tag")
	if tag_mesh == null:
		tag_mesh = Node3D.new()
	tag_mesh.position = tag_local
	tag_mesh.rotation.y = local_yaw
	spot.add_child(tag_mesh)

	var label := Label3D.new()
	label.name = "NameTagText"
	label.font = _tag_font()
	label.font_size = TAG_FONT_SIZE
	label.pixel_size = 0.000075
	label.modulate = Color("1a130d")
	label.outline_size = 2
	label.outline_modulate = Color("1a130d")
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	label.shaded = false
	label.double_sided = true
	label.width = 0.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = ""
	label.visible = false
	var label_center := _part(tag_mesh, ["label_center"])
	if label_center != null:
		label.position = Vector3(0.0, 0.0, 0.0008)
		label_center.add_child(label)
	else:
		label.position = Vector3(0.0, 0.0, 0.0048)
		tag_mesh.add_child(label)

	var player := AudioStreamPlayer3D.new()
	player.name = "Spring"
	player.unit_size = SOUND_UNIT
	player.max_distance = SOUND_FAR
	player.volume_db = -2.0
	player.position = anchor
	add_child(player)

	var line_mesh := MeshInstance3D.new()
	line_mesh.name = "Line%d" % (i + 1)
	line_mesh.mesh = _line_mesh_res()
	line_mesh.material_override = _line_material()
	line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line_mesh.visible = false
	add_child(line_mesh)

	var body := _part(reel, ["body"])
	var spool := _part(reel, ["spool"])
	var trigger := _part(reel, ["trigger"])
	var loop := _part(reel, ["loop"])
	var hook := _part(reel, ["hook"])
	var hook_tip := _part(hook, ["hook_tip"])
	var hook_eye := _part(hook, ["hook_eye"])
	var leader_in := _part(hook, ["leader_in"])
	var line_exit := _part(body, ["line_exit"])
	if line_exit == null:
		line_exit = _part(reel, ["line_exit"])
	var view := {
		"node": spot, "bough": branch, "lod0": lod0, "lod1": lod1, "lod_near": true,
		"meshes": meshes, "hang": hang, "hang_local": hang_local,
		"twine": twine, "reel": reel, "tag": tag_mesh, "tag_local": tag_local,
		"tag_weight": tag_weight, "label": label, "player": player,
		"body": body, "spool": spool, "trigger": trigger, "loop": loop, "hook": hook,
		"hook_tip": hook_tip, "hook_eye": hook_eye, "leader_in": leader_in,
		"line_exit": line_exit, "line": line_mesh, "fish": null,
		"bend": 0.0, "max_bend": _max_bend(hang_local, anchor.y),
		"anchor": anchor, "root_yaw": yaw_root,
		"spool_rest": spool.transform if spool != null else Transform3D.IDENTITY,
		"trigger_rest": trigger.transform if trigger != null else Transform3D.IDENTITY,
	}
	_views.append(view)
	# 실제로 심은 가지의 hang 자리로 자리 기록을 맞춘다.
	site["anchor"] = anchor
	site["water"] = water
	site["pivot"] = spot.position
	site["bark"] = spot.position
	site["tag"] = tag_world
	site["hang_local"] = hang_local
	site["root_yaw"] = yaw_root
	var hung_now: bool = log != null and log.has(key)
	twine.visible = not hung_now
	reel.visible = hung_now
	if hung_now:
		var one: Dictionary = log.entry(key)
		# 이미 물려 있던 릴은 소리 없이 휘어진 채로 보인다(맵을 떠났다 돌아온 경우).
		if Yoyo.pulling(one, log.clock):
			_struck[key] = true
			_struck_time[key] = 4.0
	_refresh_tag(i)


func _refresh_tag(i: int) -> void:
	if i < 0 or i >= _views.size() or log == null:
		return
	var view: Dictionary = _views[i]
	var label: Label3D = view.label
	if label == null:
		return
	var catalog: Array = game.f.catalog if game != null and game.f != null else []
	var top: Dictionary = log.best(str(sites[i].key), catalog)
	var layout := _tag_layout(top, str(log.tag_number))
	label.text = str(layout.text)
	label.pixel_size = float(layout.pixel_size)
	if label.text.is_empty():
		label.visible = false


## 이 자리 근처인가(서 있는 사람이 손을 뻗어 릴에 닿는 1.4 m 안).
func offers(at: Vector3) -> bool:
	return _near(at) >= 0


func _near(at: Vector3) -> int:
	var best := -1
	var best_d := HAND_REACH + 0.001
	for i in sites.size():
		var site: Dictionary = sites[i]
		var anchor: Vector3 = site.anchor
		var d := Vector2(at.x - anchor.x, at.z - anchor.z).length()
		if d > best_d:
			continue
		var above := anchor.y - at.y
		if above < HANG_ABOVE_GROUND.x or above > HANG_ABOVE_GROUND.y:
			continue
		best_d = d
		best = i
	return best


## E를 받았을 때. 이 자리에서 무언가 했으면 true.
func interact(at: Vector3) -> bool:
	if game == null or log == null or not is_inside_tree():
		return false
	if game.screen != "play" or game.f.phase != "idle":
		return false
	var i := _near(at)
	if i < 0:
		return false
	if log.locked:
		game.notify("요요 장부를 읽지 못해 원래대로 두었어요")
		return true
	if log.has(str(sites[i].key)):
		_check_site(i)
	else:
		_hang_site(i)
	return true


func _hang_site(i: int) -> void:
	var site: Dictionary = sites[i]
	var f = game.f
	var purse = f.purse
	if not Yoyo.may_hang(log.hung):
		game.notify("요요 릴은 여섯 개까지만 걸 수 있어요")
		return
	if purse != null and purse.left(Baits.LIVE) <= 0:
		game.notify("산 미끼가 없어요. 작은 물고기를 가방에 보관하면 미끼통에 담겨요")
		return
	if purse == null and not f.has_bait(Baits.LIVE):
		game.notify("산 미끼가 없어요. 작은 물고기를 가방에 보관하면 미끼통에 담겨요")
		return
	var made: Dictionary = log.hang(str(site.key), str(site.spot), game.clock.minute, f.catalog, f.species_weights)
	if made.is_empty():
		game.notify("요요 장부가 바뀌어 다시 읽었어요. 한 번 더 걸어 주세요" if log.reread else "요요 릴을 걸지 못했어요. 저장 공간을 확인해 주세요")
		return
	if purse != null:
		purse.use(Baits.LIVE)
		purse.flush(true)
	_show_hung(i, true)
	_struck.erase(str(site.key))
	_struck_time.erase(str(site.key))
	_rest_view(_views[i])
	_settle_gear(_views[i])
	_play(i, YoyoSounds.SET, -9.0)


func _check_site(i: int) -> void:
	var site: Dictionary = sites[i]
	var result: Dictionary = log.check(str(site.key))
	if result.is_empty():
		game.notify("요요 장부가 바뀌어 다시 읽었어요. 한 번 더 확인해 주세요" if log.reread else "요요 릴을 확인하지 못했어요. 저장 공간을 확인해 주세요")
		return
	var entry: Dictionary = result.entry
	var outcome := str(result.outcome)
	_show_hung(i, false)
	_struck.erase(str(site.key))
	_struck_time.erase(str(site.key))
	_rest_view(_views[i])
	_settle_gear(_views[i])
	match outcome:
		"wait":
			if game.f.purse != null:
				game.f.purse.give_back(Baits.LIVE)
				game.f.purse.flush(true)
			_play(i, YoyoSounds.EMPTY, -12.0)
			game.notify("요요 릴을 거뒀어요")
		"late":
			_play(i, YoyoSounds.EMPTY, -12.0)
			_splash(site, 0.06)
			game.notify("물고기가 빠졌어요. 빈 바늘만 남았어요")
		"eaten":
			_play(i, YoyoSounds.EMPTY, -12.0)
			game.notify("24시간이 지나 미끼가 없어졌어요. 다시 걸어야 해요")
		"snap":
			_play(i, YoyoSounds.SNAP, -3.0)
			_splash(site, 0.3)
			game.notify("큰 가아가 줄을 끊었어요")
		"on":
			_refresh_tag(i)
			_play(i, YoyoSounds.EMPTY, -13.0)
			_splash(site, 0.12)
			_land(i, entry)


## 물고기를 기존 조과 결과 화면으로 넘긴다. 싸움 없이 짧게 끌어 올린다.
func _land(i: int, entry: Dictionary) -> void:
	var catalog: Array = game.f.catalog
	var species := str(entry.get("species", ""))
	var row := int(entry.get("row", -1))
	if row < 0 or row >= catalog.size() or str((catalog[row] as Dictionary).get("species_id", "")) != species:
		row = -1
		for r in catalog.size():
			if catalog[r] is Dictionary and str((catalog[r] as Dictionary).get("species_id", "")) == species:
				row = r
				break
	if row < 0:
		return
	var period := str(entry.period)
	var spot := str(entry.get("spot", sites[i].spot))
	var made := {"species": species, "name": str((catalog[row] as Dictionary).get("name", species)),
		"cm": float(entry.get("cm", 0.0)), "rig": Yoyo.RIG, "bait": Yoyo.BAIT, "place": Yoyo.PLACE, "time": period}
	if not spot.is_empty():
		made["spot"] = spot
	game.f.yoyo_landed(row, float(entry.get("cm", 0.0)), int(entry.get("seed", 0)), made)


func _show_hung(i: int, hung_now: bool) -> void:
	var view: Dictionary = _views[i]
	(view.twine as Node3D).visible = not hung_now
	(view.reel as Node3D).visible = hung_now


func _play(i: int, kind: StringName, loud: float) -> void:
	if i < 0 or i >= _views.size():
		return
	var view: Dictionary = _views[i]
	var player: AudioStreamPlayer3D = view.player
	player.stream = YoyoSounds.clip(kind)
	player.volume_db = loud
	player.pitch_scale = 0.94 + 0.025 * float(i)
	last_sound = {"key": str(sites[i].key), "kind": kind}
	if game != null and game.audible:
		player.play()


func _splash(site: Dictionary, force: float) -> void:
	if world == null:
		return
	var at: Vector3 = site.water
	var pos := Vector3(at.x, world.swell_at(at.x, at.z), at.z)
	world.splash_burst(pos, force, 0.3)


## 매 물리 프레임: 물린 릴이면 용수철 소리·가지 휨·물결을 한 번 내고, 줄·바늘·
## 물고기를 맞추며, 이름표 글자의 보임과 가지 LOD를 거리로 정한다.
func tick(dt: float) -> void:
	if game == null or log == null or sites.is_empty():
		return
	var player_pos: Vector3 = game.p.global_position if is_instance_valid(game.p) else Vector3.ZERO
	for i in sites.size():
		var site: Dictionary = sites[i]
		var key := str(site.key)
		if i >= _views.size():
			continue
		var view: Dictionary = _views[i]
		if view.is_empty():
			continue
		var dist := player_pos.distance_to(site.anchor)
		_set_lod(view, dist <= LOD_DISTANCE)
		if log.has(key):
			var one: Dictionary = log.entry(key)
			var pulling := Yoyo.pulling(one, log.clock)
			if pulling:
				if not _struck.has(key):
					_strike(i, site, one)
				_struck_time[key] = float(_struck_time.get(key, 0.0)) + dt
				var t := float(_struck_time[key])
				_animate_struck(view, site, t)
				_update_gear(i, site, view, one, pulling, t)
			else:
				if _struck.has(key):
					_struck.erase(key)
					_struck_time.erase(key)
				_rest_view(view)
				_update_gear(i, site, view, one, pulling, 0.0)
		else:
			if _struck.has(key):
				_struck.erase(key)
				_struck_time.erase(key)
			_rest_view(view)
			_settle_gear(view)
		var label: Label3D = view.label
		if label != null:
			var far: float = player_pos.distance_to(site.tag) if is_instance_valid(game.p) else 99.0
			label.visible = not label.text.is_empty() and far <= TAG_SHOW


func _strike(i: int, site: Dictionary, entry: Dictionary) -> void:
	var key := str(site.key)
	_struck[key] = true
	_struck_time[key] = 0.0
	last_strike = {"key": key, "anchor": site.anchor, "water": site.water, "snap": bool(entry.get("snap", false))}
	_play(i, YoyoSounds.SPRING, -1.0)
	_splash(site, 0.24)


## 가지 셰이더와 같은 식: +X로 뻗은 점을 Z축 둘레로 angle만큼 아래로 굽힌다.
static func _bent_local(local: Vector3, angle: float) -> Vector3:
	var c := cos(angle)
	var s := sin(angle)
	return Vector3(local.x * c + local.y * s, -local.x * s + local.y * c, local.z)


## hang을 얼마나 내렸는가(위에서 본 상대 y 감소).
static func _hang_drop(hang_local: Vector3, a: float) -> float:
	var y2 := -hang_local.x * sin(a) + hang_local.y * cos(a)
	return hang_local.y - y2


## 물렸을 때도 hang이 물 위 0.5 m 아래로 내려가지 않는 최대 굽힘(rad).
static func _max_bend(hang_local: Vector3, hang_y: float) -> float:
	var room := hang_y - MIN_HANG_Y
	if room <= 0.0:
		return 0.0
	if _hang_drop(hang_local, BEND_RAD * HANG_BEND_G) <= room:
		return BEND_RAD
	var lo := 0.0
	var hi := BEND_RAD
	for n in 18:
		var mid := (lo + hi) * 0.5
		if _hang_drop(hang_local, mid * HANG_BEND_G) <= room:
			lo = mid
		else:
			hi = mid
	return lo


func _set_lod(view: Dictionary, near: bool) -> void:
	if bool(view.get("lod_near", true)) == near:
		return
	view["lod_near"] = near
	var l0 := view.get("lod0") as MeshInstance3D
	var l1 := view.get("lod1") as MeshInstance3D
	if l0 != null:
		l0.visible = near
	if l1 != null:
		l1.visible = not near


func _set_bend(view: Dictionary, angle: float) -> void:
	view["bend"] = angle
	for one: Variant in view.meshes:
		var mesh := one as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for s in mesh.mesh.get_surface_count():
			var mat := mesh.get_surface_override_material(s) as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("bend", angle)


func _rest_view(view: Dictionary) -> void:
	_set_bend(view, 0.0)
	var hang: Node3D = view.hang
	if hang != null:
		hang.position = view.hang_local
	var tag: Node3D = view.tag
	if tag != null:
		tag.position = view.tag_local
	var player: AudioStreamPlayer3D = view.player
	if player != null:
		player.position = (view.anchor as Vector3)
	var spool: Node3D = view.spool
	if spool != null:
		spool.transform = view.spool_rest
	var trigger: Node3D = view.trigger
	if trigger != null:
		trigger.transform = view.trigger_rest


func _animate_struck(view: Dictionary, site: Dictionary, t: float) -> void:
	var swell := clampf(t / 0.12, 0.0, 1.0)
	var wob := exp(-t * 1.7) * cos(t * 24.0)
	var angle := BEND_RAD * swell * (0.78 + 0.22 * wob)
	angle = minf(angle, float(view.get("max_bend", BEND_RAD)))
	_set_bend(view, angle)
	var hang: Node3D = view.hang
	var local: Vector3 = view.hang_local
	var hang_at := _bent_local(local, angle * HANG_BEND_G)
	if hang != null:
		hang.position = hang_at
	var tag: Node3D = view.tag
	if tag != null:
		tag.position = _bent_local(view.tag_local, angle * float(view.get("tag_weight", 0.0)))
	var player: AudioStreamPlayer3D = view.player
	if player != null:
		player.position = (view.node as Node3D).transform * hang_at
	var spool: Node3D = view.spool
	if spool != null:
		spool.transform = Transform3D((view.spool_rest as Transform3D).basis * Basis(Vector3(0.0, 0.0, 1.0), t * 7.0), (view.spool_rest as Transform3D).origin)
	var trigger: Node3D = view.trigger
	if trigger != null:
		var pull := swell * (0.75 + 0.25 * wob)
		trigger.transform = Transform3D((view.trigger_rest as Transform3D).basis * Basis(Vector3(1.0, 0.0, 0.0), -0.6 * pull), (view.trigger_rest as Transform3D).origin)


func _row_for(entry: Dictionary) -> int:
	var catalog: Array = game.f.catalog if game != null and game.f != null else []
	var species := str(entry.get("species", ""))
	var row := int(entry.get("row", -1))
	if row < 0 or row >= catalog.size() or str((catalog[row] as Dictionary).get("species_id", "")) != species:
		row = -1
		for r in catalog.size():
			if catalog[r] is Dictionary and str((catalog[r] as Dictionary).get("species_id", "")) == species:
				row = r
				break
	return row


func _swell_at(x: float, z: float) -> float:
	if world != null and world.has_method("swell_at"):
		return float(world.swell_at(x, z))
	return 0.0


func _clear_fish(view: Dictionary) -> void:
	var cur: Variant = view.get("fish")
	if cur != null and is_instance_valid(cur):
		(cur as Node3D).visible = false
		(cur as Node3D).queue_free()
	view["fish"] = null


func _settle_gear(view: Dictionary) -> void:
	var line := view.get("line") as MeshInstance3D
	if line != null:
		line.visible = false
	_clear_fish(view)


func _ensure_fish(i: int, site: Dictionary, view: Dictionary, entry: Dictionary) -> void:
	var cur: Variant = view.get("fish")
	if cur != null and is_instance_valid(cur):
		return
	var row := _row_for(entry)
	var cm := float(entry.get("cm", 0.0))
	if row < 0 or cm <= 0.0 or game == null or game.gear == null:
		return
	var fish = game.gear.fish(self, row, cm, int(entry.get("seed", 0)))
	if fish == null:
		return
	fish.name = "Fish%d" % (i + 1)
	fish.in_open_air()
	fish.motion(13.0, 0.16)
	fish.feel(&"fight")
	view["fish"] = fish


## 줄(body/line_exit → hook/leader_in)과 바늘, 물린 물고기를 지금 상태에 맞춘다.
func _update_gear(i: int, site: Dictionary, view: Dictionary, entry: Dictionary, pulling: bool, t: float) -> void:
	var line := view.get("line") as MeshInstance3D
	var hook := view.get("hook") as Node3D
	var hook_tip := view.get("hook_tip") as Node3D
	var leader := view.get("leader_in") as Node3D
	var line_exit := view.get("line_exit") as Node3D
	if hook == null or hook_tip == null or leader == null or line_exit == null:
		if line != null:
			line.visible = false
		return
	if pulling:
		_ensure_fish(i, site, view, entry)
		var water: Vector3 = site.water
		var swell := _swell_at(water.x, water.z)
		var tx := t + float(i) * 0.73
		var mouth := Vector3(water.x + 0.08 * sin(tx * 4.1),
			swell + 0.012 + 0.012 * sin(tx * 8.3),
			water.z + 0.07 * cos(tx * 3.3))
		var fish = view.get("fish")
		var lip_world := mouth
		if fish != null and is_instance_valid(fish):
			var fish3 := fish as Node3D
			var anchor: Vector3 = view.anchor
			var to_hang := Vector3(anchor.x - mouth.x, 0.0, anchor.z - mouth.z)
			if to_hang.length() < 0.01:
				to_hang = Vector3(1.0, 0.0, 0.0)
			to_hang = to_hang.normalized()
			var yaw := atan2(-to_hang.z, to_hang.x) + 0.25 * sin(tx * 5.7)
			var roll := 0.30 * sin(tx * 7.9)
			var pitch := 0.10 * sin(tx * 6.1)
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll) * Basis(Vector3.BACK, pitch)
			var size := float(entry.get("cm", 0.0)) * 0.01
			var sb := b * Basis.from_scale(Vector3.ONE * size)
			fish3._pin_lip()
			var at := mouth - sb * Vector3(0.47, 0.0, 0.0)
			if fish3.is_inside_tree():
				fish3.global_transform = Transform3D(sb, at)
				lip_world = fish3.global_transform * Vector3(0.47, 0.0, 0.0)
			else:
				fish3.transform = Transform3D(sb, at)
				lip_world = fish3.transform * Vector3(0.47, 0.0, 0.0)
			fish3.motion(11.0 + 3.0 * sin(tx * 2.1), 0.16)
			fish3.feel(&"fight")
		# 바늘 끝(미끼)이 물고기 입에 붙어 있다.
		if hook.is_inside_tree():
			hook.global_transform = Transform3D(Basis.IDENTITY, lip_world - hook_tip.position)
		else:
			hook.transform = Transform3D(Basis.IDENTITY, lip_world - hook_tip.position)
		var leader_world: Vector3 = hook.transform * leader.position
		if hook.is_inside_tree():
			leader_world = hook.global_transform * leader.position
		var exit_world: Vector3 = line_exit.transform.origin
		if line_exit.is_inside_tree():
			exit_world = line_exit.global_position
		_connect_line(line, exit_world, leader_world)
	else:
		_clear_fish(view)
		var water: Vector3 = site.water
		var swell := _swell_at(water.x, water.z)
		var tip_local: Vector3 = hook_tip.position
		var exit_world: Vector3 = line_exit.transform.origin
		if line_exit.is_inside_tree():
			exit_world = line_exit.global_position
		# 미끼(바늘 끝)를 수면 아래 10~30 cm에 두되 바닥 위 3 cm는 남긴다.
		# 줄은 출구에서 leader_in까지 이어진다.
		var depth_here := float(site.get("depth", BAIT_DEPTH))
		if world != null and world.has_method("height"):
			depth_here = -float(world.height(exit_world.x, exit_world.z))
		var bait_depth := clampf(depth_here - 0.03, 0.10, BAIT_DEPTH)
		var root_pos := Vector3(exit_world.x - tip_local.x, swell - bait_depth - tip_local.y,
			exit_world.z - tip_local.z)
		if hook.is_inside_tree():
			hook.global_transform = Transform3D(Basis.IDENTITY, root_pos)
		else:
			hook.transform = Transform3D(Basis.IDENTITY, root_pos)
		var leader_world: Vector3 = hook.transform * leader.position
		if hook.is_inside_tree():
			leader_world = hook.global_transform * leader.position
		_connect_line(line, exit_world, leader_world)
