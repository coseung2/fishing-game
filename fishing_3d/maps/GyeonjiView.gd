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

## 대와 채비의 LOD를 바꾸는 거리(m). 씬의 기본 5 m와 같고, 두 쪽이 함께 바뀐다.
const LOD_M := 5.0
## 줄 굵기: 눈에서 먼 만큼 굵게 그려 흘러가는 줄을 따라볼 수 있게 한다.
const LINE_SIDES := 4
const LINE_MIN_RADIUS := 0.0014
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
var _line_mat: StandardMaterial3D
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
	_line_mat = StandardMaterial3D.new()
	_line_mat.albedo_color = Color(0.80, 0.90, 0.85)
	_line_mat.roughness = 0.32
	_line_mat.metallic = 0.05
	_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line_node = MeshInstance3D.new()
	_line_node.name = "GyeonjiLine"
	_line_node.mesh = _line_mesh
	_line_node.material_override = _line_mat
	_line_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_node.layers = 2
	add_child(_line_node)
	_line_node.visible = false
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
	if _line_node != null:
		_line_node.queue_free()
		_line_node = null
	session = null


## 이제 견지대를 들고 여울에 서 있는가.
func wants_on() -> bool:
	if lake == null or lake.screen != "play" or lake.f == null:
		return false
	if lake.f.rig != Gyeonji.RIG or sites.is_empty():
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


## 줄이 물속에 있어 자리를 뜨지 못하는 동안.
func line_out() -> bool:
	return _on and session != null and session.phase in ["sweep", "bite", "snag", "fight"]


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


func cancel() -> void:
	_held = false
	_wind = false
	_lift = false
	if session != null and _on:
		if session.phase == "fight":
			session.new_drift()
		elif session.phase in ["bite"]:
			session.new_drift()
		_resolved = false


func step_tick(dt: float) -> void:
	_now += maxf(0.0, dt)
	var want := wants_on()
	if want and not _on:
		_turn_on()
	elif not want and _on:
		_turn_off()
	if not _on or session == null:
		return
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
	_draw_line()
	_apply_lod()
	# 물결: 물속 채비 둘레와 지나가는 다리.
	if _on and world.has_method("pass_water"):
		world.pass_water(&"rig", _hook_pos, minf(_hook_pos.y, 0.0), 0.05, dt)
	if gear != null and gear.hands != null:
		gear.hands.pose(0.0, 0.0, 0.0, 0.0)


func _finish_fight(res: String) -> void:
	_resolved = true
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
	_trace_flow()


func _turn_off() -> void:
	_on = false
	_held = false
	_wind = false
	_lift = false
	if rod != null: rod.visible = false
	if tackle != null: tackle.visible = false
	if _line_node != null: _line_node.visible = false
	_hold_regular(false)


func _begin_site() -> void:
	session = Gyeonji.new()
	session.setup(site, lake.f.catalog, str(lake.clock.period()), str(lake.weather.current), 1.0)
	_spool_angle = 0.0
	_raise = 0.0
	_bend = 0.0


## 기존 낚싯대 부품을 숨기고 오른손만 남긴다(견지대를 쥔 손).
func _hold_regular(hide: bool) -> void:
	if gear == null:
		return
	if hide:
		gear.rod.position = Tackle.ROD_HOME
		gear.rod.rotation = Tackle.HOME_TURN
		for p in gear.pieces:
			if p is GeometryInstance3D: (p as GeometryInstance3D).visible = false
		if gear.get("reel") != null: gear.reel.visible = false
		if gear.get("bob") != null: gear.bob.visible = false
		if gear.get("line") != null: gear.line.visible = false
		for n in ["LeaderLine", "LeaderFuzz", "WireLeader", "GuideThread"]:
			var node := gear.get_node_or_null(n) as Node3D
			if node != null: node.visible = false
		# The rod's own thread is built again each frame by Tackle._update_guide_thread.
		var thread := gear.rod.get_node_or_null("GuideThread") as Node3D
		if thread != null: thread.visible = false
	else:
		var thread := gear.rod.get_node_or_null("GuideThread") as Node3D
		if thread != null: thread.visible = true
		for p in gear.pieces:
			if p is GeometryInstance3D: (p as GeometryInstance3D).visible = true
		if gear.get("reel") != null: gear.reel.visible = true
		for n in ["LeaderLine", "LeaderFuzz", "WireLeader", "GuideThread"]:
			var node := gear.get_node_or_null(n) as Node3D
			if node != null: node.visible = false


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
			raise_to = 0.85
			bend_to = 0.13
		else:
			raise_to = 0.05
			bend_to = 0.05
	elif session.phase == "bite":
		raise_to = 0.24
		bend_to = 0.42 + 0.08 * sin(_now * 58.0) + 0.035 * sin(_now * 97.0)
	elif session.phase == "snag":
		raise_to = 0.10
		bend_to = 0.18 + 0.04 * sin(_now * 9.0)
	elif session.phase == "fight":
		var limit := 106.0
		var load := clampf(float(session.fight_state.get("tension", 0.0)) / limit, 0.0, 1.35)
		raise_to = 0.56 + (0.34 if _lift else 0.0)
		bend_to = 0.12 + load * 0.98 + 0.025 * sin(_now * (24.0 if _wind else 9.0))
	var smooth := 1.0 - exp(-dt * (28.0 if session.phase in ["bite", "fight"] else 12.0)) if dt > 0.0 else 1.0
	_raise = lerpf(_raise, raise_to, smooth)
	_bend = lerpf(_bend, bend_to, smooth)
	if rod != null:
		rod.rotation.x = -PI * 0.5 + _raise * 0.62
		rod.set_bend(clampf(_bend, 0.0, 1.15), Vector2(0.0, -1.0))
		rod.set_spool_angle(_spool_angle)


func _update_rig(dt: float) -> void:
	if session == null or tackle == null:
		return
	var distance := float(session.line_m)
	if session.phase == "fight":
		distance = clampf(float(session.fight_state.get("distance", 0.0)) * float(session.fight_per_unit), 0.9, Gyeonji.MAX_LINE)
	var at := _point_on_flow(distance)
	var p: Vector2 = at.pos
	var wd := maxf(float(at.depth), 0.18)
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
	var drop := minf(hook_depth - leader_depth, 0.70)
	var rig_len := 0.83
	var horiz := sqrt(maxf(rig_len * rig_len - drop * drop, 0.01))
	var down := Vector3(0.0, -1.0, 0.0)
	var along := (Vector3(flow.x, 0.0, flow.y) * horiz + down * drop) / rig_len
	_flow_dir = flow
	_leader_pos = Vector3(p.x, -leader_depth, p.y)
	var y_axis := (-along).normalized()
	var x_axis := Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	tackle.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), _leader_pos)
	var hook := tackle.get_node("hook") as Node3D
	_hook_pos = hook.global_position if hook != null else _leader_pos + along
	# 물 밖이나 바닥 아래로는 두지 않는다.
	var bed_hook := float(world.height(_hook_pos.x, _hook_pos.z))
	var min_y := bed_hook + 0.025
	if _hook_pos.y < min_y:
		var lift := min_y - _hook_pos.y
		_leader_pos.y += lift
		tackle.global_position.y = _leader_pos.y
		_hook_pos.y = min_y


func _draw_line() -> void:
	if _line_node == null or rod == null or tackle == null:
		return
	var exit := (rod.get_node("spool/line_exit") as Node3D).global_position
	var tip := (rod.get_node("tip") as Node3D).global_position
	var leader := (tackle.get_node("leader_in") as Node3D).global_position
	# 1) 설장 출구 -> 끝고리 -> 물속 leader_in까지 팽팽한 원줄.
	var main := PackedVector3Array()
	main.append(exit)
	main.append(tip)
	var count := 10
	var chord := tip.distance_to(leader)
	var flow3 := Vector3(_flow_dir.x, 0.0, _flow_dir.y)
	for i in range(1, count + 1):
		var t := float(i) / float(count)
		var at := tip.lerp(leader, t)
		# 팽팽한 줄: 물살 쪽으로 아주 조금만 배가 부르다.
		at += flow3 * (0.012 * chord * sin(PI * t))
		var bed := float(world.height(at.x, at.z))
		if at.y < bed + 0.03:
			at.y = bed + 0.03
		main.append(at)
	# 2) 정지 샘플 line_span은 숨겼으니, 관 끝(tube_out)에서 바늘(hook)까지
	#    동적 목줄을 그린다. 쇠관 안(leader_in~tube_out)은 겹쳐 그리지 않는다.
	var tube := (tackle.get_node("tube_out") as Node3D).global_position
	var hook := (tackle.get_node("hook") as Node3D).global_position
	var rig := PackedVector3Array()
	rig.append(tube)
	var spans := 4
	for i in range(1, spans + 1):
		var at := tube.lerp(hook, float(i) / float(spans))
		at += flow3 * (0.006 * sin(PI * float(i) / float(spans)))
		rig.append(at)
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	_line_mesh.clear_surfaces()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_push_tube(main, cam_pos, 0.00038)
	_push_tube(rig, cam_pos, 0.00050)
	_line_mesh.surface_end()


func _push_tube(pts: PackedVector3Array, cam_pos: Vector3, thick: float) -> void:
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
		var radius := maxf(LINE_MIN_RADIUS, dist * thick)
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
				_line_mesh.surface_set_normal(normals[v])
				_line_mesh.surface_add_vertex(positions[v])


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
