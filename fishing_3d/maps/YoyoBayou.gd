extends Node3D
## 낙우송 호수의 요요 릴: 가지 자리 찾기, 걸기·확인, 물릴 때의 소리·가지 휨·물결,
## 나무 이름표. Lake가 이 노드를 호수에 붙이고 E와 매 프레임의 tick을 넘긴다.
##
## 자리는 손으로 찍지 않고 지형과 나무 규칙으로 찾는다(YoyoBayou.find_sites):
## 걸어 다닐 수 있는 흙·부두·데크에서 손이 닿는 낮은 가지. 부두와 같은 곳에서
## 출발해 걸어서 닿는 육지만 고른다(물이 갈라놓은 건너편 기슭은 뺀다).
## 모델(assets/photoreal/cypress/yoyo/{reel,tag,twine}.glb)이 아직 없으면
## models_ready()가 false이고 Lake는 이 노드를 아예 만들지 않는다.

const Yoyo := preload("res://scripts/fishing/Yoyo.gd")
const Spots := preload("res://scripts/fishing/Spots.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const YoyoSounds := preload("res://scripts/audio/YoyoSounds.gd")

const DIR := "res://assets/photoreal/cypress/yoyo/"
const MODEL_FILES := {"reel": DIR + "reel.glb", "tag": DIR + "tag.glb", "twine": DIR + "twine.glb"}
## 시험용으로만: {"reel": Node3D, "tag": Node3D, "twine": Node3D}를 넣으면
## 파일 대신 그 모형을 쓴다. 게임에서는 비워 둔다.
static var model_override := {}

## 가지 자리 규칙(m). 줄기에서 가지 끝까지의 거리는 가까운 것부터 차례로 보고,
## 물이 없으면 더 긴 낮은 가지를 본다(먼 가지는 조금 불리하게 셈).
const BRANCH_REACHES := [2.4, 3.0, 3.6, 4.2, 4.8]
const BRANCH_DEPTH := Vector2(0.12, 2.8)
const STRANDS := [1.2, 1.5, 1.8, 2.1, 2.4, 2.6]
const BRANCH_DIRS := 24
const STAND_DIRS := 16
const STAND_SHORE := 0.25
const STAND_HEIGHT := Vector2(0.03, 1.4)
const STAND_SLOPE := 0.6
const TREE_CLEAR := 0.55
const DECK_Z := Vector2(-0.8, 35.5)
const FLOOR_Z := Vector2(-2.6, 5.8)
## 가지가 물 위로 뻗은 높이(물 표면에서)와 나무 크기에 따른 비율.
const BRANCH_BASE := 2.25
const BRANCH_SCALE := 0.5
## 물가에 고른 자리를 호수 중심에서 본 각도로 9° 이상 띄워 최대 12곳 고른다.
## 그래도 10곳이 안 되면(나무가 드문 기슭) 남은 후보 중 가장 먼 것을 채운다.
const MIN_GAP_DEG := 9.0
const MIN_SPOTS := 10
const WANT_SPOTS := 12
## 걸음 판정 격자(m).
const GRID_STEP := 0.8
## E를 받는 거리(m): 고른 발자리와 가지 끝에서.
const NEAR_STAND := 1.8
const NEAR_ANCHOR := 3.6
## 이름표 글자가 보이는 거리(m)와 가지가 휘어 내려앉는 각도·팔 길이.
const TAG_SHOW := 6.5
const BEND_RAD := 0.16
const BEND_ARM := 0.9
const TAG_DROP := 0.28
const TAG_INWARD := 0.9
const LABEL_PIXEL := 0.0018
const LABEL_SIZE := 64
const SOUND_UNIT := 3.2
const SOUND_FAR := 58.0

static var _sites_cache := {}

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


## 모델 세 파일이 모두 있을 때만 참. 없으면 기능을 켜지 않는다.
static func models_ready() -> bool:
	if not model_override.is_empty():
		for kind in ["reel", "tag", "twine"]:
			if model_override.get(kind) == null:
				return false
		return true
	for kind in MODEL_FILES:
		if not ResourceLoader.exists(MODEL_FILES[kind], "PackedScene"):
			return false
	return true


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


## 이 호수의 요요 자리 전부. {index, key, trunk, anchor, stand, water, tag, pivot,
## dir, depth, spot, label ...} 목록.
static func find_sites(map: Node3D) -> Array:
	if map == null or not map.has_method("height") or map.get("_trunks") == null or map.get("CENTER") == null:
		return []
	var trunks: PackedVector3Array = map.get("_trunks")
	var sig := "%d:%d:%s" % [trunks.size(), _trunks_hash(trunks), str(map.walk_radius)]
	if _sites_cache.has(sig):
		return (_sites_cache[sig] as Array).duplicate(true)

	var cands: Array = []
	for i in trunks.size():
		var one := _best_branch(map, trunks[i], trunks)
		if not one.is_empty():
			one["trunk_index"] = i
			one["key"] = "%d:%d" % [roundi(trunks[i].x * 10.0), roundi(trunks[i].z * 10.0)]
			cands.append(one)
	var reachable := _walk_reachable(map)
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
		var s := t.y / 0.85
		var branch_y := BRANCH_BASE + BRANCH_SCALE * s
		var anchor := Vector3((c.p as Vector2).x, branch_y, (c.p as Vector2).y)
		var dir: Vector2 = c.dir
		var pivot := anchor - Vector3(dir.x, 0.0, dir.y) * BEND_ARM
		var tag_at := anchor - Vector3(dir.x, 0.0, dir.y) * TAG_INWARD - Vector3(0.0, TAG_DROP, 0.0)
		var site := {
			"index": n,
			"key": str(c.key),
			"trunk": t,
			"trunk_index": int(c.trunk_index),
			"anchor": anchor,
			"stand": Vector3((c.q as Vector2).x, float(c.qy), (c.q as Vector2).y),
			"water": Vector3((c.p as Vector2).x, 0.0, (c.p as Vector2).y),
			"tag": tag_at,
			"pivot": pivot,
			"dir": dir,
			"depth": float(c.depth),
			"spot": str(c.label),
			"ang": atan2(t.z - center.z, t.x - center.x),
			"branch_y": branch_y,
		}
		out.append(site)
	_sites_cache[sig] = out.duplicate(true)
	return out


static func _trunks_hash(trunks: PackedVector3Array) -> int:
	var h := 0
	for t: Vector3 in trunks:
		h = (h * 31 + hash([snappedf(t.x, 0.01), snappedf(t.y, 0.01), snappedf(t.z, 0.01)])) & 0x7fffffff
	return h


## 나무 하나에서 가장 좋은 가지 하나. 없으면 {}.
static func _best_branch(map: Node3D, t: Vector3, trunks: PackedVector3Array) -> Dictionary:
	var best: Dictionary = {}
	var nearest: float = float(BRANCH_REACHES[0])
	for reach_add: float in BRANCH_REACHES:
		var reach := t.y + reach_add
		for k in BRANCH_DIRS:
			var a := TAU * float(k) / float(BRANCH_DIRS)
			var dir := Vector2(cos(a), sin(a))
			var p: Vector2 = Vector2(t.x, t.z) + dir * reach
			var hp: float = map.height(p.x, p.y)
			if hp > -BRANCH_DEPTH.x or hp < -BRANCH_DEPTH.y:
				continue
			if map.cast_blocked(Vector3(p.x, 0.0, p.y)):
				continue
			var found := false
			for r: float in STRANDS:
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
					var depth := -hp
					var score := minf(depth, 1.0) - 0.06 * r - 0.001 * float(k) - 0.02 * (reach_add - nearest)
					if best.is_empty() or score > float(best.score):
						var label: String = Spots.classify(map, Vector3(p.x, 0.0, p.y))
						best = {
							"score": score, "trunk": t, "p": p, "q": q, "qy": 0.9 if on_deck else hq,
							"r": r, "k": k, "depth": depth, "dir": dir,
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
		var at: Vector3 = shape.global_position if shape.is_inside_tree() else shape.position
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


## 호수에 붙일 때 한 번.
func setup(owner_game, owner_world, owner_log) -> void:
	game = owner_game
	world = owner_world
	log = owner_log
	name = "YoyoBayou"
	sites = find_sites(world)
	_views = []
	for i in sites.size():
		_build_view(sites[i], i)


func _build_view(site: Dictionary, i: int) -> void:
	var dir: Vector2 = site.dir
	var pivot: Vector3 = site.pivot
	var anchor: Vector3 = site.anchor
	var node := Node3D.new()
	node.name = "Spot%d" % (i + 1)
	node.position = pivot
	add_child(node)
	var bough := Node3D.new()
	bough.name = "Bough"
	node.add_child(bough)

	var twine := _model_node("twine")
	if twine == null:
		twine = Node3D.new()
	twine.position = anchor - pivot
	bough.add_child(twine)

	var reel := _model_node("reel")
	if reel == null:
		reel = Node3D.new()
	reel.position = anchor - pivot
	bough.add_child(reel)

	var tag_mesh := _model_node("tag")
	if tag_mesh == null:
		tag_mesh = Node3D.new()
	var tag_at: Vector3 = site.tag
	var to_stand: Vector3 = (site.stand as Vector3) - tag_at
	var yaw := atan2(to_stand.x, to_stand.z)
	tag_mesh.position = tag_at - pivot
	tag_mesh.rotation.y = yaw
	bough.add_child(tag_mesh)

	var label := Label3D.new()
	label.name = "NameTagText"
	label.font = preload("res://Gowun.ttf")
	label.font_size = LABEL_SIZE
	label.pixel_size = LABEL_PIXEL
	label.modulate = Color("2a2118")
	label.outline_size = 0
	label.shaded = false
	label.double_sided = true
	label.text = ""
	label.visible = false
	label.position = tag_at - pivot + Vector3(sin(yaw), 0.0, cos(yaw)) * 0.03
	label.rotation.y = yaw
	bough.add_child(label)

	var player := AudioStreamPlayer3D.new()
	player.name = "Spring"
	player.unit_size = SOUND_UNIT
	player.max_distance = SOUND_FAR
	player.volume_db = -2.0
	player.position = anchor
	add_child(player)

	var body := _part(reel, ["body"])
	var spool := _part(reel, ["spool"])
	var trigger := _part(reel, ["trigger"])
	var loop := _part(reel, ["loop"])
	var hook := _part(reel, ["hook"])
	var view := {
		"node": node, "bough": bough, "twine": twine, "reel": reel, "tag": tag_mesh, "label": label,
		"player": player, "body": body, "spool": spool, "trigger": trigger, "loop": loop, "hook": hook,
		"spool_rest": spool.transform if spool != null else Transform3D.IDENTITY,
		"trigger_rest": trigger.transform if trigger != null else Transform3D.IDENTITY,
	}
	_views.append(view)
	var hung_now: bool = log != null and log.has(str(site.key))
	twine.visible = not hung_now
	reel.visible = hung_now
	if hung_now:
		var one: Dictionary = log.entry(str(site.key))
		var now: float = float(game.game_minutes()) if game != null and game.has_method("game_minutes") else 0.0
		var state := Yoyo.outcome(one, now)
		# 이미 물려 있던 릴은 소리 없이 휘어진 채로 보인다(맵을 떠났다 돌아온 경우).
		if state in ["on", "snap"]:
			_struck[str(site.key)] = true
			_struck_time[str(site.key)] = 4.0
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
	label.text = Yoyo.tag_text(top)
	if label.text.is_empty():
		label.visible = false


## 이 자리 근처인가(발자리와 가지 끝 모두 가까워야).
func offers(at: Vector3) -> bool:
	return _near(at) >= 0


func _near(at: Vector3) -> int:
	var best := -1
	var best_d := NEAR_STAND + 0.001
	for i in sites.size():
		var site: Dictionary = sites[i]
		var stand: Vector3 = site.stand
		if absf(at.y - stand.y) > 1.6:
			continue
		var d := Vector2(at.x - stand.x, at.z - stand.z).length()
		var anchor: Vector3 = site.anchor
		if Vector2(at.x - anchor.x, at.z - anchor.z).length() > NEAR_ANCHOR:
			continue
		if d < best_d:
			best_d = d
			best = i
	return best


## E를 받았을 때. 이 자리에서 무언가 했으면 true.
func interact(at: Vector3, now: float) -> bool:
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
		_check_site(i, now)
	else:
		_hang_site(i, now)
	return true


func _hang_site(i: int, now: float) -> void:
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
	var made: Dictionary = log.hang(str(site.key), str(site.spot), now, f.catalog, f.species_weights)
	if made.is_empty():
		game.notify("요요 릴을 걸지 못했어요. 저장 공간을 확인해 주세요")
		return
	if purse != null:
		purse.use(Baits.LIVE)
		purse.flush(true)
	_show_hung(i, true)
	_struck.erase(str(site.key))
	_struck_time.erase(str(site.key))
	_rest_view(_views[i])
	_play(i, YoyoSounds.SET, -9.0)


func _check_site(i: int, now: float) -> void:
	var site: Dictionary = sites[i]
	var result: Dictionary = log.check(str(site.key), now)
	if result.is_empty():
		game.notify("요요 릴을 확인하지 못했어요. 저장 공간을 확인해 주세요")
		return
	var entry: Dictionary = result.entry
	var outcome := str(result.outcome)
	_show_hung(i, false)
	_struck.erase(str(site.key))
	_struck_time.erase(str(site.key))
	_rest_view(_views[i])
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
	var period := GameClock.period_at(float(entry.get("bite_at", 0.0)))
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


## 매 물리 프레임: 물린 릴이면 용수철 소리·가지 휨·물결을 한 번 내고, 이름표
## 글자의 보임을 거리로 정한다.
func tick(dt: float, now: float) -> void:
	if game == null or log == null or sites.is_empty():
		return
	for i in sites.size():
		var site: Dictionary = sites[i]
		var key := str(site.key)
		var view: Dictionary = _views[i]
		if log.has(key):
			var one: Dictionary = log.entry(key)
			var state := Yoyo.outcome(one, now)
			if state in ["on", "snap"]:
				if not _struck.has(key):
					_strike(i, site, one)
				_struck_time[key] = float(_struck_time.get(key, 0.0)) + dt
				_animate_struck(view, site, float(_struck_time[key]))
			else:
				if _struck.has(key):
					_struck.erase(key)
					_struck_time.erase(key)
				_rest_view(view)
		else:
			if _struck.has(key):
				_struck.erase(key)
				_struck_time.erase(key)
			_rest_view(view)
		var label: Label3D = view.label
		if label != null:
			var far: float = game.p.global_position.distance_to(site.tag) if is_instance_valid(game.p) else 99.0
			label.visible = not label.text.is_empty() and far <= TAG_SHOW


func _strike(i: int, site: Dictionary, entry: Dictionary) -> void:
	var key := str(site.key)
	_struck[key] = true
	_struck_time[key] = 0.0
	last_strike = {"key": key, "anchor": site.anchor, "water": site.water, "snap": bool(entry.get("snap", false))}
	_play(i, YoyoSounds.SPRING, -1.0)
	_splash(site, 0.24)


func _rest_view(view: Dictionary) -> void:
	(view.bough as Node3D).transform = Transform3D.IDENTITY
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
	var dir: Vector2 = site.dir
	var axis := Vector3(dir.y, 0.0, -dir.x)
	(view.bough as Node3D).transform = Transform3D(Basis(axis, angle), Vector3.ZERO)
	var spool: Node3D = view.spool
	if spool != null:
		spool.transform = Transform3D((view.spool_rest as Transform3D).basis * Basis(Vector3(0.0, 0.0, 1.0), t * 7.0), (view.spool_rest as Transform3D).origin)
	var trigger: Node3D = view.trigger
	if trigger != null:
		var pull := swell * (0.75 + 0.25 * wob)
		trigger.transform = Transform3D((view.trigger_rest as Transform3D).basis * Basis(Vector3(1.0, 0.0, 0.0), -0.6 * pull), (view.trigger_rest as Transform3D).origin)
