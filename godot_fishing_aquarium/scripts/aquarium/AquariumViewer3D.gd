extends Node3D
##
# AquariumViewer3D — 수족관 3D 뷰어 (Phase 4: 통합 완료)
#
# 구성:
#   - 3D World: Tank, Decorations, Fish, OrbitCamera
#   - 2D UI Layer (CanvasLayer): ShopUI, InventoryUI, HUD
#
# 단축키:
#   - 좌클릭: DecorationEditor 활성화 시 → 장식 배치, 비활성 시 → noop
#   - 우클릭+드래그: OrbitCamera (항상)
#   - 휠: OrbitCamera 줌
#   - B: Shop 토글
#   - N: Inventory 토글
#   - ESC: Editor 비활성
#
# Coin / Inventory는 자체 상태 (테스트용). 추후 Main.gd에서 주입 가능.
##

const AquariumDataScript := preload("res://scripts/data/AquariumData.gd")
const AquariumCatalogScript := preload("res://scripts/data/AquariumCatalog.gd")
const AquariumTankScript := preload("res://scripts/aquarium/AquariumTank.gd")
const OrbitCameraScript := preload("res://scripts/aquarium/OrbitCamera.gd")
const AquariumFish3DScript := preload("res://scripts/aquarium/AquariumFish3D.gd")
const Decoration3DScript := preload("res://scripts/aquarium/Decoration3D.gd")
const DecorationEditorScript := preload("res://scripts/aquarium/DecorationEditor.gd")
const AquariumShopUIScript := preload("res://scripts/aquarium/AquariumShopUI.gd")
const AquariumInventoryUIScript := preload("res://scripts/aquarium/AquariumInventoryUI.gd")

const AquariumDataRef := preload("res://scripts/data/AquariumData.gd")

var profile: AquariumDataRef.AquariumProfile = null

# ---- 3D 노드 ----
var _tank: AquariumTank = null
var _decoration_root: Node3D = null
var _fish_root: Node3D = null
var _orbit: OrbitCamera = null
var _light: DirectionalLight3D = null
var _env: WorldEnvironment = null

# ---- 2D UI ----
var _ui_layer: CanvasLayer = null
var _shop_ui: AquariumShopUIScript = null
var _inventory_ui: AquariumInventoryUIScript = null
var _hud: Control = null
var _hud_label: Label = null
var _score_label: Label = null
var _status_label: Label = null

# ---- Editor ----
var _editor: DecorationEditorScript = null

# ---- 상태 (테스트용; 추후 Main.gd 주입) ----
var _coins: int = 1000
var _inventory: Dictionary = {}  # item_id -> count


func _ready() -> void:
	_build_3d_world()
	_build_ui()
	_apply_profile()
	# Editor는 항상 활성 (배치 모드는 Inventory 클릭으로 진입)
	if _editor:
		_editor.set_enabled(false)
		_editor.set_placed_callback(_on_decoration_placed)
		_editor.set_removed_callback(_on_decoration_removed)
		_editor.set_editor_escape_callback(_on_editor_cancelled)
		_editor.mode_changed.connect(_on_editor_mode_changed)


func _build_3d_world() -> void:
	# 배경 (수중 그라데이션)
	_env = WorldEnvironment.new()
	_env.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.05, 0.1, 0.15, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.4, 0.5, 0.65, 1.0)
	environment.ambient_light_energy = 0.4
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.15, 0.25, 0.35, 1.0)
	environment.fog_density = 0.02
	_env.environment = environment
	add_child(_env)

	_light = DirectionalLight3D.new()
	_light.name = "KeyLight"
	_light.light_energy = 1.0
	_light.light_color = Color(1.0, 0.95, 0.9, 1.0)
	_light.rotation = Vector3(deg_to_rad(-45.0), deg_to_rad(30.0), 0.0)
	_light.shadow_enabled = false
	add_child(_light)

	_tank = AquariumTankScript.new()
	_tank.name = "Tank"
	add_child(_tank)

	_decoration_root = Node3D.new()
	_decoration_root.name = "DecorationRoot"
	add_child(_decoration_root)

	_fish_root = Node3D.new()
	_fish_root.name = "FishRoot"
	add_child(_fish_root)

	_orbit = OrbitCameraScript.new()
	_orbit.name = "OrbitCamera"
	add_child(_orbit)

	_editor = DecorationEditorScript.new()
	_editor.name = "DecorationEditor"
	add_child(_editor)
	_editor.setup(self)


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "UI"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	# HUD
	_hud = Control.new()
	_hud.name = "HUD"
	_hud.anchor_right = 1.0
	_hud.anchor_bottom = 1.0
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_hud)

	var top := HBoxContainer.new()
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 16.0
	top.offset_top = 8.0
	top.offset_right = -16.0
	top.offset_bottom = 40.0
	top.add_theme_constant_override("separation", 16)
	_hud.add_child(top)

	_hud_label = Label.new()
	_hud_label.text = "🪙 1000"
	_hud_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	_hud_label.add_theme_font_size_override("font_size", 20)
	top.add_child(_hud_label)

	_score_label = Label.new()
	_score_label.text = ""
	_score_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0, 1.0))
	_score_label.add_theme_font_size_override("font_size", 16)
	top.add_child(_score_label)

	top.add_spacer(true)

	# 단축키 안내
	var help := Label.new()
	help.text = "B: 샵  ·  N: 인벤토리  ·  좌클릭: 배치  ·  우클릭+드래그: 카메라  ·  ESC: 취소"
	help.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.7))
	help.add_theme_font_size_override("font_size", 12)
	top.add_child(help)

	# 상태 표시줄
	_status_label = Label.new()
	_status_label.anchor_left = 0.0
	_status_label.anchor_right = 1.0
	_status_label.offset_left = 16.0
	_status_label.offset_top = 44.0
	_status_label.offset_right = -16.0
	_status_label.offset_bottom = 64.0
	_status_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.7, 1.0))
	_status_label.add_theme_font_size_override("font_size", 12)
	_hud.add_child(_status_label)

	# Shop UI
	_shop_ui = AquariumShopUIScript.new()
	_shop_ui.name = "ShopUI"
	_shop_ui.visible = false
	_shop_ui.set_providers(
		Callable(self, "_get_coins"),
		Callable(self, "_set_coins"),
		Callable(self, "_add_inventory")
	)
	_shop_ui.purchased.connect(_on_purchased)
	_ui_layer.add_child(_shop_ui)

	# Inventory UI
	_inventory_ui = AquariumInventoryUIScript.new()
	_inventory_ui.name = "InventoryUI"
	_inventory_ui.visible = false
	_inventory_ui.set_editor(_editor)
	_inventory_ui.set_inventory(_inventory)
	_inventory_ui.place_requested.connect(_on_place_requested)
	_ui_layer.add_child(_inventory_ui)

	_refresh_hud()


# ---- 프로필 ----

func set_profile(p: AquariumDataRef.AquariumProfile) -> void:
	profile = p
	if is_inside_tree():
		_rebuild_3d_world()
		_refresh_hud()


func _rebuild_3d_world() -> void:
	clear_decorations()
	clear_fish()
	_apply_profile()
	if profile != null:
		for d in profile.decorations:
			add_decoration(d.item_id, d.pos, d.rot, d.scale_mult, d.surface)
		for f in profile.fish_slots:
			add_fish(f.individual_id, f.species_id, f.pos_offset, f.swim_zone)


func _apply_profile() -> void:
	if profile == null:
		return
	var tank_size: Vector3 = profile.tank_size()
	if _tank:
		_tank.setup(tank_size, profile.water_tint)
	if _orbit:
		_orbit.set_target(Vector3(0, tank_size.y * 0.5, 0))
	if _light:
		var b: float = float(profile.lighting.get("brightness", 1.0))
		_light.light_energy = 1.0 * b


# ---- 장식 ----

func add_decoration(item_id: String, pos: Vector3,
		rot := Vector3.ZERO, scale_mult := 1.0,
		surface := AquariumDataRef.Surface.FLOOR) -> Decoration3DScript:
	var decor := Decoration3DScript.new()
	decor.name = "Decor_" + item_id + "_" + str(_decoration_root.get_child_count())
	_decoration_root.add_child(decor)
	decor.setup(item_id, pos, rot, scale_mult, surface)
	return decor


func clear_decorations() -> void:
	for c in _decoration_root.get_children():
		c.queue_free()


# ---- 물고기 ----

func add_fish(individual_id: String, species_id: String,
		pos_offset := Vector2.ZERO, swim_zone := 0) -> AquariumFish3DScript:
	var f := AquariumFish3DScript.new()
	f.name = "Fish_" + individual_id
	_fish_root.add_child(f)
	f.setup(individual_id, species_id, pos_offset, swim_zone, self)
	return f


func remove_fish(individual_id: String) -> void:
	for c in _fish_root.get_children():
		if c is AquariumFish3DScript and c.individual_id == individual_id:
			c.queue_free()
			return


func get_fish(individual_id: String) -> AquariumFish3DScript:
	for c in _fish_root.get_children():
		if c is AquariumFish3DScript and c.individual_id == individual_id:
			return c
	return null


func clear_fish() -> void:
	for c in _fish_root.get_children():
		c.queue_free()


# ---- 카메라 / 경계 ----

func set_camera_enabled(v: bool) -> void:
	if _orbit:
		_orbit.set_enabled(v)


func focus_on_position(world_pos: Vector3) -> void:
	if _orbit:
		_orbit.set_target(world_pos)


func get_water_bounds() -> Dictionary:
	if _tank == null:
		return {"min": Vector3.ZERO, "max": Vector3.ZERO, "size": Vector3.ZERO}
	var mn: Vector3 = _tank.get_water_min()
	var mx: Vector3 = _tank.get_water_max()
	return {"min": mn, "max": mx, "size": mx - mn}


# ---- Economy (테스트용) ----

func _get_coins() -> int:
	return _coins


func _set_coins(v: int) -> void:
	_coins = v
	_refresh_hud()


func _add_inventory(item_id: String, delta: int) -> bool:
	_inventory[item_id] = int(_inventory.get(item_id, 0)) + delta
	if _inventory_ui:
		_inventory_ui.set_inventory(_inventory)
	return true


# ---- HUD ----

func _refresh_hud() -> void:
	if _hud_label:
		_hud_label.text = "🪙 %d" % _coins
	if _score_label and profile != null:
		# 점수 계산 (species_catalog는 빈 dict로 대략치)
		var score := AquariumDataScript.AquariumScoreResult.new()
		if profile.fish_slots.size() > 0 or profile.decorations.size() > 0:
			score = _calculate_score()
		_score_label.text = "매력도: %d  ·  수익 x%.2f  ·  세트 %s" % [
			score.total_appeal,
			score.income_multiplier,
			", ".join(score.active_sets) if score.active_sets.size() > 0 else "-"
		]


func _calculate_score() -> AquariumDataScript.AquariumScoreResult:
	if profile == null:
		return AquariumDataScript.AquariumScoreResult.new()
	var AquariumScoreCalculatorScript := preload("res://scripts/aquarium/AquariumScoreCalculator.gd")
	return AquariumScoreCalculatorScript.calculate(
		profile.fish_slots,
		profile.decorations,
		{},  # species_catalog은 비어있음
		AquariumCatalogScript.ITEMS,
		AquariumCatalogScript.SET_BONUSES
	)


# ---- 입력 (UI 토글) ----

func _unhandled_input(event: InputEvent) -> void:
	# Shop/Inventory가 열려있으면 ESC/B/N/숫자키는 Viewer가 처리, D는 Editor로 (Editor가 INACTIVE면 통과)
	if event is InputEventKey and event.pressed and not event.echo:
		var k: InputEventKey = event
		# Shop/Inventory 가시: ESC/B/N만 처리
		if _shop_ui.visible or _inventory_ui.visible:
			match k.keycode:
				KEY_B:
					_toggle_shop()
					get_viewport().set_input_as_handled()
				KEY_N:
					_toggle_inventory()
					get_viewport().set_input_as_handled()
				KEY_ESCAPE:
					# 가장 최근 열린 것을 닫기
					if _shop_ui.visible:
						_shop_ui.visible = false
					elif _inventory_ui.visible:
						_inventory_ui.visible = false
					_set_status("")
					get_viewport().set_input_as_handled()
			return
		# 둘 다 닫힘: B/N 토글
		match k.keycode:
			KEY_B:
				_toggle_shop()
				get_viewport().set_input_as_handled()
			KEY_N:
				_toggle_inventory()
				get_viewport().set_input_as_handled()
			# D/ESC는 Editor가 처리 (Editor가 INACTIVE면 통과)


func _toggle_shop() -> void:
	_shop_ui.visible = not _shop_ui.visible
	if _shop_ui.visible:
		_inventory_ui.visible = false
		_editor.set_mode_inactive()
		_editor.set_process_input(false)
		_set_status("")
	else:
		_editor.set_process_input(true)


func _toggle_inventory() -> void:
	_inventory_ui.visible = not _inventory_ui.visible
	if _inventory_ui.visible:
		_shop_ui.visible = false
		_editor.set_mode_inactive()
		_editor.set_process_input(false)
		_set_status("인벤토리: 배치할 장식을 선택하세요")
	else:
		_editor.set_process_input(true)


func _set_status(msg: String) -> void:
	if _status_label:
		_status_label.text = msg


# ---- 콜백 ----

func _on_purchased(item_id: String) -> void:
	var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
	_set_status("샵: %s 구매 완료 (+1)" % String(info.get("label", item_id)))
	_refresh_hud()


func _on_place_requested(item_id: String, surface: int) -> void:
	var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
	# Editor가 PLACE 모드로 들어가야 _unhandled_input이 다시 소비
	# (set_mode_place 내부에서 set_mode_inactive가 아니므로 set_process_input도 다시 켜야 함)
	_editor.set_process_input(true)
	_set_status("수조 좌클릭: %s 배치" % String(info.get("label", item_id)))


func _on_decoration_placed(item_id: String, world_pos: Vector3) -> void:
	var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
	# 인벤토리에서 차감
	if int(_inventory.get(item_id, 0)) > 0:
		_inventory[item_id] = int(_inventory.get(item_id, 0)) - 1
		if _inventory_ui:
			_inventory_ui.set_inventory(_inventory)
	_set_status("%s 배치 완료 (%.1f, %.1f)" % [String(info.get("label", item_id)), world_pos.x, world_pos.z])
	_refresh_hud()


func _on_editor_cancelled() -> void:
	if _editor:
		_editor.set_mode_inactive()
		_editor.clear_pending()
	_set_status("")


func _on_editor_mode_changed(new_mode: int, old_mode: int) -> void:
	match new_mode:
		0:  # INACTIVE
			pass  # 상태 라벨 정리
		1:  # PLACE
			var info: Dictionary = AquariumCatalogScript.ITEMS.get(
				_editor._pending_item_id, {}
			)
			_set_status("배치 모드: %s — 수조 안을 좌클릭" %
				String(info.get("label", _editor._pending_item_id)))
		2:  # DELETE
			_set_status("삭제 모드: 좌클릭으로 장식 제거 (인벤토리로 복귀)")


func _on_decoration_removed(item_id: String, world_pos: Vector3) -> void:
	var info: Dictionary = AquariumCatalogScript.ITEMS.get(item_id, {})
	_add_inventory(item_id, +1)
	_set_status("%s 제거 → 인벤토리 복귀" % String(info.get("label", item_id)))
	_refresh_hud()


# ---- 외부 주입용 (Main.gd에서 사용) ----

func set_coin_provider(get_fn: Callable, set_fn: Callable) -> void:
	# Callable을 새로 주입하면 ShopUI는 이 함수를 쓰도록 갱신
	if _shop_ui:
		_shop_ui.set_providers(get_fn, set_fn, Callable(self, "_add_inventory"))


func set_external_inventory(inv: Dictionary) -> void:
	_inventory = inv
	if _inventory_ui:
		_inventory_ui.set_inventory(_inventory)
