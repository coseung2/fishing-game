extends Node3D
## 물안개 계곡의 견지대와 채비를 쥔 손에 들고, 여울에 줄을 흘리는 화면.
## 규칙과 상태는 scripts/fishing/Gyeonji.gd가 정하고, 이 노드는 그 규칙을
## 모델·줄·물결로 보여 준다. 모델이 없으면 Lake가 이 노드를 만들지 않는다.
##
## 쥐는 자리는 기존 낚싯대를 쥔 오른손(AnglerHands.GRIP_AT)이다. 견지대의
## grip을 그 자리에 두고, 기존 손만 남긴다. 대의 휨은 rod.set_bend, 설장은
## rod.set_spool_angle(반 바퀴씩)로만 움직인다. 줄은 line_exit -> tip ->
## 물속 leader_in을 세계 좌표로 잇고, 정지 샘플 line_span은 숨긴다.
## LOD는 기존 5 m 전환을 대·채비 모두 같은 기준점 거리와 한꺼번에 바꾼다.

const Gyeonji := preload("res://scripts/fishing/Gyeonji.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const AnglerHands := preload("res://assets/AnglerHands.gd")
const Tackle := preload("res://Tackle.gd")
const Individual := preload("res://scripts/data/Individual.gd")

## 대와 채비의 LOD를 바꾸는 거리(m). 씬의 기본 5 m와 같고, 두 쪽이 함께 바뀐다.
const LOD_M := 5.0
## 줄 굵기는 기존 낚싯줄(Tackle.connect_hanging_line / _update_leader)과
## 같은 거리 규칙이다: 물 위 원줄 max(.0015, 거리*.00040), 물속 실 max(.00135, 거리*.00028).
const LINE_SIDES := 5
const LINE_MIN_ABOVE := 0.0015
const LINE_K_ABOVE := 0.00040
const LINE_MIN_UNDER := 0.00135
const LINE_K_UNDER := 0.00028
## 견지대 손잡이 지름 15 mm.
const HANDLE_RADIUS := 0.0075
## 고기가 보이고 수면에서 퍼덕이기 시작하는 거리(m).
const FISH_SHOW_M := 3.0
const FISH_TOP_M := 1.2
## 마지막 끌어오기: 2.5 m 안에서 시선 앞 1.55 m(화면 46%, 69%)로 휘어 들어오고,
## 시선을 돌리면 초당 0.5 m 안쪽으로만 따라온다.
const FACE_PULL_M := 2.5
const FACE_DIST_M := 1.62
const FACE_SCREEN := Vector2(0.38, 0.75)
const FACE_FOLLOW := 0.5
## 대 끝이 휘는 방향(견지대 로컬 XZ): 아래·왼쪽으로 꺾여 화면에서 잘 보인다.
const BEND_DIR := Vector2(-0.55, -0.85)
## 채고 내리는 회전 폭(rad).
const RAISE_SWING := 0.78
## 다리·줄이 물살에 끌고 가는 V 물결의 간격(s).
const WAKE_EVERY := 0.15
const FLOW_STEP := 0.25
const MAX_TRACE := 10.5

var lake
var world
var player
var gear
var rod: Node3D
var tackle: Node3D
var sites: Array = []
var site: Dictionary = {}
var session = null
var _line_node: MeshInstance3D
var _line_mesh := ImmediateMesh.new()
var _line_mat: Material
var _under_node: MeshInstance3D
var _under_mesh := ImmediateMesh.new()
var _under_mat: StandardMaterial3D
var _entry_pos := Vector3.ZERO
var _fish_model: Node3D
var _fish_splash_acc := 0.0
var _fish_splash_next := 0.0
var _face_on := false
var _face_pos := Vector3.ZERO
var _wake_acc := 0.0
var _rod_l0: Array = []
var _rod_l1: Array = []
var _tackle_l0: Array = []
var _tackle_l1: Array = []
var _trace: PackedVector2Array = PackedVector2Array()
var _trace_d: PackedFloat32Array = PackedFloat32Array()
var _trace_depth: PackedFloat32Array = PackedFloat32Array()
var _on := false
var _now := 0.0
var _held := false
var _press_at := 0.0
var _wind := false
var _lift := false
var _raise := 0.0
var _bend := 0.0
var _spool_angle := 0.0
var _resolved := false
var _stance := Vector3.ZERO
var _flow_dir := Vector2(0.0, 1.0)
var _leader_pos := Vector3.ZERO
var _hook_pos := Vector3.ZERO
var _click_acc := 0.0
var _next_click := 0.0


func setup(owner_game, owner_world, angler, owner_gear) -> void:
	name = "GyeonjiView"
	lake = owner_game
	world = owner_world
	player = angler
	gear = owner_gear
	sites = Gyeonji.sites(world)
	rod = load(Gyeonji.ROD_SCENE).instantiate()
	_place_rod()
	if gear != null and gear.get("rod") != null:
		gear.rod.add_child(rod)
	rod.visible = false
	tackle = load(Gyeonji.TACKLE_SCENE).instantiate()
	add_child(tackle)
	tackle.visible = false
	var span := tackle.get_node_or_null("line_span")
	if span != null:
		span.visible = false
	# 기존 낚싯줄과 같은 재질(맵의 줄 색)을 그대로 쓴다.
	if world != null and world.has_method("material"):
		_line_mat = world.material("e5d2a6")
	if _line_mat == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color("e5d2a6")
		fallback.roughness = 0.83
		_line_mat = fallback
	_line_node = MeshInstance3D.new()
	_line_node.name = "GyeonjiLine"
	_line_node.mesh = _line_mesh
	_line_node.material_override = _line_mat
	_line_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_node.layers = 2
	add_child(_line_node)
	_line_node.visible = false
	# 물속 부분은 물에 비쳐 흐리게 보이도록 어둡고 가는 재질로 따로 그린다.
	_under_mat = StandardMaterial3D.new()
	_under_mat.albedo_color = Color(0.58, 0.56, 0.46)
	_under_mat.roughness = 0.9
	_under_mat.metallic = 0.0
	_under_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_under_node = MeshInstance3D.new()
	_under_node.name = "GyeonjiUnderLine"
	_under_node.mesh = _under_mesh
	_under_node.material_override = _under_mat
	_under_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_under_node.layers = 2
	add_child(_under_node)
	_under_node.visible = false
	_collect_lods()
	_set_builtin_lod_off()


func _place_rod() -> void:
	# 견지대 +Y(축)를 기존 낚싯대가 뻗은 -Z로, +Z(설장 넓은 면)를 +Y로 돌린다.
	rod.position = Vector3(0.0, 0.0, AnglerHands.GRIP_AT)
	rod.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


func _collect_lods() -> void:
	for n in ["BodyL0", "WindingL0"]:
		var one := rod.find_child(n, true, false) as MeshInstance3D
		if one != null: _rod_l0.append(one)
	for n in ["BodyL1", "WindingL1"]:
		var one := rod.find_child(n, true, false) as MeshInstance3D
		if one != null: _rod_l1.append(one)
	for n in ["SleeveL0", "HookMetalL0"]:
		var one := tackle.find_child(n, true, false) as MeshInstance3D
		if one != null: _tackle_l0.append(one)
	for n in ["SleeveL1", "HookMetalL1"]:
		var one := tackle.find_child(n, true, false) as MeshInstance3D
		if one != null: _tackle_l1.append(one)


## 씬 안의 5 m 자동 LOD를 끄고, 이 노드가 기준점 거리로 한꺼번에 고른다.
func _set_builtin_lod_off() -> void:
	for one: MeshInstance3D in _rod_l0 + _rod_l1 + _tackle_l0 + _tackle_l1:
		one.visibility_range_begin = 0.0
		one.visibility_range_end = 0.0


func dispose() -> void:
	if _on:
		_turn_off()
	if rod != null:
		if rod.get_parent() != null: rod.get_parent().remove_child(rod)
		rod.queue_free()
		rod = null
	if tackle != null:
		tackle.queue_free()
		tackle = null
	_free_fish()
	if _line_node != null:
		_line_node.queue_free()
		_line_node = null
	if _under_node != null:
		_under_node.queue_free()
		_under_node = null
	session = null


## 이제 견지대를 들고 여울에 서 있는가.
func wants_on() -> bool:
	if lake == null or lake.screen != "play" or lake.f == null:
		return false
	if lake.f.rig != Gyeonji.RIG or sites.is_empty():
		return false
	# 손에 낚싯대가 있을 때만 든다(1·2·3으로 내려놓은 뒤에는 켜지지 않는다).
	if lake.camp != null and lake.camp.hand < 0:
		return false
	if not Gyeonji.can_equip(str(lake.map_id), world, player.position):
		return false
	return true


func active() -> bool:
	return _on


## 다른 화면(낚은 물고기 확인, 결과, 일시정지)에서는 물고 있는 견지대를 내린다.
func set_on_screen(playing: bool) -> void:
	if not playing and _on:
		_turn_off()


## 발이 묶이는 동안: 입질과 힘겨루기에서만. 스침질·걸림에서는 자유롭게 걷는다.
func line_out() -> bool:
	return _on and session != null and session.phase in ["bite", "fight"]


## 버티는 동안 바늘에 물린 고기 모델이 보이는가(시험·확인용).
func held_fish_visible() -> bool:
	return _fish_model != null and is_instance_valid(_fish_model) and _fish_model.is_visible_in_tree()


func stance_point() -> Vector3:
	return _stance


## HUD 기존 키 안내 줄에 넣을 마우스 키 이름.
func hint_keys() -> Array:
	if not _on or session == null:
		return []
	match session.phase:
		"fight": return [[ ["icon:mouse_left"] ], [ ["icon:mouse_right"] ]]
		_: return [[ ["icon:mouse_left"] ]]


## 왼쪽 버튼: 누르면 대를 상류로 채고, 떼면 내리며 설장이 반 바퀴 돈다.
## 입질에는 챔질, 힘겨루기에는 설장 감기.
func press(down: bool) -> void:
	if not _on or session == null:
		return
	if down:
		if session.phase == "bite":
			var hooked: Dictionary = session.strike()
			if not hooked.is_empty():
				lake.play_tackle(TackleSounds.STRIKE)
				_held = false
				_wind = false
				_lift = false
				_resolved = false
			return
		if session.phase == "snag":
			session.free_snag()
			lake.play_tackle(TackleSounds.SWITCH)
			return
		if session.phase == "sweep":
			_held = true
			_press_at = _now
			return
		if session.phase == "fight":
			_wind = true
			return
	else:
		if _held and session.phase == "sweep":
			_held = false
			var dur := maxf(0.08, _now - _press_at)
			_on_beat(session.beat(dur))
		_wind = false


func set_lift(down: bool) -> void:
	if _on and session != null and session.phase == "fight":
		_lift = down


func _on_beat(ev: Dictionary) -> void:
	if ev.is_empty():
		return
	var kind := str(ev.get("kind", ""))
	if kind == "snag":
		lake.play_tackle(TackleSounds.SWITCH)
		return
	if float(ev.get("gain", 0.0)) > 0.0:
		# 설장 반 바퀴.
		_spool_angle += PI
	if kind == "bite":
		lake.play_tackle(TackleSounds.TAP)


## Q·숫자키·채비 전환·맵 이탈에서 견지를 온전히 거둔다. 어느 단계든 줄을
## 감고 활성 상태를 끝내며, 입질은 놓침·힘겨루기는 줄 끊김과 놓아주기(신선도는
## 놓침과 같게)로 친다. 쥐던 채비와 손은 이전 채비로 돌아간다.
func reel_up() -> void:
	_held = false
	_wind = false
	_lift = false
	_resolved = false
	var sess = session
	if sess != null:
		var phase_now := str(sess.phase)
		if phase_now in ["bite", "fight"]:
			sess.freshness = Gyeonji.fresh_wear(float(sess.freshness), Gyeonji.MISS_WEAR)
			if phase_now == "fight":
				sess.fight_state["result"] = "line_break"
			sess.phase = "done"
			sess.remember()
	session = null
	_face_on = false
	_free_fish()
	if lake != null and lake.f != null and lake.f.rig == Gyeonji.RIG:
		lake.f.restore_rig_before_gyeonji()
	_turn_off()


## 견지대를 쥔 채 기존 미끼 키로 구더기를 갈면 깻묵 한 줌을 던진다. 미끼를
## 갈려면 줄을 거둬야 하니 4 m부터 다시 흘린다. 입질과 힘겨루기에서는 못 한다.
func rebait() -> void:
	if not _on or session == null or not (session.phase in ["sweep", "snag"]):
		return
	session.new_drift()
	session.rebait(true)
	_held = false
	# 발 앞 하류 쪽 물에 흩어져 떨어진다.
	var at: Vector3 = player.position
	var way: Vector2 = (world.current_at(at.x, at.z) as Vector2).normalized()
	for spot: Vector2 in [Vector2(1.5, 0.0), Vector2(1.8, 0.22), Vector2(1.65, -0.25)]:
		var p := Vector2(at.x, at.z) + way * spot.x + way.orthogonal() * spot.y
		world.splash_burst(Vector3(p.x, world.swell_at(p.x, p.y), p.y), 0.08, 0.12)
	lake.splash.position = Vector3(at.x + way.x * 1.6, 0.0, at.z + way.y * 1.6)
	lake.splash.volume_db = -15.0
	lake.splash.pitch_scale = 1.3
	lake.splash.play()


func step_tick(dt: float) -> void:
	_now += maxf(0.0, dt)
	if lake == null or lake.f == null:
		return
	# 자리에서 4 m 넘게 나가거나 손에서 대가 사라지면 이전 채비로 돌아간다.
	if session != null and (lake.camp == null or lake.camp.hand >= 0):
		var outside := false
		if not site.is_empty():
			var st: Vector3 = site.stand
			outside = Vector2(player.position.x - st.x, player.position.z - st.z).length() > Gyeonji.STAND_REACH + Gyeonji.EPS
		if outside:
			reel_up()
			return
	elif session != null and lake.camp != null and lake.camp.hand < 0:
		reel_up()
		return
	var want := wants_on()
	if want and not _on:
		_turn_on()
	elif not want and _on:
		_turn_off()
	if not _on or session == null:
		return
	# 스침질·걸림 중 0.35 m 넘게 옮기면 흘리던 줄을 감고 새로 4 m부터 흘린다.
	if session.phase in ["sweep", "snag"]:
		var moved := Vector2(player.position.x - _stance.x, player.position.z - _stance.z).length()
		if moved > 0.35 + Gyeonji.EPS:
			session.new_drift()
			_stance = player.position
			_held = false
	session.period = str(lake.clock.period())
	session.weather = str(lake.weather.current)
	if session.phase == "done":
		if lake.screen == "play":
			session.new_drift()
			_resolved = false
	elif session.phase == "fight":
		var res: String = str(session.fight_step(dt, _lift, _wind))
		if _wind:
			_spool_angle += dt * 5.5
			_click_acc += dt
			if _click_acc >= _next_click:
				_click_acc = 0.0
				_next_click = 0.11 if float(session.fight_state.get("tension", 0.0)) < 80.0 else 0.22
				lake.play_tackle(TackleSounds.REEL if float(session.fight_state.get("tension", 0.0)) < 80.0 else TackleSounds.DRAG)
		if res != "" and not _resolved:
			_finish_fight(res)
	else:
		var before: String = str(session.phase)
		session.tick(dt)
		if before == "bite" and session.phase != "bite":
			# 입질을 놓쳤다: 대가 풀리고 자리가 조금 놀란다.
			lake.play_tackle(TackleSounds.SWITCH)
	_update_pose(dt)
	_update_rig(dt)
	if session.phase == "fight" and not _resolved and rod != null:
		var tip_now := (rod.get_node("tip") as Node3D).global_position
		if _hook_pos.distance_to(tip_now) < 0.92:
			# 대 끝 0.83 m 안으로 오기 전에 거둔다(줄·바늘을 당겨 접지 않는다).
			session.land_early()
			_finish_fight("caught")
	_update_fight_fish(dt)
	_draw_line()
	_apply_lod()
	_update_water_wakes(dt)
	if gear != null and gear.hands != null:
		gear.hands.pose(0.0, 0.0, 0.0, 0.0)


func _finish_fight(res: String) -> void:
	_resolved = true
	_free_fish()
	match res:
		"caught":
			var hooked: Dictionary = session.fish
			_hook_pos = (tackle.get_node("hook") as Node3D).global_position
			lake.f.bob = _hook_pos
			lake.f.catch_from_gyeonji(int(hooked.get("row", 0)), float(hooked.get("cm", 0.0)), int(hooked.get("seed", 0)), Gyeonji.PLACE)
		"line_break":
			lake.play_tackle(TackleSounds.SNAP)
			session.new_drift()
			_resolved = false
		"slack_lost":
			lake.play_tackle(TackleSounds.SWITCH)
			session.new_drift()
			_resolved = false
		_:
			session.new_drift()
			_resolved = false


func _nearest_site() -> Dictionary:
	var best := {}
	var at := Vector2(player.position.x, player.position.z)
	var dist := INF
	for s: Dictionary in sites:
		var d := Vector2(float(s.x), float(s.z)).distance_to(at)
		if d < dist:
			dist = d
			best = s
	return best


func _turn_on() -> void:
	_on = true
	var picked := _nearest_site()
	if picked.is_empty():
		_on = false
		return
	if site.is_empty() or str(site.get("key", "")) != str(picked.get("key", "")) or session == null:
		site = picked
		_begin_site()
	_stance = player.position
	_held = false
	_wind = false
	_lift = false
	_resolved = false
	_hold_regular(true)
	rod.visible = true
	tackle.visible = true
	_line_node.visible = true
	_under_node.visible = true
	_wake_acc = 0.0
	_fish_splash_acc = 0.0
	_trace_flow()


func _turn_off() -> void:
	_on = false
	_held = false
	_wind = false
	_lift = false
	_free_fish()
	if rod != null: rod.visible = false
	if tackle != null: tackle.visible = false
	if _line_node != null: _line_node.visible = false
	if _under_node != null: _under_node.visible = false
	_hold_regular(false)


func _begin_site() -> void:
	session = Gyeonji.new()
	session.setup(site, lake.f.catalog, str(lake.clock.period()), str(lake.weather.current), 1.0)
	_spool_angle = 0.0
	_raise = 0.0
	_bend = 0.0


## Whether `node` is `of` itself or hangs under it.
static func _hangs_under(node: Node, of: Node) -> bool:
	while node != null:
		if node == of:
			return true
		node = node.get_parent()
	return false


## 보이는 기존 낚싯대(코르크 손잡이·릴 시트·끝마개·릴·가이드·줄)를 하나도 남기지
## 않고, 견지대를 쥔 오른손만 남긴다. 손가락은 15 mm 손잡이에 맞게 더 닫는다.
func hide_spin_gear(hide: bool) -> void:
	if gear == null:
		return
	var right_hand: Node = gear.hands.right if gear.get("hands") != null and gear.hands.get("right") != null else null
	var geometries: Array = gear.rod.find_children("*", "GeometryInstance3D", true, false)
	if hide:
		gear.rod.position = Tackle.ROD_HOME
		gear.rod.rotation = Tackle.HOME_TURN
		var handle := gear.rod.get_node_or_null("Handle") as Node3D
		if handle != null: handle.visible = false
		for node: GeometryInstance3D in geometries:
			if right_hand != null and _hangs_under(node, right_hand):
				continue
			if rod != null and _hangs_under(node, rod):
				continue
			node.visible = false
		if gear.get("reel") != null: gear.reel.visible = false
		if gear.get("bob") != null: gear.bob.visible = false
		if gear.get("lure") != null and gear.lure is Node3D: (gear.lure as Node3D).visible = false
		if gear.get("line") != null: gear.line.visible = false
		for n in ["LeaderLine", "LeaderFuzz", "WireLeader", "GuideThread"]:
			var node := gear.get_node_or_null(n) as Node3D
			if node != null: node.visible = false
		if gear.get("_hook_rig") != null and gear._hook_rig is Node3D: (gear._hook_rig as Node3D).visible = false
		if gear.hands != null and gear.hands.has_method("pose_gyeonji"):
			gear.hands.pose_gyeonji()
	else:
		var handle := gear.rod.get_node_or_null("Handle") as Node3D
		if handle != null: handle.visible = true
		for node: GeometryInstance3D in geometries:
			if right_hand != null and _hangs_under(node, right_hand):
				continue
			if rod != null and _hangs_under(node, rod):
				continue
			node.visible = true
		# The spinning rod's own first two lengths stay hidden under its handle.
		for i in mini(2, gear.pieces.size()):
			if gear.pieces[i] is GeometryInstance3D: (gear.pieces[i] as GeometryInstance3D).visible = false
		if gear.get("reel") != null: gear.reel.visible = true
		for n in ["LeaderLine", "LeaderFuzz", "WireLeader", "GuideThread", "line", "bob"]:
			var node := gear.get_node_or_null(n) as Node3D
			if node != null: node.visible = false
		if gear.get("_hook_rig") != null and gear._hook_rig is Node3D: (gear._hook_rig as Node3D).visible = false
		if gear.hands != null and gear.hands.has_method("pose_spinning"):
			gear.hands.pose_spinning()
			gear.hands.pose(0.0, 0.0, 1.0, 0.0)


func _hold_regular(hide: bool) -> void:
	hide_spin_gear(hide)


## 자리에서 물살을 따라 내려가며, 물이 있을 만큼 깊은 구간의 점과 거리를 적는다.
func _trace_flow() -> void:
	_trace.clear()
	_trace_d.clear()
	_trace_depth.clear()
	var at := Vector2(float(site.stand.x), float(site.stand.z))
	_flow_dir = (site.flow as Vector2).normalized()
	var d := 0.0
	_trace.append(at)
	_trace_d.append(0.0)
	_trace_depth.append(-float(world.height(at.x, at.y)))
	while d < MAX_TRACE:
		var cur: Vector2 = world.current_at(at.x, at.y) if world.has_method("current_at") else _flow_dir
		if cur.length() < 0.02: cur = _flow_dir
		else: _flow_dir = cur.normalized()
		var next := at + _flow_dir * FLOW_STEP
		var depth := -float(world.height(next.x, next.y))
		if depth < 0.16:
			break
		at = next
		d += FLOW_STEP
		_trace.append(at)
		_trace_d.append(d)
		_trace_depth.append(depth)


func _point_on_flow(distance: float) -> Dictionary:
	if _trace.size() < 2:
		return {"pos": Vector2(float(site.x), float(site.z)), "depth": float(site.depth)}
	var reach := _trace_d[_trace_d.size() - 1]
	var want := clampf(distance, 0.0, reach - 0.05)
	for i in range(1, _trace_d.size()):
		if _trace_d[i] >= want:
			var span := maxf(_trace_d[i] - _trace_d[i - 1], 0.0001)
			var t := (want - _trace_d[i - 1]) / span
			return {"pos": _trace[i - 1].lerp(_trace[i], t), "depth": lerpf(_trace_depth[i - 1], _trace_depth[i], t)}
	return {"pos": _trace[_trace.size() - 1], "depth": _trace_depth[_trace_depth.size() - 1]}


func _update_pose(dt: float) -> void:
	var raise_to := 0.0
	var bend_to := 0.0
	if session.phase == "sweep":
		if _held:
			raise_to = 1.0
			bend_to = 0.06
		else:
			raise_to = 0.02
			bend_to = 0.05
	elif session.phase == "bite":
		# 정지 화면에서도 분명히 보이게 대를 세우고 끝을 아래·옆으로 꺾는다.
		raise_to = 0.62
		bend_to = 0.60 + 0.07 * sin(_now * 58.0) + 0.03 * sin(_now * 97.0)
	elif session.phase == "snag":
		raise_to = 0.08
		bend_to = 0.22 + 0.04 * sin(_now * 9.0)
	elif session.phase == "fight":
		var limit := 106.0
		var load := clampf(float(session.fight_state.get("tension", 0.0)) / limit, 0.0, 1.35)
		raise_to = 0.62 + (0.30 if _lift else 0.0)
		# 휨은 고기 무게(80 g 기준)와 순간 장력을 따른다: 13 cm·25 g은 끝만
		# 잔떨림, 20 cm 참갈겨니는 이전의 60% 안팎.
		var strength := _fish_bend_strength()
		bend_to = 0.03 + load * 0.56 * strength + (0.008 + 0.018 * strength) * sin(_now * (24.0 if _wind else 9.0))
	var smooth := 1.0 - exp(-dt * (28.0 if session.phase in ["bite", "fight"] else 12.0)) if dt > 0.0 else 1.0
	_raise = lerpf(_raise, raise_to, smooth)
	_bend = lerpf(_bend, bend_to, smooth)
	if rod != null:
		rod.rotation.x = -PI * 0.5 + _raise * RAISE_SWING
		rod.set_bend(clampf(_bend, 0.0, 1.15), BEND_DIR)
		rod.set_spool_angle(_spool_angle)


## 끌어올 때 고기가 들어올 화면 속 한 점(시선 앞 1.55 m). 실제 카메라의
## 시야각·화면 비율로 화면 (46%, 69%)가 되는 세계 좌표다.
func _face_aim() -> Vector3:
	var cam: Camera3D = player.eye if player != null and player.get("eye") != null else null
	if cam == null:
		return _hook_pos
	var fov := cam.fov if cam.fov > 1.0 else 68.0
	var aspect := 1920.0 / 1080.0
	var vp := get_viewport()
	if vp != null:
		var size := vp.get_visible_rect().size
		if size.y > 1.0 and size.x > 1.0: aspect = size.x / size.y
	var t := tan(deg_to_rad(fov * 0.5))
	var nx := FACE_SCREEN.x * 2.0 - 1.0
	var ny := 1.0 - FACE_SCREEN.y * 2.0
	var local := Vector3(nx * FACE_DIST_M * t * aspect, ny * FACE_DIST_M * t, -FACE_DIST_M)
	return cam.global_transform * local


func _fish_bend_strength() -> float:
	if session == null or session.fish.is_empty():
		return 0.5
	var row := int(session.fish.get("row", 0))
	var cm := float(session.fish.get("cm", 15.0))
	var seed_i := int(session.fish.get("seed", 0))
	var grams := float(Individual.weight_grams(row, cm, seed_i))
	if grams <= 0.0:
		grams = maxf(10.0, cm * cm * cm * 0.009)
	return clampf(pow(grams / 80.0, 0.7), 0.25, 1.2)


func _place_tackle(along: Vector3, leader_pos: Vector3) -> void:
	# 채비 로컬 +Y(leader_in 쪽) = -along. hook은 leader_pos + along*0.83.
	_leader_pos = leader_pos
	_flow_dir = Vector2(along.x, along.z).normalized() if Vector2(along.x, along.z).length() > 0.001 else _flow_dir
	var y_axis := (-along).normalized()
	var x_axis := Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	tackle.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), _leader_pos)


func _update_rig(dt: float) -> void:
	if session == null or tackle == null:
		return
	var distance := float(session.line_m)
	var surface := 0.0
	if session.phase == "fight":
		distance = clampf(float(session.fight_state.get("distance", 0.0)) * float(session.fight_per_unit), 0.9, Gyeonji.MAX_LINE)
		# 3 m 안으로 들어오면 고기가 수면 쪽으로 떠오른다.
		surface = clampf((FISH_SHOW_M - distance) / (FISH_SHOW_M - FISH_TOP_M), 0.0, 1.0)
	var at := _point_on_flow(distance)
	var p: Vector2 = at.pos
	var flow: Vector2 = world.current_at(p.x, p.y) if world.has_method("current_at") else _flow_dir
	if flow.length() < 0.02: flow = _flow_dir
	else: flow = flow.normalized()
	# 고기가 걸리면 옆으로 당기고, 입질에는 살짝 멈칫한다.
	var base_p := p
	var side := Vector2(-flow.y, flow.x)
	if session.phase == "fight":
		var fs := float(session.fight_state.get("fish_side", 0.0))
		p += side * fs * 0.22
	elif session.phase == "bite":
		p -= flow * (0.035 + 0.02 * sin(_now * 46.0))
	elif session.phase == "sweep" and _held:
		p -= flow * 0.06
	var bed := float(world.height(p.x, p.y))
	if -bed < 0.16:
		# 옆으로 밀려 물이 얕은 곳에 닿으면 원래 물길 자리로 돌아온다.
		p = base_p
		bed = float(world.height(p.x, p.y))
	# 채비는 물살에 흘러 0.8 m 남짓 내려간다: 그 머리 쪽 바닥도 본다.
	var ahead_p := p + flow * 0.8
	var bed_ahead := float(world.height(ahead_p.x, ahead_p.y))
	var wd_here := maxf(0.05, minf(-bed, -bed_ahead))
	var leader_depth := minf(clampf(wd_here * 0.34, 0.02, 0.32), maxf(0.015, wd_here - 0.05))
	var hook_depth := clampf(wd_here * 0.82, leader_depth + 0.015, maxf(leader_depth + 0.015, wd_here - 0.025))
	if surface > 0.0:
		leader_depth = lerpf(leader_depth, 0.04, surface)
		hook_depth = lerpf(hook_depth, 0.065 + 0.025 * sin(_now * 11.0), surface)
	var down := Vector3(0.0, -1.0, 0.0)
	var rig_len := 0.83
	if session.phase == "fight":
		# 고기 입(hook)을 먼저 정하고, 대 끝에서 그 입까지의 한 직선 위에
		# leader_in(+0.83 m)·tube_out(+0.75 m)·hook(0 m)을 거꾸로 놓는다.
		var mouth := Vector3(p.x, -hook_depth, p.y)
		var bed_mouth := float(world.height(mouth.x, mouth.z)) + 0.025
		mouth.y = maxf(mouth.y, bed_mouth)
		if distance <= FACE_PULL_M:
			var aim := _face_aim()
			if not _face_on:
				_face_on = true
				_face_pos = aim
			else:
				_face_pos = _face_pos.move_toward(aim, FACE_FOLLOW * maxf(dt, 0.0))
			var k := 1.0 - smoothstep(2.0, FACE_PULL_M, distance)
			mouth = mouth.lerp(_face_pos, k)
		else:
			_face_on = false
		var tip := (rod.get_node("tip") as Node3D).global_position
		var to_mouth := mouth - tip
		var span := to_mouth.length()
		var min_span := rig_len + 0.03
		if span < min_span:
			# 대 끝 0.83 m 안으로 오기 전에 거둔다: 이번 프레임은 그 선에서 멈춘다.
			var safe := to_mouth / maxf(span, 0.001)
			to_mouth = safe * min_span
			mouth = tip + to_mouth
			span = min_span
		var along := to_mouth / span
		_place_tackle(along, mouth - along * rig_len)
		_hook_pos = mouth
		return
	else:
		_face_on = false
	# 흘리는 동안: leader_in에서 물살·아래 방향으로 tube_out(8 cm)·hook(83 cm).
	var drop := minf(hook_depth - leader_depth, 0.70)
	var horiz := sqrt(maxf(rig_len * rig_len - drop * drop, 0.01))
	var along := (Vector3(flow.x, 0.0, flow.y) * horiz + down * drop) / rig_len
	_place_tackle(along, Vector3(p.x, -leader_depth, p.y))
	var hook := tackle.get_node("hook") as Node3D
	_hook_pos = hook.global_position if hook != null else _leader_pos + along * rig_len
	# 물 밖이나 바닥 아래로는 두지 않는다.
	var bed_hook := float(world.height(_hook_pos.x, _hook_pos.z))
	var min_y := bed_hook + 0.025
	if _hook_pos.y < min_y:
		var lift := min_y - _hook_pos.y
		_leader_pos.y += lift
		tackle.global_position.y = _leader_pos.y
		_hook_pos.y = min_y


## Where the line from the tip first passes through the water surface (y=0).
func _water_entry(tip: Vector3, leader: Vector3) -> Vector3:
	var chord := leader - tip
	if tip.y > 0.0 and chord.y < -0.0001:
		var t := clampf((0.0 - tip.y) / chord.y, 0.0, 1.0)
		var at := tip + chord * t
		at.y = 0.0
		return at
	return Vector3(leader.x, 0.0, leader.z)


func _draw_line() -> void:
	if _line_node == null or rod == null or tackle == null:
		return
	var exit := (rod.get_node("spool/line_exit") as Node3D).global_position
	var tip := (rod.get_node("tip") as Node3D).global_position
	var leader := (tackle.get_node("leader_in") as Node3D).global_position
	var tube := (tackle.get_node("tube_out") as Node3D).global_position
	var hook := (tackle.get_node("hook") as Node3D).global_position
	# 줄 경로는 exit -> tip -> leader_in -> tube_out -> hook. 버티는 동안은
	# 앞의 세 점이 한 직선이므로 수면을 뚫는 곳(entry)도 그 직선 위에 있다.
	# 물 위 부분은 수면을 뚫는 곳에서 끝나고, 그 아래는 어둡고 가는 재질이다.
	var above := PackedVector3Array()
	above.append(exit)
	above.append(tip)
	var under := PackedVector3Array()
	var trail := PackedVector3Array([tip, leader, tube, hook])
	var prev := tip
	var crossed := tip.y < 0.0
	if crossed:
		under.append(tip)
	for i in range(1, trail.size()):
		var p := trail[i]
		if not crossed:
			if p.y >= 0.0:
				above.append(p)
			else:
				# 수면(y=0)을 뚫는 정확한 점을 잘라 넣는다.
				var t := clampf(prev.y / maxf(prev.y - p.y, 0.00001), 0.0, 1.0)
				var at := prev.lerp(p, t)
				at.y = 0.0
				above.append(at)
				under.append(at)
				under.append(p)
				crossed = true
		else:
			under.append(p)
		prev = p
	if under.is_empty():
		# 깊은 수면 위에만 떠 있는 경우에도 기준점은 마지막 점이다.
		under.append(leader)
	_entry_pos = under[0]
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_push_tube(_line_mesh, above, cam_pos, LINE_MIN_ABOVE, LINE_K_ABOVE)
	_line_mesh.surface_end()
	_under_mesh.clear_surfaces()
	if under.size() >= 2:
		_under_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_push_tube(_under_mesh, under, cam_pos, LINE_MIN_UNDER, LINE_K_UNDER)
		_under_mesh.surface_end()
	_line_node.visible = _on
	_under_node.visible = _on


func _push_tube(mesh: ImmediateMesh, pts: PackedVector3Array, cam_pos: Vector3, min_r: float, k: float) -> void:
	var last := pts.size() - 1
	if last < 1:
		return
	var normals := PackedVector3Array()
	var positions := PackedVector3Array()
	for i in pts.size():
		var tangent := (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).normalized()
		var side := tangent.cross(Vector3.UP)
		if side.length() < 0.01: side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(tangent).normalized()
		var dist := cam_pos.distance_to(pts[i])
		var radius := maxf(min_r, dist * k)
		for j in LINE_SIDES:
			var a := TAU * float(j) / float(LINE_SIDES)
			var n := side * cos(a) + up * sin(a)
			positions.append(pts[i] + n * radius)
			normals.append(n)
	for i in last:
		for j in LINE_SIDES:
			var a := i * LINE_SIDES + j
			var b := i * LINE_SIDES + (j + 1) % LINE_SIDES
			for v in [a, b + LINE_SIDES, b, a, a + LINE_SIDES, b + LINE_SIDES]:
				mesh.surface_set_normal(normals[v])
				mesh.surface_add_vertex(positions[v])


## 버티는 동안 바늘에 물린 고기를 YoyoBayou처럼 바늘 입에 물려 움직인다.
## 3 m 안에서만 보이고, 1.2 m 안에서는 수면으로 떠올라 퍼덕이며 물이 튄다.
func _update_fight_fish(dt: float) -> void:
	if session == null or session.phase != "fight":
		_free_fish()
		return
	if _fish_model == null or not is_instance_valid(_fish_model):
		_fish_model = null
		var row := int(session.fish.get("row", 0))
		var cm := float(session.fish.get("cm", 0.0))
		var seed_i := int(session.fish.get("seed", 0))
		if row < 0 or cm <= 0.0 or gear == null:
			return
		var made = gear.fish(self, row, cm, seed_i)
		if made == null:
			return
		_fish_model = made
		_fish_model.visible = false
		_fish_model.in_open_air()
		_fish_model.motion(13.0, 0.16)
		_fish_model.feel(&"fight")
	if _fish_model == null:
		return
	var dist := clampf(float(session.fight_state.get("distance", 0.0)) * float(session.fight_per_unit), 0.9, Gyeonji.MAX_LINE)
	var show := dist <= FISH_SHOW_M
	_fish_model.visible = show
	if not show:
		return
	var top := clampf((FISH_SHOW_M - dist) / (FISH_SHOW_M - FISH_TOP_M), 0.0, 1.0)
	var size := float(session.fish.get("cm", 15.0)) * 0.01
	# 입은 바늘(hook)에 고정한다: 팽팽한 줄은 대 끝에서 입까지 한 직선이다.
	var mouth: Vector3 = _hook_pos
	# 가까워지면 입을 축으로 머리를 들었다 놓으며 퍼덕인다.
	var flap := sin(_now * (9.0 + 5.0 * top))
	var flow3 := Vector3(_flow_dir.x, 0.0, _flow_dir.y)
	var side3 := Vector3(-flow3.z, 0.0, flow3.x)
	var to_angler := (-flow3 + side3 * 0.35 * sin(_now * 5.7)).normalized()
	var yaw := atan2(-to_angler.z, to_angler.x)
	var roll := 0.30 * sin(_now * 7.9) + 0.25 * top * sin(_now * 13.0)
	var pitch := 0.10 * sin(_now * 6.1) - (0.20 + 0.22 * maxf(0.0, flap)) * top
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll) * Basis(Vector3.BACK, pitch)
	var sb := b * Basis.from_scale(Vector3.ONE * size)
	_fish_model.call("_pin_lip")
	_fish_model.global_transform = Transform3D(sb, mouth - sb * Vector3(0.47, 0.0, 0.0))
	_fish_model.motion(11.0 + 3.0 * sin(_now * 2.1), 0.16)
	_fish_model.feel(&"fight")
	var lip: Vector3 = _fish_model.global_transform * Vector3(0.47, 0.0, 0.0)
	if world != null and world.has_method("pass_water"):
		world.pass_water(&"fish", Vector3(lip.x, clampf(lip.y, -0.12, 0.04), lip.z), clampf(lip.y, -0.10, 0.03), size * 0.28, dt)
	if top > 0.30:
		var pos := Vector3(mouth.x, 0.0, mouth.z)
		_fish_splash_acc += dt
		if _fish_splash_acc >= _fish_splash_next:
			_fish_splash_acc = 0.0
			_fish_splash_next = 0.40 + 0.24 * absf(sin(_now * 3.1))
			if world != null and world.has_method("splash_burst"):
				world.splash_burst(pos + flow3 * 0.16, 0.22 + 0.22 * top, 0.30, true)
			if world != null and world.has_method("touch_water"):
				world.touch_water(pos, 0.25 + 0.20 * top)


func _free_fish() -> void:
	if _fish_model != null and is_instance_valid(_fish_model):
		_fish_model.queue_free()
	_fish_model = null


## 다리 둘레와 줄이 물에 들어간 자리에서 물살을 따라 하류로 끌리는 V 물결.
## 그리는 것이 아니라 물 셰이더의 파문(LiveWater.draw_through)에 밀어 넣는다.
func _update_water_wakes(dt: float) -> void:
	if world == null or not _on:
		return
	if world.has_method("pass_water"):
		world.pass_water(&"rig", Vector3(_entry_pos.x, 0.0, _entry_pos.z), 0.0, 0.06, dt)
	_wake_acc += dt
	if _wake_acc < WAKE_EVERY:
		return
	_wake_acc = 0.0
	if not world.has_method("flow_wake"):
		return
	var here := Vector2(player.position.x, player.position.z)
	if player.position.y < -0.04 and world.has_method("current_at"):
		var leg_flow: Vector2 = world.current_at(here.x, here.y)
		if leg_flow.length() > 0.05:
			var way := leg_flow.normalized()
			var side := Vector2(-way.y, way.x)
			for sgn: float in [-1.0, 1.0]:
				var leg: Vector2 = here + side * 0.10 * sgn
				world.flow_wake(leg - way * 0.18, leg + way * 0.55, 0.085, 0.40)
	if world.has_method("current_at"):
		var entry_flow: Vector2 = world.current_at(_entry_pos.x, _entry_pos.z)
		if entry_flow.length() > 0.05:
			var ew := entry_flow.normalized()
			var e := Vector2(_entry_pos.x, _entry_pos.z)
			world.flow_wake(e - ew * 0.10, e + ew * 0.45, 0.06, 0.40)


func _apply_lod() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or rod == null or tackle == null:
		return
	var cam_pos := cam.global_position
	# 같은 기준점 거리(LOD_M)와 같은 규칙으로 대와 채비를 한꺼번에 바꾼다.
	var rod_near := cam_pos.distance_to(rod.global_position) <= LOD_M
	var tackle_near := cam_pos.distance_to(tackle.global_position) <= LOD_M
	for one: MeshInstance3D in _rod_l0: one.visible = rod_near
	for one: MeshInstance3D in _rod_l1: one.visible = not rod_near
	for one: MeshInstance3D in _tackle_l0: one.visible = tackle_near
	for one: MeshInstance3D in _tackle_l1: one.visible = not tackle_near
